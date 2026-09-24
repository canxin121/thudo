import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../../data/campus_clock.dart';
import '../overview_data.dart';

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
  });
  final OverviewData data;
  final VoidCallback? onSchedule;
  final VoidCallback? onTodos;
  final VoidCallback? onRefresh;
  final bool cacheOnly;
  final Widget? recoveryNotice;
  final VoidCallback? onLogin;
  final bool showAcademicTodoCount;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final known = !data.isLoading && data.source != OverviewSource.unknown;
    final next = data.nextSchedule;
    final time = data.generatedAt == null
        ? null
        : DateFormat('M月d日 HH:mm').format(campusWallTime(data.generatedAt!));
    final isOtherDay =
        data.date != null && data.date != campusDate(DateTime.now());
    final source = data.source == OverviewSource.cache ? '本地缓存' : '在线数据';
    final provenance = known
        ? '$source${time == null ? '' : ' · $time 更新'} · 北京时间'
        : data.isLoading
        ? '正在读取课程与待办，其他入口可直接使用'
        : '概览尚未加载成功';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            if (known && !isOtherDay && data.sectionErrors.schedule == null)
              ActionChip(
                avatar: const Icon(Icons.schedule, size: 18),
                label: Text(
                  next == null
                      ? '今天暂无后续日程'
                      : '接下来 ${next.startTime} · ${next.title}${next.location.isEmpty ? '' : ' · ${next.location}'}',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                onPressed: onSchedule,
              ),
            if (showAcademicTodoCount &&
                known &&
                data.sectionErrors.todos == null &&
                data.pendingTodoCount != null)
              ActionChip(
                avatar: const Icon(Icons.checklist, size: 18),
                label: Text('${data.pendingTodoCount} 项待完成'),
                onPressed: onTodos,
              ),
          ],
        ),
        const SizedBox(height: 8),
        if (!data.isLoading)
          Text(provenance, style: Theme.of(context).textTheme.bodySmall),
        if (data.isRefreshing)
          const Padding(
            padding: EdgeInsets.only(top: 10),
            child: LinearProgressIndicator(
              minHeight: 2,
              semanticsLabel: '正在更新，已有内容仍可查看',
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
            child: Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 8,
              runSpacing: 4,
              children: [
                Icon(
                  Icons.info_outline,
                  size: 16,
                  color: scheme.onSurfaceVariant,
                ),
                Text(
                  cacheOnly
                      ? '当前为离线缓存，登录后可更新'
                      : isOtherDay
                      ? '正在显示 ${data.date} 的记录，请更新今日内容'
                      : data.refreshError ?? '正在显示上次记录，内容可能已有变化',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                if (cacheOnly && onLogin != null)
                  TextButton(onPressed: onLogin, child: const Text('登录更新'))
                else if (onRefresh != null)
                  TextButton(
                    onPressed: data.isRefreshing ? null : onRefresh,
                    child: const Text('更新'),
                  ),
              ],
            ),
          ),
      ],
    );
  }
}
