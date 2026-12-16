import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:thukit/info_portal.dart';

import '../../core/core.dart' hide ThudoColors;
import '../../state/thukit_client_provider.dart';
import '../../state/thukit_info_portal_controller.dart';
import '../overview/overview_theme.dart';

enum _DepartmentDetailSection {
  columns('栏目与文章'),
  news('更多资讯'),
  apps('专属应用');

  const _DepartmentDetailSection(this.label);

  final String label;
}

class _MergedDepartmentUnit {
  const _MergedDepartmentUnit({
    required this.code,
    required this.name,
    this.directoryEntry,
  });

  final String code;
  final String name;
  final DepartmentDirectoryEntry? directoryEntry;

  String? get routeTarget {
    final entry = directoryEntry;
    if (entry == null) return null;
    final routeUrl = entry.routeUrl?.trim() ?? '';
    if (routeUrl.isNotEmpty) return routeUrl;
    final routeId = entry.routeId?.trim() ?? '';
    if (routeId.isNotEmpty) return routeId;
    return null;
  }

  bool get needsRouteResolution {
    final entry = directoryEntry;
    if (entry == null) return false;
    final routeUrl = entry.routeUrl?.trim() ?? '';
    final routeId = entry.routeId?.trim() ?? '';
    if (routeUrl.contains('/f/info/route')) return true;
    if (routeId.isNotEmpty) return true;
    return false;
  }
}

class _MergedDepartmentColumn {
  const _MergedDepartmentColumn({
    required this.lmid,
    required this.name,
    this.dwh = '',
    this.url = '',
  });

  final String lmid;
  final String name;
  final String dwh;
  final String url;
}

/// INFO department sub-site portal viewer supporting department directory route
/// resolution, template overview, sidebar quick links, rotation banner cards,
/// column articles, paginated news, dedicated apps, and favorite toggle.
class InfoDepartmentPage extends ConsumerStatefulWidget {
  const InfoDepartmentPage({
    super.key,
    this.initialCode,
    this.initialName,
  });

  final String? initialCode;
  final String? initialName;

  @override
  ConsumerState<InfoDepartmentPage> createState() => _InfoDepartmentPageState();
}

class _InfoDepartmentPageState extends ConsumerState<InfoDepartmentPage> {
  late final TextEditingController _codeController;
  String _activeCode = '';
  String? _activeDisplayName;
  bool? _favoriteOverride;
  bool _togglingFavorite = false;
  bool _rotationsExpanded = true;
  bool _showAllDirectoryUnits = false;
  String? _resolvingRouteCode;

  _DepartmentDetailSection _activeSection = _DepartmentDetailSection.columns;

  // Sub-site template & sidebar links
  int _subsiteGeneration = 0;
  DepartmentTemplate? _template;
  bool _loadingTemplate = false;
  List<DepartmentSidebarLink> _sidebarLinks = const <DepartmentSidebarLink>[];
  bool _loadingSidebarLinks = false;

  // Selected column articles
  String? _selectedColumnLmid;
  String? _selectedColumnName;
  List<DepartmentColumnArticle> _columnArticles =
      const <DepartmentColumnArticle>[];
  bool _loadingColumnArticles = false;
  String? _columnArticlesError;
  int _columnArticlesGeneration = 0;

  // Paginated sub-site news
  DepartmentNewsPage? _newsPage;
  String? _newsFilterLmid;
  int _newsCurrentPage = 1;
  bool _loadingNewsPage = false;
  String? _newsPageError;
  int _newsGeneration = 0;

  // Sub-site apps
  DepartmentAppsPage? _appsPage;
  int _appsCurrentPage = 1;
  bool _loadingAppsPage = false;
  String? _appsPageError;
  int _appsGeneration = 0;

  @override
  void initState() {
    super.initState();
    _activeCode = (widget.initialCode ?? '').trim();
    _activeDisplayName = widget.initialName?.trim();
    _codeController = TextEditingController(text: _activeCode);
    if (_activeCode.isNotEmpty) {
      unawaited(_loadSubsiteTemplateAndSidebar(_activeCode));
    }
  }

  @override
  void dispose() {
    _codeController.dispose();
    super.dispose();
  }

  Future<InfoPortalClient?> _tryInfoPortalClient() async {
    try {
      final client = await ref.read(thuKitClientProvider.future);
      return client.infoPortal;
    } on Object {
      return null;
    }
  }

  void _selectCode(String rawCode, {String? displayName}) {
    final code = rawCode.trim();
    if (code.isEmpty) return;
    _codeController.text = code;
    setState(() {
      _activeCode = code;
      _activeDisplayName = displayName?.trim().isNotEmpty == true
          ? displayName!.trim()
          : null;
      _favoriteOverride = null;
      _activeSection = _DepartmentDetailSection.columns;
      _template = null;
      _sidebarLinks = const <DepartmentSidebarLink>[];
      _selectedColumnLmid = null;
      _selectedColumnName = null;
      _columnArticles = const <DepartmentColumnArticle>[];
      _columnArticlesError = null;
      _newsPage = null;
      _newsFilterLmid = null;
      _newsCurrentPage = 1;
      _newsPageError = null;
      _appsPage = null;
      _appsCurrentPage = 1;
      _appsPageError = null;
    });
    unawaited(_loadSubsiteTemplateAndSidebar(code));
  }

  Future<void> _handleUnitTap(_MergedDepartmentUnit unit) async {
    final entry = unit.directoryEntry;
    if (entry != null && unit.needsRouteResolution) {
      final target = unit.routeTarget;
      if (target != null && target.isNotEmpty) {
        if (_resolvingRouteCode != null) return;
        setState(() => _resolvingRouteCode = unit.code);
        try {
          final api = await _tryInfoPortalClient();
          if (api == null) {
            if (!mounted) return;
            final fallbackCode = entry.departmentCode?.trim() ?? '';
            if (fallbackCode.isNotEmpty) {
              _selectCode(fallbackCode, displayName: unit.name);
            } else {
              _selectCode(unit.code, displayName: unit.name);
            }
            return;
          }
          final resolution = await api.resolveDepartmentRoute(target);
          if (!mounted) return;
          final resolvedCode = resolution.departmentCode?.trim() ?? '';
          if (resolvedCode.isNotEmpty && !resolution.isExternal) {
            _selectCode(resolvedCode, displayName: unit.name);
          } else if (resolution.isExternal ||
              resolution.targetUrl.trim().isNotEmpty) {
            final url = _normalizeInfoUrl(resolution.targetUrl.trim());
            if (url.isNotEmpty) {
              unawaited(
                openAuthenticatedWebView(
                  context,
                  title: unit.name.isNotEmpty ? unit.name : unit.code,
                  url: url,
                  subtitle: '部门独立站点',
                ),
              );
            } else {
              showThudoToast(context, '未解析到可打开的部门链接', isError: true);
            }
          } else {
            showThudoToast(context, '未能识别该部门子站路由', isError: true);
          }
        } on Object catch (error) {
          if (!mounted) return;
          final fallbackUrl = entry.url?.trim() ?? '';
          final fallbackCode = entry.departmentCode?.trim() ?? '';
          if (fallbackCode.isNotEmpty) {
            _selectCode(fallbackCode, displayName: unit.name);
          } else if (fallbackUrl.isNotEmpty) {
            unawaited(
              openAuthenticatedWebView(
                context,
                title: unit.name.isNotEmpty ? unit.name : unit.code,
                url: _normalizeInfoUrl(fallbackUrl),
                subtitle: '部门主页',
              ),
            );
          } else {
            showThudoToast(
              context,
              infoPortalFailureMessage(error),
              isError: true,
            );
          }
        } finally {
          if (mounted) {
            setState(() => _resolvingRouteCode = null);
          }
        }
        return;
      }
    }

    final preferredCode = (entry?.departmentCode?.trim().isNotEmpty ?? false)
        ? entry!.departmentCode!.trim()
        : unit.code;
    _selectCode(preferredCode, displayName: unit.name);
  }

