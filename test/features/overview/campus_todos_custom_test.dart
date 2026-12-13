import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:thudo/core/core.dart';
import 'package:thudo/data/campus_runtime.dart';
import 'package:thudo/features/overview/overview_data.dart';
import 'package:thudo/features/overview/widgets/campus_todos.dart';
import 'package:thudo/state/overview_controller.dart';
import 'package:thudo/state/thos_controller.dart';

class _MemoryCustomTodoStore implements CustomTodoStore {
  List<CustomTodoItem> items = const [];

  @override
  Future<List<CustomTodoItem>> load() async => items;

  @override
  Future<void> save(List<CustomTodoItem> next) async {
    items = List.unmodifiable(next);
  }
}

class _StaticOverviewController extends OverviewController {
  _StaticOverviewController(this._data);
  final OverviewData _data;

  @override
  Future<OverviewData> build() async => _data;

  @override
  Future<void> refresh({bool force = false}) async {}
}

class _StaticThosPendingController extends ThosPendingController {
  _StaticThosPendingController(this._pending);
  final ThosPending _pending;

  @override
  Future<ThosPending> build() async => _pending;

  @override
  Future<void> refresh() async {}
}

void main() {
  group('CustomTodosController & FileCustomTodoStore', () {
    late Directory tempDir;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('thudo_custom_todos_');
    });

    tearDown(() async {
      if (await tempDir.exists()) {
        await tempDir.delete(recursive: true);
      }
    });

    test('persists add, toggleCompleted, and remove across reloads', () async {
      final store = FileCustomTodoStore(
        supportDirectoryProvider: () async => tempDir,
      );
      final c1 = ProviderContainer(
        overrides: [customTodoStoreProvider.overrideWithValue(store)],
      );
      addTearDown(c1.dispose);

      final item = await c1
          .read(customTodosProvider.notifier)
          .add(
            title: '提交实验室安全承诺书',
            dueAt: DateTime(2026, 12, 20, 23, 59),
            note: '东主楼 10 区前台',
            now: DateTime(2026, 12, 13, 11, 0),
          );
      expect(c1.read(customTodosProvider), hasLength(1));
      expect(item.completed, isFalse);

      await c1.read(customTodosProvider.notifier).toggleCompleted(item.id);
      expect(c1.read(customTodosProvider).single.completed, isTrue);

      final c2 = ProviderContainer(
        overrides: [customTodoStoreProvider.overrideWithValue(store)],
      );
      addTearDown(c2.dispose);
      await c2.read(customTodosProvider.notifier).reload();
      expect(c2.read(customTodosProvider), hasLength(1));
      expect(c2.read(customTodosProvider).single.title, '提交实验室安全承诺书');
      expect(c2.read(customTodosProvider).single.note, '东主楼 10 区前台');
      expect(c2.read(customTodosProvider).single.completed, isTrue);

      await c2.read(customTodosProvider.notifier).remove(item.id);
      expect(c2.read(customTodosProvider), isEmpty);
      expect(await store.load(), isEmpty);
    });
  });

  group('CampusTodoCard & CampusTodosPage custom todos + source filter', () {
    OverviewData sampleOverview() => OverviewData(
      source: OverviewSource.live,
      generatedAt: DateTime.utc(2026, 12, 13, 3, 0),
      todos: [
        TodoItem(
          title: '线性代数作业 5',
          description: '课程：线性代数',
          dueLabel: '12月15日 23:59',
          dueAtUtc: DateTime.utc(2026, 12, 15, 15, 59),
        ),
      ],
    );

    ThosPending sampleThos() => const ThosPending(
      items: [
        ThosTask(
          id: 'thos-1',
          title: '在读证明审批',
          status: '待处理',
          node: '教务审核',
          date: '2026-12-13 10:00',
        ),
      ],
      reportedTodoCount: 1,
      source: 'live',
      status: 'ready',
      generatedAt: '2026-12-13T03:00:00Z',
      complete: true,
    );

    testWidgets(
      'creates custom todo via AlertDialog, toggles, filters sources, and deletes',
      (tester) async {
        final store = _MemoryCustomTodoStore();
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              customTodoStoreProvider.overrideWithValue(store),
              overviewProvider.overrideWith(
                () => _StaticOverviewController(sampleOverview()),
              ),
              thosPendingProvider.overrideWith(
                () => _StaticThosPendingController(sampleThos()),
              ),
            ],
            child: MaterialApp(
              theme: ThudoTheme.light(),
              home: Scaffold(
                body: SingleChildScrollView(
                  child: CampusTodoCard(
                    now: DateTime(2026, 12, 13, 11, 0),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Initially shows homework + THOS.
        expect(find.text('线性代数作业 5'), findsOneWidget);
        expect(find.text('在读证明审批'), findsOneWidget);
        expect(find.byType(ThudoCheckbox), findsNothing);

        // Open AlertDialog via 新建待办 button.
        await tester.tap(find.byKey(CampusTodoCard.addCustomTodoButtonKey));
        await tester.pumpAndSettle();
        expect(find.byType(ThudoDialog), findsOneWidget);

        // Empty title validation.
        await tester.tap(find.byKey(CampusTodoCard.customTodoSubmitButtonKey));
        await tester.pumpAndSettle();
        expect(find.text('请输入待办标题'), findsOneWidget);

        // Fill title and note, save.
        await tester.enterText(
          find.byKey(CampusTodoCard.customTodoTitleFieldKey),
          '预约体育馆羽毛球场',
        );
        await tester.enterText(
          find.byKey(CampusTodoCard.customTodoNoteFieldKey),
          '气膜馆 2 号场',
        );
        await tester.tap(find.byKey(CampusTodoCard.customTodoSubmitButtonKey));
        await tester.pumpAndSettle();

        expect(find.text('预约体育馆羽毛球场'), findsOneWidget);
        expect(find.text('气膜馆 2 号场'), findsOneWidget);
        expect(find.byType(ThudoCheckbox), findsOneWidget);

        // Filter: 学堂作业
        await tester.tap(
          find.byKey(
            CampusTodoCard.filterChipKey(CampusTodoSourceFilter.homework),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('线性代数作业 5'), findsOneWidget);
        expect(find.text('在读证明审批'), findsNothing);
        expect(find.text('预约体育馆羽毛球场'), findsNothing);

        // Filter: THOS
        await tester.tap(
          find.byKey(CampusTodoCard.filterChipKey(CampusTodoSourceFilter.thos)),
        );
        await tester.pumpAndSettle();
        expect(find.text('在读证明审批'), findsOneWidget);
        expect(find.text('线性代数作业 5'), findsNothing);
        expect(find.text('预约体育馆羽毛球场'), findsNothing);

        // Filter: 自定义
        await tester.tap(
          find.byKey(
            CampusTodoCard.filterChipKey(CampusTodoSourceFilter.custom),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('预约体育馆羽毛球场'), findsOneWidget);
        expect(find.text('线性代数作业 5'), findsNothing);
        expect(find.text('在读证明审批'), findsNothing);

        // Toggle completion and verify persistence.
        await tester.tap(find.byType(ThudoCheckbox));
        await tester.pumpAndSettle();
        expect(store.items.single.completed, isTrue);

        // Delete custom todo and verify empty state.
        await tester.tap(find.byIcon(Icons.delete_outline));
        await tester.pumpAndSettle();
        expect(find.text('预约体育馆羽毛球场'), findsNothing);
        expect(find.text('暂无自定义待办'), findsOneWidget);
        expect(store.items, isEmpty);
      },
    );

    testWidgets('CampusTodosPage provides AppBar 新建待办 button with AlertDialog', (
      tester,
    ) async {
      final store = _MemoryCustomTodoStore();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            customTodoStoreProvider.overrideWithValue(store),
            overviewProvider.overrideWith(
              () => _StaticOverviewController(
                const OverviewData(source: OverviewSource.live),
              ),
            ),
            thosPendingProvider.overrideWith(
              () => _StaticThosPendingController(
                const ThosPending(
                  items: [],
                  reportedTodoCount: 0,
                  source: 'live',
                  status: 'ready',
                  generatedAt: '2026-12-13T03:00:00Z',
                  complete: true,
                ),
              ),
            ),
          ],
          child: MaterialApp(
            theme: ThudoTheme.light(),
            home: CampusTodosPage(now: DateTime(2026, 12, 13, 11, 0)),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(CampusTodosPage.pageAddCustomTodoButtonKey));
      await tester.pumpAndSettle();
      expect(find.byType(ThudoDialog), findsOneWidget);

      await tester.enterText(
        find.byKey(CampusTodoCard.customTodoTitleFieldKey),
        '打印成绩单',
      );
      await tester.tap(find.byKey(CampusTodoCard.customTodoSubmitButtonKey));
      await tester.pumpAndSettle();

      expect(find.text('打印成绩单'), findsOneWidget);
      expect(store.items.single.title, '打印成绩单');
    });

    testWidgets('empty preview CampusTodoCard stays compact (< 130px)', (
      tester,
    ) async {
      final store = _MemoryCustomTodoStore();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            customTodoStoreProvider.overrideWithValue(store),
            overviewProvider.overrideWith(
              () => _StaticOverviewController(
                const OverviewData(source: OverviewSource.live),
              ),
            ),
            thosPendingProvider.overrideWith(
              () => _StaticThosPendingController(
                const ThosPending(
                  items: [],
                  reportedTodoCount: 0,
                  source: 'live',
                  status: 'ready',
                  generatedAt: '2026-12-13T03:00:00Z',
                  complete: true,
                ),
              ),
            ),
          ],
          child: MaterialApp(
            theme: ThudoTheme.light(),
            home: const Scaffold(
              body: SizedBox(
                width: 400,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [CampusTodoCard()],
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final rect = tester.getRect(find.byType(CampusTodoCard));
      expect(rect.height, lessThan(130));
      expect(find.text('暂无待办'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
