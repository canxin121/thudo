import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shuimuli/data/residence_preferences.dart';
import 'package:shuimuli/state/campus_auth_controller.dart';
import 'package:shuimuli/state/residence_preferences_controller.dart';

const _personalLocation = ResidencePreferences(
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

const _deviceLocation = ResidencePreferences(
  laundryBuilding: LaundryBuildingPreference(
    provider: 'jieli',
    buildingId: 'building-29',
    buildingName: '紫荆公寓 5 号楼',
  ),
);

void main() {
  test(
    'signed-out state does not use a retained username as account scope',
    () async {
      final store = _RecordingStore(
        accountPreferences: {'cached-account': _personalLocation},
        devicePreferences: _deviceLocation,
      );
      final container = ProviderContainer(
        overrides: [
          campusAuthProvider.overrideWith(_SignedOutAuthController.new),
          residencePreferencesStoreProvider.overrideWithValue(store),
        ],
      );
      addTearDown(container.dispose);

      await container.read(campusAuthProvider.future);
      final loaded = await container.read(residencePreferencesProvider.future);
      expect(store.loadedAccounts, [null]);
      expect(loaded.dormitory, isNull);
      expect(loaded.laundryBuilding?.buildingId, 'building-29');

      await container
          .read(residencePreferencesProvider.notifier)
          .save(_personalLocation);
      expect(store.savedAccount, isNull);
      expect(store.savedValue?.dormitory, isNull);
      expect(store.savedValue?.laundryBuilding?.buildingId, 'building-17');
    },
  );

  test('authenticated state loads and saves the account location', () async {
    final store = _RecordingStore(
      accountPreferences: {'student-account': _personalLocation},
      devicePreferences: _deviceLocation,
    );
    final container = ProviderContainer(
      overrides: [
        campusAuthProvider.overrideWith(_AuthenticatedAuthController.new),
        residencePreferencesStoreProvider.overrideWithValue(store),
      ],
    );
    addTearDown(container.dispose);

    await container.read(campusAuthProvider.future);
    final loaded = await container.read(residencePreferencesProvider.future);
    expect(store.loadedAccounts, ['student-account']);
    expect(loaded.dormitory?.room, '321');

    await container
        .read(residencePreferencesProvider.notifier)
        .save(_personalLocation);
    expect(store.savedAccount, 'student-account');
    expect(store.savedValue?.dormitory?.room, '321');
  });
}

class _SignedOutAuthController extends CampusAuthController {
  @override
  Future<CampusAuthState> build() async =>
      const CampusAuthState.signedOut(username: 'cached-account');
}

class _AuthenticatedAuthController extends CampusAuthController {
  @override
  Future<CampusAuthState> build() async => const CampusAuthState(
    phase: CampusAuthPhase.authenticated,
    username: 'student-account',
  );
}

class _RecordingStore implements ResidencePreferencesStore {
  _RecordingStore({
    required this.accountPreferences,
    required this.devicePreferences,
  });

  final Map<String, ResidencePreferences> accountPreferences;
  final ResidencePreferences devicePreferences;
  final List<String?> loadedAccounts = [];
  String? savedAccount;
  ResidencePreferences? savedValue;

  @override
  Future<ResidencePreferences> load(String? account) async {
    loadedAccounts.add(account);
    if (account == null) return devicePreferences;
    final savedAccountPreferences = accountPreferences[account];
    return ResidencePreferences(
      dormitory: savedAccountPreferences?.dormitory,
      laundryBuilding: devicePreferences.laundryBuilding,
    );
  }

  @override
  Future<ResidencePreferences> save(
    String? account,
    ResidencePreferences value,
  ) async {
    savedAccount = account;
    savedValue = value;
    return value;
  }
}
