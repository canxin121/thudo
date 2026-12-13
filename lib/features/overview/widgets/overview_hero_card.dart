import 'package:material_ui/material_ui.dart';

import '../../../core/core.dart' show ThudoTappable;

import '../overview_data.dart';
import '../overview_theme.dart';

/// Bento Hero Focus Card for THUdo's Overview page.
///
/// Surfaces the user's next upcoming course and highest-priority incomplete
/// todo in a tonal-gradient surface that adapts automatically to light/dark
/// themes and the active primary seed color.
class OverviewHeroCard extends StatelessWidget {
  const OverviewHeroCard({
    super.key,
    required this.data,
    required this.todoCompletion,
    this.onOpenSchedule,
    this.onOpenTodos,
    this.now,
  });

  static const double wideBreakpoint = 600;

  static const Key scheduleSlotKey = Key('overview_hero_schedule_slot');
  static const Key todoSlotKey = Key('overview_hero_todo_slot');
  static const Key loadingPlaceholderKey = Key('overview_hero_loading');
  static const Key overdueBadgeKey = Key('overview_hero_overdue_badge');

  final OverviewData data;
  final List<bool> todoCompletion;
  final VoidCallback? onOpenSchedule;
  final VoidCallback? onOpenTodos;
  final DateTime? now;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final gradientStart = Color.alphaBlend(
      scheme.primary.withValues(alpha: isDark ? 0.18 : 0.08),
      isDark ? scheme.surfaceContainerLow : scheme.surface,
    );
    final gradientEnd = Color.alphaBlend(
      scheme.primaryContainer.withValues(alpha: isDark ? 0.24 : 0.44),
      isDark ? scheme.surfaceContainer : scheme.surfaceContainerLowest,
    );

    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [gradientStart, gradientEnd],
        ),
        borderRadius: BorderRadius.circular(ThudoMetrics.cardRadius),
        border: Border.all(
          color: scheme.primary.withValues(alpha: isDark ? 0.28 : 0.16),
        ),
        boxShadow: [
          BoxShadow(
            color: scheme.primary.withValues(alpha: isDark ? 0.12 : 0.06),
            blurRadius: 18,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final isWide = constraints.maxWidth >= wideBreakpoint;

            if (data.isLoading) {
              return _HeroLoadingPlaceholder(
                key: loadingPlaceholderKey,
                isWide: isWide,
              );
            }

            final scheduleSlot = _buildScheduleSlot(context);
            final todoSlot = _buildTodoSlot(context);

            if (isWide) {
              return IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(child: scheduleSlot),
                    const SizedBox(width: 12),
                    Expanded(child: todoSlot),
                  ],
                ),
              );
            }

            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                scheduleSlot,
                const SizedBox(height: 10),
                todoSlot,
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _buildScheduleSlot(BuildContext context) {
    final upcoming = upcomingCourses(data.courses, now: now);
    final Course? nextCourse = upcoming.isNotEmpty ? upcoming.first : null;

    final String statusLabel;
    final bool isActive;
    final String title;
    final String subtitle;

    if (nextCourse != null) {
      statusLabel = '今日待上';
      isActive = true;
      title = nextCourse.title;
      subtitle = _formatCourseMeta(nextCourse);
    } else if (data.courses.isNotEmpty) {
      statusLabel = '今日已完课';
      isActive = false;
      title = '今日课程已全部结束';
      subtitle = '点击查看完整课表';
    } else {
      statusLabel = '今日无课';
      isActive = false;
      title = '今日暂无课程安排';
      subtitle = '点击查看本周课表';
    }

    return _HeroFocusSlot(
      key: scheduleSlotKey,
      icon: Icons.schedule_rounded,
      sectionLabel: '下一节课程',
      badgeLabel: statusLabel,
      badgeActive: isActive,
      title: title,
      subtitle: subtitle,
      onTap: onOpenSchedule,
    );
  }

  Widget _buildTodoSlot(BuildContext context) {
    final effectiveTodos = <TodoItem>[
      for (var i = 0; i < data.todos.length; i++)
        if (!_isTodoCompleted(i))
          data.todos[i].isCompleted
              ? TodoItem(
                  title: data.todos[i].title,
                  dueLabel: data.todos[i].dueLabel,
                  dueAtUtc: data.todos[i].dueAtUtc,
                  description: data.todos[i].description,
                  isCompleted: false,
                )
              : data.todos[i],
    ];
    final (:upcoming, :overdue) = partitionTodos(effectiveTodos, now: now);
    final TodoItem? focusTodo = upcoming.isNotEmpty ? upcoming.first : null;
    final overdueCount = overdue.length;

    final String? badgeLabel;
    final bool badgeActive;
    final String title;
    final String subtitle;

    if (focusTodo != null) {
      badgeLabel = '剩余 ${upcoming.length} 项';
      badgeActive = true;
      title = focusTodo.title;
      subtitle = _formatTodoMeta(focusTodo);
    } else if (overdueCount > 0) {
      badgeLabel = null;
      badgeActive = false;
      title = '暂无未过期待办';
      subtitle = '点击查看全部待办事项';
    } else {
      badgeLabel = '0 项待办';
      badgeActive = false;
      title = '待办已全部完成';
      subtitle = data.todos.isEmpty ? '当前没有待办事项' : '做得不错，点击查看全部待办';
    }

    return _HeroFocusSlot(
      key: todoSlotKey,
      icon: Icons.task_alt_rounded,
      sectionLabel: '近期焦点待办',
      badgeLabel: badgeLabel,
      badgeActive: badgeActive,
      overdueCount: overdueCount,
      useTabularFigures: true,
      title: title,
      subtitle: subtitle,
      onTap: onOpenTodos,
    );
  }

  bool _isTodoCompleted(int index) {
    if (index >= 0 && index < todoCompletion.length) {
      return todoCompletion[index];
    }
    return data.todos[index].isCompleted;
  }

  String _formatCourseMeta(Course course) {
    final start = course.startTime.trim();
    final end = course.endTime.trim();
    final time = switch ((start.isNotEmpty, end.isNotEmpty)) {
      (true, true) => '$start–$end',
      (true, false) => start,
      (false, true) => end,
      (false, false) => '',
    };
    final location = course.location.trim();
    final parts = <String>[
      if (time.isNotEmpty) time,
      if (location.isNotEmpty) location,
    ];
    return parts.isEmpty ? '点击查看课程详情' : parts.join(' · ');
  }

  String _formatTodoMeta(TodoItem item) {
    final due = item.dueLabel.trim();
    final desc = item.description?.trim() ?? '';
    final parts = <String>[
      if (due.isNotEmpty) due,
      if (desc.isNotEmpty) desc,
    ];
    return parts.isEmpty ? '点击查看待办详情' : parts.join(' · ');
  }
}

