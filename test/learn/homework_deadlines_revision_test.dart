import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:forui/forui.dart';
import 'package:thudo/core/core.dart';
import 'package:thudo/data/campus_runtime.dart';
import 'package:thudo/data/experience_preferences.dart';
import 'package:thudo/data/overview_repository.dart';
import 'package:thudo/features/overview/overview_data.dart';
import 'package:thudo/features/overview/overview_page.dart';
import 'package:thudo/features/overview/overview_theme.dart' as overview_theme;
import 'package:thudo/features/overview/widgets/campus_todos.dart';
import 'package:thudo/features/schedule/semester_schedule_page.dart';
import 'package:thudo/src/rust/api/campus.dart' as bridge;
import 'package:thudo/state/overview_controller.dart';
import 'package:thudo/state/thos_controller.dart';

import '../support/inspection_rendering.dart';

final _fixtureNow = DateTime.utc(2026, 10, 12);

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
                todosSection: CampusTodosSection(
                  onViewAll: () {},
                  now: _fixtureNow,
                ),
              ),
            ),
            fonts: fonts,
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('待办事项'), findsOneWidget);
        expect(find.text('截止 今天 18:00'), findsOneWidget);
        expect(find.textContaining('另有 6 项待办未展开'), findsOneWidget);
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
              children: [
                CampusTodosSection(
                  onViewAll: () => opened++,
                  now: _fixtureNow,
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('待办事项'), findsOneWidget);
      expect(find.text('课程作业'), findsNothing);
      expect(find.text('作业 8'), findsOneWidget);
      expect(find.text('服务大厅 1'), findsOneWidget);
      expect(find.byType(Checkbox), findsNothing);
      // Preview caps total visible todos to 3 so the overview card stays compact.
      expect(find.byIcon(Icons.assignment_outlined), findsNWidgets(3));
      expect(find.text('课程：线性代数'), findsWidgets);
      expect(find.text('截止 今天 18:00'), findsOneWidget);
      expect(find.text('下周实验报告'), findsNothing);
      expect(find.textContaining('另有 6 项待办未展开'), findsOneWidget);
      // Switching to the THOS filter reveals hall tasks with their workflow icon.
      await tester.tap(find.byKey(CampusTodoCard.filterChipKey(CampusTodoSourceFilter.thos)));
      await tester.pumpAndSettle();
      expect(find.byIcon(Icons.pending_actions_outlined), findsOneWidget);
      expect(find.text('在读证明申请'), findsOneWidget);
      await tester.tap(find.text('全部').first);
      await tester.pump(const Duration(milliseconds: 150));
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
      await tester.pumpWidget(_host(CampusTodosPage(now: _fixtureNow)));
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
              child: ListView(
                children: [CampusTodosSection(now: _fixtureNow)],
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
        'homework-todos-${size.width.toInt()}',
      );
    }

    await tester.binding.setSurfaceSize(const Size(320, 844));
    await tester.pumpWidget(
      _host(
        Scaffold(
          body: MediaQuery(
            data: const MediaQueryData(textScaler: TextScaler.linear(1.8)),
            child: ListView(
              children: [CampusTodosSection(now: _fixtureNow)],
            ),
          ),
        ),
        fonts: fonts,
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'preview lists only upcoming todos ordered soonest first and shows red expired count chip',
    (tester) async {
      var openedAll = 0;
      final mixedData = OverviewData(
        source: OverviewSource.live,
        generatedAt: _fixtureNow,
        todos: [
          for (var i = 0; i < 6; i++)
            TodoItem(
              title: '已过期历史作业 ${i + 1}',
              dueLabel: '9月${10 + i}日 23:59',
              dueAtUtc: DateTime.utc(2026, 9, 10 + i, 15, 59),
              description: '课程：旧课程',
            ),
          TodoItem(
            title: '较晚未过期作业',
            dueLabel: '10月18日 23:59',
            dueAtUtc: DateTime.utc(2026, 10, 18, 15, 59),
            description: '课程：操作系统',
          ),
          const TodoItem(
            title: '无截止日期阅读',
            dueLabel: '未设置截止时间',
            description: '课程：学术写作',
          ),
          TodoItem(
            title: '最近未过期作业',
            dueLabel: '今天 18:00',
            dueAtUtc: DateTime.utc(2026, 10, 12, 10, 0),
            description: '课程：编译原理',
          ),
        ],
      );

      await tester.pumpWidget(
        _host(
          Scaffold(
            body: ListView(
              children: [
                CampusTodoCard(
                  preview: true,
                  now: _fixtureNow,
                  onViewAll: () => openedAll++,
                ),
              ],
            ),
          ),
          reader: _reader(mixedData),
        ),
      );
      await tester.pumpAndSettle();

      // Upcoming homework rows appear ordered by earliest deadline, then undated.
      expect(find.text('最近未过期作业'), findsOneWidget);
      expect(find.text('较晚未过期作业'), findsOneWidget);
      expect(find.text('无截止日期阅读'), findsOneWidget);
      final soonestY = tester.getTopLeft(find.text('最近未过期作业')).dy;
      final laterY = tester.getTopLeft(find.text('较晚未过期作业')).dy;
      final undatedY = tester.getTopLeft(find.text('无截止日期阅读')).dy;
      expect(soonestY, lessThan(laterY));
      expect(laterY, lessThan(undatedY));

      // Expired rows are NEVER listed in preview mode.
      for (var i = 0; i < 6; i++) {
        expect(find.text('已过期历史作业 ${i + 1}'), findsNothing);
      }
      expect(find.byIcon(Icons.assignment_outlined), findsNWidgets(3));
      expect(find.text('作业 3'), findsOneWidget);
      expect(find.text('服务大厅 1'), findsOneWidget);
      // 3 upcoming homework + 1 hall = 4 total; compact preview shows 3 and hides 1.
      expect(find.textContaining('另有 1 项待办未展开'), findsOneWidget);

      // Red expired count chip is visible, styled with danger color, and tappable.
      final overdueFinder = find.text('已过期 6');
      expect(overdueFinder, findsOneWidget);
      final overdueText = tester.widget<Text>(overdueFinder);
      final context = tester.element(overdueFinder);
      expect(
        overdueText.style?.color,
        overview_theme.ThudoColors.of(context).danger,
      );
      expect(overdueText.style?.fontWeight, FontWeight.w700);
      expect(
        overdueText.style?.fontFeatures,
        contains(const FontFeature.tabularFigures()),
      );

      await tester.tap(overdueFinder);
      await tester.pump(const Duration(milliseconds: 150));
      expect(openedAll, 1);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'preview with all homework expired hides expired rows and shows compact red expired chip',
    (tester) async {
      var openedAll = 0;
      final allExpiredData = OverviewData(
        source: OverviewSource.live,
        generatedAt: _fixtureNow,
        todos: [
          TodoItem(
            title: '过期作业甲',
            dueLabel: '10月1日 23:59',
            dueAtUtc: DateTime.utc(2026, 10, 1, 15, 59),
          ),
          TodoItem(
            title: '过期作业乙',
            dueLabel: '10月5日 23:59',
            dueAtUtc: DateTime.utc(2026, 10, 5, 15, 59),
          ),
          TodoItem(
            title: '过期作业丙',
            dueLabel: '10月10日 23:59',
            dueAtUtc: DateTime.utc(2026, 10, 10, 15, 59),
          ),
        ],
      );

      await tester.pumpWidget(
        _host(
          Scaffold(
            body: ListView(
              children: [
                CampusTodoCard(
                  preview: true,
                  now: _fixtureNow,
                  onViewAll: () => openedAll++,
                ),
              ],
            ),
          ),
          reader: _reader(allExpiredData),
          hall: _EmptyHallTasks.new,
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('暂无待办'), findsNothing);
      expect(find.text('暂无未过期作业'), findsOneWidget);
      expect(find.text('过期作业甲'), findsNothing);
      expect(find.text('过期作业乙'), findsNothing);
      expect(find.text('过期作业丙'), findsNothing);
      expect(find.byIcon(Icons.assignment_outlined), findsNothing);

      final chipFinder = find.text('已过期 3');
      expect(chipFinder, findsOneWidget);
      final chipText = tester.widget<Text>(chipFinder);
      final context = tester.element(chipFinder);
      expect(
        chipText.style?.color,
        overview_theme.ThudoColors.of(context).danger,
      );
      expect(chipText.style?.fontWeight, FontWeight.w700);
      expect(
        chipText.style?.fontFeatures,
        contains(const FontFeature.tabularFigures()),
      );

      await tester.tap(chipFinder);
      await tester.pump(const Duration(milliseconds: 150));
      expect(openedAll, 1);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'full CampusTodosPage shows upcoming first and collapses expired items behind red count badge',
    (tester) async {
      final mixedData = OverviewData(
        source: OverviewSource.live,
        generatedAt: _fixtureNow,
        todos: [
          TodoItem(
            title: '较早过期作业',
            dueLabel: '9月15日 23:59',
            dueAtUtc: DateTime.utc(2026, 9, 15, 15, 59),
            description: '课程：高等微积分',
          ),
          TodoItem(
            title: '最近过期作业',
            dueLabel: '昨天 23:59',
            dueAtUtc: DateTime.utc(2026, 10, 11, 15, 59),
            description: '课程：线性代数',
          ),
          TodoItem(
            title: '本周待交作业',
            dueLabel: '10月15日 18:00',
            dueAtUtc: DateTime.utc(2026, 10, 15, 10, 0),
            description: '课程：数据结构',
          ),
        ],
      );

      await tester.pumpWidget(
        _host(
          CampusTodosPage(now: _fixtureNow),
          reader: _reader(mixedData),
        ),
      );
      await tester.pumpAndSettle();

      // Upcoming homework and hall task are shown immediately.
      expect(find.text('本周待交作业'), findsOneWidget);
      expect(find.text('在读证明申请'), findsOneWidget);

      // Expired section starts collapsed with red count badge.
      expect(find.text('已过期作业'), findsOneWidget);
      expect(find.text('最近过期作业'), findsNothing);
      expect(find.text('较早过期作业'), findsNothing);

      final sectionCountFinder = find.descendant(
        of: find.byKey(CampusTodoCard.overdueSectionCountKey),
        matching: find.text('2'),
      );
      expect(sectionCountFinder, findsOneWidget);
      final countText = tester.widget<Text>(sectionCountFinder);
      final countContext = tester.element(sectionCountFinder);
      expect(
        countText.style?.color,
        overview_theme.ThudoColors.of(countContext).danger,
      );
      expect(countText.style?.fontWeight, FontWeight.w700);
      expect(
        countText.style?.fontFeatures,
        contains(const FontFeature.tabularFigures()),
      );

      // Expanding reveals expired items ordered most recently expired first
      // with red overdue deadline labels.
      await tester.tap(find.byKey(CampusTodoCard.overdueSectionToggleKey));
      await tester.pumpAndSettle();

      expect(find.text('最近过期作业'), findsOneWidget);
      expect(find.text('较早过期作业'), findsOneWidget);
      final recentY = tester.getTopLeft(find.text('最近过期作业')).dy;
      final olderY = tester.getTopLeft(find.text('较早过期作业')).dy;
      expect(recentY, lessThan(olderY));

      expect(find.text('截止 昨天 23:59'), findsOneWidget);
      final overdueBadgeFinder = find.text('已过期');
      expect(overdueBadgeFinder, findsWidgets);
      final badgeText = tester.widget<Text>(overdueBadgeFinder.first);
      final badgeContext = tester.element(overdueBadgeFinder.first);
      expect(
        badgeText.style?.color,
        overview_theme.ThudoColors.of(badgeContext).danger,
      );

      // Tapping again collapses the expired section.
      await tester.tap(find.byKey(CampusTodoCard.overdueSectionToggleKey));
      await tester.pumpAndSettle();
      expect(find.text('最近过期作业'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'preview slicing footer counts only upcoming items and avoids overflow at 320px 1.8x scale',
    (tester) async {
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.binding.setSurfaceSize(const Size(320, 844));
      final data = OverviewData(
        source: OverviewSource.live,
        generatedAt: _fixtureNow,
        todos: [
          for (var i = 0; i < 4; i++)
            TodoItem(
              title: '过期项 ${i + 1}',
              dueLabel: '9月${i + 1}日 23:59',
              dueAtUtc: DateTime.utc(2026, 9, i + 1, 15, 59),
            ),
          for (var i = 0; i < 6; i++)
            TodoItem(
              title: '未过期项 ${i + 1}',
              dueLabel: '10月${13 + i}日 18:00',
              dueAtUtc: DateTime.utc(2026, 10, 13 + i, 10, 0),
            ),
        ],
      );

      await tester.pumpWidget(
        _host(
          Scaffold(
            body: MediaQuery(
              data: const MediaQueryData(textScaler: TextScaler.linear(1.8)),
              child: ListView(
                children: [
                  CampusTodoCard(
                    preview: true,
                    now: _fixtureNow,
                    onViewAll: () {},
                  ),
                ],
              ),
            ),
          ),
          reader: _reader(data),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('作业 6'), findsOneWidget);
      expect(find.text('服务大厅 1'), findsOneWidget);
      expect(find.text('已过期 4'), findsOneWidget);
      expect(find.textContaining('另有 4 项待办未展开'), findsOneWidget);
      expect(find.text('未过期项 6'), findsNothing);
      expect(find.text('过期项 1'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );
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
