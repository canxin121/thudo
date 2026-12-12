import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../data/campus_clock.dart';
import '../../../data/campus_runtime.dart';
import '../../../state/campus_auth_controller.dart' show runtimeErrorMessage;
import '../../../state/overview_controller.dart';
import '../../../state/service_action_state.dart' show isServiceSessionProblem;
import '../../../state/thos_controller.dart';
import '../../thos/thos_pending.dart';
import '../overview_data.dart';
import '../overview_theme.dart';
import 'overview_components.dart';
import 'overview_freshness.dart';
import 'overview_glance_strip.dart' show overviewProvenance;
import 'overview_states.dart';

/// One card for both Rust-owned assignment deadlines and online service hall
/// tasks. Each source keeps its own loading, error and provenance state, so an
/// unavailable source is never rendered as a verified empty list.
class CampusTodosSection extends StatelessWidget {
  const CampusTodosSection({super.key, this.onViewAll, this.onLogin, this.now});

  final VoidCallback? onViewAll;
  final VoidCallback? onLogin;
  final DateTime? now;

  @override
  Widget build(BuildContext context) =>
      CampusTodoCard(onViewAll: onViewAll, onLogin: onLogin, now: now);
}

class CampusTodoCard extends ConsumerWidget {
  const CampusTodoCard({
    super.key,
    this.preview = true,
    this.title = '待办事项',
    this.onViewAll,
    this.onHallTap,
    this.onLogin,
    this.now,
  });

  static const _homeworkPreviewLimit = 5;
  static const _hallPreviewLimit = 5;

  static const Key overdueCountBadgeKey = Key('campus_todos_overdue_badge');
  static const Key overdueSectionToggleKey = Key('campus_todos_overdue_toggle');
  static const Key overdueSectionCountKey = Key('campus_todos_overdue_count');

  final bool preview;

  /// `null` suppresses the card header, for pages whose app bar already names
  /// the section.
  final String? title;
  final VoidCallback? onViewAll;
  final VoidCallback? onHallTap;
  final VoidCallback? onLogin;
  final DateTime? now;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final overview = ref.watch(overviewProvider);
    final thos = ref.watch(thosPendingProvider);
    final data = overview.value;
    final thosData = thos.value;

    final homework = data?.todos ?? const <TodoItem>[];
    final hall = thosData?.items ?? const <ThosTask>[];
    final (:upcoming, :overdue) = partitionTodos(homework, now: now);
    final upcomingHomework = upcoming;
    final overdueHomework = overdue;

    final homeworkLoading = overview.isLoading && data == null;
    final hallLoading = thos.isLoading && thosData == null;

    final String? homeworkError;
    if (overview.hasError && data == null) {
      homeworkError = runtimeErrorMessage(overview.error!);
    } else if (!homeworkLoading &&
        (data == null || data.source == OverviewSource.unknown)) {
      homeworkError = '概览数据未确认';
    } else {
      homeworkError = data?.sectionErrors.todos;
    }

    final hallNeedsLogin =
        thos.hasError && isServiceSessionProblem(thos.error.toString());
    final String? hallError;
    if (thos.hasError) {
      hallError = hallNeedsLogin ? '登录后查看待办' : thosErrorMessage(thos.error!);
    } else if (!hallLoading && thosData == null) {
      hallError = '待办暂时无法加载';
    } else {
      hallError = null;
    }

    final verifiedEmpty =
        !homeworkLoading &&
        homeworkError == null &&
        data != null &&
        data.source != OverviewSource.unknown &&
        upcomingHomework.isEmpty &&
        overdueHomework.isEmpty &&
        !hallLoading &&
        hallError == null &&
        thosData != null &&
        thosData.complete &&
        hall.isEmpty;

    final homeworkRows = homeworkError == null
        ? (preview
              ? upcomingHomework
                    .take(_homeworkPreviewLimit)
                    .toList(growable: false)
              : upcomingHomework)
        : const <TodoItem>[];
    final visibleOverdueHomework = homeworkError == null
        ? overdueHomework
        : const <TodoItem>[];
    final hallRows = hallError == null
        ? (preview
              ? hall.take(_hallPreviewLimit).toList(growable: false)
              : hall)
        : const <ThosTask>[];
    final hallTap = onHallTap ?? onViewAll;
    final refreshing = (data?.isRefreshing ?? false) || thos.isLoading;

    final allHomeworkOverdueOnly =
        preview &&
        !homeworkLoading &&
        homeworkError == null &&
        data != null &&
        upcomingHomework.isEmpty &&
        visibleOverdueHomework.isNotEmpty &&
        !hallLoading &&
        hallError == null &&
        hall.isEmpty;

