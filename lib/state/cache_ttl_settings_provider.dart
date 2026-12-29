import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:thukit/core.dart';

import '../core/refresh_policy.dart';
import '../data/app_storage_layout.dart';
import 'thukit_client_provider.dart';

/// Relative path under [AppStorageLayout.root] where the user's configured
/// [CacheTtlConfig] is stored as JSON.
const String kCacheTtlConfigRelativePath = 'local/app/cache_ttl_config.json';

/// Relative path under [AppStorageLayout.root] where per-service startup
/// auto-refresh switches are stored as JSON.
const String kCacheAutoRefreshRelativePath =
    'local/app/cache_auto_refresh.json';

/// Minimum TTL accepted by the Rust runtime (1 minute).
const int kMinCacheTtlSecs = 60;

/// Minimum stale offline retention window (1 hour).
const int kMinStaleRetentionSecs = 3600;

/// Maximum TTL accepted by the Rust runtime (365 days).
const int kMaxCacheTtlSecs = 365 * 24 * 3600;

const int _min = 60;
const int _hour = 3600;
const int _day = 24 * 3600;

/// Built-in global cache strategy presets.
enum CachePolicyPreset {
  realtime('实时优先', '高频自动更新，数据始终接近实时，适合 Wi-Fi 环境'),
  balanced('智能均衡', '冷启动秒开缓存，后台按需静默刷新（推荐）'),
  powerSaver('省电省流', '延长大部分功能缓存时长，减少后台网络请求'),
  offlineFirst('离线优先', '超长离线保留与缓存周期，适合弱网或频繁离线场景');

  const CachePolicyPreset(this.label, this.description);

  final String label;
  final String description;
}

/// Default per-category cache TTLs matching `thukit`'s built-in defaults for
/// the 7 core categories plus sensible granular defaults for every campus module.
const CacheTtlConfig defaultCacheTtlConfig = CacheTtlConfig(
  scheduleSecs: 7 * _day,
  gradesSecs: 3 * _day,
  examsSecs: 3 * _day,
  coursesSecs: 7 * _day,
  announcementsSecs: 2 * _hour,
  liveBalanceSecs: 1 * _hour,
  transactionsSecs: 2 * _hour,
  overviewSecs: 10 * _min,
  newsSecs: 30 * _min,
  newsDetailSecs: 7 * _day,
  libraryAreasSecs: 7 * _day,
  classroomBuildingsSecs: 7 * _day,
  electricityRemainderSecs: 1 * _hour,
  electricityHistorySecs: 24 * _hour,
  campusCardAccountSecs: 1 * _hour,
  campusCardTransactionsSecs: 2 * _hour,
  hallSecs: 30 * _min,
  careerSecs: 30 * _min,
  libraryTrafficSecs: 5 * _min,
  discoverLibSecs: 30 * _min,
  cloudSecs: 30 * _min,
  yuketangSecs: 30 * _min,
  mailSecs: 5 * _min,
  sportsSecs: 10 * _min,
  staleRetentionSecs: 30 * _day,
);

