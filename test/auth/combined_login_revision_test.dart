import 'dart:async';
import 'dart:convert';

import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:thudo/core/widgets/thudo_forui_primitives.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:thudo/app.dart';
import 'package:thudo/data/campus_runtime.dart';
import 'package:thudo/features/auth/usereg_login_page.dart';
import 'package:thudo/features/auth/second_factor_page.dart';
import 'package:thudo/data/residence_preferences.dart';
import 'package:thudo/state/campus_auth_controller.dart';
import 'package:thudo/state/residence_preferences_controller.dart';

import '../functional_pages/functional_pages_test.dart' show FixtureGateway;


class _MemoryResidenceStore implements ResidencePreferencesStore {
  @override
  Future<ResidencePreferences> load(String? account) async =>
      const ResidencePreferences(dormitoryPromptSkipped: true);

  @override
  Future<ResidencePreferences> save(
    String? account,
    ResidencePreferences value,
  ) async => value;
}

class _CombinedLogin extends FixtureGateway
    implements
        LoginContinuationRuntimeGateway,
        UseregRuntimeGateway,
        UseregLoginLifecycleRuntimeGateway {
  _CombinedLogin({this.secondFactor = false}) : super('learn');
  final bool secondFactor;
  String phase = 'signed_out';
  bool? remembers;
  bool networkAuthenticated = false;
  bool rejectCode = false;
  Completer<CampusRuntimeStatus>? deferredLogin;
  UseregLoginPhase networkPhase = UseregLoginPhase.captchaReady;
  final image = UseregCaptcha(
    contentType: 'image/png',
    bytes: base64Decode(
      'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR4nGNIM575HwAEZwIymUV1gwAAAABJRU5ErkJggg==',
    ),
  );

  @override
  Future<CampusRuntimeStatus> status() async => CampusRuntimeStatus(
    state: phase,
    username: 'fixture-user',
    secondFactorMethods: secondFactor ? ['totp'] : [],
    overviewAvailable: phase == 'authenticated',
    automaticRecoveryEnabled: remembers == true,
  );

  @override
  Future<CampusRuntimeStatus> login({
    required String username,
    required String password,
    bool? graduate,
    bool stageSelectionExplicit = false,
    bool trustDevice = false,
    bool rememberCredentials = false,
  }) async {
    hit('login');
    remembers = rememberCredentials;
    phase = secondFactor ? 'requires_second_factor' : 'authenticated';
    if (deferredLogin != null) return deferredLogin!.future;
    return status();
  }

  @override
  Future<CampusRuntimeStatus> completeSecondFactor({
    required String method,
    required String verificationCode,
  }) async {
    hit('factor-complete');
    phase = 'authenticated';
    return status();
  }

  @override
  Future<CampusLoginContinuation?> takeLoginContinuation() async {
    hit('continuation');
    return CampusLoginContinuation(
      useregUsername: 'fixture-network',
      useregCaptcha: image,
    );
  }

  @override
  Future<UseregCaptcha> startUseregLogin({
    required String username,
    required String password,
  }) async {
    hit('network-start');
    return image;
  }

  @override
  Future<UseregCaptcha> refreshUseregCaptcha() async {
    hit('network-refresh');
    return image;
  }

  @override
  Future<CampusRuntimeStatus> completeUseregLogin({
    required String verifyCode,
    String? smsCode,
  }) async {
    hit('network-submit');
    expect(verifyCode, '1234');
    if (rejectCode) {
      networkPhase = UseregLoginPhase.refreshRequired;
      throw StateError('网络自助验证码错误');
    }
    networkAuthenticated = true;
    return status();
  }

  @override
  Future<void> cancelUseregLogin() async {
    hit('network-cancel');
    networkPhase = UseregLoginPhase.restartRequired;
  }

  @override
  Future<UseregLoginPhase> useregLoginPhase() async => networkPhase;
}

Future<ProviderContainer> _mount(
  WidgetTester tester,
  _CombinedLogin gateway,
) async {
  const channel = MethodChannel('widgets_kit/updates');
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMethodCallHandler(channel, (_) async => null);
  addTearDown(
    () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null),
  );
  await tester.binding.setSurfaceSize(const Size(390, 900));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  final container = ProviderContainer(
    overrides: [
      campusRuntimeProvider.overrideWith((ref) async => gateway),
      residencePreferencesStoreProvider.overrideWithValue(_MemoryResidenceStore()),
    ],
  );
  addTearDown(container.dispose);
  await tester.pumpWidget(
    UncontrolledProviderScope(container: container, child: const ThudoApp()),
  );
  await tester.pump(const Duration(milliseconds: 300));
      await tester.pump(const Duration(milliseconds: 300));
  return container;
}

Future<void> _login(WidgetTester tester, ProviderContainer container) async {
  await container
      .read(campusAuthProvider.notifier)
      .login(
        username: 'fixture-user',
        password: 'fixture-password',
        graduate: true,
        // Old callers cannot disable the App's mandatory local persistence.
        rememberCredentials: false,
      );
  await tester.pump();
}

Future<void> _renderImage(WidgetTester tester) async {
  // Decode on the engine's real clock, never dispatching a network request.
  for (var i = 0; i < 30 && find.byType(UseregLoginPage).evaluate().isEmpty; i++) {
    await tester.pump(const Duration(milliseconds: 20));
  }
  for (var i = 0; i < 30 && find.descendant(of: find.byType(UseregLoginPage), matching: find.byType(Image)).evaluate().isEmpty; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 10)),
    );
    await tester.pump();
  }
  await tester.pump(const Duration(milliseconds: 200));
  expect(
    find.descendant(of: find.byType(UseregLoginPage), matching: find.byType(Image)),
    findsOneWidget,
  );
}

