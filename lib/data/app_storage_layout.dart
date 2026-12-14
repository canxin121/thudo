import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

/// Canonical 4-layer lifecycle × `campus`/`app` ownership storage layout under
/// the application's private support root (`<AppDataRoot>`):
///
/// ```text
/// <AppDataRoot>/
/// ├── sync/
/// │   ├── campus/
/// │   │   ├── preferences.json
/// │   │   ├── todos.json
/// │   │   └── accounts/<account_hash>/
/// │   │       └── residence.json
/// │   └── app/
/// │       └── preferences.json
/// ├── local/
/// │   └── app/
/// │       └── device_prefs.json
/// ├── vault/
/// │   ├── credentials/
/// │   ├── session/
/// │   └── network/
/// └── cache/
///     ├── thukit/
///     │   ├── runtime/
///     │   ├── client/
///     │   └── extra/
///     └── app/
///         └── updates/
/// ```
class AppStorageLayout {
  const AppStorageLayout(this.root);

  final Directory root;

  static const String campusPreferencesRelativePath =
      'sync/campus/preferences.json';
  static const String campusTodosRelativePath = 'sync/campus/todos.json';
  static const String appPreferencesRelativePath = 'sync/app/preferences.json';
  static const String devicePrefsRelativePath = 'local/app/device_prefs.json';

  /// Resolves the default [AppStorageLayout] rooted at
  /// `getApplicationSupportDirectory()` (or [supportDirectoryProvider] in
  /// tests). Returns `null` on web or when `path_provider` is unavailable.
  static Future<AppStorageLayout?> resolveDefault({
    Future<Directory> Function()? supportDirectoryProvider,
  }) async {
    if (kIsWeb) return null;
    try {
      final dir =
          await (supportDirectoryProvider ?? getApplicationSupportDirectory)();
      return AppStorageLayout(dir);
    } on Object {
      return null;
    }
  }

  Directory _dir(List<String> segments) =>
      Directory(_join(root.path, segments));

  File _file(List<String> segments) => File(_join(root.path, segments));

  /// Resolves a `/`-separated [relativePath] under [root].
  File resolveRelativeFile(String relativePath) {
    final segments = relativePath
        .split('/')
        .where((segment) => segment.isNotEmpty)
        .toList(growable: false);
    return _file(segments);
  }

  // ---- Layer 1: sync/ ------------------------------------------------------

  Directory get syncDir => _dir(const ['sync']);

  Directory get campusSyncDir => _dir(const ['sync', 'campus']);

  File get campusPreferencesFile =>
      _file(const ['sync', 'campus', 'preferences.json']);

  File get campusTodosFile => _file(const ['sync', 'campus', 'todos.json']);

  Directory campusAccountDir(String accountKey) =>
      _dir(['sync', 'campus', 'accounts', accountKey]);

  File campusResidenceFile(String accountKey) =>
      _file(['sync', 'campus', 'accounts', accountKey, 'residence.json']);

  Directory get appSyncDir => _dir(const ['sync', 'app']);

  File get appPreferencesFile =>
      _file(const ['sync', 'app', 'preferences.json']);

  // ---- Layer 2: local/ -----------------------------------------------------

  Directory get localAppDir => _dir(const ['local', 'app']);

  File get devicePrefsFile =>
      _file(const ['local', 'app', 'device_prefs.json']);

  // ---- Layer 3: vault/ -----------------------------------------------------

  Directory get vaultDir => _dir(const ['vault']);

  Directory get vaultCredentialsDir => _dir(const ['vault', 'credentials']);

  Directory get vaultSessionDir => _dir(const ['vault', 'session']);

  Directory get vaultNetworkDir => _dir(const ['vault', 'network']);

  // ---- Layer 4: cache/ -----------------------------------------------------

  Directory get cacheDir => _dir(const ['cache']);

  Directory get thukitCacheDir => _dir(const ['cache', 'thukit']);

  Directory get thukitRuntimeCacheDir =>
      _dir(const ['cache', 'thukit', 'runtime']);

