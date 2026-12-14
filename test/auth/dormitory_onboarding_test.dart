import 'dart:async';
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:forui/forui.dart';
import 'package:thudo/core/core.dart';
import 'package:thudo/data/campus_runtime.dart';
import 'package:thudo/data/residence_catalog.dart';
import 'package:thudo/data/residence_preferences.dart';
import 'package:thudo/features/auth/dormitory_onboarding_page.dart';
import 'package:thudo/src/rust/api/campus.dart' as campus_api;
import 'package:thudo/src/rust/api/runtime.dart' as runtime_api;
import 'package:thudo/state/campus_auth_controller.dart';
import 'package:thudo/state/residence_preferences_controller.dart';

class _DormitoryAuthRuntime
    implements
        CampusRuntimeGateway,
        LocalSessionHydrationRuntimeGateway,
        SessionRecoveryRuntimeGateway,
        CampusRuntimeStatusSource {
  _DormitoryAuthRuntime({
    String initialState = 'signed_out',
    String? initialUsername,
    this.requireSecondFactor = false,
  }) : _state = initialState,
       _username = initialUsername;

  String _state;
  String? _username;
  final bool requireSecondFactor;
  int reconcileCalls = 0;
  final _statusController = StreamController<CampusRuntimeStatus>.broadcast();

  CampusRuntimeStatus _status() => runtime_api.CampusRuntimeStatusDto(
    state: _state,
    username: _username,
    secondFactorMethods: _state == 'requires_second_factor'
        ? const ['totp']
        : const [],
    overviewAvailable: _state == 'authenticated',
    automaticRecoveryEnabled: false,
  );

  void emitStatus(CampusRuntimeStatus status) {
    _statusController.add(status);
  }

  @override
  Stream<CampusRuntimeStatus> get statusChanges => _statusController.stream;

  @override
  void disposeLifecycle() {
    unawaited(_statusController.close());
  }

  @override
  Future<CampusRuntimeStatus> status() async => _status();

  @override
  Future<CampusRuntimeStatus> hydrateLocalSession() async => _status();

  @override
  Future<SessionRecoveryResult> reconcileSession() async {
    reconcileCalls++;
    if (_state == 'expired' && _username != null) {
      _state = 'authenticated';
    }
    return SessionRecoveryResult(status: _status());
  }

  @override
  Future<CampusRuntimeStatus> login({
    required String username,
    required String password,
    bool? graduate,
    bool stageSelectionExplicit = false,
    bool trustDevice = false,
    bool rememberCredentials = false,
  }) async {
    _username = username;
    _state = requireSecondFactor ? 'requires_second_factor' : 'authenticated';
    return _status();
  }

  @override
  Future<CampusRuntimeStatus> sendSecondFactorCode({
    required String method,
  }) async => _status();

  @override
  Future<CampusRuntimeStatus> completeSecondFactor({
    required String method,
    required String verificationCode,
  }) async {
    _state = 'authenticated';
    return _status();
  }

  @override
  Future<CampusRuntimeStatus> logout() async {
    _state = 'signed_out';
    _username = null;
    return _status();
  }

  @override
  Future<campus_api.CampusOverviewFacadeDto> loadOverview({
    required String date,
  }) => throw UnimplementedError();

  @override
  Future<CampusGradeReport> loadGrades() => throw UnimplementedError();
}

class _InMemoryResidenceStore
    implements ResidencePreferencesStore, DormitoryPromptPreferencesStore {
  _InMemoryResidenceStore({this.laundryBuilding});

  final Map<String, DormitoryLocationPreference?> _dormitories = {};
  final Map<String, bool> _skipped = {};
  LaundryBuildingPreference? laundryBuilding;

  @override
  Future<ResidencePreferences> load(String? account) async {
    final key = account?.trim();
    final hasAccount = key != null && key.isNotEmpty;
    return ResidencePreferences(
      dormitory: hasAccount ? _dormitories[key] : null,
      laundryBuilding: laundryBuilding,
      dormitoryPromptSkipped: hasAccount ? (_skipped[key] ?? false) : false,
    );
  }

  @override
  Future<ResidencePreferences> save(
    String? account,
    ResidencePreferences value,
  ) async {
    final key = account?.trim();
    final normalizedDorm = value.dormitory;
    if (key != null && key.isNotEmpty) {
      _dormitories[key] = normalizedDorm;
      _skipped[key] = normalizedDorm == null && value.dormitoryPromptSkipped;
    }
    laundryBuilding = value.laundryBuilding;
    return ResidencePreferences(
      dormitory: key != null && key.isNotEmpty ? normalizedDorm : null,
      laundryBuilding: laundryBuilding,
      dormitoryPromptSkipped:
          key != null && key.isNotEmpty && normalizedDorm == null
          ? (_skipped[key] ?? false)
          : false,
    );
  }

  @override
  Future<void> saveDormitoryPromptSkipped(String account, bool skipped) async {
    _skipped[account.trim()] = skipped;
  }
}

