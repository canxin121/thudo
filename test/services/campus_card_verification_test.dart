import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:thudo/features/auth/campus_card_verification.dart';

class _CardVerificationFixture implements CampusCardVerificationGateway {
  int reads = 0, submissions = 0, cancellations = 0;
  bool verified = false, pending = true, reject = false;

  Future<int> read() async {
    reads++;
    if (!verified) throw StateError('campus_card_password_required');
    return 42;
  }

  @override
  Future<bool> campusCardPasswordPending() async => pending;

  @override
  Future<void> cancelCampusCardPassword() async {
    cancellations++;
    pending = false;
  }

  @override
  Future<void> submitCampusCardPassword(String password) async {
    submissions++;
    pending = false;
    if (password != 'fixture-password') {
      throw StateError('unexpected fixture input');
    }
    if (reject) throw StateError('fixture rejection');
    verified = true;
  }
}

Widget _host(_CardVerificationFixture gateway, List<Object> outcomes) =>
    MaterialApp(
      theme: ThemeData.dark(),
      home: Builder(
        builder: (context) => Scaffold(
          body: TextButton(
            onPressed: () async {
              try {
                outcomes.add(
                  await readCampusCardWithVerification(
                    context,
                    gateway,
                    gateway.read,
                  ),
                );
              } on Object catch (error) {
                outcomes.add(error);
              }
            },
            child: const Text('读取校园卡'),
          ),
        ),
      ),
    );

void main() {
  testWidgets('card readers share one prompt and submit only once', (
    tester,
  ) async {
    final gateway = _CardVerificationFixture();
    final outcomes = <Object>[];
    await tester.pumpWidget(_host(gateway, outcomes));
    final button = tester.widget<TextButton>(find.byType(TextButton));
    button.onPressed!();
    button.onPressed!();
    await tester.pumpAndSettle();
    expect(find.text('验证校园卡访问'), findsOneWidget);
    expect(
      tester.widget<TextField>(find.byType(TextField)).obscureText,
      isTrue,
    );
    await tester.enterText(find.byType(TextField), 'fixture-password');
    await tester.tap(find.text('验证'));
    await tester.pumpAndSettle();
    expect(gateway.submissions, 1);
    expect(outcomes, [42, 42]);
    expect(gateway.reads, 4);
    expect(find.byType(TextField), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('cancelling card verification never submits or retries a read', (
    tester,
  ) async {
    final gateway = _CardVerificationFixture();
    final outcomes = <Object>[];
    await tester.pumpWidget(_host(gateway, outcomes));
    await tester.tap(find.text('读取校园卡'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();
    expect(gateway.cancellations, 1);
    expect(gateway.submissions, 0);
    expect(gateway.reads, 1);
    expect(outcomes.single, isA<StateError>());
  });

  testWidgets('rejected card password is not automatically resubmitted', (
    tester,
  ) async {
    final gateway = _CardVerificationFixture()..reject = true;
    final outcomes = <Object>[];
    await tester.pumpWidget(_host(gateway, outcomes));
    await tester.tap(find.text('读取校园卡'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'fixture-password');
    await tester.tap(find.text('验证'));
    await tester.pumpAndSettle();
    expect(gateway.submissions, 1);
    expect(gateway.reads, 1);
    expect(
      find.byKey(const ValueKey('campus-card-verification-error')),
      findsOneWidget,
    );
    expect(find.text('验证校园卡访问'), findsOneWidget);
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();
    expect(gateway.submissions, 1);
    expect(gateway.reads, 1);
    expect(outcomes.single, isA<StateError>());
    expect(find.text('验证校园卡访问'), findsNothing);
  });

  testWidgets(
    'concurrent readers with distinct gateway instances still share one prompt',
    (tester) async {
      final shared = _CardVerificationFixture();
      final gatewayA = _DelegatingCardVerificationGateway(shared);
      final gatewayB = _DelegatingCardVerificationGateway(shared);
      final outcomes = <Object>[];
      late BuildContext hostContext;

      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData.dark(),
          home: Builder(
            builder: (context) {
              hostContext = context;
              return const Scaffold(body: SizedBox.shrink());
            },
          ),
        ),
      );

      final f1 = readCampusCardWithVerification(
        hostContext,
        gatewayA,
        shared.read,
      ).then(outcomes.add);
      final f2 = readCampusCardWithVerification(
        hostContext,
        gatewayB,
        shared.read,
      ).then(outcomes.add);

      await tester.pumpAndSettle();
      expect(find.text('验证校园卡访问'), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'fixture-password');
      await tester.tap(find.text('验证'));
      await tester.pumpAndSettle();
      await Future.wait([f1, f2]);

      expect(shared.submissions, 1);
      expect(outcomes, [42, 42]);
      expect(shared.reads, 4);
      expect(find.text('验证校园卡访问'), findsNothing);
    },
  );
}

class _DelegatingCardVerificationGateway
    implements CampusCardVerificationGateway {
  const _DelegatingCardVerificationGateway(this._delegate);

  final _CardVerificationFixture _delegate;

  @override
  Future<bool> campusCardPasswordPending() =>
      _delegate.campusCardPasswordPending();

  @override
  Future<void> submitCampusCardPassword(String password) =>
      _delegate.submitCampusCardPassword(password);

  @override
  Future<void> cancelCampusCardPassword() =>
      _delegate.cancelCampusCardPassword();
}
