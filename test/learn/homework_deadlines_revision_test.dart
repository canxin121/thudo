import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:forui/forui.dart';
import 'package:shuimuli/core/core.dart';
import 'package:shuimuli/data/campus_runtime.dart';
import 'package:shuimuli/data/experience_preferences.dart';
import 'package:shuimuli/data/overview_repository.dart';
import 'package:shuimuli/features/overview/overview_data.dart';
import 'package:shuimuli/features/overview/overview_page.dart';
import 'package:shuimuli/features/overview/widgets/campus_todos.dart';
import 'package:shuimuli/features/schedule/homework_week_deadlines.dart';
import 'package:shuimuli/features/schedule/semester_schedule_page.dart';
import 'package:shuimuli/src/rust/api/campus.dart' as bridge;
import 'package:shuimuli/state/overview_controller.dart';
import 'package:shuimuli/state/thos_controller.dart';

import '../support/inspection_rendering.dart';

void main() {
  testWidgets(
    'production overview composition keeps homework readable at phone width',
    (tester) async {
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final fonts = await loadInspectionFonts(tester);
      final data = await _repository().load();
      final boundary = GlobalKey();
      for (final width in [390.0, 1200.0]) {
        await tester.binding.setSurfaceSize(Size(width, 900));
        await tester.pumpWidget(
          _host(
            RepaintBoundary(
              key: boundary,
              child: OverviewPage(
                data: data,
                preferences: const DashboardPreferences(
                  autoRefresh: false,
                  preload: false,
                ),
                todosSection: CampusTodosSection(onViewAll: () {}),
              ),
            ),
            fonts: fonts,
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('课程作业'), findsOneWidget);
        expect(find.text('截止 今天 18:00'), findsOneWidget);
        expect(tester.takeException(), isNull);
        await captureInspection(
          tester,
          boundary,
          'homework-overview-${width.toInt()}',
        );
      }
    },
  );

  test(
    'all Rust assignment deadlines and course labels survive mapping',
    () async {
      final value = await _repository().load();
      expect(value.todos, hasLength(8));
      expect(value.pendingTodoCount, 8);
      expect(value.todos[6].title, '下周实验报告');
      expect(value.todos[6].description, '课程：大学物理');
      expect(value.todos[6].dueAtUtc, DateTime.utc(2026, 10, 19, 15, 59));
      expect(value.todos[6].dueLabel, '10月19日 23:59');
      expect(value.todos.last.dueAtUtc, isNull);
      expect(value.todos.last.dueLabel, '未设置截止时间');
      expect(
        value.withRefresh(refreshing: true).todos[6].dueAtUtc,
        value.todos[6].dueAtUtc,
      );
    },
  );

  test(
    'invalid assignment deadline remains an explicit repository failure',
    () async {
      await expectLater(
        _repository(invalidDeadline: true).load(),
        throwsA(
          isA<OverviewRepositoryException>().having(
            (error) => error.reason,
            'reason',
            OverviewRepositoryFailure.invalidPayload,
          ),
        ),
      );
    },
  );

  testWidgets('home shows course deadlines alongside service hall tasks', (
    tester,
  ) async {
    var opened = 0;
    await tester.pumpWidget(
      _host(
        Scaffold(
          body: ListView(
            children: [CampusTodosSection(onViewAll: () => opened++)],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('课程作业'), findsOneWidget);
    expect(find.text('课程：线性代数'), findsWidgets);
    expect(find.text('截止 今天 18:00'), findsOneWidget);
    expect(find.text('下周实验报告'), findsNothing);
    expect(find.textContaining('显示前 5 项，共 8 项'), findsOneWidget);
    await tester.tap(find.text('全部').first);
    expect(opened, 1);
    await tester.scrollUntilVisible(find.text('在读证明申请'), 250);
    expect(find.text('待我处理'), findsOneWidget);
    expect(find.text('在读证明申请'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'all todos page includes later deadlines and keeps hall navigation',
    (tester) async {
      await tester.pumpWidget(_host(const CampusTodosPage()));
      await tester.pumpAndSettle();
      expect(find.text('待办事项'), findsOneWidget);
      await tester.scrollUntilVisible(find.text('下周实验报告'), 240);
      expect(find.text('截止 10月19日 23:59'), findsOneWidget);
      expect(find.text('课程：大学物理'), findsOneWidget);
      await tester.scrollUntilVisible(find.text('全部'), 240);
      await tester.ensureVisible(find.text('全部'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('全部'));
      await tester.pumpAndSettle();
      expect(find.text('待我处理 · 网上服务大厅'), findsOneWidget);
      expect(find.text('在读证明申请'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('calendar dates use Beijing time at both week boundaries', (
    tester,
  ) async {
    final items = [
      _todo('上周日', DateTime.utc(2026, 10, 11, 15, 59, 59)),
      _todo('本周一零点', DateTime.utc(2026, 10, 11, 16)),
      _todo('本周日末', DateTime.utc(2026, 10, 18, 15, 59, 59)),
      _todo('下周一零点', DateTime.utc(2026, 10, 18, 16)),
      const TodoItem(title: '未定日期', dueLabel: '未设置截止时间'),
    ];
    await tester.pumpWidget(
      _host(
        Scaffold(
          body: _week(OverviewData(source: OverviewSource.live, todos: items)),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('本周作业截止 · 2 项'), findsOneWidget);
    expect(find.text('本周一零点'), findsOneWidget);
    expect(find.text('本周日末'), findsOneWidget);
    expect(find.text('10月12日 00:00 截止'), findsOneWidget);
    expect(find.text('10月18日 23:59 截止'), findsOneWidget);
    expect(find.text('上周日'), findsNothing);
    expect(find.text('下周一零点'), findsNothing);
    expect(find.text('未定日期'), findsNothing);
  });

  testWidgets(
    'unknown, partial and failed homework reads never show empty success',
    (tester) async {
      for (final data in [
        const OverviewData(),
        const OverviewData(
          source: OverviewSource.live,
          sectionErrors: OverviewSectionErrors(todos: '课程作业读取失败'),
        ),
      ]) {
        await tester.pumpWidget(_host(Scaffold(body: _week(data))));
        await tester.pumpAndSettle();
        expect(find.textContaining('作业截止日期暂时无法显示'), findsOneWidget);
        expect(find.text('本周暂无作业截止'), findsNothing);
        expect(find.text('本周作业截止 · 0 项'), findsNothing);
      }
      await tester.pumpWidget(
        _host(Scaffold(body: _week(const OverviewData.loading()))),
      );
      await tester.pump();
      expect(find.byType(LinearProgressIndicator), findsOneWidget);
      expect(find.text('本周暂无作业截止'), findsNothing);

      await tester.pumpWidget(
        _host(
          Scaffold(
            body: _week(const OverviewData.loading(), errorMessage: '服务暂不可用'),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('服务暂不可用'), findsOneWidget);
      expect(find.byType(LinearProgressIndicator), findsNothing);
    },
  );

  testWidgets(
    'verified empty and stale deadlines preserve their source state',
    (tester) async {
      await tester.pumpWidget(
        _host(
          Scaffold(
            body: _week(const OverviewData(source: OverviewSource.live)),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('本周暂无作业截止'), findsOneWidget);

      await tester.pumpWidget(
        _host(
          Scaffold(
            body: _week(
              OverviewData(
                source: OverviewSource.cache,
                freshness: OverviewFreshness.stale,
                generatedAt: DateTime.utc(2026, 10, 12),
                todos: [_todo('缓存的课程作业', DateTime.utc(2026, 10, 13, 12))],
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('缓存的课程作业'), findsOneWidget);
      expect(find.text('10月13日 20:00 截止'), findsOneWidget);
      expect(find.textContaining('本地缓存'), findsOneWidget);
      expect(find.textContaining('内容可能已有变化'), findsOneWidget);
    },
  );

  testWidgets(
    'changing calendar weeks shows later assignments without another read',
    (tester) async {
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.binding.setSurfaceSize(const Size(1200, 900));
      var reads = 0;
      final gateway = _ScheduleGateway();
      final reader = _repository(onRead: () => reads++);
      await tester.pumpWidget(
        _host(
          Scaffold(
            body: SemesterSchedulePage(
              gateway: gateway,
              deadlinesBuilder: (start, end) =>
                  HomeworkDeadlinesForWeek(firstDay: start, lastDay: end),
            ),
          ),
          reader: reader,
        ),
      );
      await tester.pumpAndSettle();
      expect(reads, 1);
      expect(gateway.reads, 1);
      expect(find.text('本周作业截止 · 6 项'), findsOneWidget);
      expect(find.text('下周实验报告'), findsNothing);
      await tester.tap(find.byKey(const ValueKey('schedule-week-2')));
      await tester.pumpAndSettle();
      expect(find.text('下周实验报告'), findsOneWidget);
      expect(find.text('10月19日 23:59 截止'), findsOneWidget);
      expect(find.text('本周作业截止 · 1 项'), findsOneWidget);
      expect(reads, 1);
      expect(gateway.reads, 1);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('home and calendar deadlines fit phone and desktop layouts', (
    tester,
  ) async {
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final fonts = await loadInspectionFonts(tester);
    final boundary = GlobalKey();
    final reader = _repository();
    final data = await reader.load();
    for (final size in [const Size(390, 844), const Size(1200, 900)]) {
      await tester.binding.setSurfaceSize(size);
      await tester.pumpWidget(
        _host(
          Scaffold(
            body: RepaintBoundary(
              key: boundary,
              child: ListView(children: const [CampusTodosSection()]),
            ),
          ),
          fonts: fonts,
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await captureInspection(
        tester,
        boundary,
        'homework-todos-${size.width.toInt()}',
      );

      await tester.pumpWidget(
        _host(
          Scaffold(
            body: RepaintBoundary(
              key: boundary,
              child: SemesterSchedulePage(
                gateway: _ScheduleGateway(),
                deadlinesBuilder: (start, end) => HomeworkWeekDeadlines(
                  data: data,
                  firstDay: start,
                  lastDay: end,
                  onViewAll: () {},
                ),
              ),
            ),
          ),
          fonts: fonts,
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await captureInspection(
        tester,
        boundary,
        'homework-calendar-${size.width.toInt()}',
      );
    }

    await tester.binding.setSurfaceSize(const Size(320, 844));
    await tester.pumpWidget(
      _host(
        Scaffold(
          body: MediaQuery(
            data: const MediaQueryData(textScaler: TextScaler.linear(1.8)),
            child: SemesterSchedulePage(
              gateway: _ScheduleGateway(),
              deadlinesBuilder: (start, end) => HomeworkWeekDeadlines(
                data: data,
                firstDay: start,
                lastDay: end,
                onViewAll: () {},
              ),
            ),
          ),
        ),
        fonts: fonts,
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}

OverviewRepository _repository({
  VoidCallback? onRead,
  bool invalidDeadline = false,
}) => OverviewRepository(
  clock: () => DateTime.utc(2026, 10, 12),
  loader: ({required date}) async {
    onRead?.call();
    return bridge.CampusOverviewFacadeDto(
      requestedDate: date,
      source: 'live',
      status: 'ready',
      overview: bridge.CampusOverviewDto(
        date: date,
        generatedAt: '2026-10-12T00:00:00Z',
        semester: '2026-2027-1',
        courseCount: 2,
        pendingTodoCount: 8,
        completedTodoCount: 0,
        todaySchedule: const [],
        upcomingTodos: [
          for (var index = 0; index < 8; index++)
            bridge.CampusTodoDto(
              id: 'assignment-$index',
              title: index == 6 ? '下周实验报告' : '习题 ${index + 1}',
              description: index == 6 ? '课程：大学物理' : '课程：线性代数',
              status: 'pending',
              priority: 'normal',
              dueAt: invalidDeadline
                  ? '2026-10-19T23:59:00'
                  : index == 7
                  ? null
                  : index == 6
                  ? '2026-10-19T23:59:00+08:00'
                  : '2026-10-${12 + index}T18:00:00+08:00',
              createdAt: '2026-10-01T00:00:00Z',
              updatedAt: '2026-10-01T00:00:00Z',
            ),
        ],
      ),
    );
  },
);

TodoItem _todo(String title, DateTime due) =>
    TodoItem(title: title, dueLabel: '来自已验证截止时间', dueAtUtc: due);

Widget _week(OverviewData data, {String? errorMessage}) =>
    HomeworkWeekDeadlines(
      data: data,
      firstDay: DateTime.utc(2026, 10, 12),
      lastDay: DateTime.utc(2026, 10, 18),
      errorMessage: errorMessage,
    );

class _HallTasks extends ThosPendingController {
  @override
  Future<ThosPending> build() async => const ThosPending(
    items: [
      ThosTask(
        id: 'hall-task',
        title: '在读证明申请',
        status: '待办理',
        node: '教务',
        date: '2026-10-12',
      ),
    ],
    reportedTodoCount: 1,
    complete: true,
    generatedAt: '2026-10-12T00:00:00Z',
    source: 'live',
    status: 'ready',
  );
}

class _ScheduleGateway implements SemesterScheduleRuntimeGateway {
  int reads = 0;

  @override
  Future<bridge.CampusSemesterScheduleDto> loadSemesterSchedule() async {
    reads++;
    return const bridge.CampusSemesterScheduleDto(
      semester: '2026-2027-1',
      stage: 'undergraduate',
      firstDay: '2026-10-12',
      lastDay: '2026-10-25',
      weekCount: 2,
      currentWeek: 1,
      generatedAt: '2026-10-12T00:00:00Z',
      source: 'live',
      status: 'ready',
      events: [
        bridge.CampusScheduleDto(
          id: 'class-1',
          title: '线性代数',
          kind: 'course',
          startsAt: '2026-10-12T08:00:00+08:00',
          endsAt: '2026-10-12T09:35:00+08:00',
          allDay: false,
          location: '六教 101',
        ),
      ],
    );
  }
}

Widget _host(Widget child, {OverviewReader? reader, bool fonts = false}) =>
    ProviderScope(
      overrides: [
        overviewRepositoryProvider.overrideWithValue(reader ?? _repository()),
        thosPendingProvider.overrideWith(_HallTasks.new),
      ],
      child: MaterialApp(
        theme: fonts ? inspectionMaterialTheme(true) : ShuimuliTheme.light(),
        builder: (context, child) => FTheme(
          data: FTheme.neutral.light.desktop,
          platform: FPlatformVariant.macOS,
          child: child!,
        ),
        home: child,
      ),
    );
