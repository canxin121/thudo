import 'package:flutter/material.dart';
import '../../../data/experience_preferences.dart';
import 'service_glance_preview.dart';

import '../overview_data.dart';
import '../overview_theme.dart';
import 'package:thyou/features/services/service_models.dart';
import 'package:thyou/features/services/widgets/service_card.dart';
import 'overview_components.dart';
import 'overview_states.dart';

class TodayCoursesCard extends StatelessWidget {
  const TodayCoursesCard({
    super.key,
    required this.courses,
    this.recordDate,
    this.source = OverviewSource.unknown,
    this.isLoading = false,
    this.errorMessage,
    this.onRetry,
    this.onViewAll,
  });

  final List<Course> courses;
  final String? recordDate;
  final OverviewSource source;
  final bool isLoading;
  final String? errorMessage;
  final VoidCallback? onRetry;
  final VoidCallback? onViewAll;

  @override
  Widget build(BuildContext context) {
    final effectiveError =
        errorMessage ??
        (!isLoading && source == OverviewSource.unknown ? '概览数据未确认' : null);
    final status = resolveOverviewSectionStatus(
      isLoading: isLoading,
      isEmpty: courses.isEmpty,
      errorMessage: effectiveError,
    );

    return ThyouSurface(
      padding: const EdgeInsets.fromLTRB(24, 22, 24, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ThyouSectionHeader(
            title: recordDate == null ? '今日课程' : '$recordDate 课程记录',
            actionLabel: '查看课表',
            onAction: onViewAll,
          ),
          if (status != null)
            OverviewSectionStateView(
              status: status,
              emptyIcon: Icons.event_available_outlined,
              emptyTitle: recordDate == null ? '今天没有课程' : '该日没有课程',
              emptyMessage: '留一点时间给自己',
              errorMessage: effectiveError ?? '请稍后再试',
              onRetry: onRetry,
            )
          else
            ...List.generate(
              courses.length,
              (index) => _CourseTile(
                course: courses[index],
                isLast: index == courses.length - 1,
              ),
            ),
        ],
      ),
    );
  }
}

class _CourseTile extends StatelessWidget {
  const _CourseTile({required this.course, required this.isLast});

  final Course course;
  final bool isLast;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(top: 21, bottom: isLast ? 10 : 0),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 62,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  course.startTime,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 3),
                Text(
                  course.endTime,
                  style: Theme.of(context).textTheme.labelMedium,
                ),
              ],
            ),
          ),
          Container(
            width: 3,
            height: 56,
            margin: const EdgeInsets.only(right: 14),
            decoration: BoxDecoration(
              color: course.accent,
              borderRadius: BorderRadius.circular(99),
            ),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  course.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 7),
                Row(
                  children: [
                    const Icon(
                      Icons.location_on_outlined,
                      size: 15,
                      color: ThyouColors.muted,
                    ),
                    const SizedBox(width: 4),
                    Flexible(
                      child: Text(
                        course.location,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.bodyMedium,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          ThyouStatusPill(
            label: course.isCurrent ? '进行中' : '已安排',
            backgroundColor: course.accent.withValues(alpha: 0.11),
            foregroundColor: course.accent,
            icon: course.isCurrent ? Icons.circle : null,
          ),
        ],
      ),
    );
  }
}

class TodoCard extends StatelessWidget {
  const TodoCard({
    super.key,
    required this.items,
    required this.completed,
    this.source = OverviewSource.unknown,
    this.isLoading = false,
    this.errorMessage,
    this.onRetry,
    this.onChanged,
    this.onViewAll,
  });

  final List<TodoItem> items;
  final List<bool> completed;
  final OverviewSource source;
  final bool isLoading;
  final String? errorMessage;
  final VoidCallback? onRetry;
  final void Function(int index, bool value)? onChanged;
  final VoidCallback? onViewAll;