/// Returns a complete [CacheTtlConfig] tuned for [preset].
CacheTtlConfig cacheTtlConfigForPreset(CachePolicyPreset preset) {
  switch (preset) {
    case CachePolicyPreset.realtime:
      return const CacheTtlConfig(
        scheduleSecs: 6 * _hour,
        gradesSecs: 6 * _hour,
        examsSecs: 6 * _hour,
        coursesSecs: 1 * _day,
        announcementsSecs: 15 * _min,
        liveBalanceSecs: 5 * _min,
        transactionsSecs: 15 * _min,
        overviewSecs: 3 * _min,
        newsSecs: 10 * _min,
        newsDetailSecs: 1 * _day,
        libraryAreasSecs: 1 * _day,
        classroomBuildingsSecs: 1 * _day,
        electricityRemainderSecs: 10 * _min,
        electricityHistorySecs: 6 * _hour,
        campusCardAccountSecs: 5 * _min,
        campusCardTransactionsSecs: 15 * _min,
        hallSecs: 15 * _min,
        careerSecs: 15 * _min,
        libraryTrafficSecs: 2 * _min,
        discoverLibSecs: 15 * _min,
        cloudSecs: 15 * _min,
        yuketangSecs: 15 * _min,
        mailSecs: 2 * _min,
        sportsSecs: 5 * _min,
        staleRetentionSecs: 14 * _day,
      );
    case CachePolicyPreset.balanced:
      return defaultCacheTtlConfig;
    case CachePolicyPreset.powerSaver:
      return const CacheTtlConfig(
        scheduleSecs: 14 * _day,
        gradesSecs: 7 * _day,
        examsSecs: 7 * _day,
        coursesSecs: 14 * _day,
        announcementsSecs: 6 * _hour,
        liveBalanceSecs: 6 * _hour,
        transactionsSecs: 12 * _hour,
        overviewSecs: 30 * _min,
        newsSecs: 2 * _hour,
        newsDetailSecs: 14 * _day,
        libraryAreasSecs: 14 * _day,
        classroomBuildingsSecs: 14 * _day,
        electricityRemainderSecs: 6 * _hour,
        electricityHistorySecs: 3 * _day,
        campusCardAccountSecs: 3 * _hour,
        campusCardTransactionsSecs: 12 * _hour,
        hallSecs: 6 * _hour,
        careerSecs: 6 * _hour,
        libraryTrafficSecs: 15 * _min,
        discoverLibSecs: 6 * _hour,
        cloudSecs: 6 * _hour,
        yuketangSecs: 6 * _hour,
        mailSecs: 30 * _min,
        sportsSecs: 1 * _hour,
        staleRetentionSecs: 90 * _day,
      );
    case CachePolicyPreset.offlineFirst:
      return const CacheTtlConfig(
        scheduleSecs: 30 * _day,
        gradesSecs: 30 * _day,
        examsSecs: 14 * _day,
        coursesSecs: 30 * _day,
        announcementsSecs: 24 * _hour,
        liveBalanceSecs: 12 * _hour,
        transactionsSecs: 24 * _hour,
        overviewSecs: 2 * _hour,
        newsSecs: 12 * _hour,
        newsDetailSecs: 30 * _day,
        libraryAreasSecs: 30 * _day,
        classroomBuildingsSecs: 30 * _day,
        electricityRemainderSecs: 12 * _hour,
        electricityHistorySecs: 7 * _day,
        campusCardAccountSecs: 12 * _hour,
        campusCardTransactionsSecs: 24 * _hour,
        hallSecs: 24 * _hour,
        careerSecs: 24 * _hour,
        libraryTrafficSecs: 1 * _hour,
        discoverLibSecs: 24 * _hour,
        cloudSecs: 24 * _hour,
        yuketangSecs: 24 * _hour,
        mailSecs: 2 * _hour,
        sportsSecs: 6 * _hour,
        staleRetentionSecs: 365 * _day,
      );
  }
}

/// Fills any missing (`null`) fields with [defaultCacheTtlConfig] values and
/// clamps every field to `[kMinCacheTtlSecs, kMaxCacheTtlSecs]`.
CacheTtlConfig normalizeCacheTtlConfig(CacheTtlConfig config) {
  int clampField(int? value, int fallback) {
    final effective = value ?? fallback;
    if (effective < kMinCacheTtlSecs) return kMinCacheTtlSecs;
    if (effective > kMaxCacheTtlSecs) return kMaxCacheTtlSecs;
    return effective;
  }

  int? clampOptional(int? value) {
    if (value == null) return null;
    if (value < kMinCacheTtlSecs) return kMinCacheTtlSecs;
    if (value > kMaxCacheTtlSecs) return kMaxCacheTtlSecs;
    return value;
  }

  int? clampOptionalStale(int? value) {
    if (value == null) return null;
    if (value < kMinStaleRetentionSecs) return kMinStaleRetentionSecs;
    if (value > kMaxCacheTtlSecs) return kMaxCacheTtlSecs;
    return value;
  }

  return CacheTtlConfig(
    scheduleSecs: clampField(
      config.scheduleSecs,
      defaultCacheTtlConfig.scheduleSecs!,
    ),
    gradesSecs: clampField(
      config.gradesSecs,
      defaultCacheTtlConfig.gradesSecs!,
    ),
    examsSecs: clampField(
      config.examsSecs,
      defaultCacheTtlConfig.examsSecs!,
    ),
    coursesSecs: clampField(
      config.coursesSecs,
      defaultCacheTtlConfig.coursesSecs!,
    ),
    announcementsSecs: clampField(
      config.announcementsSecs,
      defaultCacheTtlConfig.announcementsSecs!,
    ),
    liveBalanceSecs: clampField(
      config.liveBalanceSecs,
      defaultCacheTtlConfig.liveBalanceSecs!,
    ),
    transactionsSecs: clampField(
      config.transactionsSecs,
      defaultCacheTtlConfig.transactionsSecs!,
    ),
    overviewSecs: clampOptional(config.overviewSecs),
    newsSecs: clampOptional(config.newsSecs),
    newsDetailSecs: clampOptional(config.newsDetailSecs),
    libraryAreasSecs: clampOptional(config.libraryAreasSecs),
    classroomBuildingsSecs: clampOptional(config.classroomBuildingsSecs),
    electricityRemainderSecs: clampOptional(config.electricityRemainderSecs),
    electricityHistorySecs: clampOptional(config.electricityHistorySecs),
    campusCardAccountSecs: clampOptional(config.campusCardAccountSecs),
    campusCardTransactionsSecs: clampOptional(config.campusCardTransactionsSecs),
    hallSecs: clampOptional(config.hallSecs),
    careerSecs: clampOptional(config.careerSecs),
    libraryTrafficSecs: clampOptional(config.libraryTrafficSecs),
    discoverLibSecs: clampOptional(config.discoverLibSecs),
    cloudSecs: clampOptional(config.cloudSecs),
    yuketangSecs: clampOptional(config.yuketangSecs),
    mailSecs: clampOptional(config.mailSecs),
    sportsSecs: clampOptional(config.sportsSecs),
    staleRetentionSecs: clampOptionalStale(config.staleRetentionSecs),
  );
}

