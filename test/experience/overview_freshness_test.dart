import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:forui/forui.dart';
import 'package:thudo/core/core.dart';
import 'package:thudo/features/overview/overview_data.dart';
import 'package:thudo/features/overview/widgets/overview_cards.dart';
import 'package:thudo/features/overview/widgets/overview_freshness.dart';

Widget host(Widget child) => MaterialApp(
  theme: ThudoTheme.light(),
  home: FTheme(
    data: FTheme.neutral.light.desktop,
    platform: .macOS,
    child: Scaffold(body: Center(child: child)),
  ),
);

const _courses = [
  Course(
    startTime: '08:00',
    endTime: '09:35',
    title: '数据库原理',
    location: '一教 101',
    accent: Colors.blue,
  ),
];

void main() {
  group('overview recency', () {
    // 2026-10-03 10:00 campus wall time.
    final now = DateTime.utc(2026, 10, 3, 2);

    test('classifies campus wall-clock days', () {
      expect(overviewRecency(null, now: now), OverviewRecency.unknown);
      expect(
        overviewRecency(DateTime.utc(2026, 10, 3, 1), now: now),
        OverviewRecency.today,
      );
      // 04:00 campus on 10/3, i.e. still the same campus day.
      expect(
        overviewRecency(DateTime.utc(2026, 10, 2, 20), now: now),
        OverviewRecency.today,
      );
      expect(
        overviewRecency(DateTime.utc(2026, 10, 2, 1), now: now),
        OverviewRecency.yesterday,
      );
      expect(
        overviewRecency(DateTime.utc(2026, 9, 30, 1), now: now),
        OverviewRecency.earlier,
      );
    });

    test('only yesterday and earlier count as aged', () {
      expect(overviewRecencyIsAged(OverviewRecency.today), isFalse);
      expect(overviewRecencyIsAged(OverviewRecency.yesterday), isTrue);
      expect(overviewRecencyIsAged(OverviewRecency.earlier), isTrue);
      expect(overviewRecencyIsAged(OverviewRecency.unknown), isFalse);
    });

    test('a missing timestamp shows no recency word at all', () {
      expect(overviewRecencyTag(OverviewRecency.unknown), isNull);
      expect(overviewRecencyTag(OverviewRecency.today), '今天');
      expect(overviewRecencyTag(OverviewRecency.yesterday), '昨天');
      expect(overviewRecencyTag(OverviewRecency.earlier), '较旧');
    });
  });

  group('overview freshness wording', () {
    final now = DateTime.utc(2026, 10, 3, 2);

    test('names the source, the campus timestamp and the staleness', () {
      expect(
        overviewFreshnessDetail(
          scope: '课程',
          source: OverviewSource.cache,
          freshness: OverviewFreshness.stale,
          generatedAt: DateTime.utc(2026, 10, 3, 5),
          now: now,
        ),
        '课程 · 本地缓存 · 10月3日 13:00 更新 · 北京时间 · 内容可能已变化',
      );
    });

    test('an aged but ready payload is offered a refresh', () {
      expect(
        overviewFreshnessDetail(
          scope: '待办',
          source: OverviewSource.live,
          freshness: OverviewFreshness.ready,
          generatedAt: DateTime.utc(2026, 10, 1, 5),
          now: now,
        ),
        '待办 · 在线数据 · 10月1日 13:00 更新 · 北京时间 · 数据较早，可刷新',
      );
    });

    test('a payload without a timestamp never claims a freshness', () {
      final text = overviewFreshnessDetail(
        scope: '课程',
        source: OverviewSource.live,
        freshness: OverviewFreshness.ready,
        now: now,
      );
      expect(text, '课程 · 在线数据');
      expect(text.contains('更新'), isFalse);
      expect(text.contains('较早'), isFalse);
    });

    test('an unconfirmed source is stated as unconfirmed', () {
      expect(
        overviewFreshnessDetail(
          scope: '课程',
          source: OverviewSource.unknown,
          freshness: OverviewFreshness.ready,
          now: now,
        ),
        '课程 · 数据来源未确认',
      );
    });
  });

  testWidgets('course card refreshes alone and keeps prose out of the body', (
    tester,
  ) async {
    var refreshes = 0;
    await tester.pumpWidget(
      host(
        TodayCoursesCard(
          courses: _courses,
          source: OverviewSource.cache,
          freshness: OverviewFreshness.stale,
          generatedAt: DateTime.now().toUtc(),
          onRefresh: () => refreshes++,
        ),
      ),
    );

    expect(find.text('数据库原理'), findsOneWidget);
    expect(find.byTooltip('刷新今日课程'), findsOneWidget);
    // Stale cache shows a prominent red stale pill with time in the top-right
    // header; full provenance stays behind the tooltip.
    expect(find.textContaining('过期'), findsOneWidget);
    final pill = tester.widget<ThudoCardHeaderStatusPill>(
      find.byType(ThudoCardHeaderStatusPill),
    );
    expect(pill.isStale, isTrue);
    expect(find.textContaining('本地缓存'), findsNothing);
    expect(find.textContaining('在线数据'), findsNothing);
    expect(find.textContaining('更新'), findsNothing);

    await tester.tap(find.byTooltip('刷新今日课程'));
    expect(refreshes, 1);
  });

  testWidgets('an in-flight card read cannot queue a second one', (
    tester,
  ) async {
    var refreshes = 0;
    await tester.pumpWidget(
      host(
        TodayCoursesCard(
          courses: _courses,
          source: OverviewSource.live,
          freshness: OverviewFreshness.ready,
          isRefreshing: true,
          onRefresh: () => refreshes++,
        ),
      ),
    );

    final button = tester.widget<ThudoCardHeaderIconButton>(
      find.byType(ThudoCardHeaderIconButton),
    );
    expect(button.tooltip, '刷新今日课程');
    expect(button.loading, isTrue);
    expect(button.onPressed, isNull);
    expect(refreshes, 0);
  });

  testWidgets('todo card refreshes through the same overview callback', (
    tester,
  ) async {
    var refreshes = 0;
    await tester.pumpWidget(
      host(
        TodoCard(
          items: const [TodoItem(title: '提交作业', dueLabel: '今天 23:59')],
          completed: const [false],
          source: OverviewSource.live,
          freshness: OverviewFreshness.ready,
          generatedAt: DateTime.now().toUtc(),
          onRefresh: () => refreshes++,
        ),
      ),
    );

    expect(find.byTooltip('刷新待办'), findsOneWidget);
    await tester.tap(find.byTooltip('刷新待办'));
    expect(refreshes, 1);
  });

  testWidgets('a narrow card drops the recency tag instead of the marker', (
    tester,
  ) async {
    await tester.pumpWidget(
      host(
        SizedBox(
          width: 240,
          child: TodayCoursesCard(
            courses: _courses,
            source: OverviewSource.live,
            freshness: OverviewFreshness.ready,
            generatedAt: DateTime.now().toUtc(),
            onRefresh: () {},
          ),
        ),
      ),
    );

    expect(find.text('今天'), findsNothing);
    expect(find.byTooltip('刷新今日课程'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(TodayCoursesCard),
        matching: find.byIcon(Icons.info_outline),
      ),
      findsOneWidget,
    );
  });

  group('OverviewFreshnessBadge SWR pill thresholds', () {
    final now = DateTime.utc(2026, 10, 3, 2, 30);

    testWidgets('cache under 15 minutes shows non-stale 缓存 pill; at 15 minutes turns red 过期', (
      tester,
    ) async {
      await tester.pumpWidget(
        host(
          OverviewFreshnessBadge(
            scope: '课程',
            source: OverviewSource.cache,
            freshness: OverviewFreshness.ready,
            generatedAt: now.subtract(const Duration(minutes: 14)),
            now: now,
          ),
        ),
      );
      expect(find.text('缓存 10:16'), findsOneWidget);
      expect(
        tester
            .widget<ThudoCardHeaderStatusPill>(
              find.byType(ThudoCardHeaderStatusPill),
            )
            .isStale,
        isFalse,
      );

      await tester.pumpWidget(
        host(
          OverviewFreshnessBadge(
            scope: '课程',
            source: OverviewSource.cache,
            freshness: OverviewFreshness.ready,
            generatedAt: now.subtract(const Duration(minutes: 15)),
            now: now,
          ),
        ),
      );
      expect(find.text('过期 10:15'), findsOneWidget);
      expect(
        tester
            .widget<ThudoCardHeaderStatusPill>(
              find.byType(ThudoCardHeaderStatusPill),
            )
            .isStale,
        isTrue,
      );
    });

    testWidgets('live ready shows 在线 pill, hasError forces red 过期 pill, and onTap is clickable', (
      tester,
    ) async {
      var taps = 0;
      await tester.pumpWidget(
        host(
          OverviewFreshnessBadge(
            scope: '课程',
            source: OverviewSource.live,
            freshness: OverviewFreshness.ready,
            generatedAt: now.subtract(const Duration(minutes: 2)),
            now: now,
            onTap: () => taps++,
          ),
        ),
      );
      expect(find.text('在线 10:28'), findsOneWidget);
      expect(
        tester
            .widget<ThudoCardHeaderStatusPill>(
              find.byType(ThudoCardHeaderStatusPill),
            )
            .isStale,
        isFalse,
      );
      await tester.tap(find.byType(ThudoCardHeaderStatusPill));
      await tester.pumpAndSettle();
      expect(taps, 1);

      await tester.pumpWidget(
        host(
          OverviewFreshnessBadge(
            scope: '课程',
            source: OverviewSource.live,
            freshness: OverviewFreshness.ready,
            generatedAt: now.subtract(const Duration(minutes: 2)),
            now: now,
            hasError: true,
          ),
        ),
      );
      expect(find.text('过期 10:28'), findsOneWidget);
      expect(
        tester
            .widget<ThudoCardHeaderStatusPill>(
              find.byType(ThudoCardHeaderStatusPill),
            )
            .isStale,
        isTrue,
      );
    });
  });
}
