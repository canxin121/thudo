import 'package:flutter/material.dart';
import 'package:forui/forui.dart';

import '../../../core/core.dart' as core;
import '../overview_data.dart';
import '../overview_theme.dart';
import '../widgets/overview_components.dart';
import '../widgets/overview_states.dart';

class SchedulePage extends StatelessWidget {
  const SchedulePage({
    super.key,
    required this.data,
    this.sectionErrors,
    this.onRetry,
  });

  final OverviewData data;
  final OverviewSectionErrors? sectionErrors;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final errors = sectionErrors ?? data.sectionErrors;
    final scheduleError = _overviewSectionError(data, errors.schedule);
    final status = resolveOverviewSectionStatus(
      isLoading: data.isLoading,
      isEmpty: data.courses.isEmpty,
      errorMessage: scheduleError,
    );

    return _DestinationPage(
      title: '课表',
      subtitle: data.semesterLabel,
      child: ThyouSurface(
        padding: const EdgeInsets.fromLTRB(24, 20, 24, 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ThyouSectionHeader(title: '今日课程'),
            if (status != null)
              OverviewSectionStateView(
                status: status,
                emptyIcon: Icons.event_available_outlined,
                emptyTitle: '今天没有课程',
                emptyMessage: '留一点时间给自己',
                errorMessage: scheduleError ?? '请稍后再试',
                onRetry: onRetry,
                compact: false,
                loadingRows: 3,
              )
            else
              ...List.generate(
                data.courses.length,
                (index) => _ScheduleRow(
                  course: data.courses[index],
                  isLast: index == data.courses.length - 1,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class CoursesPage extends StatelessWidget {
  const CoursesPage({
    super.key,
    required this.data,
    this.sectionErrors,
    this.onRetry,
  });

  final OverviewData data;
  final OverviewSectionErrors? sectionErrors;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final errors = sectionErrors ?? data.sectionErrors;
    final coursesError = _overviewSectionError(data, errors.courses);
    final status = resolveOverviewSectionStatus(
      isLoading: data.isLoading,
      isEmpty: data.courses.isEmpty,
      errorMessage: coursesError,
    );

    return _DestinationPage(
      title: '课程',
      subtitle: data.semesterLabel,
      child: status == null
          ? LayoutBuilder(
              builder: (context, constraints) {
                final columns = constraints.maxWidth >= 920
                    ? 3
                    : constraints.maxWidth >= 560
                    ? 2
                    : 1;
                final gap = 14.0;
                final width =
                    (constraints.maxWidth - gap * (columns - 1)) / columns;
                return Wrap(
                  spacing: gap,
                  runSpacing: gap,
                  children: [
                    for (final course in data.courses)
                      SizedBox(
                        width: width,
                        child: _CourseSummary(course: course),
                      ),
                  ],
                );
              },
            )
          : ThyouSurface(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: OverviewSectionStateView(
                status: status,
                emptyIcon: Icons.auto_stories_outlined,
                emptyTitle: '暂无课程',
                emptyMessage: '课程数据准备好后会显示在这里',
                errorMessage: coursesError ?? '请稍后再试',
                onRetry: onRetry,
                compact: false,
              ),
            ),
    );
  }
}

class SettingsPage extends StatelessWidget {
  const SettingsPage({
    super.key,
    required this.data,
    this.accountLabel,
    this.onLogout,
  });

  final OverviewData data;
  final String? accountLabel;
  final VoidCallback? onLogout;

  @override
  Widget build(BuildContext context) {
    return _DestinationPage(
      title: '设置',
      subtitle: '账户与数据状态',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ThyouSurface(
            padding: const EdgeInsets.fromLTRB(22, 20, 22, 20),
            child: Row(
              children: [
                const CircleAvatar(
                  radius: 25,
                  backgroundColor: ThyouColors.primary,
                  child: Text(
                    'Y',
                    style: TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w700,
                      fontSize: 18,
                    ),
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        accountLabel?.trim().isNotEmpty == true
                            ? accountLabel!.trim()
                            : '统一认证账户',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      const SizedBox(height: 4),
                      Text(
                        data.semesterLabel,
                        style: Theme.of(context).textTheme.bodyMedium,
                      ),
                    ],
                  ),
                ),
                ThyouStatusPill(
                  label: _sourceLabel(data.source),
                  backgroundColor: ThyouColors.primarySoft,
                  foregroundColor: ThyouColors.primary,
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          ThyouSurface(
            padding: const EdgeInsets.fromLTRB(22, 18, 22, 18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ThyouSectionHeader(title: '数据状态'),
                const SizedBox(height: 4),
                _SettingRow(
                  icon: Icons.cloud_done_outlined,
                  title: '概览数据',
                  value: _freshnessLabel(data.source, data.freshness),
                ),
                const Divider(height: 24),
                const _SettingRow(
                  icon: Icons.sync_outlined,
                  title: '同步方式',
                  value: '按需刷新',
                ),
              ],
            ),
          ),
          if (onLogout != null) ...[
            const SizedBox(height: 24),
            SizedBox(
              width: double.infinity,
              child: FButton(
                variant: .outline,
                onPress: onLogout,
                child: const Text('退出登录'),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _DestinationPage extends StatelessWidget {
  const _DestinationPage({
    required this.title,
    required this.subtitle,
    required this.child,
  });

  final String title;
  final String subtitle;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 24, 20, 32),
      child: core.ThyouContent(
        maxWidth: ThyouMetrics.pageMaxWidth,
        padding: EdgeInsets.zero,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: Theme.of(context).textTheme.displaySmall),
            const SizedBox(height: 6),
            Text(subtitle, style: Theme.of(context).textTheme.bodyMedium),
            const SizedBox(height: 24),
            child,
          ],
        ),
      ),
    );
  }
}

class _ScheduleRow extends StatelessWidget {
  const _ScheduleRow({required this.course, required this.isLast});

  final Course course;
  final bool isLast;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(top: 18, bottom: isLast ? 0 : 18),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 74,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  course.startTime,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 4),
                Text(
                  course.endTime,
                  style: Theme.of(context).textTheme.labelMedium,
                ),
              ],
            ),
          ),
          Container(
            width: 4,
            height: 54,
            margin: const EdgeInsets.only(right: 16),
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
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    const Icon(
                      Icons.location_on_outlined,
                      size: 16,
                      color: ThyouColors.muted,
                    ),
                    const SizedBox(width: 5),
                    Expanded(
                      child: Text(
                        course.location,
                        style: Theme.of(context).textTheme.bodyMedium,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          if (course.isCurrent)
            const ThyouStatusPill(
              label: '进行中',
              backgroundColor: ThyouColors.primarySoft,
              foregroundColor: ThyouColors.primary,
            ),
        ],
      ),
    );
  }
}

class _CourseSummary extends StatelessWidget {
  const _CourseSummary({required this.course});

