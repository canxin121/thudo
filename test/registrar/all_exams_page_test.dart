import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:thudo/core/core.dart';
import 'package:thudo/data/thukit_failure.dart';
import 'package:thudo/data/thukit_registrar_read.dart';
import 'package:thudo/features/registrar/all_exams_page.dart';
import 'package:thudo/state/thukit_registrar_controller.dart';
import 'package:thukit/read.dart' as provenance;
import 'package:thukit/registrar_calendar.dart' as sdk;

provenance.ReadMetadata _meta({
  provenance.ReadSource source = provenance.ReadSource.live,
  DateTime? observedAt,
}) => provenance.ReadMetadata(
  source: source,
  freshness: provenance.CacheFreshness.fresh,
  observedAt: observedAt ?? DateTime.utc(2026, 12, 18, 2, 0), // 10:00 CST
  coverage: provenance.ReadCoverage.complete,
);

class _FakeRegistrarRead implements ThuKitRegistrarRead {
  _FakeRegistrarRead({
    required this.onExams,
    required this.onSchedule,
  });

  Future<provenance.ReadResult<sdk.ExamReport>> Function() onExams;
  Future<provenance.ReadResult<sdk.SemesterSchedule>> Function() onSchedule;
  int examCalls = 0;
  int scheduleCalls = 0;

  @override
  Future<provenance.ReadResult<sdk.ExamReport>> exams({
    provenance.ReadPolicy policy = provenance.ReadPolicy.preferFreshCache,
  }) {
    examCalls++;
    return onExams();
  }

  @override
  Future<provenance.ReadResult<sdk.SemesterSchedule>> semesterSchedule({
    provenance.ReadPolicy policy = provenance.ReadPolicy.preferFreshCache,
  }) {
    scheduleCalls++;
    return onSchedule();
  }

  @override
  Future<provenance.ReadResult<sdk.GradeReport>> grades({
    sdk.GradeSource? source,
    provenance.ReadPolicy policy = provenance.ReadPolicy.preferFreshCache,
  }) =>
      throw UnimplementedError();

  @override
  Future<provenance.ReadResult<sdk.LearnTermCalendar>> learnTerms() =>
      throw UnimplementedError();

  @override
  Future<provenance.ReadResult<sdk.SchoolCalendarImage>> schoolCalendarImage({
    int? year,
    required sdk.SchoolCalendarSemester semester,
    required sdk.SchoolCalendarLanguage language,
  }) => throw UnimplementedError();
}

