import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shuimuli/app.dart';
import 'package:shuimuli/data/campus_runtime.dart';
import 'package:shuimuli/state/campus_auth_controller.dart';

class RecoveryGateway extends Fake
    implements CampusRuntimeGateway, SessionRecoveryRuntimeGateway {
  String phase = 'expired';
  int reconciliations = 0;
  int logins = 0;
  int codeSends = 0;
  Duration? retryAfter = const Duration(seconds: 60);
  bool recoverNext = false;
  Completer<void>? pause;
  CampusRuntimeStatus snapshot() => CampusRuntimeStatus(
    state: phase,
    username: phase == 'signed_out' ? null : 'fixture-saved-account',
    automaticRecoveryEnabled: phase != 'signed_out',
    overviewAvailable: false,
    secondFactorMethods: phase == 'requires_second_factor'
        ? const ['totp']
        : const [],
    error: phase == 'expired' ? '连接暂时不可用，稍后自动重试' : null,
  );
  @override
  Future<CampusRuntimeStatus> status() async => snapshot();
  @override
  Future<SessionRecoveryResult> reconcileSession() async {
    reconciliations++;
    await pause?.future;
    if (recoverNext) phase = 'authenticated';
    return SessionRecoveryResult(
      status: snapshot(),
      retryAfter: phase == 'expired' ? retryAfter : null,
    );
  }

  @override
  Future<CampusRuntimeStatus> logout() async {
    phase = 'signed_out';
    return snapshot();
  }

  @override
  Future<CampusRuntimeStatus> login({
    required String username,
    required String password,
    bool? graduate,
    bool stageSelectionExplicit = false,
    bool trustDevice = false,
    bool rememberCredentials = true,
  }) async {
    logins++;
    return snapshot();
  }

  @override
  Future<CampusRuntimeStatus> sendSecondFactorCode({
    required String method,
  }) async {
    codeSends++;
    return snapshot();
  }

  @override
  Future<CampusOverviewFacade> loadOverview({required String date}) async =>
      throw StateError('no fixture business data');
}

class PendingCookieGateway extends RecoveryGateway {
  PendingCookieGateway() {
    phase = 'authenticated';
  }
  String? warning;
  @override
  CampusRuntimeStatus snapshot() => CampusRuntimeStatus(
    state: phase,
    username: 'fixture-saved-account',
    secondFactorMethods: const [],
    overviewAvailable: false,
    automaticRecoveryEnabled: true,
    error: warning,
  );
  @override
  Future<SessionRecoveryResult> reconcileSession() async {
    final result = await super.reconcileSession();
    return SessionRecoveryResult(
      status: result.status,
      retryAfter: recoverNext ? null : const Duration(seconds: 60),
    );
  }
}

Future<ProviderContainer> mount(
  WidgetTester tester,
  RecoveryGateway gateway,
) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: [campusRuntimeProvider.overrideWith((ref) async => gateway)],
      child: const ShuimuliApp(),
    ),
  );
  await tester.pump();
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 500));
  return ProviderScope.containerOf(
    tester.element(find.byType(ShuimuliApp)),
    listen: false,
  );
}

