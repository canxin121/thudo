import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/core.dart';
import '../../core/service_data_sync.dart';
import '../../data/campus_clock.dart';
import '../../state/thos_controller.dart';
import '../../state/thukit_thos_controller.dart';
import '../../state/service_action_state.dart';
import '../../state/campus_auth_controller.dart';
import '../overview/widgets/overview_components.dart' as overview;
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
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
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
  final AsyncValue<ThosPendingData> value;
  final Future<void> Function() onRefresh;

  @override
  Widget build(BuildContext context) {
    final data = value.value;
    if (value.isLoading && data == null) {
      return const ThudoListSkeleton(itemCount: 5, showLeadingAccent: true);
    }
    if (value.hasError && data == null) {
      final needsLogin = isServiceSessionProblem(value.error.toString());
      return ThudoErrorStateCard(
        icon: needsLogin
            ? Icons.lock_outline_rounded
            : Icons.error_outline_rounded,
        title: needsLogin ? '登录后查看待办' : thosErrorMessage(value.error!),
        subtitle: needsLogin ? '登录清华账号后即可同步网上服务大厅待办流程。' : null,
        actionLabel: needsLogin && onLogin != null ? '登录' : '重试',
        onAction: needsLogin && onLogin != null ? onLogin : onRefresh,
      );
    }
    final resolved = data ?? value.requireValue;
    final time = DateFormat(
      'M月d日 HH:mm',
    ).format(campusWallTime(DateTime.parse(resolved.generatedAt)));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ThudoFixedProgressSlot(active: value.isLoading),
        const SizedBox(height: 6),
        Row(
          children: [
            Expanded(
              child: Text(
                resolved.complete
                    ? '${resolved.items.length} 项待处理'
                    : '已读取 ${resolved.items.length} 项',
                style: Theme.of(context).textTheme.bodyMedium,
              ),
            ),
            Tooltip(
              message:
                  '${resolved.source == 'cache' ? '上次读取' : '更新于'} $time'
                  '${resolved.error == null ? '' : '\n${resolved.error}'}',
              triggerMode: TooltipTriggerMode.tap,
              child: Icon(
                resolved.error == null ? Icons.info_outline : Icons.error_outline,
                size: 16,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
        if (resolved.items.isEmpty && !resolved.complete)
          Padding(
            padding: const EdgeInsets.only(top: 16),
            child: ThudoErrorStateCard(
              title: resolved.error ?? '待办暂时无法加载',
              actionLabel: '重试',
              onAction: onRefresh,
            ),
          ),
        if (resolved.items.isEmpty && resolved.complete)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const ThudoEmptyStateCard(
                  icon: Icons.task_alt_rounded,
                  title: '暂无待我处理的事项',
                  subtitle: '目前没有需要你审批或办理的线上流程。',
                ),
                const SizedBox(height: 14),
                Center(
                  child: Wrap(
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 8,
                    runSpacing: 6,
                    alignment: WrapAlignment.center,
                    children: [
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
              ],
            ),
          ),
        for (final task in resolved.items)
          _TaskTile(
            key: ValueKey(task.id),
            task: task,
            onRefresh: onRefresh,
          ),
        const SizedBox(height: 16),
        overview.ThudoSurface(
          key: const ValueKey('thos-pending-other-tasks-card'),
          padding: const EdgeInsets.all(14),
          radius: 14,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Icon(
                    Icons.folder_copy_outlined,
                    size: 18,
                    color: Theme.of(context).colorScheme.primary,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      '已办与其他事项',
                      style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                '一页查看已办、草稿、抄送待阅与阶段性事项的办理进度。',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 10),
              Align(
                alignment: Alignment.centerRight,
                child: _foruiButton(
                  context,
                  key: const ValueKey('thos-pending-open-task-lists'),
                  variant: FButtonVariant.outline,
                  size: FButtonSizeVariant.sm,
                  onPress: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const ThosTaskListsPage(),
                    ),
                  ),
                  prefix: const Icon(Icons.list_alt_rounded, size: 16),
                  child: const Text('查看已办与其他事项'),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _TaskTile extends ConsumerStatefulWidget {
  const _TaskTile({super.key, required this.task, this.onRefresh});
  final ThosTaskData task;
  final Future<void> Function()? onRefresh;

  @override
  ConsumerState<_TaskTile> createState() => _TaskTileState();
}

class _TaskTileState extends ConsumerState<_TaskTile> {
  bool _expanded = false;
  bool _aborting = false;

  @override
  void didUpdateWidget(covariant _TaskTile oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.task.procInstId != widget.task.procInstId ||
        oldWidget.task.id != widget.task.id) {
      _expanded = false;
    }
  }

  Future<void> _abortTask() async {
    final pid = widget.task.procInstId?.trim() ?? '';
    if (pid.isEmpty || _aborting) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('撤回申请'),
        content: Text('确定撤回在办事项「${widget.task.title}」吗？'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('确认撤回'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() => _aborting = true);
    try {
      final actions = await ref.read(thuKitServiceHallActionsProvider.future);
      await actions.abortTask(procInstId: pid);
      ServiceDataSyncBus.instance.notifyUpdated('thos');
      if (!mounted) return;
      ScaffoldMessenger.maybeOf(
        context,
      )?.showSnackBar(const SnackBar(content: Text('申请已撤回')));
      await widget.onRefresh?.call();
    } on Object catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.maybeOf(
        context,
      )?.showSnackBar(SnackBar(content: Text(thosFailureMessage(error))));
    } finally {
      if (mounted) setState(() => _aborting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final task = widget.task;
    final onRefresh = widget.onRefresh;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final tokens = ThudoThemeExtension.of(context);
    final isReturned = task.status == '退回修改';
    final accent = isReturned ? tokens.danger : scheme.primary;
    final statusTone = isReturned
        ? ThudoStatusTone.danger
        : ThudoStatusTone.primary;
    final subtitle = [
      task.status,
      if (task.node.isNotEmpty) task.node,
    ].join(' · ');
    final progress = task.progress;
    final procInstId = task.procInstId?.trim() ?? '';
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: overview.ThudoSurface(
        padding: EdgeInsets.zero,
        radius: 14,
        leadingAccentColor: accent,
        leadingAccentWidth: 2.5,
        child: Theme(
          data: theme.copyWith(dividerColor: Colors.transparent),
          child: ExpansionTile(
            key: ValueKey(task.id),
            onExpansionChanged: (expanded) {
              setState(() => _expanded = expanded);
            },
            visualDensity: VisualDensity.compact,
            tilePadding: const EdgeInsets.symmetric(
              horizontal: 14,
              vertical: 2,
            ),
            leading: Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                color: accent.withValues(alpha: 0.13),
                borderRadius: BorderRadius.circular(9),
                border: Border.all(color: accent.withValues(alpha: 0.25)),
              ),
              child: Icon(
                isReturned
                    ? Icons.assignment_return_outlined
                    : Icons.pending_actions_outlined,
                color: accent,
                size: 18,
                semanticLabel: '服务大厅',
              ),
            ),
            title: Text(
              task.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            subtitle: Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Row(
                children: [
                  Container(
                    width: 6,
                    height: 6,
                    decoration: BoxDecoration(
                      color: accent,
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: isReturned ? accent : scheme.onSurfaceVariant,
                        fontWeight: isReturned
                            ? FontWeight.w600
                            : FontWeight.w400,
                      ),
                    ),
                  ),
                  if (task.date.isNotEmpty) ...[
                    const SizedBox(width: 8),
                    Text(
                      task.date,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ],
              ),
            ),
            trailing: progress != null
                ? Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      ThudoProgressRing(
                        value: (progress / 100).clamp(0.0, 1.0),
                        size: 32,
                        strokeWidth: 3,
                        activeColor: accent,
                        centerText: '$progress%',
                        centerTextStyle: theme.textTheme.labelSmall?.copyWith(
                          fontSize: 9.5,
                          fontWeight: FontWeight.w700,
                          color: accent,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                      const SizedBox(width: 4),
                      ThudoExpandChevron(
                        expanded: _expanded,
                        size: 18,
                        color: scheme.onSurfaceVariant,
                      ),
                    ],
                  )
                : ThudoExpandChevron(
                    expanded: _expanded,
                    size: 18,
                    color: scheme.onSurfaceVariant,
                  ),
            childrenPadding: const EdgeInsets.fromLTRB(14, 2, 14, 12),
            expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: tokens.surfaceSubtle,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: scheme.outlineVariant.withValues(alpha: 0.65),
                  ),
                ),
                child: Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    ThudoStatusPill(
                      label: task.status.isEmpty ? '待处理' : task.status,
                      tone: statusTone,
                      compact: true,
                    ),
                    if (procInstId.isNotEmpty)
                      _TaskMetaPill(
                        icon: Icons.tag_rounded,
                        text: '流程号 $procInstId',
                        tabular: true,
                      ),
                    if (task.node.isNotEmpty)
                      _TaskMetaPill(
                        icon: Icons.account_tree_outlined,
                        text: '节点 ${task.node}',
                        accent: accent,
                      ),
                    _TaskMetaPill(
                      icon: Icons.schedule_rounded,
                      text: '时间：${task.date.isEmpty ? '未提供' : task.date}',
                      tabular: true,
                    ),
                  ],
                ),
              ),
              if (progress != null) ...[
                const SizedBox(height: 8),
                Row(
                  children: [
                    Text(
                      '办理进度：$progress%',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                        fontWeight: FontWeight.w600,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(999),
                        child: LinearProgressIndicator(
                          value: (progress / 100).clamp(0.0, 1.0),
                          minHeight: 5,
                          color: accent,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
              const SizedBox(height: 10),
              Wrap(
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 8,
                runSpacing: 6,
                alignment: WrapAlignment.end,
                children: [
                  if (task.procInstId?.isNotEmpty ?? false)
                    _foruiButton(
                      context,
                      key: ValueKey('thos-pending-abort-${task.procInstId}'),
                      variant: FButtonVariant.outline,
                      size: FButtonSizeVariant.sm,
                      onPress: _aborting ? null : _abortTask,
                      prefix: const Icon(Icons.undo_rounded, size: 15),
                      child: const Text('撤回申请'),
                    ),
                  _foruiButton(
                    context,
                    variant: FButtonVariant.secondary,
                    size: FButtonSizeVariant.sm,
                    onPress: () => openAuthenticatedWebView(
                      context,
                      title: task.title,
                      url: procInstId.isNotEmpty
                          ? CampusWebViewRegistry.thosTaskUrl(procInstId)
                          : thosTaskCenterUrl,
                      subtitle: '在线服务系统 · 待办办理',
                      onClosed: onRefresh == null ? null : () => onRefresh(),
                    ),
                    prefix: const Icon(Icons.open_in_new_rounded, size: 15),
                    child: const Text('在免登录网页中办理'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TaskMetaPill extends StatelessWidget {
  const _TaskMetaPill({
    required this.icon,
    required this.text,
    this.accent,
    this.tabular = false,
  });

  final IconData icon;
  final String text;
  final Color? accent;
  final bool tabular;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final fg = accent ?? scheme.onSurfaceVariant;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: accent != null
            ? accent!.withValues(alpha: 0.1)
            : scheme.surface.withValues(alpha: 0.85),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(
          color: accent != null
              ? accent!.withValues(alpha: 0.28)
              : scheme.outlineVariant.withValues(alpha: 0.6),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 12, color: fg),
          const SizedBox(width: 4),
          Text(
            text,
            style: theme.textTheme.labelSmall?.copyWith(
              color: accent ?? scheme.onSurface,
              fontWeight: accent != null ? FontWeight.w600 : FontWeight.w500,
              fontFeatures: tabular
                  ? const [FontFeature.tabularFigures()]
                  : null,
            ),
          ),
        ],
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
