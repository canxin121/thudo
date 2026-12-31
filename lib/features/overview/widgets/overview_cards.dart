import 'dart:async';
import 'dart:ui' show PathMetric;

import 'package:flutter/foundation.dart';
import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:thukit/core.dart' show ThuKitException;

import '../../../core/core.dart'
    show
        ThudoActivityIndicator,
        ThudoAnimatedReveal,
        ThudoCheckbox,
        ThudoIconButton,
        ThudoMotion,
        ThudoPulseDot,
        ThudoStatusPill,
        ThudoStatusTone,
        ThudoTappable,
        ThudoThemeExtension;
import 'package:thudo/core/widgets/thudo_responsive.dart';
import 'package:thudo/features/services/peer_service_registry.dart';
import 'package:thudo/features/services/service_models.dart';
import 'package:thudo/features/services/widgets/service_card.dart';

import '../../../data/campus_clock.dart';
import '../../../data/experience_preferences.dart';
import '../../../data/thukit_failure.dart';
import '../../../core/course_color.dart';
import '../overview_data.dart';
import '../overview_theme.dart';
import 'overview_components.dart' hide ThudoStatusPill;
import 'overview_customization_dialog.dart';
import 'overview_freshness.dart';
import 'overview_states.dart';
import 'service_glance_preview.dart';

class TodayCoursesCard extends StatelessWidget {
  const TodayCoursesCard({
    super.key,
    required this.courses,
    this.tomorrowCourses = const <Course>[],
    this.maxVisibleItems,
    this.recordDate,
    this.totalCount,
    this.completedCount,
    this.allFinished = false,
    this.source = OverviewSource.unknown,
    this.freshness = OverviewFreshness.ready,
    this.generatedAt,
    this.isLoading = false,
    this.isRefreshing = false,
    this.errorMessage,
    this.onRetry,
    this.onRefresh,
    this.onViewAll,
    this.onCourseTap,
  });

  static const defaultPreviewLimit = 3;

  final List<Course> courses;
  final List<Course> tomorrowCourses;
  final int? maxVisibleItems;
  final String? recordDate;
  final int? totalCount;
  final int? completedCount;

  /// True when today's plan is empty only because every course already ended.
  /// The card then says so instead of claiming the day never had courses.
  final bool allFinished;
  final OverviewSource source;
  final OverviewFreshness freshness;
  final DateTime? generatedAt;
  final bool isLoading;
  final bool isRefreshing;
  final String? errorMessage;
  final VoidCallback? onRetry;
  final VoidCallback? onRefresh;
  final VoidCallback? onViewAll;
  final ValueChanged<Course>? onCourseTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final tokens = ThudoThemeExtension.of(context);
    final effectiveTomorrow = recordDate == null
        ? tomorrowCourses
        : const <Course>[];
    final effectiveError =
        errorMessage ??
        (!isLoading && source == OverviewSource.unknown ? '概览数据未确认' : null);
    final status = resolveOverviewSectionStatus(
      isLoading: isLoading && source == OverviewSource.unknown,
      isEmpty: courses.isEmpty && effectiveTomorrow.isEmpty,
      errorMessage: effectiveError,
    );
    final emptyState = recordDate != null
        ? (
            icon: Icons.event_available_outlined,
            message: '该日没有课程',
            accent: scheme.primary,
          )
        : allFinished
        ? (
            icon: Icons.check_circle_outline_rounded,
            message: '今天的课程已结束',
            accent: tokens.success,
          )
        : (
            icon: Icons.event_available_outlined,
            message: '今天没有课程',
            accent: scheme.primary,
          );
    final showDailyProgress =
        recordDate == null &&
        totalCount != null &&
        totalCount! > 0 &&
        status != OverviewSectionStatus.loading &&
        status != OverviewSectionStatus.error;
    final resolvedDone = showDailyProgress
        ? (completedCount ??
              (allFinished
                  ? totalCount!
                  : (totalCount! - courses.length).clamp(0, totalCount!)))
        : 0;

    final limit = maxVisibleItems;
    final List<Course> visibleToday;
    final List<Course> visibleTomorrow;
    if (limit != null && limit > 0) {
      visibleToday = courses.take(limit).toList(growable: false);
      final remaining = limit - visibleToday.length;
      visibleTomorrow = remaining > 0
          ? effectiveTomorrow.take(remaining).toList(growable: false)
          : const <Course>[];
    } else {
      visibleToday = courses;
      visibleTomorrow = effectiveTomorrow;
    }
    final totalAvailable = courses.length + effectiveTomorrow.length;
    final visibleTotal = visibleToday.length + visibleTomorrow.length;
    final hiddenCount = (totalAvailable - visibleTotal).clamp(
      0,
      totalAvailable,
    );
    final hiddenTomorrowCount =
        (effectiveTomorrow.length - visibleTomorrow.length).clamp(
          0,
          effectiveTomorrow.length,
        );
    final showTodayHeader =
        recordDate == null &&
        visibleToday.isNotEmpty &&
        effectiveTomorrow.isNotEmpty;
    final showTomorrowHeader =
        recordDate == null && visibleTomorrow.isNotEmpty;
    final headerTitle = recordDate != null
        ? '$recordDate 课程记录'
        : effectiveTomorrow.isNotEmpty
        ? '今明课程'
        : '今日课程';

