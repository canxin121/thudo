import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:thudo/core/design_system/thudo_theme.dart';
import 'package:thudo/features/services/service_models.dart';
import 'package:thudo/features/services/widgets/unified_extra_services_section.dart';

Widget _host(Widget child) => MaterialApp(
  theme: ThudoTheme.light(),
  home: Scaffold(
    body: SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: child,
    ),
  ),
);

void main() {
  testWidgets('renders all 12 extra service entries when unfiltered', (
    tester,
  ) async {
    await tester.pumpWidget(
      _host(UnifiedExtraServicesSection(onOpen: (_) {})),
    );

    expect(find.text('扩展直达'), findsOneWidget);
    expect(find.text('12'), findsOneWidget);
    expect(allExtraServiceEntries, hasLength(12));

    for (final entry in allExtraServiceEntries) {
      expect(find.text(entry.title), findsOneWidget);
    }
  });

  testWidgets('filters entries by selected ServiceCategory', (tester) async {
    await tester.pumpWidget(
      _host(
        UnifiedExtraServicesSection(
          selectedCategory: ServiceCategory.library,
          onOpen: (_) {},
        ),
      ),
    );

    expect(find.text('扩展直达'), findsOneWidget);
    expect(find.text('2'), findsOneWidget);
    expect(find.text('教参检索'), findsOneWidget);
    expect(find.text('图书馆研讨间'), findsOneWidget);
    expect(find.text('宿舍订水'), findsNothing);
    expect(find.text('体育场馆余量'), findsNothing);
  });

  testWidgets(
    'filters by case-insensitive title/keywords and hides section when empty',
    (tester) async {
      await tester.pumpWidget(
        _host(
          UnifiedExtraServicesSection(searchQuery: '  GPA  ', onOpen: (_) {}),
        ),
      );

      expect(find.text('扩展直达'), findsOneWidget);
      expect(find.text('1'), findsOneWidget);
      expect(find.text('课程成绩'), findsOneWidget);
      expect(find.text('培养方案'), findsNothing);

      await tester.pumpWidget(
        _host(
          UnifiedExtraServicesSection(searchQuery: '电子发票', onOpen: (_) {}),
        ),
      );

      expect(find.text('1'), findsOneWidget);
      expect(find.text('电子发票'), findsOneWidget);

      await tester.pumpWidget(
        _host(
          UnifiedExtraServicesSection(
            searchQuery: 'non-existent-campus-feature-xyz',
            onOpen: (_) {},
          ),
        ),
      );

      expect(find.text('扩展直达'), findsNothing);
      expect(find.byType(SizedBox), findsWidgets);
    },
  );

  testWidgets('invokes onOpen with exact destination when tapped', (
    tester,
  ) async {
    final opened = <ExtraServiceDestination>[];

    await tester.pumpWidget(
      _host(UnifiedExtraServicesSection(onOpen: opened.add)),
    );

    await tester.ensureVisible(find.text('图书馆研讨间'));
    await tester.tap(find.text('图书馆研讨间'));
    await tester.pump();

    await tester.ensureVisible(find.text('宿舍订水'));
    await tester.tap(find.text('宿舍订水'));
    await tester.pump();

    expect(opened, [
      ExtraServiceDestination.campusLibraryRooms,
      ExtraServiceDestination.campusWater,
    ]);
  });
}
