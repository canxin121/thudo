import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:thudo/core/refresh_policy.dart';
import 'package:thudo/core/webview/campus_webview_registry.dart';
import 'package:thudo/data/app_data_reset.dart';
import 'package:thudo/data/app_storage_layout.dart';
import 'package:thudo/data/campus_runtime.dart';
import 'package:thudo/features/widgets/thudo_widget_coordinator.dart';
import 'package:thudo/features/widgets/thudo_widget_sync_service.dart';
import 'package:thudo/state/app_settings_controller.dart';
import 'package:thudo/state/campus_auth_controller.dart';
import 'package:widgets_kit/widgets_kit.dart';

class _FakeWidgetsKitAdapter implements ThudoWidgetsKitAdapter {
  final saved = <String, Object?>{};
  int updateCalls = 0;

  @override
  Future<bool?> cancelScheduledWidgetUpdates({
    String? name,
    String? androidName,
    String? qualifiedAndroidName,
  }) async => true;

  @override
  Future<List<WidgetsKitInfo>> getInstalledWidgets() async => const [];

  @override
  Future<T?> getWidgetData<T>(
    String id, {
    T? defaultValue,
    String? appGroupId,
  }) async => saved[id] as T? ?? defaultValue;

  @override
  Future<Uri?> initiallyLaunchedFromWidgetsKit() async => null;

  @override
  Future<bool?> isRequestPinWidgetSupported() async => false;

  @override
  Future<bool?> registerInteractivityCallback(
    FutureOr<void> Function(Uri?) callback,
  ) async => true;

  @override
  Future<void> requestPinWidget({
    String? name,
    String? androidName,
    String? qualifiedAndroidName,
  }) async {}

  @override
  Future<bool?> saveWidgetData<T>(
    String id,
    T? data, {
    String? appGroupId,
  }) async {
    saved[id] = data;
    return true;
  }

  @override
  Future<bool?> scheduleWidgetUpdates(
    List<DateTime> updateTimes, {
    String? name,
    String? androidName,
    String? qualifiedAndroidName,
  }) async => true;

  @override
  Future<bool?> setAppGroupId(String groupId) async => true;

  @override
  Future<bool?> updateWidget({
    String? name,
    String? androidName,
    String? iOSName,
    String? qualifiedAndroidName,
  }) async {
    updateCalls++;
    return true;
  }

  @override
  Stream<Uri?> get widgetClicked => const Stream<Uri?>.empty();
}

