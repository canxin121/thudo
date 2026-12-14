import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:forui/forui.dart';
import 'package:thudo/core/core.dart';
import 'package:thudo/data/campus_clock.dart';
import 'package:thudo/data/experience_preferences.dart';
import 'package:thudo/features/overview/overview_data.dart';
import 'package:thudo/features/overview/overview_page.dart';
import 'package:thudo/features/overview/widgets/overview_cards.dart';

const _accent = Color(0xFF2D8D72);

Course _course({
  required String title,
  required DateTime endsAt,
  bool isCurrent = false,
}) => Course(
  startTime: '08:00',
  endTime: '09:35',
  title: title,
  location: '一教 101',
  accent: _accent,
  isCurrent: isCurrent,
  endsAt: endsAt,
);

/// Campus wall-clock reading, the same shape the runtime publishes.
DateTime _wall(DateTime instant) => campusWallTime(instant);

Widget _host(Widget child) => MaterialApp(
  theme: ThudoTheme.light(),
  home: FTheme(
    data: FTheme.neutral.light.desktop,
    platform: .macOS,
    child: child,
  ),
);

Widget _page({
  required List<Course> courses,
  String? date,
  DashboardPreferences preferences = const DashboardPreferences(),
}) => _host(
  OverviewPage(
    data: OverviewData(
      source: OverviewSource.live,
      date: date,
      courses: courses,
    ),
    preferences: preferences,
  ),
);

void main() {
  group('upcoming courses', () {
    // 2026-10-19 14:00 campus wall clock.
    final now = DateTime.utc(2026, 10, 19, 6);
    DateTime at(int hour, [int minute = 0]) =>
        DateTime.utc(2026, 10, 19, hour, minute);

    test('keeps the running course and the ones still ahead', () {
      final courses = [
        _course(title: '早课', endsAt: at(11)),
        _course(title: '正在上的课', endsAt: at(14, 30), isCurrent: true),
        _course(title: '晚课', endsAt: at(16)),
      ];

      expect(upcomingCourses(courses, now: now).map((c) => c.title), [
        '正在上的课',
        '晚课',
      ]);
    });

    test('a course ending exactly now counts as finished', () {
      final courses = [
        _course(title: '刚好下课', endsAt: at(14)),
        _course(title: '接着上', endsAt: at(15)),
      ];

      expect(upcomingCourses(courses, now: now).map((c) => c.title), ['接着上']);
    });

    test('an unconfirmed end keeps the course visible', () {
      const unknown = Course(
        startTime: '08:00',
        endTime: '待确认',
        title: '边界未确认',
        location: '待确认地点',
        accent: _accent,
      );

      expect(upcomingCourses([unknown], now: now).single.title, '边界未确认');
    });

    test('keeps the payload order instead of sorting on its own', () {
      final courses = [
        _course(title: '晚课', endsAt: at(17)),
        _course(title: '早课', endsAt: at(15, 30)),
      ];

      expect(upcomingCourses(courses, now: now).map((c) => c.title), [
        '晚课',
        '早课',
      ]);
    });
  });

  testWidgets('the home card drops the courses that already ended', (
    tester,
  ) async {
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.binding.setSurfaceSize(const Size(1200, 900));

    final now = DateTime.now();
    await tester.pumpWidget(
      _page(
        courses: [
          _course(
            title: '已经结束的课',
            endsAt: _wall(now.subtract(const Duration(hours: 2))),
          ),
          _course(
            title: '正在上的课',
            endsAt: _wall(now.add(const Duration(minutes: 40))),
            isCurrent: true,
          ),
          _course(
            title: '还没上的课',
            endsAt: _wall(now.add(const Duration(hours: 3))),
          ),
        ],
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('已经结束的课'), findsNothing);
    expect(find.descendant(of: find.byType(TodayCoursesCard), matching: find.text('正在上的课')), findsOneWidget);
    expect(find.text('还没上的课'), findsOneWidget);
    expect(find.text('今天的课程已结束'), findsNothing);
  });

  testWidgets('a day whose courses are all over says so', (tester) async {
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.binding.setSurfaceSize(const Size(1200, 900));

    final now = DateTime.now();
    await tester.pumpWidget(
      _page(
        courses: [
          _course(
            title: '上午的课',
            endsAt: _wall(now.subtract(const Duration(hours: 4))),
          ),
        ],
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('上午的课'), findsNothing);
    expect(find.text('今天的课程已结束'), findsOneWidget);
    expect(find.text('今天没有课程'), findsNothing);
  });

  testWidgets('a day without any course keeps the empty wording', (
    tester,
  ) async {
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.binding.setSurfaceSize(const Size(1200, 900));

    await tester.pumpWidget(_page(courses: const []));
    await tester.pumpAndSettle();

    expect(find.text('今天没有课程'), findsOneWidget);
    expect(find.text('今天的课程已结束'), findsNothing);
  });

  testWidgets('a historical record still lists the courses it had', (
    tester,
  ) async {
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.binding.setSurfaceSize(const Size(1200, 900));

    final now = DateTime.now();
    final yesterday = campusDate(now.subtract(const Duration(days: 1)));
    await tester.pumpWidget(
      _page(
        date: yesterday,
        courses: [
          _course(
            title: '昨天上午的课',
            endsAt: _wall(now.subtract(const Duration(hours: 29))),
          ),
        ],
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('$yesterday 课程记录'), findsOneWidget);
    expect(find.text('昨天上午的课'), findsOneWidget);
  });

  testWidgets('a finished course never uses up a compact slot', (tester) async {
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.binding.setSurfaceSize(const Size(1200, 900));

    final now = DateTime.now();
    Course upcoming(String title, int hours) => _course(
      title: title,
      endsAt: _wall(now.add(Duration(hours: hours + 1))),
    );
    await tester.pumpWidget(
      _page(
        preferences: const DashboardPreferences(compact: true),
        courses: [
          _course(
            title: '已经结束的课',
            endsAt: _wall(now.subtract(const Duration(hours: 2))),
          ),
          upcoming('第一门', 2),
          upcoming('第二门', 4),
          upcoming('第三门', 6),
          upcoming('第四门', 8),
        ],
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('已经结束的课'), findsNothing);
    expect(find.descendant(of: find.byType(TodayCoursesCard), matching: find.text('第一门')), findsOneWidget);
    expect(find.text('第二门'), findsOneWidget);
    expect(find.text('第三门'), findsOneWidget);
    expect(find.text('第四门'), findsNothing);
  });
}
