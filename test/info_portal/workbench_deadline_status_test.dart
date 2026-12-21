import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:thudo/core/core.dart';
import 'package:thudo/features/info_portal/workbench_deadline_status.dart';
import 'package:thudo/features/overview/overview_data.dart';
import 'package:thudo/features/overview/widgets/campus_todos.dart';
import 'package:thudo/state/overview_controller.dart';
import 'package:thudo/state/thos_controller.dart';
import 'package:thudo/state/thukit_info_portal_controller.dart';
import 'package:thudo/state/thukit_registrar_controller.dart';
import 'package:thukit/info_portal.dart' as info_sdk;
import 'package:thukit/read.dart' show CacheFreshness, ReadCoverage, ReadMetadata, ReadResult, ReadSource;
import 'package:thukit/registrar_calendar.dart' as registrar_sdk;

int _bjMidnightMs(int year, int month, int day) => DateTime.utc(
  year,
  month,
  day,
  0,
  0,
).subtract(const Duration(hours: 8)).millisecondsSinceEpoch;

class _StaticOverviewController extends OverviewController {
  _StaticOverviewController(this._data);
  final OverviewData _data;
  @override
  Future<OverviewData> build() async => _data;
}

class _StaticThosPendingController extends ThosPendingController {
  @override
  Future<ThosPendingData> build() async => const ThosPendingData(
    items: [],
    reportedTodoCount: 0,
    source: 'live',
    status: 'ready',
    generatedAt: '2026-12-21T06:30:00Z',
    complete: true,
  );
}

class _StaticExamsController extends ThuKitExamsController {
  @override
  Future<ReadResult<registrar_sdk.ExamReport>> build() async => ReadResult(
    data: registrar_sdk.ExamReport(
      stage: registrar_sdk.AcademicStage.graduate,
      exams: const [],
    ),
    metadata: ReadMetadata(
      source: ReadSource.live,
      freshness: CacheFreshness.notApplicable,
      observedAt: DateTime.utc(2026, 12, 21, 6, 30),
      coverage: ReadCoverage.complete,
    ),
  );
}

