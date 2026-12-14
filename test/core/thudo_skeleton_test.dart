import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:thudo/core/core.dart';

Widget _wrap(Widget child) {
  return MaterialApp(
    theme: ThudoTheme.light(),
    darkTheme: ThudoTheme.dark(),
    home: Scaffold(body: child),
  );
}

void main() {
  for (final size in const [Size(360, 640), Size(600, 720), Size(1280, 800)]) {
    testWidgets(
      'bespoke skeletons render without overflow at ${size.width.toInt()}x${size.height.toInt()}',
      (tester) async {
        addTearDown(() => tester.binding.setSurfaceSize(null));
        await tester.binding.setSurfaceSize(size);

        for (final skeleton in const <Widget>[
          ThudoScheduleGridSkeleton(),
          ThudoCalendarImageSkeleton(),
          ThudoAppShellSkeleton(),
          SingleChildScrollView(child: ThudoGaugeWorkspaceSkeleton()),
          SingleChildScrollView(child: ThudoFinanceTabSkeleton()),
        ]) {
          await tester.pumpWidget(_wrap(skeleton));
          await tester.pump();
          expect(tester.takeException(), isNull);
        }
      },
    );
  }
}
