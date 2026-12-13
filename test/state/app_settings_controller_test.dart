import 'dart:convert';
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:thudo/data/app_storage_layout.dart';
import 'package:thudo/state/app_settings_controller.dart';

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
  });
}
