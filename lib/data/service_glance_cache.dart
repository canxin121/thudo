import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

import 'app_storage_layout.dart';
import 'experience_preferences.dart';

/// Account-scoped memory + disk cache for homepage [ServiceGlanceData] cards.
///
/// Guarantees that reopening the app or returning to the overview immediately
/// renders the last known snapshot (fresh or stale) without blocking on a
/// loading skeleton, while background revalidation refreshes live data.
class ServiceGlanceCacheStore {
  ServiceGlanceCacheStore({Future<Directory> Function()? cacheDirResolver})
    : _cacheDirResolver = cacheDirResolver ?? _defaultCacheDir;

  static final ServiceGlanceCacheStore instance = ServiceGlanceCacheStore();

  static const String publicScope = '__public__';
  static const String _fileName = 'service_glance_cache_v1.json';

  final Future<Directory> Function() _cacheDirResolver;

  /// account -> (serviceId -> cached glance data with source == 'cache')
  final Map<String, Map<String, ServiceGlanceData>> _memory =
      <String, Map<String, ServiceGlanceData>>{};

  bool _diskLoaded = false;
  Future<void>? _loadFuture;
  Future<void>? _writeChain;

  static Future<Directory> _defaultCacheDir() async {
    final support = await getApplicationSupportDirectory();
    return AppStorageLayout(support).cacheDir;
  }

  static String normalizeScope(String? account) {
    final trimmed = account?.trim();
    if (trimmed == null || trimmed.isEmpty) return publicScope;
    return trimmed;
  }

  /// Synchronous 0ms memory cache lookup for instant first-frame rendering.
  ServiceGlanceData? peekSync({
    required String? account,
    required String serviceId,
  }) {
    final scope = normalizeScope(account);
    return _memory[scope]?[serviceId];
  }

  /// Hydrates from disk once (coalesced across concurrent callers) and returns
  /// the cached [ServiceGlanceData] for [serviceId], if any.
  Future<ServiceGlanceData?> read({
    required String? account,
    required String serviceId,
  }) async {
    await _ensureLoaded();
    return peekSync(account: account, serviceId: serviceId);
  }

  /// Stores the latest [data] in memory and persists it to disk asynchronously.
  Future<void> write({
    required String? account,
    required String serviceId,
    required ServiceGlanceData data,
  }) async {
    final scope = normalizeScope(account);
    final cachedEntry = data.copyWith(source: 'cache');
    await _ensureLoaded();
    final bucket = _memory.putIfAbsent(
      scope,
      () => <String, ServiceGlanceData>{},
    );
    bucket[serviceId] = cachedEntry;
    await _enqueueDiskWrite();
  }

  /// Clears all in-memory entries and resets the disk-loaded flag.
  void clearMemory() {
    _memory.clear();
    _diskLoaded = false;
    _loadFuture = null;
  }

  /// Clears both memory and on-disk cache file.
  Future<void> clearAll() async {
    clearMemory();
    try {
      final file = await _cacheFile();
      if (await file.exists()) {
        await file.delete();
      }
    } catch (_) {
      // Best-effort cleanup.
    }
  }

  Future<File> _cacheFile() async {
    final dir = await _cacheDirResolver();
    return File('${dir.path}${Platform.pathSeparator}$_fileName');
  }

  Future<void> _ensureLoaded() {
    if (_diskLoaded) return Future<void>.value();
    return _loadFuture ??= _loadFromDisk();
  }