  Future<void> _loadSubsiteTemplateAndSidebar(String code) async {
    final generation = ++_subsiteGeneration;
    setState(() {
      _loadingTemplate = true;
      _loadingSidebarLinks = false;
    });
    final api = await _tryInfoPortalClient();
    if (!mounted || generation != _subsiteGeneration) return;
    if (api == null) {
      setState(() => _loadingTemplate = false);
      return;
    }

    try {
      final template = await api.departmentTemplate(code);
      if (!mounted || generation != _subsiteGeneration) return;
      setState(() {
        _template = template;
        _loadingTemplate = false;
      });
      final xxids = template.sidebarButtonIds
          .map((id) => id.trim())
          .where((id) => id.isNotEmpty)
          .toList(growable: false);
      if (xxids.isNotEmpty) {
        setState(() => _loadingSidebarLinks = true);
        try {
          final links = await api.departmentSidebarLinks(xxids);
          if (!mounted || generation != _subsiteGeneration) return;
          setState(() {
            _sidebarLinks = links;
            _loadingSidebarLinks = false;
          });
        } on Object {
          if (!mounted || generation != _subsiteGeneration) return;
          setState(() => _loadingSidebarLinks = false);
        }
      }
    } on Object {
      if (!mounted || generation != _subsiteGeneration) return;
      setState(() {
        _loadingTemplate = false;
        _loadingSidebarLinks = false;
      });
    }
  }

  Future<void> _loadColumnArticles({
    required _MergedDepartmentColumn column,
    required String fallbackDwh,
  }) async {
    if (_activeCode.isEmpty) return;
    final generation = ++_columnArticlesGeneration;
    final effectiveDwh = column.dwh.isNotEmpty ? column.dwh : fallbackDwh;
    setState(() {
      _selectedColumnLmid = column.lmid;
      _selectedColumnName = column.name;
      _loadingColumnArticles = true;
      _columnArticlesError = null;
    });

    final api = await _tryInfoPortalClient();
    if (!mounted || generation != _columnArticlesGeneration) return;
    if (api == null) {
      setState(() {
        _loadingColumnArticles = false;
        _columnArticlesError = '当前环境未连接 INFO 门户会话';
      });
      return;
    }

    try {
      final articles = await api.departmentColumnArticles(
        code: _activeCode,
        lmid: column.lmid,
        lmmc: column.name,
        dwh: effectiveDwh,
      );
      if (!mounted || generation != _columnArticlesGeneration) return;
      setState(() {
        _columnArticles = articles;
        _loadingColumnArticles = false;
        _columnArticlesError = null;
      });
    } on Object catch (error) {
      if (!mounted || generation != _columnArticlesGeneration) return;
      setState(() {
        _loadingColumnArticles = false;
        _columnArticlesError = infoPortalFailureMessage(error);
      });
    }
  }

  Future<void> _loadNewsPage({int page = 1, String? lmid}) async {
    if (_activeCode.isEmpty) return;
    final generation = ++_newsGeneration;
    setState(() {
      _newsFilterLmid = lmid;
      _newsCurrentPage = page;
      _loadingNewsPage = true;
      _newsPageError = null;
    });

    final api = await _tryInfoPortalClient();
    if (!mounted || generation != _newsGeneration) return;
    if (api == null) {
      setState(() {
        _loadingNewsPage = false;
        _newsPageError = '当前环境未连接 INFO 门户会话';
      });
      return;
    }

    try {
      final result = await api.departmentNewsPage(
        _activeCode,
        lmid: lmid,
        currentPage: page,
        length: 20,
      );
      if (!mounted || generation != _newsGeneration) return;
      setState(() {
        _newsPage = result;
        _newsCurrentPage = result.currentPage;
        _loadingNewsPage = false;
        _newsPageError = null;
      });
    } on Object catch (error) {
      if (!mounted || generation != _newsGeneration) return;
      setState(() {
        _loadingNewsPage = false;
        _newsPageError = infoPortalFailureMessage(error);
      });
    }
  }

  Future<void> _loadAppsPage({int page = 1}) async {
    if (_activeCode.isEmpty) return;
    final generation = ++_appsGeneration;
    setState(() {
      _appsCurrentPage = page;
      _loadingAppsPage = true;
      _appsPageError = null;
    });

    final api = await _tryInfoPortalClient();
    if (!mounted || generation != _appsGeneration) return;
    if (api == null) {
      setState(() {
        _loadingAppsPage = false;
        _appsPageError = '当前环境未连接 INFO 门户会话';
      });
      return;
    }

    try {
      final result = await api.departmentAppsPage(
        _activeCode,
        currentPage: page,
      );
      if (!mounted || generation != _appsGeneration) return;
      setState(() {
        _appsPage = result;
        _appsCurrentPage = result.currentPage;
        _loadingAppsPage = false;
        _appsPageError = null;
      });
    } on Object catch (error) {
      if (!mounted || generation != _appsGeneration) return;
      setState(() {
        _loadingAppsPage = false;
        _appsPageError = infoPortalFailureMessage(error);
      });
    }
  }

  void _switchDetailSection(_DepartmentDetailSection section) {
    if (_activeSection == section) return;
    setState(() => _activeSection = section);
    if (section == _DepartmentDetailSection.news &&
        _newsPage == null &&
        !_loadingNewsPage) {
      unawaited(_loadNewsPage(page: 1, lmid: _newsFilterLmid));
    } else if (section == _DepartmentDetailSection.apps &&
        _appsPage == null &&
        !_loadingAppsPage) {
      unawaited(_loadAppsPage(page: 1));
    }
  }

