import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:thukit/info_portal.dart' hide InfoServiceHallPage;

import '../../core/core.dart' hide ThudoColors;
import '../../state/thukit_info_portal_controller.dart';
import '../overview/overview_theme.dart';
import '../overview/widgets/overview_components.dart' as overview;

const String _roamingAppBaseUrl =
    'https://info.tsinghua.edu.cn/f/info/portal_fg/common/roamingToApp?yyfwid=';

const int _defaultPerPage = 10;

/// Callback signature for opening a service hall guide or application URL in
/// an authenticated WebView. Injectable for deterministic widget tests.
typedef ServiceHallWebViewOpener =
    Future<void> Function(
      BuildContext context, {
      required String title,
      required String url,
      String? subtitle,
    });

/// Native 师生综合服务大厅 page backed by `thukit` `InfoPortalClient`.
class InfoServiceHallPage extends ConsumerStatefulWidget {
  const InfoServiceHallPage({
    super.key,
    this.initialTabIndex = 0,
    this.onOpenWebView,
  });

  final int initialTabIndex;
  final ServiceHallWebViewOpener? onOpenWebView;

  @override
  ConsumerState<InfoServiceHallPage> createState() =>
      _InfoServiceHallPageState();
}

class _InfoServiceHallPageState extends ConsumerState<InfoServiceHallPage> {
  final TextEditingController _searchController = TextEditingController();

  String _activeKeyword = '';
  String? _selectedRoleCode;
  String? _selectedHandlingModeCode;

  bool _loadingList = false;
  bool _loadingMore = false;
  String? _listError;
  List<InfoServiceHallItem> _items = const <InfoServiceHallItem>[];
  int _currentPage = 1;
  int _totalPages = 0;
  int _totalRows = 0;
  int _listGeneration = 0;

  final Set<String> _openingGuideIds = <String>{};
  final Set<String> _openingApplyIds = <String>{};