  Future<void> _loadFromDisk() async {
    try {
      final file = await _cacheFile();
      if (!await file.exists()) {
        _diskLoaded = true;
        return;
      }
      final raw = await file.readAsString();
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, Object?>) {
        final accounts = decoded['accounts'];
        if (accounts is Map<String, Object?>) {
          for (final entry in accounts.entries) {
            final servicesMap = entry.value;
            if (servicesMap is! Map<String, Object?>) continue;
            final bucket = _memory.putIfAbsent(
              entry.key,
              () => <String, ServiceGlanceData>{},
            );
            for (final svc in servicesMap.entries) {
              // Do not overwrite fresher in-memory writes that arrived while
              // disk hydration was in flight.
              if (bucket.containsKey(svc.key)) continue;
              final parsed = _decodeGlance(svc.value);
              if (parsed != null) {
                bucket[svc.key] = parsed;
              }
            }
          }
        }
      }
    } catch (_) {
      // Corrupt or unreadable cache file is silently ignored.
    } finally {
      _diskLoaded = true;
      _loadFuture = null;
    }
  }

  Future<void> _enqueueDiskWrite() {
    final snapshot = <String, Object?>{
      'version': 1,
      'accounts': <String, Object?>{
        for (final entry in _memory.entries)
          entry.key: <String, Object?>{
            for (final svc in entry.value.entries)
              svc.key: _encodeGlance(svc.value),
          },
      },
    };
    final prev = _writeChain ?? Future<void>.value();
    final next = prev.then((_) async {
      try {
        final file = await _cacheFile();
        await file.parent.create(recursive: true);
        final tmp = File('${file.path}.tmp');
        await tmp.writeAsString(jsonEncode(snapshot), flush: true);
        await tmp.rename(file.path);
      } catch (_) {
        // Disk cache persistence is best-effort.
      }
    });
    _writeChain = next.catchError((Object _) {});
    return next;
  }

  static Map<String, Object?> _encodeGlance(ServiceGlanceData data) {
    return <String, Object?>{
      'headline': data.headline,
      'detail': data.detail,
      'source': 'cache',
      'status': data.status,
      'generatedAt': data.generatedAt,
      if (data.visualSpec != null)
        'visualSpec': _encodeVisualSpec(data.visualSpec!),
    };
  }

  static ServiceGlanceData? _decodeGlance(Object? raw) {
    if (raw is! Map<String, Object?>) return null;
    final headline = raw['headline'];
    final detail = raw['detail'];
    final status = raw['status'];
    final generatedAt = raw['generatedAt'];
    if (headline is! String ||
        detail is! String ||
        status is! String ||
        generatedAt is! String) {
      return null;
    }
    return ServiceGlanceData(
      headline: headline,
      detail: detail,
      source: 'cache',
      status: status,
      generatedAt: generatedAt,
      visualSpec: _decodeVisualSpec(raw['visualSpec']),
    );
  }

  static Map<String, Object?> _encodeVisualSpec(GlanceVisualSpec spec) {
    return switch (spec) {
      GlanceSparklineSpec(
        :final points,
        :final warningThreshold,
        :final isWarning,
      ) =>
        <String, Object?>{
          'type': 'sparkline',
          'points': points,
          'warningThreshold': ?warningThreshold,
          'isWarning': isWarning,
        },
      GlanceThresholdBarSpec(
        :final value,
        :final maxValue,
        :final warningThreshold,
        :final cautionThreshold,
        :final isWarning,
      ) =>
        <String, Object?>{
          'type': 'thresholdBar',
          'value': value,
          'maxValue': maxValue,
          'warningThreshold': warningThreshold,
          'cautionThreshold': ?cautionThreshold,
          'isWarning': isWarning,
        },
      GlanceDonutSpec(:final ratio, :final centerLabel, :final tone) =>
        <String, Object?>{
          'type': 'donut',
          'ratio': ratio,
          'centerLabel': centerLabel,
          'tone': ?tone,
        },
      GlanceMultiBarSpec(:final items, :final badgeText) => <String, Object?>{
        'type': 'multiBar',
        'items': <Map<String, Object?>>[
          for (final item in items)
            <String, Object?>{
              'label': item.label,
              'ratio': item.ratio,
              'valueLabel': item.valueLabel,
            },
        ],
        'badgeText': ?badgeText,
      },
      GlanceDotMatrixSpec(:final states, :final legendText) =>
        <String, Object?>{
          'type': 'dotMatrix',
          'states': states,
          'legendText': ?legendText,
        },
      GlanceArcGaugeSpec(
        :final value,
        :final maxValue,
        :final centerText,
        :final chipText,
        :final chipWarning,
      ) =>
        <String, Object?>{
          'type': 'arcGauge',
          'value': value,
          'maxValue': maxValue,
          'centerText': centerText,
          'chipText': ?chipText,
          'chipWarning': chipWarning,
        },
      GlanceCourseDotsSpec(
        :final courseKeys,
        :final extraCount,
        :final badgeText,
      ) =>
        <String, Object?>{
          'type': 'courseDots',
          'courseKeys': courseKeys,
          'extraCount': extraCount,
          'badgeText': ?badgeText,
        },
      GlancePulseSpec(:final online, :final statusLabel, :final ratio) =>
        <String, Object?>{
          'type': 'pulse',
          'online': online,
          'statusLabel': statusLabel,
          'ratio': ?ratio,
        },
      GlanceEventBadgeSpec(
        :final topLabel,
        :final mainLabel,
        :final chipLabel,
        :final highlight,
      ) =>
        <String, Object?>{
          'type': 'eventBadge',
          'topLabel': topLabel,
          'mainLabel': mainLabel,
          'chipLabel': ?chipLabel,
          'highlight': highlight,
        },
      GlanceChipsSpec(:final chips, :final headerChip) => <String, Object?>{
        'type': 'chips',
        'chips': chips,
        'headerChip': ?headerChip,
      },
    };
  }

  static GlanceVisualSpec? _decodeVisualSpec(Object? raw) {
    if (raw is! Map<String, Object?>) return null;
    double? asDouble(Object? v) => v is num ? v.toDouble() : null;
    List<String>? asStringList(Object? v) {
      if (v is! List<Object?>) return null;
      return <String>[
        for (final item in v)
          if (item is String) item,
      ];
    }

    switch (raw['type']) {
      case 'sparkline':
        final rawPoints = raw['points'];
        if (rawPoints is! List<Object?>) return null;
        final points = <double>[
          for (final p in rawPoints)
            if (p is num) p.toDouble(),
        ];
        return GlanceSparklineSpec(
          points: points,
          warningThreshold: asDouble(raw['warningThreshold']),
          isWarning: raw['isWarning'] == true,
        );
      case 'thresholdBar':
        final value = asDouble(raw['value']);
        final maxValue = asDouble(raw['maxValue']);
        final warningThreshold = asDouble(raw['warningThreshold']);
        if (value == null || maxValue == null || warningThreshold == null) {
          return null;
        }
        return GlanceThresholdBarSpec(
          value: value,
          maxValue: maxValue,
          warningThreshold: warningThreshold,
          cautionThreshold: asDouble(raw['cautionThreshold']),
          isWarning: raw['isWarning'] == true,
        );
      case 'donut':
        final ratio = asDouble(raw['ratio']);
        final centerLabel = raw['centerLabel'];
        if (ratio == null || centerLabel is! String) return null;
        return GlanceDonutSpec(
          ratio: ratio,
          centerLabel: centerLabel,
          tone: raw['tone'] as String?,
        );
      case 'multiBar':
        final rawItems = raw['items'];
        if (rawItems is! List<Object?>) return null;
        final items = <GlanceBarItem>[];
        for (final entry in rawItems) {
          if (entry is! Map<String, Object?>) continue;
          final label = entry['label'];
          final ratio = asDouble(entry['ratio']);
          final valueLabel = entry['valueLabel'];
          if (label is String && ratio != null && valueLabel is String) {
            items.add(
              GlanceBarItem(label: label, ratio: ratio, valueLabel: valueLabel),
            );
          }
        }
        return GlanceMultiBarSpec(
          items: items,
          badgeText: raw['badgeText'] as String?,
        );
      case 'dotMatrix':
        final states = asStringList(raw['states']);
        if (states == null) return null;
        return GlanceDotMatrixSpec(
          states: states,
          legendText: raw['legendText'] as String?,
        );
      case 'arcGauge':
        final value = asDouble(raw['value']);
        final maxValue = asDouble(raw['maxValue']);
        final centerText = raw['centerText'];
        if (value == null || maxValue == null || centerText is! String) {
          return null;
        }
        return GlanceArcGaugeSpec(
          value: value,
          maxValue: maxValue,
          centerText: centerText,
          chipText: raw['chipText'] as String?,
          chipWarning: raw['chipWarning'] == true,
        );
      case 'courseDots':
        final courseKeys = asStringList(raw['courseKeys']);
        if (courseKeys == null) return null;
        return GlanceCourseDotsSpec(
          courseKeys: courseKeys,
          extraCount: (raw['extraCount'] as num?)?.toInt() ?? 0,
          badgeText: raw['badgeText'] as String?,
        );
      case 'pulse':
        final statusLabel = raw['statusLabel'];
        if (statusLabel is! String) return null;
        return GlancePulseSpec(
          online: raw['online'] == true,
          statusLabel: statusLabel,
          ratio: asDouble(raw['ratio']),
        );
      case 'eventBadge':
        final topLabel = raw['topLabel'];
        final mainLabel = raw['mainLabel'];
        if (topLabel is! String || mainLabel is! String) return null;
        return GlanceEventBadgeSpec(
          topLabel: topLabel,
          mainLabel: mainLabel,
          chipLabel: raw['chipLabel'] as String?,
          highlight: raw['highlight'] == true,
        );
      case 'chips':
        final chips = asStringList(raw['chips']);
        if (chips == null) return null;
        return GlanceChipsSpec(
          chips: chips,
          headerChip: raw['headerChip'] as String?,
        );
      default:
        return null;
    }
  }
}
