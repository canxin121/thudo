import 'package:thudo/core/widgets/thudo_responsive.dart';
import 'package:flutter/material.dart';
import '../../../data/experience_preferences.dart';
import 'service_glance_preview.dart';

import '../overview_data.dart';
import '../overview_theme.dart';
import 'package:thudo/features/services/service_models.dart';
import 'package:thudo/features/services/widgets/service_card.dart';
import 'overview_components.dart';
import 'overview_freshness.dart';
import 'overview_states.dart';

class TodayCoursesCard extends StatelessWidget {
  const TodayCoursesCard({
    super.key,
    required this.courses,
    this.recordDate,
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
  });

  final List<Course> courses;
  final String? recordDate;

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
    final emptyState = recordDate != null
        ? (icon: Icons.event_available_outlined, message: '该日没有课程')
        : allFinished
        ? (icon: Icons.event_busy_outlined, message: '今天的课程已结束')
        : (icon: Icons.event_available_outlined, message: '今天没有课程');

    return ThudoSurface(
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ThudoSectionHeader(
            title: recordDate == null ? '今日课程' : '$recordDate 课程记录',
            actionLabel: '查看课表',
            onAction: onViewAll,
            statusBuilder: (compact) => OverviewFreshnessBadge(
              scope: '课程',
              source: source,
              freshness: freshness,
              generatedAt: generatedAt,
              showTag: !compact,
            ),
            onRefresh: onRefresh,
            refreshing: isRefreshing,
            refreshTooltip: '刷新今日课程',
          ),
          if (status == OverviewSectionStatus.empty)
            OverviewInlineEmptyState(
              icon: emptyState.icon,
              message: emptyState.message,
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
    final theme = Theme.of(context);
    return Padding(
      padding: EdgeInsets.only(top: 12, bottom: isLast ? 2 : 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '${course.startTime}–${course.endTime}',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.labelMedium?.copyWith(color: course.accent),
          ),
          const SizedBox(height: 4),
          Text(
            course.title,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.titleSmall,
          ),
          if (course.location.trim().isNotEmpty) ...[
            const SizedBox(height: 3),
            Text(
              course.location,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodySmall,
            ),
          ],
          if (course.isCurrent)
            Text(
              '进行中',
              style: theme.textTheme.labelSmall?.copyWith(color: course.accent),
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

  final List<TodoItem> items;
  final List<bool> completed;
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
      isLoading: isLoading,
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
              showTag: !compact,
            ),
            onRefresh: onRefresh,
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
          Checkbox(
            value: completed,
            onChanged: onChanged == null
                ? null
                : (value) => onChanged!(value ?? false),
            visualDensity: VisualDensity.compact,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(6),
            ),
            side: BorderSide(
              color: ThudoColors.of(context).borderStrong,
              width: 1.5,
            ),
            fillColor: WidgetStateProperty.resolveWith((states) {
              return states.contains(WidgetState.selected)
                  ? ThudoColors.of(context).primary
                  : Colors.transparent;
            }),
            checkColor: Theme.of(context).colorScheme.onPrimary,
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
  final bool isLoading;
  final String? errorMessage;
  final VoidCallback? onRetry;
  final ValueChanged<ServiceItem>? onCatalogServiceTap;
  final VoidCallback? onViewAll;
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
  Widget build(BuildContext context) {
    final catalog = catalogServices;
    final effectiveError =
        errorMessage ??
        (catalog == null
            ? '校园服务暂时无法加载'
            : catalog.isEmpty
            ? '暂无可用服务'
            : null);
    final status = resolveOverviewSectionStatus(
      isLoading: isLoading,
      isEmpty: catalog?.isEmpty ?? true,
      errorMessage: effectiveError,
    );
    final includeLaundry =
        showLaundry &&
        onLaundryTap != null &&
        pinnedServiceIds.contains('laundry');
    final serviceById = {
      for (final service in catalog ?? const <ServiceItem>[])
        service.id: service,
    };
    final order = pinnedServiceIds.isEmpty
        ? (catalog ?? const <ServiceItem>[]).map((item) => item.id).toList()
        : [...pinnedServiceIds];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ThudoSectionHeader(
          title: '校园服务',
          actionLabel: '全部服务',
          onAction: onViewAll,
        ),
        const SizedBox(height: 14),
        if (status != null && !includeLaundry)
          ThudoSurface(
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
          ),
        if (status != null && includeLaundry)
          ThudoSurface(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: OverviewSectionStateView(
              status: status,
              emptyIcon: Icons.widgets_outlined,
              emptyTitle: '校园服务列表暂不可用',
              emptyMessage: '宿舍洗衣入口仍可直接使用',
              errorMessage: effectiveError ?? '请稍后再试',
              onRetry: onRetry,
              compact: true,
              loadingRows: 1,
            ),
          ),
        if (catalog != null || includeLaundry)
          ThudoCardGrid(
            minColumns: 2,
            gap: 10,
            equalHeights: true,
            children: [
              for (final id in order)
                if (id == 'laundry' && includeLaundry)
                  ServiceCard(
                    key: const ValueKey('laundry'),
                    service: laundryServiceItem,
                    compact: true,
                    onTap: onLaundryTap,
                    preview: hasLaundryLocation && previewLoader != null
                        ? ServiceGlancePreview(
                            key: ValueKey((
                              'preview-laundry',
                              laundryLocationKey,
                            )),
                            serviceId: 'laundry',
                            load: previewLoader!,
                            peek: peekPreviewLoader,
                            refresh: refreshPreviewLoader,
                            enabled: laundryPreviewEnabled,
                            autoRefresh: previewsAutoRefresh,
                            disabledMessage: previewDisabledMessage,
                            refreshKey: previewRefreshKey,
                            refreshInterval: const Duration(minutes: 3),
                          )
                        : Padding(
                            padding: const EdgeInsets.only(top: 10),
                            child: Text(
                              hasLaundryLocation ? '点开查看空闲设备' : '选择宿舍楼栋',
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                          ),
                  )
                else if (serviceById[id] case final service?)
                  ServiceCard(
                    key: ValueKey(service.id),
                    service: service,
                    compact: true,
                    preview:
                        previewLoader != null && serviceSupportsGlance(service)
                        ? ServiceGlancePreview(
                            key: ValueKey('preview-${service.id}'),
                            serviceId: service.id,
                            load: previewLoader!,
                            peek: peekPreviewLoader,
                            refresh: refreshPreviewLoader,
                            enabled: previewsEnabled,
                            accent: serviceCategoryAccent(
                              context,
                              service.category,
                            ),
                            autoRefresh: previewsAutoRefresh,
                            disabledMessage: previewDisabledMessage,
                            refreshKey: previewRefreshKey,
                          )
                        : null,
                    onTap: onCatalogServiceTap == null
                        ? null
                        : () => onCatalogServiceTap!(service),
                  ),
            ],
          ),
      ],
    );
  }
}