class _ThrowingResidenceStore implements ResidencePreferencesStore {
  @override
  Future<ResidencePreferences> load(String? account) async {
    throw StateError('storage unavailable');
  }

  @override
  Future<ResidencePreferences> save(
    String? account,
    ResidencePreferences value,
  ) async {
    throw StateError('storage unavailable');
  }
}

Widget _onboardingHarness(ProviderContainer container) {
  return UncontrolledProviderScope(
    container: container,
    child: MaterialApp(
      theme: ThudoTheme.light(),
      home: FTheme(
        data: FTheme.neutral.light.desktop,
        platform: .macOS,
        child: Consumer(
          builder: (context, ref, _) {
            final auth = ref.watch(campusAuthProvider).value;
            if (auth != null &&
                auth.isAuthenticated &&
                auth.needsDormitorySetup) {
              return DormitoryOnboardingPage(
                username: auth.username,
                onSave: (preferences) async {
                  await ref
                      .read(residencePreferencesProvider.notifier)
                      .save(preferences);
                  ref.read(campusAuthProvider.notifier).finishDormitorySetup();
                },
                onSkip: () async {
                  try {
                    await ref
                        .read(residencePreferencesProvider.notifier)
                        .dismissDormitoryPrompt();
                  } on Object {
                    // Skipping must never block entering the app.
                  }
                  ref.read(campusAuthProvider.notifier).finishDormitorySetup();
                },
              );
            }
            return Scaffold(
              body: Center(
                child: Text(
                  auth?.isAuthenticated == true ? 'APP_HOME' : 'LOGIN_SCREEN',
                ),
              ),
            );
          },
        ),
      ),
    ),
  );
}

