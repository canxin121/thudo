import 'package:material_ui/material_ui.dart';

import '../../../core/core.dart'
    show ThudoProgressRing, ThudoPulseDot, ThudoTappable, ThudoThemeExtension;
import '../../../core/course_color.dart';
import '../../../data/campus_clock.dart';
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
  static const double sideBySideBreakpoint = 320;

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
      child: LayoutBuilder(
        builder: (context, constraints) {
          final isWide = constraints.maxWidth >= wideBreakpoint;
          final isSideBySide = constraints.maxWidth >= sideBySideBreakpoint;
          final isCompact = isSideBySide && !isWide;

          final Widget content;
          if (data.isLoading && data.source == OverviewSource.unknown) {
            content = _HeroLoadingPlaceholder(
              key: loadingPlaceholderKey,
              isSideBySide: isSideBySide,
              compact: isCompact,
            );
          } else {
            final scheduleSlot = _buildScheduleSlot(
              context,
              compact: isCompact,
            );
            final todoSlot = _buildTodoSlot(context, compact: isCompact);

            if (isSideBySide) {
              content = IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(child: scheduleSlot),
                    SizedBox(width: isCompact ? 8 : 12),
                    Expanded(child: todoSlot),
                  ],
                ),
              );
            } else {
              content = Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  scheduleSlot,
                  const SizedBox(height: 10),
                  todoSlot,
                ],
              );
            }
          }

          return Padding(
            padding: EdgeInsets.all(isCompact ? 10 : 14),
            child: content,
          );
        },
      ),
    );
  }

  Widget _buildScheduleSlot(BuildContext context, {bool compact = false}) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final tokens = ThudoThemeExtension.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final reference = campusWallTime(now ?? DateTime.now());

    final upcoming = upcomingCourses(data.courses, now: now);
    final Course? nextCourse = upcoming.isNotEmpty ? upcoming.first : null;

    if (nextCourse != null) {
      final accent = nextCourse.isExam
          ? tokens.danger
          : courseAccentColor(
              title: nextCourse.title,
              courseId: nextCourse.courseId,
              brightness: theme.brightness,
            );
      final timeRange = _formatTimeRange(nextCourse);
      final detail = parseScheduleDetailInfo(
        location: nextCourse.location,
        description: nextCourse.description,
      );

      final Widget badge;
      double? elapsedProgress;
      Color? leadingBarColor;
      Color? slotTint;
      Color? slotBorderOverride;

      final isCurrentNow = isCourseOngoingAt(nextCourse, reference);
      if (isCurrentNow) {
        final remainingMins = _remainingMinutes(nextCourse, reference);
        final liveLabel = remainingMins != null
            ? '进行中 · 剩 $remainingMins 分钟'
            : '进行中';
        elapsedProgress = _courseElapsedProgress(nextCourse, reference);
        leadingBarColor = accent;
        slotTint = accent.withValues(alpha: isDark ? 0.14 : 0.08);
        slotBorderOverride = accent.withValues(alpha: isDark ? 0.42 : 0.30);
        badge = Container(
          padding: EdgeInsets.symmetric(
            horizontal: compact ? 6 : 9,
            vertical: compact ? 2 : 3,
          ),
          decoration: BoxDecoration(
            color: accent.withValues(alpha: isDark ? 0.24 : 0.14),
            borderRadius: BorderRadius.circular(999),
            border: Border.all(
              color: accent.withValues(alpha: isDark ? 0.44 : 0.28),
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              ThudoPulseDot(color: accent, size: compact ? 6 : 7),
              SizedBox(width: compact ? 4 : 5),
              Flexible(
                child: Text(
                  liveLabel,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelSmall?.copyWith(
                    fontSize: compact ? 10.5 : null,
                    color: accent,
                    fontWeight: FontWeight.w700,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
            ],
          ),
        );
      } else if (nextCourse.isExam) {
        leadingBarColor = tokens.danger;
        slotTint = tokens.danger.withValues(alpha: isDark ? 0.12 : 0.06);
        slotBorderOverride = tokens.danger.withValues(
          alpha: isDark ? 0.40 : 0.28,
        );
        badge = _HeroPill(
          label: '考试',
          backgroundColor: tokens.danger.withValues(
            alpha: isDark ? 0.22 : 0.12,
          ),
          foregroundColor: tokens.danger,
          borderColor: tokens.danger.withValues(alpha: isDark ? 0.42 : 0.28),
          bold: true,
          compact: compact,
        );
      } else {
        final minsUntilStart = _minutesUntilStart(nextCourse, reference);
        final countdownLabel = minsUntilStart != null
            ? '$minsUntilStart 分钟后'
            : '今日待上';
        badge = _HeroPill(
          label: countdownLabel,
          backgroundColor: minsUntilStart != null
              ? tokens.warning.withValues(alpha: isDark ? 0.22 : 0.13)
              : scheme.primaryContainer,
          foregroundColor: minsUntilStart != null
              ? tokens.warning
              : scheme.onPrimaryContainer,
          borderColor: minsUntilStart != null
              ? tokens.warning.withValues(alpha: isDark ? 0.42 : 0.28)
              : null,
          tabular: minsUntilStart != null,
          bold: minsUntilStart != null,
          compact: compact,
        );
      }

      final Widget metaWidget;
      final metaBaseStyle = compact
          ? theme.textTheme.bodySmall?.copyWith(fontSize: 11.5, height: 1.3)
          : theme.textTheme.bodySmall;
      if (nextCourse.isExam) {
        metaWidget = Wrap(
          spacing: compact ? 4 : 6,
          runSpacing: 4,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            if (timeRange.isNotEmpty)
              _HeroMetaChip(
                icon: Icons.schedule_rounded,
                label: timeRange,
                accent: tokens.danger,
                monospace: true,
                compact: compact,
              ),
            if (detail.room != null && detail.room!.isNotEmpty)
              _HeroMetaChip(
                icon: Icons.place_outlined,
                label: detail.room!,
                accent: scheme.onSurfaceVariant,
                compact: compact,
              ),
            if (detail.seat != null && detail.seat!.isNotEmpty)
              _HeroMetaChip(
                label: '座 ${detail.seat!}',
                accent: tokens.danger,
                highlighted: true,
                compact: compact,
              ),
          ],
        );
      } else {
        final location = nextCourse.location.trim();
        if (timeRange.isEmpty && location.isEmpty) {
          metaWidget = Text(
            '点击查看课程详情',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: metaBaseStyle?.copyWith(color: scheme.onSurfaceVariant),
          );
        } else {
          metaWidget = Text.rich(
            TextSpan(
              children: [
                if (timeRange.isNotEmpty)
                  TextSpan(
                    text: timeRange,
                    style: metaBaseStyle?.copyWith(
                      color: accent,
                      fontWeight: FontWeight.w600,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                if (timeRange.isNotEmpty && location.isNotEmpty)
                  TextSpan(
                    text: ' · ',
                    style: metaBaseStyle?.copyWith(
                      color: scheme.onSurfaceVariant.withValues(alpha: 0.65),
                    ),
                  ),
                if (location.isNotEmpty)
                  TextSpan(
                    text: location,
                    style: metaBaseStyle?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
              ],
            ),
            maxLines: compact ? 2 : 1,
            overflow: TextOverflow.ellipsis,
          );
        }
      }

      return _HeroFocusSlot(
        key: scheduleSlotKey,
        icon: nextCourse.isExam
            ? Icons.edit_note_rounded
            : Icons.schedule_rounded,
        iconAccent: nextCourse.isExam
            ? tokens.danger
            : isCurrentNow
            ? accent
            : null,
        sectionLabel: '下一节课程',
        badges: [badge],
        title: nextCourse.title,
        subtitleWidget: metaWidget,
        leadingAccentColor: leadingBarColor,
        surfaceTint: slotTint,
        borderColorOverride: slotBorderOverride,
        bottomProgress: elapsedProgress,
        bottomProgressColor: accent,
        compact: compact,
        onTap: onOpenSchedule,
      );
    }

    final bool allFinished = data.courses.isNotEmpty;
    final statusLabel = allFinished ? '今日已完课' : '今日无课';
    final title = allFinished ? '今日课程已全部结束' : '今日暂无课程安排';
    final subtitle = allFinished ? '点击查看完整课表' : '点击查看本周课表';

    return _HeroFocusSlot(
      key: scheduleSlotKey,
      icon: allFinished
          ? Icons.check_circle_outline_rounded
          : Icons.event_available_rounded,
      iconAccent: tokens.success,
      sectionLabel: '下一节课程',
      badges: [
        _HeroPill(
          label: statusLabel,
          backgroundColor: tokens.success.withValues(
            alpha: isDark ? 0.22 : 0.12,
          ),
          foregroundColor: tokens.success,
          borderColor: tokens.success.withValues(alpha: isDark ? 0.36 : 0.22),
          compact: compact,
        ),
      ],
      title: title,
      subtitle: subtitle,
      compact: compact,
      onTap: onOpenSchedule,
    );
  }

  Widget _buildTodoSlot(BuildContext context, {bool compact = false}) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final tokens = ThudoThemeExtension.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final referenceUtc = (now ?? DateTime.now()).toUtc();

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

    final badges = <Widget>[];
    final String title;
    Widget? subtitleWidget;
    String? subtitle;
    final Widget trailingMeter;

    if (focusTodo != null) {
      final urgency = _todoUrgency(
        dueAtUtc: focusTodo.dueAtUtc,
        referenceUtc: referenceUtc,
        scheme: scheme,
        tokens: tokens,
      );
      badges.add(
        _HeroPill(
          label: '剩余 ${upcoming.length} 项',
          backgroundColor: scheme.primaryContainer,
          foregroundColor: scheme.onPrimaryContainer,
          tabular: true,
          compact: compact,
        ),
      );
      title = focusTodo.title;

      final courseName = extractCourseTitleFromTodoDescription(
        focusTodo.description,
      );
      final courseColor = courseName == null
          ? null
          : courseAccentColor(
              title: courseName,
              brightness: theme.brightness,
            );
      final due = focusTodo.dueLabel.trim();
      final desc = focusTodo.description?.trim() ?? '';

      if (due.isEmpty && desc.isEmpty) {
        subtitle = '点击查看待办详情';
      } else {
        final metaBaseStyle = compact
            ? theme.textTheme.bodySmall?.copyWith(fontSize: 11.5, height: 1.3)
            : theme.textTheme.bodySmall;
        final richMeta = Text.rich(
          TextSpan(
            children: [
              if (due.isNotEmpty)
                TextSpan(
                  text: due,
                  style: metaBaseStyle?.copyWith(
                    color: focusTodo.dueAtUtc != null
                        ? urgency.color
                        : scheme.onSurfaceVariant,
                    fontWeight: focusTodo.dueAtUtc != null
                        ? FontWeight.w600
                        : null,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              if (due.isNotEmpty && desc.isNotEmpty)
                TextSpan(
                  text: ' · ',
                  style: metaBaseStyle?.copyWith(
                    color: scheme.onSurfaceVariant.withValues(alpha: 0.65),
                  ),
                ),
              if (desc.isNotEmpty)
                TextSpan(
                  text: desc,
                  style: metaBaseStyle?.copyWith(
                    color: courseColor ?? scheme.onSurfaceVariant,
                    fontWeight: courseColor != null ? FontWeight.w600 : null,
                  ),
                ),
            ],
          ),
          maxLines: compact ? 2 : 1,
          overflow: TextOverflow.ellipsis,
        );
        subtitleWidget = courseColor == null
            ? richMeta
            : Row(
                crossAxisAlignment: compact
                    ? CrossAxisAlignment.start
                    : CrossAxisAlignment.center,
                children: [
                  Padding(
                    padding: EdgeInsets.only(top: compact ? 4.5 : 0),
                    child: Container(
                      width: compact ? 6 : 7,
                      height: compact ? 6 : 7,
                      decoration: BoxDecoration(
                        color: courseColor,
                        shape: BoxShape.circle,
                      ),
                    ),
                  ),
                  SizedBox(width: compact ? 4 : 5),
                  Expanded(child: richMeta),
                ],
              );
      }

      trailingMeter = ThudoProgressRing(
        value: urgency.fill,
        size: 36,
        strokeWidth: 3.5,
        activeColor: urgency.color,
        centerText: '${upcoming.length}',
        centerTextStyle: theme.textTheme.labelSmall?.copyWith(
          color: urgency.color,
          fontWeight: FontWeight.w700,
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
      );
    } else if (overdueCount > 0) {
      title = '暂无未过期待办';
      subtitle = '点击查看全部待办事项';
      trailingMeter = ThudoProgressRing(
        value: 1.0,
        size: 36,
        strokeWidth: 3.5,
        activeColor: tokens.danger,
        centerText: '$overdueCount',
        centerTextStyle: theme.textTheme.labelSmall?.copyWith(
          color: tokens.danger,
          fontWeight: FontWeight.w700,
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
      );
    } else {
      badges.add(
        _HeroPill(
          label: '0 项待办',
          backgroundColor: tokens.success.withValues(
            alpha: isDark ? 0.22 : 0.12,
          ),
          foregroundColor: tokens.success,
          borderColor: tokens.success.withValues(alpha: isDark ? 0.36 : 0.22),
          tabular: true,
          compact: compact,
        ),
      );
      title = '待办已全部完成';
      subtitle = data.todos.isEmpty ? '当前没有待办事项' : '做得不错，点击查看全部待办';
      trailingMeter = ThudoProgressRing(
        value: 1.0,
        size: 36,
        strokeWidth: 3.5,
        activeColor: tokens.success,
        center: Icon(Icons.check_rounded, size: 16, color: tokens.success),
      );
    }

    if (overdueCount > 0) {
      final danger = ThudoColors.of(context).danger;
      badges.add(
        Container(
          key: OverviewHeroCard.overdueBadgeKey,
          padding: EdgeInsets.symmetric(
            horizontal: compact ? 6 : 9,
            vertical: compact ? 2 : 3,
          ),
          decoration: BoxDecoration(
            color: danger.withValues(alpha: isDark ? 0.22 : 0.12),
            borderRadius: BorderRadius.circular(999),
            border: Border.all(
              color: danger.withValues(alpha: isDark ? 0.45 : 0.28),
            ),
          ),
          child: Text(
            '已过期 $overdueCount',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.labelSmall?.copyWith(
              fontSize: compact ? 10.5 : null,
              color: danger,
              fontWeight: FontWeight.w700,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ),
      );
    }

    return _HeroFocusSlot(
      key: todoSlotKey,
      icon: Icons.task_alt_rounded,
      iconAccent: focusTodo == null && overdueCount == 0
          ? tokens.success
          : overdueCount > 0 && focusTodo == null
          ? tokens.danger
          : null,
      sectionLabel: '近期焦点待办',
      badges: badges,
      title: title,
      subtitle: subtitle,
      subtitleWidget: subtitleWidget,
      trailingWidget: compact ? null : trailingMeter,
      compact: compact,
      onTap: onOpenTodos,
    );
  }

  bool _isTodoCompleted(int index) {
    if (index >= 0 && index < todoCompletion.length) {
      return todoCompletion[index];
    }
    return data.todos[index].isCompleted;
  }

  static String _formatTimeRange(Course course) {
    final start = course.startTime.trim();
    final end = course.endTime.trim();
    return switch ((start.isNotEmpty, end.isNotEmpty)) {
      (true, true) => '$start–$end',
      (true, false) => start,
      (false, true) => end,
      (false, false) => '',
    };
  }

  static int? _parseMinutesOfDay(String raw) {
    final match = RegExp(r'^(\d{1,2}):(\d{2})$').firstMatch(raw.trim());
    if (match == null) return null;
    final h = int.tryParse(match.group(1)!);
    final m = int.tryParse(match.group(2)!);
    if (h == null || m == null || h < 0 || h > 23 || m < 0 || m > 59) {
      return null;
    }
    return h * 60 + m;
  }

  static int? _remainingMinutes(Course course, DateTime reference) {
    final endsAt = course.endsAt;
    if (endsAt == null) return null;
    final diff = endsAt.difference(reference).inMinutes;
    if (diff <= 0) return 1;
    return diff;
  }

  static double _courseElapsedProgress(Course course, DateTime reference) {
    final startMin = _parseMinutesOfDay(course.startTime);
    final endMin = _parseMinutesOfDay(course.endTime);
    if (startMin != null && endMin != null && endMin > startMin) {
      final total = endMin - startMin;
      final remaining = _remainingMinutes(course, reference);
      if (remaining != null) {
        final elapsed = (total - remaining).clamp(0, total);
        return (elapsed / total).clamp(0.06, 1.0);
      }
      final nowMin = reference.hour * 60 + reference.minute;
      final elapsed = (nowMin - startMin).clamp(0, total);
      return (elapsed / total).clamp(0.06, 1.0);
    }
    return 0.5;
  }

  static int? _minutesUntilStart(Course course, DateTime reference) {
    final endsAt = course.endsAt;
    if (endsAt == null) return null;
    if (endsAt.year != reference.year ||
        endsAt.month != reference.month ||
        endsAt.day != reference.day) {
      return null;
    }
    final startMin = _parseMinutesOfDay(course.startTime);
    if (startMin == null) return null;
    final startAt = DateTime.utc(
      endsAt.year,
      endsAt.month,
      endsAt.day,
      startMin ~/ 60,
      startMin % 60,
    );
    final diff = startAt.difference(reference).inMinutes;
    if (diff > 0 && diff <= 60) {
      return diff;
    }
    return null;
  }

  static ({Color color, double fill}) _todoUrgency({
    required DateTime? dueAtUtc,
    required DateTime referenceUtc,
    required ColorScheme scheme,
    required ThudoThemeExtension tokens,
  }) {
    if (dueAtUtc == null) {
      return (color: scheme.primary, fill: 0.25);
    }
    final diff = dueAtUtc.difference(referenceUtc);
    if (diff.inHours < 6) {
      return (color: tokens.danger, fill: 0.92);
    }
    if (diff.inHours < 24) {
      return (color: tokens.warning, fill: 0.72);
    }
    if (diff.inDays < 3) {
      return (color: tokens.info, fill: 0.48);
    }
    return (color: scheme.primary, fill: 0.28);
  }
}

class _HeroPill extends StatelessWidget {
  const _HeroPill({
    required this.label,
    required this.backgroundColor,
    required this.foregroundColor,
    this.borderColor,
    this.tabular = false,
    this.bold = false,
    this.compact = false,
  });

  final String label;
  final Color backgroundColor;
  final Color foregroundColor;
  final Color? borderColor;
  final bool tabular;
  final bool bold;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 6 : 9,
        vertical: compact ? 2 : 3,
      ),
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(999),
        border: borderColor == null ? null : Border.all(color: borderColor!),
      ),
      child: Text(
        label,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
          fontSize: compact ? 10.5 : null,
          color: foregroundColor,
          fontWeight: bold ? FontWeight.w700 : FontWeight.w600,
          fontFeatures: tabular ? const [FontFeature.tabularFigures()] : null,
        ),
      ),
    );
  }
}

class _HeroMetaChip extends StatelessWidget {
  const _HeroMetaChip({
    required this.label,
    required this.accent,
    this.icon,
    this.monospace = false,
    this.highlighted = false,
    this.compact = false,
  });

  final String label;
  final Color accent;
  final IconData? icon;
  final bool monospace;
  final bool highlighted;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 5 : 7,
        vertical: 2,
      ),
      decoration: BoxDecoration(
        color: highlighted
            ? accent.withValues(alpha: isDark ? 0.22 : 0.12)
            : theme.colorScheme.surfaceContainerHighest.withValues(
                alpha: isDark ? 0.50 : 0.65,
              ),
        borderRadius: BorderRadius.circular(6),
        border: highlighted
            ? Border.all(color: accent.withValues(alpha: isDark ? 0.42 : 0.28))
            : null,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: compact ? 11 : 12, color: accent),
            SizedBox(width: compact ? 3 : 4),
          ],
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.labelSmall?.copyWith(
                fontSize: compact ? 10.5 : null,
                color: highlighted
                    ? accent
                    : theme.colorScheme.onSurfaceVariant,
                fontWeight: highlighted || monospace
                    ? FontWeight.w600
                    : FontWeight.w500,
                fontFeatures: monospace
                    ? const [FontFeature.tabularFigures()]
                    : null,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _HeroFocusSlot extends StatelessWidget {
  const _HeroFocusSlot({
    super.key,
    required this.icon,
    this.iconAccent,
    required this.sectionLabel,
    required this.badges,
    required this.title,
    this.subtitle,
    this.subtitleWidget,
    this.trailingWidget,
    this.leadingAccentColor,
    this.surfaceTint,
    this.borderColorOverride,
    this.bottomProgress,
    this.bottomProgressColor,
    this.compact = false,
    this.onTap,
  });

  final IconData icon;
  final Color? iconAccent;
  final String sectionLabel;
  final List<Widget> badges;
  final String title;
  final String? subtitle;
  final Widget? subtitleWidget;
  final Widget? trailingWidget;
  final Color? leadingAccentColor;
  final Color? surfaceTint;
  final Color? borderColorOverride;
  final double? bottomProgress;
  final Color? bottomProgressColor;
  final bool compact;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final resolvedIconAccent = iconAccent ?? scheme.primary;

    final baseSurface = isDark
        ? scheme.surface.withValues(alpha: 0.52)
        : scheme.surface.withValues(alpha: 0.84);
    final tileSurface = surfaceTint == null
        ? baseSurface
        : Color.alphaBlend(surfaceTint!, baseSurface);
    final tileBorder =
        borderColorOverride ??
        scheme.outlineVariant.withValues(alpha: isDark ? 0.45 : 0.65);

    final Widget headerSection = compact
        ? Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Container(
                    width: 22,
                    height: 22,
                    decoration: BoxDecoration(
                      color: resolvedIconAccent.withValues(
                        alpha: isDark ? 0.22 : 0.11,
                      ),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Icon(icon, size: 13, color: resolvedIconAccent),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      sectionLabel,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  if (onTap != null) ...[
                    const SizedBox(width: 4),
                    Icon(
                      Icons.arrow_forward_ios_rounded,
                      size: 10,
                      color: scheme.primary.withValues(alpha: 0.72),
                    ),
                  ],
                ],
              ),
              if (badges.isNotEmpty) ...[
                const SizedBox(height: 6),
                Wrap(
                  spacing: 4,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: badges,
                ),
              ],
            ],
          )
        : SizedBox(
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
                        color: resolvedIconAccent.withValues(
                          alpha: isDark ? 0.22 : 0.11,
                        ),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Icon(icon, size: 15, color: resolvedIconAccent),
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
                if (badges.isNotEmpty)
                  Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: badges,
                  ),
              ],
            ),
          );

    final bodyContent = Padding(
      padding: EdgeInsets.fromLTRB(
        leadingAccentColor != null ? (compact ? 12 : 16) : (compact ? 10 : 14),
        compact ? 10 : 12,
        compact ? 10 : 14,
        bottomProgress != null ? (compact ? 8 : 10) : (compact ? 10 : 12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          headerSection,
          SizedBox(height: compact ? 8 : 10),
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      title,
                      maxLines: compact ? 2 : 1,
                      overflow: TextOverflow.ellipsis,
                      style:
                          (compact
                                  ? theme.textTheme.titleSmall
                                  : theme.textTheme.titleMedium)
                              ?.copyWith(
                                color: scheme.onSurface,
                                fontWeight: FontWeight.w600,
                                height: compact ? 1.25 : null,
                              ),
                    ),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        Expanded(
                          child:
                              subtitleWidget ??
                              Text(
                                subtitle ?? '',
                                maxLines: compact ? 2 : 1,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.bodySmall?.copyWith(
                                  fontSize: compact ? 11.5 : null,
                                  height: compact ? 1.3 : null,
                                  color: scheme.onSurfaceVariant,
                                ),
                              ),
                        ),
                        if (!compact &&
                            onTap != null &&
                            trailingWidget == null) ...[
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
              if (trailingWidget != null) ...[
                const SizedBox(width: 10),
                trailingWidget!,
              ],
            ],
          ),
          if (bottomProgress != null) ...[
            SizedBox(height: compact ? 8 : 10),
            ClipRRect(
              borderRadius: BorderRadius.circular(99),
              child: Container(
                height: 4,
                color: (bottomProgressColor ?? scheme.primary).withValues(
                  alpha: isDark ? 0.22 : 0.14,
                ),
                alignment: Alignment.centerLeft,
                child: FractionallySizedBox(
                  widthFactor: bottomProgress!.clamp(0.0, 1.0),
                  child: ColoredBox(
                    color: bottomProgressColor ?? scheme.primary,
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );

    return Material(
      color: tileSurface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(ThudoMetrics.controlRadius),
        side: BorderSide(color: tileBorder),
      ),
      clipBehavior: Clip.antiAlias,
      child: ThudoTappable(
        onTap: onTap,
        child: leadingAccentColor == null
            ? bodyContent
            : Stack(
                children: [
                  bodyContent,
                  Positioned(
                    left: 0,
                    top: 0,
                    bottom: 0,
                    width: 3,
                    child: ColoredBox(color: leadingAccentColor!),
                  ),
                ],
              ),
      ),
    );
  }
}

class _HeroLoadingPlaceholder extends StatelessWidget {
  const _HeroLoadingPlaceholder({
    super.key,
    required this.isSideBySide,
    this.compact = false,
  });

  final bool isSideBySide;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final slotA = _LoadingSlotSkeleton(compact: compact);
    final slotB = _LoadingSlotSkeleton(compact: compact);

    if (isSideBySide) {
      return Row(
        children: [
          Expanded(child: slotA),
          SizedBox(width: compact ? 8 : 12),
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
  const _LoadingSlotSkeleton({this.compact = false});

  final bool compact;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final barColor = scheme.onSurface.withValues(alpha: isDark ? 0.12 : 0.08);
    final surfaceColor = isDark
        ? scheme.surface.withValues(alpha: 0.45)
        : scheme.surface.withValues(alpha: 0.72);

    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 10 : 14,
        vertical: compact ? 10 : 12,
      ),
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
              _SkeletonBar(
                width: compact ? 56 : 84,
                height: compact ? 12 : 14,
                color: barColor,
              ),
              const Spacer(),
              _SkeletonBar(
                width: compact ? 38 : 56,
                height: compact ? 16 : 18,
                radius: 999,
                color: barColor,
              ),
            ],
          ),
          SizedBox(height: compact ? 10 : 12),
          FractionallySizedBox(
            widthFactor: 0.82,
            child: _SkeletonBar(
              width: double.infinity,
              height: compact ? 14 : 16,
              color: barColor,
            ),
          ),
          const SizedBox(height: 8),
          FractionallySizedBox(
            widthFactor: 0.62,
            child: _SkeletonBar(
              width: double.infinity,
              height: compact ? 11 : 12,
              color: barColor,
            ),
          ),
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