void main() {
  test(
    'superseded login cannot consume a later account network challenge',
    () async {
      final gateway = _CombinedLogin()
        ..deferredLogin = Completer<CampusRuntimeStatus>();
      final container = ProviderContainer(
        overrides: [
      campusRuntimeProvider.overrideWith((ref) async => gateway),
      residencePreferencesStoreProvider.overrideWithValue(_MemoryResidenceStore()),
    ],
      );
      addTearDown(container.dispose);
      await container.read(campusAuthProvider.future);
      final controller = container.read(campusAuthProvider.notifier);
      final pending = controller.login(
        username: 'fixture-user',
        password: 'fixture-password',
      );
      await Future<void>.delayed(Duration.zero);
      controller.requestLogin();
      gateway.deferredLogin!.complete(await gateway.status());
      await pending;
      expect(gateway.calls['continuation'], isNull);
      expect(
        container.read(campusAuthProvider).requireValue.phase,
        CampusAuthPhase.signedOut,
      );
    },
  );

  testWidgets(
    'one login saves credentials and presents only the already prepared network captcha',
    (tester) async {
      final gateway = _CombinedLogin();
      final container = await _mount(tester, gateway);
      await _login(tester, container);
      await _renderImage(tester);
      expect(gateway.remembers, isTrue);
      expect(find.byType(UseregLoginPage), findsOneWidget);
      expect(find.text('fixture-network'), findsOneWidget);
      expect(find.widgetWithText(ThudoTextField, '图片验证码'), findsOneWidget);
      await container
          .read(campusAuthProvider.notifier)
          .synchronizeFromRuntime();
      await container.read(campusAuthProvider.notifier).reconcileSession();
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump(const Duration(milliseconds: 300));
      expect(
        container.read(campusAuthProvider).requireValue.needsNetworkLogin,
        isTrue,
      );
      expect(gateway.calls['login'], 1);
      expect(gateway.calls['continuation'], 1);
      expect(gateway.calls['network-start'], isNull);
      expect(gateway.calls['network-refresh'], isNull);
      await tester.enterText(find.widgetWithText(ThudoTextField, '图片验证码'), '1234');
      await tester.tap(find.widgetWithText(FButton, '登录'));
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.byType(UseregLoginPage), findsNothing);
      expect(gateway.calls['network-submit'], 1);
      expect(gateway.calls['network-cancel'], isNull);
      expect(gateway.networkAuthenticated, isTrue);
      expect(
        container.read(campusAuthProvider).requireValue.isAuthenticated,
        isTrue,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'postponing companion verification cancels it once and keeps the campus login',
    (tester) async {
      final gateway = _CombinedLogin();
      final container = await _mount(tester, gateway);
      await _login(tester, container);
      await _renderImage(tester);
      await tester.tap(find.text('稍后登录网络自助'));
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump(const Duration(milliseconds: 300));
      expect(gateway.calls['network-cancel'], 1);
      expect(gateway.calls['network-submit'], isNull);
      expect(gateway.networkAuthenticated, isFalse);
      expect(find.byType(UseregLoginPage), findsNothing);
      expect(
        container.read(campusAuthProvider).requireValue.isAuthenticated,
        isTrue,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'primary second factor precedes the network continuation without a second credential submission',
    (tester) async {
      final gateway = _CombinedLogin(secondFactor: true);
      final container = await _mount(tester, gateway);
      await _login(tester, container);
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.byType(SecondFactorPage), findsOneWidget);
      expect(gateway.calls['continuation'], isNull);
      await container
          .read(campusAuthProvider.notifier)
          .completeSecondFactor(method: 'totp', verificationCode: '123456');
      await tester.pump();
      await _renderImage(tester);
      expect(gateway.calls['login'], 1);
      expect(gateway.calls['factor-complete'], 1);
      expect(gateway.calls['continuation'], 1);
      expect(gateway.calls['network-start'], isNull);
      expect(tester.takeException(), isNull);
      await tester.tap(find.text('稍后登录网络自助'));
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump(const Duration(milliseconds: 300));
    },
  );

  testWidgets(
    'rejected companion code remains on verification and never resubmits or refreshes itself',
    (tester) async {
      final gateway = _CombinedLogin()..rejectCode = true;
      final container = await _mount(tester, gateway);
      await _login(tester, container);
      await _renderImage(tester);
      await tester.enterText(find.widgetWithText(ThudoTextField, '图片验证码'), '1234');
      await tester.tap(find.widgetWithText(FButton, '登录'));
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.byType(UseregLoginPage), findsOneWidget);
      expect(gateway.calls['network-submit'], 1);
      expect(gateway.calls['network-refresh'], isNull);
      expect(gateway.calls['network-start'], isNull);
      expect(gateway.networkAuthenticated, isFalse);
      expect(
        container.read(campusAuthProvider).requireValue.needsNetworkLogin,
        isTrue,
      );
      expect(
        tester.widget<FButton>(find.widgetWithText(FButton, '登录')).onPress,
        isNull,
      );
      expect(tester.takeException(), isNull);
      await tester.tap(find.text('稍后登录网络自助'));
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump(const Duration(milliseconds: 300));
    },
  );
}