  Future<void> _openDepartmentApp(DepartmentAppItem app) async {
    final directUrl = _normalizeInfoUrl(app.url?.trim() ?? '');
    if (directUrl.isNotEmpty) {
      unawaited(
        openAuthenticatedWebView(
          context,
          title: app.name.isNotEmpty ? app.name : '部门应用',
          url: directUrl,
          subtitle: app.departmentName ?? 'INFO 部门子站应用',
        ),
      );
      return;
    }
    if (app.yyfwid.trim().isEmpty) return;
    try {
      final gateway = await ref.read(thuKitInfoPortalProvider.future);
      final resolved = await gateway.resolveAppRedirectUrl(app.yyfwid);
      if (!mounted) return;
      final url = _normalizeInfoUrl(resolved.trim());
      if (url.isNotEmpty) {
        unawaited(
          openAuthenticatedWebView(
            context,
            title: app.name.isNotEmpty ? app.name : '部门应用',
            url: url,
            subtitle: app.departmentName ?? 'INFO 部门子站应用',
          ),
        );
      }
    } on Object catch (error) {
      if (!mounted) return;
      showThudoToast(context, infoPortalFailureMessage(error), isError: true);
    }
  }

  void _openArticle(DepartmentColumnArticle article) {
    final rawUrl = article.url?.trim() ?? '';
    final url = rawUrl.isNotEmpty
        ? _normalizeInfoUrl(rawUrl)
        : (article.xxid.trim().isNotEmpty
              ? 'https://info2021.tsinghua.edu.cn/f/info/xnzx_fg/detail?id=${Uri.encodeQueryComponent(article.xxid.trim())}'
              : '');
    if (url.isEmpty) {
      showThudoToast(context, '该文章暂无可用访问链接', isError: true);
      return;
    }
    unawaited(
      openAuthenticatedWebView(
        context,
        title: article.title.isNotEmpty ? article.title : '部门资讯',
        url: url,
        subtitle: article.lmmc ?? article.departmentName ?? 'INFO 部门子站',
      ),
    );
  }

  Future<void> _refreshCurrent() async {
    ref.invalidate(infoDepartmentGuideUnitsProvider);
    ref.invalidate(infoDepartmentDirectoryProvider);
    if (_activeCode.isEmpty) return;
    setState(() => _favoriteOverride = null);
    ref.invalidate(infoDepartmentInfoProvider(_activeCode));
    ref.invalidate(infoDepartmentRotationsProvider(_activeCode));
    ref.invalidate(infoDepartmentColumnsProvider(_activeCode));
    ref.invalidate(infoIsDepartmentFavoriteProvider(_activeCode));
    unawaited(_loadSubsiteTemplateAndSidebar(_activeCode));
    if (_activeSection == _DepartmentDetailSection.news) {
      unawaited(_loadNewsPage(page: _newsCurrentPage, lmid: _newsFilterLmid));
    } else if (_activeSection == _DepartmentDetailSection.apps) {
      unawaited(_loadAppsPage(page: _appsCurrentPage));
    }
    await ref.read(infoDepartmentInfoProvider(_activeCode).future).then<void>(
      (_) {},
      onError: (_) {},
    );
  }

