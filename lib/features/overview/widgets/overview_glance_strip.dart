import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:thudo/core/utils/relative_time.dart';
import 'package:thudo/core/widgets/thudo_surface.dart';
import '../../../data/campus_clock.dart';
import '../overview_data.dart';

String overviewProvenance(OverviewData data, {DateTime? now}) {
  if (data.isLoading && data.source == OverviewSource.unknown) {
    return '正在读取课程与待办';
  }
  if (data.source == OverviewSource.unknown) return '概览尚未加载成功';
  final age = data.generatedAt == null
      ? null
      : formatRelativeCacheAge(data.generatedAt!, now: now);
  final source = data.source == OverviewSource.cache ? '本地缓存' : '在线数据';
  return '$source${age == null ? '' : ' · $age 更新'}';
}

class OverviewGlanceStrip extends StatelessWidget {
  const OverviewGlanceStrip({
    super.key,
    required this.data,
    this.onSchedule,
    this.onTodos,
    this.onRefresh,
    this.cacheOnly = false,
    this.recoveryNotice,
    this.onLogin,
    this.showAcademicTodoCount = true,
    this.showProvenance = true,
    this.showSchedule = true,
  });
  final OverviewData data;
  final VoidCallback? onSchedule;
  final VoidCallback? onTodos;
  final VoidCallback? onRefresh;
  final bool cacheOnly;
  final Widget? recoveryNotice;
  final VoidCallback? onLogin;
  final bool showAcademicTodoCount;
  final bool showProvenance;
  final bool showSchedule;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final known = data.source != OverviewSource.unknown;
    final next = data.nextSchedule;
    final isOtherDay =
        data.date != null && data.date != campusDate(DateTime.now());
    final provenance = overviewProvenance(data);
    final showNextClass =
        showSchedule &&
        known &&
        !isOtherDay &&
        data.sectionErrors.schedule == null;
    final showTodoCount =
        showAcademicTodoCount &&
        known &&
        data.sectionErrors.todos == null &&
        data.pendingTodoCount != null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (showNextClass || showTodoCount)
          LayoutBuilder(
            builder: (context, constraints) {
              final narrow = constraints.maxWidth < 560;
              final nextCard = _NextClassGlance(
                next: next,
                hasCourses: data.courses.isNotEmpty,
                onTap: onSchedule,
              );
              final todoCount = () {
                if (data.todos.isEmpty) return data.pendingTodoCount ?? 0;
                final (:upcoming, :overdue) = partitionTodos(data.todos);
                final adjusted =
                    (data.pendingTodoCount ?? upcoming.length) - overdue.length;
                if (upcoming.length >= adjusted) return upcoming.length;
                return adjusted > 0 ? adjusted : 0;
              }();
              final todoCard = _TodoCountGlance(
                count: todoCount,
                onTap: onTodos,
              );
              if (!showNextClass) return todoCard;
              if (!showTodoCount) return nextCard;
              if (narrow) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [nextCard, const SizedBox(height: 8), todoCard],
                );
              }
              return IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(child: nextCard),
                    const SizedBox(width: 10),
                    SizedBox(width: 174, child: todoCard),
                  ],
                ),
              );
            },
          ),
        if (showNextClass && data.courses.isNotEmpty) ...[
          const SizedBox(height: 10),
          _CourseTimeline(courses: data.courses, onTap: onSchedule),
        ],
        if (showProvenance &&
            (!data.isLoading || data.source != OverviewSource.unknown)) ...[
          const SizedBox(height: 8),
          Text(provenance, style: Theme.of(context).textTheme.bodySmall),
        ],
        if (data.isRefreshing)
          const Padding(
            padding: EdgeInsets.only(top: 10),
            child: RepaintBoundary(
              child: LinearProgressIndicator(
                minHeight: 2,
                semanticsLabel: '正在更新，已有内容仍可查看',
              ),
            ),
          ),
        if (recoveryNotice != null)
          recoveryNotice!
        else if (cacheOnly ||
            data.refreshError != null ||
            data.freshness == OverviewFreshness.stale ||
            isOtherDay)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: LayoutBuilder(
              builder: (context, constraints) {
                final infoIcon = Icon(
                  Icons.info_outline,
                  size: 16,
                  color: scheme.onSurfaceVariant,
                );
                final message = Text(
                  cacheOnly
                      ? '当前为离线缓存，登录后可更新'
                      : isOtherDay
                      ? '正在显示 ${data.date} 的记录，请更新今日内容'
                      : data.refreshError ?? '正在显示上次记录，内容可能已有变化',
                  style: Theme.of(context).textTheme.bodySmall,
                );
                Widget? buildAction(bool fullWidth) {
                  if (cacheOnly && onLogin != null) {
                    return FButton(
                      variant: fullWidth
                          ? FButtonVariant.outline
                          : FButtonVariant.ghost,
                      size: FButtonSizeVariant.sm,
                      mainAxisSize:
                          fullWidth ? MainAxisSize.max : MainAxisSize.min,
                      onPress: onLogin,
                      child: const Text('登录更新'),
                    );
                  }
                  if (onRefresh != null) {
                    return FButton(
                      variant: fullWidth
                          ? FButtonVariant.outline
                          : FButtonVariant.ghost,
                      size: FButtonSizeVariant.sm,
                      mainAxisSize:
                          fullWidth ? MainAxisSize.max : MainAxisSize.min,
                      onPress: data.isRefreshing ? null : onRefresh,
                      child: data.isRefreshing
                          ? const Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                SizedBox(
                                  width: 14,
                                  height: 14,
                                  child: RepaintBoundary(
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                    ),
                                  ),
                                ),
                                SizedBox(width: 6),
                                Text('更新中'),
                              ],
                            )
                          : const Text('更新'),
                    );
                  }
                  return null;
                }

                if (constraints.maxWidth < 420) {
                  final action = buildAction(true);
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          infoIcon,
                          const SizedBox(width: 8),
                          Expanded(child: message),
                        ],
                      ),
                      if (action != null) ...[
                        const SizedBox(height: 8),
                        SizedBox(width: double.infinity, child: action),
                      ],
                    ],
                  );
                }
                final action = buildAction(false);
                return Row(
                  children: [
                    infoIcon,
                    const SizedBox(width: 8),
                    Expanded(child: message),
                    if (action != null) ...[
                      const SizedBox(width: 8),
                      action,
                    ],
                  ],
                );
              },
            ),
          ),
      ],
    );
  }
}

