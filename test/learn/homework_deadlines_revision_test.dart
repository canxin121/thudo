import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:forui/forui.dart';
import 'package:thudo/core/core.dart';
import 'package:thudo/data/campus_runtime.dart';
import 'package:thudo/data/experience_preferences.dart';
import 'package:thudo/data/overview_repository.dart';
import 'package:thudo/features/overview/overview_data.dart';
import 'package:thudo/features/overview/overview_page.dart';
import 'package:thudo/features/overview/widgets/campus_todos.dart';
import 'package:thudo/features/schedule/semester_schedule_page.dart';
import 'package:thudo/src/rust/api/campus.dart' as bridge;
import 'package:thudo/state/overview_controller.dart';
import 'package:thudo/state/thos_controller.dart';

import '../support/inspection_rendering.dart';

void main() {
  testWidgets(
    'production overview composition keeps merged todos readable at phone width',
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
        expect(find.text('待办事项'), findsOneWidget);
        expect(find.text('截止 今天 18:00'), findsOneWidget);
        expect(find.textContaining('作业显示前 5 项，共 8 项'), findsOneWidget);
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

  testWidgets(
    'home merges assignments and service hall tasks behind distinct icons',
    (tester) async {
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
      expect(find.text('待办事项'), findsOneWidget);
      expect(find.text('课程作业'), findsNothing);
      expect(find.text('待我处理'), findsNothing);
      expect(find.text('作业 8 项 · 服务大厅 1 项待处理'), findsOneWidget);
      expect(find.byType(Checkbox), findsNothing);
      // Assignments use the homework icon; hall tasks use their own workflow
      // icon so both sources stay visually distinguishable in one card.
      expect(find.byIcon(Icons.assignment_outlined), findsNWidgets(5));
      expect(find.byIcon(Icons.pending_actions_outlined), findsOneWidget);
      expect(find.text('课程：线性代数'), findsWidgets);
      expect(find.text('截止 今天 18:00'), findsOneWidget);
      expect(find.text('在读证明申请'), findsOneWidget);
      expect(find.text('下周实验报告'), findsNothing);
      expect(find.textContaining('作业显示前 5 项，共 8 项'), findsOneWidget);
      await tester.tap(find.text('全部').first);
      expect(opened, 1);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'source failures stay explicit instead of collapsing into an empty card',
    (tester) async {
      await tester.pumpWidget(
        _host(
          Scaffold(body: CampusTodoCard()),
          reader: _reader(
            const OverviewData(
              source: OverviewSource.live,
              sectionErrors: OverviewSectionErrors(todos: '课程作业读取失败'),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('课程作业读取失败'), findsOneWidget);
      expect(find.text('暂无待办'), findsNothing);
      expect(find.text('在读证明申请'), findsOneWidget);

      await tester.pumpWidget(
        _host(
          Scaffold(body: CampusTodoCard()),
          reader: _reader(const OverviewData()),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('概览数据未确认'), findsOneWidget);
      expect(find.text('暂无待办'), findsNothing);
    },
  );

  testWidgets('only a verified empty pair displays the empty state', (
    tester,
  ) async {
    await tester.pumpWidget(
      _host(
        Scaffold(body: CampusTodoCard()),
        reader: _reader(const OverviewData(source: OverviewSource.live)),
        hall: _EmptyHallTasks.new,
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('暂无待办'), findsOneWidget);
    expect(find.text('作业 0 项'), findsNothing);
    expect(find.byIcon(Icons.assignment_outlined), findsNothing);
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
      await tester.scrollUntilVisible(find.text('在读证明申请'), 240);
      await tester.ensureVisible(find.text('在读证明申请'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('在读证明申请'));
      await tester.pumpAndSettle();
      expect(find.text('待我处理 · 网上服务大厅'), findsOneWidget);
      expect(find.text('在读证明申请'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('semester schedule no longer renders weekly homework deadlines', (
    tester,
  ) async {
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.binding.setSurfaceSize(const Size(1200, 900));
    final gateway = _ScheduleGateway();
    await tester.pumpWidget(
      _host(Scaffold(body: SemesterSchedulePage(gateway: gateway))),
    );
    await tester.pumpAndSettle();
    expect(gateway.reads, 1);
    expect(find.text('线性代数'), findsOneWidget);
    expect(find.textContaining('作业截止'), findsNothing);
    expect(find.text('全部作业'), findsNothing);
    expect(find.byIcon(Icons.alarm_outlined), findsNothing);
    expect(find.byType(CampusTodoCard), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('merged todos fit phone and desktop layouts', (tester) async {
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final fonts = await loadInspectionFonts(tester);
    final boundary = GlobalKey();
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
    }

    await tester.binding.setSurfaceSize(const Size(320, 844));
    await tester.pumpWidget(
      _host(
        Scaffold(
          body: MediaQuery(
            data: const MediaQueryData(textScaler: TextScaler.linear(1.8)),
            child: ListView(children: const [CampusTodosSection()]),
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

class _FixedReader implements OverviewReader {
  const _FixedReader(this.data);

  final OverviewData data;

  @override
  Future<OverviewData?> loadCached() async => null;

  @override
  Future<OverviewData> load() async => data;

  @override
  Future<OverviewData> refresh() async => data;
}

OverviewReader _reader(OverviewData data) => _FixedReader(data);

class _HallTasks extends ThosPendingController {
  @override
  Future<ThosPending> build() async => const ThosPending(
    items: [
      ThosTask(
        id: 'hall-task',
        title: '在读证明申请',
        status: '待我处理',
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

class _EmptyHallTasks extends ThosPendingController {
  @override
  Future<ThosPending> build() async => const ThosPending(
    items: [],
    reportedTodoCount: 0,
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

Widget _host(
  Widget child, {
  OverviewReader? reader,
  ThosPendingController Function()? hall,
  bool fonts = false,
}) => ProviderScope(
  overrides: [
    overviewRepositoryProvider.overrideWithValue(reader ?? _repository()),
    thosPendingProvider.overrideWith(hall ?? _HallTasks.new),
  ],
  child: MaterialApp(
    theme: fonts ? inspectionMaterialTheme(true) : ThudoTheme.light(),
    builder: (context, child) => FTheme(
      data: FTheme.neutral.light.desktop,
      platform: FPlatformVariant.macOS,
      child: child!,
    ),
    home: child,
  ),
);