void main() {
  testWidgets(
    'explicit login with unconfigured account sets needsDormitorySetup and renders DormitoryOnboardingPage',
    (tester) async {
      final store = _InMemoryResidenceStore();
      final runtime = _DormitoryAuthRuntime();
      final container = ProviderContainer(
        overrides: [
          campusRuntimeProvider.overrideWith((ref) async => runtime),
          residencePreferencesStoreProvider.overrideWithValue(store),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(_onboardingHarness(container));
      await tester.pumpAndSettle();
      expect(find.text('LOGIN_SCREEN'), findsOneWidget);

      await container
          .read(campusAuthProvider.notifier)
          .login(username: 'student-new', password: 'secret');
      await tester.pumpAndSettle();

      final auth = container.read(campusAuthProvider).requireValue;
      expect(auth.isAuthenticated, isTrue);
      expect(auth.needsDormitorySetup, isTrue);
      expect(find.byType(DormitoryOnboardingPage), findsOneWidget);
      expect(find.text('选择宿舍楼栋（可选）'), findsOneWidget);
      expect(
        find.text('用于默认展示宿舍电费与洗衣机状态，也可以随时在设置中修改'),
        findsOneWidget,
      );
      // Only a single unified search field should be rendered (no duplicate
      // inner ResidenceBuildingPicker search box).
      expect(
        find.byKey(const ValueKey('dormitory-onboarding-search')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('宿舍-building-search')),
        findsNothing,
      );

      // Automatic status echo for the same authenticated user keeps the prompt visible,
      // and reconcileSession is guarded while needsDormitorySetup is active.
      runtime.emitStatus(
        const runtime_api.CampusRuntimeStatusDto(
          state: 'authenticated',
          username: 'student-new',
          secondFactorMethods: [],
          overviewAvailable: true,
          automaticRecoveryEnabled: true,
        ),
      );
      await tester.pump();
      expect(
        container.read(campusAuthProvider).requireValue.needsDormitorySetup,
        isTrue,
      );
      await container.read(campusAuthProvider.notifier).reconcileSession();
      expect(runtime.reconcileCalls, 0);
    },
  );

  testWidgets(
    'selecting a building and tapping 保存并继续 saves dormitory + auto-synced laundryBuilding and finishes setup',
    (tester) async {
      final store = _InMemoryResidenceStore();
      final runtime = _DormitoryAuthRuntime(requireSecondFactor: true);
      final container = ProviderContainer(
        overrides: [
          campusRuntimeProvider.overrideWith((ref) async => runtime),
          residencePreferencesStoreProvider.overrideWithValue(store),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(_onboardingHarness(container));
      await tester.pumpAndSettle();

      await container
          .read(campusAuthProvider.notifier)
          .login(username: 'student-2fa', password: 'secret');
      await container
          .read(campusAuthProvider.notifier)
          .completeSecondFactor(method: 'totp', verificationCode: '123456');
      await tester.pumpAndSettle();

      expect(find.byType(DormitoryOnboardingPage), findsOneWidget);

      // Save button is disabled until a building is selected.
      await tester.tap(find.byKey(const ValueKey('dormitory-onboarding-save')));
      await tester.pump();
      expect(
        container.read(campusAuthProvider).requireValue.needsDormitorySetup,
        isTrue,
      );

      // Pick area "紫荆", then building "紫荆1号楼".
      await tester.tap(find.byKey(const ValueKey('宿舍-area-null')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('紫荆').last);
      await tester.pumpAndSettle();

      await tester.tap(
        find.byKey(ValueKey('宿舍-building-null-${ResidenceArea.zijing}')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('紫荆1号楼').last);
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey('dormitory-onboarding-save')));
      await tester.pumpAndSettle();

      expect(find.text('APP_HOME'), findsOneWidget);
      expect(
        container.read(campusAuthProvider).requireValue.needsDormitorySetup,
        isFalse,
      );

      final saved = await store.load('student-2fa');
      expect(saved.dormitory?.buildingId, 'zijing-1');
      expect(saved.dormitory?.building, '紫荆1号楼');
      expect(saved.laundryBuilding?.catalogId, 'zijing-1');
      expect(saved.laundryBuilding?.provider, 'jieli');
      expect(saved.laundryBuilding?.buildingId, 'ncrkiz1');
      expect(saved.dormitoryPromptSkipped, isFalse);
    },
  );

  testWidgets(
    'tapping 跳过 persists dormitoryPromptSkipped, preserves laundryBuilding, finishes setup, and does not re-prompt on re-login',
    (tester) async {
      final store = _InMemoryResidenceStore(
        laundryBuilding: const LaundryBuildingPreference(
          provider: 'jieli',
          buildingId: 'building-29',
          buildingName: '紫荆公寓 5 号楼',
        ),
      );

      final runtime = _DormitoryAuthRuntime();
      final container = ProviderContainer(
        overrides: [
          campusRuntimeProvider.overrideWith((ref) async => runtime),
          residencePreferencesStoreProvider.overrideWithValue(store),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(_onboardingHarness(container));
      await tester.pumpAndSettle();

      await container
          .read(campusAuthProvider.notifier)
          .login(username: 'student-skip', password: 'secret');
      await tester.pumpAndSettle();

      expect(find.byType(DormitoryOnboardingPage), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('dormitory-onboarding-skip')));
      await tester.pumpAndSettle();

      expect(find.text('APP_HOME'), findsOneWidget);
      expect(
        container.read(campusAuthProvider).requireValue.needsDormitorySetup,
        isFalse,
      );

      final persisted = await store.load('student-skip');
      expect(persisted.dormitory, isNull);
      expect(persisted.dormitoryPromptSkipped, isTrue);
      expect(persisted.laundryBuilding?.buildingId, 'building-29');

      // Logout and re-login with the same account: must NOT re-prompt.
      await container.read(campusAuthProvider.notifier).logout();
      await tester.pumpAndSettle();
      expect(
        container.read(campusAuthProvider).requireValue.needsDormitorySetup,
        isFalse,
      );

      await container
          .read(campusAuthProvider.notifier)
          .login(username: 'student-skip', password: 'secret');
      await tester.pumpAndSettle();

      expect(
        container.read(campusAuthProvider).requireValue.needsDormitorySetup,
        isFalse,
      );
      expect(find.byType(DormitoryOnboardingPage), findsNothing);
      expect(find.text('APP_HOME'), findsOneWidget);
    },
  );

  test(
    'already-configured account gets needsDormitorySetup: false on explicit login',
    () async {
      final directory = await Directory.systemTemp.createTemp(
        'thudo-onboard-4-',
      );
      addTearDown(() async {
        if (await directory.exists()) await directory.delete(recursive: true);
      });
      final store = FileResidencePreferencesStore(
        supportDirectoryProvider: () async => directory,
      );
      await store.save(
        'student-configured',
        const ResidencePreferences(
          dormitory: DormitoryLocationPreference(
            buildingId: 'zijing-1',
            building: '紫荆1号楼',
          ),
        ),
      );

      final runtime = _DormitoryAuthRuntime();
      final container = ProviderContainer(
        overrides: [
          campusRuntimeProvider.overrideWith((ref) async => runtime),
          residencePreferencesStoreProvider.overrideWithValue(store),
        ],
      );
      addTearDown(container.dispose);

      await container.read(campusAuthProvider.future);
      await container
          .read(campusAuthProvider.notifier)
          .login(username: 'student-configured', password: 'secret');

      final state = container.read(campusAuthProvider).requireValue;
      expect(state.isAuthenticated, isTrue);
      expect(state.needsDormitorySetup, isFalse);
    },
  );

  test(
    'cold-start hydration and reconcileSession never set needsDormitorySetup: true, and requestLogin clears it',
    () async {
      final directory = await Directory.systemTemp.createTemp(
        'thudo-onboard-5-',
      );
      addTearDown(() async {
        if (await directory.exists()) await directory.delete(recursive: true);
      });
      final store = FileResidencePreferencesStore(
        supportDirectoryProvider: () async => directory,
      );

      // Cold-start hydrated authenticated session for an unconfigured user.
      final runtime = _DormitoryAuthRuntime(
        initialState: 'expired',
        initialUsername: 'student-hydrated',
      );
      final container = ProviderContainer(
        overrides: [
          campusRuntimeProvider.overrideWith((ref) async => runtime),
          residencePreferencesStoreProvider.overrideWithValue(store),
        ],
      );
      addTearDown(container.dispose);

      final initial = await container.read(campusAuthProvider.future);
      expect(initial.needsDormitorySetup, isFalse);

      await container.read(campusAuthProvider.notifier).reconcileSession();
      final recovered = container.read(campusAuthProvider).requireValue;
      expect(recovered.isAuthenticated, isTrue);
      expect(recovered.needsDormitorySetup, isFalse);

      // Verify requestLogin also clears needsDormitorySetup if active.
      await container
          .read(campusAuthProvider.notifier)
          .login(username: 'student-hydrated', password: 'secret');
      expect(
        container.read(campusAuthProvider).requireValue.needsDormitorySetup,
        isTrue,
      );
      container.read(campusAuthProvider.notifier).requestLogin();
      expect(
        container.read(campusAuthProvider).requireValue.needsDormitorySetup,
        isFalse,
      );
    },
  );

  test(
    'store load error gracefully defaults to needsDormitorySetup: false and never blocks login',
    () async {
      final runtime = _DormitoryAuthRuntime();
      final container = ProviderContainer(
        overrides: [
          campusRuntimeProvider.overrideWith((ref) async => runtime),
          residencePreferencesStoreProvider.overrideWithValue(
            _ThrowingResidenceStore(),
          ),
        ],
      );
      addTearDown(container.dispose);

      await container.read(campusAuthProvider.future);
      await container
          .read(campusAuthProvider.notifier)
          .login(username: 'student-io-error', password: 'secret');

      final state = container.read(campusAuthProvider).requireValue;
      expect(state.isAuthenticated, isTrue);
      expect(state.needsDormitorySetup, isFalse);
      expect(state.error, isNull);
    },
  );

  testWidgets(
    'DormitoryOnboardingPage shows inline error if save fails while keeping 跳过 usable',
    (tester) async {
      var skipped = false;
      await tester.pumpWidget(
        MaterialApp(
          theme: ThudoTheme.light(),
          home: FTheme(
            data: FTheme.neutral.light.desktop,
            platform: .macOS,
            child: DormitoryOnboardingPage(
              onSave: (_) async => throw StateError('disk full'),
              onSkip: () async => skipped = true,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey('宿舍-area-null')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('紫荆').last);
      await tester.pumpAndSettle();

      await tester.tap(
        find.byKey(ValueKey('宿舍-building-null-${ResidenceArea.zijing}')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('紫荆1号楼').last);
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey('dormitory-onboarding-save')));
      await tester.pumpAndSettle();

      expect(find.text('宿舍楼栋未保存，请重试或点击跳过。'), findsOneWidget);
      expect(skipped, isFalse);

      await tester.tap(find.byKey(const ValueKey('dormitory-onboarding-skip')));
      await tester.pumpAndSettle();
      expect(skipped, isTrue);
    },
  );
}
