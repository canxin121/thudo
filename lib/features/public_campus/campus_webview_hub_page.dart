import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:thukit/public_campus.dart';
import 'package:thukit/webview.dart';

import '../../core/core.dart' hide ThudoColors;
import '../../state/thukit_client_provider.dart';
import '../overview/overview_theme.dart';
import '../overview/widgets/overview_components.dart' as overview;

/// Callback for opening a WebView destination or 93001 portal link.
typedef CampusWebViewUrlOpener =
    Future<void> Function(
      BuildContext context, {
      required String title,
      required String url,
      String? subtitle,
    });

/// High-Risk Campus WebView Direct Hub & 93001 Logistics Public Notices page
/// (高危业务 WebView 直达中心 + 93001 后勤公告).
class CampusWebViewHubPage extends ConsumerStatefulWidget {
  const CampusWebViewHubPage({
    super.key,
    this.webviewEntriesLoader,
    this.logisticsNoticesLoader,
    this.logisticsPortalUrlsLoader,
    this.onOpenUrl,
  });

  /// Loads all 78 canonical high-risk & approval WebView-only campus entries.
  /// Defaults to [CampusWebViewCatalog.entries].
  final Future<List<CampusWebViewEntry>> Function()? webviewEntriesLoader;

  /// Loads live public 93001 logistics notices.
  /// Defaults to `PublicCampusClient.logisticsPortalNotices`.
  final Future<List<LogisticsNotice>> Function()? logisticsNoticesLoader;

  /// Loads public 93001 logistics portal quick links.
  /// Defaults to `PublicCampusClient.logisticsPortalUrls`.
  final Future<List<LogisticsPortalLink>> Function()? logisticsPortalUrlsLoader;

  /// Optional URL opener override for tests.
  final CampusWebViewUrlOpener? onOpenUrl;

  @override
  ConsumerState<CampusWebViewHubPage> createState() =>
      _CampusWebViewHubPageState();
}

class _CampusWebViewHubPageState extends ConsumerState<CampusWebViewHubPage> {
  List<CampusWebViewEntry> _entries = const [];
  bool _loadingEntries = true;
  Object? _entriesError;
  String? _selectedGroup;
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';

  List<LogisticsNotice> _notices = const [];
  bool _loadingNotices = true;
  Object? _noticesError;

  List<LogisticsPortalLink> _portalLinks = const [];
  bool _loadingPortalLinks = true;
  Object? _portalLinksError;

