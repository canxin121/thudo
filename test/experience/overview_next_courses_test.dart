import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:forui/forui.dart';
import 'package:thudo/core/core.dart';
import 'package:thudo/data/campus_clock.dart';
import 'package:thudo/data/experience_preferences.dart';
import 'package:thudo/features/overview/overview_data.dart';
import 'package:thudo/features/overview/overview_page.dart';
import 'package:thudo/features/overview/widgets/overview_cards.dart';
import 'package:thudo/features/overview/widgets/overview_hero_card.dart';
import 'package:thukit/thukit.dart' as sdk;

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
  List<Course> tomorrowCourses = const [],
  List<TodoItem> todos = const [],
  String? date,
  DashboardPreferences preferences = const DashboardPreferences(),
}) => _host(
  OverviewPage(
    data: OverviewData(
      source: OverviewSource.live,
      date: date,
      courses: courses,
      tomorrowCourses: tomorrowCourses,
      todos: todos,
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

  testWidgets('overview page omits the duplicated top hero card', (tester) async {
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.binding.setSurfaceSize(const Size(1200, 900));

    final now = DateTime.now();
    await tester.pumpWidget(
      _page(
        courses: [
          _course(
            title: '下午的课',
            endsAt: _wall(now.add(const Duration(hours: 2))),
          ),
        ],
        todos: const [
          TodoItem(title: '待办 1', dueLabel: '今天 23:59'),
          TodoItem(title: '待办 2', dueLabel: '明天 23:59'),
          TodoItem(title: '待办 3', dueLabel: '后天 23:59'),
          TodoItem(title: '待办 4', dueLabel: '下周'),
        ],
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(OverviewHeroCard), findsNothing);
    expect(find.text('待办 1'), findsOneWidget);
    expect(find.text('待办 3'), findsOneWidget);
    expect(find.text('待办 4'), findsNothing);
    expect(find.text('另有 1 项待办未展开'), findsOneWidget);
  });

  testWidgets(
    'courses card distinguishes today and tomorrow upcoming courses and caps visible items',
    (tester) async {
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.binding.setSurfaceSize(const Size(1200, 900));

      final now = DateTime.now();
      await tester.pumpWidget(
        _page(
          courses: [
            _course(
              title: '已上完的早课',
              endsAt: _wall(now.subtract(const Duration(hours: 2))),
            ),
            _course(
              title: '今天下午的课',
              endsAt: _wall(now.add(const Duration(hours: 2))),
            ),
          ],
          tomorrowCourses: [
            _course(
              title: '明天第一节课',
              endsAt: _wall(now.add(const Duration(days: 1, hours: 1))),
            ),
            _course(
              title: '明天第二节课',
              endsAt: _wall(now.add(const Duration(days: 1, hours: 3))),
            ),
            _course(
              title: '明天第三节课',
              endsAt: _wall(now.add(const Duration(days: 1, hours: 5))),
            ),
          ],
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('今明课程'), findsOneWidget);
      expect(find.text('已上完的早课'), findsNothing);
      expect(find.byKey(const Key('overview_courses_day_today')), findsOneWidget);
      expect(
        find.byKey(const Key('overview_courses_day_tomorrow')),
        findsOneWidget,
      );
      expect(find.text('今天下午的课'), findsOneWidget);
      expect(find.text('明天第一节课'), findsOneWidget);
      expect(find.text('明天第二节课'), findsOneWidget);
      expect(find.text('明天第三节课'), findsNothing);
      expect(find.text('另有 1 节课程未展开'), findsOneWidget);
    },
  );

  testWidgets(
    'shows tomorrow courses even when all of today courses have ended',
    (tester) async {
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.binding.setSurfaceSize(const Size(1200, 900));

      final now = DateTime.now();
      await tester.pumpWidget(
        _page(
          courses: [
            _course(
              title: '今天已结束的课',
              endsAt: _wall(now.subtract(const Duration(hours: 3))),
            ),
          ],
          tomorrowCourses: [
            _course(
              title: '明天早八',
              endsAt: _wall(now.add(const Duration(days: 1, hours: 2))),
            ),
          ],
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('今天已结束的课'), findsNothing);
      expect(find.text('今天的课程已结束'), findsNothing);
      expect(find.byKey(const Key('overview_courses_day_today')), findsNothing);
      expect(
        find.byKey(const Key('overview_courses_day_tomorrow')),
        findsOneWidget,
      );
      expect(find.text('明天早八'), findsOneWidget);
    },
  );

  test('tomorrowCoursesFromSemesterSchedule extracts and sorts tomorrow events', () {
    // 2026-10-19 14:00 campus wall clock -> tomorrow is 2026-10-20.
    final now = DateTime.utc(2026, 10, 19, 6);
    final schedule = sdk.SemesterSchedule(
      semester: '2026-2027-1',
      stage: sdk.AcademicStage.undergraduate,
      firstDay: '2026-09-14',
      lastDay: '2027-01-17',
      weekCount: 18,
      currentWeek: 6,
      events: [
        sdk.ScheduleEvent(
          title: '今天的课',
          kind: sdk.ScheduleEventKind.course,
          startsAtUtc: DateTime.utc(2026, 10, 19, 7, 20), // 15:20 CST
          endsAtUtc: DateTime.utc(2026, 10, 19, 8, 55),
          isAllDay: false,
          location: '一教205',
          description: null,
        ),
        sdk.ScheduleEvent(
          title: '明天下午课',
          kind: sdk.ScheduleEventKind.course,
          startsAtUtc: DateTime.utc(2026, 10, 20, 7, 20), // 15:20 CST
          endsAtUtc: DateTime.utc(2026, 10, 20, 8, 55),
          isAllDay: false,
          location: '六教6A201',
          description: null,
        ),
        sdk.ScheduleEvent(
          title: '明天早课',
          kind: sdk.ScheduleEventKind.course,
          startsAtUtc: DateTime.utc(2026, 10, 20, 0, 0), // 08:00 CST
          endsAtUtc: DateTime.utc(2026, 10, 20, 1, 35),
          isAllDay: false,
          location: '三教1101',
          description: null,
        ),
        sdk.ScheduleEvent(
          title: '明天晚课',
          kind: sdk.ScheduleEventKind.event,
          startsAtUtc: DateTime.utc(2026, 10, 20, 11, 20), // 19:20 CST
          endsAtUtc: DateTime.utc(2026, 10, 20, 12, 55),
          isAllDay: false,
          location: '四教4301',
          description: null,
        ),
        sdk.ScheduleEvent(
          title: '明天提醒',
          kind: sdk.ScheduleEventKind.reminder,
          startsAtUtc: DateTime.utc(2026, 10, 20, 4, 0),
          endsAtUtc: null,
          isAllDay: false,
          location: null,
          description: null,
        ),
      ],
    );

    final tomorrow = tomorrowCoursesFromSemesterSchedule(schedule, now: now);
    expect(tomorrow.map((c) => c.title), ['明天早课', '明天下午课', '明天晚课']);
    expect(tomorrow.first.startTime, '08:00');
    expect(tomorrow[1].startTime, '15:20');
    expect(tomorrow.last.startTime, '19:20');
  });
}