  Directory get thukitClientCacheDir =>
      _dir(const ['cache', 'thukit', 'client']);

  Directory get thukitExtraCacheDir => _dir(const ['cache', 'thukit', 'extra']);

  Directory get appUpdatesCacheDir => _dir(const ['cache', 'app', 'updates']);

  static const String _macosContainerMarker =
      '/Library/Containers/io.github.canxin121.thudo/Data';
  static const List<String> _rustSessionDirEnvKeys = <String>[
    'THUDO_SESSION_DIR',
    'SHUIMULI_SESSION_DIR',
    'THYOU_SESSION_DIR',
  ];

  /// Resolves the private application data directory used by Rust's
  /// `session_persistence::application_data_dir()` (sessions, account metadata,
  /// credentials vault, device fingerprint, and runtime cache).
  ///
  /// Mirrors `thukit-engine/src/session_persistence.rs::storage_dir()` so full
  /// local data recovery can cleanly wipe both Flutter and Rust storage roots.
  static Directory? resolveRustApplicationDataDir({
    Map<String, String>? environment,
    String? operatingSystem,
  }) {
    if (kIsWeb) return null;
    final env = environment ?? Platform.environment;
    final os = operatingSystem ?? Platform.operatingSystem;
    final isWindows = os == 'windows';
    final sep = isWindows ? r'\' : '/';

    for (final key in _rustSessionDirEnvKeys) {
      final raw = env[key]?.trim();
      if (raw != null && raw.isNotEmpty) {
        if (_isAbsolutePath(raw, isWindows: isWindows)) {
          return Directory(raw);
        }
        return null;
      }
    }

    if (os == 'macos') {
      final home = env['HOME']?.trim();
      if (home == null || home.isEmpty) return null;
      final container = home.contains(_macosContainerMarker)
          ? home
          : _joinWithSep(home, const [
              'Library',
              'Containers',
              'io.github.canxin121.thudo',
              'Data',
            ], sep);
      return Directory(
        _joinWithSep(container, const [
          'Library',
          'Application Support',
          'THUdo',
        ], sep),
      );
    }

    if (os == 'ios') {
      final home = env['HOME']?.trim();
      if (home == null || home.isEmpty) return null;
      return Directory(
        _joinWithSep(home, const [
          'Library',
          'Application Support',
          'THUdo',
        ], sep),
      );
    }

    if (isWindows) {
      final localAppData = env['LOCALAPPDATA']?.trim();
      final appData = env['APPDATA']?.trim();
      final root = (localAppData != null && localAppData.isNotEmpty)
          ? localAppData
          : appData;
      if (root == null || root.isEmpty) return null;
      return Directory(_joinWithSep(root, const ['THUdo'], sep));
    }

    if (os == 'android') {
      final home = env['HOME']?.trim();
      if (home == null || home.isEmpty) return null;
      return Directory(_joinWithSep(home, const ['files', 'THUdo'], sep));
    }

    final xdg = env['XDG_DATA_HOME']?.trim();
    if (xdg != null &&
        xdg.isNotEmpty &&
        _isAbsolutePath(xdg, isWindows: false)) {
      return Directory(_joinWithSep(xdg, const ['THUdo'], sep));
    }
    final home = env['HOME']?.trim();
    if (home == null || home.isEmpty) return null;
    return Directory(_joinWithSep(home, const ['.local', 'share', 'THUdo'], sep));
  }

  static bool _isAbsolutePath(String path, {required bool isWindows}) {
    if (isWindows) {
      return RegExp(r'^[A-Za-z]:[\\/]').hasMatch(path) ||
          path.startsWith(r'\\');
    }
    return path.startsWith('/');
  }

  static String _join(String base, List<String> segments) =>
      _joinWithSep(base, segments, Platform.pathSeparator);

  static String _joinWithSep(String base, List<String> segments, String sep) {
    final trimmedBase = base.endsWith(sep)
        ? base.substring(0, base.length - sep.length)
        : base;
    if (segments.isEmpty) return trimmedBase;
    return '$trimmedBase$sep${segments.join(sep)}';
  }
}
