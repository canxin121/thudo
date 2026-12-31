
import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:package_info_plus/package_info_plus.dart';
import '../../data/thudo_settings_store.dart';

import 'github_release_client.dart';
import 'platform_update_installer.dart';
import 'update_downloader.dart';
import 'update_models.dart';

/// Lifecycle phase of the in-app update flow.
enum UpdatePhase {
  idle,
  checking,
  upToDate,
  available,
  downloading,
  installing,
  error,
}

const Object _unset = Object();

/// Immutable state exposed by [UpdateController].
@immutable
class UpdateState {
  const UpdateState({
    this.phase = UpdatePhase.idle,
    this.currentVersion = '',
    this.includePrerelease = false,
    this.ignoredVersion,
    this.result,
    this.downloadedBytes = 0,
    this.totalBytes = 0,
    this.errorMessage,
  });

  final UpdatePhase phase;
  final String currentVersion;
  final bool includePrerelease;
  final String? ignoredVersion;
  final UpdateCheckResult? result;
  final int downloadedBytes;
  final int totalBytes;
  final String? errorMessage;

  double? get downloadProgress =>
      totalBytes > 0 ? (downloadedBytes / totalBytes).clamp(0.0, 1.0) : null;

  UpdateState copyWith({
    UpdatePhase? phase,
    String? currentVersion,
    bool? includePrerelease,
    Object? ignoredVersion = _unset,
    Object? result = _unset,
    int? downloadedBytes,
    int? totalBytes,
    Object? errorMessage = _unset,
  }) {
    return UpdateState(
      phase: phase ?? this.phase,
      currentVersion: currentVersion ?? this.currentVersion,
      includePrerelease: includePrerelease ?? this.includePrerelease,
      ignoredVersion: identical(ignoredVersion, _unset)
          ? this.ignoredVersion
          : ignoredVersion as String?,
      result: identical(result, _unset)
          ? this.result
          : result as UpdateCheckResult?,
      downloadedBytes: downloadedBytes ?? this.downloadedBytes,
      totalBytes: totalBytes ?? this.totalBytes,
      errorMessage: identical(errorMessage, _unset)
          ? this.errorMessage
          : errorMessage as String?,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is UpdateState &&
        other.phase == phase &&
        other.currentVersion == currentVersion &&
        other.includePrerelease == includePrerelease &&
        other.ignoredVersion == ignoredVersion &&
        other.result == result &&
        other.downloadedBytes == downloadedBytes &&
        other.totalBytes == totalBytes &&
        other.errorMessage == errorMessage;
  }

  @override
  int get hashCode => Object.hash(
    phase,
    currentVersion,
    includePrerelease,
    ignoredVersion,
    result,
    downloadedBytes,
    totalBytes,
    errorMessage,
  );

  @override
  String toString() {
    return 'UpdateState('
        'phase: $phase, '
        'currentVersion: $currentVersion, '
        'includePrerelease: $includePrerelease, '
        'ignoredVersion: $ignoredVersion, '
        'downloadedBytes: $downloadedBytes, '
        'totalBytes: $totalBytes, '
        'errorMessage: $errorMessage)';
  }
}

final githubReleaseClientProvider = Provider<GitHubReleaseClient>(
  (ref) => GitHubReleaseClient(),
);

final updateDownloaderProvider = Provider<UpdateDownloader>(
  (ref) => UpdateDownloader(),
);

final platformUpdateInstallerProvider = Provider<PlatformUpdateInstaller>(
  (ref) => const DefaultPlatformUpdateInstaller(),
);

final appVersionLoaderProvider = Provider<Future<String> Function()>(
  (ref) => () async {
    final info = await PackageInfo.fromPlatform();
    return info.version;
  },
);

final appUpdateControllerProvider =
    NotifierProvider<UpdateController, UpdateState>(UpdateController.new);

/// Riverpod 3 controller coordinating update checks, channel switching,
/// package downloads, and platform-specific installation.
class UpdateController extends Notifier<UpdateState> {
  static const String _prefsSectionKey = 'update';
  static const ThudoSettingsFileStore _settingsStore =
      ThudoSettingsFileStore.devicePrefs();

