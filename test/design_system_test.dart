import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:thudo/core/core.dart';

void main() {
  testWidgets('design system builds inside a material tree', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: ThudoTheme.light(),
        darkTheme: ThudoTheme.dark(),
        home: const Scaffold(
          body: ThudoContent(
            child: ThudoSurface(child: ThudoSectionHeader(title: 'Overview')),
          ),
        ),
      ),
    );

    expect(find.text('Overview'), findsOneWidget);
    expect(
      ThudoThemeExtension.of(tester.element(find.text('Overview'))).success,
      ThudoColors.light.success,
    );
    expect(ThudoBreakpoints.fromWidth(390), ThudoWindowSize.compact);
    expect(ThudoBreakpoints.fromWidth(1024), ThudoWindowSize.expanded);
  });
}
