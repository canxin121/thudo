import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:thudo/core/core.dart';
import 'package:thudo/features/auth/service_second_factor_dialog.dart';
import 'package:thudo/state/thukit_client_provider.dart';
import 'package:thukit/auth.dart';

class _FakeIdentityAuthClient implements IdentityAuthClient {
  _FakeIdentityAuthClient(this._owner);

  final _FakeThuKitClient _owner;

  @override
  Future<AuthStatus> sendServiceSecondFactorCode(
    SecondFactorMethod method,
  ) async {
    _owner.sentMethods.add(method);
    if (_owner.sendCompleter != null) {
      await _owner.sendCompleter!.future;
    }
    if (_owner.sendError != null) {
      throw _owner.sendError!;
    }
    return _owner.completeStatus;
  }

  @override
  Future<IdentityLoginResult?> interaction() async {
    return _owner.interactionResult;
  }

  @override
  Future<bool> cancelServiceSecondFactor() async {
    _owner.cancelCalls += 1;
    return true;
  }

  @override
  Future<AuthStatus> completeServiceSecondFactor({
    SecondFactorMethod method = SecondFactorMethod.wechat,
    required String verificationCode,
  }) async {
    _owner.submittedCalls.add((method: method, code: verificationCode));
    if (_owner.submitError != null) {
      throw _owner.submitError!;
    }
    return _owner.completeStatus;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeAuthClient implements AuthClient {
  _FakeAuthClient(_FakeThuKitClient owner)
    : identity = _FakeIdentityAuthClient(owner);

  @override
  final IdentityAuthClient identity;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeThuKitClient implements ThuKitClient {
  _FakeThuKitClient({
    this.sendError,
    this.interactionResult,
    AuthStatus? completeStatus,
  }) : completeStatus = completeStatus ?? _authStatus(AccountState.authenticated) {
    auth = _FakeAuthClient(this);
  }

  @override
  late final AuthClient auth;

  int cancelCalls = 0;
  final List<SecondFactorMethod> sentMethods = <SecondFactorMethod>[];
  final List<({SecondFactorMethod method, String code})> submittedCalls =
      <({SecondFactorMethod method, String code})>[];

  Completer<void>? sendCompleter;
  Object? sendError;
  IdentityLoginResult? interactionResult;
  Object? submitError;
  AuthStatus completeStatus;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

AuthStatus _authStatus(AccountState state) => AuthStatus(
  identity: AccountStatus(state, username: '2024000001'),
  selfService: const AccountStatus(AccountState.signedOut),
);

Future<Future<bool?> Function()> _mountLauncher(
  WidgetTester tester, {
  _FakeThuKitClient? providerClient,
  Object? providerError,
  Object? gateway,
  String serviceTitle = '教务系统',
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(1000, 1000);
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  late Future<bool?> Function() openDialog;

  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        thuKitClientProvider.overrideWith((ref) async {
          if (providerError != null) {
            throw providerError;
          }
          if (providerClient != null) {
            return providerClient;
          }
          throw StateError('no client');
        }),
      ],
      child: MaterialApp(
        theme: ThudoTheme.light(),
        home: FTheme(
          data: FTheme.neutral.light.desktop,
          platform: FPlatformVariant.macOS,
          child: Scaffold(
            body: Consumer(
              builder: (context, ref, _) {
                openDialog = () => showServiceSecondFactorDialog(
                  context,
                  ref,
                  serviceTitle: serviceTitle,
                  gateway: gateway,
                );
                return const SizedBox.shrink();
              },
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pump();
  return openDialog;
}

void main() {
  testWidgets(
    'renders methods, toggles TOTP mode, and cancels cleanly with false',
    (tester) async {
      final client = _FakeThuKitClient();
      final openDialog = await _mountLauncher(tester, providerClient: client);

      final resultFuture = openDialog();
      await tester.pumpAndSettle();

      expect(find.text('教务系统 · 二次验证'), findsOneWidget);
      expect(find.text('短信验证码'), findsOneWidget);
      expect(find.text('动态码'), findsOneWidget);
      expect(find.text('微信验证'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('service-second-factor-send-button')),
        findsOneWidget,
      );
      expect(find.text('请输入收到的验证码'), findsOneWidget);

      // Switching to TOTP hides the send button and updates input hint.
      await tester.tap(find.text('动态码'));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('service-second-factor-send-button')),
        findsNothing,
      );
      expect(find.text('请输入验证器 App 中的动态码'), findsOneWidget);

      // Switching to WeChat restores the send button.
      await tester.tap(find.text('微信验证'));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('service-second-factor-send-button')),
        findsOneWidget,
      );

      await tester.tap(find.text('取消'));
      await tester.pumpAndSettle();

      expect(await resultFuture, isFalse);
      expect(client.cancelCalls, 1);
    },
  );

  testWidgets(
    'sends 2FA code via thuKitClientProvider, refreshes masked phone/methods, and starts cooldown',
    (tester) async {
      final client = _FakeThuKitClient(
        interactionResult: IdentityLoginResult(
          status: _authStatus(AccountState.needsInteraction),
          requiresInteraction: true,
          methods: const [SecondFactorMethod.sms, SecondFactorMethod.totp],
          maskedPhone: '138****5678',
        ),
      );
      final openDialog = await _mountLauncher(tester, providerClient: client);

      final resultFuture = openDialog();
      await tester.pumpAndSettle();

      await tester.tap(
        find.byKey(const ValueKey('service-second-factor-send-button')),
      );
      await tester.pump();
      await tester.pump();

      expect(client.sentMethods, [SecondFactorMethod.sms]);
      expect(find.text('绑定手机号：138****5678'), findsOneWidget);
      expect(find.text('验证码已发送（138****5678），请查收并输入'), findsOneWidget);
      expect(find.text('重新发送 (60s)'), findsOneWidget);
      // WeChat pill was removed by refreshed interaction methods.
      expect(find.text('微信验证'), findsNothing);

      // Advancing 2 seconds decrements cooldown timer.
      await tester.pump(const Duration(seconds: 2));
      expect(find.text('重新发送 (58s)'), findsOneWidget);

      // Switching method cancels cooldown and clears status banner.
      await tester.tap(find.text('动态码'));
      await tester.pump();
      expect(find.text('验证码已发送（138****5678），请查收并输入'), findsNothing);

      await tester.tap(find.text('短信验证码'));
      await tester.pump();
      expect(find.text('发送验证码'), findsOneWidget);

      await tester.tap(find.text('取消'));
      await tester.pumpAndSettle();
      expect(await resultFuture, isFalse);
    },
  );

  testWidgets(
    'validates empty code, handles failed status, and submits valid code returning true',
    (tester) async {
      final client = _FakeThuKitClient(
        completeStatus: _authStatus(AccountState.needsInteraction),
      );
      final openDialog = await _mountLauncher(tester, providerClient: client);

      final resultFuture = openDialog();
      await tester.pumpAndSettle();

      // Submitting empty code shows validation error without calling client.
      await tester.tap(find.text('提交验证'));
      await tester.pump();
      expect(find.text('请输入验证码'), findsOneWidget);
      expect(client.submittedCalls, isEmpty);

      // Entering a code when backend still requires interaction shows error.
      await tester.enterText(find.byType(EditableText), ' 654321 ');
      await tester.tap(find.text('提交验证'));
      await tester.pump();
      await tester.pump();

      expect(client.submittedCalls, [
        (method: SecondFactorMethod.sms, code: '654321'),
      ]);
      expect(find.text('二次验证未通过，请检查验证码后重试'), findsOneWidget);

      // Switch to TOTP and return authenticated status -> closes with true.
      client.completeStatus = _authStatus(AccountState.authenticated);
      await tester.tap(find.text('动态码'));
      await tester.pump();
      await tester.enterText(find.byType(EditableText), '112233');
      await tester.tap(find.text('提交验证'));
      await tester.pumpAndSettle();

      expect(client.submittedCalls.last, (
        method: SecondFactorMethod.totp,
        code: '112233',
      ));
      expect(await resultFuture, isTrue);
    },
  );

  testWidgets(
    'localizes timeout, network, Chinese, and generic English errors',
    (tester) async {
      // 1. Timeout error on send
      final client = _FakeThuKitClient(
        sendError: TimeoutException('request timed out'),
      );
      final openDialog = await _mountLauncher(tester, providerClient: client);
      final future1 = openDialog();
      await tester.pumpAndSettle();

      await tester.tap(
        find.byKey(const ValueKey('service-second-factor-send-button')),
      );
      await tester.pump();
      await tester.pump();
      expect(find.text('验证请求超时，请检查网络后重试'), findsOneWidget);

      // 2. Network error on submit
      client.submitError = Exception('SocketException: Connection refused');
      await tester.enterText(find.byType(EditableText), '999999');
      await tester.tap(find.text('提交验证'));
      await tester.pump();
      await tester.pump();
      expect(find.text('网络连接异常，请检查网络设置后重试'), findsOneWidget);

      // 3. Chinese error message preserved on submit
      client.submitError = Exception('验证码错误');
      await tester.tap(find.text('提交验证'));
      await tester.pump();
      await tester.pump();
      expect(find.text('验证码错误，请重试'), findsOneWidget);

      // 4. Generic English error uses fallback
      client.submitError = Exception('unexpected 500 internal error');
      await tester.tap(find.text('提交验证'));
      await tester.pump();
      await tester.pump();
      expect(find.text('提交验证失败，请检查网络或验证码后重试'), findsOneWidget);

      await tester.tap(find.text('取消'));
      await tester.pumpAndSettle();
      expect(await future1, isFalse);
    },
  );

  testWidgets(
    'displays unsupported runtime error when client cannot be resolved and supports explicit gateway',
    (tester) async {
      // Unavailable client via provider
      final openUnavailable = await _mountLauncher(
        tester,
        providerError: StateError('client unavailable'),
      );
      final futureUnavailable = openUnavailable();
      await tester.pumpAndSettle();

      await tester.tap(
        find.byKey(const ValueKey('service-second-factor-send-button')),
      );
      await tester.pump();
      await tester.pump();
      expect(find.text('当前运行时不支持分服务二次验证'), findsOneWidget);

      await tester.tap(find.text('取消'));
      await tester.pumpAndSettle();
      expect(await futureUnavailable, isFalse);

      // Explicit gateway bypasses provider failure
      final directClient = _FakeThuKitClient();
      final openDirect = await _mountLauncher(
        tester,
        providerError: StateError('should not be read'),
        gateway: directClient,
        serviceTitle: '综合信息门户',
      );
      final futureDirect = openDirect();
      await tester.pumpAndSettle();

      expect(find.text('综合信息门户 · 二次验证'), findsOneWidget);
      await tester.enterText(find.byType(EditableText), '888888');
      await tester.tap(find.text('提交验证'));
      await tester.pumpAndSettle();

      expect(directClient.submittedCalls, [
        (method: SecondFactorMethod.sms, code: '888888'),
      ]);
      expect(await futureDirect, isTrue);
    },
  );

  testWidgets(
    'treats non-authenticated states such as unknown or restoredUnverified as verification failure',
    (tester) async {
      final client = _FakeThuKitClient(
        completeStatus: _authStatus(AccountState.unknown),
      );
      final openDialog = await _mountLauncher(tester, providerClient: client);
      final resultFuture = openDialog();
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(EditableText), '123456');
      await tester.tap(find.text('提交验证'));
      await tester.pump();
      await tester.pump();

      expect(find.text('二次验证未通过，请检查验证码后重试'), findsOneWidget);

      client.completeStatus = _authStatus(AccountState.restoredUnverified);
      await tester.tap(find.text('提交验证'));
      await tester.pump();
      await tester.pump();

      expect(find.text('二次验证未通过，请检查验证码后重试'), findsOneWidget);

      await tester.tap(find.text('取消'));
      await tester.pumpAndSettle();
      expect(await resultFuture, isFalse);
    },
  );
}