  bool _initialized = false;
  bool _downloadCancelled = false;
  int _checkGeneration = 0;

  @override
  UpdateState build() => const UpdateState();

  /// Loads the installed app version and persisted update preferences.
  Future<void> initialize() async {
    var loadedVersion = state.currentVersion;
    try {
      loadedVersion = await ref.read(appVersionLoaderProvider)();
    } catch (_) {
      // Keep existing currentVersion if platform package info is unavailable.
    }

    var savedIncludePrerelease = state.includePrerelease;
    var savedIgnoredVersion = state.ignoredVersion;
    try {
      final decoded = await _settingsStore.readSection(_prefsSectionKey);
      if (decoded != null) {
        final includePre = decoded['includePrerelease'];
        if (includePre is bool) {
          savedIncludePrerelease = includePre;
        }
        final ignored = decoded['ignoredVersion'];
        if (ignored is String && ignored.trim().isNotEmpty) {
          savedIgnoredVersion = ignored.trim();
        } else if (ignored == null) {
          savedIgnoredVersion = null;
        }
      }
    } catch (_) {
      // Ignore storage failures so tests and restricted environments stay safe.
    }

    if (!ref.mounted) return;
    _initialized = true;
    state = state.copyWith(
      currentVersion: loadedVersion,
      includePrerelease: savedIncludePrerelease,
      ignoredVersion: savedIgnoredVersion,
    );
  }

  /// Updates whether prerelease (alpha/beta) releases are included and persists
  /// the preference.
  Future<void> setIncludePrerelease(bool value) async {
    state = state.copyWith(includePrerelease: value);
    await _savePrefs();
  }