    return ThudoSurface(
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ThudoSectionHeader(
            title: headerTitle,
            actionLabel: '查看课表',
            onAction: onViewAll,
            statusBuilder: (compact) => OverviewFreshnessBadge(
              scope: '课程',
              source: source,
              freshness: freshness,
              generatedAt: generatedAt,
              hasError: effectiveError != null,
              showTag: !compact,
            ),
            onRefresh: onRefresh == null
                ? null
                : () {
                    if (!isRefreshing) onRefresh!();
                  },
            refreshing: isRefreshing,
            refreshTooltip: '刷新今日课程',
          ),
          if (showDailyProgress) ...[
            const SizedBox(height: 6),
            _DailyCourseProgressBar(
              completed: resolvedDone,
              total: totalCount!,
            ),
          ],
          if (status == OverviewSectionStatus.empty)
            OverviewInlineEmptyState(
              icon: emptyState.icon,
              message: emptyState.message,
              accentColor: emptyState.accent,
            )
          else if (status != null)
            OverviewSectionStateView(
              status: status,
              emptyIcon: emptyState.icon,
              emptyTitle: emptyState.message,
              emptyMessage: '',
              errorMessage: effectiveError ?? '请稍后再试',
              onRetry: onRetry,
            )
          else ...[
            if (showTodayHeader)
              const _CourseDayDivider(
                key: Key('overview_courses_day_today'),
                label: '今天',
                isTomorrow: false,
              ),
            ...List.generate(
              visibleToday.length,
              (index) => _CourseTile(
                course: visibleToday[index],
                isLast:
                    index == visibleToday.length - 1 &&
                    visibleTomorrow.isEmpty,
                onTap: onCourseTap == null
                    ? null
                    : () => onCourseTap!(visibleToday[index]),
              ),
            ),
            if (showTomorrowHeader)
              _CourseDayDivider(
                key: const Key('overview_courses_day_tomorrow'),
                label: '明天',
                isTomorrow: true,
                topPadding: visibleToday.isEmpty ? 8 : 10,
              ),
            ...List.generate(
              visibleTomorrow.length,
              (index) => _CourseTile(
                course: visibleTomorrow[index],
                isTomorrow: true,
                isLast: index == visibleTomorrow.length - 1,
                onTap: onCourseTap == null
                    ? null
                    : () => onCourseTap!(visibleTomorrow[index]),
              ),
            ),
            if (hiddenCount > 0) ...[
              const SizedBox(height: 8),
              _OverviewMoreFooter(
                label: hiddenTomorrowCount > 0 && visibleTomorrow.isEmpty
                    ? '另有 $hiddenCount 节课程未展开（含明日 $hiddenTomorrowCount 节）'
                    : '另有 $hiddenCount 节课程未展开',
                onTap: onViewAll,
              ),
            ],
          ],
        ],
      ),
    );
  }
}

class _CourseDayDivider extends StatelessWidget {
  const _CourseDayDivider({
    super.key,
    required this.label,
    required this.isTomorrow,
    this.topPadding = 8,
  });

  final String label;
  final bool isTomorrow;
  final double topPadding;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final tokens = ThudoThemeExtension.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final accent = isTomorrow ? tokens.info : scheme.primary;
    return Padding(
      padding: EdgeInsets.only(top: topPadding),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
            decoration: BoxDecoration(
              color: accent.withValues(alpha: isDark ? 0.18 : 0.10),
              borderRadius: BorderRadius.circular(999),
              border: Border.all(
                color: accent.withValues(alpha: isDark ? 0.34 : 0.22),
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 5.5,
                  height: 5.5,
                  decoration: BoxDecoration(
                    color: accent,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 5),
                Text(
                  label,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: accent,
                    fontWeight: FontWeight.w700,
                    fontSize: 10.5,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Container(
              height: 1,
              color: accent.withValues(alpha: isDark ? 0.20 : 0.14),
            ),
          ),
        ],
      ),
    );
  }
}