    /// Both halves of this card are re-read through the controllers that
    /// already own them.  The service-hall half is only re-read when the card
    /// is actually showing it, so a refresh never starts a read whose result
    /// the card would not display.
    void refreshCard() {
      unawaited(ref.read(overviewProvider.notifier).refresh());
      if (thosData != null || thos.hasError) {
        unawaited(ref.read(thosPendingProvider.notifier).refresh());
      }
    }

    final countParts = <String>[
      if (!verifiedEmpty &&
          !allHomeworkOverdueOnly &&
          data != null &&
          homeworkError == null)
        '作业 ${upcomingHomework.length} 项',
      if (!verifiedEmpty &&
          !allHomeworkOverdueOnly &&
          thosData != null &&
          hallError == null)
        thosData.complete
            ? '服务大厅 ${hall.length} 项待处理'
            : '服务大厅已读取 ${hall.length} 项',
    ];
    final showSummaryOverdueChip =
        !verifiedEmpty &&
        !allHomeworkOverdueOnly &&
        data != null &&
        homeworkError == null &&
        visibleOverdueHomework.isNotEmpty;

    Widget buildHallTooltip(ThosPending pending) => Tooltip(
      message:
          '服务大厅 · '
          '${pending.source == 'cache' ? '上次读取' : '更新于'} '
          '${DateFormat('M月d日 HH:mm').format(campusWallTime(DateTime.parse(pending.generatedAt)))}'
          '${pending.error == null ? '' : '\n${pending.error}'}',
      triggerMode: TooltipTriggerMode.tap,
      child: Icon(
        pending.error == null ? Icons.info_outline : Icons.error_outline,
        size: 16,
        color: Theme.of(context).colorScheme.onSurfaceVariant,
      ),
    );

    return ThudoSurface(
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (title != null)
            ThudoSectionHeader(
              title: title!,
              actionLabel: '全部',
              onAction: onViewAll,
              onRefresh: refreshCard,
              refreshing: refreshing,
              refreshTooltip: '刷新待办事项',
            ),
          if (homeworkLoading || hallLoading)
            const Padding(
              padding: EdgeInsets.only(top: 8),
              child: LinearProgressIndicator(
                minHeight: 2,
                semanticsLabel: '正在加载待办事项',
              ),
            ),
          if (verifiedEmpty)
            const OverviewInlineEmptyState(
              icon: Icons.task_alt,
              message: '暂无待办',
            )
          else ...[
            if (allHomeworkOverdueOnly)
              LayoutBuilder(
                builder: (context, constraints) {
                  final compact = constraints.maxWidth < 260;
                  final theme = Theme.of(context);
                  final colors = ThudoColors.of(context);
                  return Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Row(
                      children: [
                        Icon(Icons.task_alt, size: 18, color: colors.muted),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Wrap(
                            spacing: 8,
                            runSpacing: 6,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              Text(
                                '暂无未过期作业',
                                style: theme.textTheme.bodyMedium?.copyWith(
                                  color: colors.muted,
                                ),
                              ),
                              _OverdueCountBadge(
                                key: overdueCountBadgeKey,
                                count: visibleOverdueHomework.length,
                                onTap: onViewAll,
                              ),
                            ],
                          ),
                        ),
                        OverviewFreshnessBadge(
                          scope: '作业',
                          source: data.source,
                          freshness: data.freshness,
                          generatedAt: data.generatedAt,
                          showTag: !compact,
                        ),
                        if (thosData != null) buildHallTooltip(thosData),
                      ],
                    ),
                  );
                },
              )
            else if (countParts.isNotEmpty || showSummaryOverdueChip)
              LayoutBuilder(
                builder: (context, constraints) {
                  final compact = constraints.maxWidth < 260;
                  return Row(
                    children: [
                      Expanded(
                        child: Wrap(
                          spacing: 8,
                          runSpacing: 4,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            if (countParts.isNotEmpty)
                              Text(
                                countParts.join(' · '),
                                style: Theme.of(context).textTheme.bodyMedium,
                              ),
                            if (showSummaryOverdueChip)
                              _OverdueCountBadge(
                                key: overdueCountBadgeKey,
                                count: visibleOverdueHomework.length,
                                onTap: preview ? onViewAll : null,
                              ),
                          ],
                        ),
                      ),
                      if (data != null && homeworkError == null)
                        OverviewFreshnessBadge(
                          scope: '作业',
                          source: data.source,
                          freshness: data.freshness,
                          generatedAt: data.generatedAt,
                          showTag: !compact,
                        ),
                      if (thosData != null) buildHallTooltip(thosData),
                    ],
                  );
                },
              ),
            for (final item in homeworkRows) _HomeworkTodoRow(item: item),
            if (!preview &&
                homeworkError == null &&
                data != null &&
                upcomingHomework.isEmpty &&
                visibleOverdueHomework.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Text(
                  '暂无未过期作业',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: ThudoColors.of(context).muted,
                  ),
                ),
              ),
            if (homeworkError != null)
              _TodoSourceMessage(
                message: homeworkError,
                onAction: () => ref.read(overviewProvider.notifier).refresh(),
              ),
            for (final task in hallRows)
              _HallTodoRow(task: task, onTap: hallTap),
            if (hallError != null)
              _TodoSourceMessage(
                message: hallError,
                actionLabel: hallNeedsLogin && onLogin != null ? '登录' : '重试',
                needsLogin: hallNeedsLogin && onLogin != null,
                onAction: hallNeedsLogin && onLogin != null
                    ? onLogin
                    : () => ref.read(thosPendingProvider.notifier).refresh(),
              )
            else if (thosData != null &&
                !thosData.complete &&
                thosData.error != null)
              _TodoSourceMessage(message: thosData.error!, warning: true),
            if (!preview && visibleOverdueHomework.isNotEmpty)
              _OverdueHomeworkSection(items: visibleOverdueHomework),
            if (data != null) ...[
              const SizedBox(height: 8),
              Text(
                [
                  if (preview &&
                      homeworkError == null &&
                      upcomingHomework.length > _homeworkPreviewLimit)
                    '作业显示前 $_homeworkPreviewLimit 项，共 ${upcomingHomework.length} 项',
                  if (preview &&
                      hallError == null &&
                      hall.length > _hallPreviewLimit)
                    '服务大厅显示前 $_hallPreviewLimit 项，共 ${hall.length} 项',
                  overviewProvenance(data),
                  if (data.isRefreshing) '正在更新',
                  if (data.refreshError != null)
                    data.refreshError!
                  else if (data.freshness == OverviewFreshness.stale)
                    '正在显示上次记录，内容可能已有变化',
                ].join(' · '),
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
          ],
        ],
      ),
    );
  }
}

