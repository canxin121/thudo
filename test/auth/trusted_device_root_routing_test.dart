import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:thudo/app.dart';
import 'package:thudo/data/experience_preferences.dart';
import 'package:thudo/data/residence_preferences.dart';
import 'package:thudo/data/service_catalog_repository.dart';
import 'package:thudo/features/auth/login_page.dart';
import 'package:thudo/features/auth/session_recovery_notice.dart';
import 'package:thudo/features/overview/overview_data.dart';
import 'package:thudo/features/shell/app_shell.dart';
import 'package:thudo/state/campus_auth_controller.dart';
import 'package:thudo/state/experience_controller.dart';
import 'package:thudo/state/overview_controller.dart';
import 'package:thudo/state/residence_preferences_controller.dart';
import 'package:thudo/data/thukit_service_hall_read.dart';
import 'package:thudo/state/thos_controller.dart';
import 'package:thudo/state/thukit_thos_controller.dart';
import 'package:thukit/read.dart' as provenance;
import 'package:thukit/service_hall.dart' as sdk_hall;
import 'package:thudo/state/thukit_client_provider.dart';
import 'package:thukit/auth.dart';

class _FakeRecoveryIdentityAuthClient implements IdentityAuthClient {
  _FakeRecoveryIdentityAuthClient(this._owner);

  final _FakeRecoveryClient _owner;

  @override
  Future<IdentityLoginResult?> interaction() async => null;

