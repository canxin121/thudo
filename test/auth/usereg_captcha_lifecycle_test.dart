import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:thudo/data/campus_runtime.dart';
import 'package:thudo/features/auth/usereg_login_page.dart';
import 'package:thudo/features/services/widgets/service_feature_frame.dart';

UseregCaptcha _image() => UseregCaptcha(
  contentType: 'image/png',
  bytes: base64Decode(
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR4nGNIM575HwAEZwIymUV1gwAAAABJRU5ErkJggg==',
  ),
);

const _status = CampusRuntimeStatus(
  state: 'authenticated',
  username: 'fixture-primary',
  secondFactorMethods: [],
  overviewAvailable: true,
  automaticRecoveryEnabled: false,
);

class CaptchaGateway
    implements UseregRuntimeGateway, UseregLoginLifecycleRuntimeGateway {
  int starts = 0, refreshes = 0, submits = 0, cancels = 0;
  UseregLoginPhase phase = UseregLoginPhase.restartRequired;
  UseregCaptcha image = _image();
  Object? refreshError, submitError;
  UseregLoginPhase errorPhase = UseregLoginPhase.refreshRequired;
  Completer<UseregCaptcha>? pendingImage;
  Completer<CampusRuntimeStatus>? pendingSubmit;
  Completer<void>? pendingCancel;

  @override
  Future<UseregCaptcha> startUseregLogin({
    required String username,
    required String password,
  }) async {
    expect(username, 'fixture-network');
    expect(password, 'fixture-password');
    starts++;
    phase = UseregLoginPhase.captchaReady;
    return pendingImage == null ? image : await pendingImage!.future;
  }

  @override
  Future<UseregCaptcha> refreshUseregCaptcha() async {
    refreshes++;
    if (refreshError case final error?) {
      phase = UseregLoginPhase.restartRequired;
      throw error;
    }
    phase = UseregLoginPhase.captchaReady;
    return pendingImage == null ? image : await pendingImage!.future;
  }

  @override
  Future<CampusRuntimeStatus> completeUseregLogin({
    required String verifyCode,
    String? smsCode,
  }) async {
    if (verifyCode != '1234') {
      throw StateError('Unexpected verifyCode: $verifyCode');
    }
    if (smsCode != null) {
      throw StateError('Unexpected smsCode: $smsCode');
    }
    submits++;
    if (submitError case final error?) {
      phase = errorPhase;
      throw error;
    }
    return pendingSubmit == null ? _status : await pendingSubmit!.future;
  }

  @override
  Future<UseregLoginPhase> useregLoginPhase() async => phase;

  @override
  Future<void> cancelUseregLogin() async {
    cancels++;
    if (pendingCancel != null) await pendingCancel!.future;
    phase = UseregLoginPhase.restartRequired;
  }
}

