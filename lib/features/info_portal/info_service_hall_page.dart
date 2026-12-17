import 'dart:async';
import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:thukit/info_portal.dart' hide InfoServiceHallPage;

import '../../core/core.dart' hide ThudoColors;
import '../../state/thukit_client_provider.dart';
import '../../state/thukit_info_portal_controller.dart';
import '../overview/overview_theme.dart';
import '../overview/widgets/overview_components.dart' as overview;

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
  final FocusNode _searchFocusNode = FocusNode();

  String _activeKeyword = '';
  String? _selectedRoleCode;
  String? _selectedHandlingModeCode;
  String? _selectedDepartmentCode;
  bool _modeFiltersExpanded = false;
  bool _deptFiltersExpanded = false;
  List<Map<String, dynamic>> _searchTips = const <Map<String, dynamic>>[];
  int _tipsGeneration = 0;
  Timer? _tipsDebounce;

  bool _loadingList = false;
  bool _loadingMore = false;
  String? _listError;
  List<InfoServiceHallItem> _items = const <InfoServiceHallItem>[];
  int _currentPage = 1;
  int _totalPages = 0;
  int _totalRows = 0;
  int _listGeneration = 0;

  late int _viewIndex;
  final Set<String> _openingGuideIds = <String>{};
  final Set<String> _openingApplyIds = <String>{};

  @override
  void initState() {
    super.initState();
    _viewIndex = widget.initialTabIndex.clamp(0, 2).toInt();
    _searchFocusNode.addListener(_handleSearchFocusChange);
    unawaited(_loadServiceList(reset: true));
  }

  @override
  void dispose() {
    _tipsDebounce?.cancel();
    _searchFocusNode.removeListener(_handleSearchFocusChange);
    _searchFocusNode.dispose();
    _searchController.dispose();
    super.dispose();
  }

  void _handleSearchFocusChange() {
    if (_searchFocusNode.hasFocus && _searchController.text.trim().isEmpty) {
      unawaited(_fetchSearchTips(''));
    }
  }

  void _refreshAll() {
    ref.invalidate(infoServiceHallCountProvider);
    ref.invalidate(infoServiceHallInitCodesProvider);
    ref.invalidate(infoServiceHallCommonListProvider);
    ref.invalidate(infoServiceHallFavoritesListProvider);
    ref.invalidate(infoServiceDepartmentsProvider);
    ref.invalidate(infoServiceHallNoticesProvider);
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
      final useKeywordSearch =
          keyword.isNotEmpty &&
          _selectedRoleCode == null &&
          _selectedHandlingModeCode == null &&
          _selectedDepartmentCode == null;
      final page = useKeywordSearch
          ? await gateway.searchServiceHall(
              keyword,
              page: targetPage,
              rows: _defaultPerPage,
            )
          : await gateway.serviceHallList(
              currentPage: targetPage,
              perPageNum: _defaultPerPage,
              keyword: keyword.isEmpty ? null : keyword,
              roleCode: _selectedRoleCode,
              handlingModeCode: _selectedHandlingModeCode,
              departmentCode: _selectedDepartmentCode,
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
      _searchTips = const <Map<String, dynamic>>[];
    });
    unawaited(_loadServiceList(reset: true));
  }

  Future<void> _fetchSearchTips(String rawQuery) async {
    final query = rawQuery.trim();
    final generation = ++_tipsGeneration;
    try {
      final gateway = await ref.read(thuKitInfoPortalProvider.future);
      final tips = await gateway.serviceSearchTips(query);
      if (!mounted || generation != _tipsGeneration) return;
      setState(() => _searchTips = tips);
    } on Object {
      // Autocomplete tips are best-effort.
    }
  }

  void _selectDepartment(String? departmentCode) {
    if (_selectedDepartmentCode == departmentCode) return;
    setState(() => _selectedDepartmentCode = departmentCode);
    unawaited(_loadServiceList(reset: true));
  }

  void _clearSearch() {
    _searchController.clear();
    if (_searchFocusNode.hasFocus) {
      unawaited(_fetchSearchTips(''));
    }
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

  Future<void> _recordDetailLogSilently(
    String sxid, {
    String? url,
    String? reqtype,
  }) async {
    final trimmedSxid = sxid.trim();
    if (trimmedSxid.isEmpty) return;
    try {
      final gateway = await ref.read(thuKitInfoPortalProvider.future);
      if (gateway is! ClientInfoPortalGateway) return;
      final client = await ref.read(thuKitClientProvider.future);
      await client.infoPortal.recordServiceHallDetailLog(
        trimmedSxid,
        url: url?.trim().isNotEmpty == true ? url!.trim() : null,
        reqtype: reqtype,
      );
    } on Object {
      // Telemetry log is strictly best-effort and must never block navigation.
    }
  }

  Future<void> _openGuide(InfoServiceHallItem item) async {
    final sxid = item.sxid.trim();
    if (sxid.isEmpty || _openingGuideIds.contains(sxid)) return;
    setState(() => _openingGuideIds.add(sxid));
    unawaited(
      _recordDetailLogSilently(sxid, url: item.detailUrl, reqtype: 'detail'),
    );
    try {
      InfoServiceHallDetail? nativeDetail;
      try {
        final gateway = await ref.read(thuKitInfoPortalProvider.future);
        nativeDetail = await gateway.serviceHallDetail(sxid);
      } catch (_) {
        nativeDetail = null;
      }
      if (!mounted) return;
      if (nativeDetail != null) {
        await _showServiceDetailDialog(item, nativeDetail);
        return;
      }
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

  Future<void> _showServiceDetailDialog(
    InfoServiceHallItem item,
    InfoServiceHallDetail detail,
  ) async {
    await showThudoDialog<void>(
      context: context,
      builder: (dialogContext) => _ServiceHallDetailDialog(
        item: item,
        detail: detail,
        normalizePortalUrl: _normalizePortalUrl,
        onOpenWebView: ({required title, required url, subtitle}) =>
            _openWebView(title: title, url: url, subtitle: subtitle),
        onOpenApply: (overrideAppId) =>
            _openApply(item, overrideAppId: overrideAppId),
      ),
    );
  }

  Future<void> _openApply(
    InfoServiceHallItem item, {
    String? overrideAppId,
  }) async {
    final appId = (overrideAppId ?? item.appId)?.trim() ?? '';
    if (appId.isEmpty || _openingApplyIds.contains(item.sxid)) return;
    setState(() => _openingApplyIds.add(item.sxid));
    unawaited(
      _recordDetailLogSilently(
        item.sxid,
        url: item.detailUrl,
        reqtype: 'apply',
      ),
    );
    try {
      String? targetUrl;
      try {
        final gateway = await ref.read(thuKitInfoPortalProvider.future);
        final client = gateway is ClientInfoPortalGateway
            ? await ref.read(thuKitClientProvider.future)
            : null;
        if (client != null) {
          final launch = await client.infoPortal.resolveServiceHallOnlineLaunch(
            appId,
          );
          final candidate = (launch.roamingUrl?.trim().isNotEmpty == true)
              ? launch.roamingUrl!
              : (launch.nextUrl?.trim().isNotEmpty == true)
              ? launch.nextUrl!
              : (launch.introUrl?.trim().isNotEmpty == true)
              ? launch.introUrl!
              : '';
          targetUrl = _normalizePortalUrl(candidate);
        }
      } on Object {
        targetUrl = null;
      }
      targetUrl ??= CampusWebViewRegistry.infoRoamingUrl(appId);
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
              constraints: const BoxConstraints(maxWidth: 1440),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 6),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _ServiceHallStatsBar(countState: countState),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        ThudoFilterPill(
                          label: '全部事项',
                          icon: Icons.list_alt_rounded,
                          selected: _viewIndex == 0,
                          expand: false,
                          onPressed: () {
                            if (_viewIndex != 0) {
                              setState(() => _viewIndex = 0);
                            }
                          },
                        ),
                        ThudoFilterPill(
                          label: '常用服务',
                          icon: Icons.bolt_rounded,
                          selected: _viewIndex == 1,
                          expand: false,
                          onPressed: () {
                            if (_viewIndex != 1) {
                              setState(() => _viewIndex = 1);
                            }
                          },
                        ),
                        ThudoFilterPill(
                          label: '收藏服务',
                          icon: Icons.star_outline_rounded,
                          selected: _viewIndex == 2,
                          expand: false,
                          onPressed: () {
                            if (_viewIndex != 2) {
                              setState(() => _viewIndex = 2);
                            }
                          },
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
          Expanded(
            child: switch (_viewIndex) {
              1 => _buildCollectionTab(
                context,
                provider: infoServiceHallCommonListProvider,
                loadingLabel: '正在加载常用服务…',
                emptyTitle: '暂无常用服务',
                emptySubtitle: '师生综合服务大厅暂未返回常用办事事项',
              ),
              2 => _buildCollectionTab(
                context,
                provider: infoServiceHallFavoritesListProvider,
                loadingLabel: '正在加载收藏服务…',
                emptyTitle: '暂无收藏服务',
                emptySubtitle: '在信息门户服务大厅收藏的事项会同步显示在这里',
              ),
              _ => _buildAllServicesTab(context),
            },
          ),
        ],
      ),
    );
  }

  Widget _buildAllServicesTab(BuildContext context) {
    final initCodesState = ref.watch(infoServiceHallInitCodesProvider);
    final departments =
        ref.watch(infoServiceDepartmentsProvider).value ??
        const <Map<String, dynamic>>[];
    final notices =
        ref.watch(infoServiceHallNoticesProvider).value ??
        const <Map<String, dynamic>>[];
    final colors = ThudoColors.of(context);
    final hasMore = _currentPage < _totalPages;

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1440),
        child: NotificationListener<ScrollNotification>(
          onNotification: (notification) {
            if (hasMore &&
                !_loadingList &&
                !_loadingMore &&
                notification.metrics.maxScrollExtent > 0 &&
                notification.metrics.pixels >=
                    notification.metrics.maxScrollExtent - 240) {
              unawaited(_loadServiceList(reset: false));
            }
            return false;
          },
          child: RefreshIndicator(
            onRefresh: () => _loadServiceList(reset: true),
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(20, 10, 20, 28),
              children: [
                ThudoFixedProgressSlot(
                  active: _loadingList && _items.isNotEmpty,
                ),
                const SizedBox(height: 4),
              ThudoSurface(
                padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: ThudoTextField(
                          key: const Key('info_service_hall_search_field'),
                          controller: _searchController,
                          focusNode: _searchFocusNode,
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
                          onChanged: (value) {
                            setState(() {});
                            _tipsDebounce?.cancel();
                            if (_searchController.value.composing.isValid) {
                              return;
                            }
                            if (value.trim().isEmpty) {
                              unawaited(_fetchSearchTips(''));
                              return;
                            }
                            _tipsDebounce = Timer(
                              const Duration(milliseconds: 280),
                              () => unawaited(_fetchSearchTips(value)),
                            );
                          },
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
                  if (_searchTips.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    _buildSearchTipsPanel(context),
                  ],
                  initCodesState.maybeWhen(
                    data: (codes) => _buildFilterPills(context, codes),
                    orElse: () => const SizedBox.shrink(),
                  ),
                  if (departments.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Icon(
                          Icons.apartment_rounded,
                          size: 14,
                          color: colors.muted,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          '责任部门（${departments.length}）',
                          style: Theme.of(context).textTheme.labelSmall
                              ?.copyWith(color: colors.muted),
                        ),
                        const Spacer(),
                        if (departments.length > 10)
                          TextButton(
                            onPressed: () => setState(
                              () =>
                                  _deptFiltersExpanded = !_deptFiltersExpanded,
                            ),
                            child: Text(
                              _deptFiltersExpanded ? '收起' : '展开全部',
                              style: Theme.of(context).textTheme.labelSmall,
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    if (_deptFiltersExpanded)
                      Wrap(
                        key: const Key('info_service_hall_dept_filters'),
                        spacing: 6,
                        runSpacing: 6,
                        children: _buildDepartmentChips(departments),
                      )
                    else
                      SingleChildScrollView(
                        key: const Key('info_service_hall_dept_filters'),
                        scrollDirection: Axis.horizontal,
                        child: Row(
                          children: [
                            for (final (idx, chip) in _buildDepartmentChips(
                              departments.take(10).toList(growable: false),
                            ).indexed) ...[
                              if (idx > 0) const SizedBox(width: 6),
                              chip,
                            ],
                          ],
                        ),
                      ),
                  ],
                ],
              ),
            ),
            if (notices.isNotEmpty) ...[
              const SizedBox(height: 12),
              ThudoSurface(
                key: const Key('info_service_hall_notices_section'),
                tone: ThudoSurfaceTone.subtle,
                padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(
                          Icons.campaign_outlined,
                          size: 16,
                          color: colors.primary,
                        ),
                        const SizedBox(width: 6),
                        Text(
                          '大厅公告',
                          style: Theme.of(context).textTheme.titleSmall
                              ?.copyWith(
                                fontWeight: FontWeight.w700,
                                color: colors.ink,
                              ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    for (final notice in notices.take(5))
                      Builder(
                        builder: (context) {
                          final parsedNotice = extractServiceHallNoticeFields(
                            notice,
                          );
                          final title = parsedNotice.title;
                          final time = parsedNotice.time;
                          final url = parsedNotice.url;
                          if (title.isEmpty) return const SizedBox.shrink();
                          return InkWell(
                            borderRadius: BorderRadius.circular(8),
                            onTap: url.isEmpty
                                ? null
                                : () => unawaited(
                                    _openWebView(
                                      title: title,
                                      url: url,
                                      subtitle: '师生综合服务大厅公告',
                                    ),
                                  ),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(vertical: 4),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      title,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: Theme.of(
                                        context,
                                      ).textTheme.bodySmall,
                                    ),
                                  ),
                                  if (time.isNotEmpty) ...[
                                    const SizedBox(width: 8),
                                    Text(
                                      time,
                                      style: Theme.of(context)
                                          .textTheme
                                          .labelSmall
                                          ?.copyWith(color: colors.muted),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          );
                        },
                      ),
                  ],
                ),
              ),
            ],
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
            if (_loadingList && _items.isEmpty)
              const ThudoListSkeleton(itemCount: 5, showLeadingAccent: true)
            else if (_listError != null && _items.isEmpty)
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
              Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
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
                      if (i != _items.length - 1) const SizedBox(height: 8),
                    ],
                  ],
                ),
              if (hasMore) ...[
                const SizedBox(height: 12),
                Center(
                  child: ThudoButton(
                    key: const Key('info_service_hall_load_more_button'),
                    variant: FButtonVariant.outline,
                    size: FButtonSizeVariant.sm,
                    mainAxisSize: MainAxisSize.min,
                    loading: _loadingMore,
                    loadingLabel: '正在加载更多…',
                    onPress: _loadingMore
                        ? null
                        : () => _loadServiceList(reset: false),
                    child: const Text('加载更多'),
                  ),
                ),
              ],
            ],
          ],
        ),
          ),
        ),
      ),
    );
  }

  Widget _buildSearchTipsPanel(BuildContext context) {
    final colors = ThudoColors.of(context);
    final theme = Theme.of(context);
    const tipLabelKeys = <String>[
      'text',
      'name',
      'title',
      'sxmc',
      'keyword',
      'label',
    ];
    final hotTips = <String>[];
    final recentTips = <String>[];
    final commonTips = <String>[];
    final otherTips = <String>[];

    for (final tip in _searchTips) {
      final label = _pickServiceMapText(tip, tipLabelKeys);
      if (label.isEmpty) continue;
      final category = _pickServiceMapText(tip, const ['category', 'type'])
          .toLowerCase();
      switch (category) {
        case 'djcs':
          hotTips.add(label);
        case 'zjss':
          recentTips.add(label);
        case 'cyfw':
          commonTips.add(label);
        default:
          otherTips.add(label);
      }
    }

    final hasGroupedTips =
        hotTips.isNotEmpty || recentTips.isNotEmpty || commonTips.isNotEmpty;
    if (!hasGroupedTips) {
      return Wrap(
        key: const Key('info_service_hall_search_tips'),
        spacing: 6,
        runSpacing: 6,
        children: [
          for (final label in otherTips.take(8))
            ThudoFilterPill(
              label: label,
              icon: Icons.search_rounded,
              selected: false,
              expand: false,
              onPressed: () {
                _searchController.text = label;
                _submitSearch();
              },
            ),
        ],
      );
    }

    Widget buildGroup({
      required String title,
      required IconData icon,
      required List<String> labels,
    }) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 13, color: colors.muted),
              const SizedBox(width: 4),
              Text(
                title,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: colors.muted,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final label in labels.take(6))
                ThudoFilterPill(
                  label: label,
                  icon: icon,
                  selected: false,
                  expand: false,
                  onPressed: () {
                    _searchController.text = label;
                    _submitSearch();
                  },
                ),
            ],
          ),
        ],
      );
    }

    final groups = <Widget>[
      if (hotTips.isNotEmpty)
        buildGroup(
          title: '大家常搜',
          icon: Icons.local_fire_department_outlined,
          labels: hotTips,
        ),
      if (recentTips.isNotEmpty)
        buildGroup(
          title: '最近搜索',
          icon: Icons.history_rounded,
          labels: recentTips,
        ),
      if (commonTips.isNotEmpty)
        buildGroup(
          title: '常用服务',
          icon: Icons.bolt_rounded,
          labels: commonTips,
        ),
      if (otherTips.isNotEmpty)
        buildGroup(
          title: '推荐搜索',
          icon: Icons.search_rounded,
          labels: otherTips,
        ),
    ];

    return Column(
      key: const Key('info_service_hall_search_tips'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < groups.length; i++) ...[
          if (i > 0) const SizedBox(height: 8),
          groups[i],
        ],
      ],
    );
  }

  List<Widget> _buildDepartmentChips(List<Map<String, dynamic>> departments) {
    final userProfile = ref.watch(infoUserProfileProvider).value;
    final myUnitCode = userProfile?.unitCode?.trim() ?? '';
    final myUnitName = userProfile?.unitName?.trim() ?? '';
    final entries = <({String filterKey, String code, String name})>[];
    for (final dept in departments) {
      final code = _pickServiceMapText(dept, const [
        'code',
        'id',
        'dwh',
        'orgId',
        'bmId',
        'value',
      ]);
      final name = _pickServiceMapText(dept, const [
        'name',
        'mc',
        'dwmc',
        'orgName',
        'label',
      ]);
      if (name.isEmpty) continue;
      entries.add((
        filterKey: code.isNotEmpty ? code : name,
        code: code,
        name: name,
      ));
    }
    final myDept = (myUnitCode.isNotEmpty || myUnitName.isNotEmpty)
        ? entries
              .where(
                (e) =>
                    (myUnitCode.isNotEmpty && e.code == myUnitCode) ||
                    (myUnitName.isNotEmpty &&
                        (e.name == myUnitName || e.name.contains(myUnitName))),
              )
              .firstOrNull
        : null;

    final chips = <Widget>[
      ThudoFilterPill(
        key: const Key('info_service_hall_dept_chip_all'),
        label: '全部部门',
        selected: _selectedDepartmentCode == null,
        expand: false,
        onPressed: () => _selectDepartment(null),
      ),
      if (myDept != null)
        ThudoFilterPill(
          key: const Key('info_service_hall_my_dept_chip'),
          label: '我的院系 · ${myDept.name}',
          icon: Icons.school_outlined,
          selected: _selectedDepartmentCode == myDept.filterKey,
          expand: false,
          onPressed: () => _selectDepartment(
            _selectedDepartmentCode == myDept.filterKey
                ? null
                : myDept.filterKey,
          ),
        ),
    ];
    for (final entry in entries) {
      if (myDept != null && entry.filterKey == myDept.filterKey) continue;
      chips.add(
        ThudoFilterPill(
          key: Key('info_service_hall_dept_chip_${entry.filterKey}'),
          label: entry.name,
          selected: _selectedDepartmentCode == entry.filterKey,
          expand: false,
          onPressed: () => _selectDepartment(
            _selectedDepartmentCode == entry.filterKey ? null : entry.filterKey,
          ),
        ),
      );
    }
    return chips;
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

    final studentRoles = codes.roles
        .where((role) {
          final code = role.code.trim().toLowerCase();
          final name = role.name.trim();
          if (code == 'faculty' || code == 'postdoc' || code == 'teacher') {
            return false;
          }
          if (name.contains('教职工') ||
              name.contains('教师') ||
              name.contains('教工') ||
              name.contains('博士后')) {
            return false;
          }
          return true;
        })
        .toList(growable: false);
    final hasStudentRoles = studentRoles.isNotEmpty;
    if (!hasStudentRoles && !hasModes) {
      return const SizedBox.shrink();
    }

    final userProfile = ref.watch(infoUserProfileProvider).value;
    final myRole = (() {
      if (!hasStudentRoles || userProfile == null) return null;
      final stageKey = userProfile.academicStage?.trim().toLowerCase() ?? '';
      final stageLabel = userProfile.displayAcademicStage?.trim() ?? '';
      final candidateTerms = switch (stageKey) {
        'graduate' => const <String>['研究生', '硕', '博', '学生'],
        'undergraduate' => const <String>['本科生', '本科', '学生'],
        _ => stageLabel.isNotEmpty ? <String>[stageLabel] : const <String>[],
      };
      for (final term in candidateTerms) {
        final match = studentRoles
            .where((r) => r.name.contains(term))
            .firstOrNull;
        if (match != null) return match;
      }
      return null;
    })();

    final activeFilterCount =
        (_selectedRoleCode != null ? 1 : 0) +
        (_selectedHandlingModeCode != null ? 1 : 0);
    final selectedModeName = _selectedHandlingModeCode == null
        ? null
        : codes.handlingModes
              .where((m) => m.code == _selectedHandlingModeCode)
              .map((m) => m.name)
              .firstOrNull;
    final showModeRow =
        hasModes && (_modeFiltersExpanded || _selectedHandlingModeCode != null);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 8),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            if (hasStudentRoles) ...[
              ThudoFilterPill(
                label: '全部对象',
                selected: _selectedRoleCode == null,
                expand: false,
                onPressed: () => _selectRole(null),
              ),
              if (myRole != null)
                ThudoFilterPill(
                  key: const Key('info_service_hall_my_role_pill'),
                  label: '与我相关 · ${myRole.name}',
                  icon: Icons.person_outline_rounded,
                  selected: _selectedRoleCode == myRole.code,
                  expand: false,
                  onPressed: () => _selectRole(
                    _selectedRoleCode == myRole.code ? null : myRole.code,
                  ),
                ),
              for (final role in studentRoles)
                if (myRole == null || role.code != myRole.code)
                  ThudoFilterPill(
                    key: Key('info_service_hall_role_${role.code}'),
                    label: role.name,
                    selected: _selectedRoleCode == role.code,
                    expand: false,
                    onPressed: () => _selectRole(
                      _selectedRoleCode == role.code ? null : role.code,
                    ),
                  ),
            ],
            if (hasModes)
              ThudoFilterPill(
                key: const Key('info_service_hall_mode_toggle_pill'),
                label: selectedModeName != null
                    ? '方式：$selectedModeName'
                    : activeFilterCount > 0
                    ? '办理方式 · $activeFilterCount'
                    : '办理方式',
                icon: showModeRow
                    ? Icons.expand_less_rounded
                    : Icons.tune_rounded,
                selected:
                    _modeFiltersExpanded || _selectedHandlingModeCode != null,
                expand: false,
                onPressed: () {
                  setState(() {
                    _modeFiltersExpanded = !_modeFiltersExpanded;
                  });
                },
              ),
          ],
        ),
        ThudoCollapsibleSection(
          expanded: showModeRow,
          child: Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                ThudoFilterPill(
                  label: '全部办理方式',
                  selected: _selectedHandlingModeCode == null,
                  expand: false,
                  onPressed: () => _selectHandlingMode(null),
                ),
                for (final mode in codes.handlingModes)
                  ThudoFilterPill(
                    key: Key('info_service_hall_mode_${mode.code}'),
                    label: mode.name,
                    selected: _selectedHandlingModeCode == mode.code,
                    expand: false,
                    onPressed: () => _selectHandlingMode(
                      _selectedHandlingModeCode == mode.code ? null : mode.code,
                    ),
                  ),
              ],
            ),
          ),
        ),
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
        constraints: const BoxConstraints(maxWidth: 1440),
        child: RefreshIndicator(
          onRefresh: () async {
            ref.invalidate(provider);
            await ref.read(provider.future).catchError((_) => const <InfoServiceHallItem>[]);
          },
          child: Column(
            children: [
              ThudoFixedProgressSlot(
                active: state.isLoading && state.hasValue,
              ),
              Expanded(
                child: state.when(
                  skipLoadingOnRefresh: true,
                  skipLoadingOnReload: true,
                  loading: () => ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
                    children: const [
                      ThudoListSkeleton(itemCount: 5, showLeadingAccent: true),
                    ],
                  ),
                  error: (error, _) => ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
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
                        physics: const AlwaysScrollableScrollPhysics(),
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
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(20, 10, 20, 28),
                itemCount: items.length,
                separatorBuilder: (_, _) => const SizedBox(height: 8),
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
            ],
          ),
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
      padding: const EdgeInsets.fromLTRB(14, 7, 14, 7),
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
            height: 16,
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
            height: 16,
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
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 6),
      child: Wrap(
        alignment: WrapAlignment.center,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 5,
        runSpacing: 2,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (showPulse) ...[
                ThudoPulseDot(color: accentColor, size: 5),
                const SizedBox(width: 4),
              ],
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(
                  context,
                ).textTheme.labelSmall?.copyWith(color: colors.muted),
              ),
            ],
          ),
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.labelLarge?.copyWith(
              fontWeight: FontWeight.w700,
              color: accentColor,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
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
    final windowBadges = _parseWindowBadgesFromLocation(windowLocation);
    final handlingStatus = _resolveHandlingStatus(item.status);
    final isEntryDisabled = handlingStatus?.code == 'entry_disabled';
    final isOnline =
        !isEntryDisabled &&
        (onOpenApply != null ||
            handlingMode.contains('线上') ||
            handlingMode.contains('网上') ||
            handlingMode.contains('在线'));
    final accentColor = isEntryDisabled
        ? tokens.warning
        : isOnline
        ? tokens.success
        : colors.primary;

    return overview.ThudoSurface(
      key: Key('info_service_hall_item_${item.sxid}'),
      leadingAccentColor: accentColor,
      padding: const EdgeInsets.fromLTRB(14, 10, 12, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              if (isOnline)
                Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: ThudoPulseDot(
                    color: tokens.success,
                    size: 6,
                    animate: false,
                  ),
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
              if (handlingStatus != null) ...[
                const SizedBox(width: 8),
                ThudoStatusPill(
                  icon: handlingStatus.icon,
                  label: handlingStatus.label,
                  tone: handlingStatus.tone,
                  compact: true,
                ),
              ],
              if (handlingMode.isNotEmpty) ...[
                const SizedBox(width: 6),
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
              ] else if (isOnline && handlingStatus == null) ...[
                const SizedBox(width: 8),
                const ThudoStatusPill(
                  icon: Icons.bolt_rounded,
                  label: '在线办理',
                  tone: ThudoStatusTone.success,
                  compact: true,
                ),
              ],
            ],
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              if (department.isNotEmpty)
                ThudoStatusPill(
                  icon: Icons.apartment_outlined,
                  label: department,
                  tone: ThudoStatusTone.primary,
                  compact: true,
                ),
              if (windowBadges.isNotEmpty)
                for (final badge in windowBadges) _WindowBadgeChip(badge: badge)
              else if (windowLocation.isNotEmpty)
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
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerRight,
            child: Wrap(
              alignment: WrapAlignment.end,
              spacing: 8,
              runSpacing: 6,
              children: [
                ThudoButton(
                  key: Key('info_service_hall_guide_${item.sxid}'),
                  variant: FButtonVariant.outline,
                  size: FButtonSizeVariant.xs,
                  mainAxisSize: MainAxisSize.min,
                  loading: openingGuide,
                  loadingLabel: '打开中…',
                  onPress: openingGuide ? null : onOpenGuide,
                  prefix: const Icon(Icons.menu_book_outlined, size: 14),
                  child: const Text('办事指南'),
                ),
                if (onOpenApply != null)
                  ThudoButton(
                    key: Key('info_service_hall_apply_${item.sxid}'),
                    variant: isEntryDisabled
                        ? FButtonVariant.outline
                        : FButtonVariant.primary,
                    size: FButtonSizeVariant.xs,
                    mainAxisSize: MainAxisSize.min,
                    loading: openingApply,
                    loadingLabel: '跳转中…',
                    onPress: (openingApply || isEntryDisabled)
                        ? null
                        : onOpenApply,
                    prefix: Icon(
                      isEntryDisabled
                          ? Icons.pause_circle_outline_rounded
                          : Icons.open_in_new_rounded,
                      size: 14,
                    ),
                    child: Text(isEntryDisabled ? '入口暂停' : '立即办理'),
                  ),
              ],
            ),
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
  });

  final IconData icon;
  final String title;
  final String? subtitle;

  @override
  Widget build(BuildContext context) {
    final colors = ThudoColors.of(context);
    return ThudoSurface(
      padding: const EdgeInsets.all(24),
      child: Column(
        children: [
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


String _pickServiceMapText(Map<String, dynamic> map, List<String> keys) {
  for (final key in keys) {
    final value = map[key];
    if (value is String && value.trim().isNotEmpty) {
      return value.trim();
    }
    if (value is num) {
      return value.toString();
    }
  }
  return '';
}

({String title, String time, String url}) extractServiceHallNoticeFields(
  Map<String, dynamic> notice,
) {
  return (
    title: _pickServiceMapText(notice, const ['title', 'bt', 'name']),
    time: _pickServiceMapText(notice, const [
      'published_at',
      'time',
      'fbsj',
      'date',
      'createTime',
    ]),
    url: _pickServiceMapText(notice, const ['url', 'link', 'href']),
  );
}

class _HandlingStatusInfo {
  const _HandlingStatusInfo({
    required this.code,
    required this.label,
    required this.tone,
    required this.icon,
  });

  final String code;
  final String label;
  final ThudoStatusTone tone;
  final IconData icon;
}

_HandlingStatusInfo? _resolveHandlingStatus(String? rawStatus) {
  final normalized = rawStatus?.trim().toLowerCase() ?? '';
  if (normalized.isEmpty || normalized == 'null') return null;
  return switch (normalized) {
    '1' || 'guide_only' || 'guideonly' => const _HandlingStatusInfo(
      code: 'guide_only',
      label: '仅指南',
      tone: ThudoStatusTone.neutral,
      icon: Icons.menu_book_outlined,
    ),
    '2' || 'entry_disabled' || 'entrydisabled' => const _HandlingStatusInfo(
      code: 'entry_disabled',
      label: '入口暂停',
      tone: ThudoStatusTone.warning,
      icon: Icons.pause_circle_outline_rounded,
    ),
    '3' || 'available' => const _HandlingStatusInfo(
      code: 'available',
      label: '可立即办理',
      tone: ThudoStatusTone.success,
      icon: Icons.check_circle_outline_rounded,
    ),
    _ => null,
  };
}

List<ServiceHallWindowBadge> _parseWindowBadgesFromLocation(String? raw) {
  final text = raw?.trim() ?? '';
  if (text.isEmpty || !text.contains('&')) {
    return const <ServiceHallWindowBadge>[];
  }
  final unescaped = text.replaceAll('&amp;', '&');
  final regex = RegExp(r'([^&、,，;；/\s][^&、,，;；/]*)&([^&]+)&');
  final badges = <ServiceHallWindowBadge>[];
  for (final match in regex.allMatches(unescaped)) {
    final area = match.group(1)?.trim() ?? '';
    final code = match.group(2)?.trim() ?? '';
    if (area.isNotEmpty || code.isNotEmpty) {
      badges.add(
        ServiceHallWindowBadge(
          area: area.isNotEmpty ? area : '窗口',
          windowCode: code.isNotEmpty ? code : null,
        ),
      );
    }
  }
  return badges;
}

String _formatGuideHtml(String rawHtml) {
  var text = rawHtml
      .replaceAll(RegExp(r'<script[^>]*>[\s\S]*?</script>', caseSensitive: false), '')
      .replaceAll(RegExp(r'<style[^>]*>[\s\S]*?</style>', caseSensitive: false), '')
      .replaceAll(RegExp(r'<br\s*/?>', caseSensitive: false), '\n')
      .replaceAll(RegExp(r'</(p|div|tr|h[1-6]|section|article)>', caseSensitive: false), '\n')
      .replaceAll(RegExp(r'<li[^>]*>', caseSensitive: false), '• ')
      .replaceAll(RegExp(r'</li>', caseSensitive: false), '\n')
      .replaceAll(RegExp(r'</t[dh]>', caseSensitive: false), '  ')
      .replaceAll(RegExp(r'<[^>]+>'), '');

  text = text
      .replaceAll('&nbsp;', ' ')
      .replaceAll('&amp;', '&')
      .replaceAll('&lt;', '<')
      .replaceAll('&gt;', '>')
      .replaceAll('&quot;', '"')
      .replaceAll('&#39;', "'")
      .replaceAll('&ldquo;', '“')
      .replaceAll('&rdquo;', '”')
      .replaceAll('&mdash;', '—')
      .replaceAll('&middot;', '·')
      .replaceAllMapped(RegExp(r'&#(\d+);'), (m) {
        final code = int.tryParse(m.group(1) ?? '');
        return code != null ? String.fromCharCode(code) : m.group(0)!;
      });

  final lines = text
      .split('\n')
      .map((line) => line.replaceAll(RegExp(r'[ \t]+'), ' ').trim())
      .toList(growable: false);
  final buffer = StringBuffer();
  var previousEmpty = true;
  for (final line in lines) {
    if (line.isEmpty) {
      if (!previousEmpty) {
        buffer.writeln();
        previousEmpty = true;
      }
    } else {
      buffer.writeln(line);
      previousEmpty = false;
    }
  }
  return buffer.toString().trim();
}

class _WindowBadgeChip extends StatelessWidget {
  const _WindowBadgeChip({required this.badge});

  final ServiceHallWindowBadge badge;

  @override
  Widget build(BuildContext context) {
    final colors = ThudoColors.of(context);
    final theme = Theme.of(context);
    final area = badge.area.trim();
    final windowCode = badge.windowCode?.trim() ?? '';

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: colors.surfaceSubtle,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: colors.border.withValues(alpha: 0.9)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.storefront_outlined, size: 12, color: colors.primary),
          const SizedBox(width: 4),
          if (area.isNotEmpty)
            Text(
              area,
              style: theme.textTheme.labelSmall?.copyWith(
                color: colors.ink,
                fontWeight: FontWeight.w500,
              ),
            ),
          if (area.isNotEmpty && windowCode.isNotEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: Text(
                '·',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: colors.muted,
                ),
              ),
            ),
          if (windowCode.isNotEmpty)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 0.5),
              decoration: BoxDecoration(
                color: colors.primary.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(4),
              ),
              child: Text(
                windowCode,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: colors.primary,
                  fontWeight: FontWeight.w700,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _FeedbackOption {
  const _FeedbackOption({
    required this.value,
    required this.label,
    required this.icon,
  });

  final String value;
  final String label;
  final IconData icon;
}

const List<_FeedbackOption> _kFeedbackOptions = <_FeedbackOption>[
  _FeedbackOption(
    value: 'good',
    label: '非常满意',
    icon: Icons.sentiment_very_satisfied_rounded,
  ),
  _FeedbackOption(
    value: 'okay',
    label: '基本满意',
    icon: Icons.sentiment_satisfied_rounded,
  ),
  _FeedbackOption(
    value: 'complex',
    label: '流程较复杂',
    icon: Icons.account_tree_outlined,
  ),
  _FeedbackOption(
    value: 'improve',
    label: '有待改进',
    icon: Icons.build_outlined,
  ),
  _FeedbackOption(
    value: 'other',
    label: '其他建议',
    icon: Icons.chat_bubble_outline_rounded,
  ),
];

class _ServiceHallDetailDialog extends ConsumerStatefulWidget {
  const _ServiceHallDetailDialog({
    required this.item,
    required this.detail,
    required this.normalizePortalUrl,
    required this.onOpenWebView,
    required this.onOpenApply,
  });

  final InfoServiceHallItem item;
  final InfoServiceHallDetail detail;
  final String? Function(String rawUrl) normalizePortalUrl;
  final Future<void> Function({
    required String title,
    required String url,
    String? subtitle,
  })
  onOpenWebView;
  final Future<void> Function(String? overrideAppId) onOpenApply;

  @override
  ConsumerState<_ServiceHallDetailDialog> createState() =>
      _ServiceHallDetailDialogState();
}

class _ServiceHallDetailDialogState
    extends ConsumerState<_ServiceHallDetailDialog> {
  static const int _maxFeedbackCommentLength = 200;

  late bool _isFavorited;
  bool _togglingFav = false;
  bool _showFullGuide = false;
  final Set<String> _downloadingFileIds = <String>{};

  final TextEditingController _feedbackController = TextEditingController();
  String? _selectedRating;
  bool _submittingFeedback = false;
  bool _feedbackSubmitted = false;

  @override
  void initState() {
    super.initState();
    _isFavorited = widget.detail.isFavorited;
    _showFullGuide =
        widget.detail.steps.isEmpty &&
        (widget.detail.fullGuideHtml?.trim().isNotEmpty == true);
  }

  @override
  void dispose() {
    _feedbackController.dispose();
    super.dispose();
  }

  Future<void> _toggleFavorite() async {
    if (_togglingFav) return;
    final next = !_isFavorited;
    setState(() {
      _togglingFav = true;
      _isFavorited = next;
    });
    try {
      final gateway = await ref.read(thuKitInfoPortalProvider.future);
      await gateway.setServiceHallFavorite(widget.item.sxid, favorite: next);
      ref.invalidate(infoServiceHallFavoritesListProvider);
      if (mounted) {
        showThudoToast(context, next ? '已收藏该服务事项' : '已取消收藏');
      }
    } catch (error) {
      if (mounted) {
        setState(() => _isFavorited = !next);
        showThudoToast(
          context,
          infoPortalFailureMessage(error),
          isError: true,
        );
      }
    } finally {
      if (mounted) {
        setState(() => _togglingFav = false);
      }
    }
  }

  Future<void> _downloadAttachment(InfoServiceHallAttachment attachment) async {
    final fileId = attachment.fileId.trim();
    final key = fileId.isNotEmpty ? fileId : attachment.name;
    if (_downloadingFileIds.contains(key)) return;
    setState(() => _downloadingFileIds.add(key));
    try {
      if (fileId.isNotEmpty) {
        final gateway = await ref.read(thuKitInfoPortalProvider.future);
        final downloaded = await gateway.downloadServiceHallFile(fileId);
        if (!mounted) return;
        final suggestedName =
            downloaded.filename?.trim().isNotEmpty == true
                ? downloaded.filename!.trim()
                : attachment.name.trim().isNotEmpty
                ? attachment.name.trim()
                : 'attachment_$fileId';
        final savePath =
            (await getSaveLocation(suggestedName: suggestedName))?.path;
        if (!mounted) return;
        if (savePath != null && savePath.trim().isNotEmpty) {
          await File(savePath).writeAsBytes(downloaded.bytes, flush: true);
          if (!mounted) return;
          showThudoToast(context, '已保存附件：$suggestedName');
        }
        return;
      }
      final fallbackUrl = widget.normalizePortalUrl(
        attachment.downloadUrl ?? attachment.downloadPath ?? '',
      );
      if (fallbackUrl != null) {
        await widget.onOpenWebView(
          title: attachment.name.isNotEmpty ? attachment.name : '附件下载',
          url: fallbackUrl,
          subtitle: widget.detail.departmentName ?? widget.item.department,
        );
      } else if (mounted) {
        showThudoToast(context, '暂未获取到附件下载链接', isError: true);
      }
    } on Object catch (error) {
      final fallbackUrl = widget.normalizePortalUrl(
        attachment.downloadUrl ?? attachment.downloadPath ?? '',
      );
      if (fallbackUrl != null && mounted) {
        await widget.onOpenWebView(
          title: attachment.name.isNotEmpty ? attachment.name : '附件下载',
          url: fallbackUrl,
          subtitle: widget.detail.departmentName ?? widget.item.department,
        );
      } else if (mounted) {
        showThudoToast(
          context,
          infoPortalFailureMessage(error),
          isError: true,
        );
      }
    } finally {
      if (mounted) {
        setState(() => _downloadingFileIds.remove(key));
      }
    }
  }

  Future<void> _submitFeedback() async {
    final rating = _selectedRating;
    if (rating == null || _submittingFeedback || _feedbackSubmitted) return;
    final comment = _feedbackController.text.trim();
    if (comment.length > _maxFeedbackCommentLength) {
      showThudoToast(context, '补充建议请控制在 200 字以内', isError: true);
      return;
    }
    setState(() => _submittingFeedback = true);
    try {
      final client = await ref.read(thuKitClientProvider.future);
      final sxid = widget.detail.id.trim().isNotEmpty
          ? widget.detail.id.trim()
          : widget.item.sxid.trim();
      await client.infoPortal.submitServiceHallFeedback(
        sxid,
        rating: rating,
        comment: comment.isEmpty ? null : comment,
      );
      if (!mounted) return;
      setState(() => _feedbackSubmitted = true);
      showThudoToast(context, '感谢您的评价与建议');
    } on Object catch (error) {
      if (mounted) {
        showThudoToast(
          context,
          infoPortalFailureMessage(error),
          isError: true,
        );
      }
    } finally {
      if (mounted) {
        setState(() => _submittingFeedback = false);
      }
    }
  }

  Widget _buildSectionTitle(
    BuildContext context,
    String title, {
    IconData? icon,
    Widget? trailing,
  }) {
    final colors = ThudoColors.of(context);
    final theme = Theme.of(context);
    return Row(
      children: [
        if (icon != null) ...[
          Icon(icon, size: 15, color: colors.primary),
          const SizedBox(width: 6),
        ],
        Expanded(
          child: Text(
            title,
            style: theme.textTheme.labelLarge?.copyWith(
              fontWeight: FontWeight.w700,
              color: colors.ink,
            ),
          ),
        ),
        ?trailing,
      ],
    );
  }

  Widget _buildMetaLine(
    BuildContext context, {
    required String label,
    required String value,
    bool strong = false,
    bool tabular = false,
  }) {
    final colors = ThudoColors.of(context);
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Text(
        '$label：$value',
        style: theme.textTheme.bodySmall?.copyWith(
          color: strong ? colors.ink : colors.muted,
          fontWeight: strong ? FontWeight.w600 : null,
          fontFeatures: tabular ? const [FontFeature.tabularFigures()] : null,
        ),
      ),
    );
  }

  Widget _buildAttachmentRow(
    BuildContext context,
    InfoServiceHallAttachment attachment,
  ) {
    final colors = ThudoColors.of(context);
    final theme = Theme.of(context);
    final kind = attachment.kind?.trim().toLowerCase() ?? '';
    final externalUrl = widget.normalizePortalUrl(attachment.externalUrl ?? '');
    final previewUrl = widget.normalizePortalUrl(attachment.previewUrl ?? '');
    final downloadUrl = widget.normalizePortalUrl(
      attachment.downloadUrl ?? attachment.downloadPath ?? '',
    );
    final fileId = attachment.fileId.trim();
    final isOnlineLink =
        kind == 'online_link' ||
        kind == '1' ||
        (externalUrl != null && fileId.isEmpty);
    final downloadKey = fileId.isNotEmpty ? fileId : attachment.name;
    final downloading = _downloadingFileIds.contains(downloadKey);
    final subtitle = widget.detail.departmentName ?? widget.item.department;

    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: ThudoSurface(
        tone: ThudoSurfaceTone.subtle,
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        child: Row(
          children: [
            Icon(
              isOnlineLink
                  ? Icons.link_rounded
                  : Icons.description_outlined,
              size: 16,
              color: colors.primary,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    attachment.name.isNotEmpty ? attachment.name : '未命名附件',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colors.ink,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  Text(
                    isOnlineLink ? '在线外链' : '实体文件',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: colors.muted,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Wrap(
              spacing: 6,
              runSpacing: 4,
              children: [
                if (isOnlineLink)
                  if ((externalUrl ?? downloadUrl) != null)
                    ThudoButton(
                      variant: FButtonVariant.outline,
                      size: FButtonSizeVariant.xs,
                      mainAxisSize: MainAxisSize.min,
                      onPress: () => unawaited(
                        widget.onOpenWebView(
                          title: attachment.name.isNotEmpty
                              ? attachment.name
                              : '在线链接',
                          url: (externalUrl ?? downloadUrl)!,
                          subtitle: subtitle,
                        ),
                      ),
                      prefix: const Icon(Icons.open_in_new_rounded, size: 13),
                      child: const Text('打开链接'),
                    )
                  else
                    const SizedBox.shrink()
                else ...[
                  if (previewUrl != null)
                    ThudoButton(
                      variant: FButtonVariant.outline,
                      size: FButtonSizeVariant.xs,
                      mainAxisSize: MainAxisSize.min,
                      onPress: () => unawaited(
                        widget.onOpenWebView(
                          title: attachment.name.isNotEmpty
                              ? '${attachment.name} · 预览'
                              : '附件预览',
                          url: previewUrl,
                          subtitle: subtitle,
                        ),
                      ),
                      prefix: const Icon(Icons.visibility_outlined, size: 13),
                      child: const Text('在线预览'),
                    ),
                  if (fileId.isNotEmpty || downloadUrl != null)
                    ThudoButton(
                      variant: FButtonVariant.outline,
                      size: FButtonSizeVariant.xs,
                      mainAxisSize: MainAxisSize.min,
                      loading: downloading,
                      loadingLabel: '下载中…',
                      onPress: downloading
                          ? null
                          : () => unawaited(_downloadAttachment(attachment)),
                      prefix: const Icon(Icons.download_rounded, size: 13),
                      child: const Text('下载'),
                    ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final detail = widget.detail;
    final item = widget.item;
    final colors = ThudoColors.of(context);
    final tokens = ThudoThemeExtension.of(context);
    final theme = Theme.of(context);
    final screenSize = MediaQuery.sizeOf(context);
    final dialogMaxWidth = (screenSize.width - 32).clamp(300.0, 680.0);
    final dialogMinWidth = (screenSize.width - 32).clamp(280.0, 340.0);
    final bodyMaxHeight = (screenSize.height * 0.68).clamp(260.0, 580.0);

    final handlingStatus = _resolveHandlingStatus(
      detail.handlingStatus ?? item.status,
    );
    final isEntryDisabled = handlingStatus?.code == 'entry_disabled';
    final windowBadges = detail.windowBadges.isNotEmpty
        ? detail.windowBadges
        : _parseWindowBadgesFromLocation(
            detail.contactLocation ?? item.windowLocation,
          );

    final fullGuideText = detail.fullGuideHtml?.trim().isNotEmpty == true
        ? _formatGuideHtml(detail.fullGuideHtml!)
        : '';
    final hasSteps = detail.steps.isNotEmpty;
    final hasFullGuide = fullGuideText.isNotEmpty;

    final materialTemplates = <InfoServiceHallAttachment>[];
    final referenceDocs = <InfoServiceHallAttachment>[];
    final otherAttachments = <InfoServiceHallAttachment>[];
    for (final att in detail.attachments) {
      final cat = att.category?.trim().toLowerCase() ?? '';
      if (cat == 'material_template' || cat == '1') {
        materialTemplates.add(att);
      } else if (cat == 'reference_document' || cat == '2') {
        referenceDocs.add(att);
      } else {
        otherAttachments.add(att);
      }
    }

    final effectiveAppId = (detail.appId?.trim().isNotEmpty == true)
        ? detail.appId!.trim()
        : (item.appId?.trim() ?? '');
    final webUrl = widget.normalizePortalUrl(
      detail.detailUrl ?? detail.onlineUrl ?? item.detailUrl,
    );
    final commentLength = _feedbackController.text.length;
    final commentOverLimit = commentLength > _maxFeedbackCommentLength;

    return ThudoDialog(
      title: Text(detail.title.isNotEmpty ? detail.title : item.name),
      subtitle: detail.departmentName != null &&
              detail.departmentName!.trim().isNotEmpty
          ? Text(detail.departmentName!.trim())
          : (item.department != null && item.department!.isNotEmpty
                ? Text(item.department!)
                : null),
      constraints: BoxConstraints(
        minWidth: dialogMinWidth,
        maxWidth: dialogMaxWidth,
      ),
      body: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: bodyMaxHeight),
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Header badges: handlingStatus + windowBadges + roles + businessCategories
              if (handlingStatus != null ||
                  windowBadges.isNotEmpty ||
                  detail.targetRoles.isNotEmpty ||
                  detail.businessCategories.isNotEmpty) ...[
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    if (handlingStatus != null)
                      ThudoStatusPill(
                        icon: handlingStatus.icon,
                        label: handlingStatus.label,
                        tone: handlingStatus.tone,
                        compact: true,
                      ),
                    for (final badge in windowBadges)
                      _WindowBadgeChip(badge: badge),
                    for (final role in detail.targetRoles)
                      if (role.trim().isNotEmpty)
                        ThudoStatusPill(
                          icon: Icons.person_outline_rounded,
                          label: role.trim(),
                          tone: ThudoStatusTone.info,
                          compact: true,
                        ),
                    for (final category in detail.businessCategories)
                      if (category.trim().isNotEmpty)
                        ThudoStatusPill(
                          icon: Icons.category_outlined,
                          label: category.trim(),
                          tone: ThudoStatusTone.neutral,
                          compact: true,
                        ),
                  ],
                ),
                const SizedBox(height: 10),
              ],

              // Core metadata summary card
              ThudoSurface(
                tone: ThudoSurfaceTone.subtle,
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (detail.handlingMode != null &&
                        detail.handlingMode!.trim().isNotEmpty)
                      Text(
                        '办理方式：${detail.handlingMode!.trim()}',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colors.ink,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    if (detail.processingTimeLimit != null &&
                        detail.processingTimeLimit!.trim().isNotEmpty)
                      _buildMetaLine(
                        context,
                        label: '办理时限',
                        value: detail.processingTimeLimit!.trim(),
                      ),
                    if (detail.workingHours != null &&
                        detail.workingHours!.trim().isNotEmpty)
                      _buildMetaLine(
                        context,
                        label: '办理时间',
                        value: detail.workingHours!.trim(),
                      ),
                    if (detail.contactLocation != null &&
                        detail.contactLocation!.trim().isNotEmpty &&
                        windowBadges.isEmpty)
                      _buildMetaLine(
                        context,
                        label: '办理地点',
                        value: detail.contactLocation!.trim(),
                      ),
                    if (detail.contactPhone != null &&
                        detail.contactPhone!.trim().isNotEmpty)
                      _buildMetaLine(
                        context,
                        label: '联系电话',
                        value: detail.contactPhone!.trim(),
                        tabular: true,
                      ),
                    if (detail.assistingDepartments.isNotEmpty)
                      _buildMetaLine(
                        context,
                        label: '协助单位',
                        value: detail.assistingDepartments
                            .map((d) => d.trim())
                            .where((d) => d.isNotEmpty)
                            .join('、'),
                      ),
                    if (detail.updatedAt != null &&
                        detail.updatedAt!.trim().isNotEmpty)
                      _buildMetaLine(
                        context,
                        label: '更新时间',
                        value: detail.updatedAt!.trim(),
                        tabular: true,
                      ),
                  ],
                ),
              ),

              if (detail.description != null &&
                  detail.description!.trim().isNotEmpty) ...[
                const SizedBox(height: 12),
                _buildSectionTitle(context, '服务简介'),
                const SizedBox(height: 4),
                Text(
                  detail.description!.trim(),
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: colors.ink,
                    height: 1.5,
                  ),
                ),
              ],

              if (detail.eligibility != null &&
                  detail.eligibility!.trim().isNotEmpty) ...[
                const SizedBox(height: 12),
                _buildSectionTitle(context, '受理条件'),
                const SizedBox(height: 4),
                Text(
                  detail.eligibility!.trim(),
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: colors.ink,
                    height: 1.5,
                  ),
                ),
              ],

              if (detail.materials != null &&
                  detail.materials!.trim().isNotEmpty) ...[
                const SizedBox(height: 12),
                _buildSectionTitle(context, '申请材料'),
                const SizedBox(height: 4),
                Text(
                  detail.materials!.trim(),
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: colors.ink,
                    height: 1.5,
                  ),
                ),
              ],

              // Process steps & Full guide HTML (with toggle when both exist)
              if (hasSteps || hasFullGuide) ...[
                const SizedBox(height: 12),
                _buildSectionTitle(
                  context,
                  hasSteps && hasFullGuide
                      ? '办理指南'
                      : hasSteps
                      ? '办理流程'
                      : '完整指南',
                  trailing: hasSteps && hasFullGuide
                      ? Wrap(
                          spacing: 6,
                          children: [
                            ThudoFilterPill(
                              key: const Key('info_service_hall_guide_steps_tab'),
                              label: '简洁步骤',
                              selected: !_showFullGuide,
                              expand: false,
                              onPressed: () {
                                if (_showFullGuide) {
                                  setState(() => _showFullGuide = false);
                                }
                              },
                            ),
                            ThudoFilterPill(
                              key: const Key('info_service_hall_guide_full_tab'),
                              label: '完整指南',
                              selected: _showFullGuide,
                              expand: false,
                              onPressed: () {
                                if (!_showFullGuide) {
                                  setState(() => _showFullGuide = true);
                                }
                              },
                            ),
                          ],
                        )
                      : null,
                ),
                const SizedBox(height: 6),
                if (_showFullGuide && hasFullGuide)
                  ThudoSurface(
                    key: const Key('info_service_hall_full_guide_body'),
                    tone: ThudoSurfaceTone.subtle,
                    padding: const EdgeInsets.all(12),
                    child: SelectableText(
                      fullGuideText,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colors.ink,
                        height: 1.6,
                      ),
                    ),
                  )
                else
                  for (final step in detail.steps)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 6),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          ThudoStatusPill(
                            label: '${step.stepOrder}',
                            tone: ThudoStatusTone.info,
                            compact: true,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Wrap(
                                  spacing: 6,
                                  runSpacing: 2,
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  children: [
                                    Text(
                                      step.title,
                                      style: theme.textTheme.bodyMedium
                                          ?.copyWith(
                                            fontWeight: FontWeight.w600,
                                            color: colors.ink,
                                          ),
                                    ),
                                    if (step.department != null &&
                                        step.department!.trim().isNotEmpty)
                                      ThudoStatusPill(
                                        label: step.department!.trim(),
                                        tone: ThudoStatusTone.neutral,
                                        compact: true,
                                      ),
                                  ],
                                ),
                                if (step.description != null &&
                                    step.description!.trim().isNotEmpty)
                                  Padding(
                                    padding: const EdgeInsets.only(top: 2),
                                    child: Text(
                                      step.description!.trim(),
                                      style: theme.textTheme.bodySmall
                                          ?.copyWith(color: colors.muted),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
              ],

              // Notes (注意事项)
              if (detail.notes != null && detail.notes!.trim().isNotEmpty) ...[
                const SizedBox(height: 12),
                _buildSectionTitle(
                  context,
                  '注意事项',
                  icon: Icons.info_outline_rounded,
                ),
                const SizedBox(height: 6),
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: tokens.warning.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: tokens.warning.withValues(alpha: 0.25),
                    ),
                  ),
                  child: Text(
                    detail.notes!.trim(),
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colors.ink,
                      height: 1.5,
                    ),
                  ),
                ),
              ],

              if (detail.legalBasis != null &&
                  detail.legalBasis!.trim().isNotEmpty) ...[
                const SizedBox(height: 12),
                _buildSectionTitle(context, '政策依据'),
                const SizedBox(height: 4),
                Text(
                  detail.legalBasis!.trim(),
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colors.muted,
                    height: 1.5,
                  ),
                ),
              ],

              // Attachments grouped by category
              if (materialTemplates.isNotEmpty) ...[
                const SizedBox(height: 12),
                _buildSectionTitle(
                  context,
                  '申请材料模板（${materialTemplates.length}）',
                  icon: Icons.file_copy_outlined,
                ),
                const SizedBox(height: 6),
                for (final att in materialTemplates)
                  _buildAttachmentRow(context, att),
              ],
              if (referenceDocs.isNotEmpty) ...[
                const SizedBox(height: 12),
                _buildSectionTitle(
                  context,
                  '参考文件（${referenceDocs.length}）',
                  icon: Icons.menu_book_outlined,
                ),
                const SizedBox(height: 6),
                for (final att in referenceDocs)
                  _buildAttachmentRow(context, att),
              ],
              if (otherAttachments.isNotEmpty) ...[
                const SizedBox(height: 12),
                _buildSectionTitle(
                  context,
                  '相关附件（${otherAttachments.length}）',
                  icon: Icons.attach_file_rounded,
                ),
                const SizedBox(height: 6),
                for (final att in otherAttachments)
                  _buildAttachmentRow(context, att),
              ],

              // Satisfaction rating feedback (5-choose-1 + 200-char comment)
              const SizedBox(height: 14),
              ThudoSurface(
                key: const Key('info_service_hall_feedback_section'),
                tone: ThudoSurfaceTone.subtle,
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _buildSectionTitle(
                      context,
                      '办事指南满意度评价',
                      icon: Icons.rate_review_outlined,
                    ),
                    const SizedBox(height: 8),
                    if (_feedbackSubmitted)
                      Row(
                        children: [
                          Icon(
                            Icons.check_circle_rounded,
                            size: 16,
                            color: tokens.success,
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              '已提交您的评价，感谢反馈！',
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: tokens.success,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      )
                    else ...[
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          for (final option in _kFeedbackOptions)
                            ThudoFilterPill(
                              key: Key(
                                'info_service_hall_feedback_${option.value}',
                              ),
                              label: option.label,
                              icon: option.icon,
                              selected: _selectedRating == option.value,
                              expand: false,
                              onPressed: _submittingFeedback
                                  ? null
                                  : () => setState(
                                      () => _selectedRating = option.value,
                                    ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      ThudoTextField(
                        key: const Key('info_service_hall_feedback_comment'),
                        controller: _feedbackController,
                        hint: '补充建议（选填，200 字以内）',
                        minLines: 2,
                        maxLines: 3,
                        enabled: !_submittingFeedback,
                        error: commentOverLimit
                            ? const Text('补充建议不能超过 200 字')
                            : null,
                        onChanged: (_) => setState(() {}),
                      ),
                      const SizedBox(height: 6),
                      Row(
                        children: [
                          Text(
                            '$commentLength / $_maxFeedbackCommentLength',
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: commentOverLimit
                                  ? tokens.danger
                                  : colors.muted,
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                            ),
                          ),
                          const Spacer(),
                          ThudoButton(
                            key: const Key('info_service_hall_feedback_submit'),
                            variant: FButtonVariant.primary,
                            size: FButtonSizeVariant.xs,
                            mainAxisSize: MainAxisSize.min,
                            loading: _submittingFeedback,
                            loadingLabel: '提交中…',
                            onPress:
                                (_selectedRating == null ||
                                    _submittingFeedback ||
                                    commentOverLimit)
                                ? null
                                : () => unawaited(_submitFeedback()),
                            prefix: const Icon(Icons.send_rounded, size: 13),
                            child: const Text('提交评价'),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
      actions: [
        ThudoButton(
          variant: FButtonVariant.outline,
          size: FButtonSizeVariant.sm,
          onPress: _togglingFav ? null : () => unawaited(_toggleFavorite()),
          prefix: Icon(
            _isFavorited ? Icons.star_rounded : Icons.star_border_rounded,
            size: 16,
          ),
          child: Text(_isFavorited ? '已收藏' : '收藏'),
        ),
        if (effectiveAppId.isNotEmpty)
          ThudoButton(
            variant: isEntryDisabled
                ? FButtonVariant.outline
                : FButtonVariant.primary,
            size: FButtonSizeVariant.sm,
            onPress: isEntryDisabled
                ? null
                : () {
                    Navigator.of(context).pop();
                    unawaited(widget.onOpenApply(effectiveAppId));
                  },
            prefix: Icon(
              isEntryDisabled
                  ? Icons.pause_circle_outline_rounded
                  : Icons.open_in_new_rounded,
              size: 15,
            ),
            child: Text(isEntryDisabled ? '入口暂停' : '立即办理'),
          ),
        if (webUrl != null)
          ThudoButton(
            variant: FButtonVariant.outline,
            size: FButtonSizeVariant.sm,
            onPress: () {
              Navigator.of(context).pop();
              unawaited(
                widget.onOpenWebView(
                  title: item.name.isNotEmpty ? '${item.name} · 办事指南' : '办事指南',
                  url: webUrl,
                  subtitle: detail.departmentName ?? item.department,
                ),
              );
            },
            child: const Text('网页打开'),
          ),
        ThudoButton(
          variant: FButtonVariant.ghost,
          size: FButtonSizeVariant.sm,
          onPress: () => Navigator.of(context).pop(),
          child: const Text('关闭'),
        ),
      ],
    );
  }
}