  @override
  void initState() {
    super.initState();
    unawaited(_loadAll());
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadAll() async {
    await Future.wait<void>([
      _loadWebViewEntries(),
      _loadLogisticsNotices(),
      _loadLogisticsPortalLinks(),
    ]);
  }

  Future<void> _loadWebViewEntries() async {
    if (mounted) {
      setState(() {
        _loadingEntries = true;
        _entriesError = null;
      });
    }
    try {
      final loader =
          widget.webviewEntriesLoader ?? CampusWebViewCatalog.entries;
      final entries = await loader();
      if (!mounted) return;
      setState(() {
        _entries = entries;
        _loadingEntries = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _entriesError = error;
        _loadingEntries = false;
      });
    }
  }

  Future<void> _loadLogisticsNotices() async {
    if (mounted) {
      setState(() {
        _loadingNotices = true;
        _noticesError = null;
      });
    }
    try {
      final loader =
          widget.logisticsNoticesLoader ??
          () async {
            final client = await ref.read(thuKitClientProvider.future);
            return client.publicCampus.logisticsPortalNotices();
          };
      final notices = await loader();
      if (!mounted) return;
      setState(() {
        _notices = notices;
        _loadingNotices = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _noticesError = error;
        _loadingNotices = false;
      });
    }
  }

  Future<void> _loadLogisticsPortalLinks() async {
    if (mounted) {
      setState(() {
        _loadingPortalLinks = true;
        _portalLinksError = null;
      });
    }
    try {
      final loader =
          widget.logisticsPortalUrlsLoader ??
          () async {
            final client = await ref.read(thuKitClientProvider.future);
            return client.publicCampus.logisticsPortalUrls();
          };
      final links = await loader();
      if (!mounted) return;
      setState(() {
        _portalLinks = links;
        _loadingPortalLinks = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _portalLinksError = error;
        _loadingPortalLinks = false;
      });
    }
  }

  Future<void> _openUrl({
    required String title,
    required String url,
    String? subtitle,
  }) async {
    final trimmed = url.trim();
    if (trimmed.isEmpty) {
      showThudoToast(context, '该入口暂无有效链接');
      return;
    }
    final opener = widget.onOpenUrl;
    if (opener != null) {
      await opener(context, title: title, url: trimmed, subtitle: subtitle);
      return;
    }
    await openAuthenticatedWebView(
      context,
      title: title,
      url: trimmed,
      subtitle: subtitle,
    );
  }

  Future<void> _showNoticeDetail(LogisticsNotice notice) async {
    final colors = ThudoColors.of(context);
    final theme = Theme.of(context);
    final screenSize = MediaQuery.sizeOf(context);
    final dialogMaxWidth = (screenSize.width - 32).clamp(280.0, 560.0);
    final dialogMinWidth = (screenSize.width - 32).clamp(260.0, 320.0);
    final bodyMaxHeight = (screenSize.height * 0.60).clamp(220.0, 480.0);

    await showThudoDialog<void>(
      context: context,
      builder: (dialogContext) => ThudoDialog(
        title: Text(notice.title),
        subtitle: _buildNoticeMeta(notice).isEmpty
            ? null
            : Text(_buildNoticeMeta(notice)),
        constraints: BoxConstraints(
          minWidth: dialogMinWidth,
          maxWidth: dialogMaxWidth,
        ),
        body: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: bodyMaxHeight),
          child: SingleChildScrollView(
            child: Text(
              (notice.content == null || notice.content!.trim().isEmpty)
                  ? '该公告暂无正文内容。'
                  : notice.content!.trim(),
              style: theme.textTheme.bodyMedium?.copyWith(
                color: colors.ink,
                height: 1.55,
              ),
            ),
          ),
        ),
        actions: [
          ThudoButton(
            variant: FButtonVariant.ghost,
            size: FButtonSizeVariant.sm,
            onPress: () => Navigator.of(dialogContext).pop(),
            child: const Text('关闭'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = ThudoColors.of(context);
    final theme = Theme.of(context);
    final normalizedQuery = _searchQuery.trim().toLowerCase();
    final filteredEntries = normalizedQuery.isEmpty
        ? _entries
        : _entries
              .where((entry) => _matchesSearchQuery(entry, normalizedQuery))
              .toList(growable: false);
    final allGrouped = _groupEntries(_entries);
    final groupLabels = allGrouped.keys.toList(growable: false);
    final grouped = _groupEntries(filteredEntries);
    final effectiveSelectedGroup =
        _selectedGroup != null && allGrouped.containsKey(_selectedGroup)
        ? _selectedGroup
        : null;
    final visibleGroups = effectiveSelectedGroup == null
        ? grouped.entries
        : grouped.entries.where(
            (entry) => entry.key == effectiveSelectedGroup,
          );

    return ThudoPageScaffold(
      title: const Text('高危业务直达与后勤公告'),
      actions: [
        ThudoIconButton(
          tooltip: '刷新',
          onPressed: () => unawaited(_loadAll()),
          icon: const Icon(Icons.refresh_rounded),
        ),
      ],
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1440),
          child: RefreshIndicator(
            onRefresh: _loadAll,
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 24),
              children: [
                ThudoFixedProgressSlot(
                  active:
                      (_loadingEntries && _entries.isNotEmpty) ||
                      (_loadingNotices && _notices.isNotEmpty) ||
                      (_loadingPortalLinks && _portalLinks.isNotEmpty),
                ),
                const SizedBox(height: 4),
                const ThudoAlertBanner(
                icon: Icon(Icons.verified_user_rounded, size: 17),
                title: Text('WebView 安全跳转保护'),
                subtitle: Text(
                  '涉及资金充值、医疗挂号报销、后勤下单及账号改密的高危业务仅通过官方页面安全承载，避免本地代发敏感提交。',
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      '高危业务 WebView 直达中心',
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: colors.ink,
                      ),
                    ),
                  ),
                  if (!_loadingEntries && _entriesError == null)
                    Text(
                      normalizedQuery.isEmpty
                          ? '共 ${_entries.length} 项官方入口'
                          : '匹配 ${filteredEntries.length} / ${_entries.length} 项官方入口',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colors.muted,
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 8),
              LayoutBuilder(
                builder: (context, constraints) {
                  final isWide = constraints.maxWidth >= 720;
                  final searchField = TextField(
                    key: const Key('webview_hub_search_field'),
                    controller: _searchController,
                    onChanged: (value) => setState(() => _searchQuery = value),
                    decoration: InputDecoration(
                      hintText: '搜索高危与审批服务（名称、分类、域名或标识）',
                      prefixIcon: const Icon(Icons.search_rounded, size: 18),
                      suffixIcon: _searchQuery.isEmpty
                          ? null
                          : IconButton(
                              key: const Key('webview_hub_search_clear'),
                              tooltip: '清空搜索',
                              icon: const Icon(Icons.close_rounded, size: 18),
                              onPressed: () {
                                _searchController.clear();
                                setState(() => _searchQuery = '');
                              },
                            ),
                      isDense: true,
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 10,
                      ),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                  );
                  if (!isWide) {
                    return searchField;
                  }
                  return Align(
                    alignment: Alignment.centerLeft,
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 420),
                      child: searchField,
                    ),
                  );
                },
              ),
              const SizedBox(height: 8),
              if (groupLabels.length > 1) ...[
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    ThudoFilterPill(
                      label: '全部 (${filteredEntries.length})',
                      selected: effectiveSelectedGroup == null,
                      expand: false,
                      onPressed: () => setState(() => _selectedGroup = null),
                    ),
                    for (final label in groupLabels)
                      ThudoFilterPill(
                        label: '$label (${grouped[label]?.length ?? 0})',
                        selected: effectiveSelectedGroup == label,
                        expand: false,
                        onPressed: () => setState(() {
                          _selectedGroup = effectiveSelectedGroup == label
                              ? null
                              : label;
                        }),
                      ),
                  ],
                ),
                const SizedBox(height: 10),
              ],
              if (_loadingEntries && _entries.isEmpty)
                const ThudoListSkeleton(itemCount: 4, dense: true)
              else if (_entriesError != null && _entries.isEmpty)
                _HubErrorCard(
                  message: '无法加载高危业务目录：$_entriesError',
                  onRetry: () => unawaited(_loadWebViewEntries()),
                )
              else if (_entries.isEmpty)
                const _HubStatusCard(
                  icon: Icons.inbox_rounded,
                  title: '暂无可用的 WebView 入口',
                )
              else if (visibleGroups.isEmpty)
                _HubStatusCard(
                  icon: Icons.search_off_rounded,
                  title: '未找到匹配的官方入口',
                  subtitle: '尝试更换关键词或清除分类筛选条件。',
                )
              else
                for (final group in visibleGroups) ...[
                  Padding(
                    padding: const EdgeInsets.only(top: 4, bottom: 6),
                    child: Row(
                      children: [
                        Container(
                          width: 3,
                          height: 13,
                          decoration: BoxDecoration(
                            color: colors.primary,
                            borderRadius: BorderRadius.circular(2),
                          ),
                        ),
                        const SizedBox(width: 7),
                        Text(
                          group.key,
                          style: theme.textTheme.labelLarge?.copyWith(
                            fontWeight: FontWeight.w700,
                            color: colors.ink,
                          ),
                        ),
                        const SizedBox(width: 6),
                        Text(
                          '${group.value.length}',
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: colors.muted,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ],
                    ),
                  ),
                  LayoutBuilder(
                    builder: (context, constraints) {
                      const gap = 8.0;
                      final columns = constraints.maxWidth >= 920
                          ? 3
                          : constraints.maxWidth >= 560
                          ? 2
                          : 1;
                      final itemWidth =
                          (constraints.maxWidth - gap * (columns - 1)) /
                          columns;
                      return Wrap(
                        spacing: gap,
                        runSpacing: gap,
                        children: [
                          for (final entry in group.value)
                            SizedBox(
                              width: itemWidth,
                              child: _HighRiskWebViewCard(
                                entry: entry,
                                onOpen: () => unawaited(
                                  _openUrl(
                                    title: entry.displayName,
                                    url: entry.url,
                                    subtitle: 'WebView 安全跳转 · ${group.key}',
                                  ),
                                ),
                              ),
                            ),
                        ],
                      );
                    },
                  ),
                  const SizedBox(height: 10),
                ],
              const SizedBox(height: 8),
              const ThudoDivider(),
              const SizedBox(height: 12),
              Text(
                '93001 后勤公告与快捷入口',
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: colors.ink,
                ),
              ),
              const SizedBox(height: 8),
              _buildPortalQuickLinksSection(context),
              const SizedBox(height: 10),
              _buildLogisticsNoticesSection(context),
            ],
          ),
        ),
        ),
      ),
    );
  }

  Widget _buildPortalQuickLinksSection(BuildContext context) {
    final colors = ThudoColors.of(context);
    final tokens = ThudoThemeExtension.of(context);
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    if (_loadingPortalLinks && _portalLinks.isEmpty) {
      return const ThudoListSkeleton(itemCount: 2, dense: true);
    }
    if (_portalLinksError != null && _portalLinks.isEmpty) {
      return _HubErrorCard(
        message: '93001 门户链接加载失败：$_portalLinksError',
        onRetry: () => unawaited(_loadLogisticsPortalLinks()),
      );
    }
    if (_portalLinks.isEmpty) {
      return const SizedBox.shrink();
    }

    final accent = tokens.info;
    return overview.ThudoSurface(
      leadingAccentColor: accent,
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 26,
                height: 26,
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: isDark ? 0.20 : 0.12),
                  borderRadius: BorderRadius.circular(7),
                  border: Border.all(
                    color: accent.withValues(alpha: isDark ? 0.30 : 0.20),
                    width: 0.75,
                  ),
                ),
                child: Icon(Icons.link_rounded, size: 14, color: accent),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  '93001 快捷直达',
                  style: theme.textTheme.labelLarge?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: colors.ink,
                  ),
                ),
              ),
              ThudoStatusPill(
                icon: Icons.public_rounded,
                label: '${_portalLinks.length} 项直达',
                tone: ThudoStatusTone.info,
                compact: true,
              ),
            ],
          ),
          const SizedBox(height: 8),
          LayoutBuilder(
            builder: (context, constraints) {
              const gap = 8.0;
              final columns = constraints.maxWidth >= 720
                  ? 3
                  : constraints.maxWidth >= 360
                  ? 2
                  : 1;
              final tileWidth =
                  (constraints.maxWidth - gap * (columns - 1)) / columns;
              return Wrap(
                spacing: gap,
                runSpacing: gap,
                children: [
                  for (final link in _portalLinks)
                    SizedBox(
                      width: tileWidth,
                      child: Material(
                        color: colors.surfaceSubtle.withValues(
                          alpha: isDark ? 0.55 : 0.85,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(9),
                          side: BorderSide(
                            color: colors.border.withValues(alpha: 0.85),
                            width: 0.75,
                          ),
                        ),
                        clipBehavior: Clip.antiAlias,
                        child: InkWell(
                          key: Key('logistics_portal_link_${link.key}'),
                          onTap: () => unawaited(
                            _openUrl(
                              title: _portalLinkTitle(link),
                              url: link.url,
                              subtitle: '93001 后勤综合服务平台',
                            ),
                          ),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 8,
                            ),
                            child: Row(
                              children: [
                                Icon(
                                  Icons.open_in_new_rounded,
                                  size: 14,
                                  color: accent,
                                ),
                                const SizedBox(width: 7),
                                Expanded(
                                  child: Text(
                                    _portalLinkTitle(link),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: theme.textTheme.labelMedium
                                        ?.copyWith(
                                          color: colors.ink,
                                          fontWeight: FontWeight.w600,
                                        ),
                                  ),
                                ),
                                Icon(
                                  Icons.chevron_right_rounded,
                                  size: 15,
                                  color: colors.muted,
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _buildLogisticsNoticesSection(BuildContext context) {
    final colors = ThudoColors.of(context);
    final tokens = ThudoThemeExtension.of(context);
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    if (_loadingNotices && _notices.isEmpty) {
      return const ThudoListSkeleton(itemCount: 3, dense: true);
    }
    if (_noticesError != null && _notices.isEmpty) {
      return _HubErrorCard(
        message: '93001 后勤公告加载失败：$_noticesError',
        onRetry: () => unawaited(_loadLogisticsNotices()),
      );
    }
    if (_notices.isEmpty) {
      return const _HubStatusCard(
        icon: Icons.notifications_none_rounded,
        title: '暂无最新后勤公告',
        subtitle: '93001 后勤服务平台当前未返回公开公告。',
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final notice in _notices) ...[
          overview.ThudoSurface(
            leadingAccentColor: tokens.warning,
            padding: EdgeInsets.zero,
            child: ThudoTappable(
              key: Key('logistics_notice_${notice.id}'),
              onTap: () => unawaited(_showNoticeDetail(notice)),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(14, 10, 12, 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          width: 30,
                          height: 30,
                          decoration: BoxDecoration(
                            color: tokens.warning.withValues(
                              alpha: isDark ? 0.20 : 0.12,
                            ),
                            borderRadius: BorderRadius.circular(9),
                            border: Border.all(
                              color: tokens.warning.withValues(
                                alpha: isDark ? 0.30 : 0.20,
                              ),
                              width: 0.75,
                            ),
                          ),
                          child: Icon(
                            Icons.campaign_rounded,
                            size: 18,
                            color: tokens.warning,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                notice.title,
                                style: theme.textTheme.titleSmall?.copyWith(
                                  fontWeight: FontWeight.w700,
                                  color: colors.ink,
                                ),
                              ),
                              if (notice.publishTime != null &&
                                  notice.publishTime!.trim().isNotEmpty) ...[
                                const SizedBox(height: 4),
                                Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      Icons.schedule_rounded,
                                      size: 13,
                                      color: colors.muted,
                                    ),
                                    const SizedBox(width: 4),
                                    Text(
                                      notice.publishTime!.trim(),
                                      style: theme.textTheme.bodySmall?.copyWith(
                                        color: colors.muted,
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ],
                          ),
                        ),
                        if (notice.noticeType != null &&
                            notice.noticeType!.trim().isNotEmpty) ...[
                          const SizedBox(width: 8),
                          ThudoStatusPill(
                            icon: Icons.notifications_active_outlined,
                            label: notice.noticeType!.trim(),
                            tone: ThudoStatusTone.warning,
                            compact: true,
                          ),
                        ],
                      ],
                    ),
                    if (notice.content != null &&
                        notice.content!.trim().isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Text(
                        notice.content!.trim(),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colors.muted,
                          height: 1.45,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 10),
        ],
      ],
    );
  }
}

class _HighRiskWebViewCard extends StatelessWidget {
  const _HighRiskWebViewCard({
    required this.entry,
    required this.onOpen,
  });

  final CampusWebViewEntry entry;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final colors = ThudoColors.of(context);
    final tokens = ThudoThemeExtension.of(context);
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final host = Uri.tryParse(entry.url)?.host ?? entry.url;

    return overview.ThudoSurface(
      leadingAccentColor: tokens.warning,
      padding: EdgeInsets.zero,
      child: ThudoTappable(
        key: Key('webview_entry_${entry.key}'),
        onTap: onOpen,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(13, 10, 11, 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Container(
                    width: 32,
                    height: 32,
                    decoration: BoxDecoration(
                      color: tokens.warning.withValues(
                        alpha: isDark ? 0.20 : 0.12,
                      ),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: tokens.warning.withValues(
                          alpha: isDark ? 0.32 : 0.22,
                        ),
                        width: 0.75,
                      ),
                    ),
                    child: Icon(
                      _iconForEntry(entry),
                      size: 17,
                      color: tokens.warning,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          entry.displayName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                            color: colors.ink,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          host,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: colors.muted,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  const ThudoStatusPill(
                    icon: Icons.shield_outlined,
                    label: 'WebView 安全跳转',
                    tone: ThudoStatusTone.warning,
                    compact: true,
                  ),
                  const Spacer(),
                  Icon(
                    Icons.open_in_new_rounded,
                    size: 15,
                    color: colors.muted,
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

Map<String, List<CampusWebViewEntry>> _groupEntries(
  List<CampusWebViewEntry> entries,
) {
  final grouped = <String, List<CampusWebViewEntry>>{};
  for (final entry in entries) {
    final label = _categoryLabelForEntry(entry);
    grouped.putIfAbsent(label, () => <CampusWebViewEntry>[]).add(entry);
  }
  return grouped;
}

bool _matchesSearchQuery(CampusWebViewEntry entry, String normalizedQuery) {
  if (normalizedQuery.isEmpty) return true;
  final groupLabel = _categoryLabelForEntry(entry).toLowerCase();
  return entry.displayName.toLowerCase().contains(normalizedQuery) ||
      entry.displayNameKey.toLowerCase().contains(normalizedQuery) ||
      entry.key.toLowerCase().contains(normalizedQuery) ||
      entry.url.toLowerCase().contains(normalizedQuery) ||
      entry.category.toLowerCase().contains(normalizedQuery) ||
      groupLabel.contains(normalizedQuery);
}

String _categoryLabelForEntry(CampusWebViewEntry entry) {
  final key = entry.key.toLowerCase();
  final category = entry.category.toLowerCase();

  // 1. 研发与 AI 工具
  if (key.contains('deepseek') ||
      key.contains('compute') ||
      key.contains('ai_assistant') ||
      key.contains('thu_git') ||
      key.contains('overleaf') ||
      key.contains('audio_transcription') ||
      category.contains('ai')) {
    return '研发与 AI 工具';
  }

  // 2. 身份与账号安全
  if (key.contains('password') ||
      key.contains('account') ||
      key.contains('personal_info_maintenance') ||
      key.contains('authweb_full_login_log') ||
      category.contains('identity')) {
    return '身份与账号安全';
  }

  // 3. 校医院与健康
  if (key.contains('hospital') || key.contains('health_checkup')) {
    return '校医院与健康';
  }

  // 4. 科研与实验（含试剂材料）
  if (key.contains('research') ||
      key.contains('tech_transfer') ||
      key.contains('lab_safety') ||
      key.contains('lab_reagent') ||
      key.contains('equipment_sharing') ||
      category.contains('research')) {
    return '科研与实验';
  }

  // 5. 住宿、门禁与校园生活事务（优先于 card/sports 通配）
  if (key.contains('dorm_housing') ||
      key.contains('off_campus_subsidy') ||
      key.contains('access_auth') ||
      key.contains('visitor') ||
      key.contains('group_visit') ||
      key.contains('hukou') ||
      key.contains('complaint') ||
      key.contains('foreign_affairs') ||
      key.contains('student_activity') ||
      key.contains('service_hall_offline') ||
      key.contains('archive_destination') ||
      key.contains('party_member')) {
    return '访客与校园事务';
  }

  // 6. 93001 后勤、会议室与文体场馆（优先于 sports 通配）
  if (key.contains('logistics') ||
      key.contains('repair') && !key.contains('it_fault') ||
      key.contains('dining') ||
      key.contains('hotel') ||
      key.contains('facility_booking') ||
      key.contains('meeting_room') ||
      key.contains('mabei') ||
      key.contains('history_museum') ||
      key.contains('thu_iptv')) {
    return '后勤与场馆文体';
  }

  // 7. 缴费与财务资产
  if (key.contains('electricity') ||
      key.contains('card') ||
      key.contains('sports_online_payment') ||
      key.contains('tuition') ||
      key.contains('payment') ||
      key.contains('electronic_fee') ||
      key.contains('electronic_bill') ||
      key.contains('finance_') ||
      key.contains('procurement') ||
      key.contains('scholarship') ||
      key.contains('invoice') ||
      key.contains('state_assets') ||
      category.contains('finance') ||
      category.contains('campuscard') ||
      category.contains('campus_card')) {
    return '缴费与财务资产';
  }

  // 8. 信息与网络服务（含 IT 报修、镜像站、eduroam、问卷、信箱、办事检索）
  if (key.contains('regulations') ||
      key.contains('personal_data') ||
      key.contains('its_user_service') ||
      key.contains('tuna_mirrors') ||
      key.contains('it_fault_repair') ||
      key.contains('eduroam') ||
      key.contains('survey') ||
      key.contains('president_mailbox') ||
      key.contains('banshi_service') ||
      category.contains('information') ||
      category.contains('network')) {
    return '信息与网络服务';
  }

  // 9. 学习、教务与图书馆
  if (key.contains('learning') ||
      key.contains('teaching_building') ||
      key.contains('degree_application') ||
      key.contains('graduate_') ||
      key.contains('second_transcript') ||
      key.contains('transcript_print') ||
      key.contains('enrollment_cert') ||
      key.contains('deferred_exam') ||
      key.contains('library_') ||
      key.contains('honor_award') ||
      key.contains('social_practice') ||
      key.contains('ideological_practice') ||
      key.contains('overseas_short_term') ||
      category.contains('learning') ||
      category.contains('academic') ||
      category.contains('library')) {
    return '学习与教务';
  }

  // 10. 就业与发展
  if (key.contains('career')) {
    return '就业与发展';
  }

  return entry.category.isEmpty ? '校园高危服务' : '校园综合服务';
}

IconData _iconForEntry(CampusWebViewEntry entry) {
  final key = entry.key.toLowerCase();
  // 研发与 AI 工具
  if (key.contains('thu_git')) return Icons.code_rounded;
  if (key.contains('overleaf')) return Icons.article_outlined;
  if (key.contains('audio_transcription')) return Icons.mic_none_rounded;
  if (key.contains('deepseek')) return Icons.auto_awesome_rounded;
  if (key.contains('compute')) return Icons.memory_rounded;
  if (key.contains('ai_assistant')) return Icons.smart_toy_outlined;

  // 网络与 IT / 信息办事
  if (key.contains('tuna_mirrors')) return Icons.cloud_download_outlined;
  if (key.contains('it_fault_repair')) return Icons.handyman_outlined;
  if (key.contains('eduroam')) return Icons.wifi_rounded;
  if (key.contains('its_user_service')) return Icons.router_outlined;
  if (key.contains('survey')) return Icons.poll_outlined;
  if (key.contains('president_mailbox')) return Icons.mail_outline_rounded;
  if (key.contains('banshi_service')) return Icons.manage_search_rounded;
  if (key.contains('regulations')) return Icons.gavel_rounded;

  // 身份与账号安全
  if (key.contains('personal_info_maintenance')) {
    return Icons.manage_accounts_outlined;
  }
  if (key.contains('authweb_full_login_log')) return Icons.history_rounded;
  if (key.contains('password') || key.contains('account')) {
    return Icons.lock_reset_rounded;
  }

  // 校医院与健康
  if (key.contains('hospital') && key.contains('reimburse')) {
    return Icons.receipt_long_rounded;
  }
  if (key.contains('hospital') || key.contains('health_checkup')) {
    return Icons.local_hospital_rounded;
  }

  // 科研与实验
  if (key.contains('lab_reagent')) return Icons.vaccines_outlined;
  if (key.contains('lab_safety')) return Icons.health_and_safety_outlined;
  if (key.contains('equipment_sharing')) return Icons.biotech_outlined;
  if (key.contains('tech_transfer')) return Icons.hub_outlined;
  if (key.contains('research')) return Icons.science_outlined;

  // 住宿、门禁、访客、党员与校园事务
  if (key.contains('access_auth')) return Icons.sensor_door_outlined;
  if (key.contains('dorm_housing')) return Icons.bed_outlined;
  if (key.contains('off_campus_subsidy')) return Icons.savings_outlined;
  if (key.contains('party_member')) return Icons.how_to_reg_outlined;
  if (key.contains('group_visit')) return Icons.groups_2_outlined;
  if (key.contains('visitor')) return Icons.badge_outlined;
  if (key.contains('hukou')) return Icons.home_work_outlined;
  if (key.contains('complaint')) return Icons.support_agent_rounded;
  if (key.contains('foreign_affairs')) return Icons.public_outlined;
  if (key.contains('student_activity')) return Icons.celebration_outlined;
  if (key.contains('service_hall_offline')) return Icons.map_outlined;
  if (key.contains('personal_data') || key.contains('archive_destination')) {
    return Icons.folder_shared_outlined;
  }

  // 后勤、会议室与文体场馆
  if (key.contains('meeting_room')) return Icons.meeting_room_rounded;
  if (key.contains('mabei')) return Icons.emoji_events_rounded;
  if (key.contains('history_museum')) return Icons.museum_outlined;
  if (key.contains('thu_iptv')) return Icons.live_tv_rounded;
  if (key.contains('repair')) return Icons.build_rounded;
  if (key.contains('dining')) return Icons.restaurant_rounded;
  if (key.contains('hotel')) return Icons.hotel_rounded;
  if (key.contains('facility_booking')) return Icons.event_available_outlined;

  // 缴费与财务资产
  if (key.contains('electricity')) return Icons.bolt_rounded;
  if (key.contains('card')) return Icons.qr_code_2_rounded;
  if (key.contains('sports')) return Icons.sports_tennis_rounded;
  if (key.contains('tuition') && key.contains('invoice')) {
    return Icons.receipt_rounded;
  }
  if (key.contains('electronic_bill')) return Icons.download_for_offline_outlined;
  if (key.contains('finance_comprehensive')) return Icons.account_balance_rounded;
  if (key.contains('finance_reimbursement')) return Icons.receipt_long_rounded;
  if (key.contains('finance_travel')) return Icons.luggage_outlined;
  if (key.contains('finance_approval')) return Icons.approval_outlined;
  if (key.contains('procurement')) return Icons.shopping_cart_outlined;
  if (key.contains('state_assets')) return Icons.inventory_2_outlined;
  if (key.contains('scholarship')) return Icons.card_giftcard_outlined;
  if (key.contains('tuition') || key.contains('electronic_fee')) {
    return Icons.account_balance_wallet_rounded;
  }

  // 学习、教务与图书馆
  if (key.contains('transcript_print')) return Icons.print_outlined;
  if (key.contains('enrollment_cert')) return Icons.verified_outlined;
  if (key.contains('deferred_exam')) return Icons.event_busy_outlined;
  if (key.contains('library_study_room')) return Icons.meeting_room_outlined;
  if (key.contains('library_borrowing')) return Icons.local_library_outlined;
  if (key.contains('honor_award')) return Icons.emoji_events_outlined;
  if (key.contains('social_practice')) return Icons.groups_outlined;
  if (key.contains('ideological_practice')) return Icons.menu_book_outlined;
  if (key.contains('overseas_short_term')) return Icons.flight_takeoff_rounded;
  if (key.contains('graduate_course_selection')) return Icons.checklist_rounded;
  if (key.contains('graduate_status_change')) {
    return Icons.assignment_ind_outlined;
  }
  if (key.contains('second_transcript') || key.contains('degree_application')) {
    return Icons.workspace_premium_outlined;
  }
  if (key.contains('learning') || key.contains('teaching_building')) {
    return Icons.school_outlined;
  }

  // 就业与发展
  if (key.contains('career')) return Icons.work_outline_rounded;

  return Icons.open_in_browser_rounded;
}

String _portalLinkTitle(LogisticsPortalLink link) {
  final title = link.title?.trim();
  if (title != null && title.isNotEmpty) {
    return title;
  }
  return link.key.trim().isEmpty ? link.url : link.key.trim();
}

String _buildNoticeMeta(LogisticsNotice notice) {
  final parts = <String>[
    if (notice.noticeType != null && notice.noticeType!.trim().isNotEmpty)
      notice.noticeType!.trim(),
    if (notice.publishTime != null && notice.publishTime!.trim().isNotEmpty)
      notice.publishTime!.trim(),
  ];
  return parts.join(' · ');
}

class _HubStatusCard extends StatelessWidget {
  const _HubStatusCard({
    required this.icon,
    required this.title,
    this.subtitle,
  });

  final IconData icon;
  final String title;
  final String? subtitle;

  @override
  Widget build(BuildContext context) {
    final colors = ThudoColors.of(context);
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final accent = colors.borderStrong;

    return overview.ThudoSurface(
      leadingAccentColor: accent,
      padding: const EdgeInsets.fromLTRB(22, 22, 20, 22),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: accent.withValues(alpha: isDark ? 0.20 : 0.12),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: accent.withValues(alpha: isDark ? 0.30 : 0.20),
                width: 0.75,
              ),
            ),
            alignment: Alignment.center,
            child: Icon(icon, size: 22, color: colors.muted),
          ),
          const SizedBox(height: 10),
          Text(
            title,
            textAlign: TextAlign.center,
            style: theme.textTheme.titleSmall?.copyWith(
              color: colors.ink,
              fontWeight: FontWeight.w600,
            ),
          ),
          if (subtitle != null) ...[
            const SizedBox(height: 6),
            Text(
              subtitle!,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall?.copyWith(color: colors.muted),
            ),
          ],
        ],
      ),
    );
  }
}

class _HubErrorCard extends StatelessWidget {
  const _HubErrorCard({
    required this.message,
    required this.onRetry,
  });

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final colors = ThudoColors.of(context);
    final tokens = ThudoThemeExtension.of(context);
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return overview.ThudoSurface(
      leadingAccentColor: tokens.danger,
      padding: const EdgeInsets.fromLTRB(18, 16, 16, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: tokens.danger.withValues(alpha: isDark ? 0.20 : 0.12),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: tokens.danger.withValues(
                      alpha: isDark ? 0.32 : 0.22,
                    ),
                    width: 0.75,
                  ),
                ),
                child: Icon(
                  Icons.error_outline_rounded,
                  size: 19,
                  color: tokens.danger,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const ThudoStatusPill(
                      icon: Icons.warning_amber_rounded,
                      label: '加载失败',
                      tone: ThudoStatusTone.danger,
                      compact: true,
                    ),
                    const SizedBox(height: 6),
                    Text(
                      message,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colors.ink,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          ThudoButton(
            variant: FButtonVariant.outline,
            size: FButtonSizeVariant.sm,
            prefix: const Icon(Icons.refresh_rounded, size: 15),
            onPress: onRetry,
            child: const Text('重试'),
          ),
        ],
      ),
    );
  }
}
