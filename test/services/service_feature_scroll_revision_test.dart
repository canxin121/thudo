import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:thudo/features/services/widgets/service_feature_frame.dart';

void main() {
  for (final frameOwnsScroll in [false, true]) {
    testWidgets(
      'short service form remains reachable with keyboard when frameOwnsScroll=$frameOwnsScroll',
      (tester) async {
        addTearDown(() => tester.binding.setSurfaceSize(null));
        addTearDown(tester.view.resetViewInsets);
        await tester.binding.setSurfaceSize(const Size(390, 600));
        var submissions = 0;
        final form = Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (var i = 0; i < 8; i++)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: TextField(
                  key: ValueKey('field-$i'),
                  decoration: InputDecoration(labelText: '字段 $i'),
                ),
              ),
          ],
        );
        await tester.pumpWidget(
          MaterialApp(
            home: ServicePageHost(
              child: ServiceFeatureFrame(
                title: const Text('表单'),
                scrollable: frameOwnsScroll,
                content: SizedBox(
                  width: 440,
                  child: frameOwnsScroll
                      ? form
                      : SingleChildScrollView(child: form),
                ),
                actions: [
                  TextButton(
                    onPressed: () => submissions++,
                    child: const Text('提交'),
                  ),
                ],
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('field-0')));
        tester.view.viewInsets = FakeViewPadding(
          bottom: 240 * tester.view.devicePixelRatio,
        );
        await tester.pumpAndSettle();
        final scroll = find.descendant(
          of: find.byType(ServiceFeatureFrame),
          matching: find.byWidgetPredicate(
            (widget) =>
                widget is SingleChildScrollView &&
                widget.scrollDirection == Axis.vertical,
          ),
        );
        expect(scroll, findsOneWidget);
        for (var i = 0; i < 5; i++) {
          await tester.drag(scroll, const Offset(0, -180));
          await tester.pumpAndSettle();
        }
        final last = find.byKey(const ValueKey('field-7'));
        final frame = tester.getRect(find.byType(ServiceFeatureFrame));
        expect(last.hitTestable(), findsOneWidget);
        expect(tester.getRect(last).bottom, lessThanOrEqualTo(frame.bottom));
        expect(tester.getRect(scroll).bottom, lessThanOrEqualTo(frame.bottom));
        await tester.enterText(last, '已到达最后一项');
        await tester.tap(find.widgetWithText(TextButton, '提交'));
        await tester.pumpAndSettle();
        expect(submissions, 1);
        expect(find.text('已到达最后一项'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  }
}