class _HeroFocusSlot extends StatelessWidget {
  const _HeroFocusSlot({
    super.key,
    required this.icon,
    required this.sectionLabel,
    required this.badgeLabel,
    required this.badgeActive,
    required this.title,
    required this.subtitle,
    this.overdueCount = 0,
    this.useTabularFigures = false,
    this.onTap,
  });

  final IconData icon;
  final String sectionLabel;
  final String? badgeLabel;
  final bool badgeActive;
  final int overdueCount;
  final String title;
  final String subtitle;
  final bool useTabularFigures;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final danger = ThudoColors.of(context).danger;

    final tileSurface = isDark
        ? scheme.surface.withValues(alpha: 0.52)
        : scheme.surface.withValues(alpha: 0.84);
    final tileBorder = scheme.outlineVariant.withValues(
      alpha: isDark ? 0.45 : 0.65,
    );
    final badgeBackground = badgeActive
        ? scheme.primaryContainer
        : scheme.surfaceContainerHighest;
    final badgeForeground = badgeActive
        ? scheme.onPrimaryContainer
        : scheme.onSurfaceVariant;

    final primaryBadge = badgeLabel == null
        ? null
        : Container(
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
            decoration: BoxDecoration(
              color: badgeBackground,
              borderRadius: BorderRadius.circular(999),
            ),
            child: Text(
              badgeLabel!,
              style: theme.textTheme.labelSmall?.copyWith(
                color: badgeForeground,
                fontWeight: FontWeight.w600,
                fontFeatures: useTabularFigures
                    ? const [FontFeature.tabularFigures()]
                    : null,
              ),
            ),
          );

