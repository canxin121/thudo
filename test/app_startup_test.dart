import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shuimuli/app.dart';
import 'package:shuimuli/data/campus_native_bridge.dart';
import 'package:shuimuli/data/campus_runtime.dart';
import 'package:shuimuli/features/auth/login_page.dart';
import 'package:shuimuli/features/services/laundry_page.dart';
import 'package:shuimuli/state/campus_auth_controller.dart';

class _SignedOutRuntime implements CampusRuntimeGateway {
  @override
  Future<CampusRuntimeStatus> status() async => const CampusRuntimeStatus(
    state: 'signed_out',
    username: null,
    secondFactorMethods: [],
    maskedPhone: null,
    overviewAvailable: false,
    automaticRecoveryEnabled: false,
    error: null,
  );

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  testWidgets('login entries stay visible when campus connection fails', (
    tester,
  ) async {
    var attempts = 0;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          campusRuntimeProvider.overrideWith((ref) async {
            attempts++;
            throw const CampusNativeBridgeException('synthetic unavailable');
          }),
        ],
        child: const ShuimuliApp(),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('登录校园账号'), findsOneWidget);
    expect(find.text('登录网络自助'), findsOneWidget);
    expect(find.text('管理登录账号'), findsNothing);
    expect(find.byType(AppBar), findsNothing);
    expect(attempts, 1);
    expect(find.byType(LoginPage), findsOneWidget);
    expect(find.text('重试连接'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('app paints the login form before native services are ready', (
    tester,
  ) async {
    final pending = Completer<CampusRuntimeGateway>();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          campusRuntimeProvider.overrideWith((ref) => pending.future),
        ],
        child: const ShuimuliApp(),
      ),
    );
    expect(find.byType(LoginPage), findsOneWidget);
    expect(find.text('登录校园服务'), findsOneWidget);
    expect(find.text('正在连接校园服务…'), findsOneWidget);
    expect(find.text('启动未完成，请重试'), findsNothing);
    expect(find.byKey(const ValueKey('login-network-entry')), findsOneWidget);
    await tester.enterText(find.byType(TextFormField).first, '2026000000');
    await tester.enterText(
      find.byType(TextFormField).last,
      'synthetic-test-only',
    );
    // Enter must not submit while the service connection is still pending.
    await tester.testTextInput.receiveAction(TextInputAction.done);
    pending.complete(_SignedOutRuntime());
    await tester.pumpAndSettle();
    expect(find.text('正在连接校园服务…'), findsNothing);
    expect(find.byType(LoginPage), findsOneWidget);
    expect(
      tester
          .widget<TextFormField>(find.byType(TextFormField).first)
          .controller!
          .text,
      '2026000000',
    );
    expect(
      tester
          .widget<TextFormField>(find.byType(TextFormField).last)
          .controller!
          .text,
      'synthetic-test-only',
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('native failure stays in login and retry preserves the form', (
    tester,
  ) async {
    var attempts = 0;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          campusRuntimeProvider.overrideWith((ref) async {
            if (++attempts == 1) {
              throw CampusNativeBridgeException(
                StateError('synthetic mismatch'),
              );
            }
            return _SignedOutRuntime();
          }),
        ],
        child: const ShuimuliApp(),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text(CampusNativeBridgeException.message), findsOneWidget);
    expect(find.byType(LoginPage), findsOneWidget);
    expect(find.text('重新启动'), findsNothing);
    expect(attempts, 1);
    await tester.pump(const Duration(seconds: 30));
    expect(attempts, 1);
    await tester.enterText(find.byType(TextFormField).first, '2026000000');
    await tester.enterText(
      find.byType(TextFormField).last,
      'synthetic-test-only',
    );
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(attempts, 1);
    expect(find.text('重试连接'), findsOneWidget);
    await tester.ensureVisible(find.text('重试连接'));
    await tester.tap(find.text('重试连接'));
    await tester.pumpAndSettle();
    expect(attempts, 2);
    expect(find.text(CampusNativeBridgeException.message), findsNothing);
    expect(find.text('正在连接校园服务…'), findsNothing);
    expect(
      tester
          .widget<TextFormField>(find.byType(TextFormField).last)
          .controller!
          .text,
      'synthetic-test-only',
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('login does not expose laundry when campus connection fails', (
    tester,
  ) async {
    var attempts = 0;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          campusRuntimeProvider.overrideWith((ref) async {
            attempts++;
            throw const CampusNativeBridgeException('synthetic unavailable');
          }),
        ],
        child: const ShuimuliApp(),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('login-laundry-entry')), findsNothing);
    expect(find.byType(LaundryPage), findsNothing);
    expect(attempts, 1);
    expect(find.text(CampusNativeBridgeException.message), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
