import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_app_installer/flutter_app_installer.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:xue_hua_navite_auto_update/xue_hua_navite_auto_update.dart';

import 'update_models.dart';

/// Describes the current host platform runtime and auto-update capabilities.
@immutable
class PlatformRuntimeContext {
  const PlatformRuntimeContext({
    required this.platform,
    this.arch,
    this.linuxDistroHint,
    this.isAppImage = false,
    this.canAutoRelaunch = false,
    this.autoUpdateBlockReason,
  });

  final UpdateTargetPlatform platform;
  final String? arch;
  final String? linuxDistroHint;
  final bool isAppImage;
  final bool canAutoRelaunch;
  final String? autoUpdateBlockReason;

  PlatformRuntimeContext copyWith({
    UpdateTargetPlatform? platform,
    String? arch,
    String? linuxDistroHint,
    bool? isAppImage,
    bool? canAutoRelaunch,
    String? autoUpdateBlockReason,
  }) {
    return PlatformRuntimeContext(
      platform: platform ?? this.platform,
      arch: arch ?? this.arch,
      linuxDistroHint: linuxDistroHint ?? this.linuxDistroHint,
      isAppImage: isAppImage ?? this.isAppImage,
      canAutoRelaunch: canAutoRelaunch ?? this.canAutoRelaunch,
      autoUpdateBlockReason:
          autoUpdateBlockReason ?? this.autoUpdateBlockReason,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is PlatformRuntimeContext &&
        other.platform == platform &&
        other.arch == arch &&
        other.linuxDistroHint == linuxDistroHint &&
        other.isAppImage == isAppImage &&
        other.canAutoRelaunch == canAutoRelaunch &&
        other.autoUpdateBlockReason == autoUpdateBlockReason;
  }

  @override
  int get hashCode => Object.hash(
    platform,
    arch,
    linuxDistroHint,
    isAppImage,
    canAutoRelaunch,
    autoUpdateBlockReason,
  );

  @override
  String toString() {
    return 'PlatformRuntimeContext('
        'platform: $platform, '
        'arch: $arch, '
        'linuxDistroHint: $linuxDistroHint, '
        'isAppImage: $isAppImage, '
        'canAutoRelaunch: $canAutoRelaunch, '
        'autoUpdateBlockReason: $autoUpdateBlockReason)';
  }
}

/// Platform abstraction for runtime inspection, install mode resolution,
/// package installation, and opening external release URLs.
abstract class PlatformUpdateInstaller {
  Future<PlatformRuntimeContext> inspectRuntime();

  UpdateInstallMode resolveInstallMode(
    PlatformRuntimeContext runtime,
    ReleaseAsset? asset,
  );

  Future<void> installDownloadedPackage({
    required String filePath,
    required UpdateInstallMode mode,
    required ReleaseInfo release,
  });

  Future<bool> openExternalUrl(String url);
}

/// Default production implementation of [PlatformUpdateInstaller].
class DefaultPlatformUpdateInstaller implements PlatformUpdateInstaller {
  const DefaultPlatformUpdateInstaller();

  static const List<String> _desktopAutoRelaunchExtensions = <String>[
    '.dmg',
    '.pkg',
    '.exe',
    '.appimage',
    '.deb',
    '.rpm',
  ];