void main() {
  final dec21Beijing = DateTime.utc(2026, 12, 21, 6, 30); // 14:30 Beijing

  group('resolveWorkbenchDeadlineStatus', () {
    test(
      'interval starting today shows in-progress remaining days, not due today',
      () {
        final d1 = info_sdk.InfoWorkbenchDeadline(
          id: 'plan',
          title: '研 个人培养计划维护',
          url: '/f/info/plan',
          contentText: '',
          daysRemaining: 0, // backend reported 0 because start == today
          datePrefix: '',
          dateSuffix: '',
          startAtMs: _bjMidnightMs(2026, 12, 21),
          deadlineMs: _bjMidnightMs(2026, 12, 25),
        );
        final s1 = resolveWorkbenchDeadlineStatus(d1, now: dec21Beijing);
        expect(s1.phase, WorkbenchDeadlinePhase.inProgress);
        expect(s1.days, 4);
        expect(s1.pillLabel, '进行中 · 剩 4 天');
        expect(s1.cardNumber, '4');
        expect(s1.cardUnit, '天后截止');
        expect(s1.tone, ThudoStatusTone.warning);

        final d2 = info_sdk.InfoWorkbenchDeadline(
          id: 'preselect',
          title: '26-27春 研究生预选',
          url: '/f/info/pre',
          contentText: '',
          daysRemaining: 0,
          datePrefix: '',
          dateSuffix: '',
          startAtMs: _bjMidnightMs(2026, 12, 21),
          deadlineMs: _bjMidnightMs(2026, 12, 24),
        );
        final s2 = resolveWorkbenchDeadlineStatus(d2, now: dec21Beijing);
        expect(s2.phase, WorkbenchDeadlinePhase.inProgress);
        expect(s2.days, 3);
        expect(s2.pillLabel, '进行中 · 剩 3 天');
      },
    );

    test('future interval shows days until start with info tone', () {
      final d = info_sdk.InfoWorkbenchDeadline(
        id: 'mainselect',
        title: '26-27春 研究生正选',
        url: '/f/info/main',
        contentText: '',
        daysRemaining: 3,
        datePrefix: '',
        dateSuffix: '',
        startAtMs: _bjMidnightMs(2026, 12, 24),
        deadlineMs: _bjMidnightMs(2026, 12, 25),
      );
      final s = resolveWorkbenchDeadlineStatus(d, now: dec21Beijing);
      expect(s.phase, WorkbenchDeadlinePhase.upcoming);
      expect(s.days, 3);
      expect(s.pillLabel, '3 天后开始');
      expect(s.cardNumber, '3');
      expect(s.cardUnit, '天后开始');
      expect(s.tone, ThudoStatusTone.info);
    });

    test('final day of interval shows due today with danger tone', () {
      final d = info_sdk.InfoWorkbenchDeadline(
        id: 'plan',
        title: '研 个人培养计划维护',
        url: '',
        contentText: '',
        daysRemaining: 0,
        datePrefix: '',
        dateSuffix: '',
        startAtMs: _bjMidnightMs(2026, 12, 21),
        deadlineMs: _bjMidnightMs(2026, 12, 25),
      );
      final s = resolveWorkbenchDeadlineStatus(
        d,
        now: DateTime.utc(2026, 12, 25, 2, 0),
      );
      expect(s.phase, WorkbenchDeadlinePhase.dueToday);
      expect(s.pillLabel, '今天截止');
      expect(s.tone, ThudoStatusTone.danger);
    });

    test('sorting places soonest-ending in-progress before upcoming starts', () {
      final plan = info_sdk.InfoWorkbenchDeadline(
        id: 'plan',
        title: '研 个人培养计划维护',
        url: '',
        contentText: '',
        daysRemaining: 0,
        datePrefix: '',
        dateSuffix: '',
        startAtMs: _bjMidnightMs(2026, 12, 21),
        deadlineMs: _bjMidnightMs(2026, 12, 25),
      );
      final pre = info_sdk.InfoWorkbenchDeadline(
        id: 'pre',
        title: '26-27春 研究生预选',
        url: '',
        contentText: '',
        daysRemaining: 0,
        datePrefix: '',
        dateSuffix: '',
        startAtMs: _bjMidnightMs(2026, 12, 21),
        deadlineMs: _bjMidnightMs(2026, 12, 24),
      );
      final main = info_sdk.InfoWorkbenchDeadline(
        id: 'main',
        title: '26-27春 研究生正选',
        url: '',
        contentText: '',
        daysRemaining: 3,
        datePrefix: '',
        dateSuffix: '',
        startAtMs: _bjMidnightMs(2026, 12, 24),
        deadlineMs: _bjMidnightMs(2026, 12, 25),
      );

      final list = [main, plan, pre]
        ..sort((a, b) => compareWorkbenchDeadlines(a, b, now: dec21Beijing));
      expect(list.map((e) => e.id).toList(), ['pre', 'plan', 'main']);
    });
  });

  testWidgets('countdown row trailing pills are vertically aligned', (
    tester,
  ) async {
    final deadlines = [
      info_sdk.InfoWorkbenchDeadline(
        id: 'plan',
        title: '研 个人培养计划维护',
        url: '/f/info/plan',
        contentText: '',
        daysRemaining: 0,
        datePrefix: '',
        dateSuffix: '',
        startAtMs: _bjMidnightMs(2026, 12, 21),
        deadlineMs: _bjMidnightMs(2026, 12, 25),
      ),
      info_sdk.InfoWorkbenchDeadline(
        id: 'main',
        title: '26-27春 研究生正选',
        url: '/f/info/main',
        contentText: '',
        daysRemaining: 3,
        datePrefix: '',
        dateSuffix: '',
        startAtMs: _bjMidnightMs(2026, 12, 24),
        deadlineMs: _bjMidnightMs(2026, 12, 25),
      ),
    ];

    final summary = info_sdk.InfoWorkbenchSummary(
      calendar: const info_sdk.InfoAcademicCalendarState(
        termCode: '2026-2027-1',
        termName: '2026-2027学年秋季学期',
        termNameEn: '2026-2027 Fall',
        weekLabel: '第15周',
        weekdayLabel: '星期一',
        date: '2026-12-21',
        dateLabel: '12月21日',
        termStartDate: '2026-09-14',
      ),
      totalTodoCount: 0,
      todoGroups: const [],
      unreadMessageCount: 0,
      recentUnreadMessages: const [],
      deadlines: deadlines,
      lastLoginTime: '',
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          overviewProvider.overrideWith(
            () => _StaticOverviewController(
              OverviewData(
                source: OverviewSource.live,
                freshness: OverviewFreshness.ready,
                generatedAt: dec21Beijing,
                todos: const [],
              ),
            ),
          ),
          thosPendingProvider.overrideWith(_StaticThosPendingController.new),
          thuKitExamsProvider.overrideWith(_StaticExamsController.new),
          infoWorkbenchSummaryProvider.overrideWith((ref) async => summary),
        ],
        child: MaterialApp(
          theme: ThudoTheme.dark(),
          home: FTheme(
            data: FTheme.neutral.dark.desktop,
            platform: FPlatformVariant.macOS,
            child: Scaffold(
              body: SingleChildScrollView(
                child: CampusTodoCard(
                  title: '待办事项',
                  preview: false,
                  now: dec21Beijing,
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('进行中 · 剩 4 天'), findsOneWidget);
    expect(find.text('3 天后开始'), findsOneWidget);
    expect(find.text('今天截止'), findsNothing);

    final rowFinder = find.byKey(
      const ValueKey<String>('campus-todo-countdown-plan'),
    );
    final pills = find.descendant(
      of: rowFinder,
      matching: find.byType(ThudoStatusPill),
    );
    expect(pills, findsNWidgets(2));
    final firstRect = tester.getRect(pills.at(0));
    final secondRect = tester.getRect(pills.at(1));
    expect(
      (firstRect.center.dy - secondRect.center.dy).abs(),
      lessThanOrEqualTo(0.5),
    );
    expect(
      (firstRect.height - secondRect.height).abs(),
      lessThanOrEqualTo(0.5),
    );
  });

  testWidgets(
    'ThudoStatusPill renders identical height across icon, CJK, digits, and variants',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: ThudoTheme.dark(),
          home: const Scaffold(
            body: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  key: ValueKey('compact-pills'),
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    ThudoStatusPill(label: '考试', compact: true),
                    SizedBox(width: 6),
                    ThudoStatusPill(
                      label: '进行中 · 剩 4 天',
                      icon: Icons.schedule_rounded,
                      tone: ThudoStatusTone.warning,
                      compact: true,
                    ),
                    SizedBox(width: 6),
                    ThudoStatusPill(
                      label: 'Rust',
                      variant: ThudoPillVariant.outlined,
                      compact: true,
                    ),
                  ],
                ),
                SizedBox(height: 12),
                Row(
                  key: ValueKey('normal-pills'),
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    ThudoStatusPill(label: '倒计时', tone: ThudoStatusTone.info),
                    SizedBox(width: 6),
                    ThudoStatusPill(
                      label: '2026-2027-1',
                      icon: Icons.calendar_today_outlined,
                      tone: ThudoStatusTone.neutral,
                    ),
                    SizedBox(width: 6),
                    ThudoStatusPill(
                      label: '12/15',
                      tone: ThudoStatusTone.primary,
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      );

      for (final rowKey in ['compact-pills', 'normal-pills']) {
        final pills = find.descendant(
          of: find.byKey(ValueKey(rowKey)),
          matching: find.byType(ThudoStatusPill),
        );
        expect(pills, findsNWidgets(3));
        final r0 = tester.getRect(pills.at(0));
        final r1 = tester.getRect(pills.at(1));
        final r2 = tester.getRect(pills.at(2));
        expect((r0.height - r1.height).abs(), lessThanOrEqualTo(0.5));
        expect((r0.height - r2.height).abs(), lessThanOrEqualTo(0.5));
        expect((r0.center.dy - r1.center.dy).abs(), lessThanOrEqualTo(0.5));
        expect((r0.center.dy - r2.center.dy).abs(), lessThanOrEqualTo(0.5));
      }
    },
  );
}