class _OverviewMoreFooter extends StatelessWidget {
  const _OverviewMoreFooter({required this.label, this.onTap});

  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return ClipRRect(
      borderRadius: BorderRadius.circular(8),
      child: ThudoTappable(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: scheme.primary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              if (onTap != null) ...[
                const SizedBox(width: 2),
                Icon(
                  Icons.chevron_right_rounded,
                  size: 15,
                  color: scheme.primary,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _DailyCourseProgressBar extends StatelessWidget {
  const _DailyCourseProgressBar({
    required this.completed,
    required this.total,
  });

  final int completed;
  final int total;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final tokens = ThudoThemeExtension.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final fraction = (completed / total).clamp(0.0, 1.0);
    final barColor = completed >= total ? tokens.success : scheme.primary;

    return Row(
      children: [
        Text(
          '已完成 $completed / $total 节',
          style: theme.textTheme.labelSmall?.copyWith(
            color: completed >= total
                ? tokens.success
                : scheme.onSurfaceVariant,
            fontWeight: FontWeight.w600,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(99),
            child: Container(
              height: 3.5,
              color: barColor.withValues(alpha: isDark ? 0.22 : 0.14),
              alignment: Alignment.centerLeft,
              child: AnimatedFractionallySizedBox(
                duration: ThudoMotion.durationOf(context, ThudoMotion.slow),
                curve: ThudoMotion.standard,
                alignment: Alignment.centerLeft,
                widthFactor: fraction,
                child: ColoredBox(color: barColor),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _CourseTile extends StatelessWidget {
  const _CourseTile({
    required this.course,
    required this.isLast,
    this.isTomorrow = false,
    this.onTap,
  });

  final Course course;
  final bool isLast;
  final bool isTomorrow;
  final VoidCallback? onTap;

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

  static double _elapsedProgress(Course course) {
    final startMin = _parseMinutesOfDay(course.startTime);
    final endMin = _parseMinutesOfDay(course.endTime);
    if (startMin != null && endMin != null && endMin > startMin) {
      final total = endMin - startMin;
      final reference = campusWallTime(DateTime.now());
      if (course.endsAt != null) {
        final remaining = course.endsAt!.difference(reference).inMinutes;
        final elapsed = (total - remaining.clamp(0, total)).clamp(0, total);
        return (elapsed / total).clamp(0.06, 1.0);
      }
      final nowMin = reference.hour * 60 + reference.minute;
      final elapsed = (nowMin - startMin).clamp(0, total);
      return (elapsed / total).clamp(0.06, 1.0);
    }
    return 0.5;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final tokens = ThudoThemeExtension.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final accent = course.isExam
        ? tokens.danger
        : courseAccentColor(
            title: course.title,
            courseId: course.courseId,
            brightness: theme.brightness,
          );
    final detail = parseScheduleDetailInfo(
      location: course.location,
      description: course.description,
    );
    final locationText = course.location.trim();
    final hasSeat = detail.seat != null && detail.seat!.isNotEmpty;
    final isCurrentNow =
        !isTomorrow &&
        isCourseOngoingAt(course, campusWallTime(DateTime.now()));

    final blockColor = isCurrentNow
        ? accent.withValues(alpha: isDark ? 0.16 : 0.10)
        : tokens.surfaceSubtle;
    final blockBorder = isCurrentNow
        ? Border.all(color: accent.withValues(alpha: isDark ? 0.44 : 0.32))
        : course.isExam
        ? Border.all(
            color: tokens.danger.withValues(alpha: isDark ? 0.36 : 0.24),
          )
        : null;

    final blockBody = Container(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 9),
      decoration: BoxDecoration(
        color: blockColor,
        borderRadius: BorderRadius.circular(12),
        border: blockBorder,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Text(
                  course.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    height: 1.25,
                  ),
                ),
              ),
              if (isCurrentNow) ...[
                const SizedBox(width: 6),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 7,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: accent.withValues(alpha: isDark ? 0.24 : 0.14),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      ThudoPulseDot(color: accent, size: 6.5),
                      const SizedBox(width: 4),
                      Text(
                        '进行中',
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: accent,
                          fontWeight: FontWeight.w700,
                          fontSize: 10.5,
                        ),
                      ),
                    ],
                  ),
                ),
              ] else if (course.isExam) ...[
                const SizedBox(width: 6),
                ThudoStatusPill(
                  label: '考试',
                  tone: ThudoStatusTone.danger,
                  compact: true,
                ),
              ] else if (isTomorrow) ...[
                const SizedBox(width: 6),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: tokens.info.withValues(alpha: isDark ? 0.18 : 0.10),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    '明天',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: tokens.info,
                      fontWeight: FontWeight.w700,
                      fontSize: 10,
                    ),
                  ),
                ),
              ],
              if (onTap != null)
                Padding(
                  padding: const EdgeInsets.only(left: 4, top: 1),
                  child: Icon(
                    Icons.chevron_right_rounded,
                    size: 17,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
            ],
          ),
          if (locationText.isNotEmpty || hasSeat) ...[
            const SizedBox(height: 5),
            Wrap(
              spacing: 6,
              runSpacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                if (locationText.isNotEmpty)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: scheme.surface.withValues(
                        alpha: isDark ? 0.45 : 0.72,
                      ),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.place_outlined,
                          size: 12,
                          color: course.isExam
                              ? tokens.danger
                              : scheme.onSurfaceVariant,
                        ),
                        const SizedBox(width: 3),
                        Flexible(
                          child: Text(
                            course.isExam ? '考场：$locationText' : locationText,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                if (hasSeat)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: tokens.danger.withValues(
                        alpha: isDark ? 0.22 : 0.12,
                      ),
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(
                        color: tokens.danger.withValues(
                          alpha: isDark ? 0.40 : 0.26,
                        ),
                      ),
                    ),
                    child: Text(
                      '座 ${detail.seat!}',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: tokens.danger,
                        fontWeight: FontWeight.w700,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
              ],
            ),
          ],
          if (isCurrentNow) ...[
            const SizedBox(height: 7),
            ClipRRect(
              borderRadius: BorderRadius.circular(99),
              child: Container(
                height: 3,
                color: accent.withValues(alpha: isDark ? 0.24 : 0.16),
                alignment: Alignment.centerLeft,
                child: AnimatedFractionallySizedBox(
                  duration: ThudoMotion.durationOf(context, ThudoMotion.slow),
                  curve: ThudoMotion.standard,
                  alignment: Alignment.centerLeft,
                  widthFactor: _elapsedProgress(course),
                  child: ColoredBox(color: accent),
                ),
              ),
            ),
          ],
        ],
      ),
    );

    final row = Padding(
      padding: EdgeInsets.only(top: 8, bottom: isLast ? 2 : 0),
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              width: 48,
              child: Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      course.startTime,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: isCurrentNow
                            ? accent
                            : isTomorrow
                            ? scheme.onSurfaceVariant
                            : scheme.onSurface,
                        fontWeight: FontWeight.w700,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      course.endTime,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 8),
            Container(
              width: 3,
              margin: const EdgeInsets.symmetric(vertical: 4),
              decoration: BoxDecoration(
                color: isCurrentNow
                    ? accent
                    : accent.withValues(alpha: 0.72),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: onTap == null
                  ? blockBody
                  : ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: ThudoTappable(onTap: onTap, child: blockBody),
                    ),
            ),
          ],
        ),
      ),
    );

    return row;
  }
}