    final overdueBadge = overdueCount > 0
        ? Container(
            key: OverviewHeroCard.overdueBadgeKey,
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
            decoration: BoxDecoration(
              color: danger.withValues(alpha: isDark ? 0.22 : 0.12),
              borderRadius: BorderRadius.circular(999),
              border: Border.all(
                color: danger.withValues(alpha: isDark ? 0.45 : 0.28),
              ),
            ),
            child: Text(
              '已过期 $overdueCount',
              style: theme.textTheme.labelSmall?.copyWith(
                color: danger,
                fontWeight: FontWeight.w700,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          )
        : null;

    return Material(
      color: tileSurface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(ThudoMetrics.controlRadius),
        side: BorderSide(color: tileBorder),
      ),
      clipBehavior: Clip.antiAlias,
      child: ThudoTappable(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              SizedBox(
                width: double.infinity,
                child: Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 26,
                          height: 26,
                          decoration: BoxDecoration(
                            color: scheme.primary.withValues(
                              alpha: isDark ? 0.22 : 0.11,
                            ),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Icon(icon, size: 15, color: scheme.primary),
                        ),
                        const SizedBox(width: 8),
                        Flexible(
                          child: Text(
                            sectionLabel,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.labelMedium?.copyWith(
                              color: scheme.onSurfaceVariant,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        ?primaryBadge,
                        ?overdueBadge,
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.titleMedium?.copyWith(
                  color: scheme.onSurface,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 4),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                  if (onTap != null) ...[
                    const SizedBox(width: 6),
                    Icon(
                      Icons.arrow_forward_ios_rounded,
                      size: 12,
                      color: scheme.primary.withValues(alpha: 0.72),
                    ),
                  ],
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _HeroLoadingPlaceholder extends StatelessWidget {
  const _HeroLoadingPlaceholder({super.key, required this.isWide});

  final bool isWide;

  @override
  Widget build(BuildContext context) {
    final slotA = _LoadingSlotSkeleton();
    final slotB = _LoadingSlotSkeleton();

    if (isWide) {
      return Row(
        children: [
          Expanded(child: slotA),
          const SizedBox(width: 12),
          Expanded(child: slotB),
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        slotA,
        const SizedBox(height: 10),
        slotB,
      ],
    );
  }
}

class _LoadingSlotSkeleton extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final barColor = scheme.onSurface.withValues(alpha: isDark ? 0.12 : 0.08);
    final surfaceColor = isDark
        ? scheme.surface.withValues(alpha: 0.45)
        : scheme.surface.withValues(alpha: 0.72);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: surfaceColor,
        borderRadius: BorderRadius.circular(ThudoMetrics.controlRadius),
        border: Border.all(
          color: scheme.outlineVariant.withValues(alpha: isDark ? 0.38 : 0.55),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              _SkeletonBar(width: 84, height: 14, color: barColor),
              const Spacer(),
              _SkeletonBar(width: 56, height: 18, radius: 999, color: barColor),
            ],
          ),
          const SizedBox(height: 12),
          _SkeletonBar(width: 160, height: 16, color: barColor),
          const SizedBox(height: 8),
          _SkeletonBar(width: 120, height: 12, color: barColor),
        ],
      ),
    );
  }
}

class _SkeletonBar extends StatelessWidget {
  const _SkeletonBar({
    required this.width,
    required this.height,
    required this.color,
    this.radius = 6,
  });

  final double width;
  final double height;
  final Color color;
  final double radius;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(radius),
      ),
    );
  }
}
