import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:forui/forui.dart';
import 'package:shuimuli/core/core.dart';
import 'package:shuimuli/features/overview/overview_data.dart';
import 'package:shuimuli/features/overview/overview_page.dart';
import 'package:shuimuli/features/overview/pages/overview_destination_pages.dart';

void main() {
  testWidgets('mobile navigation opens real schedule and settings pages', (
    tester,
  ) async {
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.binding.setSurfaceSize(const Size(390, 844));
    await tester.pumpWidget(_host(const OverviewPage(data: _verifiedOverview)));
    await tester.pumpAndSettle();

    await tester.tap(find.text('课表').last);
    await tester.pumpAndSettle();
    expect(find.text('今日课程'), findsOneWidget);
    expect(find.text('今天没有课程'), findsNothing);

    await tester.tap(find.text('设置').last);
    await tester.pumpAndSettle();
    expect(find.text('数据状态'), findsOneWidget);
    // Data freshness must not masquerade as an account login badge.
    expect(find.text('实时'), findsNothing);
    expect(find.text('可用'), findsOneWidget);
  });

  testWidgets('keeps destination errors assigned to their own sections', (
    tester,
  ) async {
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.binding.setSurfaceSize(const Size(390, 844));
    await tester.pumpWidget(
      _host(
        OverviewPage(
          data: _verifiedOverview,
          sectionErrors: const OverviewSectionErrors(
            courses: '课程列表暂时无法显示',
            services: '服务暂时无法显示',
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('课表').last);
    await tester.pumpAndSettle();
    expect(find.text('来自 Rust 的课程'), findsOneWidget);
    expect(find.text('课程列表暂时无法显示'), findsNothing);
    expect(find.text('只显示已由 Rust 数据源确认的课程'), findsNothing);

    await tester.tap(find.text('服务').last);
    await tester.pumpAndSettle();
    expect(find.text('服务暂时无法显示'), findsOneWidget);

    await tester.tap(find.text('设置').last);
    await tester.pumpAndSettle();
    expect(find.text('当前会话内由 runtime 管理'), findsNothing);
    expect(find.text('由 Rust 会话管理'), findsNothing);
  });

  testWidgets('schedule errors control the schedule destination only', (
    tester,
  ) async {
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.binding.setSurfaceSize(const Size(390, 844));

    await tester.pumpWidget(
      _host(
        SchedulePage(
          data: _verifiedOverview,
          sectionErrors: const OverviewSectionErrors(schedule: '课表暂时无法显示'),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('课表暂时无法显示'), findsOneWidget);
    expect(find.text('来自 Rust 的课程'), findsNothing);

    await tester.pumpWidget(
      _host(
        SchedulePage(
          data: _verifiedOverview,
          sectionErrors: const OverviewSectionErrors(courses: '课程列表暂时无法显示'),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('来自 Rust 的课程'), findsOneWidget);
    expect(find.text('课程列表暂时无法显示'), findsNothing);

    await tester.pumpWidget(
      _host(
        CoursesPage(
          data: _verifiedOverview,
          sectionErrors: const OverviewSectionErrors(schedule: '课表暂时无法显示'),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('来自 Rust 的课程'), findsOneWidget);
    expect(find.text('课表暂时无法显示'), findsNothing);

    await tester.pumpWidget(
      _host(
        CoursesPage(
          data: _verifiedOverview,
          sectionErrors: const OverviewSectionErrors(courses: '课程列表暂时无法显示'),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('课程列表暂时无法显示'), findsOneWidget);
    expect(find.text('来自 Rust 的课程'), findsNothing);
  });

  testWidgets('shows unconfirmed overview freshness for the default shell', (
    tester,
  ) async {
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.binding.setSurfaceSize(const Size(390, 844));
    await tester.pumpWidget(_host(const OverviewPage(data: OverviewData())));
    await tester.pumpAndSettle();

    await tester.tap(find.text('设置').last);
    await tester.pumpAndSettle();

    expect(find.text('未确认'), findsOneWidget);
    expect(find.text('可用'), findsNothing);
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
);

Widget _host(Widget child) {
  return MaterialApp(
    theme: ShuimuliTheme.light(),
    home: FTheme(
      data: FTheme.neutral.light.touch,
      platform: .android,
      child: child,
    ),
  );
}