  @override
  Future<PlatformRuntimeContext> inspectRuntime() async {
    final platform = _detectPlatform();

    if (platform == UpdateTargetPlatform.android) {
      return PlatformRuntimeContext(
        platform: platform,
        arch: _detectAndroidAbiHint(),
      );
    }

    if (platform == UpdateTargetPlatform.ios ||
        platform == UpdateTargetPlatform.unknown) {
      return PlatformRuntimeContext(platform: platform);
    }

    // Desktop platforms: macOS, Windows, Linux.
    var canAutoRelaunch = false;
    String? autoUpdateBlockReason;

    try {
      final env = await XueHuaNaviteAutoUpdate.instance.checkEnvironment();
      canAutoRelaunch = env.canAutoUpdate;
      if (!env.canAutoUpdate) {
        final message = env.statusMessage.trim();
        if (message.isNotEmpty) {
          autoUpdateBlockReason = message;
        } else if (env.blockReason != UpdateBlockReason.none) {
          autoUpdateBlockReason = env.blockReason.wireValue;
        } else {
          autoUpdateBlockReason =
              'Auto-update is not available in the current environment.';
        }
      }
    } catch (e) {
      canAutoRelaunch = false;
      autoUpdateBlockReason = e.toString();
    }

    var isAppImage = false;
    String? linuxDistroHint;
    if (platform == UpdateTargetPlatform.linux) {
      isAppImage = Platform.environment['APPIMAGE']?.isNotEmpty == true;
      linuxDistroHint = await _detectLinuxDistroHint();
    }

    final arch = await _detectDesktopArch(platform);

    return PlatformRuntimeContext(
      platform: platform,
      arch: arch,
      linuxDistroHint: linuxDistroHint,
      isAppImage: isAppImage,
      canAutoRelaunch: canAutoRelaunch,
      autoUpdateBlockReason: autoUpdateBlockReason,
    );
  }

  @override
  UpdateInstallMode resolveInstallMode(
    PlatformRuntimeContext runtime,
    ReleaseAsset? asset,
  ) {
    if (asset == null) {
      return UpdateInstallMode.openReleasePage;
    }

    if (runtime.platform == UpdateTargetPlatform.ios) {
      return UpdateInstallMode.openReleasePage;
    }

    final lowerName = asset.name.trim().toLowerCase();

    if (runtime.platform == UpdateTargetPlatform.android) {
      if (lowerName.endsWith('.apk')) {
        return UpdateInstallMode.androidApkInstaller;
      }
      return UpdateInstallMode.openReleasePage;
    }

    final isDesktop =
        runtime.platform == UpdateTargetPlatform.macos ||
        runtime.platform == UpdateTargetPlatform.windows ||
        runtime.platform == UpdateTargetPlatform.linux;

    if (isDesktop &&
        runtime.canAutoRelaunch &&
        _desktopAutoRelaunchExtensions.any(lowerName.endsWith)) {
      return UpdateInstallMode.autoRelaunch;
    }

    return UpdateInstallMode.openReleasePage;
  }

  @override
  Future<void> installDownloadedPackage({
    required String filePath,
    required UpdateInstallMode mode,
    required ReleaseInfo release,
  }) async {
    switch (mode) {
      case UpdateInstallMode.androidApkInstaller:
        final installed = await FlutterAppInstaller().installApk(
          filePath: filePath,
        );
        if (!installed) {
          throw StateError('Failed to launch Android APK installer.');
        }
      case UpdateInstallMode.autoRelaunch:
        await XueHuaNaviteAutoUpdate.instance.installAndRelaunch(
          packagePath: filePath,
          showProgressDialog: true,
          strings: const UpdateProgressStrings(
            windowTitle: 'Updating THUdo',
            waitingForAppExitText: 'Waiting for THUdo to close...',
            mountingPackageText: 'Verifying and mounting update package...',
            installingUpdateText: 'Installing new version...',
            relaunchingText: 'Relaunching THUdo...',
            rollingBackText:
                'Update cancelled or failed, restoring previous version...',
          ),
        );
      case UpdateInstallMode.openReleasePage:
        final opened = await openExternalUrl(release.htmlUrl);
        if (!opened) {
          throw StateError('Could not open release page: ${release.htmlUrl}');
        }
    }
  }

