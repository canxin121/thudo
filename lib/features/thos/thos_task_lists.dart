import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../data/campus_clock.dart';
import '../../data/campus_runtime.dart';
import '../../state/campus_auth_controller.dart';
import '../../state/thos_controller.dart';

/// Read-only THOS views. Workflow URLs and any action tokens stay in Rust.
class ThosTaskListsPage extends ConsumerStatefulWidget {
  const ThosTaskListsPage({super.key});

  @override
  ConsumerState<ThosTaskListsPage> createState() => _ThosTaskListsPageState();
}

class _ThosTaskListsPageState extends ConsumerState<ThosTaskListsPage> {
  String _kind = 'completed';

  @override
  Widget build(BuildContext context) {
    final value = switch (_kind) {
      'completed' => ref.watch(thosCompletedProvider),
      'drafts' => ref.watch(thosDraftsProvider),
      'unread' => ref.watch(thosUnreadProvider),
      _ => ref.watch(thosPhasesProvider),
    };
    return Scaffold(
      appBar: AppBar(
        title: const Text('网上服务大厅 · 我的事项'),
        actions: [
          IconButton(
            tooltip: '刷新事项',
            onPressed: value.isLoading ? null : _refresh,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 900),
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      for (final entry in const [
                        ('completed', '已办'),
                        ('drafts', '草稿'),
                        ('unread', '抄送待阅'),
                        ('phases', '阶段性事项'),
                      ]) ...[
                        ChoiceChip(
                          label: Text(entry.$2),
                          selected: _kind == entry.$1,
                          onSelected: (_) => setState(() => _kind = entry.$1),
                        ),
                        const SizedBox(width: 8),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                Expanded(child: _body(value)),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _refresh() {
    return switch (_kind) {
      'completed' => ref.read(thosCompletedProvider.notifier).refresh(),
      'drafts' => ref.read(thosDraftsProvider.notifier).refresh(),
      'unread' => ref.read(thosUnreadProvider.notifier).refresh(),
      _ => ref.read(thosPhasesProvider.notifier).refresh(),
    };
  }

  Widget _body(AsyncValue<ThosTaskList> value) {
    if (value.isLoading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (value.hasError) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              thosErrorMessage(value.error!),
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: _refresh,
              icon: const Icon(Icons.refresh),
              label: const Text('重试'),
            ),
          ],
        ),
      );
    }
    final result = value.requireValue;
    final time = DateFormat(
      'M月d日 HH:mm',
    ).format(campusWallTime(DateTime.parse(result.generatedAt)));
    final label = switch (result.kind) {
      'completed' => '已办',
      'drafts' => '草稿',
      'unread' => '抄送待阅',
      _ => '阶段性事项',
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          '${result.complete ? result.items.length : '已读取 ${result.items.length}'} 项$label · '
          '${result.source == 'cache' ? '上次读取' : '更新于'} $time',
          style: Theme.of(context).textTheme.bodySmall,
        ),
        if (result.error != null) ...[
          const SizedBox(height: 8),
          Text(
            result.error!,
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
        ],
        const SizedBox(height: 12),
        Expanded(
          child: RefreshIndicator(
            onRefresh: _refresh,
            child: result.items.isEmpty
                ? LayoutBuilder(
                    builder: (context, constraints) => SingleChildScrollView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      child: SizedBox(
                        height: constraints.maxHeight,
                        child: Center(
                          child: Text(
                            result.complete ? '暂无$label事项' : '事项尚未完整读取',
                          ),
                        ),
                      ),
                    ),
                  )
                : ListView.builder(
                    physics: const AlwaysScrollableScrollPhysics(),
                    itemCount: result.items.length,
                    itemBuilder: (context, index) => _TaskRow(
                      key: ValueKey(
                        '${result.generatedAt}:${result.items[index].id}',
                      ),
                      task: result.items[index],
                      loadSteps: result.kind == 'phases' && result.complete,
                    ),
                  ),
          ),
        ),
      ],
    );
  }
}

class _TaskRow extends ConsumerStatefulWidget {
  const _TaskRow({super.key, required this.task, required this.loadSteps});

  final ThosTask task;
  final bool loadSteps;

  @override
  ConsumerState<_TaskRow> createState() => _TaskRowState();
}

class _TaskRowState extends ConsumerState<_TaskRow> {
  Future<ThosPhaseSteps>? _steps;

  void _requestSteps(bool forceRefresh) {
    final taskId = widget.task.id;
    final request = () async {
      final gateway = await ref.read(campusRuntimeProvider.future);
      if (gateway is! ThosRuntimeGateway) {
        throw StateError('当前版本不支持网上服务大厅阶段步骤');
      }
      return validateThosPhaseSteps(
        await (gateway as ThosRuntimeGateway).loadThosPhaseSteps(
          taskId: taskId,
          forceRefresh: forceRefresh,
        ),
        expectedTaskId: taskId,
      );
    }();
    // The gateway can fail before FutureBuilder attaches during expansion.
    request.ignore();
    setState(() {
      _steps = request;
    });
  }

  @override
  Widget build(BuildContext context) => Card(
    margin: const EdgeInsets.only(bottom: 8),
    child: ExpansionTile(
      onExpansionChanged: (expanded) {
        if (expanded && widget.loadSteps && _steps == null) {
          _requestSteps(false);
        }
      },
      title: Text(widget.task.title),
      subtitle: Text(
        [
          widget.task.status,
          if (widget.task.node.isNotEmpty) widget.task.node,
        ].join(' · '),
      ),
      childrenPadding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
      expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (widget.task.node.isNotEmpty) Text('当前节点：${widget.task.node}'),
        if (widget.task.date.isNotEmpty) Text('时间：${widget.task.date}'),
        if (widget.task.progress != null) ...[
          const SizedBox(height: 8),
          Text('办理进度：${widget.task.progress}%'),
          LinearProgressIndicator(value: widget.task.progress! / 100),
        ],
        if (widget.loadSteps) ...[
          const SizedBox(height: 16),
          Text('阶段步骤', style: Theme.of(context).textTheme.titleSmall),
          const SizedBox(height: 8),
          if (_steps != null)
            FutureBuilder<ThosPhaseSteps>(
              future: _steps,
              builder: (context, snapshot) {
                if (snapshot.connectionState != ConnectionState.done) {
                  return const Center(child: CircularProgressIndicator());
                }
                if (snapshot.hasError) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        thosErrorMessage(snapshot.error!),
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.error,
                        ),
                      ),
                      TextButton.icon(
                        onPressed: () => _requestSteps(true),
                        icon: const Icon(Icons.refresh),
                        label: const Text('重试步骤'),
                      ),
                    ],
                  );
                }
                final steps = snapshot.requireData.steps;
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (steps.isEmpty) const Text('暂无阶段步骤'),
                    for (final step in steps) ...[
                      Text('${step.order}. ${step.name} · ${step.state}'),
                      for (final item in step.items)
                        Padding(
                          padding: const EdgeInsets.only(left: 16, top: 4),
                          child: Text('${item.name} · ${item.state}'),
                        ),
                    ],
                    TextButton.icon(
                      onPressed: () => _requestSteps(true),
                      icon: const Icon(Icons.refresh),
                      label: const Text('刷新步骤'),
                    ),
                  ],
                );
              },
            ),
        ],
      ],
    ),
  );
}
