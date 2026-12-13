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

  static String _join(String base, List<String> segments) {
    final sep = Platform.pathSeparator;
    final trimmedBase = base.endsWith(sep)
        ? base.substring(0, base.length - sep.length)
        : base;
    if (segments.isEmpty) return trimmedBase;
    return '$trimmedBase$sep${segments.join(sep)}';
  }
}
