import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/core.dart';
import '../../data/campus_clock.dart';
import '../../data/campus_runtime.dart';
import '../../state/thos_controller.dart';
import 'thos_services.dart';
import 'thos_task_lists.dart';

class ThosTodoCard extends ConsumerWidget {
  const ThosTodoCard({super.key, this.onViewAll});
  final VoidCallback? onViewAll;

  @override
  Widget build(BuildContext context, WidgetRef ref) => ThyouSurface(
    padding: const EdgeInsets.fromLTRB(24, 22, 24, 20),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                '待我处理',
                style: Theme.of(context).textTheme.titleLarge,
              ),
            ),
            TextButton(onPressed: onViewAll, child: const Text('全部')),
            TextButton(
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => const ThosServicesPage(),
                ),
              ),
              child: const Text('服务目录'),
            ),
          ],
        ),
        Text('网上服务大厅', style: Theme.of(context).textTheme.bodySmall),
        const SizedBox(height: 12),
        _ThosContents(
          value: ref.watch(thosPendingProvider),
          onRefresh: () => ref.read(thosPendingProvider.notifier).refresh(),
          preview: true,
          onViewAll: onViewAll,
        ),
      ],
    ),
  );
}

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
    body: SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 900),
          child: _ThosContents(
            value: ref.watch(thosPendingProvider),
            onRefresh: () => ref.read(thosPendingProvider.notifier).refresh(),
          ),
        ),
      ),
    ),
  );
}

class _ThosContents extends StatelessWidget {
  const _ThosContents({
    required this.value,
    required this.onRefresh,
    this.preview = false,
    this.onViewAll,
  });
  final AsyncValue<ThosPending> value;
  final VoidCallback onRefresh;
  final bool preview;
  final VoidCallback? onViewAll;

  @override
  Widget build(BuildContext context) {
    if (value.isLoading) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 24),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
            SizedBox(width: 12),
            Text('正在读取待办…'),
          ],
        ),
      );
    }
    if (value.hasError) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            thosErrorMessage(value.error!),
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: onRefresh,
            icon: const Icon(Icons.refresh),
            label: const Text('重试'),
          ),
        ],
      );
    }
    final data = value.requireValue;
    final time = DateFormat(
      'M月d日 HH:mm',
    ).format(campusWallTime(DateTime.parse(data.generatedAt)));
    final tasks = preview ? data.items.take(5) : data.items;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          data.complete
              ? '${data.items.length} 项待处理'
              : '已读取 ${data.items.length} 项',
          style: Theme.of(context).textTheme.titleMedium,
        ),
        const SizedBox(height: 4),
        Text(
          '${data.source == 'cache' ? '上次读取' : '更新于'} $time',
          style: Theme.of(context).textTheme.bodySmall,
        ),
        if (data.error != null)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Text(
              data.error!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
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
        for (final task in tasks)
          _TaskTile(task: task, preview: preview, onTap: onViewAll),
        if (!preview)
          Padding(
            padding: const EdgeInsets.only(top: 16),
            child: Text(
              '包含待我处理、退回修改及需要本人操作的在办事项。',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
      ],
    );
  }
}

class _TaskTile extends StatelessWidget {
  const _TaskTile({required this.task, required this.preview, this.onTap});
  final ThosTask task;
  final bool preview;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final subtitle = [
      task.status,
      if (task.node.isNotEmpty) task.node,
    ].join(' · ');
    final icon = Icon(
      task.status == '退回修改'
          ? Icons.assignment_return_outlined
          : Icons.pending_actions_outlined,
    );
    if (preview) {
      return ListTile(
        contentPadding: EdgeInsets.zero,
        leading: icon,
        title: Text(task.title, maxLines: 2, overflow: TextOverflow.ellipsis),
        subtitle: Text(subtitle, maxLines: 2, overflow: TextOverflow.ellipsis),
        onTap: onTap,
      );
    }
    return Card(
      margin: const EdgeInsets.only(top: 12),
      child: ExpansionTile(
        key: ValueKey(task.id),
        leading: icon,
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
