import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:thudo/data/app_storage_layout.dart';
import 'package:thudo/data/residence_preferences.dart';
import 'package:thudo/data/thudo_settings_store.dart';
import 'package:thudo/features/overview/widgets/campus_todos.dart';
import 'package:thudo/features/services/laundry_page.dart';
import 'package:thudo/features/widgets/thudo_widget_config_controller.dart';
import 'package:thudo/features/widgets/widget_snapshot.dart';
import 'package:thudo/state/app_settings_controller.dart';

void main() {
  group('AppStorageLayout & ThudoSettingsFileStore 4-layer persistence', () {
    late Directory tempDir;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('thudo_storage_layout_');
    });

    tearDown(() async {
      if (await tempDir.exists()) {
        await tempDir.delete(recursive: true);
      }
    });

    test(
      'persists campus, app, device, residence, and todo stores into their exact 4-layer paths without clobbering on concurrent writes',
      () async {
        Future<Directory> provider() async => tempDir;
        final layout = AppStorageLayout(tempDir);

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
        final todoStore = FileCustomTodoStore(
          supportDirectoryProvider: provider,
        );
        final devicePrefsStore = ThudoSettingsFileStore.devicePrefs(
          supportDirectoryProvider: provider,
        );

        const dormitory = DormitoryLocationPreference(
          building: '紫荆公寓 1 号楼',
          floor: '3',
          room: '321',
        );
        const defaultLaundry = LaundryBuildingPreference(
          provider: 'jieli',
          buildingId: 'building-17',
          buildingName: '紫荆公寓 1 号楼',
        );
        const favLaundry = LaundryBuildingPreference(
          provider: 'haier',
          buildingId: 'zijing-2',
          buildingName: '紫荆2号楼',
        );
        final sampleTodo = CustomTodoItem(
          id: 'todo-1',
          title: '提交实验报告',
          createdAt: DateTime.utc(2026, 12, 13, 10, 0),
        );

        // Concurrent writes across all stores sharing the 4-layer layout.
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
              accentPreset: 'green',
              hideSensitiveAmounts: true,
              ddlUrgentHours: 48,
              electricityLowThreshold: 25.0,
              campusCardLowThreshold: 40.0,
              density: 'compact',
              backgroundOpacity: 80,
              desktopRefreshMinutes: 60,
            ),
          ),
          devicePrefsStore.writeSection('update', <String, dynamic>{
            'includePrerelease': true,
            'ignoredVersion': 'v0.1.0-beta.1',
          }),
          residenceStore.save(
            '2024000001',
            const ResidencePreferences(
              dormitory: dormitory,
              laundryBuilding: defaultLaundry,
            ),
          ),
          laundryFavStore.save(const [favLaundry]),
          todoStore.save([sampleTodo]),
        ]);

        // No loose files at the support root.
        final rootFiles = tempDir.listSync().whereType<File>().toList();
        expect(rootFiles, isEmpty);

        // 1. sync/campus/preferences.json
        expect(await layout.campusPreferencesFile.exists(), isTrue);
        final campusPrefs =
            jsonDecode(await layout.campusPreferencesFile.readAsString())
                as Map<String, dynamic>;
        expect(campusPrefs['version'], 1);
        expect(
          campusPrefs['academic'],
          equals(<String, dynamic>{
            'academicStage': 'graduate',
            'selectedSemester': '2026-2027-1',
          }),
        );
        final laundrySection = campusPrefs['laundry'] as Map<String, dynamic>;
        expect(laundrySection['defaultBuilding'], isA<Map<String, dynamic>>());
        expect(laundrySection['favorites'], isA<List<dynamic>>());
        expect(campusPrefs.containsKey('appearance'), isFalse);
        expect(campusPrefs.containsKey('update'), isFalse);

        // 2. sync/app/preferences.json
        expect(await layout.appPreferencesFile.exists(), isTrue);
        final appPrefs =
            jsonDecode(await layout.appPreferencesFile.readAsString())
                as Map<String, dynamic>;
        expect(appPrefs['version'], 1);
        expect(appPrefs['appearance'], equals(<String, dynamic>{'themeMode': 'dark'}));
        final syncedWidget = appPrefs['widget'] as Map<String, dynamic>;
        expect(syncedWidget['themeStyle'], 'tsinghua_purple');
        expect(syncedWidget['accentPreset'], 'green');
        expect(syncedWidget['hideSensitiveAmounts'], isTrue);
        expect(syncedWidget['ddlUrgentHours'], 48);
        expect(syncedWidget['electricityLowThreshold'], 25.0);
        expect(syncedWidget['campusCardLowThreshold'], 40.0);
        expect(syncedWidget.containsKey('density'), isFalse);
        expect(syncedWidget.containsKey('backgroundOpacity'), isFalse);
        expect(syncedWidget.containsKey('desktopRefreshMinutes'), isFalse);

        // 3. local/app/device_prefs.json
        expect(await layout.devicePrefsFile.exists(), isTrue);
        final devicePrefs =
            jsonDecode(await layout.devicePrefsFile.readAsString())
                as Map<String, dynamic>;
        expect(devicePrefs['version'], 1);
        expect(
          devicePrefs['update'],
          equals(<String, dynamic>{
            'includePrerelease': true,
            'ignoredVersion': 'v0.1.0-beta.1',
          }),
        );
        expect(
          devicePrefs['widget'],
          equals(<String, dynamic>{
            'density': 'compact',
            'backgroundOpacity': 80,
            'desktopRefreshMinutes': 60,
          }),
        );

        // 4. sync/campus/accounts/<hash>/residence.json
        final accountsDir = Directory(
          '${layout.campusSyncDir.path}${Platform.pathSeparator}accounts',
        );
        expect(await accountsDir.exists(), isTrue);
        final accountDirs = accountsDir.listSync().whereType<Directory>().toList();
        expect(accountDirs, hasLength(1));
        final accountHash = accountDirs.single.uri.pathSegments
            .where((segment) => segment.isNotEmpty)
            .last;
        expect(accountHash, isNot(contains('2024000001')));
        final residenceFile = layout.campusResidenceFile(accountHash);
        expect(await residenceFile.exists(), isTrue);

        // 5. sync/campus/todos.json
        expect(await layout.campusTodosFile.exists(), isTrue);
        final todosDecoded =
            jsonDecode(await layout.campusTodosFile.readAsString())
                as Map<String, dynamic>;
        expect(todosDecoded['version'], 1);
        expect((todosDecoded['items'] as List<dynamic>), hasLength(1));

        // Verify every store reads back its exact data intact.
        final loadedApp = await appStore.load();
        expect(loadedApp.themeMode, ThemeMode.dark);
        expect(loadedApp.academicStage, AcademicStage.graduate);
        expect(loadedApp.selectedSemester, '2026-2027-1');

        final loadedWidget = await widgetStore.load();
        expect(loadedWidget.themeStyle, 'tsinghua_purple');
        expect(loadedWidget.accentPreset, 'green');
        expect(loadedWidget.hideSensitiveAmounts, isTrue);
        expect(loadedWidget.ddlUrgentHours, 48);
        expect(loadedWidget.electricityLowThreshold, 25.0);
        expect(loadedWidget.campusCardLowThreshold, 40.0);
        expect(loadedWidget.density, 'compact');
        expect(loadedWidget.backgroundOpacity, 80);
        expect(loadedWidget.desktopRefreshMinutes, 60);

        final loadedUpdate = await devicePrefsStore.readSection('update');
        expect(loadedUpdate?['includePrerelease'], isTrue);
        expect(loadedUpdate?['ignoredVersion'], 'v0.1.0-beta.1');

        final loadedResidence = await residenceStore.load('2024000001');
        expect(loadedResidence.dormitory?.buildingId, 'zijing-1');
        expect(loadedResidence.laundryBuilding?.provider, 'jieli');
        expect(loadedResidence.laundryBuilding?.buildingId, 'building-17');

        final loadedFavs = await laundryFavStore.load();
        expect(loadedFavs.map((e) => e.buildingId).toList(), ['zijing-2']);

        final loadedTodos = await todoStore.load();
        expect(loadedTodos, [sampleTodo]);
      },
    );

    test(
      'backs up corrupt settings JSON to <path>.corrupt before falling back, without creating backup for missing files',
      () async {
        Future<Directory> provider() async => tempDir;
        final store = ThudoSettingsFileStore.appPreferences(
          supportDirectoryProvider: provider,
        );
        final file = (await store.resolveFile())!;
        final backupFile = File('${file.path}.corrupt');

        // Missing file returns null and does not create a .corrupt backup.
        expect(await store.readSection('appearance'), isNull);
        expect(await backupFile.exists(), isFalse);

        // Corrupt JSON containing a sibling section is backed up before fallback.
        await file.parent.create(recursive: true);
        const corruptRaw = '{"version":1,"sibling":{"keep":true},"broken":';
        await file.writeAsString(corruptRaw, flush: true);

        await store.updateSection('appearance', (_) => {'themeMode': 'dark'});

        expect(await backupFile.exists(), isTrue);
        expect(await backupFile.readAsString(), corruptRaw);
        expect(
          await store.readSection('appearance'),
          equals(<String, dynamic>{'themeMode': 'dark'}),
        );
      },
    );
  });
}