  /// Checks GitHub Releases for an update or a cross-channel switch between
  /// Stable and Pre-release channels.
  Future<UpdateCheckResult?> checkForUpdates({bool manual = true}) async {
    final generation = ++_checkGeneration;
    if (!_initialized || state.currentVersion.isEmpty) {
      await initialize();
      if (!ref.mounted || generation != _checkGeneration) return null;
    }

    state = state.copyWith(
      phase: UpdatePhase.checking,
      downloadedBytes: 0,
      totalBytes: 0,
      errorMessage: null,
    );

    try {
      final client = ref.read(githubReleaseClientProvider);
      final installer = ref.read(platformUpdateInstallerProvider);
      final release = await client.findLatestRelease(
        includePrerelease: state.includePrerelease,
      );
      if (!ref.mounted || generation != _checkGeneration) return null;

      final currentVersionStr = state.currentVersion;
      if (release == null) {
        final checkResult = UpdateCheckResult(
          currentVersion: currentVersionStr,
          hasUpdate: false,
          release: null,
          matchedAsset: null,
          installMode: UpdateInstallMode.openReleasePage,
          fallbackReason: null,
        );
        state = state.copyWith(
          phase: UpdatePhase.upToDate,
          result: checkResult,
          errorMessage: null,
        );
        return checkResult;
      }

      final currentVer = SemanticVersion.tryParse(currentVersionStr);
      final latestVer =
          SemanticVersion.tryParse(release.version) ??
          SemanticVersion.tryParse(release.tagName);

      final bool hasUpdate;
      final bool isDowngrade;

      if (currentVer != null && latestVer != null) {
        final cmp = latestVer.compareTo(currentVer);
        final isUpgrade = latestVer > currentVer;
        final currentIsPrerelease =
            currentVer.preRelease != null && currentVer.preRelease!.isNotEmpty;
        final isSwitchingToStable =
            currentIsPrerelease &&
            !state.includePrerelease &&
            !release.prerelease &&
            cmp != 0;
        final isSwitchingToPrerelease =
            !currentIsPrerelease &&
            state.includePrerelease &&
            release.prerelease &&
            cmp != 0;

        hasUpdate = isUpgrade || isSwitchingToStable || isSwitchingToPrerelease;
        isDowngrade = cmp < 0;
      } else {
        hasUpdate =
            release.version.trim() != currentVersionStr.trim() &&
            release.tagName.trim() != currentVersionStr.trim();
        isDowngrade = false;
      }

      final runtime = await installer.inspectRuntime();
      if (!ref.mounted || generation != _checkGeneration) return null;
      final matchedAsset = selectBestAssetForPlatform(
        assets: release.assets,
        platform: runtime.platform,
        arch: runtime.arch,
        linuxDistroHint: runtime.linuxDistroHint,
        isAppImage: runtime.isAppImage,
      );

      var installMode = installer.resolveInstallMode(runtime, matchedAsset);
      String? fallbackReason;

      if (hasUpdate &&
          isDowngrade &&
          runtime.platform == UpdateTargetPlatform.android) {
        installMode = UpdateInstallMode.openReleasePage;
        fallbackReason =
            'Android 不支持直接降级覆盖安装，请先卸载当前版本后再前往 GitHub Release 页面下载安装。';
      } else if (installMode == UpdateInstallMode.openReleasePage) {
        if (runtime.platform == UpdateTargetPlatform.ios) {
          fallbackReason =
              'iOS 暂不支持应用内直接安装更新，请前往 GitHub Release 页面查看安装说明。';
        } else if (matchedAsset == null) {
          fallbackReason = '未找到适配当前设备的安装包，请前往 GitHub Release 页面手动选择下载。';
        } else if (runtime.autoUpdateBlockReason != null &&
            runtime.autoUpdateBlockReason!.trim().isNotEmpty) {
          fallbackReason = _localizeAutoUpdateBlockReason(
            runtime.autoUpdateBlockReason!.trim(),
          );
        } else {
          fallbackReason = '当前安装包暂不支持自动安装，请前往 GitHub Release 页面手动下载更新。';
        }
      }

      final checkResult = UpdateCheckResult(
        currentVersion: currentVersionStr,
        hasUpdate: hasUpdate,
        release: release,
        matchedAsset: matchedAsset,
        installMode: installMode,
        fallbackReason: fallbackReason,
      );

      if (!hasUpdate) {
        state = state.copyWith(
          phase: UpdatePhase.upToDate,
          result: checkResult,
          errorMessage: null,
        );
      } else if (!manual && _isReleaseIgnored(release, state.ignoredVersion)) {
        state = state.copyWith(
          phase: UpdatePhase.idle,
          result: checkResult,
          errorMessage: null,
        );
      } else {
        state = state.copyWith(
          phase: UpdatePhase.available,
          result: checkResult,
          errorMessage: null,
        );
      }

      return checkResult;
    } catch (e) {
      if (!ref.mounted || generation != _checkGeneration) return null;
      state = state.copyWith(
        phase: UpdatePhase.error,
        errorMessage: _formatUpdateError(e),
      );
      return null;
    }
  }

