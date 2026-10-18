import 'package:flutter_test/flutter_test.dart';
import 'package:shuimuli/data/laundry_read.dart';
import 'package:shuimuli/data/residence_preferences.dart';
import 'package:tsinghua_kit/laundry.dart' as sdk;

void main() {
  test(
    'preferred laundry read validates the saved provider and building pair',
    () async {
      final gateway = _FakeLaundryRead();
      const preferences = ResidencePreferences(
        laundryBuilding: LaundryBuildingPreference(
          provider: 'jieli',
          buildingId: 'building-17',
          buildingName: '紫荆公寓 1 号楼',
        ),
      );

      final report = await readPreferredLaundry(gateway, preferences);

      expect(gateway.requestedProvider, 'jieli');
      expect(gateway.requestedBuildingId, 'building-17');
      expect(laundryMachineHeadline(report), '1 台空闲');
      expect(laundryMachineSummary(report), '2 台设备 · 1 台使用中');
    },
  );

  test(
    'removed laundry building is refused before reading room data',
    () async {
      final gateway = _FakeLaundryRead()..omitConfiguredBuilding = true;
      const preferences = ResidencePreferences(
        laundryBuilding: LaundryBuildingPreference(
          provider: 'jieli',
          buildingId: 'removed-building',
          buildingName: '旧楼栋',
        ),
      );

      await expectLater(
        readPreferredLaundry(gateway, preferences),
        throwsA(isA<LaundryLocationNoLongerAvailable>()),
      );
      expect(gateway.requestedBuildingId, isNull);
    },
  );
}

class _FakeLaundryRead implements LaundryReadGateway {
  bool omitConfiguredBuilding = false;
  String? requestedProvider;
  String? requestedBuildingId;

  @override
  Future<List<sdk.LaundryProviderOption>> providers() async => const [];

  @override
  Future<List<sdk.LaundryBuildingGroup>> buildings(String provider) async => [
    sdk.LaundryBuildingGroup(
      key: 'zijing',
      label: '紫荆公寓',
      buildings: omitConfiguredBuilding
          ? const []
          : [
              sdk.LaundryBuilding(
                id: 'building-17',
                name: '紫荆公寓 1 号楼',
                provider: provider,
              ),
            ],
    ),
  ];

  @override
  Future<sdk.LaundryRoomsReport> rooms({
    required String provider,
    required String buildingId,
  }) async {
    requestedProvider = provider;
    requestedBuildingId = buildingId;
    return sdk.LaundryRoomsReport(
      provider: provider,
      rooms: [
        sdk.LaundryRoom(
          name: '一层',
          machines: const [
            sdk.LaundryMachine(
              name: '01',
              kind: '洗衣机',
              room: '洗衣房',
              status: sdk.LaundryStatus.idle,
              etaMinutes: null,
            ),
            sdk.LaundryMachine(
              name: '02',
              kind: '洗衣机',
              room: '洗衣房',
              status: sdk.LaundryStatus.working,
              etaMinutes: 15,
            ),
          ],
        ),
      ],
      failedCategories: const [],
      fetchedAt: null,
    );
  }
}