  final Course course;

  @override
  Widget build(BuildContext context) {
    return ThyouSurface(
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 10,
                height: 10,
                decoration: BoxDecoration(
                  color: course.accent,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 9),
              Expanded(
                child: Text(
                  course.title,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          Text(
            '${course.startTime} – ${course.endTime}',
            style: Theme.of(context).textTheme.headlineSmall,
          ),
          const SizedBox(height: 6),
          Text(course.location, style: Theme.of(context).textTheme.bodyMedium),
        ],
      ),
    );
  }
}

class _SettingRow extends StatelessWidget {
  const _SettingRow({
    required this.icon,
    required this.title,
    required this.value,
  });

  final IconData icon;
  final String title;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, color: ThyouColors.primary, size: 21),
        const SizedBox(width: 12),
        Expanded(
          child: Text(title, style: Theme.of(context).textTheme.bodyLarge),
        ),
        Text(value, style: Theme.of(context).textTheme.bodyMedium),
      ],
    );
  }
}

String _sourceLabel(OverviewSource source) {
  return switch (source) {
    OverviewSource.live => '实时',
    OverviewSource.cache => '缓存',
    OverviewSource.unknown => '未知',
  };
}

String _freshnessLabel(OverviewSource source, OverviewFreshness freshness) {
  if (source == OverviewSource.unknown) {
    return '未确认';
  }
  return switch (freshness) {
    OverviewFreshness.ready => '可用',
    OverviewFreshness.stale => '缓存数据',
  };
}

String? _overviewSectionError(OverviewData data, String? supplied) {
  if (supplied != null) {
    return supplied;
  }
  if (!data.isLoading && data.source == OverviewSource.unknown) {
    return '概览数据未确认';
  }
  return null;
}
