import 'dart:async';

import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:thudo/core/core.dart';
import 'package:thudo/app.dart';
import 'package:thudo/features/auth/login_page.dart';
import 'package:thudo/data/campus_runtime.dart';
import 'package:thudo/features/auth/account_management_panel.dart';
import 'package:thudo/state/campus_auth_controller.dart';

CampusRuntimeStatus identity(String state) => CampusRuntimeStatus(
  state: state,
  username: state == 'signed_out' ? null : 'campus-fixture',
  secondFactorMethods: const [],
  maskedPhone: null,
  overviewAvailable: false,
  automaticRecoveryEnabled: false,
  error: null,
);

class AccountFixture
    implements CampusRuntimeGateway, CampusAccountManagementRuntimeGateway {
  CampusRuntimeStatus campus = identity('authenticated');
  CampusAccountSession network = const CampusAccountSession(
    state: 'authenticated',
    username: 'network-fixture',
    requiresIdentity: false,
  );
  int identityLogouts = 0, networkLogouts = 0, allLogouts = 0;
  bool failNetwork = false, failStatus = false;
  Completer<void>? gate;
  @override
  Future<CampusRuntimeStatus> status() async => campus;
  @override
  Future<CampusAccountSessions> accountSessions() async {
    if (failStatus) throw StateError('fixture status failure');
    return CampusAccountSessions(identity: campus, selfService: network);
  }

  @override
  Future<CampusRuntimeStatus> logoutIdentity() async {
    identityLogouts++;
    campus = identity('signed_out');
    network = CampusAccountSession(
      state: 'expired',
      username: network.username,
      requiresIdentity: true,
    );
    return campus;
  }

  @override
  Future<CampusAccountSessions> logoutUsereg() async {
    networkLogouts++;
    await gate?.future;
    if (failNetwork) throw StateError('fixture failure');
    network = const CampusAccountSession(
      state: 'signed_out',
      username: null,
      requiresIdentity: false,
    );
    return accountSessions();
  }

  @override
  Future<CampusRuntimeStatus> logout() async {
    allLogouts++;
    throw StateError('must use independent logout');
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Widget host(
  AccountFixture runtime, {
  VoidCallback? login,
  Future<void> Function()? networkLogin,
  bool dark = false,
}) => ProviderScope(
  overrides: [campusRuntimeProvider.overrideWith((ref) async => runtime)],
  child: MaterialApp(
    theme: dark ? ThudoTheme.dark() : ThudoTheme.light(),
    home: Scaffold(
      body: SingleChildScrollView(
        child: AccountManagementPanel(
          onIdentityLogin: login ?? () {},
          onSelfServiceLogin: networkLogin ?? () async {},
        ),
      ),
    ),
  ),
);

void main() {
  testWidgets(
    'signed-out network entry stays in campus login when identity is required',
    (tester) async {
      final runtime = AccountFixture()
        ..campus = identity('signed_out')
        ..network = const CampusAccountSession(
          state: 'expired',
          username: 'network-fixture',
          requiresIdentity: true,
        );
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            campusRuntimeProvider.overrideWith((ref) async => runtime),
          ],
          child: const ThudoApp(),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('login-account-management')),
        findsNothing,
      );
      final networkEntry = find.byKey(const ValueKey('login-network-entry'));
      await tester.ensureVisible(networkEntry);
      await tester.tap(networkEntry);
      await tester.pumpAndSettle();
      expect(find.byType(LoginPage), findsOneWidget);
      expect(find.text('请先登录校园账号，再继续网络自助登录。'), findsOneWidget);
      expect(runtime.allLogouts, 0);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'network logout is separate and re-login refreshes real local evidence',
    (tester) async {
      final runtime = AccountFixture();
      var logins = 0;
      await tester.pumpWidget(
        host(
          runtime,
          networkLogin: () async {
            logins++;
            runtime.network = const CampusAccountSession(
              state: 'authenticated',
              username: 'different-network-fixture',
              requiresIdentity: false,
            );
          },
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('campus-fixture'), findsOneWidget);
      expect(find.text('network-fixture'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('self-service-logout')));
      await tester.pumpAndSettle();
      expect(runtime.networkLogouts, 1);
      expect(runtime.identityLogouts, 0);
      expect(runtime.allLogouts, 0);
      expect(
        tester.widget<Text>(find.byKey(const ValueKey('identity-status'))).data,
        '已登录',
      );
      expect(
        tester
            .widget<Text>(find.byKey(const ValueKey('self-service-status')))
            .data,
        '未登录',
      );
      await tester.tap(find.byKey(const ValueKey('self-service-login')));
      await tester.pumpAndSettle();
      expect(logins, 1);
      expect(find.text('different-network-fixture'), findsOneWidget);
      expect(
        tester
            .widget<Text>(find.byKey(const ValueKey('self-service-status')))
            .data,
        '已登录',
      );
    },
  );

  testWidgets(
    'identity logout retains selected network account and explains route dependency',
    (tester) async {
      final runtime = AccountFixture();
      var logins = 0;
      await tester.pumpWidget(host(runtime, login: () => logins++));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('identity-logout')));
      await tester.pumpAndSettle();
      expect(runtime.identityLogouts, 1);
      expect(runtime.networkLogouts, 0);
      expect(runtime.allLogouts, 0);
      expect(find.text('network-fixture'), findsOneWidget);
      expect(
        tester
            .widget<Text>(find.byKey(const ValueKey('self-service-status')))
            .data,
        '登录已失效',
      );
      expect(find.text('先登录校园账号'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('self-service-login')));
      await tester.pumpAndSettle();
      expect(logins, 1);
    },
  );

  testWidgets(
    'failed logout retains account proof and prevents repeated in-flight operations',
    (tester) async {
      final runtime = AccountFixture()
        ..failNetwork = true
        ..gate = Completer<void>();
      await tester.pumpWidget(host(runtime));
      await tester.pumpAndSettle();
      final logout = find.byKey(const ValueKey('self-service-logout'));
      await tester.tap(logout);
      await tester.pump();
      await tester.tap(logout);
      expect(runtime.networkLogouts, 1);
      expect(
        tester
            .widget<FButton>(find.byKey(const ValueKey('identity-login')))
            .onPress,
        isNull,
      );
      runtime.gate!.complete();
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<Text>(find.byKey(const ValueKey('self-service-status')))
            .data,
        '已登录',
      );
      expect(find.text('fixture failure'), findsNothing);
      expect(find.byKey(const ValueKey('self-service-logout')), findsOneWidget);
    },
  );

  testWidgets(
    'status failure stays unknown and narrow dark settings do not overflow',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(320, 760));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final runtime = AccountFixture()..failStatus = true;
      await tester.pumpWidget(host(runtime, dark: true));
      await tester.pumpAndSettle();
      expect(find.text('登录状态暂时无法读取，请重试。'), findsOneWidget);
      expect(find.text('已登录'), findsNothing);
      runtime.failStatus = false;
      await tester.tap(find.text('重试读取状态'));
      await tester.pumpAndSettle();
      expect(find.text('已登录'), findsNWidgets(2));
      expect(tester.takeException(), isNull);
    },
  );
}
