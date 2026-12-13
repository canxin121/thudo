import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:thukit/info_portal.dart';

import '../../core/core.dart' hide ThudoColors;
import '../../state/thukit_info_portal_controller.dart';
import '../overview/overview_theme.dart';

const String _kInfoPortalOrigin = 'https://info.tsinghua.edu.cn';
const String _kRoamingAppBaseUrl =
    'https://info.tsinghua.edu.cn/f/info/portal_fg/common/roamingToApp';

String _buildRoamingAppUrl(String yyfwId) =>
    '$_kRoamingAppBaseUrl?yyfwid=${Uri.encodeQueryComponent(yyfwId.trim())}';

String? _resolvePortalUrl(String rawUrl) {
  final trimmed = rawUrl.trim();
  if (trimmed.isEmpty) return null;
  final uri = Uri.tryParse(trimmed);
  if (uri == null) return null;
  if (uri.hasScheme) return trimmed;
  if (trimmed.startsWith('//')) return 'https:$trimmed';
  if (trimmed.startsWith('/')) return '$_kInfoPortalOrigin$trimmed';
  return '$_kInfoPortalOrigin/$trimmed';
}

Future<void> _launchPortalWebView(
  BuildContext context, {
  required String title,
  required String url,
  String? subtitle,
}) {
  return openAuthenticatedWebView(
    context,
    title: title,
    url: url,
    subtitle: subtitle,
  );
}

class InfoWorkbenchPage extends ConsumerStatefulWidget {
  const InfoWorkbenchPage({super.key, this.initialTabIndex = 0});

  final int initialTabIndex;

  @override
  ConsumerState<InfoWorkbenchPage> createState() => _InfoWorkbenchPageState();
}

class _InfoWorkbenchPageState extends ConsumerState<InfoWorkbenchPage> {
  void _refreshAll() {
    ref.invalidate(infoWorkbenchSummaryProvider);
    ref.invalidate(infoWorkbenchAppsProvider);
    ref.invalidate(infoLoginLogsProvider);
    ref.invalidate(infoPortalMessagesProvider);
  }

