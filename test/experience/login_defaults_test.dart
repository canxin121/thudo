import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:forui/forui.dart';
import 'package:shuimuli/app.dart';
import 'package:shuimuli/core/core.dart';
import 'package:shuimuli/data/campus_runtime.dart';
import 'package:shuimuli/features/auth/login_page.dart';
import 'package:shuimuli/features/auth/second_factor_page.dart';
import 'package:shuimuli/state/campus_auth_controller.dart';

/// Synthetic runtime only: never reads stored credentials or contacts campus.
class DefaultRecoveryGateway extends Fake
    implements CampusRuntimeGateway, AcademicStageInferenceRuntimeGateway {
  String phase = 'signed_out';
  String? username;
  bool recoveryEnabled = false;
  int loginCalls = 0;
  int logoutCalls = 0;
  int codeSends = 0;
  final recoveryRequests = <bool>[];
  final trustRequests = <bool>[];

  CampusRuntimeStatus snapshot() => CampusRuntimeStatus(
    state: phase,
    username: username,
    secondFactorMethods: phase == 'requires_second_factor'
        ? const ['totp']
        : const [],
    overviewAvailable: false,
    automaticRecoveryEnabled: recoveryEnabled,
  );

  @override
  Future<CampusRuntimeStatus> status() async => snapshot();

  @override
  Future<bool?> inferAcademicStage({required String username}) async => false;

  @override
  Future<CampusRuntimeStatus> login({
    required String username,
    required String password,
    bool? graduate,
    bool stageSelectionExplicit = false,
    bool trustDevice = false,
    bool rememberCredentials = false,
  }) async {
    loginCalls++;
    this.username = username;
    recoveryRequests.add(rememberCredentials);
    trustRequests.add(trustDevice);
    recoveryEnabled = rememberCredentials;
    phase = 'requires_second_factor';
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
      throw StateError('fixture has no business data');

  @override
  Future<CampusRuntimeStatus> logout() async {
    logoutCalls++;
    phase = 'signed_out';
    username = null;
    recoveryEnabled = false;
    return snapshot();
  }
}

class StartupFailureController extends CampusAuthController {
  @override
  Future<CampusAuthState> build() async =>
      throw StateError('fixture startup status unavailable');
}

Future<ProviderContainer> mountApp(
  WidgetTester tester,
  DefaultRecoveryGateway gateway, {
  bool startupFailure = false,
}) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        campusRuntimeProvider.overrideWith((ref) async => gateway),
        if (startupFailure)
          campusAuthProvider.overrideWith(StartupFailureController.new),
      ],
      child: const ShuimuliApp(),
    ),
  );
  await tester.pumpAndSettle();
  return ProviderScope.containerOf(
    tester.element(find.byType(ShuimuliApp)),
    listen: false,
  );
}

Future<void> submitLogin(
  WidgetTester tester, {
  bool rememberCredentials = false,
}) async {
  await tester.enterText(
    find.byType(TextFormField).first,
    'fixture-default-recovery',
  );
  await tester.enterText(find.byType(TextFormField).last, 'synthetic-password');
  await tester.pumpAndSettle();
  if (rememberCredentials) {
    await tester.ensureVisible(find.text('在此设备保存统一身份凭据'));
    await tester.tap(find.text('在此设备保存统一身份凭据'));
    await tester.pumpAndSettle();
  }
  await tester.ensureVisible(find.byType(FButton));
  await tester.tap(find.byType(FButton));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('login defaults keep credential persistence opt-in', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: ShuimuliTheme.light(),
        home: FTheme(
          data: FTheme.neutral.light.desktop,
          platform: .macOS,
          child: LoginPage(onSubmit: (_, _, _, _, _, _) async {}),
        ),
      ),
    );
    expect(find.textContaining('允许自动续接'), findsNothing);
    expect(find.text('在此设备保存统一身份凭据'), findsOneWidget);
    expect(find.textContaining('密码以明文保存在 App 私有目录'), findsOneWidget);
    expect(find.byType(CheckboxListTile), findsNWidgets(2));
    expect(find.text('信任此设备'), findsOneWidget);
  });

  testWidgets('login does not save credentials unless the user opts in', (
    tester,
  ) async {
    final gateway = DefaultRecoveryGateway();
    await mountApp(tester, gateway);
    await submitLogin(tester);
    expect(gateway.recoveryRequests, [false]);
    expect(gateway.trustRequests, [false]);
    expect(gateway.loginCalls, 1);
    expect(gateway.codeSends, 0);
    expect(find.byType(SecondFactorPage), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('login opt-in remains available after startup error', (
    tester,
  ) async {
    final gateway = DefaultRecoveryGateway();
    await mountApp(tester, gateway, startupFailure: true);
    expect(find.byType(LoginPage), findsOneWidget);
    await submitLogin(tester, rememberCredentials: true);
    expect(gateway.recoveryRequests, [true]);
    expect(gateway.codeSends, 0);
    expect(find.byType(SecondFactorPage), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'expired session login can explicitly opt into credential persistence',
    (tester) async {
      final gateway = DefaultRecoveryGateway()
        ..phase = 'expired'
        ..username = 'fixture-legacy-account';
      final container = await mountApp(tester, gateway);
      container.read(campusAuthProvider.notifier).requestLogin();
      await tester.pumpAndSettle();
      expect(find.byType(LoginPage), findsOneWidget);
      await submitLogin(tester, rememberCredentials: true);
      expect(gateway.recoveryRequests, [true]);
      expect(gateway.codeSends, 0);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'experience login defaults logout stays signed out until the user submits again',
    (tester) async {
      final gateway = DefaultRecoveryGateway();
      final container = await mountApp(tester, gateway);
      await submitLogin(tester);
      await container.read(campusAuthProvider.notifier).logout();
      await tester.pumpAndSettle();
      await tester.pump(const Duration(seconds: 2));
      expect(gateway.logoutCalls, 1);
      expect(gateway.loginCalls, 1);
      expect(gateway.recoveryEnabled, isFalse);
      expect(find.byType(LoginPage), findsOneWidget);
      await submitLogin(tester);
      expect(gateway.recoveryRequests, [false, false]);
      expect(gateway.loginCalls, 2);
      expect(gateway.codeSends, 0);
      await tester.pumpWidget(const SizedBox());
    },
  );

  test(
    'experience login defaults both native warning versions ask for login not a retired checkbox',
    () {
      for (final message in ['自动续接凭证未保留，请重新登录', '自动续接凭证未保留，请重新登录并重新选择自动续接']) {
        expect(runtimeErrorMessage(StateError(message)), '自动续接凭证未保留，请重新登录');
      }
    },
  );
}