class TodoCard extends StatelessWidget {
  const TodoCard({
    super.key,
    required this.items,
    required this.completed,
    this.maxVisibleItems,
    this.title = '待办',
    this.emptyMessage = '今天没有待办',
    this.source = OverviewSource.unknown,
    this.freshness = OverviewFreshness.ready,
    this.generatedAt,
    this.isLoading = false,
    this.isRefreshing = false,
    this.errorMessage,
    this.onRetry,
    this.onRefresh,
    this.onChanged,
    this.onViewAll,
  });

  static const defaultPreviewLimit = 3;

  final List<TodoItem> items;
  final List<bool> completed;
  final int? maxVisibleItems;
  final String title;
  final String emptyMessage;
  final OverviewSource source;
  final OverviewFreshness freshness;
  final DateTime? generatedAt;
  final bool isLoading;
  final bool isRefreshing;
  final String? errorMessage;
  final VoidCallback? onRetry;
  final VoidCallback? onRefresh;
  final void Function(int index, bool value)? onChanged;
  final VoidCallback? onViewAll;

  @override
  Widget build(BuildContext context) {
    final effectiveError =
        errorMessage ??
        (!isLoading && source == OverviewSource.unknown ? '概览数据未确认' : null);
    final status = resolveOverviewSectionStatus(
      isLoading: isLoading && source == OverviewSource.unknown,
      isEmpty: items.isEmpty,
      errorMessage: effectiveError,
    );

    return ThudoSurface(
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ThudoSectionHeader(
            title: title,
            actionLabel: '全部',
            onAction: onViewAll,
            statusBuilder: (compact) => OverviewFreshnessBadge(
              scope: '待办',
              source: source,
              freshness: freshness,
              generatedAt: generatedAt,
              hasError: effectiveError != null,
              showTag: !compact,
            ),
            onRefresh: onRefresh == null
                ? null
                : () {
                    if (!isRefreshing) onRefresh!();
                  },
            refreshing: isRefreshing,
            refreshTooltip: '刷新待办',
          ),
          if (status == OverviewSectionStatus.empty)
            OverviewInlineEmptyState(
              icon: Icons.check_circle_outline,
              message: emptyMessage,
            )
          else if (status != null)
            OverviewSectionStateView(
              status: status,
              emptyIcon: Icons.check_circle_outline,
              emptyTitle: emptyMessage,
              emptyMessage: '',
              errorMessage: effectiveError ?? '请稍后再试',
              onRetry: onRetry,
            )
          else ...() {
            final visibleCount =
                maxVisibleItems != null && maxVisibleItems! > 0
                ? items.length.clamp(0, maxVisibleItems!)
                : items.length;
            final hiddenCount = (items.length - visibleCount).clamp(
              0,
              items.length,
            );
            return <Widget>[
              ...List.generate(
                visibleCount,
                (index) => _TodoTile(
                  item: items[index],
                  completed: index < completed.length
                      ? completed[index]
                      : items[index].isCompleted,
                  isLast: index == visibleCount - 1,
                  onChanged: onChanged == null
                      ? null
                      : (value) => onChanged!(index, value),
                ),
              ),
              if (hiddenCount > 0) ...[
                const SizedBox(height: 8),
                _OverviewMoreFooter(
                  label: '另有 $hiddenCount 项待办未展开',
                  onTap: onViewAll,
                ),
              ],
            ];
          }(),
        ],
      ),
    );
  }
}

class _TodoTile extends StatelessWidget {
  const _TodoTile({
    required this.item,
    required this.completed,
    required this.isLast,
    required this.onChanged,
  });