class _OverdueCountBadge extends StatelessWidget {
  const _OverdueCountBadge({
    super.key,
    required this.count,
    this.labelPrefix = '已过期 ',
    this.onTap,
  });

  final int count;
  final String labelPrefix;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final danger = ThudoColors.of(context).danger;
    final badge = Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: danger.withValues(alpha: isDark ? 0.22 : 0.12),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(
          color: danger.withValues(alpha: isDark ? 0.45 : 0.28),
        ),
      ),
      child: Text(
        '$labelPrefix$count',
        style: theme.textTheme.labelMedium?.copyWith(
          color: danger,
          fontWeight: FontWeight.w700,
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
      ),
    );
    if (onTap == null) {
      return badge;
    }
    return Material(
      type: MaterialType.transparency,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(999),
        child: badge,
      ),
    );
  }
}

class _OverdueHomeworkSection extends StatefulWidget {
  const _OverdueHomeworkSection({required this.items});

  final List<TodoItem> items;

  @override
  State<_OverdueHomeworkSection> createState() =>
      _OverdueHomeworkSectionState();
}

class _OverdueHomeworkSectionState extends State<_OverdueHomeworkSection> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = ThudoColors.of(context);
    final danger = colors.danger;
    final isDark = theme.brightness == Brightness.dark;

    return Padding(
      padding: const EdgeInsets.only(top: 14),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: danger.withValues(alpha: isDark ? 0.08 : 0.04),
          borderRadius: BorderRadius.circular(ThudoMetrics.smallRadius),
          border: Border.all(
            color: danger.withValues(alpha: isDark ? 0.28 : 0.20),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Material(
              type: MaterialType.transparency,
              child: InkWell(
                key: CampusTodoCard.overdueSectionToggleKey,
                onTap: () => setState(() => _expanded = !_expanded),
                borderRadius: BorderRadius.circular(ThudoMetrics.smallRadius),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.history_toggle_off_rounded,
                        size: 18,
                        color: danger,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          '已过期作业',
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      _OverdueCountBadge(
                        key: CampusTodoCard.overdueSectionCountKey,
                        count: widget.items.length,
                        labelPrefix: '',
                      ),
                      const SizedBox(width: 6),
                      Icon(
                        _expanded
                            ? Icons.expand_less_rounded
                            : Icons.expand_more_rounded,
                        size: 20,
                        color: colors.muted,
                      ),
                    ],
                  ),
                ),
              ),
            ),
            if (_expanded)
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Divider(
                      height: 1,
                      color: danger.withValues(alpha: isDark ? 0.24 : 0.16),
                    ),
                    for (final item in widget.items)
                      _HomeworkTodoRow(item: item, overdue: true),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _HomeworkTodoRow extends StatelessWidget {
  const _HomeworkTodoRow({required this.item, this.overdue = false});

  final TodoItem item;
  final bool overdue;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = ThudoColors.of(context);
    final deadlineText = item.dueAtUtc == null
        ? item.dueLabel
        : (overdue ? '已过期 · 截止 ${item.dueLabel}' : '截止 ${item.dueLabel}');
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            overdue
                ? Icons.assignment_late_outlined
                : Icons.assignment_outlined,
            size: 18,
            color: overdue ? colors.danger : theme.colorScheme.primary,
            semanticLabel: overdue ? '已过期作业' : '课程作业',
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodyLarge,
                ),
                if (item.description != null) ...[
                  const SizedBox(height: 2),
                  Text(item.description!, style: theme.textTheme.bodySmall),
                ],
                const SizedBox(height: 3),
                Text(
                  deadlineText,
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: overdue ? colors.danger : colors.muted,
                    fontWeight: overdue ? FontWeight.w600 : null,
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

class _HallTodoRow extends StatelessWidget {
  const _HallTodoRow({required this.task, this.onTap});

  final ThosTask task;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final returned = task.status == '退回修改';
    final subtitle = [
      task.status,
      if (task.node.isNotEmpty) task.node,
    ].join(' · ');
    final content = Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            returned
                ? Icons.assignment_return_outlined
                : Icons.pending_actions_outlined,
            size: 18,
            color: returned
                ? theme.colorScheme.error
                : theme.colorScheme.tertiary,
            semanticLabel: '服务大厅',
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  task.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodyLarge,
                ),
                const SizedBox(height: 3),
                Text(
                  subtitle,
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: ThudoColors.of(context).muted,
                  ),
                ),
              ],
            ),
          ),
          if (onTap != null)
            Icon(
              Icons.chevron_right,
              size: 16,
              color: ThudoColors.of(context).faint,
            ),
        ],
      ),
    );
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: onTap == null
          ? content
          : InkWell(
              onTap: onTap,
              borderRadius: BorderRadius.circular(ThudoMetrics.smallRadius),
              child: content,
            ),
    );
  }
}