  @override
  Widget build(BuildContext context) {
    return ThudoPageScaffold(
      title: const Text('信息门户工作台'),
      actions: [
        ThudoIconButton(
          tooltip: '刷新工作台',
          onPressed: _refreshAll,
          icon: const Icon(Icons.refresh_rounded),
        ),
      ],
      child: Column(
        children: [
          Expanded(
            child: ThudoTabs(
              initialIndex: widget.initialTabIndex.clamp(0, 2).toInt(),
              scrollable: true,
              expands: true,
              tabs: const [
                ThudoTabItem(
                  label: '概览',
                  child: _OverviewTab(),
                ),
                ThudoTabItem(
                  label: '站内消息',
                  child: _MessagesTab(),
                ),
                ThudoTabItem(
                  label: '常用应用',
                  child: _WorkbenchAppsTab(),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Tab 1: 概览 (Workbench Overview)
// ---------------------------------------------------------------------------

class _OverviewTab extends ConsumerStatefulWidget {
  const _OverviewTab();

  @override
  ConsumerState<_OverviewTab> createState() => _OverviewTabState();
}

class _OverviewTabState extends ConsumerState<_OverviewTab> {
  bool _showLoginLogs = false;

  Future<void> _onRefresh() async {
    ref.invalidate(infoWorkbenchSummaryProvider);
    if (_showLoginLogs) {
      ref.invalidate(infoLoginLogsProvider);
    }
    try {
      await ref.read(infoWorkbenchSummaryProvider.future);
    } catch (_) {
      // Error state is rendered via the watched AsyncValue.
    }
  }

  @override
  Widget build(BuildContext context) {
    final summaryAsync = ref.watch(infoWorkbenchSummaryProvider);

    return RefreshIndicator(
      onRefresh: _onRefresh,
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1120),
          child: summaryAsync.when(
            loading: () => ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(20, 18, 20, 32),
              children: const [
                _StatusCard(
                  icon: Icons.dashboard_customize_outlined,
                  title: '正在加载信息门户工作台…',
                  loading: true,
                ),
              ],
            ),
            error: (error, _) => ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(20, 18, 20, 32),
              children: [
                _ErrorCard(
                  message: infoPortalFailureMessage(error),
                  onRetry: () => ref.invalidate(infoWorkbenchSummaryProvider),
                ),
              ],
            ),
            data: (summary) => ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(20, 18, 20, 32),
              children: [
                if (summary.calendar != null) ...[
                  _AcademicCalendarBanner(
                    calendar: summary.calendar!,
                    totalTodoCount: summary.totalTodoCount,
                    unreadMessageCount: summary.unreadMessageCount,
                    deadlineCount: summary.deadlines.length,
                  ),
                  const SizedBox(height: 18),
                ],
                _SectionHeaderRow(
                  icon: Icons.checklist_rounded,
                  title: '跨系统待办',
                  trailing: _CountBadge(
                    label: '${summary.totalTodoCount} 项',
                    highlighted: summary.totalTodoCount > 0,
                  ),
                ),
                const SizedBox(height: 10),
                if (summary.todoGroups.isEmpty)
                  const _StatusCard(
                    icon: Icons.task_alt_rounded,
                    title: '当前没有待办事项',
                    subtitle: '各业务系统的待办事项将汇总显示在这里。',
                  )
                else
                  for (var i = 0; i < summary.todoGroups.length; i++) ...[
                    _TodoGroupCard(group: summary.todoGroups[i]),
                    if (i != summary.todoGroups.length - 1)
                      const SizedBox(height: 10),
                  ],
                const SizedBox(height: 22),
                _SectionHeaderRow(
                  icon: Icons.timer_outlined,
                  title: '重要倒计时',
                  trailing: _CountBadge(
                    label: '${summary.deadlines.length} 项',
                    highlighted: summary.deadlines.isNotEmpty,
                  ),
                ),
                const SizedBox(height: 10),
                if (summary.deadlines.isEmpty)
                  const _StatusCard(
                    icon: Icons.event_available_outlined,
                    title: '暂无重要截止日期',
                    subtitle: '当前学期暂无倒计时提醒。',
                  )
                else
                  for (var i = 0; i < summary.deadlines.length; i++) ...[
                    _DeadlineCard(deadline: summary.deadlines[i]),
                    if (i != summary.deadlines.length - 1)
                      const SizedBox(height: 10),
                  ],
                const SizedBox(height: 22),
                _LoginSecuritySection(
                  lastLoginTime: summary.lastLoginTime,
                  expanded: _showLoginLogs,
                  onToggleExpanded: () {
                    setState(() => _showLoginLogs = !_showLoginLogs);
                  },
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _AcademicCalendarBanner extends StatelessWidget {
  const _AcademicCalendarBanner({
    required this.calendar,
    required this.totalTodoCount,
    required this.unreadMessageCount,
    required this.deadlineCount,
  });

  final InfoAcademicCalendarState calendar;
  final int totalTodoCount;
  final int unreadMessageCount;
  final int deadlineCount;

  @override
  Widget build(BuildContext context) {
    final colors = ThudoColors.of(context);
    final textTheme = Theme.of(context).textTheme;
    final dateText = calendar.dateLabel.trim().isNotEmpty
        ? calendar.dateLabel.trim()
        : calendar.date.trim();
    final weekdayText = calendar.weekdayLabel.trim();

    return ThudoSurface(
      tone: ThudoSurfaceTone.raised,
      padding: const EdgeInsets.all(18),
      border: BorderSide(
        color: colors.primary.withValues(alpha: 0.25),
        width: 1,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: colors.primarySoft,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(
                  Icons.calendar_month_rounded,
                  color: colors.primary,
                  size: 22,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      calendar.termName.isNotEmpty
                          ? calendar.termName
                          : '官方校历',
                      style: textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: colors.ink,
                      ),
                    ),
                    if (calendar.termNameEn.trim().isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        calendar.termNameEn.trim(),
                        style: textTheme.bodySmall?.copyWith(
                          color: colors.muted,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              if (calendar.weekLabel.trim().isNotEmpty)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: colors.primarySoft,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    calendar.weekLabel.trim(),
                    style: textTheme.labelMedium?.copyWith(
                      color: colors.primary,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 14,
            runSpacing: 6,
            children: [
              if (dateText.isNotEmpty)
                _MetaChip(
                  icon: Icons.today_rounded,
                  text: weekdayText.isNotEmpty
                      ? '$dateText · $weekdayText'
                      : dateText,
                ),
              if (calendar.termStartDate.trim().isNotEmpty)
                _MetaChip(
                  icon: Icons.flag_outlined,
                  text: '开学日期：${calendar.termStartDate.trim()}',
                ),
            ],
          ),
          const SizedBox(height: 14),
          const ThudoDivider(),
          const SizedBox(height: 12),
          Wrap(
            spacing: 10,
            runSpacing: 8,
            children: [
              _SummaryStatPill(
                label: '待办事项',
                value: '$totalTodoCount',
                accent: totalTodoCount > 0 ? colors.primary : colors.muted,
                background: totalTodoCount > 0
                    ? colors.primarySoft
                    : colors.surfaceSubtle,
              ),
              _SummaryStatPill(
                label: '未读消息',
                value: '$unreadMessageCount',
                accent: unreadMessageCount > 0 ? colors.amber : colors.muted,
                background: unreadMessageCount > 0
                    ? colors.amberSoft
                    : colors.surfaceSubtle,
              ),
              _SummaryStatPill(
                label: '倒计时',
                value: '$deadlineCount',
                accent: deadlineCount > 0 ? colors.violet : colors.muted,
                background: deadlineCount > 0
                    ? colors.violetSoft
                    : colors.surfaceSubtle,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _TodoGroupCard extends StatelessWidget {
  const _TodoGroupCard({required this.group});

  final InfoWorkbenchTodoGroup group;

  String? _groupUrl() {
    if (group.yyfwId.trim().isNotEmpty) {
      return _buildRoamingAppUrl(group.yyfwId);
    }
    return null;
  }

  void _openGroup(BuildContext context) {
    final url = _groupUrl();
    if (url == null) {
      showThudoToast(context, '该待办分组暂无可打开的链接');
      return;
    }
    _launchPortalWebView(
      context,
      title: group.appName.isNotEmpty ? group.appName : '系统待办',
      url: url,
      subtitle: group.department.isNotEmpty ? group.department : null,
    );
  }

  void _openItem(BuildContext context, InfoWorkbenchTodoItem item) {
    final itemUrl = _resolvePortalUrl(item.url) ?? _groupUrl();
    if (itemUrl == null) {
      showThudoToast(context, '该待办项暂无可打开的链接');
      return;
    }
    _launchPortalWebView(
      context,
      title: item.title.isNotEmpty ? item.title : group.appName,
      url: itemUrl,
      subtitle: group.appName.isNotEmpty ? group.appName : null,
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = ThudoColors.of(context);
    final textTheme = Theme.of(context).textTheme;
    final hasGroupLink = _groupUrl() != null;

    return ThudoSurface(
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InkWell(
            onTap: hasGroupLink ? () => _openGroup(context) : null,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          group.appName.isNotEmpty ? group.appName : '未命名系统',
                          style: textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                            color: colors.ink,
                          ),
                        ),
                        if (group.department.trim().isNotEmpty ||
                            group.updatedAt.trim().isNotEmpty) ...[
                          const SizedBox(height: 3),
                          Text(
                            [
                              if (group.department.trim().isNotEmpty)
                                group.department.trim(),
                              if (group.updatedAt.trim().isNotEmpty)
                                '更新于 ${group.updatedAt.trim()}',
                            ].join(' · '),
                            style: textTheme.bodySmall?.copyWith(
                              color: colors.muted,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(width: 10),
                  _CountBadge(
                    label: '${group.count}',
                    highlighted: group.count > 0,
                  ),
                  if (hasGroupLink) ...[
                    const SizedBox(width: 4),
                    Icon(
                      Icons.open_in_new_rounded,
                      size: 16,
                      color: colors.muted,
                    ),
                  ],
                ],
              ),
            ),
          ),
          if (group.items.isNotEmpty) ...[
            const ThudoDivider(),
            for (var i = 0; i < group.items.length; i++) ...[
              _TodoItemTile(
                item: group.items[i],
                onTap: () => _openItem(context, group.items[i]),
              ),
              if (i != group.items.length - 1)
                const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 16),
                  child: ThudoDivider(),
                ),
            ],
          ],
        ],
      ),
    );
  }
}

class _TodoItemTile extends StatelessWidget {
  const _TodoItemTile({
    required this.item,
    required this.onTap,
  });

  final InfoWorkbenchTodoItem item;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = ThudoColors.of(context);
    final textTheme = Theme.of(context).textTheme;

    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
        child: Row(
          children: [
            Container(
              width: 6,
              height: 6,
              decoration: BoxDecoration(
                color: colors.primary,
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    item.title.isNotEmpty ? item.title : '查看待办详情',
                    style: textTheme.bodyMedium?.copyWith(color: colors.ink),
                  ),
                  if (item.createdAt.trim().isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(
                      item.createdAt.trim(),
                      style: textTheme.bodySmall?.copyWith(color: colors.muted),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(width: 8),
            Icon(
              Icons.chevron_right_rounded,
              size: 18,
              color: colors.muted,
            ),
          ],
        ),
      ),
    );
  }
}

class _DeadlineCard extends StatelessWidget {
  const _DeadlineCard({required this.deadline});

  final InfoWorkbenchDeadline deadline;

  @override
  Widget build(BuildContext context) {
    final colors = ThudoColors.of(context);
    final textTheme = Theme.of(context).textTheme;
    final resolvedUrl = _resolvePortalUrl(deadline.url);
    final days = deadline.daysRemaining;
    final isUrgent = days <= 3;

    final countdownLabel = days < 0
        ? '已过 ${days.abs()} 天'
        : days == 0
        ? '今天截止'
        : '剩余 $days 天';

    final dateHint = [
      if (deadline.datePrefix.trim().isNotEmpty) deadline.datePrefix.trim(),
      if (deadline.dateSuffix.trim().isNotEmpty) deadline.dateSuffix.trim(),
    ].join(' ');

    return ThudoSurface(
      padding: const EdgeInsets.all(15),
      onTap: resolvedUrl == null
          ? null
          : () => _launchPortalWebView(
              context,
              title: deadline.title.isNotEmpty ? deadline.title : '倒计时详情',
              url: resolvedUrl,
            ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            decoration: BoxDecoration(
              color: isUrgent ? colors.amberSoft : colors.violetSoft,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  countdownLabel,
                  style: textTheme.labelLarge?.copyWith(
                    color: isUrgent ? colors.amber : colors.violet,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  deadline.title.isNotEmpty ? deadline.title : '未命名日程',
                  style: textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w600,
                    color: colors.ink,
                  ),
                ),
                if (deadline.contentText.trim().isNotEmpty) ...[
                  const SizedBox(height: 3),
                  Text(
                    deadline.contentText.trim(),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: textTheme.bodySmall?.copyWith(color: colors.muted),
                  ),
                ],
                if (dateHint.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(
                    dateHint,
                    style: textTheme.labelSmall?.copyWith(color: colors.faint),
                  ),
                ],
              ],
            ),
          ),
          if (resolvedUrl != null) ...[
            const SizedBox(width: 8),
            Icon(
              Icons.open_in_new_rounded,
              size: 16,
              color: colors.muted,
            ),
          ],
        ],
      ),
    );
  }
}

class _LoginSecuritySection extends ConsumerWidget {
  const _LoginSecuritySection({
    required this.lastLoginTime,
    required this.expanded,
    required this.onToggleExpanded,
  });

  final String? lastLoginTime;
  final bool expanded;
  final VoidCallback onToggleExpanded;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = ThudoColors.of(context);
    final textTheme = Theme.of(context).textTheme;
    final cleanLastLogin = lastLoginTime?.trim() ?? '';

    return ThudoSurface(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.verified_user_outlined,
                size: 20,
                color: colors.primary,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '登录安全记录',
                      style: textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: colors.ink,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      cleanLastLogin.isNotEmpty
                          ? '上次登录：$cleanLastLogin'
                          : '上次登录时间暂无记录',
                      style: textTheme.bodySmall?.copyWith(color: colors.muted),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              ThudoButton(
                variant: FButtonVariant.outline,
                size: FButtonSizeVariant.sm,
                onPress: onToggleExpanded,
                suffix: Icon(
                  expanded
                      ? Icons.expand_less_rounded
                      : Icons.expand_more_rounded,
                  size: 16,
                ),
                child: Text(expanded ? '收起记录' : '最近登录'),
              ),
            ],
          ),
          if (expanded) ...[
            const SizedBox(height: 12),
            const ThudoDivider(),
            const SizedBox(height: 12),
            const _LoginLogsList(),
          ],
        ],
      ),
    );
  }
}

class _LoginLogsList extends ConsumerWidget {
  const _LoginLogsList();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final logsAsync = ref.watch(infoLoginLogsProvider);
    final colors = ThudoColors.of(context);
    final textTheme = Theme.of(context).textTheme;

    return logsAsync.when(
      loading: () => const Padding(
        padding: EdgeInsets.symmetric(vertical: 12),
        child: Row(
          children: [
            ThudoActivityIndicator(size: 18),
            SizedBox(width: 10),
            Text('正在加载登录日志…'),
          ],
        ),
      ),
      error: (error, _) => _ErrorCard(
        message: infoPortalFailureMessage(error),
        onRetry: () => ref.invalidate(infoLoginLogsProvider),
      ),
      data: (logs) {
        if (logs.isEmpty) {
          return Text(
            '暂无最近登录日志。',
            style: textTheme.bodySmall?.copyWith(color: colors.muted),
          );
        }
        return Column(
          children: [
            for (var i = 0; i < logs.length; i++) ...[
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      Icons.history_rounded,
                      size: 16,
                      color: colors.muted,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            logs[i].loginTime.isNotEmpty
                                ? logs[i].loginTime
                                : '未知时间',
                            style: textTheme.bodyMedium?.copyWith(
                              color: colors.ink,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            [
                              if (logs[i].ipAddress.trim().isNotEmpty)
                                'IP：${logs[i].ipAddress.trim()}',
                              if (logs[i].locationOrNote.trim().isNotEmpty)
                                logs[i].locationOrNote.trim(),
                            ].join(' · '),
                            style: textTheme.bodySmall?.copyWith(
                              color: colors.muted,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              if (i != logs.length - 1) const ThudoDivider(),
            ],
          ],
        );
      },
    );
  }
}

// ---------------------------------------------------------------------------
// Tab 2: 站内消息 (Messages)
// ---------------------------------------------------------------------------

class _MessagesTab extends ConsumerStatefulWidget {
  const _MessagesTab();

  @override
  ConsumerState<_MessagesTab> createState() => _MessagesTabState();
}

class _MessagesTabState extends ConsumerState<_MessagesTab> {
  bool _readOnly = false;

  Future<void> _onRefresh() async {
    ref.invalidate(infoPortalMessagesProvider(_readOnly));
    try {
      await ref.read(infoPortalMessagesProvider(_readOnly).future);
    } catch (_) {
      // Error state is rendered via the watched AsyncValue.
    }
  }

  Future<void> _openMessageDetail(InfoPortalMessage message) async {
    await showThudoDialog<void>(
      context: context,
      builder: (context) => ThudoDialog(
        constraints: const BoxConstraints(maxWidth: 640, maxHeight: 680),
        body: SizedBox(
          width: 580,
          height: 520,
          child: _MessageDetailSheet(
            message: message,
            isCurrentlyUnreadView: !_readOnly,
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final messagesAsync = ref.watch(infoPortalMessagesProvider(_readOnly));
    final colors = ThudoColors.of(context);
    final textTheme = Theme.of(context).textTheme;

    return RefreshIndicator(
      onRefresh: _onRefresh,
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1120),
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(20, 18, 20, 32),
            children: [
              Row(
                children: [
                  ThudoFilterPill(
                    label: '未读',
                    icon: Icons.mark_email_unread_outlined,
                    selected: !_readOnly,
                    onPressed: () {
                      if (_readOnly) {
                        setState(() => _readOnly = false);
                      }
                    },
                  ),
                  const SizedBox(width: 8),
                  ThudoFilterPill(
                    label: '已读',
                    icon: Icons.mark_email_read_outlined,
                    selected: _readOnly,
                    onPressed: () {
                      if (!_readOnly) {
                        setState(() => _readOnly = true);
                      }
                    },
                  ),
                  const Spacer(),
                  if (messagesAsync.value != null)
                    Text(
                      '共 ${messagesAsync.value!.totalRows} 条',
                      style: textTheme.bodySmall?.copyWith(color: colors.muted),
                    ),
                ],
              ),
              const SizedBox(height: 14),
              messagesAsync.when(
                loading: () => const _StatusCard(
                  icon: Icons.mail_outline_rounded,
                  title: '正在加载站内消息…',
                  loading: true,
                ),
                error: (error, _) => _ErrorCard(
                  message: infoPortalFailureMessage(error),
                  onRetry: () =>
                      ref.invalidate(infoPortalMessagesProvider(_readOnly)),
                ),
                data: (page) {
                  if (page.items.isEmpty) {
                    return _StatusCard(
                      icon: _readOnly
                          ? Icons.drafts_outlined
                          : Icons.mark_email_read_outlined,
                      title: _readOnly ? '暂无已读消息' : '没有未读消息',
                      subtitle: _readOnly
                          ? '您还没有已读的门户站内消息。'
                          : '所有信息门户站内消息都已查看。',
                    );
                  }
                  return Column(
                    children: [
                      for (var i = 0; i < page.items.length; i++) ...[
                        _PortalMessageCard(
                          message: page.items[i],
                          showUnreadDot: !_readOnly && !page.items[i].isRead,
                          onTap: () => _openMessageDetail(page.items[i]),
                        ),
                        if (i != page.items.length - 1)
                          const SizedBox(height: 10),
                      ],
                    ],
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PortalMessageCard extends StatelessWidget {
  const _PortalMessageCard({
    required this.message,
    required this.showUnreadDot,
    required this.onTap,
  });

  final InfoPortalMessage message;
  final bool showUnreadDot;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = ThudoColors.of(context);
    final textTheme = Theme.of(context).textTheme;

    return ThudoSurface(
      padding: const EdgeInsets.all(15),
      onTap: onTap,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Container(
              width: 8,
              height: 8,
              decoration: BoxDecoration(
                color: showUnreadDot ? colors.primary : colors.borderStrong,
                shape: BoxShape.circle,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  message.title.isNotEmpty ? message.title : '无标题消息',
                  style: textTheme.titleSmall?.copyWith(
                    fontWeight: showUnreadDot
                        ? FontWeight.w700
                        : FontWeight.w500,
                    color: colors.ink,
                  ),
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 12,
                  runSpacing: 4,
                  children: [
                    if (message.source.trim().isNotEmpty)
                      _MetaChip(
                        icon: Icons.apartment_rounded,
                        text: message.source.trim(),
                      ),
                    if (message.createdAt.trim().isNotEmpty)
                      _MetaChip(
                        icon: Icons.schedule_rounded,
                        text: message.createdAt.trim(),
                      ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Icon(
            Icons.chevron_right_rounded,
            size: 18,
            color: colors.muted,
          ),
        ],
      ),
    );
  }
}

class _MessageDetailSheet extends ConsumerStatefulWidget {
  const _MessageDetailSheet({
    required this.message,
    required this.isCurrentlyUnreadView,
  });

  final InfoPortalMessage message;
  final bool isCurrentlyUnreadView;

  @override
  ConsumerState<_MessageDetailSheet> createState() =>
      _MessageDetailSheetState();
}

class _MessageDetailSheetState extends ConsumerState<_MessageDetailSheet> {
  InfoPortalMessageDetail? _detail;
  Object? _error;
  bool _loading = true;
  bool _markingRead = false;
  bool _markedRead = false;

  @override
  void initState() {
    super.initState();
    _markedRead = widget.message.isRead && !widget.isCurrentlyUnreadView;
    _loadDetail();
  }

  Future<void> _loadDetail() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final client = await ref.read(thuKitInfoPortalProvider.future);
      final detail = await client.portalMessageDetail(widget.message.id);
      if (!mounted) return;
      setState(() {
        _detail = detail;
        _loading = false;
      });
    } on Object catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error;
        _loading = false;
      });
    }
  }

  Future<void> _markAsRead() async {
    if (_markingRead || _markedRead) return;
    setState(() => _markingRead = true);
    try {
      final client = await ref.read(thuKitInfoPortalProvider.future);
      await client.markPortalMessageRead(widget.message.id);
      ref.invalidate(infoPortalMessagesProvider);
      ref.invalidate(infoWorkbenchSummaryProvider);
      if (!mounted) return;
      setState(() {
        _markingRead = false;
        _markedRead = true;
      });
      showThudoToast(context, '已标记为已读');
    } on Object catch (error) {
      if (!mounted) return;
      setState(() => _markingRead = false);
      showThudoToast(
        context,
        '标为已读失败',
        description: infoPortalFailureMessage(error),
        isError: true,
      );
    }
  }

  String _bodyText(InfoPortalMessageDetail detail) {
    final text = detail.contentText.trim();
    if (text.isNotEmpty) return text;
    final strippedHtml = detail.contentHtml
        .replaceAll(RegExp(r'<[^>]*>'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    return strippedHtml.isNotEmpty ? strippedHtml : '（该消息暂无正文内容）';
  }

  @override
  Widget build(BuildContext context) {
    final colors = ThudoColors.of(context);
    final textTheme = Theme.of(context).textTheme;
    final title = _detail?.title.trim().isNotEmpty == true
        ? _detail!.title.trim()
        : widget.message.title;
    final source = _detail?.source.trim().isNotEmpty == true
        ? _detail!.source.trim()
        : widget.message.source;
    final createdAt = _detail?.createdAt.trim().isNotEmpty == true
        ? _detail!.createdAt.trim()
        : widget.message.createdAt;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Text(
                title.isNotEmpty ? title : '站内消息详情',
                style: textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: colors.ink,
                ),
              ),
            ),
            const SizedBox(width: 8),
            ThudoIconButton(
              tooltip: '关闭',
              onPressed: () => Navigator.of(context).maybePop(),
              icon: const Icon(Icons.close_rounded, size: 18),
            ),
          ],
        ),
        if (source.isNotEmpty || createdAt.isNotEmpty) ...[
          const SizedBox(height: 6),
          Wrap(
            spacing: 12,
            runSpacing: 4,
            children: [
              if (source.isNotEmpty)
                _MetaChip(icon: Icons.apartment_rounded, text: source),
              if (createdAt.isNotEmpty)
                _MetaChip(icon: Icons.schedule_rounded, text: createdAt),
            ],
          ),
        ],
        const SizedBox(height: 12),
        const ThudoDivider(),
        const SizedBox(height: 12),
        Expanded(
          child: _loading
              ? const Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      ThudoActivityIndicator(),
                      SizedBox(height: 10),
                      Text('正在加载消息正文…'),
                    ],
                  ),
                )
              : _error != null
              ? Center(
                  child: _ErrorCard(
                    message: infoPortalFailureMessage(_error!),
                    onRetry: _loadDetail,
                  ),
                )
              : SingleChildScrollView(
                  child: SelectableText(
                    _bodyText(_detail!),
                    style: textTheme.bodyMedium?.copyWith(
                      color: colors.ink,
                      height: 1.6,
                    ),
                  ),
                ),
        ),
        const SizedBox(height: 12),
        const ThudoDivider(),
        const SizedBox(height: 12),
        Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            if (!_markedRead)
              ThudoButton(
                variant: FButtonVariant.primary,
                size: FButtonSizeVariant.sm,
                onPress: _markingRead ? null : _markAsRead,
                prefix: _markingRead
                    ? const ThudoActivityIndicator(size: 14)
                    : const Icon(Icons.done_all_rounded, size: 16),
                child: Text(_markingRead ? '处理中…' : '标为已读'),
              )
            else
              _CountBadge(label: '已读', highlighted: false),
            const SizedBox(width: 8),
            ThudoButton(
              variant: FButtonVariant.ghost,
              size: FButtonSizeVariant.sm,
              onPress: () => Navigator.of(context).maybePop(),
              child: const Text('关闭'),
            ),
          ],
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// Tab 3: 常用应用 (Workbench Apps)
// ---------------------------------------------------------------------------

class _WorkbenchAppsTab extends ConsumerWidget {
  const _WorkbenchAppsTab();

  Future<void> _onRefresh(WidgetRef ref) async {
    ref.invalidate(infoWorkbenchAppsProvider);
    try {
      await ref.read(infoWorkbenchAppsProvider.future);
    } catch (_) {
      // Error state is rendered via the watched AsyncValue.
    }
  }

  void _openApp(BuildContext context, InfoWorkbenchApp app) {
    final url = app.yyfwId.trim().isNotEmpty
        ? _buildRoamingAppUrl(app.yyfwId)
        : _resolvePortalUrl(app.url);
    if (url == null) {
      showThudoToast(context, '该应用暂无可用的访问地址');
      return;
    }
    _launchPortalWebView(
      context,
      title: app.name.isNotEmpty ? app.name : '门户应用',
      url: url,
      subtitle: app.department.isNotEmpty ? app.department : null,
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final appsAsync = ref.watch(infoWorkbenchAppsProvider);

    return RefreshIndicator(
      onRefresh: () => _onRefresh(ref),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1120),
          child: appsAsync.when(
            loading: () => ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(20, 18, 20, 32),
              children: const [
                _StatusCard(
                  icon: Icons.apps_rounded,
                  title: '正在加载常用应用…',
                  loading: true,
                ),
              ],
            ),
            error: (error, _) => ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(20, 18, 20, 32),
              children: [
                _ErrorCard(
                  message: infoPortalFailureMessage(error),
                  onRetry: () => ref.invalidate(infoWorkbenchAppsProvider),
                ),
              ],
            ),
            data: (apps) {
              if (apps.frequent.isEmpty && apps.favorite.isEmpty) {
                return ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.fromLTRB(20, 18, 20, 32),
                  children: const [
                    _StatusCard(
                      icon: Icons.apps_outage_rounded,
                      title: '暂无常用或收藏应用',
                      subtitle: '在信息门户中收藏常用业务系统后，将自动同步至此。',
                    ),
                  ],
                );
              }
              return ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(20, 18, 20, 32),
                children: [
                  _SectionHeaderRow(
                    icon: Icons.bolt_rounded,
                    title: '常用应用',
                    trailing: _CountBadge(
                      label: '${apps.frequent.length}',
                      highlighted: apps.frequent.isNotEmpty,
                    ),
                  ),
                  const SizedBox(height: 10),
                  if (apps.frequent.isEmpty)
                    const _StatusCard(
                      icon: Icons.apps_rounded,
                      title: '暂无常用应用记录',
                    )
                  else
                    _AppGrid(
                      apps: apps.frequent,
                      isFavoriteSection: false,
                      onTapApp: (app) => _openApp(context, app),
                    ),
                  const SizedBox(height: 22),
                  _SectionHeaderRow(
                    icon: Icons.star_outline_rounded,
                    title: '我的收藏',
                    trailing: _CountBadge(
                      label: '${apps.favorite.length}',
                      highlighted: apps.favorite.isNotEmpty,
                    ),
                  ),
                  const SizedBox(height: 10),
                  if (apps.favorite.isEmpty)
                    const _StatusCard(
                      icon: Icons.star_border_rounded,
                      title: '暂无收藏应用',
                    )
                  else
                    _AppGrid(
                      apps: apps.favorite,
                      isFavoriteSection: true,
                      onTapApp: (app) => _openApp(context, app),
                    ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

class _AppGrid extends StatelessWidget {
  const _AppGrid({
    required this.apps,
    required this.isFavoriteSection,
    required this.onTapApp,
  });

  final List<InfoWorkbenchApp> apps;
  final bool isFavoriteSection;
  final ValueChanged<InfoWorkbenchApp> onTapApp;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final columns = width >= 880
            ? 3
            : width >= 540
            ? 2
            : 1;
        const spacing = 10.0;
        final itemWidth = (width - spacing * (columns - 1)) / columns;

        return Wrap(
          spacing: spacing,
          runSpacing: spacing,
          children: [
            for (final app in apps)
              SizedBox(
                width: itemWidth,
                child: _AppTileCard(
                  app: app,
                  isFavorite: isFavoriteSection,
                  onTap: () => onTapApp(app),
                ),
              ),
          ],
        );
      },
    );
  }
}

class _AppTileCard extends StatelessWidget {
  const _AppTileCard({
    required this.app,
    required this.isFavorite,
    required this.onTap,
  });

  final InfoWorkbenchApp app;
  final bool isFavorite;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = ThudoColors.of(context);
    final textTheme = Theme.of(context).textTheme;
    final subtitleParts = <String>[
      if (app.department.trim().isNotEmpty) app.department.trim(),
      if (app.category.trim().isNotEmpty) app.category.trim(),
    ];

    return ThudoSurface(
      padding: const EdgeInsets.all(14),
      onTap: onTap,
      child: Row(
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: isFavorite ? colors.amberSoft : colors.primarySoft,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(
              isFavorite ? Icons.star_rounded : Icons.apps_rounded,
              size: 20,
              color: isFavorite ? colors.amber : colors.primary,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        app.name.isNotEmpty ? app.name : '未命名应用',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w600,
                          color: colors.ink,
                        ),
                      ),
                    ),
                    if (app.mobileFriendly) ...[
                      const SizedBox(width: 6),
                      Tooltip(
                        message: '适配移动端',
                        child: Icon(
                          Icons.smartphone_rounded,
                          size: 14,
                          color: colors.muted,
                        ),
                      ),
                    ],
                  ],
                ),
                if (subtitleParts.isNotEmpty) ...[
                  const SizedBox(height: 3),
                  Text(
                    subtitleParts.join(' · '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: textTheme.bodySmall?.copyWith(color: colors.muted),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: 6),
          Icon(
            Icons.open_in_new_rounded,
            size: 16,
            color: colors.muted,
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Shared UI helpers
// ---------------------------------------------------------------------------

class _SectionHeaderRow extends StatelessWidget {
  const _SectionHeaderRow({
    required this.icon,
    required this.title,
    this.trailing,
  });

  final IconData icon;
  final String title;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final colors = ThudoColors.of(context);
    final textTheme = Theme.of(context).textTheme;

    return Row(
      children: [
        Icon(icon, size: 19, color: colors.primary),
        const SizedBox(width: 8),
        Text(
          title,
          style: textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w700,
            color: colors.ink,
          ),
        ),
        if (trailing != null) ...[
          const SizedBox(width: 8),
          trailing!,
        ],
      ],
    );
  }
}

class _CountBadge extends StatelessWidget {
  const _CountBadge({
    required this.label,
    required this.highlighted,
  });

  final String label;
  final bool highlighted;

  @override
  Widget build(BuildContext context) {
    final colors = ThudoColors.of(context);
    final textTheme = Theme.of(context).textTheme;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: highlighted ? colors.primarySoft : colors.surfaceSubtle,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        label,
        style: textTheme.labelSmall?.copyWith(
          color: highlighted ? colors.primary : colors.muted,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

class _SummaryStatPill extends StatelessWidget {
  const _SummaryStatPill({
    required this.label,
    required this.value,
    required this.accent,
    required this.background,
  });

  final String label;
  final String value;
  final Color accent;
  final Color background;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            label,
            style: textTheme.labelMedium?.copyWith(color: accent),
          ),
          const SizedBox(width: 6),
          Text(
            value,
            style: textTheme.labelLarge?.copyWith(
              color: accent,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

class _MetaChip extends StatelessWidget {
  const _MetaChip({
    required this.icon,
    required this.text,
  });

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    final colors = ThudoColors.of(context);
    final textTheme = Theme.of(context).textTheme;

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 14, color: colors.muted),
        const SizedBox(width: 4),
        Text(
          text,
          style: textTheme.bodySmall?.copyWith(color: colors.muted),
        ),
      ],
    );
  }
}

class _StatusCard extends StatelessWidget {
  const _StatusCard({
    required this.icon,
    required this.title,
    this.subtitle,
    this.loading = false,
  });

  final IconData icon;
  final String title;
  final String? subtitle;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    final colors = ThudoColors.of(context);
    final textTheme = Theme.of(context).textTheme;

    return ThudoSurface(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (loading)
            const ThudoActivityIndicator()
          else
            Icon(icon, size: 28, color: colors.muted),
          const SizedBox(height: 10),
          Text(
            title,
            textAlign: TextAlign.center,
            style: textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w600,
              color: colors.ink,
            ),
          ),
          if (subtitle != null && subtitle!.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              subtitle!,
              textAlign: TextAlign.center,
              style: textTheme.bodySmall?.copyWith(color: colors.muted),
            ),
          ],
        ],
      ),
    );
  }
}

class _ErrorCard extends StatelessWidget {
  const _ErrorCard({
    required this.message,
    required this.onRetry,
  });

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final colors = ThudoColors.of(context);
    final textTheme = Theme.of(context).textTheme;

    return ThudoSurface(
      padding: const EdgeInsets.all(18),
      border: BorderSide(
        color: colors.danger.withValues(alpha: 0.35),
        width: 1,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.error_outline_rounded, size: 28, color: colors.danger),
          const SizedBox(height: 8),
          Text(
            message,
            textAlign: TextAlign.center,
            style: textTheme.bodyMedium?.copyWith(color: colors.ink),
          ),
          const SizedBox(height: 12),
          ThudoButton(
            variant: FButtonVariant.primary,
            size: FButtonSizeVariant.sm,
            onPress: onRetry,
            prefix: const Icon(Icons.refresh_rounded, size: 16),
            child: const Text('重试'),
          ),
        ],
      ),
    );
  }
}
