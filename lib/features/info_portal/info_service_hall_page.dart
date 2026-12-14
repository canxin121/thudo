import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:thukit/info_portal.dart' hide InfoServiceHallPage;

import '../../core/core.dart' hide ThudoColors;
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
    unawaited(_loadServiceList(reset: true));
  }

  @override
  void dispose() {
    _tipsDebounce?.cancel();
    _searchController.dispose();
    super.dispose();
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
    if (query.isEmpty) {
      if (_searchTips.isNotEmpty) {
        setState(() => _searchTips = const <Map<String, dynamic>>[]);
      }
      return;
    }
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
    final colors = ThudoColors.of(context);
    final theme = Theme.of(context);
    final screenSize = MediaQuery.sizeOf(context);
    final dialogMaxWidth = (screenSize.width - 32).clamp(300.0, 620.0);
    final dialogMinWidth = (screenSize.width - 32).clamp(280.0, 340.0);
    final bodyMaxHeight = (screenSize.height * 0.65).clamp(240.0, 540.0);
    var isFavorited = detail.isFavorited;
    var togglingFav = false;

    await showThudoDialog<void>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => ThudoDialog(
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
                        if (detail.contactLocation != null &&
                            detail.contactLocation!.trim().isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.only(top: 4),
                            child: Text(
                              '办理地点：${detail.contactLocation!.trim()}',
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: colors.muted,
                              ),
                            ),
                          ),
                        if (detail.workingHours != null &&
                            detail.workingHours!.trim().isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.only(top: 4),
                            child: Text(
                              '办公时间：${detail.workingHours!.trim()}',
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: colors.muted,
                              ),
                            ),
                          ),
                        if (detail.contactPhone != null &&
                            detail.contactPhone!.trim().isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.only(top: 4),
                            child: Text(
                              '联系电话：${detail.contactPhone!.trim()}',
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: colors.muted,
                                fontFeatures: const [
                                  FontFeature.tabularFigures(),
                                ],
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                  if (detail.description != null &&
                      detail.description!.trim().isNotEmpty) ...[
                    const SizedBox(height: 12),
                    Text(
                      '服务简介',
                      style: theme.textTheme.labelLarge?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: colors.ink,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      detail.description!.trim(),
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: colors.ink,
                        height: 1.5,
                      ),
                    ),
                  ],
                  if (detail.materials != null &&
                      detail.materials!.trim().isNotEmpty) ...[
                    const SizedBox(height: 12),
                    Text(
                      '申请材料',
                      style: theme.textTheme.labelLarge?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: colors.ink,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      detail.materials!.trim(),
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: colors.ink,
                        height: 1.5,
                      ),
                    ),
                  ],
                  if (detail.steps.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    Text(
                      '办理流程',
                      style: theme.textTheme.labelLarge?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: colors.ink,
                      ),
                    ),
                    const SizedBox(height: 6),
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
                                  Text(
                                    step.title,
                                    style: theme.textTheme.bodyMedium?.copyWith(
                                      fontWeight: FontWeight.w600,
                                      color: colors.ink,
                                    ),
                                  ),
                                  if (step.description != null &&
                                      step.description!.trim().isNotEmpty)
                                    Text(
                                      step.description!.trim(),
                                      style: theme.textTheme.bodySmall?.copyWith(
                                        color: colors.muted,
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ],
              ),
            ),
          ),
          actions: [
            ThudoButton(
              variant: FButtonVariant.outline,
              size: FButtonSizeVariant.sm,
              onPress: togglingFav
                  ? null
                  : () async {
                      final next = !isFavorited;
                      setDialogState(() {
                        togglingFav = true;
                        isFavorited = next;
                      });
                      try {
                        final gateway = await ref.read(
                          thuKitInfoPortalProvider.future,
                        );
                        await gateway.setServiceHallFavorite(
                          item.sxid,
                          favorite: next,
                        );
                        ref.invalidate(infoServiceHallFavoritesListProvider);
                        if (dialogContext.mounted) {
                          showThudoToast(
                            dialogContext,
                            next ? '已收藏该服务事项' : '已取消收藏',
                          );
                        }
                      } catch (error) {
                        setDialogState(() => isFavorited = !next);
                        if (dialogContext.mounted) {
                          showThudoToast(
                            dialogContext,
                            infoPortalFailureMessage(error),
                            isError: true,
                          );
                        }
                      } finally {
                        if (dialogContext.mounted) {
                          setDialogState(() => togglingFav = false);
                        }
                      }
                    },
              prefix: Icon(
                isFavorited ? Icons.star_rounded : Icons.star_border_rounded,
                size: 16,
              ),
              child: Text(isFavorited ? '已收藏' : '收藏'),
            ),
            if (_normalizePortalUrl(detail.onlineUrl ?? item.detailUrl) != null)
              ThudoButton(
                variant: FButtonVariant.outline,
                size: FButtonSizeVariant.sm,
                onPress: () {
                  final url = _normalizePortalUrl(
                    detail.onlineUrl ?? item.detailUrl,
                  )!;
                  Navigator.of(dialogContext).pop();
                  unawaited(
                    _openWebView(
                      title: item.name.isNotEmpty
                          ? '${item.name} · 办事指南'
                          : '办事指南',
                      url: url,
                      subtitle: item.department,
                    ),
                  );
                },
                child: const Text('网页打开'),
              ),
            ThudoButton(
              variant: FButtonVariant.ghost,
              size: FButtonSizeVariant.sm,
              onPress: () => Navigator.of(dialogContext).pop(),
              child: const Text('关闭'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _openApply(InfoServiceHallItem item) async {
    final appId = item.appId?.trim() ?? '';
    if (appId.isEmpty || _openingApplyIds.contains(item.sxid)) return;
    setState(() => _openingApplyIds.add(item.sxid));
    try {
      final targetUrl = CampusWebViewRegistry.infoRoamingUrl(appId);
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
                              unawaited(_fetchSearchTips(value));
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
                    Wrap(
                      key: const Key('info_service_hall_search_tips'),
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        for (final tip in _searchTips.take(8))
                          if (_pickServiceMapText(tip, const [
                            'name',
                            'title',
                            'sxmc',
                            'keyword',
                            'label',
                            'text',
                          ]).isNotEmpty)
                            Builder(
                              builder: (context) {
                                final label = _pickServiceMapText(tip, const [
                                  'name',
                                  'title',
                                  'sxmc',
                                  'keyword',
                                  'label',
                                  'text',
                                ]);
                                return ThudoFilterPill(
                                  label: label,
                                  icon: Icons.search_rounded,
                                  selected: false,
                                  expand: false,
                                  onPressed: () {
                                    _searchController.text = label;
                                    _submitSearch();
                                  },
                                );
                              },
                            ),
                      ],
                    ),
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
                          final title = _pickServiceMapText(notice, const [
                            'title',
                            'bt',
                            'name',
                            'ggbt',
                            'content',
                          ]);
                          final time = _pickServiceMapText(notice, const [
                            'time',
                            'fbsj',
                            'date',
                            'createTime',
                          ]);
                          final url = _pickServiceMapText(notice, const [
                            'url',
                            'link',
                            'href',
                          ]);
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

    final userProfile = ref.watch(infoUserProfileProvider).value;
    final myRole = (() {
      if (!hasRoles || userProfile == null) return null;
      final stageKey = userProfile.academicStage?.trim().toLowerCase() ?? '';
      final stageLabel = userProfile.displayAcademicStage?.trim() ?? '';
      final candidateTerms = switch (stageKey) {
        'graduate' => const <String>['研究生', '硕', '博', '学生'],
        'undergraduate' => const <String>['本科生', '本科', '学生'],
        'postdoc' => const <String>['博士后', '教职工', '教师'],
        'faculty' => const <String>['教职工', '教师', '教工'],
        _ => stageLabel.isNotEmpty ? <String>[stageLabel] : const <String>[],
      };
      for (final term in candidateTerms) {
        final match = codes.roles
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
            if (hasRoles) ...[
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
              for (final role in codes.roles)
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
    final isOnline =
        onOpenApply != null ||
        handlingMode.contains('线上') ||
        handlingMode.contains('网上') ||
        handlingMode.contains('在线');
    final accentColor = isOnline ? tokens.success : colors.primary;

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
              ] else if (isOnline) ...[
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
            spacing: 10,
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
                    variant: FButtonVariant.primary,
                    size: FButtonSizeVariant.xs,
                    mainAxisSize: MainAxisSize.min,
                    loading: openingApply,
                    loadingLabel: '跳转中…',
                    onPress: openingApply ? null : onOpenApply,
                    prefix: const Icon(Icons.open_in_new_rounded, size: 14),
                    child: const Text('立即办理'),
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
