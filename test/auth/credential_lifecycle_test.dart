// Lifecycle integration regressions using synthetic gateways and the real UI.
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:thyou/app.dart';
import 'package:thyou/data/campus_runtime.dart';
import 'package:thyou/features/auth/second_factor_page.dart';
import 'package:thyou/features/services/widgets/service_card.dart';
import 'package:thyou/state/campus_auth_controller.dart';
import '../functional_pages/functional_pages_test.dart' as fixtures;

class LifecycleAuditGateway extends fixtures.FixtureGateway {
  LifecycleAuditGateway() : super('campus_card');
  bool expireOnCardRead = false;
  bool backendExpired = false;

  @override
  Future<CampusRuntimeStatus> status() async {
    if (!backendExpired) return super.status();
    return const CampusRuntimeStatus(
      state: 'expired',
      username: 'fixture-user',
      secondFactorMethods: [],
      overviewAvailable: false,
      automaticRecoveryEnabled: false,
      error: '统一认证已过期，请重新登录',
    );
  }

  @override
  Future<CampusCardAccount> loadCampusCardAccount() async {
    if (!expireOnCardRead) return super.loadCampusCardAccount();
    hit('card');
    backendExpired = true;
    throw StateError('统一认证已过期，请重新登录');
  }
}

Future<ProviderContainer> mountAndOpen(
  WidgetTester tester,
  LifecycleAuditGateway gateway,
) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(1280, 900);
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [campusRuntimeProvider.overrideWith((ref) async => gateway)],
      child: const ThyouApp(),
    ),
  );
  await tester.pumpAndSettle();
  final container = ProviderScope.containerOf(
    tester.element(find.byType(ThyouApp)),
    listen: false,
  );
  final card = find.byType(ServiceCard).first;
  await tester.ensureVisible(card);
  await tester.tap(card);
  await tester.pumpAndSettle();
  return container;
}

class DelayedLifecycleGateway extends Fake implements CampusRuntimeGateway {
  final loginReply = Completer<CampusRuntimeStatus>();
  final factorReply = Completer<CampusRuntimeStatus>();
  String phase = 'authenticated';
  String? warning;

  CampusRuntimeStatus snapshot() => CampusRuntimeStatus(
    state: phase,
    username: phase == 'signed_out' ? null : 'fixture-user',
    secondFactorMethods: phase == 'requires_second_factor' ? ['wechat'] : [],
    overviewAvailable: false,
    automaticRecoveryEnabled: false,
    error: warning,
  );
  @override
  Future<CampusRuntimeStatus> status() async => snapshot();
  @override
  Future<CampusRuntimeStatus> login({
    required String username,
    required String password,
    bool? graduate,
    bool stageSelectionExplicit = false,
    bool trustDevice = false,
    bool rememberCredentials = true,
  }) => loginReply.future;
  @override
  Future<CampusRuntimeStatus> completeSecondFactor({
    required String method,
    required String verificationCode,
  }) => factorReply.future;
  @override
  Future<CampusRuntimeStatus> logout() async {
    phase = 'signed_out';
    return snapshot();
  }
}

class StreamingLifecycleGateway extends DelayedLifecycleGateway
    implements CampusRuntimeStatusSource {
  final events = StreamController<CampusRuntimeStatus>.broadcast();
  @override
  Stream<CampusRuntimeStatus> get statusChanges => events.stream;
  @override
  void disposeLifecycle() {
    unawaited(events.close());
  }
}

class AccountSwitchLifecycleGateway extends LifecycleAuditGateway {
  String account = 'fixture-user';
  @override
  Future<CampusRuntimeStatus> status() async => CampusRuntimeStatus(
    state: 'authenticated',
    username: account,
    secondFactorMethods: [],
    overviewAvailable: true,
    automaticRecoveryEnabled: false,
  );
}

Future<ProviderContainer> lifecycleContainer(
  DelayedLifecycleGateway gateway,
) async {
  final container = ProviderContainer(
    overrides: [campusRuntimeProvider.overrideWith((ref) async => gateway)],
  );
  addTearDown(container.dispose);
  await container.read(campusAuthProvider.future);
  return container;
}

