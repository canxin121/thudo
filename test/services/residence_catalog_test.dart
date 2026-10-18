import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:shuimuli/data/laundry_read.dart';
import 'package:shuimuli/data/residence_catalog.dart';
import 'package:shuimuli/data/residence_preferences.dart';
import 'package:tsinghua_kit/laundry.dart' as sdk;

const _selection = ResidencePreferences(
  laundryBuilding: LaundryBuildingPreference(
    catalogId: 'zijing-4',
    provider: 'jieli',
    buildingId: 'ldycs8x',
    buildingName: '紫荆4号楼',
  ),
);

void main() {
  test('fixed locations have unique IDs and distinct source bindings', () {
    final ids = builtInResidenceBuildings.map((b) => b.id).toSet();
    final bindings = builtInResidenceBuildings
        .expand((b) => b.bindings)
        .toList();
    expect(ids.length, builtInResidenceBuildings.length);
    expect(bindings.map((b) => b.key).toSet().length, bindings.length);
    expect(residenceBuildingByName('紫荆公寓 4 号楼')?.id, 'zijing-4');
    expect(residenceBuildingForBinding('jieli', '8wgpu8c')?.id, 'nanqu-33');
    expect(residenceBuildingByName('随便写的宿舍'), isNull);
    expect(
      builtInResidenceBuildings
          .singleWhere((b) => b.id == 'chemistry')
          .isDormitory,
      isFalse,
    );
  });

  test(
    'one building reads every available provider once and removes brand groups',
    () async {
      final gateway = _Gateway();
      final report = await readPreferredLaundry(gateway, _selection);
      expect(
        gateway.reads,
        unorderedEquals(['jieli:ldycs8x', 'haile:43730', 'xiaolan:x4']),
      );
      expect(report.rooms.expand((r) => r.machines).length, 3);
      expect(report.failedCategories, isEmpty);
      expect(report.rooms.map((r) => r.name).join(), isNot(contains('海乐生活')));
      expect(
        report.rooms
            .expand((r) => r.machines)
            .any((m) => m.room.contains('东侧')),
        isTrue,
      );
    },
  );

  test(
    'unavailable provider stays partial without hiding working devices',
    () async {
      final gateway = _Gateway()..failedDirectories.add('haile');
      final report = await readPreferredLaundry(gateway, _selection);
      expect(report.rooms.expand((r) => r.machines).length, 2);
      expect(report.failedCategories, contains('directory:haile'));
      expect(gateway.reads, isNot(contains('haile:43730')));
    },
  );

  test('a failing device source does not become an empty success', () async {
    final gateway = _Gateway()..failRooms = true;
    await expectLater(
      readPreferredLaundry(gateway, _selection),
      throwsA(isA<LaundrySourcesUnavailable>()),
    );
  });

  test('old provider selection resolves to the whole fixed building', () async {
    final gateway = _Gateway();
    final report = await readPreferredLaundry(
      gateway,
      const ResidencePreferences(
        laundryBuilding: LaundryBuildingPreference(
          provider: 'haile',
          buildingId: '43730',
          buildingName: '旧名称',
        ),
      ),
    );
    expect(report.rooms.expand((r) => r.machines).length, 3);
  });

  test(
    'fixed IDs persist and cannot be replaced by arbitrary display names',
    () async {
      final root = await Directory.systemTemp.createTemp('residence-catalog-');
      addTearDown(() => root.delete(recursive: true));
      final store = FileResidencePreferencesStore(
        supportDirectoryProvider: () async => root,
      );
      await store.save(
        'sample-account',
        _selection.copyWith(
          dormitory: const DormitoryLocationPreference(
            buildingId: 'zijing-4',
            building: '不能作为标识的自填名称',
          ),
        ),
      );
      final restored = await store.load('sample-account');
      expect(restored.dormitory?.buildingId, 'zijing-4');
      expect(restored.dormitory?.building, '紫荆4号楼');
      expect(restored.laundryBuilding?.catalogId, 'zijing-4');
      await expectLater(
        store.save(
          'sample-account',
          _selection.copyWith(
            dormitory: const DormitoryLocationPreference(
              buildingId: 'forged',
              building: '紫荆4号楼',
            ),
          ),
        ),
        throwsFormatException,
      );
    },
  );
}

class _Gateway implements LaundryReadGateway {
  final failedDirectories = <String>{};
  final reads = <String>[];
  bool failRooms = false;
  @override
  Future<List<sdk.LaundryProviderOption>> providers() async => const [
    sdk.LaundryProviderOption(key: 'jieli', label: '杰力洗衣'),
    sdk.LaundryProviderOption(key: 'haile', label: '海乐生活'),
    sdk.LaundryProviderOption(key: 'xiaolan', label: '小蓝洗衣'),
  ];
  @override
  Future<List<sdk.LaundryBuildingGroup>> buildings(String provider) async {
    if (failedDirectories.contains(provider)) {
      throw StateError('source offline');
    }
    final id = {
      'jieli': 'ldycs8x',
      'haile': '43730',
      'xiaolan': 'x4',
    }[provider]!;
    final building = sdk.LaundryBuilding(
      id: id,
      name: '清华大学紫荆4号楼',
      provider: provider,
    );
    return [
      sdk.LaundryBuildingGroup(
        key: provider,
        label: provider,
        buildings: [building, building],
      ),
    ];
  }

  @override
  Future<sdk.LaundryRoomsReport> rooms({
    required String provider,
    required String buildingId,
  }) async {
    reads.add('$provider:$buildingId');
    if (failRooms) throw StateError('devices unavailable');
    final label = provider == 'haile' ? '海乐生活' : '一层';
    return sdk.LaundryRoomsReport(
      provider: provider,
      rooms: [
        sdk.LaundryRoom(
          name: label,
          machines: [
            sdk.LaundryMachine(
              name: '$provider-01',
              kind: '洗衣机',
              room: provider == 'haile' ? label : '东侧',
              status: sdk.LaundryStatus.idle,
              etaMinutes: null,
            ),
          ],
        ),
      ],
      failedCategories: const [],
      fetchedAt: DateTime.utc(2026, 10, 4),
    );
  }
}
