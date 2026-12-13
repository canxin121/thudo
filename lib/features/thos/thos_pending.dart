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
          Padding(
            padding: const EdgeInsets.only(top: 16),
            child: ThudoErrorStateCard(
              title: data.error ?? '待办暂时无法加载',
              actionLabel: '重试',
              onAction: onRefresh,
            ),
          ),
        if (data.items.isEmpty && data.complete)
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
    final progress = task.progress;
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: overview.ThudoSurface(
        padding: EdgeInsets.zero,
        radius: 16,
        leadingAccentColor: accent,
        leadingAccentWidth: 3.5,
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
            trailing: progress != null
                ? Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      ThudoProgressRing(
                        value: (progress / 100).clamp(0.0, 1.0),
                        size: 36,
                        strokeWidth: 3.5,
                        activeColor: accent,
                        centerText: '$progress%',
                        centerTextStyle: theme.textTheme.labelSmall?.copyWith(
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                          color: accent,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                      const SizedBox(width: 6),
                      Icon(
                        Icons.expand_more_rounded,
                        size: 20,
                        color: scheme.onSurfaceVariant,
                      ),
                    ],
                  )
                : null,
            childrenPadding: const EdgeInsets.fromLTRB(20, 4, 20, 18),
            expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _TaskMiniTimeline(
                submittedAt: task.date.isEmpty ? '未提供' : task.date,
                currentNode: task.node.isEmpty ? '未提供' : task.node,
                accent: accent,
              ),
              if (progress != null) ...[
                const SizedBox(height: 12),
                Row(
                  children: [
                    Text(
                      '办理进度：$progress%',
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: scheme.onSurfaceVariant,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                    const Spacer(),
                    Text(
                      '$progress%',
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: accent,
                        fontWeight: FontWeight.w700,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                ClipRRect(
                  borderRadius: BorderRadius.circular(999),
                  child: LinearProgressIndicator(
                    value: (progress / 100).clamp(0.0, 1.0),
                    minHeight: 6,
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

class _TaskMiniTimeline extends StatelessWidget {
  const _TaskMiniTimeline({
    required this.submittedAt,
    required this.currentNode,
    required this.accent,
  });

  final String submittedAt;
  final String currentNode;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final tokens = ThudoThemeExtension.of(context);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: tokens.surfaceSubtle,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: scheme.outlineVariant.withValues(alpha: 0.65)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 8,
                      height: 8,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: scheme.onSurfaceVariant,
                          width: 1.8,
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      '提交时间',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Padding(
                  padding: const EdgeInsets.only(left: 14),
                  child: Text(
                    '时间：$submittedAt',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: scheme.onSurface,
                      fontWeight: FontWeight.w600,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(top: 10, left: 8, right: 8),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 18,
                  height: 1.5,
                  color: accent.withValues(alpha: 0.45),
                ),
                Icon(
                  Icons.arrow_forward_rounded,
                  size: 14,
                  color: accent,
                ),
              ],
            ),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 8,
                      height: 8,
                      decoration: BoxDecoration(
                        color: accent,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      '当前节点',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: accent,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Padding(
                  padding: const EdgeInsets.only(left: 14),
                  child: Text(
                    currentNode,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: scheme.onSurface,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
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