extension CacheTtlConfigCopyWith on CacheTtlConfig {
  CacheTtlConfig copyWith({
    int? scheduleSecs,
    int? gradesSecs,
    int? examsSecs,
    int? coursesSecs,
    int? announcementsSecs,
    int? liveBalanceSecs,
    int? transactionsSecs,
    int? overviewSecs,
    int? newsSecs,
    int? newsDetailSecs,
    int? libraryAreasSecs,
    int? classroomBuildingsSecs,
    int? electricityRemainderSecs,
    int? electricityHistorySecs,
    int? campusCardAccountSecs,
    int? campusCardTransactionsSecs,
    int? hallSecs,
    int? careerSecs,
    int? libraryTrafficSecs,
    int? discoverLibSecs,
    int? cloudSecs,
    int? yuketangSecs,
    int? mailSecs,
    int? sportsSecs,
    int? staleRetentionSecs,
  }) {
    return CacheTtlConfig(
      scheduleSecs: scheduleSecs ?? this.scheduleSecs,
      gradesSecs: gradesSecs ?? this.gradesSecs,
      examsSecs: examsSecs ?? this.examsSecs,
      coursesSecs: coursesSecs ?? this.coursesSecs,
      announcementsSecs: announcementsSecs ?? this.announcementsSecs,
      liveBalanceSecs: liveBalanceSecs ?? this.liveBalanceSecs,
      transactionsSecs: transactionsSecs ?? this.transactionsSecs,
      overviewSecs: overviewSecs ?? this.overviewSecs,
      newsSecs: newsSecs ?? this.newsSecs,
      newsDetailSecs: newsDetailSecs ?? this.newsDetailSecs,
      libraryAreasSecs: libraryAreasSecs ?? this.libraryAreasSecs,
      classroomBuildingsSecs:
          classroomBuildingsSecs ?? this.classroomBuildingsSecs,
      electricityRemainderSecs:
          electricityRemainderSecs ?? this.electricityRemainderSecs,
      electricityHistorySecs:
          electricityHistorySecs ?? this.electricityHistorySecs,
      campusCardAccountSecs:
          campusCardAccountSecs ?? this.campusCardAccountSecs,
      campusCardTransactionsSecs:
          campusCardTransactionsSecs ?? this.campusCardTransactionsSecs,
      hallSecs: hallSecs ?? this.hallSecs,
      careerSecs: careerSecs ?? this.careerSecs,
      libraryTrafficSecs: libraryTrafficSecs ?? this.libraryTrafficSecs,
      discoverLibSecs: discoverLibSecs ?? this.discoverLibSecs,
      cloudSecs: cloudSecs ?? this.cloudSecs,
      yuketangSecs: yuketangSecs ?? this.yuketangSecs,
      mailSecs: mailSecs ?? this.mailSecs,
      sportsSecs: sportsSecs ?? this.sportsSecs,
      staleRetentionSecs: staleRetentionSecs ?? this.staleRetentionSecs,
    );
  }
}