  @override
  Widget build(BuildContext context) {
    final effectiveError =
        errorMessage ??
        (!isLoading && source == OverviewSource.unknown ? '概览数据未确认' : null);
    final status = resolveOverviewSectionStatus(
      isLoading: isLoading,
      isEmpty: items.isEmpty,
      errorMessage: effectiveError,
    );

    return ThyouSurface(
      padding: const EdgeInsets.fromLTRB(24, 22, 24, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ThyouSectionHeader(
            title: '待办',
            actionLabel: '全部',
            onAction: onViewAll,
          ),
          if (status != null)
            OverviewSectionStateView(
              status: status,
              emptyIcon: Icons.check_circle_outline,
              emptyTitle: '今天没有待办',
              emptyMessage: '安排得很从容',
              errorMessage: effectiveError ?? '请稍后再试',
              onRetry: onRetry,
            )
          else
            ...List.generate(
              items.length,
              (index) => _TodoTile(
                item: items[index],
                completed: index < completed.length
                    ? completed[index]
                    : items[index].isCompleted,
                isLast: index == items.length - 1,
                onChanged: onChanged == null
                    ? null
                    : (value) => onChanged!(index, value),
              ),
            ),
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
      color: completed ? ThyouColors.faint : ThyouColors.ink,
      decoration: completed ? TextDecoration.lineThrough : null,
      decorationColor: ThyouColors.faint,
    );

    return Padding(
      padding: EdgeInsets.only(top: 17, bottom: isLast ? 10 : 0),
      child: Row(
        children: [
          Checkbox(
            value: completed,
            onChanged: onChanged == null
                ? null
                : (value) => onChanged!(value ?? false),
            visualDensity: VisualDensity.compact,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(6),
            ),
            side: const BorderSide(color: ThyouColors.borderStrong, width: 1.5),
            fillColor: WidgetStateProperty.resolveWith((states) {
              return states.contains(WidgetState.selected)
                  ? ThyouColors.primary
                  : Colors.transparent;
            }),
            checkColor: Colors.white,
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
                const SizedBox(height: 5),
                Text(
                  item.dueLabel,
                  style: Theme.of(context).textTheme.labelMedium?.copyWith(
                    color: completed ? ThyouColors.faint : ThyouColors.muted,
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

class CampusServicesSection extends StatelessWidget {
  const CampusServicesSection({
    super.key,
    this.catalogServices,
    this.isLoading = false,
    this.errorMessage,
    this.onRetry,
    this.onCatalogServiceTap,
    this.onViewAll,
    this.previewLoader,
    this.previewsEnabled = false,
    this.previewsAutoRefresh = true,
    this.previewRefreshKey,
  });

  final List<ServiceItem>? catalogServices;
  final bool isLoading;
  final String? errorMessage;
  final VoidCallback? onRetry;
  final ValueChanged<ServiceItem>? onCatalogServiceTap;
  final VoidCallback? onViewAll;
  final Future<ServiceGlanceData> Function(String)? previewLoader;
  final bool previewsEnabled;
  final bool previewsAutoRefresh;
  final Object? previewRefreshKey;

  @override
  Widget build(BuildContext context) {
    final catalog = catalogServices;
    final effectiveError =
        errorMessage ??
        (catalog == null
            ? '服务目录未配置，无法确认可用能力'
            : catalog.isEmpty
            ? '服务目录未返回已确认的服务能力，请刷新后重试'
            : null);
    final status = resolveOverviewSectionStatus(
      isLoading: isLoading,
      isEmpty: catalog?.isEmpty ?? true,
      errorMessage: effectiveError,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ThyouSectionHeader(
          title: '校园服务',
          actionLabel: '全部服务',
          onAction: onViewAll,
        ),
        const SizedBox(height: 14),
        if (status != null)
          ThyouSurface(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: OverviewSectionStateView(
              status: status,
              emptyIcon: Icons.widgets_outlined,
              emptyTitle: '暂无可用服务',
              emptyMessage: '常用校园服务会显示在这里',
              errorMessage: effectiveError ?? '请稍后再试',
              onRetry: onRetry,
              compact: false,
              loadingRows: 2,
            ),
          )
        else if (catalog != null)
          LayoutBuilder(
            builder: (context, constraints) {
              final columns = constraints.maxWidth >= 1040
                  ? 4
                  : constraints.maxWidth >= 560
                  ? 2
                  : 1;
              final gap = 14.0;
              final itemWidth =
                  (constraints.maxWidth - gap * (columns - 1)) / columns;

              return Wrap(
                spacing: gap,
                runSpacing: gap,
                children: [
                  for (final service in catalog)
                    SizedBox(
                      width: itemWidth,
                      child: ServiceCard(
                        service: service,
                        compact: true,
                        preview:
                            previewLoader != null &&
                                service.canRead &&
                                service.capabilities.contains(
                                  const {
                                    'learn': 'read_courses',
                                    'campus_card': 'read_card_balance',
                                    'electricity': 'read_electricity_remainder',
                                    'library': 'read_library_areas',
                                    'classroom': 'read_classroom_availability',
                                    'info': 'read_announcements',
                                  }[service.id],
                                )
                            ? ServiceGlancePreview(
                                key: ValueKey('preview-${service.id}'),
                                serviceId: service.id,
                                load: previewLoader!,
                                enabled: previewsEnabled,
                                autoRefresh: previewsAutoRefresh,
                                refreshKey: previewRefreshKey,
                              )
                            : null,
                        onTap: onCatalogServiceTap == null
                            ? null
                            : () => onCatalogServiceTap!(service),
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
