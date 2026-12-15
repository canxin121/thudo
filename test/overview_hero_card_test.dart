import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:thudo/features/overview/overview_data.dart';
import 'package:thudo/features/overview/overview_theme.dart';
import 'package:thudo/features/overview/widgets/overview_hero_card.dart';

Widget _host(
  Widget child, {
  double width = 720,
  Brightness brightness = Brightness.light,
}) {
  return MaterialApp(
    theme: ThemeData(
      useMaterial3: true,
      colorScheme: ColorScheme.fromSeed(
        seedColor: const Color(0xFF660874),
        brightness: brightness,
      ),
    ),
    home: Scaffold(
      body: Center(
        child: SizedBox(width: width, child: child),
      ),
    ),
  );
}

void main() {
  testWidgets(
    'renders upcoming course and first incomplete todo in populated state',
    (tester) async {
      final pastEnd = DateTime(2020, 1, 1, 9, 35);
      final futureEnd = DateTime(2099, 1, 1, 11, 30);

      final data = OverviewData(
        source: OverviewSource.live,
        courses: [
          Course(
            startTime: '08:00',
            endTime: '09:35',
            title: '高等微积分',
            location: '六教 6A101',
            accent: Colors.purple,
            endsAt: pastEnd,
          ),
          Course(
            startTime: '09:50',
            endTime: '11:30',
            title: '数据结构与算法',
            location: '三教 3102',
            accent: Colors.purple,
            endsAt: futureEnd,
          ),
        ],
        todos: const [
          TodoItem(title: '已提交的实验报告', dueLabel: '昨天'),
          TodoItem(
            title: '完成编译原理作业',
            dueLabel: '今晚 23:59',
            description: '网络学堂提交',
          ),
          TodoItem(title: '预约体育馆羽毛球场', dueLabel: '明天'),
        ],
      );

      await tester.pumpWidget(
        _host(
          OverviewHeroCard(
            data: data,
            todoCompletion: const [true, false, false],
          ),
        ),
      );

      expect(find.text('下一节课程'), findsOneWidget);
      expect(find.text('今日待上'), findsOneWidget);
      expect(find.text('数据结构与算法'), findsOneWidget);
      expect(find.text('09:50–11:30 · 三教 3102'), findsOneWidget);
      expect(find.text('高等微积分'), findsNothing);

      expect(find.text('近期焦点待办'), findsOneWidget);
      expect(find.text('剩余 2 项'), findsOneWidget);
      expect(find.text('完成编译原理作业'), findsOneWidget);
      expect(find.text('今晚 23:59 · 网络学堂提交'), findsOneWidget);

      final badgeText = tester.widget<Text>(find.text('剩余 2 项'));
      expect(
        badgeText.style?.fontFeatures,
        contains(const FontFeature.tabularFigures()),
      );
    },
  );

  testWidgets('renders empty-courses and all-completed-todos states', (
    tester,
  ) async {
    const data = OverviewData(
      source: OverviewSource.live,
      courses: [],
      todos: [
        TodoItem(title: '提交周报', dueLabel: '今天'),
        TodoItem(title: '整理课堂笔记', dueLabel: '明天'),
      ],
    );

    await tester.pumpWidget(
      _host(
        const OverviewHeroCard(
          data: data,
          todoCompletion: [true, true],
        ),
      ),
    );

    expect(find.text('今日无课'), findsOneWidget);
    expect(find.text('今日暂无课程安排'), findsOneWidget);
    expect(find.text('0 项待办'), findsOneWidget);
    expect(find.text('待办已全部完成'), findsOneWidget);
  });

  testWidgets('shows 今日已完课 when all courses today have ended', (
    tester,
  ) async {
    final data = OverviewData(
      source: OverviewSource.live,
      courses: [
        Course(
          startTime: '08:00',
          endTime: '09:35',
          title: '线性代数',
          location: '六教 6B202',
          accent: Colors.purple,
          endsAt: DateTime(2020, 1, 1, 9, 35),
        ),
      ],
      todos: const [],
    );

    await tester.pumpWidget(
      _host(
        OverviewHeroCard(data: data, todoCompletion: const []),
      ),
    );

    expect(find.text('今日已完课'), findsOneWidget);
    expect(find.text('今日课程已全部结束'), findsOneWidget);
    expect(find.text('待办已全部完成'), findsOneWidget);
  });

  testWidgets('renders compact loading placeholder when data.isLoading is true', (
    tester,
  ) async {
    await tester.pumpWidget(
      _host(
        const OverviewHeroCard(
          data: OverviewData.loading(),
          todoCompletion: [],
        ),
        brightness: Brightness.dark,
      ),
    );

    expect(find.byKey(OverviewHeroCard.loadingPlaceholderKey), findsOneWidget);
    expect(find.byKey(OverviewHeroCard.scheduleSlotKey), findsNothing);
    expect(find.byKey(OverviewHeroCard.todoSlotKey), findsNothing);
  });

  testWidgets('switches between side-by-side (>=600px) and stacked (<600px)', (
    tester,
  ) async {
    const data = OverviewData(
      source: OverviewSource.live,
      courses: [
        Course(
          startTime: '13:30',
          endTime: '15:05',
          title: '操作系统',
          location: '四教 4301',
          accent: Colors.purple,
        ),
      ],
      todos: [TodoItem(title: '阅读论文', dueLabel: '周五')],
    );

    // Wide layout (width >= 600px): side-by-side.
    await tester.pumpWidget(
      _host(
        const OverviewHeroCard(data: data, todoCompletion: [false]),
        width: 720,
      ),
    );

    final wideScheduleTopLeft = tester.getTopLeft(
      find.byKey(OverviewHeroCard.scheduleSlotKey),
    );
    final wideTodoTopLeft = tester.getTopLeft(
      find.byKey(OverviewHeroCard.todoSlotKey),
    );
    expect(wideTodoTopLeft.dy, equals(wideScheduleTopLeft.dy));
    expect(wideTodoTopLeft.dx, greaterThan(wideScheduleTopLeft.dx));

    // Narrow phone layout (width >= 320px): side-by-side two columns.
    await tester.pumpWidget(
      _host(
        const OverviewHeroCard(data: data, todoCompletion: [false]),
        width: 390,
      ),
    );

    final narrowScheduleTopLeft = tester.getTopLeft(
      find.byKey(OverviewHeroCard.scheduleSlotKey),
    );
    final narrowTodoTopLeft = tester.getTopLeft(
      find.byKey(OverviewHeroCard.todoSlotKey),
    );
    expect(narrowTodoTopLeft.dy, equals(narrowScheduleTopLeft.dy));
    expect(narrowTodoTopLeft.dx, greaterThan(narrowScheduleTopLeft.dx));

    // Ultra-narrow layout (width < 320px): stacked vertically.
    await tester.pumpWidget(
      _host(
        const OverviewHeroCard(data: data, todoCompletion: [false]),
        width: 300,
      ),
    );

    final ultraNarrowScheduleTopLeft = tester.getTopLeft(
      find.byKey(OverviewHeroCard.scheduleSlotKey),
    );
    final ultraNarrowTodoTopLeft = tester.getTopLeft(
      find.byKey(OverviewHeroCard.todoSlotKey),
    );
    expect(
      ultraNarrowTodoTopLeft.dy,
      greaterThan(ultraNarrowScheduleTopLeft.dy),
    );
    expect(
      ultraNarrowTodoTopLeft.dx,
      equals(ultraNarrowScheduleTopLeft.dx),
    );
  });

  testWidgets('invokes onOpenSchedule and onOpenTodos on tap', (tester) async {
    var scheduleTapped = 0;
    var todosTapped = 0;

    const data = OverviewData(
      source: OverviewSource.live,
      courses: [
        Course(
          startTime: '15:20',
          endTime: '16:55',
          title: '计算机网络',
          location: '六教 6A204',
          accent: Colors.purple,
        ),
      ],
      todos: [TodoItem(title: '准备小组展示', dueLabel: '周四')],
    );

    await tester.pumpWidget(
      _host(
        OverviewHeroCard(
          data: data,
          todoCompletion: const [false],
          onOpenSchedule: () => scheduleTapped++,
          onOpenTodos: () => todosTapped++,
        ),
      ),
    );

    await tester.tap(find.byKey(OverviewHeroCard.scheduleSlotKey));
    await tester.pump();
    expect(scheduleTapped, 1);
    expect(todosTapped, 0);

    await tester.tap(find.byKey(OverviewHeroCard.todoSlotKey));
    await tester.pumpAndSettle();
    expect(scheduleTapped, 1);
    expect(todosTapped, 1);
  });

  group('todo partitioning helpers', () {
    final now = DateTime.utc(2026, 10, 12, 12, 0);

    test(
      'isTodoOverdue flags strictly past incomplete items with confirmed deadlines',
      () {
        expect(
          isTodoOverdue(
            TodoItem(
              title: '已过期作业',
              dueLabel: '昨天',
              dueAtUtc: DateTime.utc(2026, 10, 12, 11, 59),
            ),
            now: now,
          ),
          isTrue,
        );
        expect(
          isTodoOverdue(
            TodoItem(
              title: '恰好此刻截止',
              dueLabel: '今天 20:00',
              dueAtUtc: now,
            ),
            now: now,
          ),
          isFalse,
        );
        expect(
          isTodoOverdue(
            TodoItem(
              title: '已完成但过期',
              dueLabel: '上周',
              dueAtUtc: DateTime.utc(2026, 10, 1),
              isCompleted: true,
            ),
            now: now,
          ),
          isFalse,
        );
        expect(
          isTodoOverdue(
            const TodoItem(title: '无截止时间', dueLabel: '未设置截止时间'),
            now: now,
          ),
          isFalse,
        );
      },
    );

    test(
      'partitionTodos sorts upcoming dated ASC then undated, overdue DESC, excluding completed',
      () {
        final items = [
          TodoItem(
            title: '很久以前过期',
            dueLabel: '9月1日',
            dueAtUtc: DateTime.utc(2026, 9, 1),
          ),
          const TodoItem(title: '无截止 1', dueLabel: '未设置截止时间'),
          TodoItem(
            title: '已完成项',
            dueLabel: '昨天',
            dueAtUtc: DateTime.utc(2026, 10, 11),
            isCompleted: true,
          ),
          TodoItem(
            title: '后天截止',
            dueLabel: '10月14日',
            dueAtUtc: DateTime.utc(2026, 10, 14),
          ),
          TodoItem(
            title: '刚刚过期',
            dueLabel: '昨天',
            dueAtUtc: DateTime.utc(2026, 10, 11, 23, 0),
          ),
          TodoItem(
            title: '今天稍晚截止',
            dueLabel: '今天 23:59',
            dueAtUtc: DateTime.utc(2026, 10, 12, 15, 59),
          ),
          const TodoItem(title: '无截止 2', dueLabel: '未设置截止时间'),
        ];

        final (:upcoming, :overdue) = partitionTodos(items, now: now);

        expect(
          upcoming.map((e) => e.title).toList(),
          ['今天稍晚截止', '后天截止', '无截止 1', '无截止 2'],
        );
        expect(
          overdue.map((e) => e.title).toList(),
          ['刚刚过期', '很久以前过期'],
        );
      },
    );
  });

  testWidgets(
    'hero prioritizes earliest upcoming todo over expired ones and shows red overdue badge',
    (tester) async {
      final now = DateTime.utc(2026, 10, 12, 10, 0);
      final data = OverviewData(
        source: OverviewSource.live,
        courses: const [],
        todos: [
          TodoItem(
            title: '三个月前过期实验',
            dueLabel: '7月10日 23:59',
            dueAtUtc: DateTime.utc(2026, 7, 10, 15, 59),
          ),
          TodoItem(
            title: '昨天过期习题',
            dueLabel: '昨天 23:59',
            dueAtUtc: DateTime.utc(2026, 10, 11, 15, 59),
          ),
          TodoItem(
            title: '下周论文汇报',
            dueLabel: '10月19日 18:00',
            dueAtUtc: DateTime.utc(2026, 10, 19, 10, 0),
          ),
          TodoItem(
            title: '今晚网络学堂作业',
            dueLabel: '今晚 23:59',
            dueAtUtc: DateTime.utc(2026, 10, 12, 15, 59),
            description: '课程：操作系统',
          ),
          const TodoItem(title: '长期阅读清单', dueLabel: '未设置截止时间'),
        ],
      );

      await tester.pumpWidget(
        _host(
          OverviewHeroCard(
            data: data,
            todoCompletion: const [false, false, false, false, false],
            now: now,
          ),
        ),
      );

      expect(find.text('今晚网络学堂作业'), findsOneWidget);
      expect(find.text('今晚 23:59 · 课程：操作系统'), findsOneWidget);
      expect(find.text('三个月前过期实验'), findsNothing);
      expect(find.text('昨天过期习题'), findsNothing);
      expect(find.text('剩余 3 项'), findsOneWidget);
      expect(find.byKey(OverviewHeroCard.overdueBadgeKey), findsOneWidget);
      expect(find.text('已过期 2'), findsOneWidget);

      final overdueText = tester.widget<Text>(find.text('已过期 2'));
      final context = tester.element(find.text('已过期 2'));
      expect(overdueText.style?.color, ThudoColors.of(context).danger);
      expect(overdueText.style?.fontWeight, FontWeight.w700);
      expect(
        overdueText.style?.fontFeatures,
        contains(const FontFeature.tabularFigures()),
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'hero shows no-upcoming copy and prominent red overdue count when all todos are expired',
    (tester) async {
      final now = DateTime.utc(2026, 10, 12, 10, 0);
      final data = OverviewData(
        source: OverviewSource.live,
        courses: const [],
        todos: [
          TodoItem(
            title: '早已过期的作业 A',
            dueLabel: '9月1日 23:59',
            dueAtUtc: DateTime.utc(2026, 9, 1, 15, 59),
          ),
          TodoItem(
            title: '昨天过期的作业 B',
            dueLabel: '昨天 18:00',
            dueAtUtc: DateTime.utc(2026, 10, 11, 10, 0),
          ),
          TodoItem(
            title: '已完成的历史作业',
            dueLabel: '8月1日 18:00',
            dueAtUtc: DateTime.utc(2026, 8, 1, 10, 0),
          ),
        ],
      );

      await tester.pumpWidget(
        _host(
          OverviewHeroCard(
            data: data,
            todoCompletion: const [false, false, true],
            now: now,
          ),
        ),
      );

      expect(find.text('暂无未过期待办'), findsOneWidget);
      expect(find.text('点击查看全部待办事项'), findsOneWidget);
      expect(find.text('早已过期的作业 A'), findsNothing);
      expect(find.text('昨天过期的作业 B'), findsNothing);
      expect(find.text('0 项待办'), findsNothing);
      expect(find.text('已过期 2'), findsOneWidget);

      final overdueText = tester.widget<Text>(find.text('已过期 2'));
      final context = tester.element(find.text('已过期 2'));
      expect(overdueText.style?.color, ThudoColors.of(context).danger);
      expect(overdueText.style?.fontWeight, FontWeight.w700);
      expect(
        overdueText.style?.fontFeatures,
        contains(const FontFeature.tabularFigures()),
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'hero with upcoming and overdue badges avoids overflow at narrow width and 1.8x text scale',
    (tester) async {
      final now = DateTime.utc(2026, 10, 12, 10, 0);
      final data = OverviewData(
        source: OverviewSource.live,
        courses: const [],
        todos: [
          TodoItem(
            title: '过期作业',
            dueLabel: '昨天',
            dueAtUtc: DateTime.utc(2026, 10, 11, 10, 0),
          ),
          TodoItem(
            title: '即将截止作业',
            dueLabel: '明天 23:59',
            dueAtUtc: DateTime.utc(2026, 10, 13, 15, 59),
          ),
        ],
      );

      for (final brightness in [Brightness.light, Brightness.dark]) {
        await tester.pumpWidget(
          MediaQuery(
            data: const MediaQueryData(textScaler: TextScaler.linear(1.8)),
            child: _host(
              OverviewHeroCard(
                data: data,
                todoCompletion: const [false, false],
                now: now,
              ),
              width: 300,
              brightness: brightness,
            ),
          ),
        );
        expect(find.text('剩余 1 项'), findsOneWidget);
        expect(find.text('已过期 1'), findsOneWidget);
        expect(tester.takeException(), isNull);
      }
    },
  );

  testWidgets(
    'hero promotes a cached course to 进行中 when wall-clock time advances into its window',
    (tester) async {
      // Class is 15:20–16:55 CST, loaded from cache earlier with isCurrent: false.
      final now = DateTime.utc(2026, 12, 15, 8, 0); // 16:00 CST
      final data = OverviewData(
        source: OverviewSource.cache,
        courses: [
          Course(
            startTime: '15:20',
            endTime: '16:55',
            title: '中国式现代化的理论与实践',
            location: '一教205',
            accent: const Color(0xFFB77724),
            isCurrent: false,
            endsAt: DateTime.utc(2026, 12, 15, 16, 55),
          ),
        ],
      );

      await tester.pumpWidget(
        _host(
          OverviewHeroCard(
            data: data,
            todoCompletion: const [],
            now: now,
          ),
          width: 720,
        ),
      );

      expect(find.text('中国式现代化的理论与实践'), findsOneWidget);
      expect(find.textContaining('进行中'), findsOneWidget);
      expect(find.text('今日待上'), findsNothing);
    },
  );
}