Map<String, dynamic> cacheTtlConfigToJson(CacheTtlConfig config) {
  final normalized = normalizeCacheTtlConfig(config);
  return <String, dynamic>{
    'scheduleSecs': normalized.scheduleSecs,
    'gradesSecs': normalized.gradesSecs,
    'examsSecs': normalized.examsSecs,
    'coursesSecs': normalized.coursesSecs,
    'announcementsSecs': normalized.announcementsSecs,
    'liveBalanceSecs': normalized.liveBalanceSecs,
    'transactionsSecs': normalized.transactionsSecs,
    'overviewSecs': normalized.overviewSecs,
    'newsSecs': normalized.newsSecs,
    'newsDetailSecs': normalized.newsDetailSecs,
    'libraryAreasSecs': normalized.libraryAreasSecs,
    'classroomBuildingsSecs': normalized.classroomBuildingsSecs,
    'electricityRemainderSecs': normalized.electricityRemainderSecs,
    'electricityHistorySecs': normalized.electricityHistorySecs,
    'campusCardAccountSecs': normalized.campusCardAccountSecs,
    'campusCardTransactionsSecs': normalized.campusCardTransactionsSecs,
    'hallSecs': normalized.hallSecs,
    'careerSecs': normalized.careerSecs,
    'libraryTrafficSecs': normalized.libraryTrafficSecs,
    'discoverLibSecs': normalized.discoverLibSecs,
    'cloudSecs': normalized.cloudSecs,
    'yuketangSecs': normalized.yuketangSecs,
    'mailSecs': normalized.mailSecs,
    'sportsSecs': normalized.sportsSecs,
    'staleRetentionSecs': normalized.staleRetentionSecs,
  };
}

CacheTtlConfig cacheTtlConfigFromJson(Map<String, dynamic> json) {
  int? readInt(String key) {
    final raw = json[key];
    if (raw is int) return raw;
    if (raw is num) return raw.toInt();
    return null;
  }

  return normalizeCacheTtlConfig(
    CacheTtlConfig(
      scheduleSecs: readInt('scheduleSecs'),
      gradesSecs: readInt('gradesSecs'),
      examsSecs: readInt('examsSecs'),
      coursesSecs: readInt('coursesSecs'),
      announcementsSecs: readInt('announcementsSecs'),
      liveBalanceSecs: readInt('liveBalanceSecs'),
      transactionsSecs: readInt('transactionsSecs'),
      overviewSecs: readInt('overviewSecs'),
      newsSecs: readInt('newsSecs'),
      newsDetailSecs: readInt('newsDetailSecs'),
      libraryAreasSecs: readInt('libraryAreasSecs'),
      classroomBuildingsSecs: readInt('classroomBuildingsSecs'),
      electricityRemainderSecs: readInt('electricityRemainderSecs'),
      electricityHistorySecs: readInt('electricityHistorySecs'),
      campusCardAccountSecs: readInt('campusCardAccountSecs'),
      campusCardTransactionsSecs: readInt('campusCardTransactionsSecs'),
      hallSecs: readInt('hallSecs'),
      careerSecs: readInt('careerSecs'),
      libraryTrafficSecs: readInt('libraryTrafficSecs'),
      discoverLibSecs: readInt('discoverLibSecs'),
      cloudSecs: readInt('cloudSecs'),
      yuketangSecs: readInt('yuketangSecs'),
      mailSecs: readInt('mailSecs'),
      sportsSecs: readInt('sportsSecs'),
      staleRetentionSecs: readInt('staleRetentionSecs'),
    ),
  );
}

