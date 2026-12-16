import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:forui/forui.dart';
import 'package:thudo/core/core.dart';
import 'package:thudo/core/service_data_sync.dart';
import 'package:thudo/data/campus_runtime.dart';
import 'package:thudo/data/experience_preferences.dart';
import 'package:thudo/features/overview/overview_data.dart';
import 'package:thudo/features/overview/overview_page.dart';
import 'package:thudo/features/overview/widgets/campus_todos.dart';
import 'package:thudo/features/thos/thos_pending.dart';
import 'package:thudo/state/campus_auth_controller.dart';
import 'package:thudo/state/thos_controller.dart';

ThosPending result({int count = 7, bool complete = true, String? error}) =>
    ThosPending(
      items: List.generate(
        count,
        (i) => ThosTask(
          id: 'task-$i',
          title: '大厅事项 $i',
          status: i == 1 ? '退回修改' : '待我处理',
          node: '本人确认',
          date: '2026-09-23',
          progress: i == 1 ? null : 50,
        ),
      ),
      reportedTodoCount: count,
      complete: complete,
      generatedAt: '2026-09-23T06:00:00Z',
      source: 'live',
      status: complete ? 'ready' : 'partial',
      error: error,
    );

class Gateway implements CampusRuntimeGateway, ThosRuntimeGateway {
  int calls = 0;
  final List<bool> force = [];
  ThosPending value = result();
  Object? failure;
  Completer<ThosPending>? pending;

