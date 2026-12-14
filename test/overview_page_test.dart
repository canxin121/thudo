import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:forui/forui.dart';
import 'package:thudo/core/core.dart';
import 'package:thudo/features/overview/overview_data.dart';
import 'package:thudo/features/overview/overview_page.dart';
import 'package:thudo/features/overview/widgets/overview_cards.dart';
import 'package:thudo/features/overview/widgets/overview_navigation.dart';
import 'package:thudo/features/overview/widgets/overview_states.dart';

void main() {
  testWidgets('switches between sidebar and bottom navigation responsively', (
    tester,
  ) async {
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.binding.setSurfaceSize(const Size(1200, 900));
    await tester.pumpWidget(_host(const OverviewPage()));
    await tester.pumpAndSettle();

    expect(find.byType(OverviewSidebar), findsOneWidget);
    expect(find.byType(OverviewBottomNavigation), findsNothing);

    await tester.binding.setSurfaceSize(const Size(390, 844));
    await tester.pumpAndSettle();

    expect(find.byType(OverviewSidebar), findsNothing);
    expect(find.byType(OverviewBottomNavigation), findsOneWidget);
  });

  testWidgets('keeps the two-column overview when the desktop rail appears', (
    tester,
  ) async {
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.binding.setSurfaceSize(const Size(1099, 900));
    await tester.pumpWidget(_host(const OverviewPage()));
    await tester.pumpAndSettle();

    expect(find.byType(OverviewSidebar), findsNothing);
    expect(find.byType(OverviewNavigationRail), findsOneWidget);
    expect(find.byType(OverviewBottomNavigation), findsNothing);
    _expectCardsSideBySide(tester);

    await tester.binding.setSurfaceSize(const Size(1100, 900));
    await tester.pumpAndSettle();

    expect(find.byType(OverviewSidebar), findsOneWidget);
    expect(find.byType(OverviewBottomNavigation), findsNothing);
    _expectCardsSideBySide(tester);

    await tester.binding.setSurfaceSize(const Size(679, 900));
    await tester.pumpAndSettle();

    expect(
      tester.getTopLeft(find.byType(TodoCard)).dy,
      greaterThan(tester.getTopLeft(find.byType(TodayCoursesCard)).dy),
    );
  });

  testWidgets(
    'desktop destinations expose selected state and accept keyboard activation',
    (tester) async {
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.binding.setSurfaceSize(const Size(1200, 900));
      await tester.pumpWidget(_host(const OverviewPage()));
      await tester.pumpAndSettle();

      final overviewSemantics = tester.getSemantics(
        find.descendant(
          of: find.byType(OverviewSidebar),
          matching: find.bySemanticsLabel('概览'),
        ),
      );
      expect(overviewSemantics.flagsCollection.isButton, isTrue);
      expect(overviewSemantics.flagsCollection.isSelected, ui.Tristate.isTrue);

      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();

      expect(find.text('今日课程'), findsOneWidget);
    },
  );

  testWidgets(
    'does not turn an unverified overview into empty success states',
    (tester) async {
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.binding.setSurfaceSize(const Size(390, 844));
      await tester.pumpWidget(_host(const OverviewPage(data: OverviewData())));
      await tester.pumpAndSettle();

      expect(find.byType(OverviewSectionStateView), findsNWidgets(3));
      expect(find.byType(ThudoEmptyState), findsNothing);
      expect(find.text('今天没有课程'), findsNothing);
      expect(find.text('今天没有待办'), findsNothing);
      expect(find.text('服务目录未配置，无法确认可用能力'), findsOneWidget);
      expect(find.text('概览数据未确认'), findsNWidgets(2));
      expect(_findTextContaining('即将接入'), findsNothing);
      expect(_findTextContaining('服务接入'), findsNothing);
      expect(_findTextContaining('协议'), findsNothing);
    },
  );

  testWidgets('renders loading state independently for all sections', (
    tester,
  ) async {
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.binding.setSurfaceSize(const Size(1200, 900));
    await tester.pumpWidget(
      _host(const OverviewPage(data: OverviewData.loading())),
    );
    await tester.pumpAndSettle();

    expect(find.byType(OverviewSectionStateView), findsNWidgets(3));
    expect(find.byType(ThudoSkeletonBox), findsWidgets);
  });

  testWidgets('shows consistent section errors and exposes retry callback', (
    tester,
  ) async {
    addTearDown(() => tester.binding.setSurfaceSize(null));
    var retryCount = 0;
    await tester.binding.setSurfaceSize(const Size(1200, 900));
    await tester.pumpWidget(
      _host(
        OverviewPage(
          sectionErrors: const OverviewSectionErrors(
            courses: '课程暂时无法显示',
            todos: '待办暂时无法显示',
            services: '服务暂时无法显示',
            updates: '动态暂时无法显示',
          ),
          onRetry: () => retryCount++,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(OverviewSectionStateView), findsNWidgets(3));
    expect(find.text('暂时无法显示'), findsNWidgets(3));
    expect(find.text('重试'), findsNWidgets(3));

    await tester.tap(find.text('重试').first);
    await tester.pumpAndSettle();
    expect(retryCount, 1);
  });

  testWidgets(
    're-reads through the app callback after a background round trip',
    (tester) async {
      addTearDown(() => tester.binding.setSurfaceSize(null));
      var retryCount = 0;
      await tester.binding.setSurfaceSize(const Size(390, 844));
      await tester.pumpWidget(
        _host(
          OverviewPage(data: _verifiedOverview, onRetry: () => retryCount++),
        ),
      );
      await tester.pumpAndSettle();

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();

      expect(retryCount, 1);

      // A second lifecycle notification in the cooldown window must not turn a
      // short focus transition into repeated refreshes.
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(retryCount, 1);
    },
  );

  testWidgets('does not render the cache-only banner for an expired account', (
    tester,
  ) async {
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.binding.setSurfaceSize(const Size(390, 844));

    await tester.pumpWidget(_host(OverviewPage(cacheOnly: true)));
    await tester.pumpAndSettle();

    expect(find.text('当前为缓存模式'), findsNothing);
    expect(find.textContaining('统一认证已过期'), findsNothing);
    expect(find.text('重新登录'), findsNothing);
  });

  testWidgets('home schedule card reads only the schedule section error', (
    tester,
  ) async {
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.binding.setSurfaceSize(const Size(390, 844));

    await tester.pumpWidget(
      _host(
        OverviewPage(
          data: _verifiedOverview,
          sectionErrors: const OverviewSectionErrors(courses: '课程列表暂时无法显示'),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final narrowCard = find.byType(TodayCoursesCard);
    expect(
      find.descendant(of: narrowCard, matching: find.text('来自 Rust 的课程')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: narrowCard, matching: find.text('课程列表暂时无法显示')),
      findsNothing,
    );

    await tester.binding.setSurfaceSize(const Size(1200, 900));
    await tester.pumpWidget(
      _host(
        OverviewPage(
          data: _verifiedOverview,
          sectionErrors: const OverviewSectionErrors(schedule: '课表暂时无法显示'),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final wideCard = find.byType(TodayCoursesCard);
    expect(
      find.descendant(of: wideCard, matching: find.text('课表暂时无法显示')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: wideCard, matching: find.text('来自 Rust 的课程')),
      findsNothing,
    );
  });

  testWidgets('keeps todo and navigation actions as UI callbacks', (
    tester,
  ) async {
    addTearDown(() => tester.binding.setSurfaceSize(null));
    var scheduleOpened = false;
    var notificationOpened = false;

    await tester.binding.setSurfaceSize(const Size(1200, 900));
    await tester.pumpWidget(
      _host(
        OverviewPage(
          onSchedule: () => scheduleOpened = true,
          onNotifications: () => notificationOpened = true,
          data: _verifiedOverview,
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('查看课表'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('概览操作'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('通知'));
    await tester.pumpAndSettle();
    expect(scheduleOpened, isTrue);
    expect(notificationOpened, isTrue);
    expect(
      tester.widget<ThudoCheckbox>(find.byType(ThudoCheckbox).first).onChanged,
      isNull,
    );
  });
}

const _verifiedOverview = OverviewData(
  source: OverviewSource.live,
  semesterLabel: '2026 · 秋季学期',
  courses: [
    Course(
      startTime: '08:00',
      endTime: '09:35',
      title: '来自 Rust 的课程',
      location: '六教 315',
      accent: Color(0xFF2D8D72),
    ),
  ],
  todos: [TodoItem(title: '来自 Rust 的待办', dueLabel: '未设置截止时间')],
);

Finder _findTextContaining(String value) {
  return find.byWidgetPredicate(
    (widget) => widget is Text && (widget.data?.contains(value) ?? false),
  );
}

Widget _host(Widget child) {
  return MaterialApp(
    theme: ThudoTheme.light(),
    home: FTheme(
      data: FTheme.neutral.light.desktop,
      platform: .macOS,
      child: child,
    ),
  );
}

void _expectCardsSideBySide(WidgetTester tester) {
  expect(
    tester.getTopLeft(find.byType(TodayCoursesCard)).dy,
    tester.getTopLeft(find.byType(TodoCard)).dy,
  );
}
