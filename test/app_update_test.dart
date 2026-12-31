import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:thudo/features/update/app_update_dialog.dart';
import 'package:thudo/features/update/github_release_client.dart';
import 'package:thudo/features/update/platform_update_installer.dart';
import 'package:thudo/features/update/update_controller.dart';
import 'package:thudo/features/update/update_downloader.dart';
import 'package:thudo/features/update/update_models.dart';
import 'package:thudo/core/app_version.dart';

class _FakeGitHubReleaseClient extends GitHubReleaseClient {
  _FakeGitHubReleaseClient(this.releases);

  final List<ReleaseInfo> releases;
  final List<bool> requestedIncludePrerelease = <bool>[];

  @override
  Future<List<ReleaseInfo>> fetchReleases({int perPage = 20}) async => releases;

  @override
  Future<String?> fetchTextUrl(String url) async => null;

  @override
  Future<ReleaseInfo?> findLatestRelease({
    required bool includePrerelease,
    bool resolveSha256 = true,
  }) {
    requestedIncludePrerelease.add(includePrerelease);
    return super.findLatestRelease(
      includePrerelease: includePrerelease,
      resolveSha256: resolveSha256,
    );
  }
}

class _FakeUpdateDownloader extends UpdateDownloader {
  _FakeUpdateDownloader({
    this.downloadedPath = '/tmp/thudo_updates/downloaded.bin',
    this.onDownload,
  });

  final String downloadedPath;
  final Future<UpdateDownloadResult> Function({
    required ReleaseAsset asset,
    void Function(int received, int total)? onProgress,
    bool Function()? isCancelled,
  })?
  onDownload;

  final List<ReleaseAsset> downloadedAssets = <ReleaseAsset>[];

  @override
  Future<UpdateDownloadResult> downloadAsset({
    required ReleaseAsset asset,
    void Function(int received, int total)? onProgress,
    bool Function()? isCancelled,
  }) async {
    downloadedAssets.add(asset);
    if (onDownload != null) {
      return onDownload!(
        asset: asset,
        onProgress: onProgress,
        isCancelled: isCancelled,
      );
    }
    onProgress?.call(asset.size ~/ 2, asset.size);
    onProgress?.call(asset.size, asset.size);
    return UpdateDownloadResult(
      filePath: downloadedPath,
      sha256: asset.sha256 ?? '0' * 64,
      checksumVerified: asset.sha256 != null,
    );
  }
}

class _InstallInvocation {
  const _InstallInvocation({
    required this.filePath,
    required this.mode,
    required this.release,
  });

  final String filePath;
  final UpdateInstallMode mode;
  final ReleaseInfo release;
}

class _FakePlatformUpdateInstaller implements PlatformUpdateInstaller {
  _FakePlatformUpdateInstaller({required this.runtime});

  final PlatformRuntimeContext runtime;
  final List<_InstallInvocation> installInvocations = <_InstallInvocation>[];
  final List<String> openedUrls = <String>[];

  @override
  Future<PlatformRuntimeContext> inspectRuntime() async => runtime;

  @override
  UpdateInstallMode resolveInstallMode(
    PlatformRuntimeContext runtime,
    ReleaseAsset? asset,
  ) {
    return const DefaultPlatformUpdateInstaller().resolveInstallMode(
      runtime,
      asset,
    );
  }

  @override
  Future<void> installDownloadedPackage({
    required String filePath,
    required UpdateInstallMode mode,
    required ReleaseInfo release,
  }) async {
    installInvocations.add(
      _InstallInvocation(filePath: filePath, mode: mode, release: release),
    );
  }

  @override
  Future<bool> openExternalUrl(String url) async {
    openedUrls.add(url);
    return true;
  }
}

ReleaseAsset _asset(String name, {int size = 1024, String? sha256}) {
  return ReleaseAsset(
    name: name,
    downloadUrl: 'https://github.com/canxin121/thudo/releases/download/$name',
    size: size,
    sha256: sha256,
  );
}

ReleaseInfo _release({
  required String tagName,
  required bool prerelease,
  List<ReleaseAsset> assets = const <ReleaseAsset>[],
}) {
  final normalized = tagName.replaceFirst(RegExp(r'^[vV]'), '');
  return ReleaseInfo(
    tagName: tagName,
    version: normalized,
    name: 'THUdo $tagName',
    body: 'Release notes for $tagName',
    htmlUrl: 'https://github.com/canxin121/thudo/releases/tag/$tagName',
    prerelease: prerelease,
    publishedAt: DateTime.utc(2026, 12, 1),
    assets: assets,
  );
}

