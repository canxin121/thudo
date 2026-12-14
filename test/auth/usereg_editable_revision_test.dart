import 'package:material_ui/material_ui.dart';
import 'package:thudo/core/widgets/thudo_forui_primitives.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:thudo/data/campus_runtime.dart';
import 'package:thudo/features/auth/usereg_login_page.dart';
import 'package:thudo/features/services/widgets/service_feature_frame.dart';
import 'usereg_captcha_lifecycle_test.dart' show CaptchaGateway;

class _Editable extends CaptchaGateway
    implements UseregEditableLoginRuntimeGateway {
  String? updatedPassword;
  String? updatedUsername;
  @override
  Future<void> updateUseregLoginCredentials({
    required String username,
    String? password,
  }) async {
    updatedUsername = username;
    updatedPassword = password;
  }
}

Future<void> _renderImage(WidgetTester tester) async {
  for (var i = 0; i < 100 && find.byType(Image).evaluate().isEmpty; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 10)),
    );
    await tester.pump();
  }
  await tester.pumpAndSettle();
  expect(find.byType(Image), findsOneWidget);
}

void main() {
  testWidgets(
    'lifecycle captcha form keeps password editable and submits changed credentials once',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(600, 800));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final gateway = _Editable();
      await tester.pumpWidget(
        MaterialApp(
          home: ServicePageHost(
            child: UseregLoginPage(
              runtime: Future.value(gateway),
              initialUsername: 'fixture-network',
              onSessionChanged: () {},
              onFinished: (_) {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(ThudoTextField, '网络自助密码'),
        'fixture-password',
      );
      await tester.tap(find.text('获取验证码'));
      await _renderImage(tester);
      final password = tester.widget<ThudoTextField>(
        find.widgetWithText(ThudoTextField, '网络自助密码'),
      );
      expect(password.enabled, isTrue);
      expect(password.controller!.text, 'fixture-password');
      await tester.enterText(
        find.widgetWithText(ThudoTextField, '网络自助密码'),
        'edited-fixture-password',
      );
      await tester.enterText(find.widgetWithText(ThudoTextField, '图片验证码'), '1234');
      await tester.tap(find.text('登录'));
      await tester.pumpAndSettle();
      expect(gateway.updatedPassword, 'edited-fixture-password');
      expect(gateway.submits, 1);
      expect(gateway.starts, 1);
      expect(gateway.refreshes, 0);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'lifecycle prepared network captcha permits correcting username and password',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(600, 800));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final gateway = _Editable();
      await tester.pumpWidget(
        MaterialApp(
          home: ServicePageHost(
            child: UseregLoginPage(
              runtime: Future.value(gateway),
              initialUsername: 'fixture-network',
              initialCaptcha: gateway.image,
              onSessionChanged: () {},
              onFinished: (_) {},
            ),
          ),
        ),
      );
      await _renderImage(tester);
      expect(find.widgetWithText(ThudoTextField, '网络自助账号'), findsOneWidget);
      await tester.enterText(
        find.widgetWithText(ThudoTextField, '网络自助账号'),
        'corrected-network',
      );
      await tester.enterText(
        find.widgetWithText(ThudoTextField, '网络自助密码'),
        'corrected-fixture-password',
      );
      await tester.enterText(find.widgetWithText(ThudoTextField, '图片验证码'), '1234');
      await tester.tap(find.text('登录'));
      await tester.pumpAndSettle();
      expect(gateway.updatedUsername, 'corrected-network');
      expect(gateway.updatedPassword, 'corrected-fixture-password');
      expect(gateway.starts, 0);
      expect(gateway.refreshes, 0);
      expect(gateway.submits, 1);
      expect(tester.takeException(), isNull);
    },
  );
}