  final TodoItem item;
  final bool completed;
  final bool isLast;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) {
    final titleStyle = Theme.of(context).textTheme.bodyLarge?.copyWith(
      color: completed
          ? ThudoColors.of(context).faint
          : ThudoColors.of(context).ink,
      decoration: completed ? TextDecoration.lineThrough : null,
      decorationColor: ThudoColors.of(context).faint,
    );

    return Padding(
      padding: EdgeInsets.only(top: 17, bottom: isLast ? 10 : 0),
      child: Row(
        children: [
          ThudoCheckbox(
            value: completed,
            onChanged: onChanged,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: titleStyle,
                ),
                if (item.description != null) ...[
                  const SizedBox(height: 4),
                  Text(
                    item.description!,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
                const SizedBox(height: 5),
                Text(
                  item.dueAtUtc == null ? item.dueLabel : '截止 ${item.dueLabel}',
                  style: Theme.of(context).textTheme.labelMedium?.copyWith(
                    color: completed
                        ? ThudoColors.of(context).faint
                        : ThudoColors.of(context).muted,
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

class CampusServicesSection extends StatefulWidget {
  const CampusServicesSection({
    super.key,
    this.catalogServices,
    this.peerServices = const [],
    this.isLoading = false,
    this.errorMessage,
    this.onRetry,
    this.onCatalogServiceTap,
    this.onPeerServiceTap,
    this.onViewAll,
    this.onEditOverview,
    this.onUpdatePinnedServices,
    this.previewLoader,
    this.peekPreviewLoader,
    this.refreshPreviewLoader,
    this.pinnedServiceIds = const [],
    this.showLaundry = true,
    this.hasLaundryLocation = false,
    this.laundryLocationKey,
    this.onLaundryTap,
    this.laundryPreviewEnabled = true,
    this.previewsEnabled = false,
    this.previewsAutoRefresh = true,
    this.previewDisabledMessage = '服务摘要暂未读取',
    this.previewRefreshKey,
  });

  final List<ServiceItem>? catalogServices;
  final List<ServiceItem> peerServices;
  final bool isLoading;
  final String? errorMessage;
  final VoidCallback? onRetry;
  final ValueChanged<ServiceItem>? onCatalogServiceTap;
  final ValueChanged<ServiceItem>? onPeerServiceTap;
  final VoidCallback? onViewAll;
  final VoidCallback? onEditOverview;
  final FutureOr<void> Function(List<String>)? onUpdatePinnedServices;
  final Future<ServiceGlanceData> Function(String)? previewLoader;
  final Future<ServiceGlanceData?> Function(String)? peekPreviewLoader;
  final Future<ServiceGlanceData> Function(String)? refreshPreviewLoader;
  final List<String> pinnedServiceIds;
  final bool showLaundry;
  final bool hasLaundryLocation;
  final Object? laundryLocationKey;
  final VoidCallback? onLaundryTap;
  final bool laundryPreviewEnabled;
  final bool previewsEnabled;
  final bool previewsAutoRefresh;
  final String previewDisabledMessage;
  final Object? previewRefreshKey;

  @override
  State<CampusServicesSection> createState() => _CampusServicesSectionState();
}

class _CampusServicesSectionState extends State<CampusServicesSection> {
  bool _editing = false;
  bool _savingPins = false;
  List<String>? _draftPinnedIds;
  List<String>? _optimisticPinnedIds;
  String? _saveError;

  @override
  void didUpdateWidget(covariant CampusServicesSection oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!listEquals(oldWidget.pinnedServiceIds, widget.pinnedServiceIds)) {
      _optimisticPinnedIds = null;
      if (!_editing) {
        _draftPinnedIds = null;
      }
    }
    if (widget.onUpdatePinnedServices == null && _editing) {
      _editing = false;
      _draftPinnedIds = null;
      _saveError = null;
    }
  }

  List<String> _effectiveOrder() {
    final source =
        _draftPinnedIds ?? _optimisticPinnedIds ?? widget.pinnedServiceIds;
    final rawIds = source.isNotEmpty
        ? source
        : (widget.catalogServices ?? const <ServiceItem>[])
              .map((item) => item.id)
              .toList();
    final availableIds = <String>{
      for (final s in widget.catalogServices ?? const <ServiceItem>[]) s.id,
      for (final s in widget.peerServices) s.id,
      if (widget.showLaundry && widget.onLaundryTap != null) 'laundry',
    };
    final normalized = <String>[];
    final seen = <String>{};
    for (final rawId in rawIds) {
      final mapped = canonicalCatalogServiceId(rawId);
      final resolved = (mapped != rawId &&
              (availableIds.isEmpty || availableIds.contains(mapped)))
          ? mapped
          : rawId;
      if (seen.add(resolved)) {
        normalized.add(resolved);
      }
    }
    return normalized;
  }

  void _enterEditMode() {
    setState(() {
      _editing = true;
      _draftPinnedIds = _effectiveOrder();
      _saveError = null;
    });
  }

  Future<void> _finishEditMode() async {
    if (_savingPins) return;
    final draft = _draftPinnedIds;
    if (draft == null ||
        draft.isEmpty ||
        listEquals(draft, widget.pinnedServiceIds)) {
      setState(() {
        _editing = false;
        _draftPinnedIds = null;
        _saveError = null;
      });
      return;
    }
    final saved = await _commitPinnedServices(draft);
    if (saved && mounted) {
      setState(() {
        _editing = false;
        _draftPinnedIds = null;
      });
    }
  }

  Future<bool> _commitPinnedServices(List<String> nextIds) async {
    final updater = widget.onUpdatePinnedServices;
    if (updater == null || _savingPins || nextIds.isEmpty) return false;
    final deduplicated = <String>[];
    for (final id in nextIds) {
      if (!deduplicated.contains(id)) {
        deduplicated.add(id);
      }
    }
    if (deduplicated.isEmpty) return false;

    setState(() {
      _optimisticPinnedIds = deduplicated;
      _savingPins = true;
      _saveError = null;
    });
    try {
      await updater(deduplicated);
      return true;
    } on Object catch (error) {
      if (mounted) {
        setState(() {
          _optimisticPinnedIds = null;
          _saveError = (error is ThuKitFailure || error is ThuKitException)
              ? thuKitErrorMessage(error)
              : '设置未保存，请检查登录状态后重试';
        });
      }
      return false;
    } finally {
      if (mounted) {
        setState(() => _savingPins = false);
      }
    }
  }

  void _removePin(String id) {
    final order = _effectiveOrder();
    if (order.length <= 1) return;
    order.remove(id);
    if (_editing) {
      setState(() {
        _draftPinnedIds = order;
        _saveError = null;
      });
      return;
    }
    unawaited(_commitPinnedServices(order));
  }

  void _swapPins(String firstId, String secondId) {
    final order = _effectiveOrder();
    final firstIndex = order.indexOf(firstId);
    final secondIndex = order.indexOf(secondId);
    if (firstIndex == -1 || secondIndex == -1) return;
    order[firstIndex] = secondId;
    order[secondIndex] = firstId;
    if (_editing) {
      setState(() {
        _draftPinnedIds = order;
        _saveError = null;
      });
      return;
    }
    unawaited(_commitPinnedServices(order));
  }

  Future<void> _openInlineAddPicker() async {
    if (_savingPins) return;
    final currentOrder = _effectiveOrder();
    final added = await showServiceCardPicker(
      context,
      pinnedServiceIds: currentOrder,
      catalogServices: widget.catalogServices ?? const <ServiceItem>[],
      peerServices: widget.peerServices,
    );
    if (!mounted || added == null || added.isEmpty) return;
    final next = [...currentOrder];
    for (final id in added) {
      if (!next.contains(id)) {
        next.add(id);
      }
    }
    if (_editing) {
      setState(() {
        _draftPinnedIds = next;
        _saveError = null;
      });
      return;
    }
    await _commitPinnedServices(next);
  }

  void _openPeer(BuildContext context, ServiceItem service) {
    if (widget.onPeerServiceTap != null) {
      widget.onPeerServiceTap!(service);
      return;
    }
    openPeerService(context, service.id, onOpenLaundry: widget.onLaundryTap);
  }

  @override
  Widget build(BuildContext context) {
    final catalog = widget.catalogServices;
    final effectiveError =
        widget.errorMessage ??
        (catalog == null
            ? '校园服务暂时无法加载'
            : catalog.isEmpty
            ? '暂无可用服务'
            : null);
    final status = resolveOverviewSectionStatus(
      isLoading: widget.isLoading,
      isEmpty: catalog?.isEmpty ?? true,
      errorMessage: effectiveError,
    );
    final order = _effectiveOrder();
    final includeLaundry =
        widget.showLaundry &&
        widget.onLaundryTap != null &&
        order.contains('laundry');

    final coreIds = <String>{
      for (final service in catalog ?? const <ServiceItem>[]) service.id,
    };
    final serviceById = <String, ServiceItem>{
      for (final service in widget.peerServices) service.id: service,
      for (final service in catalog ?? const <ServiceItem>[])
        service.id: service,
    };
    for (final id in order) {
      if (id == 'laundry') continue;
      if (!serviceById.containsKey(id)) {
        final spec = peerServiceById[id];
        if (spec != null) {
          serviceById[id] = spec.toServiceItem();
        }
      }
    }

    final visibleIds = <String>[
      for (final id in order)
        if ((id == 'laundry' && includeLaundry) ||
            (id != 'laundry' && serviceById.containsKey(id)))
          id,
    ];
    final hasResolvedCards = visibleIds.isNotEmpty;
    final canEditInline = widget.onUpdatePinnedServices != null;
    final canRemove = order.length > 1 && !_savingPins;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _ServicesSectionHeader(
          serviceCount: visibleIds.length,
          editing: _editing,
          saving: _savingPins,
          canEditInline: canEditInline,
          onToggleEdit: canEditInline
              ? (_editing
                    ? () => unawaited(_finishEditMode())
                    : _enterEditMode)
              : widget.onEditOverview,
          onEditOverview: widget.onEditOverview,
          onViewAll: widget.onViewAll,
        ),
        if (_saveError != null) ...[
          const SizedBox(height: 6),
          Text(
            _saveError!,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: Theme.of(context).colorScheme.error,
            ),
          ),
        ],
        const SizedBox(height: 12),
        if (status != null && !hasResolvedCards)
          ThudoSurface(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: OverviewSectionStateView(
              status: status,
              emptyIcon: Icons.widgets_outlined,
              emptyTitle: '暂无可用服务',
              emptyMessage: '常用校园服务会显示在这里',
              errorMessage: effectiveError ?? '请稍后再试',
              onRetry: widget.onRetry,
              compact: false,
              loadingRows: 2,
              loadingVariant: OverviewLoadingVariant.grid,
            ),
          ),
        if (status != null && hasResolvedCards) ...[
          _ServicesInlineStatusBanner(
            status: status,
            message: status == OverviewSectionStatus.loading
                ? '正在同步核心校园服务目录…'
                : (effectiveError ?? '核心校园服务列表暂不可用，其余服务仍可使用'),
            onRetry: status == OverviewSectionStatus.loading
                ? null
                : widget.onRetry,
          ),
          const SizedBox(height: 10),
        ],
        ThudoAnimatedReveal(
          visible: _editing,
          child: Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: _ServicesEditGuideBanner(),
          ),
        ),
        if (hasResolvedCards || _editing)
          LayoutBuilder(
            builder: (context, constraints) {
              final veryNarrow = constraints.maxWidth < 290;
              final isPhoneWidth = constraints.maxWidth < 600;
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (hasResolvedCards)
                    ThudoCardGrid(
                      minColumns: veryNarrow ? 1 : 2,
                      minCardWidth: veryNarrow
                          ? 220
                          : (isPhoneWidth ? 155 : 220),
                      maxColumns: isPhoneWidth ? 2 : 4,
                      gap: isPhoneWidth ? 10 : 12,
                      equalHeights: true,
                      perRowHeights: true,
                      children: [
                        for (var index = 0; index < visibleIds.length; index++)
                          if (visibleIds[index] == 'laundry')
                            ServiceCard(
                              key: const ValueKey('laundry'),
                              service: laundryServiceItem,
                              compact: true,
                              editMode: _editing,
                              onRemove: canRemove
                                  ? () => _removePin('laundry')
                                  : null,
                              onMoveBackward: !_savingPins && index > 0
                                  ? () => _swapPins(
                                      visibleIds[index],
                                      visibleIds[index - 1],
                                    )
                                  : null,
                              onMoveForward:
                                  !_savingPins && index < visibleIds.length - 1
                                  ? () => _swapPins(
                                      visibleIds[index],
                                      visibleIds[index + 1],
                                    )
                                  : null,
                              onTap: widget.onLaundryTap,
                              preview:
                                  widget.hasLaundryLocation &&
                                      widget.previewLoader != null
                                  ? ServiceGlancePreview(
                                      key: ValueKey((
                                        'preview-laundry',
                                        widget.laundryLocationKey,
                                      )),
                                      serviceId: 'laundry',
                                      load: widget.previewLoader!,
                                      peek: widget.peekPreviewLoader,
                                      refresh: widget.refreshPreviewLoader,
                                      enabled: widget.laundryPreviewEnabled,
                                      autoRefresh: widget.previewsAutoRefresh,
                                      disabledMessage:
                                          widget.previewDisabledMessage,
                                      refreshKey: widget.previewRefreshKey,
                                      refreshInterval: const Duration(
                                        minutes: 3,
                                      ),
                                    )
                                  : widget.hasLaundryLocation
                                  ? Padding(
                                      padding: const EdgeInsets.only(top: 10),
                                      child: Text(
                                        '点开查看空闲设备',
                                        style: Theme.of(
                                          context,
                                        ).textTheme.bodySmall,
                                      ),
                                    )
                                  : LaundryBindLocationChip(
                                      accent: serviceCategoryAccent(
                                        context,
                                        laundryServiceItem.category,
                                      ),
                                    ),
                            )
                          else if (serviceById[visibleIds[index]]
                              case final service?)
                            ServiceCard(
                              key: ValueKey(service.id),
                              service: service,
                              compact: true,
                              editMode: _editing,
                              onRemove: canRemove
                                  ? () => _removePin(service.id)
                                  : null,
                              onMoveBackward: !_savingPins && index > 0
                                  ? () => _swapPins(
                                      visibleIds[index],
                                      visibleIds[index - 1],
                                    )
                                  : null,
                              onMoveForward:
                                  !_savingPins && index < visibleIds.length - 1
                                  ? () => _swapPins(
                                      visibleIds[index],
                                      visibleIds[index + 1],
                                    )
                                  : null,
                              preview:
                                  widget.previewLoader != null &&
                                      serviceSupportsGlance(service)
                                  ? ServiceGlancePreview(
                                      key: ValueKey('preview-${service.id}'),
                                      serviceId: service.id,
                                      load: widget.previewLoader!,
                                      peek: widget.peekPreviewLoader,
                                      refresh: widget.refreshPreviewLoader,
                                      enabled: widget.previewsEnabled,
                                      accent: serviceCategoryAccent(
                                        context,
                                        service.category,
                                      ),
                                      autoRefresh: widget.previewsAutoRefresh,
                                      disabledMessage:
                                          widget.previewDisabledMessage,
                                      refreshKey: widget.previewRefreshKey,
                                    )
                                  : null,
                              onTap: coreIds.contains(service.id)
                                  ? (widget.onCatalogServiceTap == null
                                        ? null
                                        : () => widget.onCatalogServiceTap!(
                                            service,
                                          ))
                                  : () => _openPeer(context, service),
                            ),
                      ],
                    ),
                  if (canEditInline)
                    ThudoAnimatedReveal(
                      visible: _editing,
                      child: Padding(
                        padding: EdgeInsets.only(
                          top: hasResolvedCards ? 10 : 0,
                        ),
                        child: _AddServiceCardTile(
                          key: const ValueKey('inline-add-service-card'),
                          onTap: _savingPins ? null : _openInlineAddPicker,
                        ),
                      ),
                    ),
                ],
              );
            },
          ),
      ],
    );
  }
}

class _ServicesInlineStatusBanner extends StatelessWidget {
  const _ServicesInlineStatusBanner({
    required this.status,
    required this.message,
    this.onRetry,
  });

  final OverviewSectionStatus status;
  final String message;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final tokens = ThudoThemeExtension.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final isLoading = status == OverviewSectionStatus.loading;
    final accent = isLoading ? scheme.primary : tokens.warning;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
      decoration: BoxDecoration(
        color: accent.withValues(alpha: isDark ? 0.14 : 0.09),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: accent.withValues(alpha: isDark ? 0.34 : 0.24),
        ),
      ),
      child: Row(
        children: [
          if (isLoading)
            const ThudoActivityIndicator(size: 14, label: '正在同步服务目录')
          else
            Icon(Icons.warning_amber_rounded, size: 16, color: accent),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodySmall?.copyWith(
                color: scheme.onSurface,
              ),
            ),
          ),
          if (onRetry != null) ...[
            const SizedBox(width: 6),
            FButton(
              variant: FButtonVariant.ghost,
              size: FButtonSizeVariant.sm,
              mainAxisSize: MainAxisSize.min,
              onPress: onRetry,
              child: const Text('重试'),
            ),
          ],
        ],
      ),
    );
  }
}

