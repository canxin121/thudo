import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:thukit/core.dart';

import '../data/app_storage_layout.dart';
import 'thukit_client_provider.dart';

/// Relative path under [AppStorageLayout.root] where the user's configured
/// [CacheTtlConfig] is stored as JSON.
const String kCacheTtlConfigRelativePath = 'local/app/cache_ttl_config.json';

/// Minimum TTL accepted by the Rust runtime (1 minute).
const int kMinCacheTtlSecs = 60;

/// Maximum TTL accepted by the Rust runtime (365 days).
const int kMaxCacheTtlSecs = 365 * 24 * 3600;

/// Default per-category cache TTLs matching `thukit`'s built-in defaults:
/// - schedule: 7 days
/// - grades: 3 days
/// - exams: 3 days
/// - courses: 7 days
/// - announcements: 2 hours
/// - liveBalance: 1 hour
/// - transactions: 2 hours
const CacheTtlConfig defaultCacheTtlConfig = CacheTtlConfig(
  scheduleSecs: 7 * 24 * 3600,
  gradesSecs: 3 * 24 * 3600,
  examsSecs: 3 * 24 * 3600,
  coursesSecs: 7 * 24 * 3600,
  announcementsSecs: 2 * 3600,
  liveBalanceSecs: 1 * 3600,
  transactionsSecs: 2 * 3600,
);

/// Fills any missing (`null`) fields with [defaultCacheTtlConfig] values and
/// clamps every field to `[kMinCacheTtlSecs, kMaxCacheTtlSecs]`.
CacheTtlConfig normalizeCacheTtlConfig(CacheTtlConfig config) {
  int clampField(int? value, int fallback) {
    final effective = value ?? fallback;
    if (effective < kMinCacheTtlSecs) return kMinCacheTtlSecs;
    if (effective > kMaxCacheTtlSecs) return kMaxCacheTtlSecs;
    return effective;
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
  }) {
    return CacheTtlConfig(
      scheduleSecs: scheduleSecs ?? this.scheduleSecs,
      gradesSecs: gradesSecs ?? this.gradesSecs,
      examsSecs: examsSecs ?? this.examsSecs,
      coursesSecs: coursesSecs ?? this.coursesSecs,
      announcementsSecs: announcementsSecs ?? this.announcementsSecs,
      liveBalanceSecs: liveBalanceSecs ?? this.liveBalanceSecs,
      transactionsSecs: transactionsSecs ?? this.transactionsSecs,
    );
  }
}

/// Serializes [CacheTtlConfig] into a JSON-compatible map.
Map<String, dynamic> cacheTtlConfigToJson(CacheTtlConfig config) {
  final normalized = normalizeCacheTtlConfig(config);
  return <String, dynamic>{
    'version': 1,
    'scheduleSecs': normalized.scheduleSecs,
    'gradesSecs': normalized.gradesSecs,
    'examsSecs': normalized.examsSecs,
    'coursesSecs': normalized.coursesSecs,
    'announcementsSecs': normalized.announcementsSecs,
    'liveBalanceSecs': normalized.liveBalanceSecs,
    'transactionsSecs': normalized.transactionsSecs,
  };
}

/// Parses [CacheTtlConfig] from a JSON map, filling any missing/invalid fields
/// with [defaultCacheTtlConfig] values.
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
    ),
  );
}

/// Resolves the JSON file backing persisted [CacheTtlConfig] inside [layout].
File cacheTtlConfigFileForLayout(AppStorageLayout layout) =>
    layout.resolveRelativeFile(kCacheTtlConfigRelativePath);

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

/// Saves [config] as JSON inside [layout].
Future<void> savePersistedCacheTtlConfig(
  AppStorageLayout layout,
  CacheTtlConfig config,
) async {
  final file = cacheTtlConfigFileForLayout(layout);
  await file.parent.create(recursive: true);
  final encoded = const JsonEncoder.withIndent(
    '  ',
  ).convert(cacheTtlConfigToJson(config));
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
/// any persisted [CacheTtlConfig] before the first SDK request runs.
Future<void> applyPersistedCacheTtlConfigIfPresent(
  ThuKitClient client,
  AppStorageLayout layout,
) async {
  final persisted = await loadPersistedCacheTtlConfig(layout);
  if (persisted == null) return;
  try {
    await client.setCacheTtlConfig(persisted);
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

/// Manages user-configured per-category cache TTLs, persisting changes to
/// [AppStorageLayout] and applying them live to [ThuKitClient].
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
    final loaded = normalizeCacheTtlConfig(persisted ?? defaultCacheTtlConfig);
    if (!ref.mounted) return loaded;
    return _applyToClientBestEffort(loaded);
  }

  /// Persists [next] to disk and applies it live to [ThuKitClient].
  Future<CacheTtlConfig> updateConfig(CacheTtlConfig next) async {
    final normalized = normalizeCacheTtlConfig(next);
    final layout = await _resolveLayout();
    if (layout != null) {
      await savePersistedCacheTtlConfig(layout, normalized);
    }
    final applied = await _applyToClientBestEffort(normalized);
    if (ref.mounted) {
      state = AsyncData(applied);
    }
    return applied;
  }

  /// Restores [defaultCacheTtlConfig], persists it, and applies it live.
  Future<CacheTtlConfig> resetToDefaults() =>
      updateConfig(defaultCacheTtlConfig);
}

final cacheTtlSettingsProvider =
    AsyncNotifierProvider<CacheTtlSettingsController, CacheTtlConfig>(
      CacheTtlSettingsController.new,
    );
