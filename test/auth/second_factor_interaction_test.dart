import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:forui/forui.dart';
import 'package:thudo/core/core.dart';
import 'package:thudo/features/auth/second_factor_page.dart';
import 'package:thudo/state/campus_auth_controller.dart';

Future<void> _mount(
  WidgetTester tester, {
  List<String> methods = const ['wechat', 'mobile', 'totp'],
  bool busy = false,
  required Future<void> Function(String) onSend,
  required Future<void> Function(String, String) onComplete,
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(1000, 1000);
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    MaterialApp(
      theme: ThudoTheme.light(),
      home: FTheme(
        data: FTheme.neutral.light.desktop,
        platform: .macOS,
        child: SecondFactorPage(
          state: CampusAuthState(
            phase: CampusAuthPhase.requiresSecondFactor,
            username: 'fixture-primary',
            secondFactorMethods: methods,
            isBusy: busy,
          ),
          onSendCode: onSend,
          onComplete: onComplete,
          onLogout: () {},
        ),
      ),
    ),
  );
  await tester.pump();
}

FButton _button(WidgetTester tester, String label) => tester.widget<FButton>(
  find.ancestor(of: find.text(label), matching: find.byType(FButton)),
);

void main() {
  testWidgets(
    'second factor immediately serializes repeated send and submit callbacks',
    (tester) async {
      var sends = 0, submits = 0;
      final sent = Completer<void>();
      final verified = Completer<void>();
      await _mount(
        tester,
        onSend: (_) {
          sends++;
          return sent.future;
        },
        onComplete: (_, _) {
          submits++;
          return verified.future;
        },
      );
      await tester.enterText(find.descendant(of: find.byType(ThudoTextField), matching: find.byType(TextField)), '123456');
      final send = _button(tester, '发送验证码').onPress!;
      final submit = _button(tester, '完成验证').onPress!;
      send();
      send();
      submit();
      await tester.pump();
      expect(sends, 1);
      expect(submits, 0);
      expect(
        tester.widget<TextField>(find.descendant(of: find.byType(ThudoTextField), matching: find.byType(TextField))).controller!.text,
        isEmpty,
      );
      sent.complete();
      await tester.pumpAndSettle();
      await tester.enterText(find.descendant(of: find.byType(ThudoTextField), matching: find.byType(TextField)), '123456');
      final complete = _button(tester, '完成验证').onPress!;
      complete();
      complete();
      send();
      await tester.pump();
      expect(submits, 1);
      expect(sends, 1);
      verified.complete();
      await tester.pumpAndSettle();
      expect(
        tester.widget<TextField>(find.descendant(of: find.byType(ThudoTextField), matching: find.byType(TextField))).controller!.text,
        isEmpty,
      );
    },
  );

  testWidgets(
    'second factor switching method discards prior code without automatically sending',
    (tester) async {
      var sends = 0, submits = 0;
      await _mount(
        tester,
        onSend: (_) async {
          sends++;
        },
        onComplete: (_, _) async {
          submits++;
        },
      );
      await tester.enterText(find.descendant(of: find.byType(ThudoTextField), matching: find.byType(TextField)), '123456');
      await tester.tap(find.byType(ThudoSelect<String>));
      await tester.pumpAndSettle();
      await tester.tap(find.text('短信验证码').last);
      await tester.pumpAndSettle();
      expect(
        tester.widget<TextField>(find.descendant(of: find.byType(ThudoTextField), matching: find.byType(TextField))).controller!.text,
        isEmpty,
      );
      await tester.tap(find.text('完成验证'));
      await tester.pumpAndSettle();
      expect(find.text('请输入验证码'), findsOneWidget);
      expect(sends, 0);
      expect(submits, 0);
    },
  );

  testWidgets(
    'second factor TOTP never exposes or invokes send and clears a consumed code',
    (tester) async {
      var sends = 0, submits = 0;
      await _mount(
        tester,
        methods: ['totp'],
        onSend: (_) async {
          sends++;
        },
        onComplete: (method, code) async {
          expect(method, 'totp');
          expect(code, '123456');
          submits++;
        },
      );
      expect(find.text('发送验证码'), findsNothing);
      await tester.enterText(find.descendant(of: find.byType(ThudoTextField), matching: find.byType(TextField)), '123456');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      expect(submits, 1);
      expect(sends, 0);
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      expect(submits, 1);
    },
  );

  testWidgets(
    'second factor upstream busy state blocks keyboard submission as well as buttons',
    (tester) async {
      var calls = 0;
      await _mount(
        tester,
        busy: true,
        onSend: (_) async {
          calls++;
        },
        onComplete: (_, _) async {
          calls++;
        },
      );
      final input = tester.widget<TextField>(find.descendant(of: find.byType(ThudoTextField), matching: find.byType(TextField)));
      input.controller!.text = '123456';
      input.onSubmitted!('123456');
      await tester.pump();
      expect(input.enabled, isFalse);
      expect(_button(tester, '发送验证码').onPress, isNull);
      expect(calls, 0);
    },
  );
}