class _ServicesEditGuideBanner extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: scheme.primaryContainer.withValues(alpha: isDark ? 0.26 : 0.48),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: scheme.primary.withValues(alpha: isDark ? 0.30 : 0.18),
        ),
      ),
      child: Row(
        children: [
          Icon(Icons.tune_rounded, size: 15, color: scheme.primary),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              '可调整卡片顺序、移除或添加常用服务，完成后点击「完成」保存',
              style: theme.textTheme.bodySmall?.copyWith(
                color: scheme.onPrimaryContainer,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ServicesSectionHeader extends StatelessWidget {
  const _ServicesSectionHeader({
    required this.serviceCount,
    required this.editing,
    required this.saving,
    required this.canEditInline,
    required this.onToggleEdit,
    required this.onEditOverview,
    required this.onViewAll,
  });

  final int serviceCount;
  final bool editing;
  final bool saving;
  final bool canEditInline;
  final VoidCallback? onToggleEdit;
  final VoidCallback? onEditOverview;
  final VoidCallback? onViewAll;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        final compact = constraints.maxWidth < 300;
        return Row(
          children: [
            Expanded(
              child: Row(
                children: [
                  Flexible(
                    child: Text(
                      '校园服务',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: compact
                          ? theme.textTheme.titleSmall
                          : theme.textTheme.titleLarge,
                    ),
                  ),
                  if (serviceCount > 0) ...[
                    const SizedBox(width: 7),
                    ThudoStatusPill(
                      label: '$serviceCount',
                      tone: ThudoStatusTone.neutral,
                      compact: true,
                    ),
                  ],
                ],
              ),
            ),
            if (saving)
              const Padding(
                padding: EdgeInsets.only(right: 8),
                child: ThudoActivityIndicator(size: 14, label: '正在保存'),
              ),
            if (onToggleEdit != null)
              if (editing)
                FButton(
                  key: const ValueKey('done-edit-services-button'),
                  variant: FButtonVariant.ghost,
                  size: FButtonSizeVariant.sm,
                  mainAxisSize: MainAxisSize.min,
                  onPress: onToggleEdit,
                  child: const Text('完成'),
                )
              else if (compact)
                ThudoIconButton(
                  key: const ValueKey('edit-services-button'),
                  tooltip: '编辑',
                  onPressed: onToggleEdit,
                  icon: const Icon(Icons.edit_outlined, size: 18),
                )
              else
                FButton(
                  key: const ValueKey('edit-services-button'),
                  variant: FButtonVariant.ghost,
                  size: FButtonSizeVariant.sm,
                  mainAxisSize: MainAxisSize.min,
                  onPress: onToggleEdit,
                  prefix: const Icon(Icons.edit_outlined, size: 15),
                  child: const Text('编辑'),
                ),
            if (editing && canEditInline && onEditOverview != null)
              ThudoIconButton(
                tooltip: '更多首页设置',
                onPressed: onEditOverview,
                icon: const Icon(Icons.tune_rounded, size: 18),
              ),
            if (onViewAll != null)
              if (compact)
                ThudoIconButton(
                  tooltip: '全部服务',
                  onPressed: onViewAll,
                  icon: const Icon(Icons.chevron_right, size: 18),
                )
              else
                FButton(
                  variant: FButtonVariant.ghost,
                  size: FButtonSizeVariant.sm,
                  mainAxisSize: MainAxisSize.min,
                  onPress: onViewAll,
                  child: const Text('全部服务'),
                ),
          ],
        );
      },
    );
  }
}