/// Synchronizes [config] and optional [autoRefresh] toggles into Flutter's
/// [ServiceRefreshCoordinator] so client-side Soft-TTL & startup refresh rules
/// match the user's configured cache policies.
void syncCachePolicyToRefreshCoordinator(
  CacheTtlConfig config, {
  Map<String, bool>? autoRefresh,
}) {
  final n = normalizeCacheTtlConfig(config);
  final d = defaultCacheTtlConfig;
  final softOverrides = <String, Duration>{
    'overview': Duration(seconds: n.overviewSecs ?? d.overviewSecs!),
    'schedule': Duration(seconds: n.scheduleSecs ?? d.scheduleSecs!),
    'grades': Duration(seconds: n.gradesSecs ?? d.gradesSecs!),
    'exams': Duration(seconds: n.examsSecs ?? d.examsSecs!),
    'learn': Duration(seconds: n.coursesSecs ?? d.coursesSecs!),
    'learn_announcements': Duration(
      seconds: n.announcementsSecs ?? d.announcementsSecs!,
    ),
    'info': Duration(seconds: n.newsSecs ?? n.announcementsSecs ?? d.newsSecs!),
    'library': Duration(
      seconds: n.libraryAreasSecs ?? n.coursesSecs ?? d.libraryAreasSecs!,
    ),
    'library_traffic': Duration(
      seconds: n.libraryTrafficSecs ?? d.libraryTrafficSecs!,
    ),
    'classroom': Duration(
      seconds:
          n.classroomBuildingsSecs ?? n.coursesSecs ?? d.classroomBuildingsSecs!,
    ),
    'electricity': Duration(
      seconds:
          n.electricityRemainderSecs ??
          n.liveBalanceSecs ??
          d.electricityRemainderSecs!,
    ),
    'campus_card': Duration(
      seconds:
          n.campusCardAccountSecs ??
          n.liveBalanceSecs ??
          d.campusCardAccountSecs!,
    ),
    'hall': Duration(seconds: n.hallSecs ?? d.hallSecs!),
    'career': Duration(seconds: n.careerSecs ?? d.careerSecs!),
    'cloud': Duration(seconds: n.cloudSecs ?? d.cloudSecs!),
  };
  ServiceRefreshCoordinator.instance.applyUserOverrides(
    softTtlOverrides: softOverrides,
    autoRefreshOverrides: autoRefresh ?? const <String, bool>{},
  );
}

/// Resolves the JSON file backing persisted [CacheTtlConfig] inside [layout].
File cacheTtlConfigFileForLayout(AppStorageLayout layout) =>
    layout.resolveRelativeFile(kCacheTtlConfigRelativePath);

File _autoRefreshFileForLayout(AppStorageLayout layout) =>
    layout.resolveRelativeFile(kCacheAutoRefreshRelativePath);

/// Loads persisted [CacheTtlConfig] from [layout], returning `null` if no file
/// exists or the file cannot be parsed.
Future<CacheTtlConfig?> loadPersistedCacheTtlConfig(
  AppStorageLayout layout,
) async {
  try {
    final file = cacheTtlConfigFileForLayout(layout);
    if (!await file.exists()) return null;
    final raw = await file.readAsString();
    final decoded = jsonDecode(raw);
    if (decoded is! Map<String, dynamic>) return null;
    return cacheTtlConfigFromJson(decoded);
  } on Object {
    return null;
  }
}

/// Loads persisted per-service startup auto-refresh switches.
Future<Map<String, bool>> loadPersistedAutoRefreshConfig(
  AppStorageLayout layout,
) async {
  try {
    final file = _autoRefreshFileForLayout(layout);
    if (!await file.exists()) return const <String, bool>{};
    final raw = await file.readAsString();
    final decoded = jsonDecode(raw);
    if (decoded is! Map<String, dynamic>) return const <String, bool>{};
    return <String, bool>{
      for (final entry in decoded.entries)
        if (entry.value is bool) entry.key: entry.value as bool,
    };
  } on Object {
    return const <String, bool>{};
  }
}

/// Saves [config] as JSON inside [layout].
Future<void> savePersistedCacheTtlConfig(
  AppStorageLayout layout,
  CacheTtlConfig config,
) async {
  final file = cacheTtlConfigFileForLayout(layout);
  await _atomicWriteJson(file, cacheTtlConfigToJson(config));
}

/// Saves per-service startup auto-refresh toggles inside [layout].
Future<void> savePersistedAutoRefreshConfig(
  AppStorageLayout layout,
  Map<String, bool> autoRefresh,
) async {
  final file = _autoRefreshFileForLayout(layout);
  await _atomicWriteJson(file, autoRefresh);
}

Future<void> _atomicWriteJson(File file, Map<String, dynamic> payload) async {
  await file.parent.create(recursive: true);
  final encoded = const JsonEncoder.withIndent('  ').convert(payload);
  final tempFile = File('${file.path}.tmp');
  try {
    await tempFile.writeAsString('$encoded\n', flush: true);
    await tempFile.rename(file.path);
  } on Object {
    if (await tempFile.exists()) {
      try {
        await tempFile.delete();
      } on Object {
        // Best-effort cleanup of temp file.
      }
    }
    await file.writeAsString('$encoded\n', flush: true);
  }
}

