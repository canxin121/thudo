import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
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

    test('defaults to ThemeMode.system and persists themeMode & academicStage', () async {
      final store = FileAppSettingsStore(
        supportDirectoryProvider: () async => tempDir,
      );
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
      final file = File('${tempDir.path}${Platform.pathSeparator}thudo-settings-v1.json');
      await file.writeAsString('{corrupt-json');

      final store = FileAppSettingsStore(
        supportDirectoryProvider: () async => tempDir,
      );
      final loaded = await store.load();
      expect(loaded.themeMode, ThemeMode.system);
      expect(loaded.academicStage, isNull);
    });
  });
}