  Future<void> _toggleFavorite(bool currentFavorited) async {
    if (_activeCode.isEmpty || _togglingFavorite) return;
    final desired = !currentFavorited;
    setState(() {
      _togglingFavorite = true;
      _favoriteOverride = desired;
    });
    try {
      final gateway = await ref.read(thuKitInfoPortalProvider.future);
      if (desired) {
        await gateway.addDepartmentFavorite(_activeCode);
      } else {
        await gateway.removeDepartmentFavorite(_activeCode);
      }
      if (!mounted) return;
      ref.invalidate(infoIsDepartmentFavoriteProvider(_activeCode));
      ref.invalidate(infoWorkbenchFavoriteDepartmentsProvider);
      showThudoToast(context, desired ? '已收藏该部门子站' : '已取消收藏该部门子站');
    } on Object catch (error) {
      if (!mounted) return;
      setState(() => _favoriteOverride = currentFavorited);
      showThudoToast(context, infoPortalFailureMessage(error), isError: true);
    } finally {
      if (mounted) {
        setState(() => _togglingFavorite = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = ThudoColors.of(context);
    final unitsAsync = ref.watch(infoDepartmentGuideUnitsProvider);
    final directoryAsync = ref.watch(infoDepartmentDirectoryProvider);
    final userProfile = ref.watch(infoUserProfileProvider).value;
    final units = unitsAsync.value ?? const <DepartmentGuideUnit>[];
    final directory =
        directoryAsync.value ?? const <DepartmentDirectoryEntry>[];

    final directoryByCode = <String, DepartmentDirectoryEntry>{
      for (final entry in directory)
        if (entry.code.trim().isNotEmpty) entry.code.trim(): entry,
    };
    final directoryByName = <String, DepartmentDirectoryEntry>{
      for (final entry in directory)
        if (entry.name.trim().isNotEmpty) entry.name.trim(): entry,
    };

    final mergedUnits = <_MergedDepartmentUnit>[
      for (final unit in units)
        _MergedDepartmentUnit(
          code: unit.code,
          name: unit.name,
          directoryEntry:
              directoryByCode[unit.code.trim()] ??
              directoryByName[unit.name.trim()],
        ),
      for (final entry in directory)
        if (!units.any(
          (u) => u.code == entry.code || u.name == entry.name,
        ))
          _MergedDepartmentUnit(
            code: entry.code,
            name: entry.name,
            directoryEntry: entry,
          ),
    ];

    final myUnitCode = userProfile?.unitCode?.trim() ?? '';
    final myUnitName = userProfile?.unitName?.trim() ?? '';
    _MergedDepartmentUnit? myUnit;
    if (myUnitCode.isNotEmpty) {
      myUnit =
          mergedUnits
              .where(
                (u) =>
                    u.code == myUnitCode ||
                    u.directoryEntry?.departmentCode == myUnitCode,
              )
              .firstOrNull ??
          _MergedDepartmentUnit(
            code: myUnitCode,
            name: myUnitName.isNotEmpty ? myUnitName : myUnitCode,
          );
    } else if (myUnitName.isNotEmpty) {
      myUnit = mergedUnits
          .where((u) => u.name == myUnitName || u.name.contains(myUnitName))
          .firstOrNull;
    }

    final visibleUnits = _showAllDirectoryUnits
        ? mergedUnits
        : mergedUnits.take(36).toList(growable: false);

    return ThudoPageScaffold(
      title: const Text('部门子站'),
      actions: [
        ThudoIconButton(
          tooltip: '刷新',
          onPressed: _refreshCurrent,
          icon: const Icon(Icons.refresh_rounded),
        ),
      ],
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1440),
          child: RefreshIndicator(
            onRefresh: _refreshCurrent,
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
              children: [
                ThudoSurface(
                  padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: ThudoTextField(
                              key: const Key('info_department_code_field'),
                              controller: _codeController,
                              hint: '输入部门代码（如 jwc / dwh）或从下方快捷选择',
                              textInputAction: TextInputAction.search,
                              prefixIcon: const Icon(
                                Icons.apartment_rounded,
                                size: 18,
                              ),
                              onSubmitted: (value) => _selectCode(value),
                            ),
                          ),
                          const SizedBox(width: 10),
                          ThudoButton(
                            key: const Key('info_department_load_button'),
                            variant: FButtonVariant.primary,
                            size: FButtonSizeVariant.sm,
                            onPress: () => _selectCode(_codeController.text),
                            child: const Text('查看'),
                          ),
                        ],
                      ),
                      if (_resolvingRouteCode != null) ...[
                        const SizedBox(height: 6),
                        Row(
                          children: [
                            const SizedBox(
                              width: 14,
                              height: 14,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            ),
                            const SizedBox(width: 8),
                            Text(
                              '正在解析部门路由...',
                              style: Theme.of(context).textTheme.bodySmall
                                  ?.copyWith(color: colors.muted),
                            ),
                          ],
                        ),
                      ],
                      if (myUnit != null || mergedUnits.isNotEmpty) ...[
                        const SizedBox(height: 8),
                        Wrap(
                          key: const Key('info_department_unit_chips'),
                          spacing: 6,
                          runSpacing: 6,
                          children: [
                            if (myUnit != null)
                              ThudoFilterPill(
                                key: const Key('info_department_my_unit_pill'),
                                label: '我的院系 · ${myUnit.name}',
                                icon: Icons.school_outlined,
                                selected: _activeCode == myUnit.code,
                                expand: false,
                                onPressed: () =>
                                    unawaited(_handleUnitTap(myUnit!)),
                              ),
                            for (final unit in visibleUnits)
                              if (myUnit == null || unit.code != myUnit.code)
                                ThudoFilterPill(
                                  key: Key('info_department_unit_${unit.code}'),
                                  label: unit.name.isNotEmpty
                                      ? unit.name
                                      : unit.code,
                                  icon: unit.needsRouteResolution
                                      ? Icons.alt_route_rounded
                                      : null,
                                  selected:
                                      _activeCode == unit.code ||
                                      (unit.directoryEntry?.departmentCode !=
                                              null &&
                                          _activeCode ==
                                              unit
                                                  .directoryEntry!
                                                  .departmentCode),
                                  expand: false,
                                  onPressed: () =>
                                      unawaited(_handleUnitTap(unit)),
                                ),
                          ],
                        ),
                        if (mergedUnits.length > 36) ...[
                          const SizedBox(height: 6),
                          Align(
                            alignment: Alignment.centerLeft,
                            child: ThudoButton(
                              variant: FButtonVariant.ghost,
                              size: FButtonSizeVariant.xs,
                              mainAxisSize: MainAxisSize.min,
                              onPress: () => setState(
                                () => _showAllDirectoryUnits =
                                    !_showAllDirectoryUnits,
                              ),
                              child: Text(
                                _showAllDirectoryUnits
                                    ? '收起单位目录'
                                    : '展开全部单位（共 ${mergedUnits.length} 个）',
                              ),
                            ),
                          ),
                        ],
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                if (_activeCode.isEmpty)
                  const ThudoEmptyStateCard(
                    icon: Icons.apartment_outlined,
                    title: '请选择或输入部门代码',
                    subtitle:
                        '输入部门代码（code / dwh）或点击上方单位标签，即可浏览部门子站概览、快捷入口、栏目文章、更多资讯与专属应用。',
                  )
                else
                  _buildDepartmentContent(context, colors),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildDepartmentContent(BuildContext context, OverviewColors colors) {
    final infoAsync = ref.watch(infoDepartmentInfoProvider(_activeCode));
    final rotationsAsync = ref.watch(
      infoDepartmentRotationsProvider(_activeCode),
    );
    final isFavAsync = ref.watch(infoIsDepartmentFavoriteProvider(_activeCode));

    final infoMap = infoAsync.value ?? const <String, dynamic>{};
    final dwhFromInfo = _pickDeptText(infoMap, const [
      'dwh',
      'deptCode',
      'code',
    ]);
    final dwhFromTemplate = _template?.dwh?.trim() ?? '';
    final effectiveDwh = dwhFromInfo.isNotEmpty
        ? dwhFromInfo
        : (dwhFromTemplate.isNotEmpty ? dwhFromTemplate : _activeCode);
    final columnsAsync = ref.watch(infoDepartmentColumnsProvider(effectiveDwh));
    final refreshing =
        (infoAsync.isLoading && infoAsync.hasValue) ||
        (columnsAsync.isLoading && columnsAsync.hasValue) ||
        _loadingTemplate ||
        _loadingSidebarLinks;

    final favorited = _favoriteOverride ?? (isFavAsync.value ?? false);
    final rawInfoName = _pickDeptText(infoMap, const [
      'dwmc',
      'name',
      'title',
      'mc',
    ]);
    final deptName = rawInfoName.isNotEmpty
        ? rawInfoName
        : (_template?.name?.trim().isNotEmpty == true
              ? _template!.name!.trim()
              : (_activeDisplayName?.isNotEmpty == true
                    ? _activeDisplayName!
                    : ''));
    final englishName = _template?.englishName?.trim() ?? '';
    final rawInfoDesc = _pickDeptText(infoMap, const [
      'jj',
      'desc',
      'description',
      'intro',
      'summary',
    ]);
    final deptDesc = rawInfoDesc.isNotEmpty
        ? rawInfoDesc
        : (_template?.description?.trim() ?? '');
    final deptUrl = extractDepartmentWebsiteUrl(infoMap);

    final mergedColumns = _mergeColumns(
      columnsAsync.value ?? const <Map<String, dynamic>>[],
      _template?.columns ?? const <DepartmentColumn>[],
      fallbackDwh: effectiveDwh,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ThudoFixedProgressSlot(active: refreshing),
        const SizedBox(height: 6),
        // 1. Department Info Header
        infoAsync.when(
          skipLoadingOnRefresh: true,
          skipLoadingOnReload: true,
          loading: () => const ThudoMetricGridSkeleton(
            metricCount: 2,
            listItemCount: 1,
          ),
          error: (error, _) => ThudoSurface(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                Icon(Icons.error_outline_rounded, color: colors.danger),
                const SizedBox(width: 8),
                Expanded(child: Text(infoPortalFailureMessage(error))),
                ThudoButton(
                  variant: FButtonVariant.secondary,
                  size: FButtonSizeVariant.sm,
                  onPress: _refreshCurrent,
                  child: const Text('重试'),
                ),
              ],
            ),
          ),
          data: (_) => ThudoSurface(
            key: const Key('info_department_info_header'),
            tone: ThudoSurfaceTone.subtle,
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      Icons.account_balance_rounded,
                      size: 20,
                      color: colors.primary,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            deptName.isNotEmpty ? deptName : '部门 $_activeCode',
                            style: Theme.of(context).textTheme.titleMedium
                                ?.copyWith(
                                  fontWeight: FontWeight.w700,
                                  color: colors.ink,
                                ),
                          ),
                          if (englishName.isNotEmpty) ...[
                            const SizedBox(height: 1),
                            Text(
                              englishName,
                              style: Theme.of(context).textTheme.bodySmall
                                  ?.copyWith(color: colors.muted),
                            ),
                          ],
                          const SizedBox(height: 2),
                          Text(
                            '部门代码：$_activeCode${effectiveDwh != _activeCode ? ' · 单位号：$effectiveDwh' : ''}',
                            style: Theme.of(context).textTheme.labelSmall
                                ?.copyWith(color: colors.muted),
                          ),
                        ],
                      ),
                    ),
                    ThudoButton(
                      key: const Key('info_department_favorite_button'),
                      variant: favorited
                          ? FButtonVariant.primary
                          : FButtonVariant.secondary,
                      size: FButtonSizeVariant.sm,
                      loading: _togglingFavorite,
                      onPress: _togglingFavorite
                          ? null
                          : () => unawaited(_toggleFavorite(favorited)),
                      prefix: Icon(
                        favorited
                            ? Icons.star_rounded
                            : Icons.star_border_rounded,
                        size: 16,
                      ),
                      child: Text(favorited ? '已收藏' : '收藏部门'),
                    ),
                  ],
                ),
                if (deptDesc.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Text(
                    deptDesc,
                    style: Theme.of(
                      context,
                    ).textTheme.bodyMedium?.copyWith(color: colors.ink),
                  ),
                ],
                if (deptUrl.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: ThudoButton(
                      variant: FButtonVariant.outline,
                      size: FButtonSizeVariant.sm,
                      mainAxisSize: MainAxisSize.min,
                      onPress: () => unawaited(
                        openAuthenticatedWebView(
                          context,
                          title: deptName.isNotEmpty ? deptName : _activeCode,
                          url: _normalizeInfoUrl(deptUrl),
                          subtitle: 'INFO 部门子站',
                        ),
                      ),
                      prefix: const Icon(
                        Icons.open_in_browser_rounded,
                        size: 15,
                      ),
                      child: const Text('在内置浏览器中打开部门主页'),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
        // 2. Sidebar Quick Links (departmentSidebarLinks)
        if (_sidebarLinks.isNotEmpty) ...[
          const SizedBox(height: 12),
          ThudoSurface(
            key: const Key('info_department_sidebar_links_section'),
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '快捷入口（部门概况 / 机构设置 / 联系我们）',
                  style: Theme.of(context).textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: colors.ink,
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final link in _sidebarLinks)
                      ThudoButton(
                        variant: FButtonVariant.outline,
                        size: FButtonSizeVariant.sm,
                        mainAxisSize: MainAxisSize.min,
                        prefix: const Icon(Icons.link_rounded, size: 15),
                        onPress: () {
                          final rawUrl =
                              (link.urlMobile?.trim().isNotEmpty == true)
                              ? link.urlMobile!.trim()
                              : (link.url?.trim() ?? '');
                          final url = rawUrl.isNotEmpty
                              ? _normalizeInfoUrl(rawUrl)
                              : (link.xxid.trim().isNotEmpty
                                    ? 'https://info2021.tsinghua.edu.cn/f/info/xnzx_fg/detail?id=${Uri.encodeQueryComponent(link.xxid.trim())}'
                                    : '');
                          if (url.isEmpty) {
                            showThudoToast(
                              context,
                              '该入口暂无可用链接',
                              isError: true,
                            );
                            return;
                          }
                          unawaited(
                            openAuthenticatedWebView(
                              context,
                              title: link.title.isNotEmpty
                                  ? link.title
                                  : '快捷入口',
                              url: url,
                              subtitle: deptName.isNotEmpty
                                  ? deptName
                                  : 'INFO 部门子站',
                            ),
                          );
                        },
                        child: Text(
                          link.title.isNotEmpty ? link.title : link.xxid,
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ],
        const SizedBox(height: 14),
        // 3. Rotation Cards
        rotationsAsync.when(
          skipLoadingOnRefresh: true,
          skipLoadingOnReload: true,
          loading: () => const SizedBox.shrink(),
          error: (_, _) => const SizedBox.shrink(),
          data: (rotations) {
            if (rotations.isEmpty) return const SizedBox.shrink();
            return Column(
              key: const Key('info_department_rotations_section'),
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                InkWell(
                  borderRadius: BorderRadius.circular(8),
                  onTap: () =>
                      setState(() => _rotationsExpanded = !_rotationsExpanded),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            '部门轮播（${rotations.length}）',
                            style: Theme.of(context).textTheme.titleSmall
                                ?.copyWith(
                                  fontWeight: FontWeight.w700,
                                  color: colors.ink,
                                ),
                          ),
                        ),
                        ThudoExpandChevron(
                          expanded: _rotationsExpanded,
                          size: 18,
                          color: colors.muted,
                        ),
                      ],
                    ),
                  ),
                ),
                ThudoCollapsibleSection(
                  expanded: _rotationsExpanded,
                  child: Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: SizedBox(
                      height: 92,
                      child: ListView.separated(
                        scrollDirection: Axis.horizontal,
                        itemCount: rotations.length,
                        separatorBuilder: (_, _) => const SizedBox(width: 10),
                        itemBuilder: (context, index) {
                          final item = rotations[index];
                          final parsed = extractDepartmentRotationItem(item);
                          final title = parsed.title;
                          final subtitle = parsed.subtitle;
                          final url = parsed.linkUrl;
                          return ConstrainedBox(
                            constraints: const BoxConstraints(
                              minWidth: 220,
                              maxWidth: 320,
                            ),
                            child: InkWell(
                              borderRadius: BorderRadius.circular(12),
                              onTap: url.isEmpty
                                  ? null
                                  : () => unawaited(
                                      openAuthenticatedWebView(
                                        context,
                                        title: title.isNotEmpty
                                            ? title
                                            : '部门轮播',
                                        url: _normalizeInfoUrl(url),
                                        subtitle: 'INFO 部门子站',
                                      ),
                                    ),
                              child: ThudoSurface(
                                tone: ThudoSurfaceTone.raised,
                                padding: const EdgeInsets.all(12),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Text(
                                      title.isNotEmpty
                                          ? title
                                          : '轮播卡片 ${index + 1}',
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: Theme.of(context)
                                          .textTheme
                                          .titleSmall
                                          ?.copyWith(
                                            fontWeight: FontWeight.w600,
                                          ),
                                    ),
                                    if (subtitle.isNotEmpty) ...[
                                      const SizedBox(height: 4),
                                      Text(
                                        subtitle,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: Theme.of(context)
                                            .textTheme
                                            .bodySmall
                                            ?.copyWith(color: colors.muted),
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 14),
              ],
            );
          },
        ),
        // 4. Detail Section Switcher (栏目与文章 / 更多资讯 / 专属应用)
        Wrap(
          key: const Key('info_department_detail_section_tabs'),
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final section in _DepartmentDetailSection.values)
              ThudoFilterPill(
                key: Key('info_department_section_${section.name}'),
                label: section.label,
                icon: switch (section) {
                  _DepartmentDetailSection.columns => Icons.folder_open_rounded,
                  _DepartmentDetailSection.news => Icons.newspaper_rounded,
                  _DepartmentDetailSection.apps => Icons.apps_rounded,
                },
                selected: _activeSection == section,
                expand: false,
                onPressed: () => _switchDetailSection(section),
              ),
          ],
        ),
        const SizedBox(height: 12),
        if (_activeSection == _DepartmentDetailSection.columns)
          _buildColumnsSection(
            context,
            colors,
            columnsAsync: columnsAsync,
            mergedColumns: mergedColumns,
            effectiveDwh: effectiveDwh,
          )
        else if (_activeSection == _DepartmentDetailSection.news)
          _buildNewsSection(context, colors, mergedColumns: mergedColumns)
        else
          _buildAppsSection(context, colors),
      ],
    );
  }

  Widget _buildColumnsSection(
    BuildContext context,
    OverviewColors colors, {
    required AsyncValue<List<Map<String, dynamic>>> columnsAsync,
    required List<_MergedDepartmentColumn> mergedColumns,
    required String effectiveDwh,
  }) {
    if (columnsAsync.isLoading && !columnsAsync.hasValue && mergedColumns.isEmpty) {
      return const ThudoListSkeleton(itemCount: 4, dense: true);
    }
    if (columnsAsync.hasError && mergedColumns.isEmpty) {
      return ThudoSurface(
        padding: const EdgeInsets.all(16),
        child: Text(infoPortalFailureMessage(columnsAsync.error!)),
      );
    }
    if (mergedColumns.isEmpty) {
      return const ThudoEmptyStateCard(
        icon: Icons.view_list_outlined,
        title: '暂无部门栏目信息',
        subtitle: '当前部门子站未返回新闻或服务栏目数据。',
        compact: true,
      );
    }

    return Column(
      key: const Key('info_department_columns_section'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          '部门栏目（${mergedColumns.length}）',
          style: Theme.of(context).textTheme.titleSmall?.copyWith(
            fontWeight: FontWeight.w700,
            color: colors.ink,
          ),
        ),
        const SizedBox(height: 8),
        for (var i = 0; i < mergedColumns.length; i++) ...[
          Builder(
            builder: (context) {
              final col = mergedColumns[i];
              final isSelected =
                  col.lmid.isNotEmpty && _selectedColumnLmid == col.lmid;
              return Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    InkWell(
                      borderRadius: BorderRadius.circular(12),
                      onTap: col.lmid.isNotEmpty
                          ? () {
                              if (isSelected) {
                                setState(() {
                                  _selectedColumnLmid = null;
                                  _selectedColumnName = null;
                                });
                              } else {
                                unawaited(
                                  _loadColumnArticles(
                                    column: col,
                                    fallbackDwh: effectiveDwh,
                                  ),
                                );
                              }
                            }
                          : (col.url.isEmpty
                                ? null
                                : () => unawaited(
                                    openAuthenticatedWebView(
                                      context,
                                      title: col.name.isNotEmpty
                                          ? col.name
                                          : '部门栏目',
                                      url: _normalizeInfoUrl(col.url),
                                      subtitle: 'INFO 部门栏目',
                                    ),
                                  )),
                      child: ThudoSurface(
                        tone: isSelected
                            ? ThudoSurfaceTone.subtle
                            : ThudoSurfaceTone.raised,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 12,
                        ),
                        child: Row(
                          children: [
                            Icon(
                              isSelected
                                  ? Icons.folder_rounded
                                  : Icons.folder_open_rounded,
                              size: 18,
                              color: colors.primary,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    col.name.isNotEmpty
                                        ? col.name
                                        : '栏目 ${i + 1}',
                                    style: Theme.of(context)
                                        .textTheme
                                        .titleSmall
                                        ?.copyWith(fontWeight: FontWeight.w600),
                                  ),
                                  if (col.lmid.isNotEmpty)
                                    Text(
                                      'ID: ${col.lmid}',
                                      style: Theme.of(context)
                                          .textTheme
                                          .labelSmall
                                          ?.copyWith(color: colors.muted),
                                    ),
                                ],
                              ),
                            ),
                            if (col.url.isNotEmpty)
                              ThudoIconButton(
                                tooltip: '在浏览器中打开栏目',
                                onPressed: () => unawaited(
                                  openAuthenticatedWebView(
                                    context,
                                    title: col.name.isNotEmpty
                                        ? col.name
                                        : '部门栏目',
                                    url: _normalizeInfoUrl(col.url),
                                    subtitle: 'INFO 部门栏目',
                                  ),
                                ),
                                icon: Icon(
                                  Icons.open_in_new_rounded,
                                  size: 16,
                                  color: colors.muted,
                                ),
                              ),
                            if (col.lmid.isNotEmpty)
                              ThudoExpandChevron(
                                expanded: isSelected,
                                size: 18,
                                color: colors.muted,
                              ),
                          ],
                        ),
                      ),
                    ),
                    if (isSelected)
                      Padding(
                        padding: const EdgeInsets.only(top: 6, left: 10),
                        child: _buildSelectedColumnArticles(context, colors),
                      ),
                  ],
                ),
              );
            },
          ),
        ],
      ],
    );
  }

  Widget _buildSelectedColumnArticles(
    BuildContext context,
    OverviewColors colors,
  ) {
    if (_loadingColumnArticles) {
      return const ThudoListSkeleton(itemCount: 3, dense: true);
    }
    if (_columnArticlesError != null) {
      return ThudoSurface(
        padding: const EdgeInsets.all(12),
        child: Text(
          _columnArticlesError!,
          style: Theme.of(
            context,
          ).textTheme.bodySmall?.copyWith(color: colors.danger),
        ),
      );
    }
    if (_columnArticles.isEmpty) {
      return ThudoSurface(
        tone: ThudoSurfaceTone.subtle,
        padding: const EdgeInsets.all(12),
        child: Text(
          '栏目「${_selectedColumnName ?? ''}」暂无文章。',
          style: Theme.of(
            context,
          ).textTheme.bodySmall?.copyWith(color: colors.muted),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final article in _columnArticles) ...[
          _DepartmentArticleCard(
            article: article,
            colors: colors,
            onTap: () => _openArticle(article),
          ),
          const SizedBox(height: 6),
        ],
      ],
    );
  }

  Widget _buildNewsSection(
    BuildContext context,
    OverviewColors colors, {
    required List<_MergedDepartmentColumn> mergedColumns,
  }) {
    final page = _newsPage;
    final items = page?.items ?? const <DepartmentColumnArticle>[];
    final totalPages = page?.totalPages;
    final hasPrev = _newsCurrentPage > 1;
    final hasNext = totalPages != null
        ? _newsCurrentPage < totalPages
        : items.length >= (page?.pageSize ?? 20);

    return Column(
      key: const Key('info_department_news_section'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (mergedColumns.isNotEmpty) ...[
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              ThudoFilterPill(
                label: '全部栏目',
                selected: _newsFilterLmid == null,
                expand: false,
                onPressed: () => unawaited(_loadNewsPage(page: 1, lmid: null)),
              ),
              for (final col in mergedColumns)
                if (col.lmid.isNotEmpty)
                  ThudoFilterPill(
                    label: col.name.isNotEmpty ? col.name : col.lmid,
                    selected: _newsFilterLmid == col.lmid,
                    expand: false,
                    onPressed: () =>
                        unawaited(_loadNewsPage(page: 1, lmid: col.lmid)),
                  ),
            ],
          ),
          const SizedBox(height: 10),
        ],
        if (_loadingNewsPage && items.isEmpty)
          const ThudoListSkeleton(itemCount: 5, dense: true)
        else if (_newsPageError != null && items.isEmpty)
          ThudoSurface(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                Icon(Icons.error_outline_rounded, color: colors.danger),
                const SizedBox(width: 8),
                Expanded(child: Text(_newsPageError!)),
                ThudoButton(
                  variant: FButtonVariant.secondary,
                  size: FButtonSizeVariant.sm,
                  onPress: () => unawaited(
                    _loadNewsPage(
                      page: _newsCurrentPage,
                      lmid: _newsFilterLmid,
                    ),
                  ),
                  child: const Text('重试'),
                ),
              ],
            ),
          )
        else if (items.isEmpty)
          const ThudoEmptyStateCard(
            icon: Icons.newspaper_outlined,
            title: '暂无子站资讯',
            subtitle: '当前筛选条件下未返回部门子站资讯。',
            compact: true,
          )
        else ...[
          Row(
            children: [
              Expanded(
                child: Text(
                  '第 $_newsCurrentPage${totalPages != null ? ' / $totalPages' : ''} 页'
                  '${page?.totalCount != null ? ' · 共 ${page!.totalCount} 条' : ''}',
                  style: Theme.of(
                    context,
                  ).textTheme.bodySmall?.copyWith(color: colors.muted),
                ),
              ),
              if (_loadingNewsPage)
                const SizedBox(
                  width: 14,
                  height: 14,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
            ],
          ),
          const SizedBox(height: 8),
          for (final article in items) ...[
            _DepartmentArticleCard(
              article: article,
              colors: colors,
              onTap: () => _openArticle(article),
            ),
            const SizedBox(height: 8),
          ],
          if (hasPrev || hasNext) ...[
            const SizedBox(height: 4),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                ThudoButton(
                  variant: FButtonVariant.outline,
                  size: FButtonSizeVariant.sm,
                  mainAxisSize: MainAxisSize.min,
                  onPress: hasPrev && !_loadingNewsPage
                      ? () => unawaited(
                          _loadNewsPage(
                            page: _newsCurrentPage - 1,
                            lmid: _newsFilterLmid,
                          ),
                        )
                      : null,
                  child: const Text('上一页'),
                ),
                const SizedBox(width: 12),
                ThudoButton(
                  variant: FButtonVariant.outline,
                  size: FButtonSizeVariant.sm,
                  mainAxisSize: MainAxisSize.min,
                  onPress: hasNext && !_loadingNewsPage
                      ? () => unawaited(
                          _loadNewsPage(
                            page: _newsCurrentPage + 1,
                            lmid: _newsFilterLmid,
                          ),
                        )
                      : null,
                  child: const Text('下一页'),
                ),
              ],
            ),
          ],
        ],
      ],
    );
  }

  Widget _buildAppsSection(BuildContext context, OverviewColors colors) {
    final page = _appsPage;
    final items = page?.items ?? const <DepartmentAppItem>[];
    final hasPrev = _appsCurrentPage > 1;
    final hasNext =
        page?.totalCount != null &&
        _appsCurrentPage * 20 < page!.totalCount! &&
        items.isNotEmpty;

    return Column(
      key: const Key('info_department_apps_section'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_loadingAppsPage && items.isEmpty)
          const ThudoListSkeleton(itemCount: 4, dense: true)
        else if (_appsPageError != null && items.isEmpty)
          ThudoSurface(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                Icon(Icons.error_outline_rounded, color: colors.danger),
                const SizedBox(width: 8),
                Expanded(child: Text(_appsPageError!)),
                ThudoButton(
                  variant: FButtonVariant.secondary,
                  size: FButtonSizeVariant.sm,
                  onPress: () => unawaited(_loadAppsPage(page: _appsCurrentPage)),
                  child: const Text('重试'),
                ),
              ],
            ),
          )
        else if (items.isEmpty)
          const ThudoEmptyStateCard(
            icon: Icons.apps_outlined,
            title: '暂无专属应用',
            subtitle: '当前部门子站未配置专属应用服务。',
            compact: true,
          )
        else ...[
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text(
              '专属应用（第 $_appsCurrentPage 页${page?.totalCount != null ? ' · 共 ${page!.totalCount} 项' : ' · 本页 ${items.length} 项'}）',
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(color: colors.muted),
            ),
          ),
          for (final app in items) ...[
            InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: () => unawaited(_openDepartmentApp(app)),
              child: ThudoSurface(
                tone: ThudoSurfaceTone.raised,
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 12,
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.apps_rounded,
                      size: 20,
                      color: colors.primary,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  app.name.isNotEmpty ? app.name : app.yyfwid,
                                  style: Theme.of(context).textTheme.titleSmall
                                      ?.copyWith(fontWeight: FontWeight.w600),
                                ),
                              ),
                              if (app.category?.trim().isNotEmpty == true)
                                ThudoStatusPill(
                                  label: app.category!.trim(),
                                  tone: ThudoStatusTone.info,
                                  compact: true,
                                ),
                            ],
                          ),
                          if (app.description?.trim().isNotEmpty == true) ...[
                            const SizedBox(height: 4),
                            Text(
                              app.description!.trim(),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context).textTheme.bodySmall
                                  ?.copyWith(color: colors.muted),
                            ),
                          ],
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
              ),
            ),
            const SizedBox(height: 8),
          ],
          if (hasPrev || hasNext) ...[
            const SizedBox(height: 4),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                ThudoButton(
                  variant: FButtonVariant.outline,
                  size: FButtonSizeVariant.sm,
                  mainAxisSize: MainAxisSize.min,
                  onPress: hasPrev && !_loadingAppsPage
                      ? () =>
                            unawaited(_loadAppsPage(page: _appsCurrentPage - 1))
                      : null,
                  child: const Text('上一页'),
                ),
                const SizedBox(width: 12),
                ThudoButton(
                  variant: FButtonVariant.outline,
                  size: FButtonSizeVariant.sm,
                  mainAxisSize: MainAxisSize.min,
                  onPress: hasNext && !_loadingAppsPage
                      ? () =>
                            unawaited(_loadAppsPage(page: _appsCurrentPage + 1))
                      : null,
                  child: const Text('下一页'),
                ),
              ],
            ),
          ],
        ],
      ],
    );
  }
}

