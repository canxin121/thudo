import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:thudo/data/residence_preferences.dart';

void main() {
  test(
    'default laundry room survives reload and accepts older selections',
    () async {
      final directory = await Directory.systemTemp.createTemp('thudo-room-');
      addTearDown(() => directory.delete(recursive: true));
      final store = FileResidencePreferencesStore(
        supportDirectoryProvider: () async => directory,
      );
      const building = LaundryBuildingPreference(
        provider: 'jieli',
        buildingId: 'building-17',
        buildingName: '示例公寓 1 号楼',
      );
      await store.save(
        null,
        ResidencePreferences(laundryBuilding: building.withRoom(' 三层洗衣房 ')),
      );
      final restored = (await store.load(null)).laundryBuilding!;
      expect(restored.roomName, '三层洗衣房');
      expect(restored.label, '示例公寓 1 号楼 · 三层洗衣房');
      expect(
        LaundryBuildingPreference.fromJson(building.toJson()).roomName,
        isNull,
      );
      await store.save(
        null,
        ResidencePreferences(laundryBuilding: restored.withRoom(null)),
      );
      expect((await store.load(null)).laundryBuilding?.roomName, isNull);
    },
  );

  test(
    'residence preferences are saved privately and isolated by account',
    () async {
      final directory = await Directory.systemTemp.createTemp(
        'thudo-residence-',
      );
      addTearDown(() async {
        if (await directory.exists()) await directory.delete(recursive: true);
      });
      final store = FileResidencePreferencesStore(
        supportDirectoryProvider: () async => directory,
      );
      const account = 'student-test-01';
      const value = ResidencePreferences(
        dormitory: DormitoryLocationPreference(
          building: '紫荆公寓 1 号楼',
          floor: '3',
          room: '321',
        ),
        laundryBuilding: LaundryBuildingPreference(
          provider: 'jieli',
          buildingId: 'building-17',
          buildingName: '紫荆公寓 1 号楼',
        ),
      );

      await store.save(account, value);
      final restored = await store.load(account);

      expect(restored.dormitory?.label, '紫荆1号楼 · 3 层 · 321 室');
      expect(restored.dormitory?.buildingId, 'zijing-1');
      expect(restored.laundryBuilding?.provider, 'jieli');
      expect(restored.laundryBuilding?.buildingId, 'building-17');
      final otherAccount = await store.load('different-account');
      expect(otherAccount.dormitory, isNull);
      expect(otherAccount.laundryBuilding?.buildingId, 'building-17');
      final files = await directory
          .list(recursive: true)
          .where((entity) => entity is File)
          .toList();
      expect(files, hasLength(2));
      expect(files.every((file) => !file.path.contains(account)), isTrue);
    },
  );

  test(
    'known catalog dormitory defaults laundry only when unset and preserves user choice and roomName',
    () async {
      final directory = await Directory.systemTemp.createTemp(
        'thudo-residence-default-',
      );
      addTearDown(() async {
        if (await directory.exists()) await directory.delete(recursive: true);
      });
      final store = FileResidencePreferencesStore(
        supportDirectoryProvider: () async => directory,
      );

      final defaulted = await store.save(
        'student-01',
        const ResidencePreferences(
          dormitory: DormitoryLocationPreference(building: '紫荆公寓 1 号楼'),
        ),
      );
      expect(defaulted.dormitory?.buildingId, 'zijing-1');
      expect(defaulted.laundryBuilding?.provider, 'jieli');
      expect(defaulted.laundryBuilding?.buildingId, 'ncrkiz1');
      expect(defaulted.laundryBuilding?.catalogId, 'zijing-1');

      final custom = await store.save(
        'student-01',
        ResidencePreferences(
          dormitory: const DormitoryLocationPreference(
            buildingId: 'zijing-1',
            building: '紫荆1号楼',
            floor: '4',
            room: '402',
          ),
          laundryBuilding: const LaundryBuildingPreference(
            provider: 'haier',
            buildingId: 'custom-laundry-9',
            buildingName: '紫荆9号楼',
          ).withRoom('二层东侧洗衣房'),
        ),
      );
      expect(custom.laundryBuilding?.provider, 'haier');
      expect(custom.laundryBuilding?.buildingId, 'custom-laundry-9');
      expect(custom.laundryBuilding?.roomName, '二层东侧洗衣房');

      final reloaded = await store.load('student-01');
      expect(reloaded.laundryBuilding?.provider, 'haier');
      expect(reloaded.laundryBuilding?.buildingId, 'custom-laundry-9');
      expect(reloaded.laundryBuilding?.roomName, '二层东侧洗衣房');
    },
  );

  test('anonymous users can save the shared laundry building only', () async {
    final directory = await Directory.systemTemp.createTemp('thudo-residence-');
    addTearDown(() async {
      if (await directory.exists()) await directory.delete(recursive: true);
    });
    final store = FileResidencePreferencesStore(
      supportDirectoryProvider: () async => directory,
    );
    const laundry = LaundryBuildingPreference(
      provider: 'jieli',
      buildingId: 'building-29',
      buildingName: '紫荆公寓 5 号楼',
    );

    final saved = await store.save(
      null,
      const ResidencePreferences(laundryBuilding: laundry),
    );

    expect(saved.dormitory, isNull);
    expect((await store.load(null)).laundryBuilding?.buildingId, 'building-29');
    expect(
      (await store.load('any-account')).laundryBuilding?.buildingId,
      'building-29',
    );
    await expectLater(
      store.save(
        null,
        const ResidencePreferences(
          dormitory: DormitoryLocationPreference(
            building: '紫荆公寓 5 号楼',
            floor: '3',
            room: '321',
          ),
          laundryBuilding: laundry,
        ),
      ),
      throwsA(isA<FormatException>()),
    );
  });

  test(
    'partial laundry selections and orphaned room locations are rejected',
    () async {
      final directory = await Directory.systemTemp.createTemp(
        'thudo-residence-',
      );
      addTearDown(() async {
        if (await directory.exists()) await directory.delete(recursive: true);
      });
      final store = FileResidencePreferencesStore(
        supportDirectoryProvider: () async => directory,
      );

      await expectLater(
        store.save(
          'account',
          const ResidencePreferences(
            dormitory: DormitoryLocationPreference(building: '', floor: '3'),
          ),
        ),
        throwsA(isA<FormatException>()),
      );
      await expectLater(
        store.save(
          'account',
          const ResidencePreferences(
            laundryBuilding: LaundryBuildingPreference(
              provider: 'jieli',
              buildingId: '',
              buildingName: '紫荆公寓 1 号楼',
            ),
          ),
        ),
        throwsA(isA<FormatException>()),
      );
    },
  );

  test(
    'dormitoryPromptSkipped is isolated per account and preserves device laundryBuilding',
    () async {
      final directory = await Directory.systemTemp.createTemp(
        'thudo-dorm-skip-',
      );
      addTearDown(() async {
        if (await directory.exists()) await directory.delete(recursive: true);
      });
      final store = FileResidencePreferencesStore(
        supportDirectoryProvider: () async => directory,
      );
      const laundry = LaundryBuildingPreference(
        provider: 'jieli',
        buildingId: 'building-29',
        buildingName: '紫荆公寓 5 号楼',
      );
      await store.save(
        null,
        const ResidencePreferences(laundryBuilding: laundry),
      );

      await store.saveDormitoryPromptSkipped('student-alpha', true);

      final alpha = await store.load('student-alpha');
      expect(alpha.dormitory, isNull);
      expect(alpha.dormitoryPromptSkipped, isTrue);
      expect(alpha.laundryBuilding?.buildingId, 'building-29');

      final beta = await store.load('student-beta');
      expect(beta.dormitory, isNull);
      expect(beta.dormitoryPromptSkipped, isFalse);
      expect(beta.laundryBuilding?.buildingId, 'building-29');

      final signedOut = await store.load(null);
      expect(signedOut.dormitoryPromptSkipped, isFalse);
      expect(signedOut.laundryBuilding?.buildingId, 'building-29');

      final files = await directory
          .list(recursive: true)
          .where((entity) => entity is File)
          .toList();
      expect(files, hasLength(2));
      expect(
        files.every((file) => !file.path.contains('student-alpha')),
        isTrue,
      );
    },
  );

  test(
    'dormitoryPromptSkipped clears when saving a real dormitory and supports equality/serialization',
    () async {
      final directory = await Directory.systemTemp.createTemp(
        'thudo-dorm-skip-clear-',
      );
      addTearDown(() async {
        if (await directory.exists()) await directory.delete(recursive: true);
      });
      final store = FileResidencePreferencesStore(
        supportDirectoryProvider: () async => directory,
      );
      await store.saveDormitoryPromptSkipped('student-alpha', true);
      expect((await store.load('student-alpha')).dormitoryPromptSkipped, isTrue);

      const prefsWithDorm = ResidencePreferences(
        dormitory: DormitoryLocationPreference(
          buildingId: 'zijing-1',
          building: '紫荆1号楼',
        ),
        dormitoryPromptSkipped: true,
      );
      final saved = await store.save('student-alpha', prefsWithDorm);
      expect(saved.dormitory?.buildingId, 'zijing-1');
      expect(saved.dormitoryPromptSkipped, isFalse);

      final reloaded = await store.load('student-alpha');
      expect(reloaded.dormitory?.buildingId, 'zijing-1');
      expect(reloaded.dormitoryPromptSkipped, isFalse);

      const skipped = ResidencePreferences(dormitoryPromptSkipped: true);
      final roundTrip = ResidencePreferences.fromJson(skipped.toJson());
      expect(roundTrip, skipped);
      expect(roundTrip.hashCode, skipped.hashCode);
      expect(
        skipped.copyWith(dormitoryPromptSkipped: false).dormitoryPromptSkipped,
        isFalse,
      );
    },
  );
}
