import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:thudo/features/overview/overview_data.dart';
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

    // Narrow layout (width < 600px): stacked vertically.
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
    expect(narrowTodoTopLeft.dy, greaterThan(narrowScheduleTopLeft.dy));
    expect(narrowTodoTopLeft.dx, equals(narrowScheduleTopLeft.dx));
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
    await tester.pump();
    expect(scheduleTapped, 1);
    expect(todosTapped, 1);
  });
}