class _DepartmentArticleCard extends StatelessWidget {
  const _DepartmentArticleCard({
    required this.article,
    required this.colors,
    required this.onTap,
  });

  final DepartmentColumnArticle article;
  final OverviewColors colors;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final metaParts = <String>[
      if ((article.lmmc?.trim() ?? '').isNotEmpty) article.lmmc!.trim(),
      if ((article.departmentName?.trim() ?? '').isNotEmpty)
        article.departmentName!.trim(),
      if ((article.publishTime?.trim() ?? '').isNotEmpty)
        article.publishTime!.trim(),
      if (article.readCount != null) '阅读 ${article.readCount}',
    ];

    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: onTap,
      child: ThudoSurface(
        tone: ThudoSurfaceTone.raised,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      if (article.isTop) ...[
                        const ThudoStatusPill(
                          label: '置顶',
                          tone: ThudoStatusTone.primary,
                          compact: true,
                        ),
                        const SizedBox(width: 6),
                      ],
                      if (article.isNew) ...[
                        const ThudoStatusPill(
                          label: '新',
                          tone: ThudoStatusTone.success,
                          compact: true,
                        ),
                        const SizedBox(width: 6),
                      ],
                      Expanded(
                        child: Text(
                          article.title.isNotEmpty
                              ? article.title
                              : article.xxid,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.titleSmall
                              ?.copyWith(
                                fontWeight: FontWeight.w600,
                                color: colors.ink,
                              ),
                        ),
                      ),
                    ],
                  ),
                  if (metaParts.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(
                      metaParts.join(' · '),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(
                        context,
                      ).textTheme.bodySmall?.copyWith(color: colors.muted),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(width: 8),
            Icon(Icons.chevron_right_rounded, size: 18, color: colors.muted),
          ],
        ),
      ),
    );
  }
}