void main() {
  group('SemanticVersion', () {
    test('parses and orders prerelease and stable versions', () {
      const orderedTags = <String>[
        'v0.1.0-alpha.1',
        'v0.1.0-alpha.2',
        'v0.1.0-beta.1',
        'v0.1.0-rc.1',
        'v0.1.0',
        'v0.2.0',
      ];

      final parsed = orderedTags
          .map(SemanticVersion.tryParse)
          .toList(growable: false);

      for (final version in parsed) {
        expect(version, isNotNull);
      }

      for (var i = 0; i < parsed.length - 1; i++) {
        final older = parsed[i]!;
        final newer = parsed[i + 1]!;
        expect(older.compareTo(newer), lessThan(0), reason: '$older < $newer');
        expect(older < newer, isTrue);
        expect(newer > older, isTrue);
        expect(newer.compareTo(older), greaterThan(0));
      }
    });

    test('compares numeric prerelease identifiers numerically', () {
      final alpha2 = SemanticVersion.tryParse('v0.1.0-alpha.2')!;
      final alpha10 = SemanticVersion.tryParse('v0.1.0-alpha.10')!;
      expect(alpha2 < alpha10, isTrue);
      expect(alpha10.compareTo(alpha2), greaterThan(0));
    });

    test('ignores build metadata during equality and comparison', () {
      final withBuild = SemanticVersion.tryParse('0.1.0+1');
      final plain = SemanticVersion.tryParse('0.1.0');
      final withVPrefix = SemanticVersion.tryParse('V0.1.0+42');

      expect(withBuild, isNotNull);
      expect(plain, isNotNull);
      expect(withVPrefix, isNotNull);

      expect(withBuild, equals(plain));
      expect(withBuild!.compareTo(plain!), equals(0));
      expect(withBuild.hashCode, equals(plain.hashCode));
      expect(withVPrefix, equals(plain));
    });

    test('returns null for malformed version strings', () {
      expect(SemanticVersion.tryParse(''), isNull);
      expect(SemanticVersion.tryParse('   '), isNull);
      expect(SemanticVersion.tryParse('not-a-version'), isNull);
      expect(SemanticVersion.tryParse('0.1'), isNull);
      expect(SemanticVersion.tryParse('0.1.0-'), isNull);
      expect(SemanticVersion.tryParse('0.1.0-alpha..1'), isNull);
    });
  });

  group('parseSha256Sums', () {
    test('parses standard and binary-mode lines, lowercases hashes, and ignores blanks', () {
      const upperHashA =
          'A1B2C3D4E5F60718293A4B5C6D7E8F90A1B2C3D4E5F60718293A4B5C6D7E8F90';
      const mixedHashB =
          'FfEeDdCcBbAa99887766554433221100FfEeDdCcBbAa99887766554433221100';

      const content = '''

# Release checksums
$upperHashA  thudo-0.2.0-android-arm64-v8a.apk

$mixedHashB *thudo-0.2.0-macos-universal.dmg
$mixedHashB  ./thudo-0.2.0-windows-x64-setup.exe
invalid line without checksum
''';

      final sums = parseSha256Sums(content);

      expect(sums, hasLength(3));
      expect(
        sums['thudo-0.2.0-android-arm64-v8a.apk'],
        equals(upperHashA.toLowerCase()),
      );
      expect(
        sums['thudo-0.2.0-macos-universal.dmg'],
        equals(mixedHashB.toLowerCase()),
      );
      expect(
        sums['thudo-0.2.0-windows-x64-setup.exe'],
        equals(mixedHashB.toLowerCase()),
      );
    });
  });

  group('selectBestAssetForPlatform', () {
    final fullReleaseAssets = <ReleaseAsset>[
      _asset('SHA256SUMS.txt'),
      _asset('thudo-0.2.0-android-universal.apk'),
      _asset('thudo-0.2.0-android-arm64-v8a.apk'),
      _asset('thudo-0.2.0-macos-universal.dmg'),
      _asset('thudo-0.2.0-windows-x64-setup.exe'),
      _asset('thudo-0.2.0-windows-x64-portable.zip'),
      _asset('thudo-0.2.0-linux-x64.AppImage'),
      _asset('thudo-0.2.0-linux-x64.deb'),
      _asset('thudo-0.2.0-linux-x64.rpm'),
      _asset('thudo-0.2.0-linux-x64.pkg.tar.zst'),
      _asset('thudo-0.2.0-linux-x64.tar.gz'),
    ];

    test('Android prefers matching arm64-v8a APK over universal APK', () {
      final selected = selectBestAssetForPlatform(
        assets: fullReleaseAssets,
        platform: UpdateTargetPlatform.android,
        arch: 'arm64-v8a',
      );
      expect(selected?.name, equals('thudo-0.2.0-android-arm64-v8a.apk'));
    });

    test('Android falls back to universal APK when arch is missing or unmatched', () {
      final missingArch = selectBestAssetForPlatform(
        assets: fullReleaseAssets,
        platform: UpdateTargetPlatform.android,
      );
      expect(missingArch?.name, equals('thudo-0.2.0-android-universal.apk'));

      final unmatchedArch = selectBestAssetForPlatform(
        assets: fullReleaseAssets,
        platform: UpdateTargetPlatform.android,
        arch: 'armeabi-v7a',
      );
      expect(unmatchedArch?.name, equals('thudo-0.2.0-android-universal.apk'));
    });

    test('iOS always returns null', () {
      final selected = selectBestAssetForPlatform(
        assets: fullReleaseAssets,
        platform: UpdateTargetPlatform.ios,
        arch: 'arm64',
      );
      expect(selected, isNull);
    });

    test('macOS selects macos-universal.dmg', () {
      final selected = selectBestAssetForPlatform(
        assets: fullReleaseAssets,
        platform: UpdateTargetPlatform.macos,
        arch: 'arm64',
      );
      expect(selected?.name, equals('thudo-0.2.0-macos-universal.dmg'));
    });

    test('Windows selects windows-x64-setup.exe', () {
      final selected = selectBestAssetForPlatform(
        assets: fullReleaseAssets,
        platform: UpdateTargetPlatform.windows,
        arch: 'x64',
      );
      expect(selected?.name, equals('thudo-0.2.0-windows-x64-setup.exe'));
    });

    test('Linux selects AppImage, deb, rpm, and pkg.tar.zst based on runtime hints', () {
      final appImage = selectBestAssetForPlatform(
        assets: fullReleaseAssets,
        platform: UpdateTargetPlatform.linux,
        arch: 'x64',
        linuxDistroHint: 'deb',
        isAppImage: true,
      );
      expect(appImage?.name, equals('thudo-0.2.0-linux-x64.AppImage'));

      final deb = selectBestAssetForPlatform(
        assets: fullReleaseAssets,
        platform: UpdateTargetPlatform.linux,
        arch: 'x64',
        linuxDistroHint: 'deb',
      );
      expect(deb?.name, equals('thudo-0.2.0-linux-x64.deb'));

      final rpm = selectBestAssetForPlatform(
        assets: fullReleaseAssets,
        platform: UpdateTargetPlatform.linux,
        arch: 'x64',
        linuxDistroHint: 'rpm',
      );
      expect(rpm?.name, equals('thudo-0.2.0-linux-x64.rpm'));

      final archPkg = selectBestAssetForPlatform(
        assets: fullReleaseAssets,
        platform: UpdateTargetPlatform.linux,
        arch: 'x64',
        linuxDistroHint: 'arch',
      );
      expect(archPkg?.name, equals('thudo-0.2.0-linux-x64.pkg.tar.zst'));
    });
  });

  group('UpdateController', () {
    ProviderContainer createContainer({
      required String currentVersion,
      required _FakeGitHubReleaseClient client,
      required _FakeUpdateDownloader downloader,
      required _FakePlatformUpdateInstaller installer,
    }) {
      return ProviderContainer(
        overrides: [
          appVersionLoaderProvider.overrideWithValue(
            () async => currentVersion,
          ),
          githubReleaseClientProvider.overrideWithValue(client),
          updateDownloaderProvider.overrideWithValue(downloader),
          platformUpdateInstallerProvider.overrideWithValue(installer),
        ],
      );
    }

    test('stable channel skips prereleases; enabling includePrerelease surfaces v0.1.0-alpha.1', () async {
      final alphaRelease = _release(
        tagName: 'v0.1.0-alpha.1',
        prerelease: true,
        assets: <ReleaseAsset>[_asset('thudo-0.1.0-alpha.1-macos-universal.dmg')],
      );
      final client = _FakeGitHubReleaseClient(<ReleaseInfo>[alphaRelease]);
      final downloader = _FakeUpdateDownloader();
      final installer = _FakePlatformUpdateInstaller(
        runtime: const PlatformRuntimeContext(
          platform: UpdateTargetPlatform.macos,
          arch: 'arm64',
          canAutoRelaunch: true,
        ),
      );
      final container = createContainer(
        currentVersion: '0.0.9',
        client: client,
        downloader: downloader,
        installer: installer,
      );
      addTearDown(container.dispose);

      final controller = container.read(appUpdateControllerProvider.notifier);

      final stableCheck = await controller.checkForUpdates();
      expect(stableCheck, isNotNull);
      expect(stableCheck!.hasUpdate, isFalse);
      expect(stableCheck.release, isNull);
      expect(
        container.read(appUpdateControllerProvider).phase,
        equals(UpdatePhase.upToDate),
      );

      await controller.setIncludePrerelease(true);
      final preCheck = await controller.checkForUpdates();
      expect(preCheck, isNotNull);
      expect(preCheck!.hasUpdate, isTrue);
      expect(preCheck.release?.tagName, equals('v0.1.0-alpha.1'));
      expect(
        container.read(appUpdateControllerProvider).phase,
        equals(UpdatePhase.available),
      );
      expect(client.requestedIncludePrerelease, equals(<bool>[false, true]));
    });

    test('iOS resolves to openReleasePage and downloadAndInstall opens external URL without downloading', () async {
      final release = _release(
        tagName: 'v0.2.0',
        prerelease: false,
        assets: <ReleaseAsset>[
          _asset('thudo-0.2.0-android-universal.apk'),
          _asset('thudo-0.2.0-macos-universal.dmg'),
        ],
      );
      final client = _FakeGitHubReleaseClient(<ReleaseInfo>[release]);
      final downloader = _FakeUpdateDownloader();
      final installer = _FakePlatformUpdateInstaller(
        runtime: const PlatformRuntimeContext(
          platform: UpdateTargetPlatform.ios,
          arch: 'arm64',
        ),
      );
      final container = createContainer(
        currentVersion: '0.1.0',
        client: client,
        downloader: downloader,
        installer: installer,
      );
      addTearDown(container.dispose);

      final controller = container.read(appUpdateControllerProvider.notifier);
      final check = await controller.checkForUpdates();

      expect(check, isNotNull);
      expect(check!.hasUpdate, isTrue);
      expect(check.matchedAsset, isNull);
      expect(check.installMode, equals(UpdateInstallMode.openReleasePage));

      await controller.downloadAndInstall();

      expect(downloader.downloadedAssets, isEmpty);
      expect(installer.installInvocations, isEmpty);
      expect(installer.openedUrls, equals(<String>[release.htmlUrl]));
    });

    test('Android resolves to androidApkInstaller and downloadAndInstall downloads then installs APK', () async {
      final arm64Apk = _asset(
        'thudo-0.2.0-android-arm64-v8a.apk',
        size: 4096,
      );
      final release = _release(
        tagName: 'v0.2.0',
        prerelease: false,
        assets: <ReleaseAsset>[
          _asset('thudo-0.2.0-android-universal.apk', size: 8192),
          arm64Apk,
        ],
      );
      final client = _FakeGitHubReleaseClient(<ReleaseInfo>[release]);
      final downloader = _FakeUpdateDownloader(
        downloadedPath: '/tmp/thudo_updates/thudo-0.2.0-android-arm64-v8a.apk',
      );
      final installer = _FakePlatformUpdateInstaller(
        runtime: const PlatformRuntimeContext(
          platform: UpdateTargetPlatform.android,
          arch: 'arm64-v8a',
        ),
      );
      final container = createContainer(
        currentVersion: '0.1.0',
        client: client,
        downloader: downloader,
        installer: installer,
      );
      addTearDown(container.dispose);

      final controller = container.read(appUpdateControllerProvider.notifier);
      final check = await controller.checkForUpdates();

      expect(check, isNotNull);
      expect(check!.hasUpdate, isTrue);
      expect(check.matchedAsset?.name, equals(arm64Apk.name));
      expect(check.installMode, equals(UpdateInstallMode.androidApkInstaller));

      await controller.downloadAndInstall();

      expect(downloader.downloadedAssets, equals(<ReleaseAsset>[arm64Apk]));
      expect(installer.openedUrls, isEmpty);
      expect(installer.installInvocations, hasLength(1));
      expect(
        installer.installInvocations.single.filePath,
        equals('/tmp/thudo_updates/thudo-0.2.0-android-arm64-v8a.apk'),
      );
      expect(
        installer.installInvocations.single.mode,
        equals(UpdateInstallMode.androidApkInstaller),
      );
      expect(
        installer.installInvocations.single.release.tagName,
        equals('v0.2.0'),
      );
      expect(
        container.read(appUpdateControllerProvider).phase,
        equals(UpdatePhase.installing),
      );
    });

    test('Desktop with canAutoRelaunch=true resolves to autoRelaunch and installs downloaded package', () async {
      final macDmg = _asset('thudo-0.2.0-macos-universal.dmg', size: 2048);
      final release = _release(
        tagName: 'v0.2.0',
        prerelease: false,
        assets: <ReleaseAsset>[macDmg],
      );
      final client = _FakeGitHubReleaseClient(<ReleaseInfo>[release]);
      final downloader = _FakeUpdateDownloader(
        downloadedPath: '/tmp/thudo_updates/thudo-0.2.0-macos-universal.dmg',
      );
      final installer = _FakePlatformUpdateInstaller(
        runtime: const PlatformRuntimeContext(
          platform: UpdateTargetPlatform.macos,
          arch: 'arm64',
          canAutoRelaunch: true,
        ),
      );
      final container = createContainer(
        currentVersion: '0.1.0',
        client: client,
        downloader: downloader,
        installer: installer,
      );
      addTearDown(container.dispose);

      final controller = container.read(appUpdateControllerProvider.notifier);
      final check = await controller.checkForUpdates();

      expect(check, isNotNull);
      expect(check!.hasUpdate, isTrue);
      expect(check.matchedAsset?.name, equals(macDmg.name));
      expect(check.installMode, equals(UpdateInstallMode.autoRelaunch));

      await controller.downloadAndInstall();

      expect(downloader.downloadedAssets, equals(<ReleaseAsset>[macDmg]));
      expect(installer.installInvocations, hasLength(1));
      expect(
        installer.installInvocations.single.mode,
        equals(UpdateInstallMode.autoRelaunch),
      );
      expect(
        installer.installInvocations.single.filePath,
        equals('/tmp/thudo_updates/thudo-0.2.0-macos-universal.dmg'),
      );
    });

    test('Desktop with canAutoRelaunch=false falls back to openReleasePage', () async {
      final release = _release(
        tagName: 'v0.2.0',
        prerelease: false,
        assets: <ReleaseAsset>[_asset('thudo-0.2.0-macos-universal.dmg')],
      );
      final client = _FakeGitHubReleaseClient(<ReleaseInfo>[release]);
      final downloader = _FakeUpdateDownloader();
      final installer = _FakePlatformUpdateInstaller(
        runtime: const PlatformRuntimeContext(
          platform: UpdateTargetPlatform.macos,
          arch: 'arm64',
          canAutoRelaunch: false,
          autoUpdateBlockReason: 'Running from read-only DMG volume.',
        ),
      );
      final container = createContainer(
        currentVersion: '0.1.0',
        client: client,
        downloader: downloader,
        installer: installer,
      );
      addTearDown(container.dispose);

      final controller = container.read(appUpdateControllerProvider.notifier);
      final check = await controller.checkForUpdates();

      expect(check, isNotNull);
      expect(check!.installMode, equals(UpdateInstallMode.openReleasePage));
      expect(check.fallbackReason, contains('只读磁盘镜像'));
    });

    test('openReleasePage falls back to repository Releases homepage when result is null', () async {
      final client = _FakeGitHubReleaseClient(const <ReleaseInfo>[]);
      final downloader = _FakeUpdateDownloader();
      final installer = _FakePlatformUpdateInstaller(
        runtime: const PlatformRuntimeContext(
          platform: UpdateTargetPlatform.macos,
          arch: 'arm64',
        ),
      );
      final container = createContainer(
        currentVersion: '0.1.0',
        client: client,
        downloader: downloader,
        installer: installer,
      );
      addTearDown(container.dispose);

      final controller = container.read(appUpdateControllerProvider.notifier);
      await controller.openReleasePage();

      expect(
        installer.openedUrls,
        equals(<String>['https://github.com/canxin121/thudo/releases']),
      );
    });

    test('cancelDownload aborts active download and restores available phase', () async {
      final completer = Completer<void>();
      final macDmg = _asset('thudo-0.2.0-macos-universal.dmg', size: 2048);
      final release = _release(
        tagName: 'v0.2.0',
        prerelease: false,
        assets: <ReleaseAsset>[macDmg],
      );
      final client = _FakeGitHubReleaseClient(<ReleaseInfo>[release]);
      final downloader = _FakeUpdateDownloader(
        onDownload: ({required asset, onProgress, isCancelled}) async {
          onProgress?.call(512, asset.size);
          await completer.future;
          if (isCancelled?.call() == true) {
            throw const UpdateDownloadCancelledException();
          }
          return const UpdateDownloadResult(
            filePath: '/tmp/unused.dmg',
            sha256: '0',
            checksumVerified: false,
          );
        },
      );
      final installer = _FakePlatformUpdateInstaller(
        runtime: const PlatformRuntimeContext(
          platform: UpdateTargetPlatform.macos,
          arch: 'arm64',
          canAutoRelaunch: true,
        ),
      );
      final container = createContainer(
        currentVersion: '0.1.0',
        client: client,
        downloader: downloader,
        installer: installer,
      );
      addTearDown(container.dispose);

      final controller = container.read(appUpdateControllerProvider.notifier);
      await controller.checkForUpdates();

      final downloadFuture = controller.downloadAndInstall();
      await Future<void>.delayed(Duration.zero);
      expect(
        container.read(appUpdateControllerProvider).phase,
        equals(UpdatePhase.downloading),
      );

      controller.cancelDownload();
      completer.complete();
      await downloadFuture;

      final finalState = container.read(appUpdateControllerProvider);
      expect(finalState.phase, equals(UpdatePhase.available));
      expect(finalState.downloadedBytes, equals(0));
      expect(installer.installInvocations, isEmpty);
    });
  });

  group('AppUpdateDialog', () {
    testWidgets(
      'renders Markdown release notes cleanly, deduplicates openReleasePage button, and supports ignoreCurrentRelease',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 960);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final release = ReleaseInfo(
          tagName: 'v0.3.0',
          version: '0.3.0',
          name: 'THUdo v0.3.0',
          body: '## 新特性\n- 修复 **登录页** 体验\n- 优化 `云同步` 预览',
          htmlUrl: 'https://github.com/canxin121/thudo/releases/tag/v0.3.0',
          prerelease: false,
          publishedAt: DateTime.utc(2026, 12, 13),
          assets: const <ReleaseAsset>[],
        );
        final client = _FakeGitHubReleaseClient(<ReleaseInfo>[release]);
        final downloader = _FakeUpdateDownloader();
        final installer = _FakePlatformUpdateInstaller(
          runtime: const PlatformRuntimeContext(
            platform: UpdateTargetPlatform.ios,
            arch: 'arm64',
          ),
        );

        late ProviderContainer container;
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              appVersionLoaderProvider.overrideWithValue(() async => '0.1.0'),
              githubReleaseClientProvider.overrideWithValue(client),
              updateDownloaderProvider.overrideWithValue(downloader),
              platformUpdateInstallerProvider.overrideWithValue(installer),
            ],
            child: Consumer(
              builder: (context, ref, _) {
                container = ProviderScope.containerOf(context);
                return MaterialApp(
                  home: FTheme(
                    data: FTheme.neutral.light.touch,
                    child: const Scaffold(
                      body: Center(child: AppUpdateDialog()),
                    ),
                  ),
                );
              },
            ),
          ),
        );
        await tester.pump();
        await tester.runAsync(() async {
          for (var i = 0; i < 40; i++) {
            if (container.read(appUpdateControllerProvider).phase ==
                UpdatePhase.available) {
              break;
            }
            await Future<void>.delayed(const Duration(milliseconds: 25));
          }
        });
        await tester.pump();

        // Markdown tokens (## and **) are parsed instead of shown raw.
        expect(find.textContaining('##', findRichText: true), findsNothing);
        expect(find.textContaining('**', findRichText: true), findsNothing);
        expect(find.textContaining('新特性', findRichText: true), findsOneWidget);
        expect(find.textContaining('登录页', findRichText: true), findsOneWidget);

        // openReleasePage mode has only one GitHub button and an ignore button.
        expect(find.text('前往 GitHub 下载'), findsOneWidget);
        expect(find.text('查看 Release 页面'), findsNothing);
        expect(find.text('忽略此版本'), findsOneWidget);

        // Tapping 忽略此版本 marks the release as ignored.
        await tester.tap(
          find.byKey(const ValueKey<String>('update-ignore-release-button')),
        );
        await tester.pump(const Duration(milliseconds: 200));
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 50)),
        );
        await tester.pump(const Duration(milliseconds: 200));

        expect(
          container.read(appUpdateControllerProvider).ignoredVersion,
          equals('v0.3.0'),
        );
      },
    );

    testWidgets(
      'Android installing phase keeps close and reinstall actions available so users are never trapped',
      (tester) async {
        final apk = _asset('thudo-0.4.0-android-arm64-v8a.apk', size: 4096);
        final release = _release(
          tagName: 'v0.4.0',
          prerelease: false,
          assets: <ReleaseAsset>[apk],
        );
        final client = _FakeGitHubReleaseClient(<ReleaseInfo>[release]);
        final downloader = _FakeUpdateDownloader(
          downloadedPath: '/tmp/thudo_updates/thudo-0.4.0-android-arm64-v8a.apk',
        );
        final installer = _FakePlatformUpdateInstaller(
          runtime: const PlatformRuntimeContext(
            platform: UpdateTargetPlatform.android,
            arch: 'arm64-v8a',
          ),
        );
        tester.view.physicalSize = const Size(1280, 960);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        late ProviderContainer container;
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              appVersionLoaderProvider.overrideWithValue(() async => '0.3.0'),
              githubReleaseClientProvider.overrideWithValue(client),
              updateDownloaderProvider.overrideWithValue(downloader),
              platformUpdateInstallerProvider.overrideWithValue(installer),
            ],
            child: Consumer(
              builder: (context, ref, _) {
                container = ProviderScope.containerOf(context);
                return MaterialApp(
                  home: FTheme(
                    data: FTheme.neutral.light.touch,
                    child: const Scaffold(
                      body: Center(child: AppUpdateDialog()),
                    ),
                  ),
                );
              },
            ),
          ),
        );
        await tester.pump();
        await tester.runAsync(() async {
          for (var i = 0; i < 40; i++) {
            if (container.read(appUpdateControllerProvider).phase ==
                UpdatePhase.available) {
              break;
            }
            await Future<void>.delayed(const Duration(milliseconds: 25));
          }
        });
        await tester.pump();

        await tester.runAsync(
          () => container
              .read(appUpdateControllerProvider.notifier)
              .downloadAndInstall(),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));

        expect(
          container.read(appUpdateControllerProvider).phase,
          equals(UpdatePhase.installing),
        );
        expect(find.text('关闭'), findsWidgets);
        expect(
          find.byKey(const ValueKey<String>('update-reinstall-apk-button')),
          findsOneWidget,
        );
      },
    );
  });

  group('resolveAppVersion', () {
    test('prefers compile-time THUDO_APP_VERSION over stripped platform version', () {
      expect(
        resolveAppVersion(
          platformVersion: '0.1.0',
          compiledVersion: 'v0.1.0-alpha.4',
          fallbackVersion: '0.1.0-alpha.3',
        ),
        equals('0.1.0-alpha.4'),
      );
    });

    test('restores prerelease suffix from fallback when platform strips it', () {
      expect(
        resolveAppVersion(
          platformVersion: '0.1.0',
          compiledVersion: '',
          fallbackVersion: '0.1.0-alpha.4',
        ),
        equals('0.1.0-alpha.4'),
      );
    });

    test('preserves platform version when core versions differ or platform has prerelease', () {
      expect(
        resolveAppVersion(
          platformVersion: '0.2.0',
          compiledVersion: '',
          fallbackVersion: '0.1.0-alpha.4',
        ),
        equals('0.2.0'),
      );
      expect(
        resolveAppVersion(
          platformVersion: '0.1.0-alpha.5',
          compiledVersion: '',
          fallbackVersion: '0.1.0-alpha.4',
        ),
        equals('0.1.0-alpha.5'),
      );
    });
  });
}
