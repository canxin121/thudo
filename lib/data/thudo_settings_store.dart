import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'app_storage_layout.dart';

/// Serialized, atomic JSON preference store rooted under [AppStorageLayout].
///
/// Supports independent preference files across the 4-layer lifecycle layout:
/// - `sync/campus/preferences.json` ([ThudoSettingsFileStore.campusPreferences])
/// - `sync/app/preferences.json` ([ThudoSettingsFileStore.appPreferences])
/// - `local/app/device_prefs.json` ([ThudoSettingsFileStore.devicePrefs])
///
/// Each target file path is protected by its own per-path async mutex and
/// written via atomic temp-file rename so concurrent section updates never
/// clobber each other.
class ThudoSettingsFileStore {
  const ThudoSettingsFileStore({
    this.supportDirectoryProvider,
    this.relativePath = AppStorageLayout.campusPreferencesRelativePath,
  });

  const ThudoSettingsFileStore.campusPreferences({
    Future<Directory> Function()? supportDirectoryProvider,
  }) : this(
         supportDirectoryProvider: supportDirectoryProvider,
         relativePath: AppStorageLayout.campusPreferencesRelativePath,
       );

  const ThudoSettingsFileStore.appPreferences({
    Future<Directory> Function()? supportDirectoryProvider,
  }) : this(
         supportDirectoryProvider: supportDirectoryProvider,
         relativePath: AppStorageLayout.appPreferencesRelativePath,
       );

  const ThudoSettingsFileStore.devicePrefs({
    Future<Directory> Function()? supportDirectoryProvider,
  }) : this(
         supportDirectoryProvider: supportDirectoryProvider,
         relativePath: AppStorageLayout.devicePrefsRelativePath,
       );

  final Future<Directory> Function()? supportDirectoryProvider;
  final String relativePath;

  static const int schemaVersion = 1;
  static const int _maxFileBytes = 256 * 1024;

  /// Per-path async mutex serializing read-modify-write sequences.
  static final Map<String, Future<void>> _locks = <String, Future<void>>{};

  Future<File?> resolveFile() async {
    final layout = await AppStorageLayout.resolveDefault(
      supportDirectoryProvider: supportDirectoryProvider,
    );
    return layout?.resolveRelativeFile(relativePath);
  }

  /// Reads one top-level section map from the configured preference file.
  Future<Map<String, dynamic>?> readSection(String section) async {
    final file = await resolveFile();
    if (file == null) return null;
    return _synchronized(file.path, () async {
      final root = await _readRootUnlocked(file);
      final value = root[section];
      if (value is Map) {
        return Map<String, dynamic>.from(value);
      }
      return null;
    });
  }

  /// Replaces (or removes when [value] is `null`) one top-level section map
  /// atomically without disturbing sibling sections.
  Future<void> writeSection(String section, Map<String, dynamic>? value) {
    return updateSection(section, (_) => value);
  }

  /// Atomically reads, transforms, and persists one top-level section map.
  Future<void> updateSection(
    String section,
    Map<String, dynamic>? Function(Map<String, dynamic>? current) transform,
  ) async {
    final file = await resolveFile();
    if (file == null) return;
    await _synchronized(file.path, () async {
      final root = await _readRootUnlocked(file);
      final existingRaw = root[section];
      final existing = existingRaw is Map
          ? Map<String, dynamic>.from(existingRaw)
          : null;
      final next = transform(existing);
      if (next == null || next.isEmpty) {
        root.remove(section);
      } else {
        root[section] = next;
      }
      root['version'] = schemaVersion;
      await _writeRootUnlocked(file, root);
    });
  }

  Future<T> _synchronized<T>(String key, Future<T> Function() action) {
    final previous = _locks[key] ?? Future<void>.value();
    final completer = Completer<void>();
    final nextTail = previous.then((_) => completer.future);
    _locks[key] = nextTail;

    return previous.then((_) async {
      try {
        return await action();
      } finally {
        completer.complete();
        if (identical(_locks[key], nextTail)) {
          _locks.remove(key);
        }
      }
    });
  }

  Future<Map<String, dynamic>> _readRootUnlocked(File file) async {
    if (!await file.exists()) {
      return <String, dynamic>{'version': schemaVersion};
    }
    try {
      if (await file.length() <= _maxFileBytes) {
        final raw = await file.readAsString();
        final decoded = jsonDecode(raw);
        if (decoded is Map && decoded['version'] == schemaVersion) {
          return Map<String, dynamic>.from(decoded);
        }
      }
    } on Object {
      // Corrupt or unreadable settings fall back safely to empty defaults.
    }
    await _backupCorruptFileUnlocked(file);
    return <String, dynamic>{'version': schemaVersion};
  }

  Future<void> _backupCorruptFileUnlocked(File file) async {
    try {
      await file.copy('${file.path}.corrupt');
    } on Object {
      // Best-effort backup; never block safe fallback on I/O failure.
    }
  }

  Future<void> _writeRootUnlocked(File file, Map<String, dynamic> root) async {
    await file.parent.create(recursive: true);
    final temp = File(
      '${file.path}.${DateTime.now().microsecondsSinceEpoch}.tmp',
    );
    try {
      await temp.writeAsString(jsonEncode(root), flush: true);
      if (Platform.isWindows && await file.exists()) {
        await file.delete();
      }
      await temp.rename(file.path);
    } on Object {
      if (await temp.exists()) {
        try {
          await temp.delete();
        } on Object {
          // Ignore best-effort temp cleanup errors.
        }
      }
      rethrow;
    }
  }
}