/// Best-effort helper invoked during [thuKitClientProvider] startup to apply
/// any persisted [CacheTtlConfig] and auto-refresh overrides before the first
/// SDK request runs.
Future<void> applyPersistedCacheTtlConfigIfPresent(
  ThuKitClient client,
  AppStorageLayout layout,
) async {
  final persisted = await loadPersistedCacheTtlConfig(layout);
  final autoRefresh = await loadPersistedAutoRefreshConfig(layout);
  final effective = normalizeCacheTtlConfig(persisted ?? defaultCacheTtlConfig);
  syncCachePolicyToRefreshCoordinator(effective, autoRefresh: autoRefresh);
  // Always push the effective TTL config (persisted or balanced defaults) to
  // Rust so Flutter's ServiceRefreshCoordinator and Rust's LocalReadHub /
  // ServiceCache share the exact same freshness windows on cold start.
  try {
    await client.setCacheTtlConfig(effective);
  } on Object {
    // Best-effort: never block client creation if TTL application fails.
  }
}

/// Formats a TTL duration in seconds into a concise Chinese label for UI.
String formatCacheTtlDuration(int seconds) {
  if (seconds <= 0) return '0秒';
  if (seconds % (24 * 3600) == 0) {
    return '${seconds ~/ (24 * 3600)}天';
  }
  if (seconds % 3600 == 0) {
    return '${seconds ~/ 3600}小时';
  }
  if (seconds % 60 == 0) {
    return '${seconds ~/ 60}分钟';
  }
  final days = seconds ~/ (24 * 3600);
  final hours = (seconds % (24 * 3600)) ~/ 3600;
  final minutes = (seconds % 3600) ~/ 60;
  final secs = seconds % 60;
  final parts = <String>[
    if (days > 0) '$days天',
    if (hours > 0) '$hours小时',
    if (minutes > 0) '$minutes分钟',
    if (secs > 0) '$secs秒',
  ];
  return parts.join();
}

/// Formats byte count into human-readable storage size (`12.4 KB`, `3.2 MB`).
String formatCacheByteSize(int bytes) {
  if (bytes <= 0) return '0 B';
  if (bytes < 1024) return '$bytes B';
  if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
  return '${(bytes / (1024 * 1024)).toStringAsFixed(2)} MB';
}

/// Snapshot of local disk & memory cache usage.
@immutable
class CacheDiskStats {
  const CacheDiskStats({
    required this.fileCount,
    required this.totalBytes,
    required this.memoryEntries,
  });

  final int fileCount;
  final int totalBytes;
  final int memoryEntries;
}

/// Manages user-configured per-category cache TTLs, persisting changes to
/// [AppStorageLayout] and applying them live to both [ThuKitClient] and
/// [ServiceRefreshCoordinator].
class CacheTtlSettingsController extends AsyncNotifier<CacheTtlConfig> {
  Future<AppStorageLayout?> _resolveLayout() async {
    if (kIsWeb) return null;
    try {
      final resolveSupportDir = ref.read(thuKitSupportDirectoryProvider);
      final dir = await resolveSupportDir();
      return AppStorageLayout(dir);
    } on Object {
      return null;
    }
  }

  Future<ThuKitClient?> _resolveAvailableClient() async {
    final current = ref.read(thuKitClientProvider);
    if (current.hasValue) {
      return current.requireValue;
    }
    if (current.hasError) {
      return null;
    }
    try {
      return await ref.read(thuKitClientProvider.future);
    } on Object {
      return null;
    }
  }

  Future<CacheTtlConfig> _applyToClientBestEffort(CacheTtlConfig config) async {
    final client = await _resolveAvailableClient();
    if (client == null) return config;
    try {
      final applied = await client.setCacheTtlConfig(config);
      return normalizeCacheTtlConfig(applied);
    } on Object {
      return config;
    }
  }

  @override
  Future<CacheTtlConfig> build() async {
    final layout = await _resolveLayout();
    final persisted = layout == null
        ? null
        : await loadPersistedCacheTtlConfig(layout);
    final autoRefresh = layout == null
        ? const <String, bool>{}
        : await loadPersistedAutoRefreshConfig(layout);
    final loaded = normalizeCacheTtlConfig(persisted ?? defaultCacheTtlConfig);
    syncCachePolicyToRefreshCoordinator(loaded, autoRefresh: autoRefresh);
    if (!ref.mounted) return loaded;
    return _applyToClientBestEffort(loaded);
  }

