import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/core.dart';
import '../../data/campus_clock.dart';
import '../../state/campus_auth_controller.dart' show runtimeErrorMessage;
import '../../state/overview_controller.dart';
import '../overview/overview_data.dart';
import '../overview/widgets/overview_glance_strip.dart' show overviewProvenance;

class HomeworkDeadlinesForWeek extends ConsumerWidget {
  const HomeworkDeadlinesForWeek({
    super.key,
    required this.firstDay,
    required this.lastDay,
    this.onViewAll,
  });

  /// Campus calendar dates, with UTC storage for timezone-independent fields.
  final DateTime firstDay;
  final DateTime lastDay;
  final VoidCallback? onViewAll;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final value = ref.watch(overviewProvider);
    return HomeworkWeekDeadlines(
      data: value.value ?? const OverviewData.loading(),
      firstDay: firstDay,
      lastDay: lastDay,
      errorMessage: value.hasError ? runtimeErrorMessage(value.error!) : null,
      onRetry: () => ref.read(overviewProvider.notifier).refresh(),
      onViewAll: onViewAll,
    );
  }
}

/// A calendar view of Rust's complete, ordered assignment list. This only
/// selects the visible campus dates; it does not create or modify schedule data.
class HomeworkWeekDeadlines extends StatelessWidget {
  const HomeworkWeekDeadlines({
    super.key,
    required this.data,
    required this.firstDay,
    required this.lastDay,
    this.errorMessage,
    this.onRetry,
    this.onViewAll,
  });

  final OverviewData data;
  final DateTime firstDay;
  final DateTime lastDay;
  final String? errorMessage;
  final VoidCallback? onRetry;
  final VoidCallback? onViewAll;

  @override
  Widget build(BuildContext context) {
    final start = DateTime.utc(firstDay.year, firstDay.month, firstDay.day);
    final end = DateTime.utc(lastDay.year, lastDay.month, lastDay.day + 1);
    final items = data.todos
        .where((item) {
          final due = item.dueAtUtc;
          if (due == null) return false;
          final time = campusWallTime(due);
          return !time.isBefore(start) && time.isBefore(end);
        })
        .toList(growable: false);
    final error =
        errorMessage ??
        data.sectionErrors.todos ??
        (!data.isLoading && data.source == OverviewSource.unknown
            ? '作业数据来源未确认'
            : null);
    final loading = data.isLoading && error == null;
    final scheme = Theme.of(context).colorScheme;

    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: ShuimuliSurface(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(Icons.alarm_outlined, size: 18, color: scheme.tertiary),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    loading || error != null
                        ? '本周作业截止'
                        : '本周作业截止 · ${items.length} 项',
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                ),
                if (onViewAll != null)
                  TextButton(onPressed: onViewAll, child: const Text('全部作业')),
              ],
            ),
            if (loading)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 8),
                child: LinearProgressIndicator(
                  minHeight: 2,
                  semanticsLabel: '正在加载作业截止日期',
                ),
              )
            else if (error != null)
              Row(
                children: [
                  Expanded(
                    child: Text(
                      '作业截止日期暂时无法显示：$error',
                      style: TextStyle(color: scheme.error),
                    ),
                  ),
                  if (onRetry != null)
                    TextButton(onPressed: onRetry, child: const Text('重试')),
                ],
              )
            else ...[
              if (items.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 6),
                  child: Text('本周暂无作业截止'),
                )
              else
                ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 152),
                  child: ListView.separated(
                    key: ValueKey(
                      'homework-deadlines:${start.toIso8601String()}',
                    ),
                    shrinkWrap: true,
                    primary: false,
                    itemCount: items.length,
                    separatorBuilder: (_, _) => const Divider(height: 1),
                    itemBuilder: (context, index) {
                      final item = items[index];
                      final due = campusWallTime(item.dueAtUtc!);
                      return Padding(
                        padding: const EdgeInsets.symmetric(vertical: 6),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '${DateFormat('M月d日 HH:mm').format(due)} 截止',
                              style: Theme.of(context).textTheme.labelMedium
                                  ?.copyWith(color: scheme.tertiary),
                            ),
                            Text(item.title),
                            if (item.description != null)
                              Text(
                                item.description!,
                                style: Theme.of(context).textTheme.bodySmall,
                              ),
                          ],
                        ),
                      );
                    },
                  ),
                ),
              Text(
                [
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
        ),
      ),
    );
  }
}
