// Lifecycle integration regressions using synthetic gateways and the real UI.
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shuimuli/app.dart';
import 'package:shuimuli/data/campus_runtime.dart';
import 'package:shuimuli/features/auth/second_factor_page.dart';
import 'package:shuimuli/features/auth/login_page.dart';
import 'package:shuimuli/features/services/widgets/service_card.dart';
import 'package:shuimuli/state/campus_auth_controller.dart';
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
  LifecycleAuditGateway gateway, {
  bool settle = true,
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(1280, 900);
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [campusRuntimeProvider.overrideWith((ref) async => gateway)],
      child: const ShuimuliApp(),
    ),
  );
  await tester.pumpAndSettle();
  final container = ProviderScope.containerOf(
    tester.element(find.byType(ShuimuliApp)),
    listen: false,
  );
  final card = find.byType(ServiceCard).first;
  await tester.ensureVisible(card);
  await tester.tap(card);
  if (settle) {
    await tester.pumpAndSettle();
  } else {
    // Let the route transition mount the reader before inspecting a recovery
    // deliberately held in flight. pumpAndSettle cannot finish its spinner.
    for (var frame = 0; frame < 12; frame++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
  }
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

class RenewingServiceGateway extends LifecycleAuditGateway
    implements
        SessionRecoveryRuntimeGateway,
        LocalSessionHydrationRuntimeGateway,
        CampusRuntimeStatusSource {
  final events = StreamController<CampusRuntimeStatus>.broadcast(sync: true);
  bool failNextRead = true;
  bool recoverNext = false;
  bool stopRecovery = false;
  bool needsFactor = false;
  bool factorOnRecovery = false;
  Completer<void>? recoveryPause;

  @override
  Stream<CampusRuntimeStatus> get statusChanges => events.stream;
  @override
  void disposeLifecycle() => unawaited(events.close());
  @override
  Future<CampusRuntimeStatus> hydrateLocalSession() => status();
  @override
  Future<CampusRuntimeStatus> status() async => CampusRuntimeStatus(
    state: signedOut
        ? 'signed_out'
        : needsFactor
        ? 'requires_second_factor'
        : backendExpired
        ? 'expired'
        : 'authenticated',
    username: signedOut ? null : 'fixture-user',
    secondFactorMethods: needsFactor ? ['totp'] : [],
    overviewAvailable: !backendExpired,
    automaticRecoveryEnabled: !signedOut,
  );

  @override
  Future<CampusCardAccount> loadCampusCardAccount() async {
    if (failNextRead) {
      failNextRead = false;
      backendExpired = true;
      hit('expired-read');
      events.add(await status());
      throw StateError('fixture session needs native recovery');
    }
    if (backendExpired) throw StateError('fixture recovery is still pending');
    return super.loadCampusCardAccount();
  }

  @override
  Future<SessionRecoveryResult> reconcileSession() async {
    if (!backendExpired) return SessionRecoveryResult(status: await status());
    hit('expired-reconcile');
    await recoveryPause?.future;
    if (factorOnRecovery) needsFactor = true;
    if (recoverNext) backendExpired = false;
    return SessionRecoveryResult(
      status: await status(),
      requiresLogin: backendExpired && stopRecovery && !needsFactor,
      retryAfter: backendExpired && !stopRecovery && !needsFactor
          ? const Duration(seconds: 60)
          : null,
    );
  }
}

void main() {
  test(
    'lifecycle renewal: recovery errors retain their category without exposing protocol data',
    () {
      for (final entry in const {
        'portal_resource_webvpn_login': 'WebVPN 登录状态尚未恢复，请重试',
        'portal_resume_network': '登录恢复时连接失败，请检查网络后重试',
        'portal_resume_account_format': '登录状态响应无法识别，请重试',
        'portal_resume_account_mismatch': '登录账号与当前账号不一致，请重新登录',
        'portal_resume_second_factor_required': '登录恢复需要验证，请完成当前验证',
        'portal_resume_rate_limited': '登录请求过于频繁，请稍后重试',
        'WebVPN 门户未返回目标服务跳转': 'WebVPN 门户未返回目标服务跳转',
        'INFO 登录状态恢复未完成，请重试': 'INFO 登录状态恢复未完成，请重试',
      }.entries) {
        expect(runtimeErrorMessage(StateError(entry.key)), entry.value);
        expect(runtimeErrorMessage(StateError(entry.value)), entry.value);
        final state = CampusAuthState.fromStatus(
          CampusRuntimeStatus(
            state: 'expired',
            username: 'fixture-user',
            secondFactorMethods: [],
            overviewAvailable: false,
            automaticRecoveryEnabled: true,
            error: entry.key,
          ),
        );
        expect(state.error, entry.value);
      }
      for (final error in [
        'unknown fixture failure https://fixture.invalid/?ticket=fixture-secret',
        'portal_unknown_fixture_category Cookie=fixture-secret',
      ]) {
        expect(runtimeErrorMessage(StateError(error)), '请求未完成，原因尚未确认，请重试');
      }
    },
  );

  testWidgets(
    'lifecycle renewal: in-flight service recovery survives duplicate callbacks and background transitions',
    (tester) async {
      final gateway = RenewingServiceGateway()
        ..recoveryPause = Completer<void>();
      final container = await mountAndOpen(tester, gateway, settle: false);
      final controller = container.read(campusAuthProvider.notifier);
      final pending = controller.recoverSessionForService(
        await gateway.status(),
      );
      await tester.pump();
      expect(gateway.calls['expired-reconcile'], 1);
      expect(find.byType(LoginPage), findsNothing);
      controller.pauseSessionRecovery();
      await tester.pump(const Duration(seconds: 10));
      expect(gateway.calls['expired-reconcile'], 1);
      gateway.recoverNext = true;
      gateway.recoveryPause!.complete();
      await pending;
      await tester.pumpAndSettle();
      await controller.resumeSessionRecovery();
      await tester.pumpAndSettle();
      expect(gateway.calls['expired-reconcile'], 1);
      expect(
        container.read(campusAuthProvider).requireValue.isAuthenticated,
        isTrue,
      );
      expect(
        find.byKey(const ValueKey('workspace-campus_card')),
        findsOneWidget,
      );
      expect(gateway.calls['card'], 1);
      expect(gateway.calls['login'], isNull);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'lifecycle renewal: expired service pauses at native second factor without sending codes',
    (tester) async {
      final gateway = RenewingServiceGateway()..factorOnRecovery = true;
      await mountAndOpen(tester, gateway);
      expect(find.byType(LoginPage), findsNothing);
      expect(find.byType(SecondFactorPage), findsOneWidget);
      await tester.pump(const Duration(minutes: 5));
      expect(gateway.calls['expired-reconcile'], 1);
      expect(gateway.calls['send-code'], isNull);
      expect(gateway.calls['login'], isNull);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'lifecycle renewal: native stop after scheduled service recovery exposes the login form',
    (tester) async {
      final gateway = RenewingServiceGateway();
      await mountAndOpen(tester, gateway);
      expect(find.byType(LoginPage), findsNothing);
      gateway.stopRecovery = true;
      await tester.pump(const Duration(seconds: 61));
      await tester.pumpAndSettle();
      expect(find.byType(LoginPage), findsOneWidget);
      expect(gateway.calls['expired-reconcile'], 2);
      await tester.pump(const Duration(minutes: 5));
      expect(gateway.calls['expired-reconcile'], 2);
      expect(gateway.calls['login'], isNull);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'lifecycle renewal: explicit logout cancels the pending service return',
    (tester) async {
      final gateway = RenewingServiceGateway()
        ..recoveryPause = Completer<void>();
      final container = await mountAndOpen(tester, gateway, settle: false);
      final controller = container.read(campusAuthProvider.notifier);
      await controller.logout();
      gateway.recoverNext = true;
      gateway.recoveryPause!.complete();
      await tester.pumpAndSettle();
      expect(find.byType(LoginPage), findsOneWidget);
      expect(find.byKey(const ValueKey('workspace-campus_card')), findsNothing);
      expect(
        container.read(campusAuthProvider).requireValue.phase,
        CampusAuthPhase.signedOut,
      );
      await tester.pump(const Duration(minutes: 5));
      expect(gateway.calls['expired-reconcile'], 1);
      expect(gateway.calls['card'], isNull);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'lifecycle renewal: service error preserves native retry and returns to the requested page across two expiries',
    (tester) async {
      final gateway = RenewingServiceGateway();
      final container = await mountAndOpen(tester, gateway);
      final controller = container.read(campusAuthProvider.notifier);
      expect(find.byType(LoginPage), findsNothing);
      expect(
        container
            .read(campusAuthProvider)
            .requireValue
            .sessionRecoveryScheduled,
        isTrue,
      );
      expect(gateway.calls['expired-reconcile'], 1);
      for (var cycle = 1; cycle <= 2; cycle++) {
        gateway.recoverNext = true;
        await tester.pump(const Duration(seconds: 61));
        await tester.pumpAndSettle();
        expect(find.byType(LoginPage), findsNothing);
        expect(
          find.byKey(const ValueKey('workspace-campus_card')),
          findsOneWidget,
        );
        expect(find.text('账户余额'), findsOneWidget);
        expect(gateway.calls['card'], cycle);
        expect(gateway.calls['expired-reconcile'], cycle * 2);
        expect(
          container.read(campusAuthProvider).requireValue.isAuthenticated,
          isTrue,
        );
        if (cycle == 1) {
          gateway.failNextRead = true;
          gateway.recoverNext = false;
          await tester.tap(find.widgetWithText(TextButton, '刷新'));
          await tester.pumpAndSettle();
          expect(find.byType(LoginPage), findsNothing);
          expect(
            container
                .read(campusAuthProvider)
                .requireValue
                .sessionRecoveryScheduled,
            isTrue,
          );
        }
      }
      expect(gateway.calls['login'], isNull);
      expect(gateway.calls['send-code'], isNull);
      expect(gateway.calls['connect'], isNull);
      controller.pauseSessionRecovery();
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'lifecycle renewal: terminal native recovery opens login without a timer loop',
    (tester) async {
      final gateway = RenewingServiceGateway()..stopRecovery = true;
      await mountAndOpen(tester, gateway);
      expect(find.byType(LoginPage), findsOneWidget);
      expect(gateway.calls['expired-reconcile'], 1);
      await tester.pump(const Duration(minutes: 5));
      expect(gateway.calls['expired-reconcile'], 1);
      expect(gateway.calls['send-code'], isNull);
      expect(gateway.calls['login'], isNull);
      expect(tester.takeException(), isNull);
    },
  );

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