List<_MergedDepartmentColumn> _mergeColumns(
  List<Map<String, dynamic>> rawColumns,
  List<DepartmentColumn> templateColumns, {
  required String fallbackDwh,
}) {
  final result = <_MergedDepartmentColumn>[];
  final seenLmids = <String>{};

  for (final col in rawColumns) {
    final lmid = _pickDeptText(col, const ['lmid', 'id', 'code']);
    final name = _pickDeptText(col, const ['lmmc', 'name', 'title', 'mc']);
    final dwh = _pickDeptText(col, const ['dwh', 'deptCode']);
    final url = _pickDeptText(col, const ['url', 'link', 'href']);
    if (lmid.isNotEmpty) seenLmids.add(lmid);
    result.add(
      _MergedDepartmentColumn(
        lmid: lmid,
        name: name,
        dwh: dwh.isNotEmpty ? dwh : fallbackDwh,
        url: url,
      ),
    );
  }

  for (final col in templateColumns) {
    final lmid = col.lmid.trim();
    if (lmid.isNotEmpty && seenLmids.contains(lmid)) continue;
    if (lmid.isNotEmpty) seenLmids.add(lmid);
    result.add(
      _MergedDepartmentColumn(
        lmid: lmid,
        name: col.name.trim(),
        dwh: (col.dwh?.trim().isNotEmpty ?? false)
            ? col.dwh!.trim()
            : fallbackDwh,
        url: col.url?.trim() ?? '',
      ),
    );
  }

  return result;
}

