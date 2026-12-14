import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:forui/forui.dart';
import 'package:thudo/core/core.dart';
import 'package:thudo/data/campus_runtime.dart';
import 'package:thudo/features/thos/thos_pending.dart';
import 'package:thudo/features/thos/thos_task_lists.dart';
import 'package:thudo/state/campus_auth_controller.dart';
import 'package:thudo/state/thos_controller.dart';

class _Gateway implements CampusRuntimeGateway, ThosRuntimeGateway {
  final calls = <String>[];
  final phaseCalls = <String>[];
  String? failedKind;
  bool failSteps = false;

  @override
  Future<ThosTaskList> loadThosTaskList({
    required String kind,
    bool forceRefresh = false,
  }) async {
    calls.add('$kind:$forceRefresh');
    if (failedKind == kind) {
      throw StateError('网上服务大厅网络连接失败，请稍后重试');
    }
    return _result(kind);
  }

  @override
  Future<ThosPending> loadThosPending({bool forceRefresh = false}) async =>
      const ThosPending(
        items: [],
        reportedTodoCount: 0,
        complete: true,
        generatedAt: '2026-09-24T00:00:00Z',
        source: 'live',
        status: 'ready',
        error: null,
      );

  @override
  Future<ThosPhaseSteps> loadThosPhaseSteps({
    required String taskId,
    bool forceRefresh = false,
  }) async {
    phaseCalls.add('$taskId:$forceRefresh');
    if (failSteps) {
      throw StateError('网上服务大厅阶段步骤数据格式未确认，请稍后重试');
    }
    return ThosPhaseSteps(
      taskId: taskId,
      steps: const [
        ThosPhaseStep(
          order: '1',
          name: '合成阶段步骤',
          state: '正在办理',
          items: [ThosPhaseStepItem(name: '合成子事项', state: '未开始')],
        ),
      ],
      generatedAt: '2026-09-24T00:00:00Z',
      source: 'live',
      status: 'ready',
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw StateError('Unexpected gateway call: ${invocation.memberName}');
}

ThosTaskList _result(String kind) => ThosTaskList(
  kind: kind,
  items: [
    ThosTask(
      id: 'fixture-$kind',
      title: switch (kind) {
        'completed' => '合成已办事项',
        'drafts' => '合成草稿事项',
        'unread' => '合成抄送事项',
        _ => '合成阶段事项',
      },
      status: switch (kind) {
        'completed' => '办理成功',
        'drafts' => '草稿',
        'unread' => '未阅',
        _ => '正在办理',
      },
      node: kind == 'phases' ? '当前进度 1/4' : '',
      date: '',
      progress: kind == 'phases' ? 25 : null,
    ),
  ],
  reportedTotal: 1,
  complete: true,
  generatedAt: '2026-09-24T00:00:00Z',
  source: 'live',
  status: 'ready',
  error: null,
);

Widget _host(_Gateway gateway, Widget child) => ProviderScope(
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
  testWidgets('THOS pending page opens other read-only views and refreshes', (
    tester,
  ) async {
    final gateway = _Gateway();
    await tester.pumpWidget(_host(gateway, const ThosPendingPage()));
    await tester.pumpAndSettle();
    await tester.tap(find.text('更多事项'));
    await tester.pumpAndSettle();
    expect(find.text('网上服务大厅 · 我的事项'), findsOneWidget);
    expect(find.text('合成已办事项'), findsOneWidget);
    expect(
      gateway.calls,
      ['completed:false', 'drafts:false', 'unread:false', 'phases:false'],
    );
    expect(find.text('合成草稿事项'), findsOneWidget);
    expect(find.text('合成抄送事项'), findsOneWidget);
    await tester.ensureVisible(find.text('合成阶段事项'));
    await tester.pumpAndSettle();
    expect(find.text('合成阶段事项'), findsOneWidget);

    await tester.tap(find.byTooltip('刷新事项'));
    await tester.pumpAndSettle();
    expect(
      gateway.calls.sublist(4),
      ['completed:true', 'drafts:true', 'unread:true', 'phases:true'],
    );

    await tester.ensureVisible(find.text('合成阶段事项'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('合成阶段事项'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('办理进度：25%'));
    expect(find.text('办理进度：25%'), findsOneWidget);
  });

  testWidgets(
    'THOS task view preserves a read error instead of empty success',
    (tester) async {
      final gateway = _Gateway()..failedKind = 'completed';
      await tester.pumpWidget(_host(gateway, const ThosTaskListsPage()));
      await tester.pumpAndSettle();
      expect(find.text('网上服务大厅网络连接失败，请稍后重试'), findsOneWidget);
      expect(find.text('暂无已办事项'), findsNothing);
    },
  );

  test('THOS list bridge rejects mismatched kind and incomplete proof', () {
    expect(
      () => validateThosTaskList(_result('completed'), expectedKind: 'drafts'),
      throwsStateError,
    );
    final complete = _result('completed');
    expect(
      () => validateThosTaskList(
        ThosTaskList(
          kind: 'completed',
          items: complete.items,
          reportedTotal: 2,
          complete: true,
          generatedAt: complete.generatedAt,
          source: 'live',
          status: 'ready',
          error: null,
        ),
        expectedKind: 'completed',
      ),
      throwsStateError,
    );
  });

  testWidgets(
    'THOS phase steps load only when expanded and refresh explicitly',
    (tester) async {
      final gateway = _Gateway();
      await tester.pumpWidget(_host(gateway, const ThosTaskListsPage()));
      await tester.pumpAndSettle();
      expect(gateway.phaseCalls, isEmpty);
      await tester.ensureVisible(find.text('合成阶段事项'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('合成阶段事项'));
      await tester.pumpAndSettle();
      expect(gateway.phaseCalls, ['fixture-phases:false']);
      expect(find.text('1. 合成阶段步骤'), findsOneWidget);
      expect(find.text('正在办理'), findsWidgets);
      expect(find.text('合成子事项 · 未开始'), findsOneWidget);
      await tester.ensureVisible(find.text('刷新步骤'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('刷新步骤'));
      await tester.pumpAndSettle();
      expect(gateway.phaseCalls.last, 'fixture-phases:true');
    },
  );

  testWidgets('THOS phase step error remains visible with a retry', (
    tester,
  ) async {
    final gateway = _Gateway()..failSteps = true;
    await tester.pumpWidget(_host(gateway, const ThosTaskListsPage()));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('合成阶段事项'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('合成阶段事项'));
    await tester.pumpAndSettle();
    expect(find.text('网上服务大厅阶段步骤数据格式未确认，请稍后重试'), findsOneWidget);
    expect(find.text('暂无阶段步骤'), findsNothing);
    gateway.failSteps = false;
    await tester.ensureVisible(find.text('重试步骤'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('重试步骤'));
    await tester.pumpAndSettle();
    expect(find.text('合成子事项 · 未开始'), findsOneWidget);
    expect(gateway.phaseCalls, ['fixture-phases:false', 'fixture-phases:true']);
  });

  test('THOS phase step bridge rejects a mismatched task', () {
    const value = ThosPhaseSteps(
      taskId: 'another-task',
      steps: [],
      generatedAt: '2026-09-24T00:00:00Z',
      source: 'live',
      status: 'ready',
    );
    expect(
      () => validateThosPhaseSteps(value, expectedTaskId: 'selected-task'),
      throwsStateError,
    );
  });
}
