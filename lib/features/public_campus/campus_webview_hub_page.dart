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

  /// Loads the 10 canonical high-risk WebView-only campus entries.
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
    await showThudoDialog<void>(
      context: context,
      builder: (dialogContext) => ThudoDialog(
        title: Text(notice.title),
        subtitle: _buildNoticeMeta(notice).isEmpty
            ? null
            : Text(_buildNoticeMeta(notice)),
        constraints: const BoxConstraints(minWidth: 320, maxWidth: 560),
        body: SingleChildScrollView(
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
    final grouped = _groupEntries(_entries);
    final groupLabels = grouped.keys.toList(growable: false);
    final visibleGroups = _selectedGroup == null
        ? grouped.entries
        : grouped.entries.where((entry) => entry.key == _selectedGroup);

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
          constraints: const BoxConstraints(maxWidth: 1120),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
            children: [
              const ThudoAlertBanner(
                icon: Icon(Icons.verified_user_rounded, size: 18),
                title: Text('WebView 安全跳转保护'),
                subtitle: Text(
                  '涉及资金充值、医疗挂号报销、后勤下单及账号改密的高危业务仅通过官方页面安全承载，避免本地代发敏感提交。',
                ),
              ),
              const SizedBox(height: 18),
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
                      '共 ${_entries.length} 项官方入口',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colors.muted,
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 10),
              if (groupLabels.length > 1) ...[
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      ThudoFilterPill(
                        label: '全部 (${_entries.length})',
                        selected: _selectedGroup == null,
                        onPressed: () => setState(() => _selectedGroup = null),
                      ),
                      const SizedBox(width: 8),
                      for (final label in groupLabels) ...[
                        ThudoFilterPill(
                          label: '$label (${grouped[label]!.length})',
                          selected: _selectedGroup == label,
                          onPressed: () => setState(() {
                            _selectedGroup = _selectedGroup == label
                                ? null
                                : label;
                          }),
                        ),
                        const SizedBox(width: 8),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 12),
              ],
              if (_loadingEntries)
                const _HubStatusCard(
                  icon: Icons.security_rounded,
                  title: '正在加载官方高危业务入口…',
                  loading: true,
                )
              else if (_entriesError != null)
                _HubErrorCard(
                  message: '无法加载高危业务目录：$_entriesError',
                  onRetry: () => unawaited(_loadWebViewEntries()),
                )
              else if (_entries.isEmpty)
                const _HubStatusCard(
                  icon: Icons.inbox_rounded,
                  title: '暂无可用的 WebView 入口',
                )
              else
                for (final group in visibleGroups) ...[
                  Padding(
                    padding: const EdgeInsets.only(top: 6, bottom: 8),
                    child: Text(
                      group.key,
                      style: theme.textTheme.labelLarge?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: colors.muted,
                      ),
                    ),
                  ),
                  LayoutBuilder(
                    builder: (context, constraints) {
                      final columns = constraints.maxWidth >= 720 ? 2 : 1;
                      final itemWidth = columns == 1
                          ? constraints.maxWidth
                          : (constraints.maxWidth - 12) / 2;
                      return Wrap(
                        spacing: 12,
                        runSpacing: 12,
                        children: [
                          for (final entry in group.value)
                            SizedBox(
                              width: itemWidth,
                              child: _HighRiskWebViewCard(
                                entry: entry,
                                groupLabel: group.key,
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
                  const SizedBox(height: 12),
                ],
              const SizedBox(height: 16),
              const ThudoDivider(),
              const SizedBox(height: 18),
              Text(
                '93001 后勤公告与快捷入口',
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: colors.ink,
                ),
              ),
              const SizedBox(height: 10),
              _buildPortalQuickLinksSection(context),
              const SizedBox(height: 14),
              _buildLogisticsNoticesSection(context),
            ],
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

    if (_loadingPortalLinks) {
      return const _HubStatusCard(
        icon: Icons.link_rounded,
        title: '正在加载 93001 门户快捷链接…',
        loading: true,
      );
    }
    if (_portalLinksError != null) {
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
      padding: const EdgeInsets.fromLTRB(18, 14, 14, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 30,
                height: 30,
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: isDark ? 0.20 : 0.12),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: accent.withValues(alpha: isDark ? 0.30 : 0.20),
                    width: 0.75,
                  ),
                ),
                child: Icon(Icons.link_rounded, size: 16, color: accent),
              ),
              const SizedBox(width: 10),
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
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final link in _portalLinks)
                ThudoButton(
                  key: Key('logistics_portal_link_${link.key}'),
                  variant: FButtonVariant.outline,
                  size: FButtonSizeVariant.sm,
                  prefix: const Icon(Icons.open_in_new_rounded, size: 15),
                  onPress: () => unawaited(
                    _openUrl(
                      title: _portalLinkTitle(link),
                      url: link.url,
                      subtitle: '93001 后勤综合服务平台',
                    ),
                  ),
                  child: Text(_portalLinkTitle(link)),
                ),
            ],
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

    if (_loadingNotices) {
      return const _HubStatusCard(
        icon: Icons.campaign_rounded,
        title: '正在加载 93001 后勤公告…',
        loading: true,
      );
    }
    if (_noticesError != null) {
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
                padding: const EdgeInsets.fromLTRB(18, 15, 16, 15),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          width: 34,
                          height: 34,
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
    required this.groupLabel,
    required this.onOpen,
  });

  final CampusWebViewEntry entry;
  final String groupLabel;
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
          padding: const EdgeInsets.fromLTRB(18, 16, 16, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(
                      color: tokens.warning.withValues(
                        alpha: isDark ? 0.20 : 0.12,
                      ),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: tokens.warning.withValues(
                          alpha: isDark ? 0.32 : 0.22,
                        ),
                        width: 0.75,
                      ),
                    ),
                    child: Icon(
                      _iconForEntry(entry),
                      size: 19,
                      color: tokens.warning,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          entry.displayName,
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                            color: colors.ink,
                          ),
                        ),
                        const SizedBox(height: 4),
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
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        const ThudoStatusPill(
                          icon: Icons.shield_outlined,
                          label: 'WebView 安全跳转',
                          tone: ThudoStatusTone.warning,
                          compact: true,
                        ),
                        ThudoStatusPill(
                          label: groupLabel,
                          tone: ThudoStatusTone.neutral,
                          compact: true,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Icon(
                    Icons.open_in_new_rounded,
                    size: 16,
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

String _categoryLabelForEntry(CampusWebViewEntry entry) {
  final key = entry.key.toLowerCase();
  if (key.contains('electricity') ||
      key.contains('card') ||
      key.contains('sports') ||
      key.contains('tuition') ||
      key.contains('payment')) {
    return '缴费与支付';
  }
  if (key.contains('hospital')) {
    return '校医院服务';
  }
  if (key.contains('logistics') ||
      key.contains('repair') ||
      key.contains('dining') ||
      key.contains('hotel')) {
    return '93001 后勤服务';
  }
  if (key.contains('password') ||
      key.contains('account') ||
      entry.category.toLowerCase().contains('identity')) {
    return '身份与账号安全';
  }
  return entry.category.isEmpty ? '校园高危服务' : entry.category;
}

IconData _iconForEntry(CampusWebViewEntry entry) {
  final key = entry.key.toLowerCase();
  if (key.contains('electricity')) return Icons.bolt_rounded;
  if (key.contains('card')) return Icons.qr_code_2_rounded;
  if (key.contains('sports')) return Icons.sports_tennis_rounded;
  if (key.contains('hospital') && key.contains('reimburse')) {
    return Icons.receipt_long_rounded;
  }
  if (key.contains('hospital')) return Icons.local_hospital_rounded;
  if (key.contains('repair')) return Icons.build_rounded;
  if (key.contains('dining')) return Icons.restaurant_rounded;
  if (key.contains('hotel')) return Icons.hotel_rounded;
  if (key.contains('tuition')) return Icons.account_balance_wallet_rounded;
  if (key.contains('password') || key.contains('account')) {
    return Icons.lock_reset_rounded;
  }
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
    this.loading = false,
  });

  final IconData icon;
  final String title;
  final String? subtitle;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    final colors = ThudoColors.of(context);
    final tokens = ThudoThemeExtension.of(context);
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final accent = loading ? tokens.info : colors.borderStrong;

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
            child: loading
                ? const ThudoActivityIndicator(size: 20)
                : Icon(icon, size: 22, color: colors.muted),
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