class _TodoSourceMessage extends StatelessWidget {
  const _TodoSourceMessage({
    required this.message,
    this.actionLabel = '重试',
    this.onAction,
    this.warning = false,
    this.needsLogin = false,
  });

  final String message;
  final String actionLabel;
  final VoidCallback? onAction;
  final bool warning;
  final bool needsLogin;

  @override
  Widget build(BuildContext context) {
    final color = warning
        ? Theme.of(context).colorScheme.onSurfaceVariant
        : Theme.of(context).colorScheme.error;
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                warning ? Icons.info_outline : Icons.error_outline,
                size: 16,
                color: color,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  message,
                  style: Theme.of(
                    context,
                  ).textTheme.bodySmall?.copyWith(color: color),
                ),
              ),
            ],
          ),
          if (onAction != null) ...[
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: onAction,
              icon: Icon(needsLogin ? Icons.login : Icons.refresh, size: 18),
              label: Text(actionLabel),
            ),
          ],
        ],
      ),
    );
  }
}

class CampusTodosPage extends ConsumerWidget {
  const CampusTodosPage({super.key, this.onLogin, this.now});

  final VoidCallback? onLogin;
  final DateTime? now;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final overview = ref.watch(overviewProvider);
    final thos = ref.watch(thosPendingProvider);
    void openHall() => Navigator.of(context).push<void>(
      MaterialPageRoute<void>(builder: (_) => const ThosPendingPage()),
    );
    return Scaffold(
      appBar: AppBar(
        title: const Text('待办事项'),
        actions: [
          TextButton(onPressed: openHall, child: const Text('服务大厅')),
          IconButton(
            tooltip: '刷新待办事项',
            onPressed:
                overview.isLoading ||
                    overview.value?.isRefreshing == true ||
                    thos.isLoading
                ? null
                : () async {
                    await Future.wait([
                      ref.read(overviewProvider.notifier).refresh(),
                      ref.read(thosPendingProvider.notifier).refresh(),
                    ]);
                  },
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 900),
              child: CampusTodoCard(
                preview: false,
                title: null,
                onLogin: onLogin,
                onHallTap: openHall,
                now: now,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