  /// Downloads the matched release asset and invokes the platform installer,
  /// or opens the release page directly when [UpdateInstallMode.openReleasePage]
  /// is active.
  Future<void> downloadAndInstall() async {
    if (state.phase == UpdatePhase.downloading) {
      return;
    }
    if (state.phase == UpdatePhase.installing &&
        state.result?.installMode != UpdateInstallMode.androidApkInstaller) {
      return;
    }
    final result = state.result;
    final release = result?.release;
    if (result == null || release == null) {
      return;
    }

    if (result.installMode == UpdateInstallMode.openReleasePage ||
        result.matchedAsset == null) {
      await openReleasePage();
      return;
    }

    final asset = result.matchedAsset!;
    final downloader = ref.read(updateDownloaderProvider);
    final installer = ref.read(platformUpdateInstallerProvider);

    _downloadCancelled = false;
    state = state.copyWith(
      phase: UpdatePhase.downloading,
      downloadedBytes: 0,
      totalBytes: asset.size,
      errorMessage: null,
    );

    try {
      final downloadResult = await downloader.downloadAsset(
        asset: asset,
        onProgress: (received, total) {
          if (_downloadCancelled || !ref.mounted) return;
          state = state.copyWith(
            downloadedBytes: received,
            totalBytes: total > 0 ? total : asset.size,
          );
        },
        isCancelled: () => _downloadCancelled,
      );

      if (_downloadCancelled) {
        state = state.copyWith(
          phase: UpdatePhase.available,
          downloadedBytes: 0,
          totalBytes: 0,
          errorMessage: null,
        );
        return;
      }

      state = state.copyWith(phase: UpdatePhase.installing, errorMessage: null);

      await installer.installDownloadedPackage(
        filePath: downloadResult.filePath,
        mode: result.installMode,
        release: release,
      );
    } catch (e) {
      if (_downloadCancelled) {
        state = state.copyWith(
          phase: UpdatePhase.available,
          downloadedBytes: 0,
          totalBytes: 0,
          errorMessage: null,
        );
      } else {
        state = state.copyWith(
          phase: UpdatePhase.error,
          errorMessage: _formatUpdateError(e),
        );
      }
    }
  }

  /// Cancels an active download and returns to [UpdatePhase.available].
  void cancelDownload() {
    _downloadCancelled = true;
    ref.read(updateDownloaderProvider).cancelActiveDownload();
    if (state.phase == UpdatePhase.downloading) {
      state = state.copyWith(
        phase: UpdatePhase.available,
        downloadedBytes: 0,
        totalBytes: 0,
        errorMessage: null,
      );
    }
  }

  /// Opens the current release's GitHub page in an external browser, falling
  /// back to the repository's Releases homepage when no specific release URL
  /// is available.
  Future<void> openReleasePage() async {
    final releaseUrl = state.result?.release?.htmlUrl.trim();
    final client = ref.read(githubReleaseClientProvider);
    final fallbackUrl =
        'https://github.com/${client.owner}/${client.repo}/releases';
    final url = (releaseUrl != null && releaseUrl.isNotEmpty)
        ? releaseUrl
        : fallbackUrl;

    try {
      final opened = await ref
          .read(platformUpdateInstallerProvider)
          .openExternalUrl(url);
      if (!opened) {
        state = state.copyWith(
          phase: UpdatePhase.error,
          errorMessage: '无法打开浏览器访问 GitHub 发布页面，请稍后手动打开。',
        );
      }
    } catch (e) {
      state = state.copyWith(
        phase: UpdatePhase.error,
        errorMessage: _formatUpdateError(e),
      );
    }
  }

  /// Persists the currently detected release tag as ignored for automatic
  /// update checks and dismisses the available state.
  Future<void> ignoreCurrentRelease() async {
    final release = state.result?.release;
    if (release == null) {
      return;
    }

    state = state.copyWith(
      ignoredVersion: release.tagName,
      phase: UpdatePhase.idle,
      errorMessage: null,
    );
    await _savePrefs();
  }

  bool _isReleaseIgnored(ReleaseInfo release, String? ignoredVersion) {
    if (ignoredVersion == null || ignoredVersion.trim().isEmpty) {
      return false;
    }
    final normalized = ignoredVersion.trim();
    return normalized == release.tagName.trim() ||
        normalized == release.version.trim();
  }

