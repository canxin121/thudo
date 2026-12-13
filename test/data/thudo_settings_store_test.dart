import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:thudo/data/residence_preferences.dart';
import 'package:thudo/data/thudo_settings_store.dart';
import 'package:thudo/features/services/laundry_page.dart';
import 'package:thudo/features/widgets/thudo_widget_config_controller.dart';
import 'package:thudo/features/widgets/widget_snapshot.dart';
import 'package:thudo/state/app_settings_controller.dart';

void main() {
  group('ThudoSettingsFileStore unified persistence', () {
    late Directory tempDir;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('thudo_unified_cfg_');
    });

    tearDown(() async {
      if (await tempDir.exists()) {
        await tempDir.delete(recursive: true);
      }
    });

    test(
      'merges app, update, widget, and laundry preferences into one thudo-settings-v1.json without clobbering on concurrent writes',
      () async {
        Future<Directory> provider() async => tempDir;
        final appStore = FileAppSettingsStore(
          supportDirectoryProvider: provider,
        );
        final widgetStore = FileThudoWidgetConfigStore(
          supportDirectoryProvider: provider,
        );
        final residenceStore = FileResidencePreferencesStore(
          supportDirectoryProvider: provider,
        );
        final laundryFavStore = LaundryFavoriteBuildingsStore(
          directoryProvider: provider,
        );
        final rawStore = ThudoSettingsFileStore(
          supportDirectoryProvider: provider,
        );

        const defaultLaundry = LaundryBuildingPreference(
          provider: 'haier',
          buildingId: 'zijing-1',
          buildingName: '紫荆1号楼',
        );
        const favLaundry = LaundryBuildingPreference(
          provider: 'haier',
          buildingId: 'zijing-2',
          buildingName: '紫荆2号楼',
        );

        // Concurrent writes across all 5 merged preference domains.
        await Future.wait([
          appStore.save(
            const AppSettingsState(
              themeMode: ThemeMode.dark,
              academicStage: AcademicStage.graduate,
              selectedSemester: '2026-2027-1',
            ),
          ),
          widgetStore.save(
            const ThudoWidgetConfig(
              themeStyle: 'tsinghua_purple',
              density: 'compact',
            ),
          ),
          rawStore.writeSection('update', <String, dynamic>{
            'includePrerelease': true,
            'ignoredVersion': 'v0.1.0-beta.1',
          }),
          residenceStore.save(
            '2024000001',
            const ResidencePreferences(laundryBuilding: defaultLaundry),
          ),
          laundryFavStore.save(const [favLaundry]),
        ]);

        // Only ONE settings JSON file exists at the support root.
        final rootFiles = tempDir
            .listSync()
            .whereType<File>()
            .map((f) => f.uri.pathSegments.last)
            .toList();
        expect(rootFiles, [ThudoSettingsFileStore.fileName]);

        // Verify JSON envelope structure.
        final settingsFile = File(
          '${tempDir.path}${Platform.pathSeparator}${ThudoSettingsFileStore.fileName}',
        );
        final decoded =
            jsonDecode(await settingsFile.readAsString())
                as Map<String, dynamic>;
        expect(decoded['version'], 1);
        expect(decoded.keys, containsAll(['app', 'widget', 'update', 'laundry']));

        // Verify every store reads back its exact data intact.
        final loadedApp = await appStore.load();
        expect(loadedApp.themeMode, ThemeMode.dark);
        expect(loadedApp.academicStage, AcademicStage.graduate);
        expect(loadedApp.selectedSemester, '2026-2027-1');

        final loadedWidget = await widgetStore.load();
        expect(loadedWidget.themeStyle, 'tsinghua_purple');
        expect(loadedWidget.density, 'compact');

        final loadedUpdate = await rawStore.readSection('update');
        expect(loadedUpdate?['includePrerelease'], isTrue);
        expect(loadedUpdate?['ignoredVersion'], 'v0.1.0-beta.1');

        final loadedResidence = await residenceStore.load('2024000001');
        expect(loadedResidence.laundryBuilding?.buildingId, 'zijing-1');

        final loadedFavs = await laundryFavStore.load();
        expect(loadedFavs.map((e) => e.buildingId).toList(), ['zijing-2']);
      },
    );
  });
}