String _normalizeInfoUrl(String raw) {
  final trimmed = raw.trim();
  if (trimmed.isEmpty) return '';
  if (trimmed.startsWith('http://') || trimmed.startsWith('https://')) {
    return trimmed;
  }
  if (trimmed.startsWith('//')) {
    return 'https:$trimmed';
  }
  if (trimmed.startsWith('/')) {
    return 'https://info2021.tsinghua.edu.cn$trimmed';
  }
  return trimmed;
}

String _pickDeptText(Map<String, dynamic> map, List<String> keys) {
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

String extractDepartmentWebsiteUrl(Map<String, dynamic> infoMap) {
  return _pickDeptText(infoMap, const [
    'website_url',
    'url',
    'wz',
    'website',
    'homeUrl',
  ]);
}

({String title, String subtitle, String linkUrl, String imageUrl})
extractDepartmentRotationItem(Map<String, dynamic> item) {
  return (
    title: _pickDeptText(item, const ['bt', 'title', 'name', 'mc']),
    subtitle: _pickDeptText(item, const ['subtitle', 'desc', 'fbsj', 'date']),
    linkUrl: _pickDeptText(item, const ['link_url', 'url', 'link', 'href']),
    imageUrl: _pickDeptText(item, const [
      'image_url',
      'imageUrl',
      'cover_url',
      'coverUrl',
      'picUrl',
      'imgUrl',
    ]),
  );
}