class _AddServiceCardTile extends StatelessWidget {
  const _AddServiceCardTile({super.key, required this.onTap});

  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final radius = BorderRadius.circular(ThudoMetrics.cardRadius);

    return Semantics(
      container: true,
      button: onTap != null,
      label: '添加服务卡片',
      child: CustomPaint(
        painter: _DashedBorderPainter(
          color: scheme.primary.withValues(alpha: 0.48),
          radius: ThudoMetrics.cardRadius,
        ),
        child: Material(
          color: scheme.primaryContainer.withValues(alpha: 0.16),
          borderRadius: radius,
          clipBehavior: Clip.antiAlias,
          child: ThudoTappable(
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 16),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    Icons.add_circle_outline_rounded,
                    color: scheme.primary,
                    size: 24,
                  ),
                  const SizedBox(height: 6),
                  Text(
                    '添加服务卡片',
                    maxLines: 2,
                    textAlign: TextAlign.center,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleSmall?.copyWith(
                      color: scheme.primary,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _DashedBorderPainter extends CustomPainter {
  const _DashedBorderPainter({required this.color, required this.radius});

  final Color color;
  final double radius;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 1.4
      ..style = PaintingStyle.stroke;

    final rrect = RRect.fromRectAndRadius(
      Offset.zero & size,
      Radius.circular(radius),
    );
    final path = Path()..addRRect(rrect);
    const dashLength = 6.0;
    const gapLength = 4.0;
    for (final PathMetric metric in path.computeMetrics()) {
      var distance = 0.0;
      while (distance < metric.length) {
        final end = (distance + dashLength).clamp(0.0, metric.length);
        canvas.drawPath(metric.extractPath(distance, end), paint);
        distance += dashLength + gapLength;
      }
    }
  }

  @override
  bool shouldRepaint(covariant _DashedBorderPainter oldDelegate) =>
      oldDelegate.color != color || oldDelegate.radius != radius;
}