Future<void> _mount(
  WidgetTester tester,
  CaptchaGateway gateway, {
  bool routed = false,
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(1000, 900);
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    MaterialApp(
      home: Builder(
        builder: (context) => Scaffold(
          body: TextButton(
            onPressed: () =>
                (routed ? showServicePage<void> : showDialog<void>)(
                  context: context,
                  builder: (_) => UseregLoginPage(
                    runtime: Future.value(gateway),
                    initialUsername: 'fixture-network',
                    onSessionChanged: () {},
                  ),
                ),
            child: const Text('open'),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
}

Future<void> _start(WidgetTester tester) async {
  await tester.enterText(find.byType(TextField).at(1), 'fixture-password');
  await _imageAction(tester, '获取验证码');
}

Future<void> _imageAction(WidgetTester tester, String label) async {
  // ImageCodec runs on an engine thread, outside the widget test fake clock.
  final dynamic action = tester
      .widget<FButton>(find.widgetWithText(FButton, label))
      .onPress;
  await tester.runAsync(() async {
    await action();
  });
  await tester.pumpAndSettle();
}

bool _canSubmit(WidgetTester tester) =>
    tester.widget<FButton>(find.byType(FButton).last).onPress != null;

void main() {
  test(
    'captcha route ownership prevents overlapping forms and releases after cancellation or failure',
    () async {
      final guard = UseregLoginRouteGuard();
      final closed = Completer<void>();
      var opens = 0;
      final first = guard.open(() {
        opens++;
        return closed.future;
      });
      await guard.open(() async {
        opens++;
      });
      expect(opens, 1);
      closed.complete();
      await first;
      await expectLater(
        guard.open(() async {
          opens++;
          throw StateError('fixture-route-failure');
        }),
        throwsStateError,
      );
      await guard.open(() async {
        opens++;
      });
      expect(opens, 3);
    },
  );

  testWidgets(
    'captcha routed page renders at mobile width and explicitly restarts a displayed challenge',
    (tester) async {
      final gateway = CaptchaGateway();
      await _mount(tester, gateway, routed: true);
      tester.view.physicalSize = const Size(390, 844);
      await tester.pumpAndSettle();
      await _start(tester);
      expect(find.byType(Image), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.enterText(find.byType(TextField).last, '1234');
      // Credentials remain directly editable without a separate reset button.
      expect(
        tester.widget<TextField>(find.byType(TextField).at(1)).enabled,
        isTrue,
      );
      await _imageAction(tester, '刷新验证码');
      expect(find.byType(Image), findsOneWidget);
      expect(
        tester.widget<TextField>(find.byType(TextField).last).controller!.text,
        isEmpty,
      );
      expect(gateway.starts, 1);
      expect(gateway.refreshes, 1);
      await tester.tap(find.text('取消'));
      await tester.pumpAndSettle();
      expect(find.byType(UseregLoginPage), findsNothing);
      expect(gateway.cancels, 1);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'captcha UI starts explicitly clears password and completes only on explicit submit',
    (tester) async {
      final gateway = CaptchaGateway();
      await _mount(tester, gateway);
      expect(gateway.starts, 0);
      expect(_canSubmit(tester), isFalse);
      await _start(tester);
      expect(find.byType(Image), findsOneWidget);
      final password = tester.widget<TextField>(find.byType(TextField).at(1));
      expect(password.controller!.text, 'fixture-password');
      expect(password.enabled, isTrue);
      expect(gateway.starts, 1);
      await tester.enterText(find.byType(TextField).last, '1234');
      await tester.pump();
      expect(gateway.submits, 0);
      await tester.tap(find.text('登录'));
      await tester.pumpAndSettle();
      expect(gateway.submits, 1);
      expect(gateway.cancels, 0);
      expect(find.byType(UseregLoginPage), findsNothing);
    },
  );

  testWidgets(
    'captcha UI refresh discards old code and image before awaiting a new image',
    (tester) async {
      final gateway = CaptchaGateway();
      await _mount(tester, gateway);
      await _start(tester);
      await tester.enterText(find.byType(TextField).last, '1234');
      gateway.pendingImage = Completer();
      final dynamic refresh = tester
          .widget<FButton>(find.widgetWithText(FButton, '刷新验证码'))
          .onPress;
      late Future<void> refreshed;
      await tester.runAsync(() async {
        refreshed = refresh() as Future<void>;
      });
      await tester.pump();
      expect(find.byType(Image), findsNothing);
      expect(
        tester.widget<TextField>(find.byType(TextField).last).controller!.text,
        isEmpty,
      );
      expect(_canSubmit(tester), isFalse);
      await tester.runAsync(() async {
        gateway.pendingImage!.complete(_image());
        await refreshed;
      });
      await tester.pumpAndSettle();
      expect(find.byType(Image), findsOneWidget);
      expect(gateway.refreshes, 1);
      expect(gateway.starts, 1);
      expect(gateway.submits, 0);
    },
  );

  testWidgets(
    'captcha UI rejected code requires explicit refresh without automatic login or resend',
    (tester) async {
      final gateway = CaptchaGateway()
        ..submitError = StateError('网络自助验证码错误，请刷新后重试');
      await _mount(tester, gateway);
      await _start(tester);
      await tester.enterText(find.byType(TextField).last, '1234');
      await tester.tap(find.text('登录'));
      await tester.pumpAndSettle();
      expect(find.text('网络自助验证码错误，请刷新后重试'), findsOneWidget);
      expect(find.byType(Image), findsNothing);
      expect(_canSubmit(tester), isFalse);
      expect(gateway.refreshes, 0);
      await _imageAction(tester, '刷新验证码');
      expect(find.byType(Image), findsOneWidget);
      expect(gateway.starts, 1);
      expect(gateway.submits, 1);
      expect(gateway.refreshes, 1);
    },
  );

  testWidgets(
    'captcha UI expired backend page unlocks credentials and cannot loop on refresh',
    (tester) async {
      final gateway = CaptchaGateway()
        ..submitError = StateError('网络自助登录页面已过期，请重新输入账号密码获取验证码')
        ..errorPhase = UseregLoginPhase.restartRequired;
      await _mount(tester, gateway);
      await _start(tester);
      await tester.enterText(find.byType(TextField).last, '1234');
      await tester.tap(find.text('登录'));
      await tester.pumpAndSettle();
      expect(find.text('获取验证码'), findsOneWidget);
      expect(find.text('刷新验证码'), findsNothing);
      expect(
        tester.widget<TextField>(find.byType(TextField).at(1)).enabled,
        isTrue,
      );
      await tester.enterText(find.byType(TextField).first, '');
      await tester.tap(find.text('获取验证码'));
      await tester.pumpAndSettle();
      expect(find.text('请输入网络自助账号'), findsOneWidget);
      expect(gateway.starts, 1);
      expect(gateway.refreshes, 0);
    },
  );

  testWidgets(
    'captcha UI failed refresh removes usable image and requires new credentials',
    (tester) async {
      final gateway = CaptchaGateway()
        ..refreshError = StateError('网络自助验证码响应格式异常');
      await _mount(tester, gateway);
      await _start(tester);
      await tester.tap(find.text('刷新验证码'));
      await tester.pumpAndSettle();
      expect(find.byType(Image), findsNothing);
      expect(_canSubmit(tester), isFalse);
      expect(find.text('获取验证码'), findsOneWidget);
      expect(gateway.refreshes, 1);
      expect(gateway.submits, 0);
    },
  );

  testWidgets(
    'captcha UI unreadable image remains an explicit error with submit disabled',
    (tester) async {
      final gateway = CaptchaGateway()
        ..image = UseregCaptcha(
          contentType: 'image/png',
          bytes: Uint8List.fromList([1, 2, 3]),
        );
      await _mount(tester, gateway);
      await _start(tester);
      expect(find.text('网络自助验证码暂时无法显示，请稍后重试'), findsOneWidget);
      expect(find.byType(Image), findsNothing);
      expect(_canSubmit(tester), isFalse);
      expect(gateway.submits, 0);
    },
  );

  testWidgets(
    'captcha UI explicit cancel waits for backend cleanup without revoking primary login',
    (tester) async {
      final gateway = CaptchaGateway();
      await _mount(tester, gateway);
      await _start(tester);
      gateway.pendingCancel = Completer();
      await tester.tap(find.text('取消'));
      await tester.pump();
      expect(gateway.cancels, 1);
      expect(find.byType(UseregLoginPage), findsOneWidget);
      gateway.pendingCancel!.complete();
      await tester.pumpAndSettle();
      expect(find.byType(UseregLoginPage), findsNothing);
      expect(gateway.cancels, 1);
      expect(gateway.submits, 0);
    },
  );

  testWidgets(
    'captcha UI route teardown ignores late image and queues pending cleanup',
    (tester) async {
      final gateway = CaptchaGateway()..pendingImage = Completer();
      await _mount(tester, gateway);
      await tester.enterText(find.byType(TextField).at(1), 'fixture-password');
      await tester.tap(find.text('获取验证码'));
      await tester.pump();
      expect(gateway.starts, 1);
      await tester.pumpWidget(const SizedBox());
      gateway.pendingImage!.complete(_image());
      await tester.pumpAndSettle();
      expect(gateway.cancels, 1);
      expect(gateway.submits, 0);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'captcha UI stale submit callback cannot enqueue duplicate validation',
    (tester) async {
      final gateway = CaptchaGateway()..pendingSubmit = Completer();
      await _mount(tester, gateway);
      await _start(tester);
      await tester.enterText(find.byType(TextField).last, '1234');
      await tester.pump();
      final submit = tester
          .widget<FButton>(find.widgetWithText(FButton, '登录'))
          .onPress!;
      submit();
      submit();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      expect(gateway.submits, 1);
      expect(_canSubmit(tester), isFalse);
      gateway.pendingSubmit!.complete(_status);
      await tester.pumpAndSettle();
      expect(find.byType(UseregLoginPage), findsNothing);
    },
  );
}