void main() {
  testWidgets(
    'experience reference recovery keeps pending cookie proof visible despite an authenticated cache shell',
    (tester) async {
      final gateway = PendingCookieGateway();
      final container = await mount(tester, gateway);
      expect(find.text('连接暂不可用，将自动重试'), findsOneWidget);
      gateway.warning = '连接暂时不可用，稍后自动重试';
      await container
          .read(campusAuthProvider.notifier)
          .synchronizeFromRuntime();
      expect(
        container
            .read(campusAuthProvider)
            .requireValue
            .sessionRecoveryScheduled,
        isTrue,
      );
      gateway.recoverNext = true;
      gateway.warning = null;
      await tester.pump(const Duration(seconds: 61));
      await tester.pump();
      await tester.pump();
      expect(gateway.reconciliations, 2);
      expect(
        container
            .read(campusAuthProvider)
            .requireValue
            .sessionRecoveryScheduled,
        isFalse,
      );
      expect(find.text('连接暂不可用，将自动重试'), findsNothing);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'experience reference recovery rapid background round trips retain one native call and resume its timer',
    (tester) async {
      final gateway = RecoveryGateway();
      await mount(tester, gateway);
      gateway.pause = Completer<void>();
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();
      expect(gateway.reconciliations, 2);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();
      expect(gateway.reconciliations, 2);
      gateway.pause!.complete();
      await tester.pump();
      await tester.pump();
      gateway.pause = null;
      gateway.recoverNext = true;
      await tester.pump(const Duration(seconds: 61));
      await tester.pump();
      await tester.pump();
      expect(gateway.reconciliations, 3);
      expect(gateway.logins, 0);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'experience reference recovery pauses timers in background and reconciles on return',
    (tester) async {
      final gateway = RecoveryGateway();
      final container = await mount(tester, gateway);
      expect(gateway.reconciliations, 1);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      await tester.pump(const Duration(minutes: 2));
      expect(gateway.reconciliations, 1);
      gateway.recoverNext = true;
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(gateway.reconciliations, 2);
      expect(
        container.read(campusAuthProvider).requireValue.phase,
        CampusAuthPhase.authenticated,
      );
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'experience reference recovery shares one active operation and ignores completion after logout',
    (tester) async {
      final gateway = RecoveryGateway();
      final container = await mount(tester, gateway);
      gateway.pause = Completer<void>();
      final controller = container.read(campusAuthProvider.notifier);
      final a = controller.reconcileSession();
      final b = controller.reconcileSession();
      expect(identical(a, b), isTrue);
      await tester.pump();
      expect(gateway.reconciliations, 2);
      expect(
        container.read(campusAuthProvider).requireValue.isRecoveringSession,
        isTrue,
      );
      await controller.logout();
      gateway.recoverNext = true;
      gateway.pause!.complete();
      await a;
      await tester.pump();
      expect(
        container.read(campusAuthProvider).requireValue.phase,
        CampusAuthPhase.signedOut,
      );
      await tester.pump(const Duration(minutes: 2));
      expect(gateway.reconciliations, 2);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'experience reference recovery explicit login screen cancels automatic attempts',
    (tester) async {
      final gateway = RecoveryGateway();
      final container = await mount(tester, gateway);
      container.read(campusAuthProvider.notifier).requestLogin();
      await tester.pump();
      await tester.pump(const Duration(minutes: 2));
      await container.read(campusAuthProvider.notifier).resumeSessionRecovery();
      expect(gateway.reconciliations, 1);
      expect(gateway.logins, 0);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'experience reference recovery stopped native policy does not become a retry loop',
    (tester) async {
      final gateway = RecoveryGateway()..retryAfter = null;
      await mount(tester, gateway);
      expect(gateway.reconciliations, 1);
      await tester.pump(const Duration(minutes: 15));
      expect(gateway.reconciliations, 1);
      expect(gateway.logins, 0);
      expect(gateway.codeSends, 0);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'experience reference recovery pending second factor is shown without automatic code sending',
    (tester) async {
      final gateway = RecoveryGateway()..phase = 'requires_second_factor';
      await mount(tester, gateway);
      await tester.pump(const Duration(minutes: 5));
      expect(gateway.reconciliations, 1);
      expect(gateway.codeSends, 0);
      expect(gateway.logins, 0);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'experience reference recovery scheduled notice does not demand a new password',
    (tester) async {
      await mount(tester, RecoveryGateway());
      expect(find.text('连接暂不可用，将自动重试'), findsOneWidget);
      expect(find.text('重新登录'), findsNothing);
      expect(find.text('当前为离线缓存，登录后可更新'), findsNothing);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'experience reference recovery startup uses saved-session reconciliation rather than only local status',
    (tester) async {
      final gateway = RecoveryGateway();
      await mount(tester, gateway);
      expect(gateway.reconciliations, 1);
      expect(gateway.logins, 0);
      expect(gateway.codeSends, 0);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'experience reference recovery honors Rust cooldown then reconnects without a password prompt',
    (tester) async {
      final gateway = RecoveryGateway();
      final container = await mount(tester, gateway);
      expect(gateway.reconciliations, 1);
      await tester.pump(const Duration(seconds: 30));
      expect(gateway.reconciliations, 1);
      gateway.recoverNext = true;
      await tester.pump(const Duration(seconds: 31));
      await tester.pump();
      await tester.pump();
      expect(gateway.reconciliations, 2);
      expect(
        container.read(campusAuthProvider).requireValue.phase,
        CampusAuthPhase.authenticated,
      );
      expect(gateway.logins, 0);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'experience reference recovery stops automatic attempts after explicit logout',
    (tester) async {
      final gateway = RecoveryGateway();
      final container = await mount(tester, gateway);
      await container.read(campusAuthProvider.notifier).logout();
      await tester.pump();
      final calls = gateway.reconciliations;
      await tester.pump(const Duration(minutes: 2));
      expect(gateway.reconciliations, calls);
      expect(
        container.read(campusAuthProvider).requireValue.phase,
        CampusAuthPhase.signedOut,
      );
      await tester.pumpWidget(const SizedBox());
    },
  );
}
