import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:thudo/data/laundry_read.dart';
import 'package:thudo/data/residence_preferences.dart';
import 'package:thudo/features/services/laundry_page.dart';
import 'package:thudo/state/residence_preferences_controller.dart';
import 'package:thudo/state/thukit_laundry_controller.dart';
import 'package:thukit/laundry.dart' as sdk;

import '../support/inspection_rendering.dart';

const _preferences = ResidencePreferences(
  dormitory: DormitoryLocationPreference(
    building: '示例公寓 1 号楼',
    floor: '3',
    room: '321',
  ),
  laundryBuilding: LaundryBuildingPreference(
    provider: 'jieli',
    buildingId: 'example-building',
    buildingName: '示例公寓 1 号楼',
    roomName: '三层洗衣房',
  ),
);

final _report = sdk.LaundryRoomsReport(
  provider: 'jieli',
  rooms: [
    sdk.LaundryRoom(
      name: '一层洗衣房',
      machines: const [
        sdk.LaundryMachine(
          name: '01 号机',
          kind: '洗衣机',
          room: '东侧',
          status: sdk.LaundryStatus.idle,
          etaMinutes: null,
        ),
      ],
    ),
    sdk.LaundryRoom(
      name: '三层洗衣房',
      machines: const [
        sdk.LaundryMachine(
          name: '03 号机',
          kind: '洗衣机',
          room: '东侧',
          status: sdk.LaundryStatus.working,
          etaMinutes: 12,
        ),
        sdk.LaundryMachine(
          name: '04 号机',
          kind: '烘干机',
          room: '西侧',
          status: sdk.LaundryStatus.idle,
          etaMinutes: null,
        ),
      ],
    ),
  ],
  failedCategories: const [],
  fetchedAt: DateTime.utc(2026, 10, 3, 7, 30),
);

void main() {
  test('unknown laundry states do not claim every machine is busy', () {
    final report = sdk.LaundryRoomsReport(
      provider: 'jieli',
      rooms: [
        sdk.LaundryRoom(
          name: '一层洗衣房',
          machines: const [
            sdk.LaundryMachine(
              name: '01 号机',
              kind: '洗衣机',
              room: '东侧',
              status: sdk.LaundryStatus.unknown,
              etaMinutes: null,
            ),
          ],
        ),
      ],
      failedCategories: const [],
      fetchedAt: null,
    );
    expect(laundryMachineHeadline(report), '暂无已确认空闲设备');
    expect(laundryMachineSummary(report), contains('暂无已确认空闲设备'));
  });

  test('home laundry summary counts only the selected room', () {
    expect(laundryMachineHeadline(_report, roomName: '三层洗衣房'), '1 台空闲');
    expect(laundryMachineSummary(_report, roomName: '三层洗衣房'), '2 台设备 · 1 台使用中');
    expect(laundryMachineHeadline(_report), '2 台空闲');
    expect(
      laundryMachineSummary(_report, roomName: '未返回的洗衣房'),
      contains('常用洗衣房暂缺，显示本楼全部设备'),
    );
  });

  testWidgets(
    'laundry lists all devices without brand or legacy room filtering',
    (tester) async {
      final loadedFont = await loadInspectionFonts(tester);
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.binding.setSurfaceSize(const Size(390, 844));
      final gateway = _LaundryGateway();
      final preferences = _EditablePreferences();
      final boundary = GlobalKey();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            residencePreferencesProvider.overrideWith(() => preferences),
            thuKitLaundryReadProvider.overrideWith((ref) async => gateway),
          ],
          child: RepaintBoundary(
            key: boundary,
            child: MaterialApp(
              debugShowCheckedModeBanner: false,
              theme: inspectionMaterialTheme(loadedFont),
              home: Builder(
                builder: (context) => Scaffold(
                  body: Center(
                    child: FilledButton(
                      onPressed: () => Navigator.of(context).push<void>(
                        MaterialPageRoute(builder: (_) => const LaundryPage()),
                      ),
                      child: const Text('打开洗衣'),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('打开洗衣'));
      await tester.pumpAndSettle();
      expect(find.text('03 号机'), findsOneWidget);
      expect(find.text('01 号机'), findsOneWidget);
      expect(gateway.roomReads, 1);
      expect(tester.takeException(), isNull);
      await captureInspection(tester, boundary, 'laundry-mobile');

      expect(find.widgetWithText(ChoiceChip, '一层洗衣房'), findsNothing);
      expect(find.widgetWithText(ChoiceChip, '三层洗衣房'), findsNothing);
      expect(find.textContaining('海尔'), findsNothing);
      expect(find.text('04 号机'), findsOneWidget);
      expect(gateway.buildingReads, 1);

      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      await tester.tap(find.text('打开洗衣'));
      await tester.pumpAndSettle();
      expect(find.text('01 号机'), findsOneWidget);
      expect(find.text('03 号机'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}

class _EditablePreferences extends ResidencePreferencesController {
  ResidencePreferences? get value => state.value;

  @override
  Future<ResidencePreferences> build() async => _preferences;

  @override
  Future<void> save(ResidencePreferences value) async {
    state = AsyncData(value);
  }
}

class _LaundryGateway implements LaundryReadGateway {
  int roomReads = 0;
  int buildingReads = 0;

  @override
  Future<List<sdk.LaundryProviderOption>> providers() async => const [];

  @override
  Future<List<sdk.LaundryBuildingGroup>> buildings(String provider) async {
    buildingReads++;
    return [
      sdk.LaundryBuildingGroup(
        key: 'example',
        label: '示例公寓',
        buildings: const [
          sdk.LaundryBuilding(
            id: 'example-building',
            name: '示例公寓 1 号楼',
            provider: 'jieli',
          ),
        ],
      ),
    ];
  }

  @override
  Future<sdk.LaundryRoomsReport> rooms({
    required String provider,
    required String buildingId,
  }) async {
    roomReads++;
    return _report;
  }
}