  /// Persists [next] to disk and applies it live to [ThuKitClient] and
  /// [ServiceRefreshCoordinator].
  Future<CacheTtlConfig> updateConfig(CacheTtlConfig next) async {
    final normalized = normalizeCacheTtlConfig(next);
    final layout = await _resolveLayout();
    Map<String, bool> autoRefresh = const <String, bool>{};
    if (layout != null) {
      await savePersistedCacheTtlConfig(layout, normalized);
      autoRefresh = await loadPersistedAutoRefreshConfig(layout);
    }
    syncCachePolicyToRefreshCoordinator(normalized, autoRefresh: autoRefresh);
    final applied = await _applyToClientBestEffort(normalized);
    if (ref.mounted) {
      state = AsyncData(applied);
    }
    return applied;
  }

  /// Applies a global [CachePolicyPreset].
  Future<CacheTtlConfig> applyPreset(CachePolicyPreset preset) =>
      updateConfig(cacheTtlConfigForPreset(preset));

  /// Restores [defaultCacheTtlConfig], persists it, and applies it live.
  Future<CacheTtlConfig> resetToDefaults() =>
      updateConfig(defaultCacheTtlConfig);

  /// Clears all local data caches (keeping auth/session & preferences intact)
  /// and refreshes [cacheDiskStatsProvider].
  Future<int> clearAllLocalCache() async {
    final client = await _resolveAvailableClient();
    if (client == null) return 0;
    final removed = await client.clearLocalCache();
    ref.invalidate(cacheDiskStatsProvider);
    return removed;
  }
}

final cacheTtlSettingsProvider =
    AsyncNotifierProvider<CacheTtlSettingsController, CacheTtlConfig>(
      CacheTtlSettingsController.new,
    );

/// Manages per-service startup auto-refresh switches.
class CacheAutoRefreshController extends AsyncNotifier<Map<String, bool>> {
  Future<AppStorageLayout?> _resolveLayout() async {
    if (kIsWeb) return null;
    try {
      final resolveSupportDir = ref.read(thuKitSupportDirectoryProvider);
      final dir = await resolveSupportDir();
      return AppStorageLayout(dir);
    } on Object {
      return null;
    }
  }

  @override
  Future<Map<String, bool>> build() async {
    final layout = await _resolveLayout();
    if (layout == null) return const <String, bool>{};
    return loadPersistedAutoRefreshConfig(layout);
  }

  Future<void> setServiceAutoRefresh(String serviceId, bool enabled) async {
    final current = Map<String, bool>.from(
      state.asData?.value ?? const <String, bool>{},
    );
    current[serviceId] = enabled;
    final layout = await _resolveLayout();
    if (layout != null) {
      await savePersistedAutoRefreshConfig(layout, current);
    }
    final ttl =
        ref.read(cacheTtlSettingsProvider).asData?.value ??
        defaultCacheTtlConfig;
    syncCachePolicyToRefreshCoordinator(ttl, autoRefresh: current);
    if (ref.mounted) {
      state = AsyncData(current);
    }
  }

  Future<void> resetAll() async {
    final layout = await _resolveLayout();
    if (layout != null) {
      await savePersistedAutoRefreshConfig(layout, const <String, bool>{});
    }
    final ttl =
        ref.read(cacheTtlSettingsProvider).asData?.value ??
        defaultCacheTtlConfig;
    syncCachePolicyToRefreshCoordinator(ttl, autoRefresh: const <String, bool>{});
    if (ref.mounted) {
      state = const AsyncData(<String, bool>{});
    }
  }
}

final cacheAutoRefreshSettingsProvider =
    AsyncNotifierProvider<CacheAutoRefreshController, Map<String, bool>>(
      CacheAutoRefreshController.new,
    );

/// Reads local disk & memory cache statistics from [ThuKitClient].
final cacheDiskStatsProvider = FutureProvider.autoDispose<CacheDiskStats>((
  ref,
) async {
  final client = await ref.watch(thuKitClientProvider.future);
  final map = await client.getCacheStats();
  return CacheDiskStats(
    fileCount: (map['file_count'] as num?)?.toInt() ?? 0,
    totalBytes: (map['total_bytes'] as num?)?.toInt() ?? 0,
    memoryEntries: (map['memory_entries'] as num?)?.toInt() ?? 0,
  );
});
