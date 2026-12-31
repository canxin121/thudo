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

  Directory get logsDir => _dir(const ['local', 'app', 'logs']);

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
  static const List<String> _macosNonSecretMigrationSubdirs = <String>[
    'sync',
    'local',
    'cache/thukit/client',
    'cache/thukit/extra',
  ];
  static const List<String> _rustSessionDirEnvKeys = <String>[
    'THUDO_SESSION_DIR',
    'SHUIMULI_SESSION_DIR',
    'THYOU_SESSION_DIR',
  ];

  static final Set<String> _migratedMacOsRoots = <String>{};

  /// Resolves the legacy sandboxed macOS `Application Support` directory used
  /// by pre-unsandboxed builds (`com.apple.security.app-sandbox = true`).
  static Directory? resolveLegacyMacOsSandboxedSupportDir({
    Map<String, String>? environment,
    String? operatingSystem,
  }) {
    if (kIsWeb) return null;
    final os = operatingSystem ?? Platform.operatingSystem;
    if (os != 'macos') return null;
    final env = environment ?? Platform.environment;
    final home = env['HOME']?.trim();
    if (home == null || home.isEmpty) return null;
    final container = home.contains(_macosContainerMarker)
        ? home
        : _joinWithSep(home, const [
            'Library',
            'Containers',
            'io.github.canxin121.thudo',
            'Data',
          ], '/');
    return Directory(
      _joinWithSep(container, const [
        'Library',
        'Application Support',
        'io.github.canxin121.thudo',
      ], '/'),
    );
  }

  /// Non-destructively copies missing non-secret preferences, todos, and
  /// public/SDK cache files from an earlier sandboxed macOS build into the
  /// current unsandboxed [AppStorageLayout] root.
  ///
  /// Strictly excludes `vault/` and never touches credentials, sessions,
  /// cookies, or symlinks. Existing files at the destination are never
  /// overwritten. Safe to call repeatedly; runs at most once per process root.
  static Future<int> migrateLegacyMacOsNonSecretDataIfNeeded(
    AppStorageLayout destination, {
    Directory? legacyRootOverride,
    Map<String, String>? environment,
    String? operatingSystem,
    bool force = false,
  }) async {
    if (kIsWeb) return 0;
    final os = operatingSystem ?? Platform.operatingSystem;
    if (os != 'macos') return 0;
    final destPath = destination.root.path;
    if (legacyRootOverride == null && destPath.contains(_macosContainerMarker)) {
      return 0;
    }
    if (!force && !_migratedMacOsRoots.add(destPath)) {
      return 0;
    }
    final legacyRoot =
        legacyRootOverride ??
        resolveLegacyMacOsSandboxedSupportDir(
          environment: environment,
          operatingSystem: os,
        );
    if (legacyRoot == null || legacyRoot.path == destPath) {
      return 0;
    }

    var copied = 0;
    try {
      final legacyStat = await FileStat.stat(legacyRoot.path);
      if (legacyStat.type != FileSystemEntityType.directory) {
        return 0;
      }
      for (final relativeDir in _macosNonSecretMigrationSubdirs) {
        final segments = relativeDir.split('/');
        final srcDir = Directory(_joinWithSep(legacyRoot.path, segments, '/'));
        final dstDir = destination._dir(segments);
        copied += await _copyMissingRegularFiles(srcDir, dstDir);
      }
      // Also bridge legacy pre-4-layer extra-service disk caches if present.
      for (final base in <Directory>[destination.root, legacyRoot]) {
        final legacyExtra = Directory(
          _joinWithSep(base.path, const ['ThuKit', 'cache', 'extra_service'], '/'),
        );
        copied += await _copyMissingRegularFiles(
          legacyExtra,
          destination.thukitExtraCacheDir,
        );
      }
    } on Object {
      // Best-effort migration must never block app startup.
    }
    return copied;
  }

  static Future<int> _copyMissingRegularFiles(
    Directory source,
    Directory destination,
  ) async {
    if (await FileSystemEntity.isLink(source.path)) return 0;
    if (!await source.exists()) return 0;
    var copied = 0;
    await for (final entity in source.list(followLinks: false)) {
      if (entity is Link) continue;
      final name = entity.uri.pathSegments
          .where((segment) => segment.isNotEmpty)
          .lastOrNull;
      if (name == null || name.isEmpty || name.startsWith('.')) {
        continue;
      }
      if (entity is Directory) {
        copied += await _copyMissingRegularFiles(
          entity,
          Directory(_join(destination.path, [name])),
        );
      } else if (entity is File) {
        final target = File(_join(destination.path, [name]));
        if (await target.exists() || await FileSystemEntity.isLink(target.path)) {
          continue;
        }
        try {
          await target.parent.create(recursive: true);
          final tmp = File(
            '${target.path}.migrate-${DateTime.now().microsecondsSinceEpoch}',
          );
          try {
            await entity.copy(tmp.path);
            await tmp.rename(target.path);
            copied++;
          } finally {
            if (await tmp.exists()) {
              await tmp.delete();
            }
          }
        } on Object {
          // Skip unreadable files rather than failing startup.
        }
      }
    }
    return copied;
  }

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
      // Android does not expose the app-private data directory via $HOME
      // (Zygote commonly sets HOME=/ or /data, which would resolve to an
      // unwritable /files/THUdo path). Return null unless an explicit
      // THUDO_SESSION_DIR override was supplied above so callers always use
      // AppStorageLayout rooted at getApplicationSupportDirectory().
      return null;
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
