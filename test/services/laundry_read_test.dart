import 'package:flutter_test/flutter_test.dart';
import 'package:thudo/data/laundry_read.dart';
import 'package:thudo/data/residence_preferences.dart';
import 'package:thukit/laundry.dart' as sdk;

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

  test('readPreferredLaundry forwards ReadPolicy.cacheOnly and falls back to direct room cache when directory misses', () async {
    final gateway = _PolicyAwareFakeLaundryRead();
    const preferences = ResidencePreferences(
      laundryBuilding: LaundryBuildingPreference(
        provider: 'haier',
        buildingId: 'b1',
        buildingName: '紫荆1号楼',
      ),
    );
    final report = await readPreferredLaundry(
      gateway,
      preferences,
      policy: sdk.ReadPolicy.cacheOnly,
    );
    expect(report.rooms, hasLength(1));
    expect(gateway.lastRoomPolicy, sdk.ReadPolicy.cacheOnly);
    expect(gateway.buildingsCalled, isFalse);
  });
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

class _PolicyAwareFakeLaundryRead implements PolicyAwareLaundryReadGateway {
  bool buildingsCalled = false;
  sdk.ReadPolicy? lastRoomPolicy;

  @override
  Future<List<sdk.LaundryProviderOption>> providers() async => const [
    sdk.LaundryProviderOption(key: 'haier', label: '海尔'),
  ];

  @override
  Future<List<sdk.LaundryBuildingGroup>> buildings(String provider) async {
    buildingsCalled = true;
    return const [];
  }

  @override
  Future<List<sdk.LaundryBuildingGroup>> buildingsWithPolicy(
    String provider, {
    required sdk.ReadPolicy policy,
  }) async {
    buildingsCalled = true;
    return const [];
  }

  @override
  Future<sdk.LaundryRoomsReport> rooms({
    required String provider,
    required String buildingId,
  }) => roomsWithPolicy(
    provider: provider,
    buildingId: buildingId,
    policy: sdk.ReadPolicy.refresh,
  );

  @override
  Future<sdk.LaundryRoomsReport> roomsWithPolicy({
    required String provider,
    required String buildingId,
    required sdk.ReadPolicy policy,
  }) async {
    lastRoomPolicy = policy;
    return sdk.LaundryRoomsReport(
      provider: provider,
      rooms: [
        sdk.LaundryRoom(
          name: '一层洗衣房',
          machines: const [
            sdk.LaundryMachine(
              name: '1号机',
              kind: '洗衣机',
              room: '一层洗衣房',
              status: sdk.LaundryStatus.idle,
              etaMinutes: null,
            ),
          ],
        ),
      ],
      failedCategories: const [],
      fetchedAt: DateTime.utc(2026, 12, 29, 10, 0),
    );
  }
}