  @override
  void initState() {
    super.initState();
    unawaited(_loadServiceList(reset: true));
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _refreshAll() {
    ref.invalidate(infoServiceHallCountProvider);
    ref.invalidate(infoServiceHallInitCodesProvider);
    ref.invalidate(infoServiceHallCommonListProvider);
    ref.invalidate(infoServiceHallFavoritesListProvider);
    unawaited(_loadServiceList(reset: true));
  }

  Future<void> _loadServiceList({required bool reset}) async {
    final targetPage = reset ? 1 : _currentPage + 1;
    final generation = ++_listGeneration;
    final keyword = _activeKeyword.trim();

    setState(() {
      if (reset) {
        _loadingList = true;
        _listError = null;
      } else {
        _loadingMore = true;
      }
    });

    try {
      final gateway = await ref.read(thuKitInfoPortalProvider.future);
      final page = await gateway.serviceHallList(
        currentPage: targetPage,
        perPageNum: _defaultPerPage,
        keyword: keyword.isEmpty ? null : keyword,
        roleCode: _selectedRoleCode,
        handlingModeCode: _selectedHandlingModeCode,
      );
      if (!mounted || generation != _listGeneration) return;
      setState(() {
        _items = reset
            ? page.items
            : <InfoServiceHallItem>[..._items, ...page.items];
        _currentPage = page.currentPage;
        _totalPages = page.totalPages;
        _totalRows = page.totalRows;
        _loadingList = false;
        _loadingMore = false;
        _listError = null;
      });
    } catch (error) {
      if (!mounted || generation != _listGeneration) return;
      final message = infoPortalFailureMessage(error);
      setState(() {
        _loadingList = false;
        _loadingMore = false;
        if (reset) {
          _listError = message;
        }
      });
      if (!reset) {
        showThudoToast(context, message);
      }
    }
  }

  void _submitSearch() {
    setState(() {
      _activeKeyword = _searchController.text.trim();
    });
    unawaited(_loadServiceList(reset: true));
  }

  void _clearSearch() {
    _searchController.clear();
    if (_activeKeyword.isEmpty) {
      setState(() {});
      return;
    }
    setState(() {
      _activeKeyword = '';
    });
    unawaited(_loadServiceList(reset: true));
  }

  void _selectRole(String? roleCode) {
    if (_selectedRoleCode == roleCode) return;
    setState(() {
      _selectedRoleCode = roleCode;
    });
    unawaited(_loadServiceList(reset: true));
  }

  void _selectHandlingMode(String? handlingModeCode) {
    if (_selectedHandlingModeCode == handlingModeCode) return;
    setState(() {
      _selectedHandlingModeCode = handlingModeCode;
    });
    unawaited(_loadServiceList(reset: true));
  }

  String? _normalizePortalUrl(String rawUrl) {
    final trimmed = rawUrl.trim();
    if (trimmed.isEmpty) return null;
    final uri = Uri.tryParse(trimmed);
    if (uri == null) return null;
    if (uri.hasScheme) return trimmed;
    if (trimmed.startsWith('//')) return 'https:$trimmed';
    if (trimmed.startsWith('/')) return 'https://info.tsinghua.edu.cn$trimmed';
    return 'https://info.tsinghua.edu.cn/$trimmed';
  }

  Future<void> _openWebView({
    required String title,
    required String url,
    String? subtitle,
  }) async {
    final opener = widget.onOpenWebView;
    if (opener != null) {
      await opener(context, title: title, url: url, subtitle: subtitle);
      return;
    }
    await openAuthenticatedWebView(
      context,
      title: title,
      url: url,
      subtitle: subtitle,
    );
  }

  Future<void> _openGuide(InfoServiceHallItem item) async {
    final sxid = item.sxid.trim();
    if (sxid.isEmpty || _openingGuideIds.contains(sxid)) return;
    setState(() => _openingGuideIds.add(sxid));
    try {
      String? targetUrl;
      try {
        final gateway = await ref.read(thuKitInfoPortalProvider.future);
        final resolved = await gateway.serviceHallDetailUrl(sxid);
        targetUrl = _normalizePortalUrl(resolved);
      } catch (_) {
        targetUrl = null;
      }
      targetUrl ??= _normalizePortalUrl(item.detailUrl);
      if (!mounted) return;
      if (targetUrl == null) {
        showThudoToast(context, '未获取到办事指南链接');
        return;
      }
      await _openWebView(
        title: item.name.isNotEmpty ? '${item.name} · 办事指南' : '办事指南',
        url: targetUrl,
        subtitle: item.department,
      );
    } finally {
      if (mounted) {
        setState(() => _openingGuideIds.remove(sxid));
      }
    }
  }

  Future<void> _openApply(InfoServiceHallItem item) async {
    final appId = item.appId?.trim() ?? '';
    if (appId.isEmpty || _openingApplyIds.contains(item.sxid)) return;
    setState(() => _openingApplyIds.add(item.sxid));
    try {
      String? targetUrl;
      try {
        final gateway = await ref.read(thuKitInfoPortalProvider.future);
        final resolved = await gateway.resolveAppRedirectUrl(appId);
        targetUrl = _normalizePortalUrl(resolved);
      } catch (_) {
        targetUrl = null;
      }
      targetUrl ??= '$_roamingAppBaseUrl${Uri.encodeQueryComponent(appId)}';
      if (!mounted) return;
      await _openWebView(
        title: item.name.isNotEmpty ? item.name : '立即办理',
        url: targetUrl,
        subtitle: item.department,
      );
    } finally {
      if (mounted) {
        setState(() => _openingApplyIds.remove(item.sxid));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final countState = ref.watch(infoServiceHallCountProvider);

    return ThudoPageScaffold(
      title: const Text('师生综合服务大厅'),
      actions: [
        ThudoIconButton(
          tooltip: '刷新',
          onPressed: _refreshAll,
          icon: const Icon(Icons.refresh_rounded),
        ),
      ],
      child: Column(
        children: [
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1120),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 4),
                child: _ServiceHallStatsBar(countState: countState),
              ),
            ),
          ),
          Expanded(
            child: ThudoTabs(
              initialIndex: widget.initialTabIndex.clamp(0, 2).toInt(),
              scrollable: true,
              expands: true,
              tabs: [
                ThudoTabItem(
                  label: '全部事项',
                  child: _buildAllServicesTab(context),
                ),
                ThudoTabItem(
                  label: '常用服务',
                  child: _buildCollectionTab(
                    context,
                    provider: infoServiceHallCommonListProvider,
                    loadingLabel: '正在加载常用服务…',
                    emptyTitle: '暂无常用服务',
                    emptySubtitle: '师生综合服务大厅暂未返回常用办事事项',
                  ),
                ),
                ThudoTabItem(
                  label: '收藏服务',
                  child: _buildCollectionTab(
                    context,
                    provider: infoServiceHallFavoritesListProvider,
                    loadingLabel: '正在加载收藏服务…',
                    emptyTitle: '暂无收藏服务',
                    emptySubtitle: '在信息门户服务大厅收藏的事项会同步显示在这里',
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAllServicesTab(BuildContext context) {
    final initCodesState = ref.watch(infoServiceHallInitCodesProvider);
    final colors = ThudoColors.of(context);
    final hasMore = _currentPage < _totalPages;

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1120),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 32),
          children: [
            ThudoSurface(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: ThudoTextField(
                          key: const Key('info_service_hall_search_field'),
                          controller: _searchController,
                          hint: '搜索办事事项名称、部门或关键词',
                          prefixIcon: const Icon(
                            Icons.search_rounded,
                            size: 18,
                          ),
                          suffixIcon: _searchController.text.isEmpty
                              ? null
                              : ThudoIconButton(
                                  tooltip: '清空搜索',
                                  onPressed: _clearSearch,
                                  icon: const Icon(
                                    Icons.close_rounded,
                                    size: 16,
                                  ),
                                ),
                          onChanged: (_) => setState(() {}),
                          onSubmitted: (_) => _submitSearch(),
                        ),
                      ),
                      const SizedBox(width: 10),
                      ThudoButton(
                        key: const Key('info_service_hall_search_button'),
                        variant: FButtonVariant.primary,
                        size: FButtonSizeVariant.sm,
                        onPress: _loadingList ? null : _submitSearch,
                        child: const Text('搜索'),
                      ),
                    ],
                  ),
                  initCodesState.maybeWhen(
                    data: (codes) => _buildFilterPills(context, codes),
                    orElse: () => const SizedBox.shrink(),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            if (!_loadingList && _listError == null && _totalRows > 0)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Text(
                  '已显示 ${_items.length} / $_totalRows 项事项',
                  style: Theme.of(
                    context,
                  ).textTheme.bodySmall?.copyWith(color: colors.muted),
                ),
              ),
            if (_loadingList)
              const _ServiceHallStatusCard(
                icon: Icons.account_balance_outlined,
                title: '正在加载办事事项…',
                loading: true,
              )
            else if (_listError != null)
              _ServiceHallErrorCard(
                message: _listError!,
                onRetry: () => _loadServiceList(reset: true),
              )
            else if (_items.isEmpty)
              _ServiceHallStatusCard(
                icon: Icons.search_off_rounded,
                title: '未找到匹配的办事事项',
                subtitle: _activeKeyword.isNotEmpty ||
                        _selectedRoleCode != null ||
                        _selectedHandlingModeCode != null
                    ? '请尝试调整关键词或筛选条件'
                    : '服务大厅当前暂无可展示的事项',
              )
            else ...[
              for (var i = 0; i < _items.length; i++) ...[
                _ServiceHallItemCard(
                  item: _items[i],
                  openingGuide: _openingGuideIds.contains(_items[i].sxid),
                  openingApply: _openingApplyIds.contains(_items[i].sxid),
                  onOpenGuide: () => _openGuide(_items[i]),
                  onOpenApply: (_items[i].appId?.trim() ?? '').isNotEmpty
                      ? () => _openApply(_items[i])
                      : null,
                ),
                if (i != _items.length - 1) const SizedBox(height: 10),
              ],
              if (hasMore) ...[
                const SizedBox(height: 14),
                Center(
                  child: ThudoButton(
                    key: const Key('info_service_hall_load_more_button'),
                    variant: FButtonVariant.outline,
                    size: FButtonSizeVariant.sm,
                    onPress: _loadingMore
                        ? null
                        : () => _loadServiceList(reset: false),
                    child: Text(_loadingMore ? '正在加载更多…' : '加载更多'),
                  ),
                ),
              ],
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildFilterPills(
    BuildContext context,
    InfoServiceHallInitCodes codes,
  ) {
    final hasRoles = codes.roles.isNotEmpty;
    final hasModes = codes.handlingModes.isNotEmpty;
    if (!hasRoles && !hasModes) {
      return const SizedBox.shrink();
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (hasRoles) ...[
          const SizedBox(height: 10),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                ThudoFilterPill(
                  label: '全部对象',
                  selected: _selectedRoleCode == null,
                  onPressed: () => _selectRole(null),
                ),
                for (final role in codes.roles) ...[
                  const SizedBox(width: 8),
                  ThudoFilterPill(
                    key: Key('info_service_hall_role_${role.code}'),
                    label: role.name,
                    selected: _selectedRoleCode == role.code,
                    onPressed: () => _selectRole(
                      _selectedRoleCode == role.code ? null : role.code,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
        if (hasModes) ...[
          const SizedBox(height: 8),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                ThudoFilterPill(
                  label: '全部办理方式',
                  selected: _selectedHandlingModeCode == null,
                  onPressed: () => _selectHandlingMode(null),
                ),
                for (final mode in codes.handlingModes) ...[
                  const SizedBox(width: 8),
                  ThudoFilterPill(
                    key: Key('info_service_hall_mode_${mode.code}'),
                    label: mode.name,
                    selected: _selectedHandlingModeCode == mode.code,
                    onPressed: () => _selectHandlingMode(
                      _selectedHandlingModeCode == mode.code ? null : mode.code,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildCollectionTab(
    BuildContext context, {
    required FutureProvider<List<InfoServiceHallItem>> provider,
    required String loadingLabel,
    required String emptyTitle,
    required String emptySubtitle,
  }) {
    final state = ref.watch(provider);
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1120),
        child: state.when(
          loading: () => ListView(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
            children: [
              _ServiceHallStatusCard(
                icon: Icons.account_balance_outlined,
                title: loadingLabel,
                loading: true,
              ),
            ],
          ),
          error: (error, _) => ListView(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
            children: [
              _ServiceHallErrorCard(
                message: infoPortalFailureMessage(error),
                onRetry: () => ref.invalidate(provider),
              ),
            ],
          ),
          data: (items) {
            if (items.isEmpty) {
              return ListView(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
                children: [
                  _ServiceHallStatusCard(
                    icon: Icons.inbox_outlined,
                    title: emptyTitle,
                    subtitle: emptySubtitle,
                  ),
                ],
              );
            }
            return ListView.separated(
              padding: const EdgeInsets.fromLTRB(20, 14, 20, 32),
              itemCount: items.length,
              separatorBuilder: (_, _) => const SizedBox(height: 10),
              itemBuilder: (context, index) {
                final item = items[index];
                return _ServiceHallItemCard(
                  item: item,
                  openingGuide: _openingGuideIds.contains(item.sxid),
                  openingApply: _openingApplyIds.contains(item.sxid),
                  onOpenGuide: () => _openGuide(item),
                  onOpenApply: (item.appId?.trim() ?? '').isNotEmpty
                      ? () => _openApply(item)
                      : null,
                );
              },
            );
          },
        ),
      ),
    );
  }
}

class _ServiceHallStatsBar extends StatelessWidget {
  const _ServiceHallStatsBar({required this.countState});

  final AsyncValue<InfoServiceHallCount> countState;

  @override
  Widget build(BuildContext context) {
    final colors = ThudoColors.of(context);
    final tokens = ThudoThemeExtension.of(context);
    final count = countState.asData?.value;

    return overview.ThudoSurface(
      key: const Key('info_service_hall_stats_bar'),
      leadingAccentColor: colors.primary,
      padding: const EdgeInsets.fromLTRB(18, 12, 16, 12),
      child: Row(
        children: [
          Expanded(
            child: _StatMetricTile(
              label: '可线上办理',
              value: count != null ? '${count.onlineCount}' : '—',
              accentColor: tokens.success,
              showPulse: count != null && count.onlineCount > 0,
            ),
          ),
          Container(
            width: 1,
            height: 28,
            color: colors.border.withValues(alpha: 0.7),
          ),
          Expanded(
            child: _StatMetricTile(
              label: '服务项目',
              value: count != null ? '${count.totalItems}' : '—',
              accentColor: colors.primary,
            ),
          ),
          Container(
            width: 1,
            height: 28,
            color: colors.border.withValues(alpha: 0.7),
          ),
          Expanded(
            child: _StatMetricTile(
              label: '累计服务师生',
              value: count != null ? _formatCount(count.totalViews) : '—',
              accentColor: colors.ink,
            ),
          ),
        ],
      ),
    );
  }
}

class _StatMetricTile extends StatelessWidget {
  const _StatMetricTile({
    required this.label,
    required this.value,
    required this.accentColor,
    this.showPulse = false,
  });

  final String label;
  final String value;
  final Color accentColor;
  final bool showPulse;

  @override
  Widget build(BuildContext context) {
    final colors = ThudoColors.of(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (showPulse) ...[
              ThudoPulseDot(color: accentColor, size: 6),
              const SizedBox(width: 4),
            ],
            Flexible(
              child: Text(
                value,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: accentColor,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 2),
        Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: Theme.of(
            context,
          ).textTheme.labelSmall?.copyWith(color: colors.muted),
        ),
      ],
    );
  }
}

class _ServiceHallItemCard extends StatelessWidget {
  const _ServiceHallItemCard({
    required this.item,
    required this.openingGuide,
    required this.openingApply,
    required this.onOpenGuide,
    required this.onOpenApply,
  });

  final InfoServiceHallItem item;
  final bool openingGuide;
  final bool openingApply;
  final VoidCallback onOpenGuide;
  final VoidCallback? onOpenApply;

  @override
  Widget build(BuildContext context) {
    final colors = ThudoColors.of(context);
    final tokens = ThudoThemeExtension.of(context);
    final department = item.department?.trim() ?? '';
    final handlingMode = item.handlingMode?.trim() ?? '';
    final windowLocation = item.windowLocation?.trim() ?? '';
    final isOnline =
        onOpenApply != null ||
        handlingMode.contains('线上') ||
        handlingMode.contains('网上') ||
        handlingMode.contains('在线');
    final accentColor = isOnline ? tokens.success : colors.primary;

    return overview.ThudoSurface(
      key: Key('info_service_hall_item_${item.sxid}'),
      leadingAccentColor: accentColor,
      padding: const EdgeInsets.fromLTRB(18, 15, 15, 15),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (isOnline)
                Padding(
                  padding: const EdgeInsets.only(top: 3, right: 6),
                  child: ThudoPulseDot(color: tokens.success, size: 6),
                ),
              Expanded(
                child: Text(
                  item.name.isNotEmpty ? item.name : '未命名事项',
                  style: Theme.of(context).textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: colors.ink,
                  ),
                ),
              ),
              if (handlingMode.isNotEmpty) ...[
                const SizedBox(width: 8),
                ThudoStatusPill(
                  icon: isOnline
                      ? Icons.bolt_rounded
                      : Icons.storefront_outlined,
                  label: handlingMode,
                  tone: isOnline
                      ? ThudoStatusTone.success
                      : ThudoStatusTone.primary,
                  compact: true,
                ),
              ],
            ],
          ),
          if (department.isNotEmpty) ...[
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                ThudoStatusPill(
                  icon: Icons.apartment_outlined,
                  label: department,
                  tone: ThudoStatusTone.primary,
                  compact: true,
                ),
                if (isOnline && handlingMode.isEmpty)
                  const ThudoStatusPill(
                    icon: Icons.bolt_rounded,
                    label: '在线办理',
                    tone: ThudoStatusTone.success,
                    compact: true,
                  ),
              ],
            ),
          ] else if (isOnline && handlingMode.isEmpty) ...[
            const SizedBox(height: 8),
            const ThudoStatusPill(
              icon: Icons.bolt_rounded,
              label: '在线办理',
              tone: ThudoStatusTone.success,
              compact: true,
            ),
          ],
          const SizedBox(height: 8),
          Wrap(
            spacing: 12,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              if (windowLocation.isNotEmpty)
                _MetaTag(
                  icon: Icons.storefront_outlined,
                  label: windowLocation,
                  color: colors.muted,
                ),
              _MetaTag(
                icon: Icons.visibility_outlined,
                label: '访问 ${_formatCount(item.views)}',
                color: colors.muted,
              ),
            ],
          ),
          const SizedBox(height: 12),
          const ThudoDivider(),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              ThudoButton(
                key: Key('info_service_hall_guide_${item.sxid}'),
                variant: FButtonVariant.outline,
                size: FButtonSizeVariant.xs,
                onPress: openingGuide ? null : onOpenGuide,
                prefix: const Icon(Icons.menu_book_outlined, size: 14),
                child: Text(openingGuide ? '打开中…' : '办事指南'),
              ),
              if (onOpenApply != null)
                ThudoButton(
                  key: Key('info_service_hall_apply_${item.sxid}'),
                  variant: FButtonVariant.primary,
                  size: FButtonSizeVariant.xs,
                  onPress: openingApply ? null : onOpenApply,
                  prefix: const Icon(Icons.open_in_new_rounded, size: 14),
                  child: Text(openingApply ? '跳转中…' : '立即办理'),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _MetaTag extends StatelessWidget {
  const _MetaTag({
    required this.icon,
    required this.label,
    required this.color,
  });

  final IconData icon;
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 14, color: color),
        const SizedBox(width: 4),
        Flexible(
          child: Text(
            label,
            style: Theme.of(
              context,
            ).textTheme.bodySmall?.copyWith(color: color),
          ),
        ),
      ],
    );
  }
}

class _ServiceHallStatusCard extends StatelessWidget {
  const _ServiceHallStatusCard({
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
    return ThudoSurface(
      padding: const EdgeInsets.all(24),
      child: Column(
        children: [
          if (loading)
            const ThudoActivityIndicator(size: 28)
          else
            Icon(icon, size: 30, color: colors.muted),
          const SizedBox(height: 10),
          Text(
            title,
            style: Theme.of(context).textTheme.titleMedium,
            textAlign: TextAlign.center,
          ),
          if (subtitle != null) ...[
            const SizedBox(height: 6),
            Text(
              subtitle!,
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(color: colors.muted),
              textAlign: TextAlign.center,
            ),
          ],
        ],
      ),
    );
  }
}

class _ServiceHallErrorCard extends StatelessWidget {
  const _ServiceHallErrorCard({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return ThudoSurface(
      padding: const EdgeInsets.all(22),
      child: Column(
        children: [
          const Icon(Icons.cloud_off_outlined, size: 30),
          const SizedBox(height: 8),
          Text(message, textAlign: TextAlign.center),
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

String _formatCount(int value) {
  final raw = value.toString();
  if (raw.length <= 3) return raw;
  final buffer = StringBuffer();
  for (var i = 0; i < raw.length; i++) {
    if (i > 0 && (raw.length - i) % 3 == 0) {
      buffer.write(',');
    }
    buffer.write(raw[i]);
  }
  return buffer.toString();
}
