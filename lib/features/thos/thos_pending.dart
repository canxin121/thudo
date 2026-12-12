import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../data/campus_clock.dart';
import '../../data/campus_runtime.dart';
import '../../state/thos_controller.dart';
import '../../state/service_action_state.dart';
import '../../state/campus_auth_controller.dart';
import 'thos_services.dart';
import 'thos_task_lists.dart';

class ThosPendingPage extends ConsumerWidget {
  const ThosPendingPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => Scaffold(
    appBar: AppBar(
      title: const Text('待我处理 · 网上服务大厅'),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).push(
            MaterialPageRoute<void>(builder: (_) => const ThosTaskListsPage()),
          ),
          child: const Text('更多事项'),
        ),
        TextButton(
          onPressed: () => Navigator.of(context).push(
            MaterialPageRoute<void>(builder: (_) => const ThosServicesPage()),
          ),
          child: const Text('服务目录'),
        ),
        IconButton(
          tooltip: '刷新待办',
          onPressed: ref.watch(thosPendingProvider).isLoading
              ? null
              : () => ref.read(thosPendingProvider.notifier).refresh(),
          icon: const Icon(Icons.refresh),
        ),
      ],
    ),
    body: RefreshIndicator(
      onRefresh: () => ref.read(thosPendingProvider.notifier).refresh(),
      child: SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(24),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 900),
            child: _ThosContents(
              value: ref.watch(thosPendingProvider),
              onRefresh: () => ref.read(thosPendingProvider.notifier).refresh(),
              onLogin: () {
                Navigator.of(context).popUntil((route) => route.isFirst);
                ref.read(campusAuthProvider.notifier).requestLogin();
              },
            ),
          ),
        ),
      ),
    ),
  );
}

/// The online service hall task list. The home card renders the same tasks
/// through the merged todos card, so this page keeps the full workflow detail.
class _ThosContents extends StatelessWidget {
  const _ThosContents({
    required this.value,
    required this.onRefresh,
    this.onLogin,
  });
  final VoidCallback? onLogin;
  final AsyncValue<ThosPending> value;
  final VoidCallback onRefresh;

  @override
  Widget build(BuildContext context) {
    if (value.isLoading) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 16),
        child: LinearProgressIndicator(minHeight: 2, semanticsLabel: '正在加载待办'),
      );
    }
    if (value.hasError) {
      final needsLogin = isServiceSessionProblem(value.error.toString());
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            needsLogin ? '登录后查看待办' : thosErrorMessage(value.error!),
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: needsLogin && onLogin != null ? onLogin : onRefresh,
            icon: Icon(needsLogin ? Icons.login : Icons.refresh),
            label: Text(needsLogin && onLogin != null ? '登录' : '重试'),
          ),
        ],
      );
    }
    final data = value.requireValue;
    final time = DateFormat(
      'M月d日 HH:mm',
    ).format(campusWallTime(DateTime.parse(data.generatedAt)));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                data.complete
                    ? '${data.items.length} 项待处理'
                    : '已读取 ${data.items.length} 项',
                style: Theme.of(context).textTheme.bodyMedium,
              ),
            ),
            Tooltip(
              message:
                  '${data.source == 'cache' ? '上次读取' : '更新于'} $time'
                  '${data.error == null ? '' : '\n${data.error}'}',
              triggerMode: TooltipTriggerMode.tap,
              child: Icon(
                data.error == null ? Icons.info_outline : Icons.error_outline,
                size: 16,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
        if (data.items.isEmpty && !data.complete)
          Text(
            data.error ?? '待办暂时无法加载',
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
        if (data.items.isEmpty && data.complete)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 28),
            child: Column(
              children: [
                Icon(Icons.task_alt, size: 32),
                SizedBox(height: 8),
                Text('暂无待我处理的事项'),
              ],
            ),
          ),
        for (final task in data.items) _TaskTile(task: task),
      ],
    );
  }
}

class _TaskTile extends StatelessWidget {
  const _TaskTile({required this.task});
  final ThosTask task;

  @override
  Widget build(BuildContext context) {
    final subtitle = [
      task.status,
      if (task.node.isNotEmpty) task.node,
    ].join(' · ');
    return Card(
      margin: const EdgeInsets.only(top: 12),
      child: ExpansionTile(
        key: ValueKey(task.id),
        leading: Icon(
          task.status == '退回修改'
              ? Icons.assignment_return_outlined
              : Icons.pending_actions_outlined,
          semanticLabel: '服务大厅',
        ),
        title: Text(task.title),
        subtitle: Text(subtitle),
        childrenPadding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('当前节点：${task.node.isEmpty ? '未提供' : task.node}'),
          const SizedBox(height: 8),
          Text('时间：${task.date.isEmpty ? '未提供' : task.date}'),
          if (task.progress != null) ...[
            const SizedBox(height: 12),
            Text('办理进度：${task.progress}%'),
            const SizedBox(height: 8),
            LinearProgressIndicator(value: task.progress! / 100),
          ],
        ],
      ),
    );
  }
}