class _TrackingRuntime
    implements CampusRuntimeGateway, CampusRuntimeStatusSource {
  int logoutCalls = 0;
  int disposeCalls = 0;
  final _controller = StreamController<CampusRuntimeStatus>.broadcast();

  @override
  Stream<CampusRuntimeStatus> get statusChanges => _controller.stream;

  @override
  void disposeLifecycle() {
    disposeCalls++;
    unawaited(_controller.close());
  }

  @override
  Future<CampusRuntimeStatus> status() async => const CampusRuntimeStatus(
    state: 'signed_out',
    username: null,
    secondFactorMethods: [],
    maskedPhone: null,
    overviewAvailable: false,
    automaticRecoveryEnabled: false,
    error: null,
  );

  @override
  Future<CampusRuntimeStatus> logout() async {
    logoutCalls++;
    return status();
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  group('AppStorageLayout.resolveRustApplicationDataDir', () {
    test('resolves macOS container path for both non-sandboxed and sandboxed HOME', () {
      final nonSandboxed = AppStorageLayout.resolveRustApplicationDataDir(
        environment: const {'HOME': '/Users/alice'},
        operatingSystem: 'macos',
      );
      expect(
        nonSandboxed?.path,
        '/Users/alice/Library/Containers/io.github.canxin121.thudo/Data/Library/Application Support/THUdo',
      );

      final sandboxed = AppStorageLayout.resolveRustApplicationDataDir(
        environment: const {
          'HOME': '/Users/alice/Library/Containers/io.github.canxin121.thudo/Data',
        },
        operatingSystem: 'macos',
      );
      expect(
        sandboxed?.path,
        '/Users/alice/Library/Containers/io.github.canxin121.thudo/Data/Library/Application Support/THUdo',
      );
    });

    test('honors absolute session dir overrides and rejects relative ones', () {
      final override = AppStorageLayout.resolveRustApplicationDataDir(
        environment: const {
          'HOME': '/Users/alice',
          'THUDO_SESSION_DIR': '/tmp/custom-thudo-session',
        },
        operatingSystem: 'macos',
      );
      expect(override?.path, '/tmp/custom-thudo-session');

      final legacy = AppStorageLayout.resolveRustApplicationDataDir(
        environment: const {
          'HOME': '/Users/alice',
          'THYOU_SESSION_DIR': '/tmp/legacy-thyou',
        },
        operatingSystem: 'linux',
      );
      expect(legacy?.path, '/tmp/legacy-thyou');

      final invalid = AppStorageLayout.resolveRustApplicationDataDir(
        environment: const {
          'HOME': '/Users/alice',
          'THUDO_SESSION_DIR': 'relative/path',
        },
        operatingSystem: 'macos',
      );
      expect(invalid, isNull);
    });

    test('resolves Linux, Windows, iOS, and Android defaults', () {
      expect(
        AppStorageLayout.resolveRustApplicationDataDir(
          environment: const {
            'HOME': '/home/alice',
            'XDG_DATA_HOME': '/var/data',
          },
          operatingSystem: 'linux',
        )?.path,
        '/var/data/THUdo',
      );
      expect(
        AppStorageLayout.resolveRustApplicationDataDir(
          environment: const {'HOME': '/home/alice'},
          operatingSystem: 'linux',
        )?.path,
        '/home/alice/.local/share/THUdo',
      );
      expect(
        AppStorageLayout.resolveRustApplicationDataDir(
          environment: const {'LOCALAPPDATA': r'C:\Users\Alice\AppData\Local'},
          operatingSystem: 'windows',
        )?.path,
        r'C:\Users\Alice\AppData\Local\THUdo',
      );
      expect(
        AppStorageLayout.resolveRustApplicationDataDir(
          environment: const {'HOME': '/var/mobile/Containers/App'},
          operatingSystem: 'ios',
        )?.path,
        '/var/mobile/Containers/App/Library/Application Support/THUdo',
      );
      expect(
        AppStorageLayout.resolveRustApplicationDataDir(
          environment: const {'HOME': '/data/user/0/io.github.canxin121.thudo'},
          operatingSystem: 'android',
        )?.path,
        '/data/user/0/io.github.canxin121.thudo/files/THUdo',
      );
    });
  });

  group('resetAllLocalAppData', () {
    late Directory supportDir;
    late Directory rustDir;
    late Directory tempDir;

    setUp(() async {
      supportDir = await Directory.systemTemp.createTemp('thudo_reset_support_');
      rustDir = await Directory.systemTemp.createTemp('thudo_reset_rust_');
      tempDir = await Directory.systemTemp.createTemp('thudo_reset_temp_');
    });

    tearDown(() async {
      for (final dir in [supportDir, rustDir, tempDir]) {
        if (await dir.exists()) {
          await dir.delete(recursive: true);
        }
      }
    });

    testWidgets(
      'wipes Flutter 4-layer storage, legacy files, Rust data, temp updates, widget snapshot, and resets providers',
      (tester) async {
        final layout = AppStorageLayout(supportDir);
        final flutterFiles = <File>[
          layout.campusPreferencesFile,
          layout.campusTodosFile,
          layout.appPreferencesFile,
          layout.devicePrefsFile,
          File('${layout.vaultCredentialsDir.path}${Platform.pathSeparator}c.json'),
          File('${layout.thukitExtraCacheDir.path}${Platform.pathSeparator}e.json'),
          File('${supportDir.path}${Platform.pathSeparator}thudo-settings-v1.json'),
          File(
            '${supportDir.path}${Platform.pathSeparator}campus_life_extra_prefs.json',
          ),
        ];
        final rustFiles = <File>[
          File('${rustDir.path}${Platform.pathSeparator}campus-session-v1.json'),
          File('${rustDir.path}${Platform.pathSeparator}campus-account-v1.json'),
          File(
            '${rustDir.path}${Platform.pathSeparator}credentials${Platform.pathSeparator}credential-v1-test.json',
          ),
          File(
            '${rustDir.path}${Platform.pathSeparator}cache${Platform.pathSeparator}campus-cache.json',
          ),
        ];
        final updatePart = File(
          '${tempDir.path}${Platform.pathSeparator}thudo_updates${Platform.pathSeparator}THUdo.dmg.part',
        );

        await tester.runAsync(() async {
          for (final file in [...flutterFiles, ...rustFiles, updatePart]) {
            await file.parent.create(recursive: true);
            await file.writeAsString('{"synthetic":true}');
          }
        });

        final runtime = _TrackingRuntime();
        var runtimeBuilds = 0;
        var extraCleared = false;
        var afterInvalidateCalled = false;
        final widgetAdapter = _FakeWidgetsKitAdapter();
        final widgetService = ThudoWidgetSyncService(
          adapter: widgetAdapter,
          platformResolver: () => TargetPlatform.macOS,
          isWebOverride: false,
        );

        late WidgetRef capturedRef;
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              campusRuntimeProvider.overrideWith((ref) async {
                runtimeBuilds++;
                return runtime;
              }),
              appSupportDirectoryProvider.overrideWithValue(
                () async => supportDir,
              ),
              rustApplicationDataDirectoryProvider.overrideWithValue(
                () async => rustDir,
              ),
              appTempDirectoryProvider.overrideWithValue(() async => tempDir),
              extraServiceCacheClearerProvider.overrideWithValue(() async {
                extraCleared = true;
              }),
              thudoWidgetSyncServiceProvider.overrideWithValue(widgetService),
            ],
            child: Consumer(
              builder: (context, ref, _) {
                capturedRef = ref;
                ref.watch(campusRuntimeProvider);
                return const SizedBox.shrink();
              },
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(runtimeBuilds, 1);

        CampusWebViewRegistry.debugCanonicalUrlLoader = (_) async =>
            'https://example.tsinghua.edu.cn/reset-test';
        addTearDown(() {
          CampusWebViewRegistry.debugCanonicalUrlLoader = null;
          CampusWebViewRegistry.clearCanonicalUrlCache();
          ServiceRefreshCoordinator.instance.resetAll();
        });
        await tester.runAsync(() async {
          await CampusWebViewRegistry.canonicalFlowUrl(
            CampusWebViewRegistry.flowElectricityRecharge,
          );
        });
        ServiceRefreshCoordinator.instance.recordFailure('overview');
        expect(
          CampusWebViewRegistry.cachedCanonicalUrl(
            CampusWebViewRegistry.flowElectricityRecharge,
          ),
          isNotNull,
        );
        expect(ServiceRefreshCoordinator.instance.isInBackoff('overview'), isTrue);

        late AppDataResetReport report;
        await tester.runAsync(() async {
          report = await resetAllLocalAppData(
            capturedRef,
            onAfterInvalidate: () => afterInvalidateCalled = true,
          );
        });
        await tester.pumpAndSettle();

        expect(report.isComplete, isTrue);
        expect(report.failedTargets, isEmpty);
        expect(report.widgetStorageCleared, isTrue);
        expect(report.deletedEntriesCount, greaterThan(0));
        expect(extraCleared, isTrue);
        expect(afterInvalidateCalled, isTrue);
        expect(runtime.logoutCalls, 1);
        expect(runtime.disposeCalls, 1);
        expect(runtimeBuilds, 2);
        expect(widgetAdapter.updateCalls, greaterThan(0));
        expect(
          CampusWebViewRegistry.cachedCanonicalUrl(
            CampusWebViewRegistry.flowElectricityRecharge,
          ),
          isNull,
        );
        expect(ServiceRefreshCoordinator.instance.isInBackoff('overview'), isFalse);

        await tester.runAsync(() async {
          expect(await supportDir.exists(), isTrue);
          expect(await supportDir.list().isEmpty, isTrue);
          expect(await rustDir.exists(), isTrue);
          expect(await rustDir.list().isEmpty, isTrue);
          expect(await updatePart.parent.exists(), isFalse);
        });
      },
    );

    testWidgets(
      'refuses to traverse a symlink storage root and reports it as failed',
      (tester) async {
        final outsideDir = Directory.systemTemp.createTempSync(
          'thudo_outside_',
        );
        final outsideFile = File(
          '${outsideDir.path}${Platform.pathSeparator}keep.txt',
        );
        final linkPath =
            '${tempDir.path}${Platform.pathSeparator}symlink_rust_root';

        outsideFile.writeAsStringSync('do-not-delete');
        Link(linkPath).createSync(outsideDir.path);
        addTearDown(() {
          if (outsideDir.existsSync()) {
            outsideDir.deleteSync(recursive: true);
          }
        });

        final widgetAdapter = _FakeWidgetsKitAdapter();
        final widgetService = ThudoWidgetSyncService(
          adapter: widgetAdapter,
          platformResolver: () => TargetPlatform.macOS,
          isWebOverride: false,
        );

        late WidgetRef capturedRef;
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              campusRuntimeProvider.overrideWith(
                (ref) async => _TrackingRuntime(),
              ),
              appSupportDirectoryProvider.overrideWithValue(
                () async => supportDir,
              ),
              rustApplicationDataDirectoryProvider.overrideWithValue(
                () async => Directory(linkPath),
              ),
              appTempDirectoryProvider.overrideWithValue(() async => tempDir),
              extraServiceCacheClearerProvider.overrideWithValue(() async {}),
              thudoWidgetSyncServiceProvider.overrideWithValue(widgetService),
            ],
            child: Consumer(
              builder: (context, ref, _) {
                capturedRef = ref;
                return const SizedBox.shrink();
              },
            ),
          ),
        );

        late AppDataResetReport report;
        await tester.runAsync(() async {
          report = await resetAllLocalAppData(capturedRef);
        });

        expect(report.isComplete, isFalse);
        expect(report.failedTargets, contains('运行时数据目录'));
        expect(outsideFile.existsSync(), isTrue);
      },
    );
  });

  group('AppStorageLayout.migrateLegacyMacOsNonSecretDataIfNeeded', () {
    test(
      'copies missing non-secret preferences and caches without touching vault or overwriting newer files',
      () async {
        final legacyRoot = await Directory.systemTemp.createTemp(
          'thudo_macos_legacy_',
        );
        final destRoot = await Directory.systemTemp.createTemp(
          'thudo_macos_dest_',
        );
        addTearDown(() async {
          if (await legacyRoot.exists()) {
            await legacyRoot.delete(recursive: true);
          }
          if (await destRoot.exists()) {
            await destRoot.delete(recursive: true);
          }
        });

        final legacyLayout = AppStorageLayout(legacyRoot);
        final destLayout = AppStorageLayout(destRoot);

        // Non-secret files in legacy sandboxed container.
        await legacyLayout.campusTodosFile.parent.create(recursive: true);
        await legacyLayout.campusTodosFile.writeAsString('{"todos":["a"]}');
        await legacyLayout.appPreferencesFile.parent.create(recursive: true);
        await legacyLayout.appPreferencesFile.writeAsString('{"theme":"old"}');
        final legacyExtraCache = File(
          '${legacyRoot.path}/ThuKit/cache/extra_service/sc_public/bus.json',
        );
        await legacyExtraCache.parent.create(recursive: true);
        await legacyExtraCache.writeAsString('{"bus":true}');
        final legacyClientCache = File(
          '${legacyLayout.thukitClientCacheDir.path}/sc_public/laundry.json',
        );
        await legacyClientCache.parent.create(recursive: true);
        await legacyClientCache.writeAsString('{"laundry":true}');

        // Vault files must NEVER be migrated across roots.
        final legacyVaultFile = File(
          '${legacyLayout.vaultCredentialsDir.path}/secret.json',
        );
        await legacyVaultFile.parent.create(recursive: true);
        await legacyVaultFile.writeAsString('{"vault":true}');

        // Existing newer file at destination must NOT be overwritten.
        await destLayout.appPreferencesFile.parent.create(recursive: true);
        await destLayout.appPreferencesFile.writeAsString('{"theme":"new"}');

        final copied = await AppStorageLayout.migrateLegacyMacOsNonSecretDataIfNeeded(
          destLayout,
          legacyRootOverride: legacyRoot,
          operatingSystem: 'macos',
          force: true,
        );

        expect(copied, 3);
        expect(
          await destLayout.campusTodosFile.readAsString(),
          '{"todos":["a"]}',
        );
        expect(
          await destLayout.appPreferencesFile.readAsString(),
          '{"theme":"new"}',
        );
        expect(
          await File(
            '${destLayout.thukitExtraCacheDir.path}/sc_public/bus.json',
          ).readAsString(),
          '{"bus":true}',
        );
        expect(
          await File(
            '${destLayout.thukitClientCacheDir.path}/sc_public/laundry.json',
          ).readAsString(),
          '{"laundry":true}',
        );
        expect(
          await File(
            '${destLayout.vaultCredentialsDir.path}/secret.json',
          ).exists(),
          isFalse,
        );
      },
    );
  });
}
