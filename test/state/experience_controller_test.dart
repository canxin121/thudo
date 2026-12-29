import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:thudo/data/experience_preferences.dart';
import 'package:thudo/state/campus_auth_controller.dart';
import 'package:thudo/state/experience_controller.dart';
import 'package:thudo/state/thukit_client_provider.dart';
import 'package:thukit/experience.dart' as sdk_exp;
import 'package:thukit/thukit.dart' as sdk;

class _FakeExperienceClient implements sdk_exp.ExperienceClient {
  _FakeExperienceClient({
    required this.stored,
    this.loadError,
    this.saveCompleter,
  });

  sdk_exp.ExperiencePreferences stored;
  Object? loadError;
  Object? saveError;
  Completer<sdk_exp.ExperiencePreferences>? saveCompleter;
  int loadCalls = 0;
  int saveCalls = 0;
  sdk_exp.ExperiencePreferences? lastSavedInput;

  @override
  Future<sdk_exp.ExperiencePreferences> loadPreferences() async {
    loadCalls++;
    if (loadError != null) {
      throw loadError!;
    }
    return stored;
  }

  @override
  Future<sdk_exp.ExperiencePreferences> savePreferences(
    sdk_exp.ExperiencePreferences preferences,
  ) async {
    saveCalls++;
    lastSavedInput = preferences;
    if (saveError != null) {
      throw saveError!;
    }
    if (saveCompleter != null) {
      final result = await saveCompleter!.future;
      stored = result;
      return result;
    }
    stored = preferences;
    return stored;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeThuKitClient implements sdk.ThuKitClient {
  _FakeThuKitClient(this.experience);

  @override
  final _FakeExperienceClient experience;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _MutableAuthController extends CampusAuthController {
  _MutableAuthController(this._initial);

  final CampusAuthState _initial;

  @override
  Future<CampusAuthState> build() async => _initial;

  void setAuthState(CampusAuthState next) {
    state = AsyncData(next);
  }
}

void main() {
  sdk_exp.ExperiencePreferences makeSdkPrefs({
    bool compact = false,
    bool autoRefresh = true,
    bool preload = false,
    List<String> sectionOrder = const ['learn', 'library'],
    List<String> hiddenSections = const ['news'],
    List<String> pinnedServices = const ['campus_card', 'electricity'],
    sdk_exp.DormitoryLocationPreference? dormitory,
    sdk_exp.LaundryBuildingPreference? laundryBuilding,
  }) => sdk_exp.ExperiencePreferences(
    compact: compact,
    autoRefresh: autoRefresh,
    preload: preload,
    sectionOrder: sectionOrder,
    hiddenSections: hiddenSections,
    pinnedServices: pinnedServices,
    dormitory: dormitory,
    laundryBuilding: laundryBuilding,
  );

  group('ExperienceController', () {
    test('loads initial dashboard preferences from SDK client', () async {
      final expClient = _FakeExperienceClient(
        stored: makeSdkPrefs(
          compact: true,
          autoRefresh: false,
          preload: true,
          sectionOrder: const ['electricity', 'learn'],
          hiddenSections: const ['info'],
          pinnedServices: const ['campus_card'],
        ),
      );
      final container = ProviderContainer(
        overrides: [
          campusAuthProvider.overrideWith(
            () => _MutableAuthController(
              const CampusAuthState(
                phase: CampusAuthPhase.authenticated,
                username: 'alice',
              ),
            ),
          ),
          thuKitClientProvider.overrideWith(
            (ref) async => _FakeThuKitClient(expClient),
          ),
        ],
      );
      addTearDown(container.dispose);
      await container.read(campusAuthProvider.future);

      final loaded = await container.read(experiencePreferencesProvider.future);
      expect(expClient.loadCalls, 1);
      expect(loaded.compact, isTrue);
      expect(loaded.autoRefresh, isFalse);
      expect(loaded.preload, isTrue);
      expect(loaded.sectionOrder, ['electricity', 'learn']);
      expect(loaded.hiddenSections, ['info']);
      expect(loaded.pinnedServices, ['campus_card']);
    });

    test('save preserves existing dormitory and laundryBuilding fields', () async {
      const dorm = sdk_exp.DormitoryLocationPreference(
        campus: '紫荆',
        building: '1号楼',
        floor: '3',
        room: '301',
      );
      const laundry = sdk_exp.LaundryBuildingPreference(
        provider: 'jieli',
        buildingId: 'b-17',
      );
      final expClient = _FakeExperienceClient(
        stored: makeSdkPrefs(
          compact: false,
          dormitory: dorm,
          laundryBuilding: laundry,
        ),
      );
      final container = ProviderContainer(
        overrides: [
          campusAuthProvider.overrideWith(
            () => _MutableAuthController(
              const CampusAuthState(
                phase: CampusAuthPhase.authenticated,
                username: 'alice',
              ),
            ),
          ),
          thuKitClientProvider.overrideWith(
            (ref) async => _FakeThuKitClient(expClient),
          ),
        ],
      );
      addTearDown(container.dispose);
      await container.read(campusAuthProvider.future);

      await container.read(experiencePreferencesProvider.future);

      const updated = DashboardPreferences(
        compact: true,
        autoRefresh: false,
        preload: true,
        sectionOrder: ['campus_card', 'learn'],
        hiddenSections: ['electricity'],
        pinnedServices: ['library'],
      );
      await container
          .read(experiencePreferencesProvider.notifier)
          .save(updated);

      expect(expClient.saveCalls, 1);
      expect(expClient.lastSavedInput?.compact, isTrue);
      expect(expClient.lastSavedInput?.autoRefresh, isFalse);
      expect(expClient.lastSavedInput?.preload, isTrue);
      expect(expClient.lastSavedInput?.sectionOrder, ['campus_card', 'learn']);
      expect(expClient.lastSavedInput?.hiddenSections, ['electricity']);
      expect(expClient.lastSavedInput?.pinnedServices, ['library']);
      expect(expClient.lastSavedInput?.dormitory?.campus, '紫荆');
      expect(expClient.lastSavedInput?.dormitory?.room, '301');
      expect(expClient.lastSavedInput?.laundryBuilding?.provider, 'jieli');
      expect(expClient.lastSavedInput?.laundryBuilding?.buildingId, 'b-17');

      final current = container.read(experiencePreferencesProvider).value;
      expect(current?.compact, isTrue);
      expect(current?.pinnedServices, ['library']);
    });

    test(
      'save reuses cached dormitory/laundryBuilding if pre-save load throws, and rethrows when uncached',
      () async {
      const dorm = sdk_exp.DormitoryLocationPreference(
        campus: '紫荆',
        building: '1号楼',
        floor: '3',
        room: '301',
      );
      const laundry = sdk_exp.LaundryBuildingPreference(
        provider: 'jieli',
        buildingId: 'b-17',
      );
      final expClient = _FakeExperienceClient(
        stored: makeSdkPrefs(dormitory: dorm, laundryBuilding: laundry),
      );
      final container = ProviderContainer(
        overrides: [
          campusAuthProvider.overrideWith(
            () => _MutableAuthController(
              const CampusAuthState(
                phase: CampusAuthPhase.authenticated,
                username: 'alice',
              ),
            ),
          ),
          thuKitClientProvider.overrideWith(
            (ref) async => _FakeThuKitClient(expClient),
          ),
        ],
      );
      addTearDown(container.dispose);
      await container.read(campusAuthProvider.future);

      await container.read(experiencePreferencesProvider.future);
      expClient.loadError = StateError('temporary read failure');

      const updated = DashboardPreferences(
        compact: true,
        autoRefresh: true,
        preload: false,
        sectionOrder: ['learn'],
        hiddenSections: [],
        pinnedServices: ['thos'],
      );
      await container
          .read(experiencePreferencesProvider.notifier)
          .save(updated);

      expect(expClient.saveCalls, 1);
      expect(expClient.lastSavedInput?.dormitory?.room, '301');
      expect(expClient.lastSavedInput?.laundryBuilding?.buildingId, 'b-17');
      expect(container.read(experiencePreferencesProvider).value?.compact, isTrue);

      // When no cached snapshot exists (initial load failed), save must rethrow
      // instead of overwriting residence preferences with null.
      final uncachedClient = _FakeExperienceClient(
        stored: makeSdkPrefs(dormitory: dorm, laundryBuilding: laundry),
        loadError: StateError('disk unavailable'),
      );
      final uncachedContainer = ProviderContainer(
        overrides: [
          campusAuthProvider.overrideWith(
            () => _MutableAuthController(
              const CampusAuthState(
                phase: CampusAuthPhase.authenticated,
                username: 'alice',
              ),
            ),
          ),
          thuKitClientProvider.overrideWith(
            (ref) async => _FakeThuKitClient(uncachedClient),
          ),
        ],
      );
      addTearDown(uncachedContainer.dispose);
      await uncachedContainer.read(campusAuthProvider.future);
      await expectLater(
        uncachedContainer.read(experiencePreferencesProvider.future),
        throwsA(isA<StateError>()),
      );
      await expectLater(
        uncachedContainer
            .read(experiencePreferencesProvider.notifier)
            .save(updated),
        throwsA(isA<StateError>()),
      );
      expect(uncachedClient.saveCalls, 0);
    });

    test('propagates initial load error and save error cleanly', () async {
      final expClient = _FakeExperienceClient(
        stored: makeSdkPrefs(),
        loadError: StateError('disk corrupt'),
      );
      final container = ProviderContainer(
        overrides: [
          campusAuthProvider.overrideWith(
            () => _MutableAuthController(
              const CampusAuthState(
                phase: CampusAuthPhase.authenticated,
                username: 'alice',
              ),
            ),
          ),
          thuKitClientProvider.overrideWith(
            (ref) async => _FakeThuKitClient(expClient),
          ),
        ],
      );
      addTearDown(container.dispose);
      await container.read(campusAuthProvider.future);

      await expectLater(
        container.read(experiencePreferencesProvider.future),
        throwsA(isA<StateError>()),
      );

      expClient.loadError = null;
      expClient.saveError = StateError('write failed');
      await expectLater(
        container
            .read(experiencePreferencesProvider.notifier)
            .save(const DashboardPreferences()),
        throwsA(isA<StateError>()),
      );
    });

    test('reloads when authenticated username changes and ignores stale in-flight save', () async {
      final completer = Completer<sdk_exp.ExperiencePreferences>();
      final expClient = _FakeExperienceClient(
        stored: makeSdkPrefs(compact: false),
        saveCompleter: completer,
      );
      final authController = _MutableAuthController(
        const CampusAuthState(
          phase: CampusAuthPhase.authenticated,
          username: 'alice',
        ),
      );
      final container = ProviderContainer(
        overrides: [
          campusAuthProvider.overrideWith(() => authController),
          thuKitClientProvider.overrideWith(
            (ref) async => _FakeThuKitClient(expClient),
          ),
        ],
      );
      addTearDown(container.dispose);
      await container.read(campusAuthProvider.future);

      await container.read(experiencePreferencesProvider.future);
      expect(expClient.loadCalls, 1);

      // Start an in-flight save for alice.
      final saveFuture = container
          .read(experiencePreferencesProvider.notifier)
          .save(
            const DashboardPreferences(
              compact: true,
              autoRefresh: false,
              preload: false,
              sectionOrder: ['learn'],
              hiddenSections: [],
              pinnedServices: [],
            ),
          );
      await Future<void>.delayed(Duration.zero);

      // Switch account to bob with compact=false before alice's save finishes.
      expClient.stored = makeSdkPrefs(compact: false, pinnedServices: ['info']);
      authController.setAuthState(
        const CampusAuthState(
          phase: CampusAuthPhase.authenticated,
          username: 'bob',
        ),
      );
      final bobPrefs = await container.read(
        experiencePreferencesProvider.future,
      );
      expect(bobPrefs.compact, isFalse);
      expect(bobPrefs.pinnedServices, ['info']);

      // Complete alice's stale save; bob's state must not be overwritten.
      completer.complete(makeSdkPrefs(compact: true, pinnedServices: ['stale']));
      await saveFuture;

      final afterStale = container.read(experiencePreferencesProvider).value;
      expect(afterStale?.compact, isFalse);
      expect(afterStale?.pinnedServices, ['info']);
    });

    test('returns defaults when signed out without calling SDK loadPreferences', () async {
      final expClient = _FakeExperienceClient(
        stored: makeSdkPrefs(compact: true),
        loadError: StateError('identity:session_required'),
      );
      final container = ProviderContainer(
        overrides: [
          campusAuthProvider.overrideWith(
            () => _MutableAuthController(const CampusAuthState.signedOut()),
          ),
          thuKitClientProvider.overrideWith(
            (ref) async => _FakeThuKitClient(expClient),
          ),
        ],
      );
      addTearDown(container.dispose);
      await container.read(campusAuthProvider.future);

      final loaded = await container.read(experiencePreferencesProvider.future);
      expect(expClient.loadCalls, 0);
      expect(loaded.compact, isFalse);
    });

    test('loads preferences cleanly while trusted-device silent recovery is running', () async {
      final expClient = _FakeExperienceClient(
        stored: makeSdkPrefs(
          compact: true,
          pinnedServices: const ['learn', 'electricity'],
        ),
      );
      final container = ProviderContainer(
        overrides: [
          campusAuthProvider.overrideWith(
            () => _MutableAuthController(
              const CampusAuthState(
                phase: CampusAuthPhase.expired,
                username: 'alice',
                automaticRecoveryEnabled: true,
                isRecoveringSession: true,
              ),
            ),
          ),
          thuKitClientProvider.overrideWith(
            (ref) async => _FakeThuKitClient(expClient),
          ),
        ],
      );
      addTearDown(container.dispose);
      await container.read(campusAuthProvider.future);

      final loaded = await container.read(experiencePreferencesProvider.future);
      expect(expClient.loadCalls, 1);
      expect(loaded.compact, isTrue);
      expect(loaded.pinnedServices, ['learn', 'electricity']);
    });
  });
}