  @override
  Future<ThosPending> loadThosPending({bool forceRefresh = false}) async {
    calls++;
    force.add(forceRefresh);
    if (failure case final error?) throw error;
    return pending == null ? value : await pending!.future;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => throw StateError(
    'Unexpected academic/auth call in THOS test: ${invocation.memberName}',
  );
}

Widget host(Gateway gateway, Widget child) => ProviderScope(
  overrides: [campusRuntimeProvider.overrideWith((ref) async => gateway)],
  child: MaterialApp(
    theme: ThudoTheme.light(),
    home: FTheme(
      data: FTheme.neutral.light.desktop,
      platform: .macOS,
      child: child,
    ),
  ),
);

void main() {
  testWidgets(
    'THOS page shows every pending item and native workflow details',
    (tester) async {
      final gateway = Gateway();
      await tester.pumpWidget(host(gateway, const ThosPendingPage()));
      await tester.pumpAndSettle();
      expect(find.text('7 项待处理'), findsOneWidget);
      expect(find.text('大厅事项 6'), findsOneWidget);
      expect(find.text('退回修改 · 本人确认'), findsOneWidget);
      expect(gateway.calls, 1);
      await tester.tap(find.text('大厅事项 0'));
      await tester.pumpAndSettle();
      expect(find.text('时间：2026-09-23'), findsOneWidget);
      expect(find.text('办理进度：50%'), findsOneWidget);
      expect(find.textContaining('截止'), findsNothing);
    },
  );

  testWidgets(
    'merged todos card keeps hall tasks usable when academic overview fails',
    (tester) async {
      final gateway = Gateway();
      await tester.pumpWidget(
        host(
          gateway,
          const OverviewPage(
            data: OverviewData(
              todos: [
                TodoItem(
                  title: '不应当显示的课程作业',
                  dueLabel: '课程截止',
                  isCompleted: false,
                ),
              ],
            ),
            preferences: DashboardPreferences(
              autoRefresh: false,
              preload: false,
            ),
            todosSection: CampusTodoCard(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('待办事项'), findsOneWidget);
      // The academic source fails; the hall source still renders its own rows
      // and the merged card never reports a confirmed empty result.
      expect(find.text('大厅事项 0'), findsOneWidget);
      expect(find.text('大厅事项 5'), findsNothing);
      expect(find.byIcon(Icons.pending_actions_outlined), findsNWidgets(2));
      expect(find.byIcon(Icons.assignment_return_outlined), findsOneWidget);
      expect(find.byIcon(Icons.assignment_outlined), findsNothing);
      expect(
        find.descendant(
          of: find.byType(CampusTodoCard),
          matching: find.text('不应当显示的课程作业'),
        ),
        findsNothing,
      );
      expect(find.text('暂无待办'), findsNothing);
      expect(gateway.calls, 1);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'failed and incomplete THOS reads never show confirmed empty state',
    (tester) async {
      final gateway = Gateway()..failure = StateError('网上服务大厅网络连接失败，请稍后重试');
      await tester.pumpWidget(host(gateway, const ThosPendingPage()));
      await tester.pumpAndSettle();
      expect(find.text('网上服务大厅网络连接失败，请稍后重试'), findsOneWidget);
      expect(find.text('暂无待我处理的事项'), findsNothing);
      gateway.failure = null;
      gateway.value = result(count: 0, complete: false, error: '待办列表尚未完整读取');
      await tester.tap(find.text('重试'));
      await tester.pumpAndSettle();
      expect(find.text('待办列表尚未完整读取'), findsOneWidget);
      expect(find.text('已读取 0 项'), findsOneWidget);
      expect(find.text('暂无待我处理的事项'), findsNothing);
      expect(gateway.force, [false, true]);
    },
  );

  testWidgets('only a complete empty THOS response displays no tasks', (
    tester,
  ) async {
    final gateway = Gateway()..value = result(count: 0);
    await tester.pumpWidget(host(gateway, const ThosPendingPage()));
    await tester.pumpAndSettle();
    expect(find.text('暂无待我处理的事项'), findsOneWidget);
    expect(find.text('0 项待处理'), findsOneWidget);
  });

  test(
    'concurrent THOS refreshes coalesce into one forced backend read',
    () async {
      final gateway = Gateway();
      final container = ProviderContainer(
        overrides: [campusRuntimeProvider.overrideWith((ref) async => gateway)],
      );
      addTearDown(container.dispose);
      container.listen(thosPendingProvider, (_, _) {});
      await container.read(thosPendingProvider.future);
      gateway.pending = Completer();
      final controller = container.read(thosPendingProvider.notifier);
      final first = controller.refresh();
      final second = controller.refresh();
      expect(identical(first, second), isTrue);
      await Future<void>.delayed(Duration.zero);
      expect(gateway.calls, 2);
      gateway.pending!.complete(result(count: 1));
      await first;
      expect(container.read(thosPendingProvider).requireValue.items.length, 1);
      expect(gateway.force, [false, true]);
    },
  );

  test(
    'account runtime replacement cannot publish an old in-flight task response',
    () async {
      final first = Gateway()..pending = Completer();
      final second = Gateway()..value = result(count: 1);
      final container = ProviderContainer(
        overrides: [campusRuntimeProvider.overrideWithValue(AsyncData(first))],
      );
      addTearDown(container.dispose);
      container.listen(thosPendingProvider, (_, _) {});
      final old = container.read(thosPendingProvider.future);
      await Future<void>.delayed(Duration.zero);
      container.updateOverrides([
        campusRuntimeProvider.overrideWithValue(AsyncData(second)),
      ]);
      await container.pump();
      first.pending!.complete(result(count: 7));
      try {
        await old;
      } on Object {
        /* disposed request cannot publish */
      }
      final current = await container.read(thosPendingProvider.future);
      expect(current.items.length, 1);
      expect(second.calls, 1);
    },
  );

  test(
    'account session invalidation drops an old refresh in the same runtime',
    () async {
      final gateway = Gateway();
      final container = ProviderContainer(
        overrides: [
          campusRuntimeProvider.overrideWithValue(AsyncData(gateway)),
        ],
      );
      addTearDown(container.dispose);
      container.listen(thosPendingProvider, (_, _) {});
      await container.read(thosPendingProvider.future);
      final oldReply = Completer<ThosPending>();
      gateway.pending = oldReply;
      final oldRefresh = container.read(thosPendingProvider.notifier).refresh();
      await Future<void>.delayed(Duration.zero);

      // ThudoApp invalidates presentation state at the account boundary,
      // while its Rust Runtime remains the same object.
      gateway.pending = null;
      gateway.value = result(count: 1);
      container.invalidate(thosPendingProvider);
      expect(
        (await container.read(thosPendingProvider.future)).items.length,
        1,
      );

      final newReply = Completer<ThosPending>();
      gateway.pending = newReply;
      final controller = container.read(thosPendingProvider.notifier);
      final newRefresh = controller.refresh();
      await Future<void>.delayed(Duration.zero);
      expect(gateway.calls, 4);
      oldReply.complete(result(count: 7));
      await oldRefresh;
      expect(container.read(thosPendingProvider).isLoading, isTrue);
      expect(identical(controller.refresh(), newRefresh), isTrue);
      newReply.complete(result(count: 2));
      await newRefresh;
      expect(container.read(thosPendingProvider).requireValue.items.length, 2);
      expect(gateway.calls, 4);
    },
  );

  test(
    'THOS bridge rejects demo provenance and missing incomplete warnings',
    () {
      expect(
        () => validateThosPending(
          ThosPending(
            items: [],
            reportedTodoCount: 0,
            complete: true,
            generatedAt: '2026-09-23T00:00:00Z',
            source: 'demo',
            status: 'ready',
          ),
        ),
        throwsStateError,
      );
      expect(
        () => validateThosPending(result(count: 0, complete: false)),
        throwsStateError,
      );
    },
  );

  test(
    'thosPendingProvider syncs with ServiceDataSyncBus without self-invalidation loops',
    () async {
      final gateway = Gateway()..value = result(count: 1);
      final container = ProviderContainer(
        overrides: [campusRuntimeProvider.overrideWith((ref) async => gateway)],
      );
      addTearDown(container.dispose);

      final sub = container.listen(thosPendingProvider, (_, _) {});
      addTearDown(sub.close);

      final initial = await container.read(thosPendingProvider.future);
      expect(initial.items.length, 1);
      expect(gateway.calls, 1);

      final revBeforeRefresh = ServiceDataSyncBus.instance.revisionOf('thos');
      gateway.value = result(count: 3);
      await container.read(thosPendingProvider.notifier).refresh();
      await Future<void>.delayed(Duration.zero);

      expect(
        ServiceDataSyncBus.instance.revisionOf('thos'),
        revBeforeRefresh + 1,
      );
      expect(gateway.calls, 2);
      expect(container.read(thosPendingProvider).requireValue.items.length, 3);

      // External refresh (e.g., homepage THOS glance card) invalidates provider.
      gateway.value = result(count: 5);
      ServiceDataSyncBus.instance.notifyUpdated('thos');
      final reloaded = await container.read(thosPendingProvider.future);
      expect(gateway.calls, 3);
      expect(reloaded.items.length, 5);
    },
  );
}