  @override
  Future<AuthStatus> revalidateRestoredSession() async {
    _owner.revalidateCalls += 1;
    final gate = _owner.revalidateGate;
    if (gate != null && !gate.isCompleted) {
      await gate.future;
    }
    _owner.currentStatus = _owner.statusAfterRevalidate ?? _owner.currentStatus;
    return _owner.currentStatus;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeRecoveryAuthClient implements AuthClient {
  _FakeRecoveryAuthClient(this._owner) {
    identity = _FakeRecoveryIdentityAuthClient(_owner);
  }

  final _FakeRecoveryClient _owner;

  @override
  late final _FakeRecoveryIdentityAuthClient identity;

  @override
  Future<AuthStatus> status() async => _owner.currentStatus;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeRecoveryClient implements ThuKitClient {
  _FakeRecoveryClient({
    required this.currentStatus,
    this.statusAfterRevalidate,
    this.revalidateGate,
  }) {
    auth = _FakeRecoveryAuthClient(this);
  }

  AuthStatus currentStatus;
  AuthStatus? statusAfterRevalidate;
  Completer<void>? revalidateGate;
  int revalidateCalls = 0;

  @override
  late final _FakeRecoveryAuthClient auth;

  @override
  void dispose() {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _StubOverviewController extends OverviewController {
  @override
  Future<OverviewData> build() async => OverviewData(
    date: '2026-12-29',
    generatedAt: DateTime.utc(2026, 12, 29, 12, 30),
    source: OverviewSource.cache,
  );

  @override
  Future<void> refresh({bool force = true}) async {}
}

class _StubThosController extends ThosPendingController {
  @override
  Future<ThosPendingData> build() async => const ThosPendingData(
    items: [],
    reportedTodoCount: 0,
    complete: true,
    generatedAt: '2026-12-29T12:30:00Z',
    source: 'cache',
    status: 'ok',
  );

  @override
  Future<void> refresh({bool force = true}) async {}
}

class _StubExperienceController extends ExperienceController {
  @override
  Future<DashboardPreferences> build() async =>
      const DashboardPreferences(autoRefresh: false, preload: false);
}

class _StubResidenceController extends ResidencePreferencesController {
  @override
  Future<ResidencePreferences> build() async => const ResidencePreferences();
}

List<dynamic> _shellOverrides(_FakeRecoveryClient client) => [
  thuKitClientProvider.overrideWith((ref) async => client),
  overviewProvider.overrideWith(_StubOverviewController.new),
  thosPendingProvider.overrideWith(_StubThosController.new),
  experiencePreferencesProvider.overrideWith(_StubExperienceController.new),
  residencePreferencesProvider.overrideWith(_StubResidenceController.new),
  serviceCatalogRepositoryProvider.overrideWithValue(
    ServiceCatalogRepository(
      loadBridgeCatalog: () async => const <String, Object?>{
        'services': <Map<String, Object?>>[
          {
            'id': 'learn',
            'title': '网络学堂',
            'category': 'academics',
            'availability': 'available',
            'status': 'ready',
            'visibleByDefault': true,
            'capabilities': <String>['read_courses'],
          },
        ],
      },
    ),
  ),
];

class _FakeRecoveryServiceHallRead implements ThuKitServiceHallRead {
  final List<sdk_hall.ServiceHallReadPolicy> policies = [];

  @override
  Future<provenance.ReadResult<sdk_hall.ServiceHallPending>> pending({
    required sdk_hall.ServiceHallReadPolicy policy,
  }) async {
    policies.add(policy);
    if (policy == sdk_hall.ServiceHallReadPolicy.cacheOnly) {
      throw StateError('service_hall:cache_miss');
    }
    return provenance.ReadResult(
      data: sdk_hall.ServiceHallPending(
        tasks: [],
        reportedPendingCount: 0,
        coverage: provenance.ReadCoverage.complete,
      ),
      metadata: provenance.ReadMetadata(
        source: provenance.ReadSource.live,
        freshness: provenance.CacheFreshness.notApplicable,
        observedAt: DateTime.utc(2026, 12, 29, 14, 20),
        coverage: provenance.ReadCoverage.complete,
      ),
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  test(
    'cold-start restoredUnverified starts recovering immediately and promotes to authenticated without dropping reconcileSession',
    () async {
      final gate = Completer<void>();
      final client = _FakeRecoveryClient(
        currentStatus: const AuthStatus(
          identity: AccountStatus(
            AccountState.restoredUnverified,
            username: 'zhang-xd26',
          ),
          selfService: AccountStatus(AccountState.signedOut),
          automaticRecoveryEnabled: true,
          loginRequired: false,
        ),
        statusAfterRevalidate: const AuthStatus(
          identity: AccountStatus(
            AccountState.authenticated,
            username: 'zhang-xd26',
          ),
          selfService: AccountStatus(AccountState.signedOut),
          automaticRecoveryEnabled: true,
          loginRequired: false,
        ),
        revalidateGate: gate,
      );

      final container = ProviderContainer(
        overrides: [thuKitClientProvider.overrideWith((ref) async => client)],
      );
      addTearDown(container.dispose);
      container.listen(campusAuthProvider, (_, _) {});

      final initial = await container.read(campusAuthProvider.future);
      expect(initial.isRecoveringSession, isTrue);
      expect(initial.requiresInteractiveLogin, isFalse);

      // Let the post-build macrotask invoke revalidateRestoredSession().
      await Future<void>.delayed(Duration.zero);
      expect(client.revalidateCalls, 1);

      gate.complete();
      await Future<void>.delayed(Duration.zero);
      await Future<void>.delayed(Duration.zero);

      final recovered = container.read(campusAuthProvider).requireValue;
      expect(recovered.phase, CampusAuthPhase.authenticated);
      expect(recovered.isRecoveringSession, isFalse);
      expect(recovered.requiresInteractiveLogin, isFalse);
    },
  );

  test(
    'cold-start expired with saved trusted-device credentials auto-recovers instead of giving up',
    () async {
      final client = _FakeRecoveryClient(
        currentStatus: const AuthStatus(
          identity: AccountStatus(
            AccountState.expired,
            username: 'zhang-xd26',
          ),
          selfService: AccountStatus(AccountState.signedOut),
          automaticRecoveryEnabled: true,
          loginRequired: false,
        ),
        statusAfterRevalidate: const AuthStatus(
          identity: AccountStatus(
            AccountState.authenticated,
            username: 'zhang-xd26',
          ),
          selfService: AccountStatus(AccountState.signedOut),
          automaticRecoveryEnabled: true,
          loginRequired: false,
        ),
      );

      final container = ProviderContainer(
        overrides: [thuKitClientProvider.overrideWith((ref) async => client)],
      );
      addTearDown(container.dispose);
      container.listen(campusAuthProvider, (_, _) {});

      final initial = await container.read(campusAuthProvider.future);
      expect(initial.isRecoveringSession, isTrue);
      expect(initial.requiresInteractiveLogin, isFalse);

      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(client.revalidateCalls, 1);

      final recovered = container.read(campusAuthProvider).requireValue;
      expect(recovered.phase, CampusAuthPhase.authenticated);
      expect(recovered.isRecoveringSession, isFalse);
    },
  );

  testWidgets(
    'when login is truly required (untrusted / credentials rejected), ThudoApp routes directly to LoginPage with zero local login UI',
    (tester) async {
      final client = _FakeRecoveryClient(
        currentStatus: const AuthStatus(
          identity: AccountStatus(
            AccountState.expired,
            username: 'zhang-xd26',
          ),
          selfService: AccountStatus(AccountState.signedOut),
          automaticRecoveryEnabled: false,
          loginRequired: true,
        ),
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: _shellOverrides(client).cast(),
          child: const ThudoApp(),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(LoginPage), findsOneWidget);
      expect(find.byType(ThudoAppShell), findsNothing);
      expect(find.text('连接恢复尚未完成'), findsNothing);
      expect(find.text('需登录'), findsNothing);
    },
  );

  testWidgets(
    'when trusted-device silent recovery is running at cold start, ThudoApp mounts shell seamlessly with zero recovery/login banner and zero 需登录 labels',
    (tester) async {
      final gate = Completer<void>();
      final client = _FakeRecoveryClient(
        currentStatus: const AuthStatus(
          identity: AccountStatus(
            AccountState.restoredUnverified,
            username: 'zhang-xd26',
          ),
          selfService: AccountStatus(AccountState.signedOut),
          automaticRecoveryEnabled: true,
          loginRequired: false,
        ),
        statusAfterRevalidate: const AuthStatus(
          identity: AccountStatus(
            AccountState.authenticated,
            username: 'zhang-xd26',
          ),
          selfService: AccountStatus(AccountState.signedOut),
          automaticRecoveryEnabled: true,
          loginRequired: false,
        ),
        revalidateGate: gate,
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: _shellOverrides(client).cast(),
          child: const ThudoApp(),
        ),
      );
      await tester.pump();
      await tester.pump();

      expect(find.byType(ThudoAppShell), findsOneWidget);
      expect(find.byType(LoginPage), findsNothing);
      expect(find.byType(SessionRecoveryNotice), findsNothing);
      expect(find.text('连接恢复尚未完成'), findsNothing);
      expect(find.text('重新登录'), findsNothing);
      expect(find.text('需登录'), findsNothing);

      gate.complete();
      await tester.pumpAndSettle();

      expect(find.byType(ThudoAppShell), findsOneWidget);
      expect(find.text('重新登录'), findsNothing);
      expect(find.text('需登录'), findsNothing);
    },
  );

  testWidgets(
    'when offline on a trusted device, SessionRecoveryNotice shows offline retry without any 重新登录 button',
    (tester) async {
      var retried = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SessionRecoveryNotice(
              recovering: false,
              scheduled: false,
              onRetry: () => retried += 1,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('网络暂时不可用，当前显示缓存内容'), findsOneWidget);
      expect(find.text('重新登录'), findsNothing);
      expect(find.text('连接恢复尚未完成'), findsNothing);
      await tester.tap(find.byIcon(Icons.refresh));
      await tester.pumpAndSettle();
      expect(retried, 1);
    },
  );

  test(
    'ThosPendingController holds cleanly in loading during silent cold-start recovery instead of flashing session_expired',
    () async {
      final gate = Completer<void>();
      final client = _FakeRecoveryClient(
        currentStatus: const AuthStatus(
          identity: AccountStatus(
            AccountState.restoredUnverified,
            username: 'zhang-xd26',
          ),
          selfService: AccountStatus(AccountState.signedOut),
          automaticRecoveryEnabled: true,
          loginRequired: false,
        ),
        statusAfterRevalidate: const AuthStatus(
          identity: AccountStatus(
            AccountState.authenticated,
            username: 'zhang-xd26',
          ),
          selfService: AccountStatus(AccountState.signedOut),
          automaticRecoveryEnabled: true,
          loginRequired: false,
        ),
        revalidateGate: gate,
      );
      final fakeHall = _FakeRecoveryServiceHallRead();
      final container = ProviderContainer(
        overrides: [
          thuKitClientProvider.overrideWith((ref) async => client),
          thuKitServiceHallReadProvider.overrideWith((ref) async => fakeHall),
        ],
      );
      addTearDown(container.dispose);
      container.listen(campusAuthProvider, (_, _) {});
      container.listen(thosPendingProvider, (_, _) {});

      await container.read(campusAuthProvider.future);
      await Future<void>.delayed(Duration.zero);

      // While recovery is running, THOS checks cacheOnly only — never fires a
      // doomed live read and never enters AsyncError!
      final duringRecovery = container.read(thosPendingProvider);
      expect(duringRecovery.hasError, isFalse);
      expect(duringRecovery.isLoading, isTrue);
      expect(fakeHall.policies, [sdk_hall.ServiceHallReadPolicy.cacheOnly]);

      // Once recovery completes, THOS automatically rebuilds and succeeds live.
      gate.complete();
      await Future<void>.delayed(const Duration(milliseconds: 20));
      final loaded = await container.read(thosPendingProvider.future);
      expect(loaded.items, isEmpty);
      expect(fakeHall.policies.last, sdk_hall.ServiceHallReadPolicy.preferFreshCache);
    },
  );
}
