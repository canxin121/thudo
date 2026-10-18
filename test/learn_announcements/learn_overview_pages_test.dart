import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:forui/forui.dart';
import 'package:shuimuli/core/core.dart';
import 'package:shuimuli/features/overview/overview_data.dart';
import 'package:shuimuli/features/overview/pages/overview_destination_pages.dart';
import 'package:shuimuli/features/overview/widgets/overview_cards.dart';

void main() {
  testWidgets(
    'Learn schedule and courses do not turn unknown data into empty success',
    (tester) async {
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.binding.setSurfaceSize(const Size(1100, 900));

      await tester.pumpWidget(_host(const SchedulePage(data: OverviewData())));
      await tester.pumpAndSettle();
      expect(find.text('概览数据未确认'), findsOneWidget);
      expect(find.text('今天没有课程'), findsNothing);

      await tester.pumpWidget(_host(const CoursesPage(data: OverviewData())));
      await tester.pumpAndSettle();
      expect(find.text('概览数据未确认'), findsOneWidget);
      expect(find.text('暂无课程'), findsNothing);
    },
  );

  testWidgets(
    'Learn overview cards render only a source-confirmed DTO view model',
    (tester) async {
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.binding.setSurfaceSize(const Size(1100, 900));
      const course = Course(
        startTime: '08:00',
        endTime: '09:35',
        title: '来自 Learn 真实课表 DTO',
        location: '六教 315',
        accent: Color(0xFF2D8D72),
      );
      const todo = TodoItem(title: '来自 Learn 真实作业 DTO', dueLabel: '今天 18:00');

      await tester.pumpWidget(
        _host(
          Column(
            children: [
              TodayCoursesCard(courses: const [course]),
              TodoCard(items: const [todo], completed: const [false]),
            ],
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('概览数据未确认'), findsNWidgets(2));
      expect(find.text(course.title), findsNothing);
      expect(find.text(todo.title), findsNothing);

      await tester.pumpWidget(
        _host(
          Column(
            children: [
              TodayCoursesCard(
                source: OverviewSource.live,
                courses: const [course],
              ),
              TodoCard(
                source: OverviewSource.live,
                items: const [todo],
                completed: const [false],
              ),
            ],
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text(course.title), findsOneWidget);
      expect(find.text(todo.title), findsOneWidget);
    },
  );

  testWidgets(
    'an authenticated empty Learn schedule remains an explicit empty result',
    (tester) async {
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.binding.setSurfaceSize(const Size(1100, 900));

      await tester.pumpWidget(
        _host(
          const SchedulePage(data: OverviewData(source: OverviewSource.live)),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('今天没有课程'), findsOneWidget);
      expect(find.text('概览数据未确认'), findsNothing);
    },
  );
}

Widget _host(Widget child) {
  return MaterialApp(
    theme: ShuimuliTheme.light(),
    home: FTheme(
      data: FTheme.neutral.light.desktop,
      platform: FPlatformVariant.macOS,
      child: child,
    ),
  );
}
