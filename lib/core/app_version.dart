import 'package:package_info_plus/package_info_plus.dart';

/// Full SemVer string injected at build time via
/// `--dart-define=THUDO_APP_VERSION=0.1.0-alpha.4`.
const String kCompiledAppVersion = String.fromEnvironment('THUDO_APP_VERSION');

/// Default app version synchronized with `pubspec.yaml` and packaging scripts
/// via `python3 tools/set_version.py <version>`.
const String kDefaultAppVersion = '0.1.0-alpha.4';

String _stripLeadingV(String raw) {
  final trimmed = raw.trim();
  if (trimmed.isEmpty) return '';
  return (trimmed.startsWith('v') || trimmed.startsWith('V'))
      ? trimmed.substring(1).trim()
      : trimmed;
}

String _coreVersionPart(String version) {
  final withoutBuild = version.split('+').first;
  return withoutBuild.split('-').first.trim();
}

/// Resolves the canonical full SemVer version of this build.
///
/// Priority:
/// 1. Compile-time `--dart-define=THUDO_APP_VERSION` (exact release tag version).
/// 2. Platform `PackageInfo.version` — if the platform strips prerelease suffixes
///    (e.g. `0.1.0` on iOS/macOS/Windows) while [fallbackVersion] carries a
///    prerelease suffix for the same `MAJOR.MINOR.PATCH`, preserves the full
///    [fallbackVersion] so pre-release updates compare accurately.
/// 3. [fallbackVersion].
String resolveAppVersion({
  required String platformVersion,
  String compiledVersion = kCompiledAppVersion,
  String fallbackVersion = kDefaultAppVersion,
}) {
  final compiled = _stripLeadingV(compiledVersion);
  if (compiled.isNotEmpty) {
    return compiled;
  }
  final platform = _stripLeadingV(platformVersion);
  final fallback = _stripLeadingV(fallbackVersion);
  if (platform.isEmpty) {
    return fallback;
  }
  if (!platform.contains('-') &&
      fallback.contains('-') &&
      _coreVersionPart(platform) == _coreVersionPart(fallback)) {
    return fallback;
  }
  return platform;
}

/// Loads the canonical full SemVer version of the running THUdo app.
Future<String> loadCurrentAppVersion({
  Future<PackageInfo> Function()? packageInfoLoader,
}) async {
  try {
    final info = await (packageInfoLoader ?? PackageInfo.fromPlatform)();
    return resolveAppVersion(platformVersion: info.version);
  } on Object {
    return resolveAppVersion(platformVersion: '');
  }
}
