import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shuimuli/core/core.dart';

void main() {
  testWidgets('design system builds inside a material tree', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: ShuimuliTheme.light(),
        darkTheme: ShuimuliTheme.dark(),
        home: const Scaffold(
          body: ShuimuliContent(
            child: ShuimuliSurface(child: ShuimuliSectionHeader(title: 'Overview')),
          ),
        ),
      ),
    );

    expect(find.text('Overview'), findsOneWidget);
    expect(
      ShuimuliThemeExtension.of(tester.element(find.text('Overview'))).success,
      ShuimuliColors.light.success,
    );
    expect(ShuimuliBreakpoints.fromWidth(390), ShuimuliWindowSize.compact);
    expect(ShuimuliBreakpoints.fromWidth(1024), ShuimuliWindowSize.expanded);
  });
}
