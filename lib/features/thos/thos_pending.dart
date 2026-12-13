import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/core.dart';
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
  Widget build(BuildContext context, WidgetRef ref) => ThudoPageScaffold(
    title: const Text('待我处理 · 网上服务大厅'),
    actions: [
      _foruiButton(
        context,
        variant: FButtonVariant.ghost,
        size: FButtonSizeVariant.sm,
                onPress: () => Navigator.of(context).push(
          MaterialPageRoute<void>(builder: (_) => const ThosTaskListsPage()),
        ),
        child: const Text('更多事项'),
      ),
      _foruiButton(
        context,
        variant: FButtonVariant.ghost,
        size: FButtonSizeVariant.sm,
                onPress: () => Navigator.of(context).push(
          MaterialPageRoute<void>(builder: (_) => const ThosServicesPage()),
        ),
        child: const Text('服务目录'),
      ),
      ThudoIconButton(
        tooltip: '刷新待办',
        onPressed: ref.watch(thosPendingProvider).isLoading
            ? null
            : () => ref.read(thosPendingProvider.notifier).refresh(),
        icon: const Icon(Icons.refresh),
      ),
    ],
    child: RefreshIndicator(
      onRefresh: () => ref.read(thosPendingProvider.notifier).refresh(),
      child: SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(24),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1120),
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
          _foruiButton(
            context,
            variant: FButtonVariant.outline,
            size: FButtonSizeVariant.sm,
                        onPress: needsLogin && onLogin != null ? onLogin : onRefresh,
            prefix: Icon(needsLogin ? Icons.login : Icons.refresh, size: 16),
            child: Text(needsLogin && onLogin != null ? '登录' : '重试'),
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
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 28),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.task_alt, size: 32),
                const SizedBox(height: 8),
                const Text('暂无待我处理的事项'),
                const SizedBox(height: 14),
                _foruiButton(
                  context,
                  key: const ValueKey('thos-pending-browse-services'),
                  variant: FButtonVariant.secondary,
                  size: FButtonSizeVariant.sm,
                  onPress: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const ThosServicesPage(),
                    ),
                  ),
                  prefix: const Icon(Icons.apps_outlined, size: 16),
                  child: const Text('浏览服务目录'),
                ),
              ],
            ),
          ),
        for (final task in data.items) _TaskTile(task: task, onRefresh: onRefresh),
      ],
    );
  }
}

class _TaskTile extends StatelessWidget {
  const _TaskTile({required this.task, this.onRefresh});
  final ThosTask task;
  final VoidCallback? onRefresh;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final tokens = ThudoThemeExtension.of(context);
    final isReturned = task.status == '退回修改';
    final accent = isReturned ? tokens.danger : scheme.primary;
    final subtitle = [
      task.status,
      if (task.node.isNotEmpty) task.node,
    ].join(' · ');
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: ThudoSurface(
        padding: EdgeInsets.zero,
        child: Theme(
          data: theme.copyWith(dividerColor: Colors.transparent),
          child: ExpansionTile(
            key: ValueKey(task.id),
            leading: Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: accent.withValues(alpha: 0.13),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: accent.withValues(alpha: 0.25)),
              ),
              child: Icon(
                isReturned
                    ? Icons.assignment_return_outlined
                    : Icons.pending_actions_outlined,
                color: accent,
                size: 20,
                semanticLabel: '服务大厅',
              ),
            ),
            title: Text(
              task.title,
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            subtitle: Padding(
              padding: const EdgeInsets.only(top: 3),
              child: Text(
                subtitle,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ),
            childrenPadding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
            expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('当前节点：${task.node.isEmpty ? '未提供' : task.node}'),
              const SizedBox(height: 8),
              Text('时间：${task.date.isEmpty ? '未提供' : task.date}'),
              if (task.progress != null) ...[
                const SizedBox(height: 12),
                Row(
                  children: [
                    Text('办理进度：${task.progress}%'),
                    const Spacer(),
                    Text(
                      '${task.progress}%',
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: accent,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                ClipRRect(
                  borderRadius: BorderRadius.circular(999),
                  child: LinearProgressIndicator(
                    value: (task.progress! / 100).clamp(0.0, 1.0),
                    minHeight: 7,
                    color: accent,
                  ),
                ),
              ],
              const SizedBox(height: 12),
              Align(
                alignment: Alignment.centerLeft,
                child: _foruiButton(
                  context,
                  variant: FButtonVariant.secondary,
                  size: FButtonSizeVariant.sm,
                  onPress: () => openAuthenticatedWebView(
                    context,
                    title: task.title,
                    url: CampusWebViewRegistry.thosTaskUrl(task.id),
                    subtitle: '在线服务系统 · 待办办理',
                    onClosed: onRefresh,
                  ),
                  prefix: const Icon(Icons.open_in_new_rounded, size: 16),
                  child: const Text('在免登录网页中办理'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}


Widget _foruiButton(
  BuildContext context, {
  Key? key,
  required FButtonVariant variant,
  FButtonSizeVariant size = FButtonSizeVariant.sm,
  required VoidCallback? onPress,
  Widget? prefix,
  required Widget child,
}) {
  final button = FButton(
    key: key,
    variant: variant,
    size: size,
    mainAxisSize: MainAxisSize.min,
    onPress: onPress,
    prefix: prefix,
    child: child,
  );
  if (hasForuiTheme(context)) return button;
  final isDark = Theme.of(context).brightness == Brightness.dark;
  return FTheme(
    data: isDark ? FTheme.neutral.dark.touch : FTheme.neutral.light.touch,
    child: button,
  );
}
