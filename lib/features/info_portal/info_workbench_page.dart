import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:thukit/info_portal.dart';

import '../../core/core.dart' hide ThudoColors;
import '../../state/thukit_info_portal_controller.dart';
import '../overview/overview_theme.dart';
import '../overview/widgets/overview_components.dart' as overview;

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

Future<void> _launchResolvedAppWebView(
  BuildContext context,
  WidgetRef ref, {
  required String title,
  String? yyfwId,
  String? fallbackUrl,
  String? subtitle,
}) async {
  final trimmedId = yyfwId?.trim() ?? '';
  String? targetUrl;
  if (trimmedId.isNotEmpty) {
    try {
      final gateway = await ref.read(thuKitInfoPortalProvider.future);
      final resolved = await gateway.resolveAppRedirectUrl(trimmedId);
      targetUrl = _resolvePortalUrl(resolved);
    } catch (_) {
      targetUrl = null;
    }
    targetUrl ??= _buildRoamingAppUrl(trimmedId);
  } else if (fallbackUrl != null) {
    targetUrl = _resolvePortalUrl(fallbackUrl);
  }
  if (!context.mounted) return;
  if (targetUrl == null) {
    showThudoToast(context, '该应用暂无可用的访问地址');
    return;
  }
  await _launchPortalWebView(
    context,
    title: title,
    url: targetUrl,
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
    ref.invalidate(infoWorkbenchTodosDoneProvider);
    ref.invalidate(infoWorkbenchFavoriteDepartmentsProvider);
    ref.invalidate(infoUserProfileProvider);
    ref.invalidate(infoWorkbenchAppsProvider);
    ref.invalidate(infoCommonServicesListProvider);
    ref.invalidate(infoLoginLogsProvider);
    ref.invalidate(infoPortalMessagesProvider);
  }

  Future<void> _openPreferencesDialog() async {
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => Dialog(
        insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480),
          child: const Padding(
            padding: EdgeInsets.all(20),
            child: _PortalPreferencesDialog(),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ThudoPageScaffold(
      title: const Text('信息门户工作台'),
      actions: [
        ThudoIconButton(
          key: const Key('info_workbench_preferences_button'),
          tooltip: '门户偏好设置',
          onPressed: _openPreferencesDialog,
          icon: const Icon(Icons.tune_rounded),
        ),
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
              scrollable: false,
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
  bool _showDoneTodos = false;
  int _donePage = 1;
  bool _clearingTodoCache = false;

  Future<void> _onRefresh() async {
    ref.invalidate(infoWorkbenchSummaryProvider);
    ref.invalidate(infoWorkbenchFavoriteDepartmentsProvider);
    ref.invalidate(infoUserProfileProvider);
    if (_showDoneTodos) {
      ref.invalidate(infoWorkbenchTodosDoneProvider(_donePage));
    }
    if (_showLoginLogs) {
      ref.invalidate(infoLoginLogsProvider);
    }
    try {
      await ref.read(infoWorkbenchSummaryProvider.future);
    } catch (_) {
      // Error state is rendered via the watched AsyncValue.
    }
  }

  Future<void> _clearTodoCache() async {
    if (_clearingTodoCache) return;
    setState(() => _clearingTodoCache = true);
    try {
      final gateway = await ref.read(thuKitInfoPortalProvider.future);
      await gateway.clearWorkbenchTodoCache();
      ref.invalidate(infoWorkbenchSummaryProvider);
      ref.invalidate(infoWorkbenchTodosDoneProvider);
      if (!mounted) return;
      showThudoToast(context, '已清除待办缓存并刷新');
    } on Object catch (error) {
      if (!mounted) return;
      showThudoToast(
        context,
        '清除缓存失败',
        description: infoPortalFailureMessage(error),
        isError: true,
      );
    } finally {
      if (mounted) {
        setState(() => _clearingTodoCache = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final summaryAsync = ref.watch(infoWorkbenchSummaryProvider);
    final favoriteDeptsAsync = ref.watch(
      infoWorkbenchFavoriteDepartmentsProvider,
    );
    final userProfileAsync = ref.watch(infoUserProfileProvider);

    return RefreshIndicator(
      onRefresh: _onRefresh,
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1440),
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
            data: (summary) {
              final todosColumn = Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _SectionHeaderRow(
                    icon: Icons.checklist_rounded,
                    title: '跨系统待办',
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        ThudoButton(
                          key: const Key('info_workbench_clear_cache_button'),
                          variant: FButtonVariant.ghost,
                          size: FButtonSizeVariant.xs,
                          onPress: _clearingTodoCache ? null : _clearTodoCache,
                          prefix: _clearingTodoCache
                              ? const ThudoActivityIndicator(size: 12)
                              : const Icon(Icons.cached_rounded, size: 14),
                          child: Text(_clearingTodoCache ? '清理中…' : '清除缓存'),
                        ),
                        const SizedBox(width: 6),
                        _CountBadge(
                          label: '${summary.totalTodoCount} 项',
                          highlighted: summary.totalTodoCount > 0,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 8),
                  ThudoEqualRow(
                    spacing: 8,
                    runSpacing: 8,
                    minItemWidth: 96,
                    maxColumns: 2,
                    children: [
                      ThudoFilterPill(
                        key: const Key('info_workbench_todos_pending_pill'),
                        label: '待办',
                        icon: Icons.pending_actions_rounded,
                        selected: !_showDoneTodos,
                        expand: true,
                        onPressed: () {
                          if (_showDoneTodos) {
                            setState(() => _showDoneTodos = false);
                          }
                        },
                      ),
                      ThudoFilterPill(
                        key: const Key('info_workbench_todos_done_pill'),
                        label: '已办',
                        icon: Icons.task_alt_rounded,
                        selected: _showDoneTodos,
                        expand: true,
                        onPressed: () {
                          if (!_showDoneTodos) {
                            setState(() {
                              _showDoneTodos = true;
                              _donePage = 1;
                            });
                          }
                        },
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  if (!_showDoneTodos) ...[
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
                          const SizedBox(height: 8),
                      ],
                  ] else
                    _DoneTodosSection(
                      page: _donePage,
                      onPageChanged: (nextPage) {
                        setState(() => _donePage = nextPage);
                      },
                    ),
                ],
              );

              final sideColumn = Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _SectionHeaderRow(
                    icon: Icons.timer_outlined,
                    title: '重要倒计时',
                    trailing: _CountBadge(
                      label: '${summary.deadlines.length} 项',
                      highlighted: summary.deadlines.isNotEmpty,
                    ),
                  ),
                  const SizedBox(height: 8),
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
                        const SizedBox(height: 8),
                    ],
                  if (userProfileAsync.value != null &&
                      _hasVisibleUserProfile(userProfileAsync.value!)) ...[
                    const SizedBox(height: 14),
                    _UserProfileCompactHeader(profile: userProfileAsync.value!),
                  ],
                  if (favoriteDeptsAsync.value != null &&
                      favoriteDeptsAsync.value!.isNotEmpty) ...[
                    const SizedBox(height: 10),
                    _FavoriteDepartmentsStrip(
                      departments: favoriteDeptsAsync.value!,
                    ),
                  ],
                  const SizedBox(height: 14),
                  _LoginSecuritySection(
                    lastLoginTime: summary.lastLoginTime,
                    expanded: _showLoginLogs,
                    onToggleExpanded: () {
                      setState(() => _showLoginLogs = !_showLoginLogs);
                    },
                  ),
                ],
              );

              return ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
                children: [
                  if (summary.calendar != null) ...[
                    _AcademicCalendarBanner(
                      calendar: summary.calendar!,
                      totalTodoCount: summary.totalTodoCount,
                      unreadMessageCount: summary.unreadMessageCount,
                      deadlineCount: summary.deadlines.length,
                    ),
                    const SizedBox(height: 14),
                  ],
                  LayoutBuilder(
                    builder: (context, constraints) {
                      if (constraints.maxWidth >= 960) {
                        return Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(flex: 3, child: todosColumn),
                            const SizedBox(width: 16),
                            Expanded(flex: 2, child: sideColumn),
                          ],
                        );
                      }
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          todosColumn,
                          const SizedBox(height: 16),
                          sideColumn,
                        ],
                      );
                    },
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

bool _hasVisibleUserProfile(InfoUserProfile profile) {
  return (profile.name?.trim().isNotEmpty ?? false) ||
      profile.userId.trim().isNotEmpty ||
      (profile.unitName?.trim().isNotEmpty ?? false) ||
      (profile.identityType?.trim().isNotEmpty ?? false);
}

class _UserProfileCompactHeader extends StatelessWidget {
  const _UserProfileCompactHeader({required this.profile});

  final InfoUserProfile profile;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final colors = ThudoColors.of(context);
    final textTheme = theme.textTheme;
    final displayName = (profile.name?.trim().isNotEmpty ?? false)
        ? profile.name!.trim()
        : (profile.userId.trim().isNotEmpty ? profile.userId.trim() : '门户用户');
    final monogram = displayName.isNotEmpty
        ? String.fromCharCode(displayName.runes.first).toUpperCase()
        : '';
    final userId = profile.userId.trim();
    final showUserId = userId.isNotEmpty && userId != displayName;
    final unitName = profile.unitName?.trim() ?? '';
    final email = profile.email?.trim() ?? '';
    final secondaryMeta = <String>[
      if (unitName.isNotEmpty) unitName,
      if (email.isNotEmpty) email,
    ];

    return overview.ThudoSurface(
      key: const Key('info_workbench_user_profile_header'),
      tone: overview.ThudoSurfaceTone.subtle,
      leadingAccentColor: colors.primary,
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
      child: Row(
        children: [
          Container(
            width: 30,
            height: 30,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: colors.primary.withValues(alpha: isDark ? 0.24 : 0.12),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(
                color: colors.primary.withValues(alpha: isDark ? 0.40 : 0.24),
                width: 0.8,
              ),
            ),
            child: monogram.isNotEmpty
                ? Text(
                    monogram,
                    maxLines: 1,
                    overflow: TextOverflow.clip,
                    style: textTheme.labelLarge?.copyWith(
                      color: colors.primary,
                      fontWeight: FontWeight.w700,
                    ),
                  )
                : Icon(
                    Icons.badge_outlined,
                    size: 15,
                    color: colors.primary,
                  ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Wrap(
              spacing: 8,
              runSpacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  displayName,
                  style: textTheme.labelLarge?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: colors.ink,
                  ),
                ),
                if (profile.identityType?.trim().isNotEmpty ?? false)
                  ThudoStatusPill(
                    label: profile.identityType!.trim(),
                    tone: ThudoStatusTone.primary,
                    compact: true,
                  ),
                const ThudoStatusPill(
                  label: '个人基本信息',
                  tone: ThudoStatusTone.neutral,
                  compact: true,
                ),
                if (showUserId)
                  Text(
                    userId,
                    style: textTheme.bodySmall?.copyWith(
                      color: colors.ink,
                      fontWeight: FontWeight.w600,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                if (secondaryMeta.isNotEmpty)
                  Text(
                    secondaryMeta.join(' · '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: textTheme.bodySmall?.copyWith(
                      color: colors.muted,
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

class _FavoriteDepartmentsStrip extends StatelessWidget {
  const _FavoriteDepartmentsStrip({required this.departments});

  final List<InfoFavoriteDepartment> departments;

  @override
  Widget build(BuildContext context) {
    final colors = ThudoColors.of(context);
    final textTheme = Theme.of(context).textTheme;

    return ThudoSurface(
      key: const Key('info_workbench_favorite_departments_strip'),
      tone: ThudoSurfaceTone.subtle,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      child: Row(
        children: [
          Icon(Icons.apartment_rounded, size: 15, color: colors.primary),
          const SizedBox(width: 6),
          Text(
            '收藏部门',
            style: textTheme.labelMedium?.copyWith(
              fontWeight: FontWeight.w700,
              color: colors.ink,
            ),
          ),
          const SizedBox(width: 4),
          Text(
            '${departments.length}',
            style: textTheme.labelSmall?.copyWith(
              color: colors.muted,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (var i = 0; i < departments.length; i++) ...[
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 9,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: colors.surface,
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(color: colors.border),
                      ),
                      child: Text(
                        departments[i].name.isNotEmpty
                            ? departments[i].name
                            : departments[i].code,
                        style: textTheme.labelSmall?.copyWith(
                          color: colors.ink,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                    if (i != departments.length - 1) const SizedBox(width: 6),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _DoneTodosSection extends ConsumerWidget {
  const _DoneTodosSection({required this.page, required this.onPageChanged});

  final int page;
  final ValueChanged<int> onPageChanged;

  void _openDoneItem(BuildContext context, InfoWorkbenchDoneTodo item) {
    final url = _resolvePortalUrl(item.url);
    if (url == null) {
      showThudoToast(context, '该已办事项暂无可打开的链接');
      return;
    }
    _launchPortalWebView(
      context,
      title: item.title.isNotEmpty ? item.title : '已办事项',
      url: url,
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final doneAsync = ref.watch(infoWorkbenchTodosDoneProvider(page));
    final colors = ThudoColors.of(context);
    final textTheme = Theme.of(context).textTheme;

    return doneAsync.when(
      loading: () => const _StatusCard(
        icon: Icons.task_alt_rounded,
        title: '正在加载已办事项…',
        loading: true,
      ),
      error: (error, _) => _ErrorCard(
        message: infoPortalFailureMessage(error),
        onRetry: () => ref.invalidate(infoWorkbenchTodosDoneProvider(page)),
      ),
      data: (donePage) {
        if (donePage.items.isEmpty) {
          return const _StatusCard(
            icon: Icons.check_circle_outline_rounded,
            title: '暂无已办事项',
            subtitle: '近期已处理的业务待办记录将显示在这里。',
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ThudoSurface(
              padding: EdgeInsets.zero,
              child: Column(
                children: [
                  for (var i = 0; i < donePage.items.length; i++) ...[
                    InkWell(
                      onTap: () => _openDoneItem(context, donePage.items[i]),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 12,
                        ),
                        child: Row(
                          children: [
                            Icon(
                              Icons.check_circle_outline_rounded,
                              size: 16,
                              color: colors.muted,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    donePage.items[i].title.isNotEmpty
                                        ? donePage.items[i].title
                                        : '已办事项',
                                    style: textTheme.bodyMedium?.copyWith(
                                      color: colors.ink,
                                    ),
                                  ),
                                  if (donePage.items[i].createdAt
                                      .trim()
                                      .isNotEmpty) ...[
                                    const SizedBox(height: 2),
                                    Text(
                                      donePage.items[i].createdAt.trim(),
                                      style: textTheme.bodySmall?.copyWith(
                                        color: colors.muted,
                                      ),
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
                    ),
                    if (i != donePage.items.length - 1)
                      const Padding(
                        padding: EdgeInsets.symmetric(horizontal: 16),
                        child: ThudoDivider(),
                      ),
                  ],
                ],
              ),
            ),
            if (donePage.totalPages > 1) ...[
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: ThudoButton(
                      variant: FButtonVariant.outline,
                      size: FButtonSizeVariant.xs,
                      mainAxisSize: MainAxisSize.max,
                      onPress: donePage.page > 1
                          ? () => onPageChanged(donePage.page - 1)
                          : null,
                      child: const Text('上一页'),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    child: Text(
                      '第 ${donePage.page} / ${donePage.totalPages} 页（共 ${donePage.totalRows} 项）',
                      style: textTheme.bodySmall?.copyWith(color: colors.muted),
                    ),
                  ),
                  Expanded(
                    child: ThudoButton(
                      variant: FButtonVariant.outline,
                      size: FButtonSizeVariant.xs,
                      mainAxisSize: MainAxisSize.max,
                      onPress: donePage.page < donePage.totalPages
                          ? () => onPageChanged(donePage.page + 1)
                          : null,
                      child: const Text('下一页'),
                    ),
                  ),
                ],
              ),
            ],
          ],
        );
      },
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
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 11),
      border: BorderSide(
        color: colors.primary.withValues(alpha: 0.25),
        width: 1,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Container(
                padding: const EdgeInsets.all(7),
                decoration: BoxDecoration(
                  color: colors.primarySoft,
                  borderRadius: BorderRadius.circular(9),
                ),
                child: Icon(
                  Icons.calendar_month_rounded,
                  color: colors.primary,
                  size: 18,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      calendar.termName.isNotEmpty
                          ? calendar.termName
                          : '官方校历',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: colors.ink,
                      ),
                    ),
                    if (dateText.isNotEmpty ||
                        calendar.termStartDate.trim().isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Wrap(
                        spacing: 10,
                        runSpacing: 2,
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
                              text: '开学 ${calendar.termStartDate.trim()}',
                            ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
              if (calendar.weekLabel.trim().isNotEmpty) ...[
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 9,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: colors.primarySoft,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    calendar.weekLabel.trim(),
                    style: textTheme.labelSmall?.copyWith(
                      color: colors.primary,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 9),
          Wrap(
            spacing: 8,
            runSpacing: 6,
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

class _TodoGroupCard extends ConsumerWidget {
  const _TodoGroupCard({required this.group});

  final InfoWorkbenchTodoGroup group;

  bool get _hasGroupLink => group.yyfwId.trim().isNotEmpty;

  void _openGroup(BuildContext context, WidgetRef ref) {
    if (!_hasGroupLink) {
      showThudoToast(context, '该待办分组暂无可打开的链接');
      return;
    }
    _launchResolvedAppWebView(
      context,
      ref,
      title: group.appName.isNotEmpty ? group.appName : '系统待办',
      yyfwId: group.yyfwId,
      subtitle: group.department.isNotEmpty ? group.department : null,
    );
  }

  void _openItem(
    BuildContext context,
    WidgetRef ref,
    InfoWorkbenchTodoItem item,
  ) {
    final itemUrl = _resolvePortalUrl(item.url);
    if (itemUrl != null) {
      _launchPortalWebView(
        context,
        title: item.title.isNotEmpty ? item.title : group.appName,
        url: itemUrl,
        subtitle: group.appName.isNotEmpty ? group.appName : null,
      );
      return;
    }
    if (_hasGroupLink) {
      _launchResolvedAppWebView(
        context,
        ref,
        title: item.title.isNotEmpty ? item.title : group.appName,
        yyfwId: group.yyfwId,
        subtitle: group.appName.isNotEmpty ? group.appName : null,
      );
      return;
    }
    showThudoToast(context, '该待办项暂无可打开的链接');
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = ThudoColors.of(context);
    final textTheme = Theme.of(context).textTheme;
    final hasGroupLink = _hasGroupLink;

    return ThudoSurface(
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InkWell(
            onTap: hasGroupLink ? () => _openGroup(context, ref) : null,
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
                onTap: () => _openItem(context, ref, group.items[i]),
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
    final tokens = ThudoThemeExtension.of(context);
    final textTheme = Theme.of(context).textTheme;
    final resolvedUrl = _resolvePortalUrl(deadline.url);
    final days = deadline.daysRemaining;
    final urgencyColor = days <= 3
        ? tokens.danger
        : days <= 10
        ? tokens.warning
        : colors.primary;
    final urgencyFill = days <= 0
        ? 1.0
        : (1.0 - (days / 30.0).clamp(0.0, 0.90)).clamp(0.10, 1.0);

    final bigNumber = days < 0
        ? '${days.abs()}'
        : days == 0
        ? '0'
        : '$days';
    final unitText = days < 0
        ? '天前'
        : days == 0
        ? '今天截止'
        : '天后';

    final dateHint = [
      if (deadline.datePrefix.trim().isNotEmpty) deadline.datePrefix.trim(),
      if (deadline.dateSuffix.trim().isNotEmpty) deadline.dateSuffix.trim(),
    ].join(' ');

    return ThudoSurface(
      padding: EdgeInsets.zero,
      onTap: resolvedUrl == null
          ? null
          : () => _launchPortalWebView(
              context,
              title: deadline.title.isNotEmpty ? deadline.title : '倒计时详情',
              url: resolvedUrl,
            ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(15, 14, 15, 12),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Container(
                  width: 60,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: urgencyColor.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: urgencyColor.withValues(alpha: 0.28),
                      width: 0.9,
                    ),
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        bigNumber,
                        maxLines: 1,
                        style: textTheme.headlineSmall?.copyWith(
                          color: urgencyColor,
                          fontWeight: FontWeight.w800,
                          height: 1.05,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        unitText,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: textTheme.labelSmall?.copyWith(
                          color: urgencyColor,
                          fontSize: 10,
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
                          fontWeight: FontWeight.w700,
                          color: colors.ink,
                        ),
                      ),
                      if (deadline.contentText.trim().isNotEmpty) ...[
                        const SizedBox(height: 3),
                        Text(
                          deadline.contentText.trim(),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: textTheme.bodySmall?.copyWith(
                            color: colors.muted,
                          ),
                        ),
                      ],
                      if (dateHint.isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Text(
                          dateHint,
                          style: textTheme.labelSmall?.copyWith(
                            color: colors.faint,
                          ),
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
          ),
          SizedBox(
            height: 4,
            child: Stack(
              fit: StackFit.expand,
              children: [
                ColoredBox(color: urgencyColor.withValues(alpha: 0.14)),
                FractionallySizedBox(
                  alignment: Alignment.centerLeft,
                  widthFactor: urgencyFill,
                  child: ColoredBox(color: urgencyColor),
                ),
              ],
            ),
          ),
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
      builder: (dialogContext) {
        final viewport = MediaQuery.sizeOf(dialogContext);
        final dialogWidth = (viewport.width * 0.88).clamp(320.0, 760.0);
        final dialogHeight = (viewport.height * 0.78).clamp(360.0, 740.0);
        return ThudoDialog(
          constraints: BoxConstraints(
            maxWidth: dialogWidth + 48,
            maxHeight: dialogHeight + 64,
          ),
          body: SizedBox(
            width: dialogWidth,
            height: dialogHeight,
            child: _MessageDetailSheet(
              message: message,
              isCurrentlyUnreadView: !_readOnly,
            ),
          ),
        );
      },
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
          constraints: const BoxConstraints(maxWidth: 1440),
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(20, 18, 20, 32),
            children: [
              Row(
                children: [
                  Expanded(
                    child: ThudoEqualRow(
                      spacing: 8,
                      runSpacing: 8,
                      minItemWidth: 96,
                      maxColumns: 2,
                      children: [
                        ThudoFilterPill(
                          label: '未读',
                          icon: Icons.mark_email_unread_outlined,
                          selected: !_readOnly,
                          expand: true,
                          onPressed: () {
                            if (_readOnly) {
                              setState(() => _readOnly = false);
                            }
                          },
                        ),
                        ThudoFilterPill(
                          label: '已读',
                          icon: Icons.mark_email_read_outlined,
                          selected: _readOnly,
                          expand: true,
                          onPressed: () {
                            if (!_readOnly) {
                              setState(() => _readOnly = true);
                            }
                          },
                        ),
                      ],
                    ),
                  ),
                  if (messagesAsync.value != null) ...[
                    const SizedBox(width: 12),
                    Text(
                      '共 ${messagesAsync.value!.totalRows} 条',
                      style: textTheme.bodySmall?.copyWith(color: colors.muted),
                    ),
                  ],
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

  String get _departmentInitial {
    final source = message.source.trim();
    if (source.isNotEmpty) {
      return String.fromCharCode(source.runes.first);
    }
    final title = message.title.trim();
    if (title.isNotEmpty) {
      return String.fromCharCode(title.runes.first);
    }
    return '信';
  }

  Color _departmentColor(BuildContext context, OverviewColors colors) {
    final tokens = ThudoThemeExtension.of(context);
    final seed = message.source.trim().isNotEmpty
        ? message.source.trim()
        : message.title.trim();
    final palette = <Color>[
      colors.primary,
      colors.violet,
      tokens.info,
      tokens.success,
      colors.amber,
    ];
    final hash = seed.runes.fold<int>(0, (acc, r) => acc * 31 + r);
    return palette[hash.abs() % palette.length];
  }

  @override
  Widget build(BuildContext context) {
    final colors = ThudoColors.of(context);
    final textTheme = Theme.of(context).textTheme;
    final avatarColor = _departmentColor(context, colors);

    return overview.ThudoSurface(
      padding: const EdgeInsets.all(15),
      radius: 16,
      leadingAccentColor: showUnreadDot ? colors.primary : null,
      leadingAccentWidth: 3,
      onTap: onTap,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: avatarColor.withValues(alpha: showUnreadDot ? 0.16 : 0.10),
              shape: BoxShape.circle,
              border: Border.all(
                color: avatarColor.withValues(alpha: showUnreadDot ? 0.32 : 0.18),
                width: 0.9,
              ),
            ),
            alignment: Alignment.center,
            child: Text(
              _departmentInitial,
              style: textTheme.titleSmall?.copyWith(
                color: showUnreadDot
                    ? avatarColor
                    : avatarColor.withValues(alpha: 0.78),
                fontWeight: FontWeight.w700,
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
                    color: showUnreadDot
                        ? colors.ink
                        : colors.ink.withValues(alpha: 0.80),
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
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: SelectionArea(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        for (final paragraph in _splitReadableParagraphs(
                          _bodyText(_detail!),
                        ))
                          Padding(
                            padding: const EdgeInsets.only(bottom: 10),
                            child: Text(
                              paragraph,
                              style: textTheme.bodyMedium?.copyWith(
                                color: colors.ink,
                                height: 1.68,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
        ),
        const SizedBox(height: 12),
        const ThudoDivider(),
        const SizedBox(height: 12),
        ThudoEqualRow(
          spacing: 8,
          runSpacing: 8,
          minItemWidth: 120,
          maxColumns: 2,
          children: [
            if (!_markedRead)
              ThudoButton(
                variant: FButtonVariant.primary,
                size: FButtonSizeVariant.sm,
                mainAxisSize: MainAxisSize.max,
                onPress: _markingRead ? null : _markAsRead,
                prefix: _markingRead
                    ? const ThudoActivityIndicator(size: 14)
                    : const Icon(Icons.done_all_rounded, size: 16),
                child: Text(_markingRead ? '处理中…' : '标为已读'),
              )
            else
              Center(child: _CountBadge(label: '已读', highlighted: false)),
            ThudoButton(
              variant: FButtonVariant.ghost,
              size: FButtonSizeVariant.sm,
              mainAxisSize: MainAxisSize.max,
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

class _WorkbenchAppsTab extends ConsumerStatefulWidget {
  const _WorkbenchAppsTab();

  @override
  ConsumerState<_WorkbenchAppsTab> createState() => _WorkbenchAppsTabState();
}

class _WorkbenchAppsTabState extends ConsumerState<_WorkbenchAppsTab> {
  List<InfoWorkbenchApp>? _localFavorites;
  bool _savingFavoriteSort = false;

  Future<void> _onRefresh() async {
    setState(() => _localFavorites = null);
    ref.invalidate(infoWorkbenchAppsProvider);
    ref.invalidate(infoCommonServicesListProvider);
    try {
      await ref.read(infoWorkbenchAppsProvider.future);
    } catch (_) {
      // Error state is rendered via the watched AsyncValue.
    }
  }

  void _openApp(InfoWorkbenchApp app) {
    _launchResolvedAppWebView(
      context,
      ref,
      title: app.name.isNotEmpty ? app.name : '门户应用',
      yyfwId: app.yyfwId,
      fallbackUrl: app.url,
      subtitle: app.department.isNotEmpty ? app.department : null,
    );
  }

  Future<void> _moveFavorite(
    List<InfoWorkbenchApp> currentFavorites,
    int index,
    int delta,
  ) async {
    if (_savingFavoriteSort) return;
    final targetIndex = index + delta;
    if (targetIndex < 0 || targetIndex >= currentFavorites.length) return;

    final reordered = List<InfoWorkbenchApp>.from(currentFavorites);
    final moved = reordered.removeAt(index);
    reordered.insert(targetIndex, moved);

    setState(() {
      _localFavorites = reordered;
      _savingFavoriteSort = true;
    });

    try {
      final scids = reordered
          .map(
            (app) => app.favoriteId.trim().isNotEmpty
                ? app.favoriteId.trim()
                : app.yyfwId.trim(),
          )
          .where((id) => id.isNotEmpty)
          .toList(growable: false);
      final gateway = await ref.read(thuKitInfoPortalProvider.future);
      await gateway.updateWorkbenchFavoriteSort(scids);
      if (!mounted) return;
      ref.invalidate(infoWorkbenchAppsProvider);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('已更新收藏应用排序')),
      );
    } catch (error) {
      if (!mounted) return;
      setState(() => _localFavorites = null);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(infoPortalFailureMessage(error))),
      );
    } finally {
      if (mounted) {
        setState(() => _savingFavoriteSort = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final appsAsync = ref.watch(infoWorkbenchAppsProvider);

    return RefreshIndicator(
      onRefresh: _onRefresh,
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1440),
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
              final commonServices =
                  ref.watch(infoCommonServicesListProvider).value ??
                  const <InfoWorkbenchApp>[];
              final favoriteApps = _localFavorites ?? apps.favorite;
              if (apps.frequent.isEmpty &&
                  favoriteApps.isEmpty &&
                  commonServices.isEmpty) {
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
                      onTapApp: _openApp,
                    ),
                  const SizedBox(height: 22),
                  _SectionHeaderRow(
                    icon: Icons.star_outline_rounded,
                    title: '我的收藏',
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (_savingFavoriteSort) ...[
                          const ThudoActivityIndicator(size: 14),
                          const SizedBox(width: 6),
                          const ThudoStatusPill(
                            label: '保存排序中…',
                            tone: ThudoStatusTone.warning,
                            compact: true,
                          ),
                          const SizedBox(width: 8),
                        ] else if (favoriteApps.length > 1) ...[
                          const ThudoStatusPill(
                            icon: Icons.swap_vert_rounded,
                            label: '支持排序',
                            tone: ThudoStatusTone.neutral,
                            compact: true,
                          ),
                          const SizedBox(width: 8),
                        ],
                        _CountBadge(
                          label: '${favoriteApps.length}',
                          highlighted: favoriteApps.isNotEmpty,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),
                  if (favoriteApps.isEmpty)
                    const _StatusCard(
                      icon: Icons.star_border_rounded,
                      title: '暂无收藏应用',
                    )
                  else
                    _AppGrid(
                      apps: favoriteApps,
                      isFavoriteSection: true,
                      onTapApp: _openApp,
                      reorderEnabled: favoriteApps.length > 1,
                      savingSort: _savingFavoriteSort,
                      onMoveUp: (index) =>
                          _moveFavorite(favoriteApps, index, -1),
                      onMoveDown: (index) =>
                          _moveFavorite(favoriteApps, index, 1),
                    ),
                  if (commonServices.isNotEmpty) ...[
                    const SizedBox(height: 22),
                    _SectionHeaderRow(
                      key: const Key('info_workbench_common_services_section'),
                      icon: Icons.miscellaneous_services_rounded,
                      title: '常用服务',
                      trailing: _CountBadge(
                        label: '${commonServices.length}',
                        highlighted: true,
                      ),
                    ),
                    const SizedBox(height: 10),
                    _AppGrid(
                      apps: commonServices,
                      isFavoriteSection: false,
                      onTapApp: _openApp,
                    ),
                  ],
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
    this.reorderEnabled = false,
    this.savingSort = false,
    this.onMoveUp,
    this.onMoveDown,
  });

  final List<InfoWorkbenchApp> apps;
  final bool isFavoriteSection;
  final ValueChanged<InfoWorkbenchApp> onTapApp;
  final bool reorderEnabled;
  final bool savingSort;
  final ValueChanged<int>? onMoveUp;
  final ValueChanged<int>? onMoveDown;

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
            for (var i = 0; i < apps.length; i++)
              SizedBox(
                width: itemWidth,
                child: _AppTileCard(
                  app: apps[i],
                  isFavorite: isFavoriteSection,
                  onTap: () => onTapApp(apps[i]),
                  showReorderControls: reorderEnabled,
                  onMoveUp: reorderEnabled && !savingSort && i > 0
                      ? () => onMoveUp?.call(i)
                      : null,
                  onMoveDown:
                      reorderEnabled && !savingSort && i < apps.length - 1
                      ? () => onMoveDown?.call(i)
                      : null,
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
    this.showReorderControls = false,
    this.onMoveUp,
    this.onMoveDown,
  });

  final InfoWorkbenchApp app;
  final bool isFavorite;
  final VoidCallback onTap;
  final bool showReorderControls;
  final VoidCallback? onMoveUp;
  final VoidCallback? onMoveDown;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final colors = ThudoColors.of(context);
    final textTheme = theme.textTheme;
    final appName = app.name.trim().isNotEmpty ? app.name.trim() : '未命名应用';
    final monogram = appName.isNotEmpty
        ? String.fromCharCode(appName.runes.first).toUpperCase()
        : '';
    final accentColor = isFavorite ? colors.amber : colors.primary;
    final department = app.department.trim();
    final category = app.category.trim();

    return overview.ThudoSurface(
      leadingAccentColor: accentColor,
      padding: const EdgeInsets.fromLTRB(14, 12, 10, 12),
      onTap: onTap,
      child: Row(
        children: [
          Container(
            width: 38,
            height: 38,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: accentColor.withValues(alpha: isDark ? 0.24 : 0.12),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: accentColor.withValues(alpha: isDark ? 0.40 : 0.24),
                width: 0.85,
              ),
            ),
            child: monogram.isNotEmpty
                ? Text(
                    monogram,
                    maxLines: 1,
                    overflow: TextOverflow.clip,
                    style: textTheme.titleSmall?.copyWith(
                      color: accentColor,
                      fontWeight: FontWeight.w700,
                    ),
                  )
                : Icon(
                    isFavorite ? Icons.star_rounded : Icons.apps_rounded,
                    size: 19,
                    color: accentColor,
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
                        appName,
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
                if (category.isNotEmpty || department.isNotEmpty) ...[
                  const SizedBox(height: 5),
                  Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      if (category.isNotEmpty)
                        ThudoStatusPill(
                          label: category,
                          tone: isFavorite
                              ? ThudoStatusTone.warning
                              : ThudoStatusTone.primary,
                          compact: true,
                        ),
                      if (department.isNotEmpty)
                        Text(
                          department,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: textTheme.bodySmall?.copyWith(
                            color: colors.muted,
                          ),
                        ),
                    ],
                  ),
                ],
              ],
            ),
          ),
          if (showReorderControls) ...[
            const SizedBox(width: 4),
            ThudoIconButton(
              key: Key(
                'info_workbench_fav_up_'
                '${app.favoriteId.trim().isNotEmpty ? app.favoriteId.trim() : app.yyfwId.trim()}',
              ),
              tooltip: '上移',
              onPressed: onMoveUp,
              icon: Icon(
                Icons.arrow_upward_rounded,
                size: 15,
                color: onMoveUp != null ? colors.ink : colors.muted,
              ),
            ),
            ThudoIconButton(
              key: Key(
                'info_workbench_fav_down_'
                '${app.favoriteId.trim().isNotEmpty ? app.favoriteId.trim() : app.yyfwId.trim()}',
              ),
              tooltip: '下移',
              onPressed: onMoveDown,
              icon: Icon(
                Icons.arrow_downward_rounded,
                size: 15,
                color: onMoveDown != null ? colors.ink : colors.muted,
              ),
            ),
          ] else ...[
            const SizedBox(width: 6),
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

// ---------------------------------------------------------------------------
// Shared UI helpers
// ---------------------------------------------------------------------------

class _SectionHeaderRow extends StatelessWidget {
  const _SectionHeaderRow({super.key,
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

List<String> _splitReadableParagraphs(String raw) {
  final normalized = raw.replaceAll('\r\n', '\n').replaceAll('\r', '\n').trim();
  if (normalized.isEmpty) return const <String>[''];
  final parts = normalized
      .split(RegExp(r'\n\s*\n|\n'))
      .map((p) => p.trim())
      .where((p) => p.isNotEmpty)
      .toList(growable: false);
  return parts.isEmpty ? <String>[normalized] : parts;
}


class _PortalPreferencesDialog extends ConsumerStatefulWidget {
  const _PortalPreferencesDialog();

  @override
  ConsumerState<_PortalPreferencesDialog> createState() =>
      _PortalPreferencesDialogState();
}

class _PortalPreferencesDialogState
    extends ConsumerState<_PortalPreferencesDialog> {
  final TextEditingController _prefKeyController = TextEditingController();
  final TextEditingController _prefValueController = TextEditingController();
  String _selectedLang = 'zh';
  bool _savingLang = false;
  bool _savingPref = false;

  @override
  void dispose() {
    _prefKeyController.dispose();
    _prefValueController.dispose();
    super.dispose();
  }

  Future<void> _saveLanguage(String lang) async {
    if (_savingLang) return;
    setState(() {
      _selectedLang = lang;
      _savingLang = true;
    });
    try {
      final gateway = await ref.read(thuKitInfoPortalProvider.future);
      await gateway.setPortalLanguage(lang);
      if (!mounted) return;
      showThudoToast(context, lang == 'en' ? '已切换门户语言为 English' : '已切换门户语言为中文');
    } on Object catch (error) {
      if (!mounted) return;
      showThudoToast(context, infoPortalFailureMessage(error), isError: true);
    } finally {
      if (mounted) {
        setState(() => _savingLang = false);
      }
    }
  }

  Future<void> _savePreference() async {
    final key = _prefKeyController.text.trim();
    final value = _prefValueController.text.trim();
    if (key.isEmpty || value.isEmpty || _savingPref) {
      if (key.isEmpty || value.isEmpty) {
        showThudoToast(context, '请填写偏好项键名与值', isError: true);
      }
      return;
    }
    setState(() => _savingPref = true);
    try {
      final gateway = await ref.read(thuKitInfoPortalProvider.future);
      await gateway.setProfilePreference(key: key, value: value);
      if (!mounted) return;
      showThudoToast(context, '已保存门户偏好：$key');
    } on Object catch (error) {
      if (!mounted) return;
      showThudoToast(context, infoPortalFailureMessage(error), isError: true);
    } finally {
      if (mounted) {
        setState(() => _savingPref = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = ThudoColors.of(context);
    return Column(
      key: const Key('info_workbench_preferences_dialog'),
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Icon(Icons.tune_rounded, size: 20, color: colors.primary),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                '门户偏好设置',
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: colors.ink,
                ),
              ),
            ),
            ThudoIconButton(
              tooltip: '关闭',
              onPressed: () => Navigator.of(context).pop(),
              icon: const Icon(Icons.close_rounded),
            ),
          ],
        ),
        const SizedBox(height: 12),
        const ThudoDivider(),
        const SizedBox(height: 14),
        Text(
          '门户界面语言',
          style: Theme.of(context).textTheme.titleSmall?.copyWith(
            fontWeight: FontWeight.w600,
            color: colors.ink,
          ),
        ),
        const SizedBox(height: 8),
        ThudoEqualRow(
          spacing: 8,
          runSpacing: 8,
          minItemWidth: 100,
          maxColumns: 2,
          children: [
            ThudoFilterPill(
              key: const Key('info_workbench_lang_zh_pill'),
              label: '中文 (zh)',
              selected: _selectedLang == 'zh',
              expand: true,
              onPressed: _savingLang
                  ? () {}
                  : () => unawaited(_saveLanguage('zh')),
            ),
            ThudoFilterPill(
              key: const Key('info_workbench_lang_en_pill'),
              label: 'English (en)',
              selected: _selectedLang == 'en',
              expand: true,
              onPressed: _savingLang
                  ? () {}
                  : () => unawaited(_saveLanguage('en')),
            ),
          ],
        ),
        const SizedBox(height: 16),
        Text(
          '个人偏好配置',
          style: Theme.of(context).textTheme.titleSmall?.copyWith(
            fontWeight: FontWeight.w600,
            color: colors.ink,
          ),
        ),
        const SizedBox(height: 8),
        ThudoTextField(
          key: const Key('info_workbench_pref_key_field'),
          controller: _prefKeyController,
          hint: '偏好键名（如 theme / layout）',
        ),
        const SizedBox(height: 8),
        ThudoTextField(
          key: const Key('info_workbench_pref_value_field'),
          controller: _prefValueController,
          hint: '偏好值（如 compact / default）',
        ),
        const SizedBox(height: 12),
        ThudoEqualRow(
          children: [
            ThudoButton(
              key: const Key('info_workbench_save_pref_button'),
              variant: FButtonVariant.primary,
              size: FButtonSizeVariant.sm,
              mainAxisSize: MainAxisSize.max,
              onPress: _savingPref ? null : _savePreference,
              child: Text(_savingPref ? '保存中…' : '保存偏好'),
            ),
          ],
        ),
      ],
    );
  }
}
