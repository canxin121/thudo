import 'dart:convert';
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:thudo/core/refresh_policy.dart';
import 'package:thudo/core/service_data_sync.dart';
import 'package:thudo/core/webview/campus_webview_registry.dart';
import 'package:thudo/data/app_data_reset.dart';
import 'package:thudo/data/app_storage_layout.dart';
import 'package:thudo/state/app_settings_controller.dart';
import 'package:thudo/state/overview_controller.dart';
import 'package:thudo/state/thukit_client_provider.dart';
import 'package:thudo/state/thukit_learn_controller.dart';
import 'package:thudo/state/thukit_registrar_controller.dart';
import 'package:thukit/core.dart' show ThuKitClient;
import 'package:thukit/registrar_calendar.dart' as thukit_registrar
    show AcademicStage;

class _FakeSyncThuKitClient implements ThuKitClient {
  final List<thukit_registrar.AcademicStage> syncedStages = [];
  final List<String> syncedSemesters = [];

  @override
  Future<thukit_registrar.AcademicStage> setAcademicStage(
    thukit_registrar.AcademicStage stage,
  ) async {
    syncedStages.add(stage);
    return stage;
  }

  @override
  Future<String> setSemester(String semester) async {
    syncedSemesters.add(semester);
    return semester;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  group('AppSettingsController & FileAppSettingsStore', () {
    late Directory tempDir;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('thudo_app_settings_');
    });

    tearDown(() async {
      if (await tempDir.exists()) {
        await tempDir.delete(recursive: true);
      }
    });

    test('defaults to ThemeMode.system and persists themeMode & academicStage across split files', () async {
      final store = FileAppSettingsStore(
        supportDirectoryProvider: () async => tempDir,
      );
      final layout = AppStorageLayout(tempDir);
      final container1 = ProviderContainer(
        overrides: [appSettingsStoreProvider.overrideWithValue(store)],
      );
      addTearDown(container1.dispose);

      expect(container1.read(appSettingsProvider).themeMode, ThemeMode.system);
      expect(container1.read(appSettingsProvider).academicStage, isNull);

      await container1
          .read(appSettingsProvider.notifier)
          .setThemeMode(ThemeMode.dark);
      await container1
          .read(appSettingsProvider.notifier)
          .setAcademicStage(AcademicStage.graduate);

      expect(container1.read(appSettingsProvider).themeMode, ThemeMode.dark);
      expect(
        container1.read(appSettingsProvider).academicStage,
        AcademicStage.graduate,
      );

      // Verify split persistence across sync/campus/preferences.json and sync/app/preferences.json.
      final campusJson =
          jsonDecode(await layout.campusPreferencesFile.readAsString())
              as Map<String, dynamic>;
      expect(
        (campusJson['academic'] as Map<String, dynamic>)['academicStage'],
        'graduate',
      );
      final appJson =
          jsonDecode(await layout.appPreferencesFile.readAsString())
              as Map<String, dynamic>;
      expect(
        (appJson['appearance'] as Map<String, dynamic>)['themeMode'],
        'dark',
      );

      // Verify persistence in a fresh ProviderContainer.
      final container2 = ProviderContainer(
        overrides: [appSettingsStoreProvider.overrideWithValue(store)],
      );
      addTearDown(container2.dispose);
      await container2.read(appSettingsProvider.notifier).reload();

      expect(container2.read(appSettingsProvider).themeMode, ThemeMode.dark);
      expect(
        container2.read(appSettingsProvider).academicStage,
        AcademicStage.graduate,
      );
    });

    test('falls back to defaults when settings JSON is corrupted', () async {
      final layout = AppStorageLayout(tempDir);
      await layout.campusPreferencesFile.parent.create(recursive: true);
      await layout.campusPreferencesFile.writeAsString('{corrupt-json');
      await layout.appPreferencesFile.parent.create(recursive: true);
      await layout.appPreferencesFile.writeAsString('{corrupt-json');

      final store = FileAppSettingsStore(
        supportDirectoryProvider: () async => tempDir,
      );
      final loaded = await store.load();
      expect(loaded.themeMode, ThemeMode.system);
      expect(loaded.academicStage, isNull);
    });

    testWidgets(
      'clearLocalCampusCaches clears only <root>/cache and preserves sync, local, and vault',
      (tester) async {
        final layout = AppStorageLayout(tempDir);
        final cachedFile = File(
          '${layout.thukitExtraCacheDir.path}${Platform.pathSeparator}extra.json',
        );
        final syncFile = layout.campusPreferencesFile;
        final localFile = layout.devicePrefsFile;
        final vaultFile = File(
          '${layout.vaultCredentialsDir.path}${Platform.pathSeparator}cred.json',
        );

        await tester.runAsync(() async {
          await cachedFile.parent.create(recursive: true);
          await cachedFile.writeAsString('{"cached":true}');

          await syncFile.parent.create(recursive: true);
          await syncFile.writeAsString('{"version":1}');

          await localFile.parent.create(recursive: true);
          await localFile.writeAsString('{"version":1}');

          await vaultFile.parent.create(recursive: true);
          await vaultFile.writeAsString('{"secret":true}');
        });

        var extraCleared = false;
        late WidgetRef capturedRef;
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              appSupportDirectoryProvider.overrideWithValue(
                () async => tempDir,
              ),
              rustApplicationDataDirectoryProvider.overrideWithValue(
                () async => null,
              ),
              extraServiceCacheClearerProvider.overrideWithValue(() async {
                extraCleared = true;
              }),
            ],
            child: Consumer(
              builder: (context, ref, _) {
                capturedRef = ref;
                return const SizedBox.shrink();
              },
            ),
          ),
        );