  @override
  Future<bool> openExternalUrl(String url) async {
    final uri = Uri.tryParse(url.trim());
    if (uri == null) {
      return false;
    }
    return launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  UpdateTargetPlatform _detectPlatform() {
    if (kIsWeb) {
      return UpdateTargetPlatform.unknown;
    }
    if (Platform.isAndroid) return UpdateTargetPlatform.android;
    if (Platform.isIOS) return UpdateTargetPlatform.ios;
    if (Platform.isMacOS) return UpdateTargetPlatform.macos;
    if (Platform.isWindows) return UpdateTargetPlatform.windows;
    if (Platform.isLinux) return UpdateTargetPlatform.linux;
    return UpdateTargetPlatform.unknown;
  }

  String? _detectAndroidAbiHint() {
    final version = Platform.version.toLowerCase();
    if (version.contains('arm64') || version.contains('aarch64')) {
      return 'arm64-v8a';
    }
    if (version.contains('x86_64') || version.contains('x64')) {
      return 'x86_64';
    }
    if (version.contains('arm')) {
      return 'armeabi-v7a';
    }
    return null;
  }

  Future<String?> _detectDesktopArch(UpdateTargetPlatform platform) async {
    final version = Platform.version.toLowerCase();
    if (version.contains('arm64') || version.contains('aarch64')) {
      return 'arm64';
    }
    if (version.contains('x64') ||
        version.contains('x86_64') ||
        version.contains('amd64')) {
      return 'x64';
    }

    if (platform == UpdateTargetPlatform.windows) {
      final procArch =
          (Platform.environment['PROCESSOR_ARCHITECTURE'] ?? '').toLowerCase();
      if (procArch.contains('arm64') || procArch.contains('aarch64')) {
        return 'arm64';
      }
      if (procArch.contains('64') || procArch.contains('amd64')) {
        return 'x64';
      }
      return null;
    }

    // Fallback to `uname -m` on Linux / macOS.
    try {
      final result = await Process.run('uname', const <String>['-m']);
      if (result.exitCode == 0) {
        final machine = result.stdout.toString().trim().toLowerCase();
        if (machine == 'aarch64' || machine == 'arm64') {
          return 'arm64';
        }
        if (machine == 'x86_64' || machine == 'amd64') {
          return 'x64';
        }
      }
    } catch (_) {
      // Ignore process failures and return null.
    }
    return null;
  }

  Future<String?> _detectLinuxDistroHint() async {
    try {
      final file = File('/etc/os-release');
      if (!await file.exists()) {
        return null;
      }
      final lines = await file.readAsLines();
      final tokens = <String>[];
      for (final rawLine in lines) {
        final line = rawLine.trim();
        if (line.startsWith('ID=') || line.startsWith('ID_LIKE=')) {
          final eqIndex = line.indexOf('=');
          if (eqIndex == -1 || eqIndex + 1 >= line.length) continue;
          final rawValue = line
              .substring(eqIndex + 1)
              .replaceAll('"', '')
              .replaceAll("'", '')
              .toLowerCase();
          tokens.addAll(
            rawValue
                .split(RegExp(r'\s+'))
                .where((token) => token.isNotEmpty),
          );
        }
      }

      const debDistros = <String>{
        'debian',
        'ubuntu',
        'linuxmint',
        'mint',
        'pop',
        'kali',
        'deepin',
        'elementary',
        'zorin',
        'raspbian',
        'devuan',
        'mx',
      };
      const rpmDistros = <String>{
        'fedora',
        'rhel',
        'centos',
        'rocky',
        'almalinux',
        'alma',
        'opensuse',
        'opensuse-tumbleweed',
        'opensuse-leap',
        'suse',
        'sles',
        'mageia',
        'ol',
        'amzn',
      };
      const archDistros = <String>{
        'arch',
        'archlinux',
        'manjaro',
        'endeavouros',
        'garuda',
        'cachyos',
        'artix',
        'steamos',
      };

      for (final token in tokens) {
        if (debDistros.contains(token)) return 'deb';
        if (rpmDistros.contains(token)) return 'rpm';
        if (archDistros.contains(token)) return 'arch';
      }
    } catch (_) {
      // Ignore filesystem errors on non-standard Linux environments.
    }
    return null;
  }
}