Future<void> _pumpAllExams(
  WidgetTester tester, {
  required ThuKitRegistrarRead fakeRead,
  required Widget child,
  bool settle = true,
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(1100, 900);
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  await tester.pumpWidget(
    ProviderScope(
      key: UniqueKey(),
      overrides: [
        thuKitRegistrarReadProvider.overrideWith((ref) async => fakeRead),
      ],
      child: MaterialApp(
        theme: ThudoTheme.light(),
        home: FTheme(
          data: FTheme.neutral.light.desktop,
          platform: FPlatformVariant.macOS,
          child: child,
        ),
      ),
    ),
  );
  if (settle) {
    await tester.pumpAndSettle();
  } else {
    await tester.pump();
  }
}

void main() {
  // Reference "now": 2026-12-18 10:00 Beijing time (02:00 UTC).
  final now = DateTime.utc(2026, 12, 18, 2, 0);

  group('aggregateUnifiedExams & deduplication', () {
    test(
      'deduplicates matching registrar and schedule exams by course+date+time and enriches seat',
      () {
        final examReport = provenance.ReadResult<sdk.ExamReport>(
          data: sdk.ExamReport(
            stage: sdk.AcademicStage.undergraduate,
            exams: const [
              sdk.Exam(
                courseCode: '10421054',
                courseSequence: '01',
                courseName: '线性代数',
                month: 12,
                day: 21,
                weekday: sdk.ExamWeekday.monday,
                scheduleLabel: '12月21日 08:00-10:00',
                location: '六教 6A201',
                department: '数学系',
                category: '期末',
                instructor: '张老师',
                headcount: 120,
              ),
              sdk.Exam(
                courseCode: '10421054',
                courseSequence: '01',
                courseName: '线性代数',
                month: 12,
                day: 21,
                weekday: sdk.ExamWeekday.monday,
                scheduleLabel: '12月21日 08:00-10:00',
                location: '六教 6A201',
                department: '数学系',
                category: '期末',
                instructor: '张老师',
                headcount: 120,
              ),
            ],
          ),
          metadata: _meta(),
        );

        final schedule = provenance.ReadResult<sdk.SemesterSchedule>(
          data: sdk.SemesterSchedule(
            semester: '2026-2027-1',
            stage: sdk.AcademicStage.undergraduate,
            firstDay: '2026-09-14',
            lastDay: '2027-01-17',
            weekCount: 16,
            currentWeek: 14,
            events: [
              // Duplicate of 线性代数 exam (with suffix and seat info).
              sdk.ScheduleEvent(
                title: '线性代数(期末考试)',
                kind: sdk.ScheduleEventKind.exam,
                startsAtUtc: DateTime.utc(2026, 12, 21, 0, 0), // 08:00 CST
                endsAtUtc: DateTime.utc(2026, 12, 21, 2, 0), // 10:00 CST
                isAllDay: false,
                location: '六教 6A201 座位号: A12',
                description: null,
              ),
              // Non-exam regular class should be ignored.
              sdk.ScheduleEvent(
                title: '高等微积分',
                kind: sdk.ScheduleEventKind.course,
                startsAtUtc: DateTime.utc(2026, 12, 19, 0, 0),
                endsAtUtc: DateTime.utc(2026, 12, 19, 1, 35),
                isAllDay: false,
                location: '三教 2102',
                description: null,
              ),
              // Graduate / schedule-only exam should be included.
              sdk.ScheduleEvent(
                title: '随机过程期末考试',
                kind: sdk.ScheduleEventKind.exam,
                startsAtUtc: DateTime.utc(2026, 12, 25, 6, 30), // 14:30 CST
                endsAtUtc: DateTime.utc(2026, 12, 25, 8, 30), // 16:30 CST
                isAllDay: false,
                location: '四教 4302',
                description: '座位 28',
              ),
            ],
          ),
          metadata: _meta(source: provenance.ReadSource.clientCache),
        );

        final items = aggregateUnifiedExams(
          examReport: examReport,
          semesterSchedule: schedule,
          now: now,
        );

        expect(items, hasLength(2));
        expect(items[0].courseName, '线性代数');
        expect(items[0].source, UnifiedExamSource.merged);
        expect(items[0].courseCode, '10421054');
        expect(items[0].seat, 'A12');
        expect(items[0].timeRange, '08:00-10:00');

        expect(items[1].courseName, '随机过程期末考试');
        expect(items[1].source, UnifiedExamSource.schedule);
        expect(items[1].seat, '28');
        expect(items[1].timeRange, '14:30-16:30');
      },
    );
  });

  group('AllExamsPage & AllExamsView widget tests', () {
    testWidgets(
      'supports upcoming/past filtering, search by course or location, and countdown rendering',
      (tester) async {
        final fakeRead = _FakeRegistrarRead(
          onExams: () async => provenance.ReadResult<sdk.ExamReport>(
            data: sdk.ExamReport(
              stage: sdk.AcademicStage.undergraduate,
              exams: const [
                // Past exam (3 days ago)
                sdk.Exam(
                  courseCode: '10420001',
                  courseSequence: '01',
                  courseName: '大学物理(1)',
                  month: 12,
                  day: 15,
                  weekday: sdk.ExamWeekday.tuesday,
                  scheduleLabel: '12月15日 08:00-10:00',
                  location: '一教 101',
                  department: '物理系',
                  category: '期末',
                  instructor: '李老师',
                  headcount: 80,
                ),
                // Upcoming exam in 3 days (Dec 21)
                sdk.Exam(
                  courseCode: '10421054',
                  courseSequence: '02',
                  courseName: '线性代数',
                  month: 12,
                  day: 21,
                  weekday: sdk.ExamWeekday.monday,
                  scheduleLabel: '12月21日 14:30-16:30',
                  location: '六教 6A201 座位 15',
                  department: '数学系',
                  category: '期末',
                  instructor: '王老师',
                  headcount: 110,
                ),
              ],
            ),
            metadata: _meta(
              source: provenance.ReadSource.live,
              observedAt: DateTime.utc(2026, 12, 18, 1, 55), // 5 mins ago
            ),
          ),
          onSchedule: () async => provenance.ReadResult<sdk.SemesterSchedule>(
            data: sdk.SemesterSchedule(
              semester: '2026-2027-1',
              stage: sdk.AcademicStage.undergraduate,
              firstDay: '2026-09-14',
              lastDay: '2027-01-17',
              weekCount: 16,
              currentWeek: 14,
              events: [
                // Duplicate of 线性代数 -> must be deduplicated!
                sdk.ScheduleEvent(
                  title: '线性代数(期末考试)',
                  kind: sdk.ScheduleEventKind.exam,
                  startsAtUtc: DateTime.utc(2026, 12, 21, 6, 30), // 14:30 CST
                  endsAtUtc: DateTime.utc(2026, 12, 21, 8, 30), // 16:30 CST
                  isAllDay: false,
                  location: '六教 6A201',
                  description: null,
                ),
                // Schedule-only graduate exam in 7 days (Dec 25)
                sdk.ScheduleEvent(
                  title: '机器学习期末考试',
                  kind: sdk.ScheduleEventKind.exam,
                  startsAtUtc: DateTime.utc(2026, 12, 25, 0, 0), // 08:00 CST
                  endsAtUtc: DateTime.utc(2026, 12, 25, 2, 0), // 10:00 CST
                  isAllDay: false,
                  location: '三教 2301',
                  description: '座位号：B08',
                ),
              ],
            ),
            metadata: _meta(
              source: provenance.ReadSource.clientCache,
              observedAt: DateTime.utc(2026, 12, 18, 1, 50), // 10 mins ago
            ),
          ),
        );

        await _pumpAllExams(
          tester,
          fakeRead: fakeRead,
          child: AllExamsPage(now: now),
        );

        // Standalone page title & summary header
        expect(find.text('全部考试'), findsOneWidget);
        expect(find.text('3'), findsOneWidget); // total deduplicated exams
        expect(find.text('2'), findsOneWidget); // upcoming count
        expect(find.text('距下场 3 天'), findsOneWidget);

        // All 3 deduplicated exams are shown
        expect(find.text('线性代数'), findsOneWidget);
        expect(find.text('机器学习期末考试'), findsOneWidget);
        expect(find.text('大学物理(1)'), findsOneWidget);

        // Card countdowns, seats, and single header relative freshness pill
        expect(find.text('距开考 3 天'), findsOneWidget);
        expect(find.text('距开考 7 天'), findsOneWidget);
        expect(find.text('座位 15'), findsOneWidget);
        expect(find.text('座位 B08'), findsOneWidget);
        expect(find.text('在线 5m 前'), findsOneWidget);

        // Filter: 即将到来
        await tester.tap(find.byKey(const ValueKey('all-exams-filter-upcoming')));
        await tester.pumpAndSettle();
        expect(find.text('线性代数'), findsOneWidget);
        expect(find.text('机器学习期末考试'), findsOneWidget);
        expect(find.text('大学物理(1)'), findsNothing);

        // Filter: 已结束
        await tester.tap(find.byKey(const ValueKey('all-exams-filter-past')));
        await tester.pumpAndSettle();
        expect(find.text('大学物理(1)'), findsOneWidget);
        expect(find.text('线性代数'), findsNothing);
        expect(find.text('机器学习期末考试'), findsNothing);

        // Back to 全部, then search by location
        await tester.tap(find.byKey(const ValueKey('all-exams-filter-all')));
        await tester.pumpAndSettle();
        await tester.enterText(find.byKey(AllExamsView.searchFieldKey), '三教');
        await tester.pumpAndSettle();
        expect(find.text('机器学习期末考试'), findsOneWidget);
        expect(find.text('线性代数'), findsNothing);
        expect(find.text('大学物理(1)'), findsNothing);

        // Search with no match -> empty filter state + clear button
        await tester.enterText(
          find.byKey(AllExamsView.searchFieldKey),
          '不存在的课程',
        );
        await tester.pumpAndSettle();
        expect(find.text('未找到匹配的考试'), findsOneWidget);

        await tester.tap(find.byKey(AllExamsView.clearFiltersButtonKey));
        await tester.pumpAndSettle();
        expect(find.text('线性代数'), findsOneWidget);
        expect(find.text('大学物理(1)'), findsOneWidget);
      },
    );

    testWidgets('renders 今日开考 pill when nearest exam is today', (
      tester,
    ) async {
      final fakeRead = _FakeRegistrarRead(
        onExams: () async => provenance.ReadResult<sdk.ExamReport>(
          data: sdk.ExamReport(
            stage: sdk.AcademicStage.undergraduate,
            exams: const [
              sdk.Exam(
                courseCode: '20240011',
                courseSequence: '01',
                courseName: '计算机网络',
                month: 12,
                day: 18,
                weekday: sdk.ExamWeekday.friday,
                scheduleLabel: '12月18日 14:30-16:30',
                location: '六教 6C102',
                department: '计算机系',
                category: '期末',
                instructor: null,
                headcount: null,
              ),
            ],
          ),
          metadata: _meta(observedAt: now),
        ),
        onSchedule: () async => provenance.ReadResult<sdk.SemesterSchedule>(
          data: sdk.SemesterSchedule(
            semester: '2026-2027-1',
            stage: sdk.AcademicStage.undergraduate,
            firstDay: '2026-09-14',
            lastDay: '2027-01-17',
            weekCount: 16,
            currentWeek: 14,
            events: const [],
          ),
          metadata: _meta(observedAt: now),
        ),
      );

      await _pumpAllExams(
        tester,
        fakeRead: fakeRead,
        child: Scaffold(body: AllExamsView(now: now)),
      );

      // Both summary header pill and card badge show 今日开考
      expect(find.text('今日开考'), findsNWidgets(2));
      expect(find.text('在线 刚刚'), findsOneWidget);
    });

    testWidgets(
      'shows error state with retry and disables refresh button while refreshing',
      (tester) async {
        var shouldFail = true;
        Completer<provenance.ReadResult<sdk.ExamReport>>? pendingExams;

        final fakeRead = _FakeRegistrarRead(
          onExams: () {
            if (shouldFail) {
              return Future<provenance.ReadResult<sdk.ExamReport>>.error(
                const ThuKitFailure(
                  service: 'registrar',
                  code: 'network_error',
                ),
              );
            }
            final completer = pendingExams;
            if (completer != null) return completer.future;
            return Future.value(
              provenance.ReadResult<sdk.ExamReport>(
                data: sdk.ExamReport(
                  stage: sdk.AcademicStage.undergraduate,
                  exams: const [],
                ),
                metadata: _meta(observedAt: now),
              ),
            );
          },
          onSchedule: () {
            if (shouldFail) {
              return Future<provenance.ReadResult<sdk.SemesterSchedule>>.error(
                const ThuKitFailure(
                  service: 'registrar',
                  code: 'network_error',
                ),
              );
            }
            return Future.value(
              provenance.ReadResult<sdk.SemesterSchedule>(
                data: sdk.SemesterSchedule(
                  semester: '2026-2027-1',
                  stage: sdk.AcademicStage.undergraduate,
                  firstDay: '2026-09-14',
                  lastDay: '2027-01-17',
                  weekCount: 16,
                  currentWeek: 14,
                  events: const [],
                ),
                metadata: _meta(observedAt: now),
              ),
            );
          },
        );

        await _pumpAllExams(
          tester,
          fakeRead: fakeRead,
          child: AllExamsPage(now: now),
        );

        expect(find.text('无法加载考试安排'), findsOneWidget);
        expect(find.byKey(AllExamsView.retryButtonKey), findsOneWidget);

        // Retry succeeds -> empty state
        shouldFail = false;
        await tester.tap(find.byKey(AllExamsView.retryButtonKey));
        await tester.pumpAndSettle();
        expect(find.text('暂无考试安排'), findsOneWidget);

        // Trigger refresh with pending completer -> button disabled & spinner shown
        pendingExams = Completer<provenance.ReadResult<sdk.ExamReport>>();
        await tester.tap(find.byKey(AllExamsPage.refreshButtonKey));
        await tester.pump();

        final refreshButton = tester.widget<ThudoIconButton>(
          find.byKey(AllExamsPage.refreshButtonKey),
        );
        expect(refreshButton.onPressed, isNull);
        expect(find.byKey(AllExamsPage.refreshLoadingKey), findsOneWidget);

        pendingExams.complete(
          provenance.ReadResult<sdk.ExamReport>(
            data: sdk.ExamReport(
              stage: sdk.AcademicStage.undergraduate,
              exams: const [],
            ),
            metadata: _meta(observedAt: now),
          ),
        );
        await tester.pumpAndSettle();

        final restoredButton = tester.widget<ThudoIconButton>(
          find.byKey(AllExamsPage.refreshButtonKey),
        );
        expect(restoredButton.onPressed, isNotNull);
        expect(find.byKey(AllExamsPage.refreshIconKey), findsOneWidget);
      },
    );

    testWidgets(
      'supports custom 考试安排 title for unified single-page entry',
      (tester) async {
        final fakeRead = _FakeRegistrarRead(
          onExams: () async => provenance.ReadResult<sdk.ExamReport>(
            data: sdk.ExamReport(
              stage: sdk.AcademicStage.undergraduate,
              exams: const [],
            ),
            metadata: _meta(observedAt: now),
          ),
          onSchedule: () async => provenance.ReadResult<sdk.SemesterSchedule>(
            data: sdk.SemesterSchedule(
              semester: '2026-2027-1',
              stage: sdk.AcademicStage.undergraduate,
              firstDay: '2026-09-14',
              lastDay: '2027-01-17',
              weekCount: 16,
              currentWeek: 14,
              events: const [],
            ),
            metadata: _meta(observedAt: now),
          ),
        );

        await _pumpAllExams(
          tester,
          fakeRead: fakeRead,
          child: AllExamsPage(now: now, title: '考试安排'),
        );

        expect(find.text('考试安排'), findsOneWidget);
        expect(find.byType(AllExamsView), findsOneWidget);
        expect(find.text('查看全部考试'), findsNothing);
      },
    );
  });
}