class _CourseTimeline extends StatelessWidget {
  const _CourseTimeline({required this.courses, this.onTap});

  final List<Course> courses;
  final VoidCallback? onTap;

  List<_TimelineCourse> _validCourses() {
    final result = <_TimelineCourse>[];
    for (final course in courses) {
      final start = _clockMinutes(course.startTime);
      var end = _clockMinutes(course.endTime);
      if (start == null || end == null) continue;
      if (end <= start && course.endTime.contains('/')) end += 24 * 60;
      if (end <= start || end - start > 12 * 60) continue;
      result.add(_TimelineCourse(course: course, start: start, end: end));
    }
    result.sort((a, b) {
      final byStart = a.start.compareTo(b.start);
      return byStart == 0 ? a.end.compareTo(b.end) : byStart;
    });
    return result;
  }

  @override
  Widget build(BuildContext context) {
    final events = _validCourses();
    if (events.isEmpty) return const SizedBox.shrink();

    final laneEnds = <int>[];
    for (final event in events) {
      var lane = laneEnds.indexWhere((end) => end <= event.start);
      if (lane < 0) {
        lane = laneEnds.length;
        laneEnds.add(event.end);
      } else {
        laneEnds[lane] = event.end;
      }
      event.lane = lane;
    }

    final first = events.first;
    final last = events.reduce((a, b) => a.end > b.end ? a : b);
    final span = (last.end - first.start).clamp(1, 24 * 60);
    final semantics = [
      '今日课程时间线，共 ${events.length} 门课程。',
      for (final event in events)
        '${event.course.title}，${event.course.startTime} 至 ${event.course.endTime}'
            '${event.course.location.trim().isEmpty ? '' : '，${event.course.location}'}。',
    ].join('');
    final scheme = Theme.of(context).colorScheme;
    return Semantics(
      container: true,
      button: onTap != null,
      label: semantics,
      onTap: onTap,
      child: ExcludeSemantics(
        child: ThudoSurface(
          tone: ThudoSurfaceTone.subtle,
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 13),
          onTap: onTap,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(Icons.timeline_rounded, size: 18, color: scheme.primary),
                  const SizedBox(width: 7),
                  Expanded(
                    child: Text(
                      '今日课程节奏',
                      style: Theme.of(context).textTheme.labelLarge,
                    ),
                  ),
                  Text(
                    '${events.length} 门 · 按课程时间',
                    style: Theme.of(context).textTheme.labelSmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                  if (onTap != null) ...[
                    const SizedBox(width: 4),
                    Icon(
                      Icons.chevron_right_rounded,
                      size: 18,
                      color: scheme.onSurfaceVariant,
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 12),
              LayoutBuilder(
                builder: (context, constraints) {
                  final chartHeight = laneEnds.length * 21.0;
                  return SizedBox(
                    width: constraints.maxWidth,
                    height: chartHeight,
                    child: Stack(
                      clipBehavior: Clip.hardEdge,
                      children: [
                        for (var tick = 0; tick <= 4; tick++)
                          Positioned(
                            left: constraints.maxWidth * tick / 4,
                            top: 0,
                            bottom: 0,
                            child: Container(
                              width: 1,
                              color: scheme.outlineVariant.withValues(
                                alpha: tick == 0 || tick == 4 ? 0.55 : 0.35,
                              ),
                            ),
                          ),
                        for (final event in events)
                          Positioned(
                            left:
                                constraints.maxWidth *
                                ((event.start - first.start) / span),
                            top: event.lane * 21.0 + 2,
                            width:
                                (constraints.maxWidth *
                                        ((event.end - event.start) / span))
                                    .clamp(8.0, constraints.maxWidth)
                                    .toDouble(),
                            height: 15,
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                color: event.course.accent.withValues(
                                  alpha: 0.2,
                                ),
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(
                                  color: event.course.accent.withValues(
                                    alpha: 0.78,
                                  ),
                                  width: 1,
                                ),
                              ),
                              child: Center(
                                child: LayoutBuilder(
                                  builder: (context, labelConstraints) {
                                    if (labelConstraints.maxWidth < 56) {
                                      return const SizedBox.shrink();
                                    }
                                    return Padding(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 5,
                                      ),
                                      child: Text(
                                        event.course.title,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: Theme.of(context)
                                            .textTheme
                                            .labelSmall
                                            ?.copyWith(
                                              color: event.course.accent,
                                              fontSize: 10,
                                              height: 1,
                                            ),
                                      ),
                                    );
                                  },
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  );
                },
              ),
              const SizedBox(height: 7),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    first.course.startTime,
                    style: Theme.of(context).textTheme.labelSmall,
                  ),
                  Text(
                    last.course.endTime,
                    style: Theme.of(context).textTheme.labelSmall,
                    textAlign: TextAlign.end,
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 12,
                runSpacing: 6,
                children: [
                  for (final event in events)
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 7,
                          height: 7,
                          decoration: BoxDecoration(
                            color: event.course.accent,
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 5),
                        ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 190),
                          child: Text(
                            '${event.course.startTime} ${event.course.title}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.labelSmall,
                          ),
                        ),
                      ],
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

class _TimelineCourse {
  _TimelineCourse({
    required this.course,
    required this.start,
    required this.end,
  });

  final Course course;
  final int start;
  final int end;
  int lane = 0;
}

int? _clockMinutes(String raw) {
  final match = RegExp(r'(\d{1,2}):(\d{2})').firstMatch(raw);
  if (match == null) return null;
  final hour = int.tryParse(match.group(1)!);
  final minute = int.tryParse(match.group(2)!);
  if (hour == null || minute == null || hour > 23 || minute > 59) return null;
  return hour * 60 + minute;
}

class _NextClassGlance extends StatelessWidget {
  const _NextClassGlance({
    required this.next,
    required this.hasCourses,
    this.onTap,
  });

  final Course? next;
  final bool hasCourses;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final time = next == null ? null : '${next!.startTime} – ${next!.endTime}';
    return ThudoSurface(
      tone: ThudoSurfaceTone.subtle,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      onTap: onTap,
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: scheme.primary.withValues(alpha: 0.11),
              borderRadius: BorderRadius.circular(13),
            ),
            alignment: Alignment.center,
            child: Icon(
              Icons.event_available_outlined,
              color: scheme.primary,
              size: 21,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  next == null ? '今日课表' : '下一节课程 · $time',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.labelMedium,
                ),
                const SizedBox(height: 3),
                Text(
                  next?.title ?? (hasCourses ? '今天课程已结束' : '今天没有课程'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.titleSmall,
                ),
                if (next?.location.trim().isNotEmpty == true) ...[
                  const SizedBox(height: 2),
                  Text(
                    next!.location,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ],
            ),
          ),
          if (onTap != null) ...[
            const SizedBox(width: 8),
            Icon(Icons.chevron_right, color: scheme.onSurfaceVariant),
          ],
        ],
      ),
    );
  }
}

class _TodoCountGlance extends StatelessWidget {
  const _TodoCountGlance({required this.count, this.onTap});

  final int count;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return ThudoSurface(
      tone: ThudoSurfaceTone.raised,
      padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 13),
      onTap: onTap,
      child: Row(
        children: [
          Icon(Icons.checklist_rounded, color: scheme.primary, size: 22),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('待办事项', style: Theme.of(context).textTheme.labelMedium),
                const SizedBox(height: 2),
                Text(
                  count == 0 ? '暂无待完成' : '$count 项待完成',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.titleSmall?.copyWith(
                    color: count == 0
                        ? scheme.onSurfaceVariant
                        : scheme.primary,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
          if (onTap != null)
            Icon(Icons.chevron_right, color: scheme.onSurfaceVariant),
        ],
      ),
    );
  }
}