  Future<void> _savePrefs() async {
    try {
      await _settingsStore.writeSection(_prefsSectionKey, <String, dynamic>{
        'includePrerelease': state.includePrerelease,
        'ignoredVersion': state.ignoredVersion,
      });
    } catch (_) {
      // Ignore storage failures so preferences updates never crash the app.
    }
  }
}

String _localizeAutoUpdateBlockReason(String raw) {
  final trimmed = raw.trim();
  if (trimmed.isEmpty) {
    return '当前运行环境不支持应用内自动更新，请前往 GitHub Release 页面手动下载安装。';
  }
  final lower = trimmed.toLowerCase();
  if (lower.contains('read-only') && lower.contains('dmg')) {
    return '应用正在只读磁盘镜像（DMG）中运行，无法自动更新。请先将应用拖入“应用程序”文件夹后重试，或前往 GitHub 手动下载。';
  }
  if (lower.contains('read-only') || lower.contains('readonly')) {
    return '当前安装目录为只读状态，无法应用内自动更新，请前往 GitHub Release 页面手动下载安装。';
  }
  if (lower.contains('auto-update is not available') ||
      lower.contains('not supported')) {
    return '当前运行环境暂不支持应用内自动更新，请前往 GitHub Release 页面手动下载安装。';
  }
  if (lower.contains('permission') || lower.contains('access denied')) {
    return '当前目录缺少写入权限，无法自动更新，请前往 GitHub Release 页面手动下载安装。';
  }
  if (lower.contains('app translocation') || lower.contains('translocated')) {
    return '系统安全机制限制了当前路径的自动更新，请将应用移至“应用程序”目录后重试，或前往 GitHub 手动下载。';
  }
  if (RegExp(r'[\u4e00-\u9fff]').hasMatch(trimmed)) {
    return trimmed;
  }
  return '当前运行环境暂不支持自动更新，请前往 GitHub Release 页面手动下载安装。';
}

String _formatUpdateError(Object error) {
  if (error is UpdateNetworkException) {
    final code = error.statusCode;
    final lower = error.message.toLowerCase();
    if (code == HttpStatus.notFound) {
      return '未找到应用发布记录（HTTP 404），请稍后再试或前往 GitHub 查看。';
    }
    if (code == HttpStatus.forbidden) {
      if (lower.contains('rate limit')) {
        return 'GitHub 接口请求次数已达上限（HTTP 403），请稍后再试或直接前往 GitHub 页面下载。';
      }
      return '访问 GitHub 更新接口被拒绝（HTTP 403），请稍后重试。';
    }
    if (code != null) {
      return '获取更新信息失败（HTTP $code），请稍后重试或前往 GitHub 下载。';
    }
    if (lower.contains('timeout') || lower.contains('timed out')) {
      return '连接 GitHub 更新服务超时，请检查网络连接后重试。';
    }
    return '连接 GitHub 更新服务失败，请检查网络连接后重试。';
  }
  if (error is TimeoutException) {
    return '连接 GitHub 更新服务超时，请检查网络连接后重试。';
  }
  if (error is SocketException) {
    return '无法连接到 GitHub 更新服务，请检查网络或代理设置后重试。';
  }
  if (error is HttpException) {
    return '下载更新包失败，请检查网络后重试或前往 GitHub 手动下载。';
  }
  final raw = error.toString().trim();
  final lower = raw.toLowerCase();
  if (lower.contains('sha-256') || lower.contains('checksum')) {
    return '更新包完整性校验（SHA-256）未通过，请重新下载或前往 GitHub 手动获取。';
  }
  if (lower.contains('timeout') || lower.contains('timed out')) {
    return '连接更新服务超时，请检查网络后重试。';
  }
  if (lower.contains('socketexception') ||
      lower.contains('failed host lookup') ||
      lower.contains('connection refused')) {
    return '无法连接到更新服务，请检查网络或代理设置后重试。';
  }
  final cleaned = raw
      .replaceFirst(
        RegExp(r'^(Exception|StateError|FormatException|Bad state):\s*'),
        '',
      )
      .trim();
  if (cleaned.isNotEmpty && RegExp(r'[\u4e00-\u9fff]').hasMatch(cleaned)) {
    return cleaned;
  }
  return '检查或下载更新失败，请稍后重试或前往 GitHub 手动下载。';
}
