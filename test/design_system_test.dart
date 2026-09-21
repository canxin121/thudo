import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:thyou/core/core.dart';

void main() {
  testWidgets('design system builds inside a material tree', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: ThyouTheme.light(),
        darkTheme: ThyouTheme.dark(),
        home: const Scaffold(
          body: ThyouContent(
            child: ThyouSurface(child: ThyouSectionHeader(title: 'Overview')),
          ),
        ),
      ),
    );

    expect(find.text('Overview'), findsOneWidget);
    expect(
      ThyouThemeExtension.of(tester.element(find.text('Overview'))).success,
      ThyouColors.light.success,
    );
    expect(ThyouBreakpoints.fromWidth(390), ThyouWindowSize.compact);
    expect(ThyouBreakpoints.fromWidth(1024), ThyouWindowSize.expanded);
  });
}