        await tester.runAsync(() async {
          await clearLocalCampusCaches(capturedRef);

          expect(extraCleared, isTrue);
          expect(await cachedFile.exists(), isFalse);
          expect(await layout.cacheDir.list().isEmpty, isTrue);
          expect(await syncFile.exists(), isTrue);
          expect(await localFile.exists(), isTrue);
          expect(await vaultFile.exists(), isTrue);
        });
      },
    );

    testWidgets(
      'clearLocalCampusCaches removes disposable Rust caches while preserving session, credential, and personal files, and resets sync bus last',
      (tester) async {
        final rustDir = Directory.systemTemp.createTempSync(
          'thudo_rust_cache_test_',
        );
        addTearDown(() {
          if (rustDir.existsSync()) {
            rustDir.deleteSync(recursive: true);
          }
          CampusWebViewRegistry.debugCanonicalUrlLoader = null;
          CampusWebViewRegistry.clearCanonicalUrlCache();
          ServiceRefreshCoordinator.instance.resetAll();
          ServiceDataSyncBus.instance.reset();
        });

        final sep = Platform.pathSeparator;
        final disposableFiles = <File>[
          File('${rustDir.path}${sep}cache${sep}overview.json'),
          File('${rustDir.path}${sep}service_cache${sep}library.json'),
          File('${rustDir.path}${sep}cache-learn.json'),
          File('${rustDir.path}${sep}cache-learn.json.lock'),
          File('${rustDir.path}${sep}thudo-overview-2026-04-12.json'),
          File('${rustDir.path}${sep}thudo-overview-2026-04-12.lock'),
          File('${rustDir.path}${sep}2025-2026-2-semester-schedule.json'),
          File('${rustDir.path}${sep}2025-2026-2-semester-schedule.json.lock'),
        ];
        final preservedFiles = <File>[
          File('${rustDir.path}${sep}auth-credentials'),
          File('${rustDir.path}${sep}auth-credentials.lock'),
          File('${rustDir.path}${sep}cookies.json'),
          File('${rustDir.path}$sep.thudo-device-fingerprint'),
          File('${rustDir.path}${sep}experience-v1.json'),
          File('${rustDir.path}${sep}personal-schedule.json'),
          File('${rustDir.path}${sep}schedule_edits_2025.json'),
          File('${rustDir.path}${sep}sync${sep}preferences.json'),
        ];

        await tester.runAsync(() async {
          for (final file in [...disposableFiles, ...preservedFiles]) {
            await file.parent.create(recursive: true);
            await file.writeAsString('{"synthetic":true}');
          }
        });

        // Seed in-memory caches and sync bus before clearing.
        CampusWebViewRegistry.debugCanonicalUrlLoader = (_) async =>
            'https://example.tsinghua.edu.cn/canonical';
        await tester.runAsync(() async {
          await CampusWebViewRegistry.canonicalFlowUrl(
            CampusWebViewRegistry.flowElectricityRecharge,
          );
        });
        expect(
          CampusWebViewRegistry.cachedCanonicalUrl(
            CampusWebViewRegistry.flowElectricityRecharge,
          ),
          isNotNull,
        );
        ServiceRefreshCoordinator.instance.recordFailure('campus_card');
        expect(
          ServiceRefreshCoordinator.instance.isInBackoff('campus_card'),
          isTrue,
        );
        ServiceDataSyncBus.instance.notifyUpdated('campus_card');
        expect(ServiceDataSyncBus.instance.revisionOf('campus_card'), 1);

        var diskClearedBeforeBusReset = false;
        void onBusEvent() {
          if (ServiceDataSyncBus.instance.revisionOf('campus_card') == 0) {
            diskClearedBeforeBusReset = !disposableFiles.first.existsSync();
          }
        }

        ServiceDataSyncBus.instance.addListener(onBusEvent);
        addTearDown(() => ServiceDataSyncBus.instance.removeListener(onBusEvent));

        late WidgetRef capturedRef;
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              appSupportDirectoryProvider.overrideWithValue(
                () async => tempDir,
              ),
              rustApplicationDataDirectoryProvider.overrideWithValue(
                () async => rustDir,
              ),
              extraServiceCacheClearerProvider.overrideWithValue(() async {}),
            ],
            child: Consumer(
              builder: (context, ref, _) {
                capturedRef = ref;
                return const SizedBox.shrink();
              },
            ),
          ),
        );

        await tester.runAsync(() async {
          await clearLocalCampusCaches(capturedRef);

          for (final file in disposableFiles) {
            expect(
              await file.exists(),
              isFalse,
              reason: 'Expected disposable cache to be removed: ${file.path}',
            );
          }
          expect(
            await Directory('${rustDir.path}${sep}cache').exists(),
            isFalse,
          );
          expect(
            await Directory('${rustDir.path}${sep}service_cache').exists(),
            isFalse,
          );
          for (final file in preservedFiles) {
            expect(
              await file.exists(),
              isTrue,
              reason: 'Expected session/personal file to be preserved: ${file.path}',
            );
          }
          expect(
            CampusWebViewRegistry.cachedCanonicalUrl(
              CampusWebViewRegistry.flowElectricityRecharge,
            ),
            isNull,
          );
          expect(
            ServiceRefreshCoordinator.instance.isInBackoff('campus_card'),
            isFalse,
          );
          expect(ServiceDataSyncBus.instance.revisionOf('campus_card'), 0);
          expect(diskClearedBeforeBusReset, isTrue);
        });
      },
    );

    test(
      'setAcademicStage and setSelectedSemester sync active ThuKitClient and invalidate semester caches',
      () async {
        final fakeClient = _FakeSyncThuKitClient();
        final store = FileAppSettingsStore(
          supportDirectoryProvider: () async => tempDir,
        );
        var gradesBuilds = 0;
        var examsBuilds = 0;
        var scheduleBuilds = 0;
        var learnBuilds = 0;
        var overviewScheduleBuilds = 0;

        final container = ProviderContainer(
          overrides: [
            appSettingsStoreProvider.overrideWithValue(store),
            thuKitClientProvider.overrideWith((ref) async => fakeClient),
            thuKitGradesProvider.overrideWithBuild((ref, notifier) async {
              gradesBuilds++;
              throw StateError('stub');
            }),
            thuKitExamsProvider.overrideWithBuild((ref, notifier) async {
              examsBuilds++;
              throw StateError('stub');
            }),
            thuKitSemesterScheduleProvider.overrideWithBuild((
              ref,
              notifier,
            ) async {
              scheduleBuilds++;
              throw StateError('stub');
            }),
            thuKitLearnCoursesProvider.overrideWithBuild((ref, notifier) async {
              learnBuilds++;
              throw StateError('stub');
            }),
            overviewSemesterScheduleProvider.overrideWith((ref) async {
              overviewScheduleBuilds++;
              return null;
            }),
          ],
        );
        addTearDown(container.dispose);

        // Prime thuKitClientProvider and semester-scoped providers.
        await container.read(thuKitClientProvider.future);
        final subs = [
          container.listen(thuKitGradesProvider, (_, _) {}),
          container.listen(thuKitExamsProvider, (_, _) {}),
          container.listen(thuKitSemesterScheduleProvider, (_, _) {}),
          container.listen(thuKitLearnCoursesProvider, (_, _) {}),
          container.listen(overviewSemesterScheduleProvider, (_, _) {}),
        ];
        for (final sub in subs) {
          addTearDown(sub.close);
        }
        await Future<void>.delayed(Duration.zero);
        expect(gradesBuilds, 1);
        expect(examsBuilds, 1);
        expect(scheduleBuilds, 1);
        expect(learnBuilds, 1);
        expect(overviewScheduleBuilds, 1);

        await container
            .read(appSettingsProvider.notifier)
            .setAcademicStage(AcademicStage.graduate);
        expect(fakeClient.syncedStages, [thukit_registrar.AcademicStage.graduate]);

        await container
            .read(appSettingsProvider.notifier)
            .setSelectedSemester('2025-2026-2');
        await Future<void>.delayed(Duration.zero);

        expect(fakeClient.syncedSemesters, ['2025-2026-2']);
        expect(gradesBuilds, greaterThanOrEqualTo(2));
        expect(examsBuilds, greaterThanOrEqualTo(2));
        expect(scheduleBuilds, greaterThanOrEqualTo(2));
        expect(learnBuilds, greaterThanOrEqualTo(2));
        expect(overviewScheduleBuilds, greaterThanOrEqualTo(2));
      },
    );
  });
}