void main() {
  test(
    'lifecycle controller: real status-source contract publishes expiry without another business request',
    () async {
      final gateway = StreamingLifecycleGateway();
      final container = await lifecycleContainer(gateway);
      addTearDown(gateway.disposeLifecycle);
      gateway.phase = 'expired';
      gateway.events.add(gateway.snapshot());
      await Future<void>.delayed(Duration.zero);
      expect(
        container.read(campusAuthProvider).requireValue.phase,
        CampusAuthPhase.expired,
      );
      expect(
        container.read(campusAuthProvider).requireValue.username,
        'fixture-user',
      );
    },
  );

  test(
    'lifecycle controller: late login cannot reverse completed logout',
    () async {
      final gateway = DelayedLifecycleGateway();
      final container = await lifecycleContainer(gateway);
      final controller = container.read(campusAuthProvider.notifier);
      final pending = controller.login(
        username: 'fixture-user',
        password: 'synthetic',
      );
      await Future<void>.delayed(Duration.zero);
      await controller.logout();
      gateway.loginReply.complete(
        const CampusRuntimeStatus(
          state: 'authenticated',
          username: 'fixture-user',
          secondFactorMethods: [],
          overviewAvailable: true,
          automaticRecoveryEnabled: false,
        ),
      );
      await pending;
      expect(
        container.read(campusAuthProvider).requireValue.phase,
        CampusAuthPhase.signedOut,
      );
    },
  );

  test(
    'lifecycle controller: late verification cannot reverse completed logout',
    () async {
      final gateway = DelayedLifecycleGateway()
        ..phase = 'requires_second_factor';
      final container = await lifecycleContainer(gateway);
      final controller = container.read(campusAuthProvider.notifier);
      final pending = controller.completeSecondFactor(
        method: 'wechat',
        verificationCode: 'synthetic',
      );
      await Future<void>.delayed(Duration.zero);
      await controller.logout();
      gateway.factorReply.complete(
        const CampusRuntimeStatus(
          state: 'authenticated',
          username: 'fixture-user',
          secondFactorMethods: [],
          overviewAvailable: true,
          automaticRecoveryEnabled: false,
        ),
      );
      await pending;
      expect(
        container.read(campusAuthProvider).requireValue.phase,
        CampusAuthPhase.signedOut,
      );
    },
  );

  test(
    'lifecycle controller: logout cleanup warning remains visible after sign out',
    () async {
      const warning = '当前会话已退出，但本地凭证清理未完整完成，请检查应用数据目录权限';
      final gateway = DelayedLifecycleGateway()..warning = warning;
      final container = await lifecycleContainer(gateway);
      await container.read(campusAuthProvider.notifier).logout();
      final value = container.read(campusAuthProvider).requireValue;
      expect(value.phase, CampusAuthPhase.signedOut);
      expect(value.error, warning);
      expect(value.automaticRecoveryEnabled, isFalse);
    },
  );

  testWidgets(
    'lifecycle repair: account switch discards pushed views and reloads the account projection',
    (tester) async {
      final gateway = AccountSwitchLifecycleGateway();
      final container = await mountAndOpen(tester, gateway);
      final readsBefore = gateway.calls['overview'] ?? 0;
      gateway.account = 'fixture-next-account';
      container
          .read(campusAuthProvider.notifier)
          .updateFromStatus(await gateway.status());
      await tester.pumpAndSettle();
      final navigator = tester
          .widget<MaterialApp>(find.byType(MaterialApp))
          .navigatorKey!
          .currentState!;
      expect(navigator.canPop(), isFalse);
      expect(
        container.read(campusAuthProvider).requireValue.username,
        'fixture-next-account',
      );
      expect(gateway.calls['overview'], greaterThan(readsBefore));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'lifecycle repair: business expiry must synchronize global authentication',
    (tester) async {
      final gateway = LifecycleAuditGateway()..expireOnCardRead = true;
      final container = await mountAndOpen(tester, gateway);
      expect(gateway.backendExpired, isTrue);
      final phase = container.read(campusAuthProvider).requireValue.phase;
      expect(
        phase,
        CampusAuthPhase.expired,
        reason:
            'a normal business read must publish the Rust authentication transition, not leave a permanently authenticated shell',
      );
    },
  );

  testWidgets(
    'lifecycle repair: global second-factor transition must reveal verification root',
    (tester) async {
      final gateway = LifecycleAuditGateway();
      final container = await mountAndOpen(tester, gateway);
      container
          .read(campusAuthProvider.notifier)
          .updateFromStatus(
            const CampusRuntimeStatus(
              state: 'requires_second_factor',
              username: 'fixture-user',
              secondFactorMethods: ['wechat'],
              overviewAvailable: false,
              automaticRecoveryEnabled: false,
            ),
          );
      await tester.pumpAndSettle();
      final navigator = tester
          .widget<MaterialApp>(find.byType(MaterialApp))
          .navigatorKey!
          .currentState!;
      expect(
        navigator.canPop(),
        isFalse,
        reason:
            'switching MaterialApp.home to verification must also remove the obsolete authenticated feature route',
      );
      expect(find.byType(SecondFactorPage), findsOneWidget);
    },
  );
}
