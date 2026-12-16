import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:forui/forui.dart';
import 'package:thudo/core/core.dart';
import 'package:thudo/features/overview/overview_data.dart';
import 'package:thudo/features/overview/overview_page.dart';
import 'package:thudo/src/rust/api/campus.dart' as campus_api;
import 'package:thudo/state/overview_controller.dart';

Widget _host(Widget child) => MaterialApp(
  theme: ThudoTheme.light(),
  home: FTheme(
    data: FTheme.neutral.light.touch,
    platform: .android,
    child: child,
  ),
);

void main() {
  testWidgets('displays current week with total weeks from OverviewData', (
    tester,
  ) async {
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.binding.setSurfaceSize(const Size(390, 844));
    await tester.pumpWidget(
      _host(
        const OverviewPage(
          data: OverviewData(
            greeting: '早上好，同学',
            semesterLabel: '2025-2026 秋季学期',
            currentWeek: 13,
            weekCount: 16,
            source: OverviewSource.live,
            freshness: OverviewFreshness.ready,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final badge = find.byKey(const ValueKey('overview-current-week-badge'));
    expect(badge, findsOneWidget);
    expect(
      find.descendant(of: badge, matching: find.text('第 13 / 16 周')),
      findsOneWidget,
    );

    await tester.tap(find.byTooltip('概览数据状态'));
    await tester.pumpAndSettle();
    expect(find.textContaining('当前教学周：第 13 / 16 周'), findsOneWidget);
  });

  testWidgets('displays current week without total when weekCount is absent', (
    tester,
  ) async {
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.binding.setSurfaceSize(const Size(390, 844));
    await tester.pumpWidget(
      _host(
        const OverviewPage(
          data: OverviewData(
            greeting: '下午好，同学',
            currentWeek: 8,
            source: OverviewSource.live,
            freshness: OverviewFreshness.ready,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final badge = find.byKey(const ValueKey('overview-current-week-badge'));
    expect(badge, findsOneWidget);
    expect(
      find.descendant(of: badge, matching: find.text('第 8 周')),
      findsOneWidget,
    );
  });

  testWidgets(
    'falls back to overviewSemesterScheduleProvider when OverviewData.currentWeek is null',
    (tester) async {
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.binding.setSurfaceSize(const Size(390, 844));

      const schedule = campus_api.CampusSemesterScheduleDto(
        semester: '2025-2026-1',
        stage: 'undergraduate',
        firstDay: '2025-09-15',
        lastDay: '2026-01-18',
        weekCount: 18,
        currentWeek: 14,
        source: 'live',
        status: 'ready',
        generatedAt: '2025-12-18T01:00:00Z',
        events: [],
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            overviewSemesterScheduleProvider.overrideWith((_) async => schedule),
          ],
          child: _host(
            const OverviewPage(
              data: OverviewData(
                greeting: '晚上好，同学',
                semesterLabel: '2025-2026 秋季学期',
                source: OverviewSource.live,
                freshness: OverviewFreshness.ready,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final badge = find.byKey(const ValueKey('overview-current-week-badge'));
      expect(badge, findsOneWidget);
      expect(
        find.descendant(of: badge, matching: find.text('第 14 / 18 周')),
        findsOneWidget,
      );

      await tester.tap(find.byTooltip('概览数据状态'));
      await tester.pumpAndSettle();
      expect(find.textContaining('当前教学周：第 14 / 18 周'), findsOneWidget);
    },
  );
}
