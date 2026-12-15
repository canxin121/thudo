import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:thukit/info_portal.dart';

import '../../core/core.dart' hide ThudoColors;
import '../../state/thukit_client_provider.dart';
import '../../state/thukit_info_portal_controller.dart';
import '../overview/overview_theme.dart';
import '../overview/widgets/overview_components.dart' as overview;
import '../public_campus/phonebook_page.dart';

const String _roamingAppBaseUrl =
    'https://info.tsinghua.edu.cn/f/info/portal_fg/common/roamingToApp?yyfwid=';

const int _kDefaultVisibleAppsPageSize = 40;

typedef _PortalAppSizeQuery = ({
  String? categoryCode,
  String? departmentCode,
  String? keyword,
});

Future<InfoPortalClient?> _resolveDirectoryInfoPortalClient(Ref ref) async {
  final gateway = await ref.watch(thuKitInfoPortalProvider.future);
  if (gateway is! ClientInfoPortalGateway) return null;
  final client = await ref.watch(thuKitClientProvider.future);
  return client.infoPortal;
}

Future<InfoPortalClient?> _readDirectoryInfoPortalClient(WidgetRef ref) async {
  final gateway = await ref.read(thuKitInfoPortalProvider.future);
  if (gateway is! ClientInfoPortalGateway) return null;
  final client = await ref.read(thuKitClientProvider.future);
  return client.infoPortal;
}

final _portalAppSizeProvider =
    FutureProvider.autoDispose.family<int?, _PortalAppSizeQuery>((
      ref,
      query,
    ) async {
      final infoPortal = await _resolveDirectoryInfoPortalClient(ref);
      if (infoPortal == null) return null;
      final keyword = query.keyword?.trim();
      return infoPortal.portalAppSize(
        categoryCodes: query.categoryCode != null && query.categoryCode!.isNotEmpty
            ? <String>[query.categoryCode!]
            : const <String>[],
        departmentCodes:
            query.departmentCode != null && query.departmentCode!.isNotEmpty
            ? <String>[query.departmentCode!]
            : const <String>[],
        keyword: keyword != null && keyword.isNotEmpty ? keyword : null,
      );
    }, retry: (_, _) => null);

final _portalCommonAppsByCategoryProvider = FutureProvider.autoDispose
    .family<List<PortalAppCategoryGroup>, String>((ref, ywlbm) async {
      final trimmed = ywlbm.trim();
      if (trimmed.isEmpty) return const <PortalAppCategoryGroup>[];
      final infoPortal = await _resolveDirectoryInfoPortalClient(ref);
      if (infoPortal == null) return const <PortalAppCategoryGroup>[];
      return infoPortal.commonAppsByCategory(trimmed);
    }, retry: (_, _) => null);

/// INFO Portal App Directory & Department Service Phonebook page.
class InfoPortalDirectoryPage extends ConsumerStatefulWidget {
  const InfoPortalDirectoryPage({super.key, this.initialTabIndex = 0});

  final int initialTabIndex;

  @override
  ConsumerState<InfoPortalDirectoryPage> createState() =>
      _InfoPortalDirectoryPageState();
}

class _InfoPortalDirectoryPageState
    extends ConsumerState<InfoPortalDirectoryPage> {
  final TextEditingController _appSearchController = TextEditingController();
  final TextEditingController _deptSearchController = TextEditingController();
  final TextEditingController _unifiedSearchController =
      TextEditingController();

  String _appQuery = '';
  String? _selectedCategory;
  String? _selectedCategoryCode;
  String? _selectedDepartment;
  String? _selectedDepartmentCode;
  bool _favoritesOnly = false;
  bool _likedOnly = false;
  int _visibleAppsLimit = _kDefaultVisibleAppsPageSize;
  final Map<String, bool> _favoriteOverrides = <String, bool>{};
  final Set<String> _togglingAppIds = <String>{};
  final Map<String, bool> _likedOverrides = <String, bool>{};
  final Set<String> _togglingLikeAppIds = <String>{};

  String _deptQuery = '';
  final Set<String> _expandedUnitCodes = <String>{};
  String _activeServiceGuideQuery = '';
  bool _loadingServiceGuide = false;
  String? _serviceGuideError;
  List<DepartmentServiceItem> _serviceGuideResults =
      const <DepartmentServiceItem>[];
  int _serviceGuideGeneration = 0;

  String _activeUnifiedQuery = '';
  String? _unifiedKindFilter;
  bool _unifiedTitleOnly = false;
  bool _unifiedMatchExact = false;
  bool _loadingUnified = false;
  bool _loadingMoreUnified = false;
  String? _unifiedError;
  PortalUnifiedSearchCounts? _unifiedCounts;
  List<InfoSearchFacetBucket> _unifiedFacetsXnzx =
      const <InfoSearchFacetBucket>[];
  List<InfoSearchFacetBucket> _unifiedFacetsHdrc =
      const <InfoSearchFacetBucket>[];
  List<InfoSearchFacetBucket> _unifiedFacetsYyfw =
      const <InfoSearchFacetBucket>[];
  List<PortalUnifiedSearchItem> _unifiedItems =
      const <PortalUnifiedSearchItem>[];
  int _unifiedPage = 1;
  bool _unifiedHasMore = false;
  late int _viewIndex;
  int _unifiedGeneration = 0;

  @override
  void initState() {
    super.initState();
    _viewIndex = widget.initialTabIndex.clamp(0, 2).toInt();
  }

  @override
  void dispose() {
    _appSearchController.dispose();
    _deptSearchController.dispose();
    _unifiedSearchController.dispose();
    super.dispose();
  }

  void _refreshAll() {
    setState(() {
      _favoriteOverrides.clear();
      _likedOverrides.clear();
    });
    ref.invalidate(infoPortalAppsCatalogProvider);
    ref.invalidate(infoRecommendedAppsProvider);
    ref.invalidate(infoHotAppsProvider);
    ref.invalidate(infoSelfLikedAppsProvider);
    ref.invalidate(_portalAppSizeProvider);
    if (_selectedCategoryCode != null) {
      ref.invalidate(
        _portalCommonAppsByCategoryProvider(_selectedCategoryCode!),
      );
    }
    if (_selectedDepartmentCode != null) {
      ref.invalidate(infoDeptHotAppsProvider(_selectedDepartmentCode!));
    }
    ref.invalidate(infoDepartmentGuideUnitsProvider);
    for (final code in _expandedUnitCodes) {
      ref.invalidate(infoDepartmentPhonebookProvider(code));
    }
    if (_activeServiceGuideQuery.isNotEmpty) {
      unawaited(_searchServiceGuide(_activeServiceGuideQuery));
    }
    if (_activeUnifiedQuery.isNotEmpty) {
      unawaited(_runUnifiedSearch(reset: true));
    }
  }

  bool _isAppFavorited(PortalAppEntry app) =>
      _favoriteOverrides[app.yyfwId] ?? app.isFavorited;

  Set<String> _currentSelfLikedIds() =>
      (ref.read(infoSelfLikedAppsProvider).value ?? const <String>[]).toSet();

  bool _isAppLiked(PortalAppEntry app, [Set<String>? selfLikedIds]) =>
      _likedOverrides[app.yyfwId] ??
      (selfLikedIds ?? _currentSelfLikedIds()).contains(app.yyfwId);

  Future<void> _recordSearchKeyword(String rawKeyword) async {
    final keyword = rawKeyword.trim();
    if (keyword.isEmpty) return;
    try {
      final client = await ref.read(thuKitInfoPortalProvider.future);
      await client.recordSearchHistory(keyword);
      if (mounted) {
        ref.invalidate(infoPortalSearchHistoryProvider);
      }
    } on Object {
      // Recording search history is best-effort.
    }
  }

  Future<void> _toggleAppFavorite(PortalAppEntry app) async {
    if (_togglingAppIds.contains(app.yyfwId)) return;
    final previous = _isAppFavorited(app);
    final next = !previous;

    setState(() {
      _togglingAppIds.add(app.yyfwId);
      _favoriteOverrides[app.yyfwId] = next;
    });

    try {
      final client = await ref.read(thuKitInfoPortalProvider.future);
      await client.setPortalAppFavorite(app.yyfwId, favorited: next);
      if (!mounted) return;
      showThudoToast(context, next ? '已收藏“${app.name}”' : '已取消收藏“${app.name}”');
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _favoriteOverrides[app.yyfwId] = previous;
      });
      showThudoToast(context, infoPortalFailureMessage(error));
    } finally {
      if (mounted) {
        setState(() {
          _togglingAppIds.remove(app.yyfwId);
        });
      }
    }
  }

  Future<void> _toggleAppLike(PortalAppEntry app) async {
    if (_togglingLikeAppIds.contains(app.yyfwId)) return;
    final previous = _isAppLiked(app);
    final next = !previous;

    setState(() {
      _togglingLikeAppIds.add(app.yyfwId);
      _likedOverrides[app.yyfwId] = next;
    });

    try {
      final client = await ref.read(thuKitInfoPortalProvider.future);
      await client.setPortalAppLike(app.yyfwId, liked: next);
      if (!mounted) return;
      showThudoToast(context, next ? '已点赞“${app.name}”' : '已取消点赞“${app.name}”');
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _likedOverrides[app.yyfwId] = previous;
      });
      showThudoToast(context, infoPortalFailureMessage(error));
    } finally {
      if (mounted) {
        setState(() {
          _togglingLikeAppIds.remove(app.yyfwId);
        });
      }
    }
  }

  Future<void> _searchServiceGuide(String rawKeyword) async {
    final keyword = rawKeyword.trim();
    if (keyword.isEmpty) {
      setState(() {
        _activeServiceGuideQuery = '';
        _loadingServiceGuide = false;
        _serviceGuideError = null;
        _serviceGuideResults = const <DepartmentServiceItem>[];
      });
      return;
    }

    final generation = ++_serviceGuideGeneration;
    setState(() {
      _activeServiceGuideQuery = keyword;
      _loadingServiceGuide = true;
      _serviceGuideError = null;
    });

    try {
      final client = await ref.read(thuKitInfoPortalProvider.future);
      final items = await client.searchDepartmentServiceItems(keyword);
      if (!mounted || generation != _serviceGuideGeneration) return;
      setState(() {
        _serviceGuideResults = items;
        _loadingServiceGuide = false;
        _serviceGuideError = null;
      });
    } catch (error) {
      if (!mounted || generation != _serviceGuideGeneration) return;
      setState(() {
        _loadingServiceGuide = false;
        _serviceGuideError = infoPortalFailureMessage(error);
      });
    }
  }

  Future<void> _runUnifiedSearch({required bool reset}) async {
    final keyword = reset
        ? _unifiedSearchController.text.trim()
        : _activeUnifiedQuery;
    if (keyword.isEmpty) {
      setState(() {
        _activeUnifiedQuery = '';
        _unifiedKindFilter = null;
        _loadingUnified = false;
        _loadingMoreUnified = false;
        _unifiedError = null;
        _unifiedCounts = null;
        _unifiedFacetsXnzx = const <InfoSearchFacetBucket>[];
        _unifiedFacetsHdrc = const <InfoSearchFacetBucket>[];
        _unifiedFacetsYyfw = const <InfoSearchFacetBucket>[];
        _unifiedItems = const <PortalUnifiedSearchItem>[];
        _unifiedPage = 1;
        _unifiedHasMore = false;
      });
      return;
    }

    final targetPage = reset ? 1 : _unifiedPage + 1;
    final generation = ++_unifiedGeneration;
    setState(() {
      _activeUnifiedQuery = keyword;
      if (reset) {
        _unifiedKindFilter = null;
        _loadingUnified = true;
        _unifiedError = null;
      } else {
        _loadingMoreUnified = true;
      }
    });

    try {
      final client = await ref.read(thuKitInfoPortalProvider.future);
      if (reset) {
        unawaited(_recordSearchKeyword(keyword));
        final infoPortal = await _readDirectoryInfoPortalClient(ref);
        final searchType = _unifiedTitleOnly ? 'title' : null;
        final matchExact = _unifiedMatchExact ? true : null;
        final countsFuture = infoPortal != null
            ? infoPortal.unifiedSearchCountsFiltered(
                keyword,
                searchType: searchType,
                matchExact: matchExact,
              )
            : client.unifiedSearchCounts(keyword);
        final searchQuery = InfoSearchQuery(
          keyword: keyword,
          matchExact: _unifiedMatchExact,
          searchType: searchType,
        );
        Future<List<InfoSearchFacetBucket>> safeFacet(
          Future<List<InfoSearchFacetBucket>> Function(InfoSearchQuery) loader,
        ) async {
          if (infoPortal == null) return const <InfoSearchFacetBucket>[];
          try {
            return await loader(searchQuery);
          } on Object {
            return const <InfoSearchFacetBucket>[];
          }
        }

        final (counts, page, facetsXnzx, facetsHdrc, facetsYyfw) = await (
          countsFuture,
          client.unifiedSearch(keyword: keyword, page: targetPage),
          safeFacet((q) => infoPortal!.searchFacetsXnzxTypes(q)),
          safeFacet((q) => infoPortal!.searchFacetsHdrcTypes(q)),
          safeFacet((q) => infoPortal!.searchFacetsYyfwTypes(q)),
        ).wait;
        if (!mounted || generation != _unifiedGeneration) return;
        setState(() {
          _unifiedCounts = counts;
          _unifiedFacetsXnzx = facetsXnzx;
          _unifiedFacetsHdrc = facetsHdrc;
          _unifiedFacetsYyfw = facetsYyfw;
          _unifiedItems = page.items;
          _unifiedPage = page.page;
          _unifiedHasMore = page.hasMore;
          _loadingUnified = false;
          _loadingMoreUnified = false;
          _unifiedError = null;
        });
      } else {
        final page = await client.unifiedSearch(
          keyword: keyword,
          page: targetPage,
        );
        if (!mounted || generation != _unifiedGeneration) return;
        setState(() {
          final seen = _unifiedItems.map((e) => '${e.kind}:${e.id}').toSet();
          final merged = <PortalUnifiedSearchItem>[..._unifiedItems];
          for (final item in page.items) {
            if (seen.add('${item.kind}:${item.id}')) {
              merged.add(item);
            }
          }
          _unifiedItems = merged;
          _unifiedPage = page.page;
          _unifiedHasMore = page.hasMore;
          _loadingMoreUnified = false;
        });
      }
    } catch (error) {
      if (!mounted || generation != _unifiedGeneration) return;
      final message = infoPortalFailureMessage(error);
      setState(() {
        _loadingUnified = false;
        _loadingMoreUnified = false;
        if (reset) {
          _unifiedError = message;
        }
      });
      if (!reset) {
        showThudoToast(context, message);
      }
    }
  }

  Future<void> _openAppDescriptionDialog(PortalAppEntry app) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) => _PortalAppDetailBottomSheet(
        app: app,
        onOpenApp: () {
          Navigator.of(sheetContext).pop();
          _openPortalApp(app);
        },
        onOpenAttachment: (attachment) {
          _openWebUrl(
            attachment.title.isNotEmpty ? attachment.title : '${app.name} 附件',
            attachment.url,
            subtitle: app.name,
          );
        },
      ),
    );
  }

  void _openPortalApp(PortalAppEntry app) {
    final url = '$_roamingAppBaseUrl${Uri.encodeQueryComponent(app.yyfwId)}';
    unawaited(
      openAuthenticatedWebView(
        context,
        title: app.name,
        url: url,
        subtitle: app.departmentName ?? app.categoryName,
      ),
    );
  }

  void _openWebUrl(String title, String rawUrl, {String? subtitle}) {
    final trimmed = rawUrl.trim();
    if (trimmed.isEmpty) return;
    final uri = Uri.tryParse(trimmed);
    if (uri == null) return;
    final resolved = uri.hasScheme
        ? trimmed
        : trimmed.startsWith('//')
        ? 'https:$trimmed'
        : trimmed.startsWith('/')
        ? 'https://info.tsinghua.edu.cn$trimmed'
        : 'https://info.tsinghua.edu.cn/$trimmed';
    unawaited(
      openAuthenticatedWebView(
        context,
        title: title,
        url: resolved,
        subtitle: subtitle,
      ),
    );
  }

  void _toggleDepartmentExpanded(String unitCode) {
    setState(() {
      if (!_expandedUnitCodes.add(unitCode)) {
        _expandedUnitCodes.remove(unitCode);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return ThudoPageScaffold(
      title: const Text('信息门户导航与黄页'),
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
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      ThudoFilterPill(
                        label: '应用导航',
                        icon: Icons.apps_rounded,
                        selected: _viewIndex == 0,
                        expand: false,
                        onPressed: () {
                          if (_viewIndex != 0) {
                            setState(() => _viewIndex = 0);
                          }
                        },
                      ),
                      ThudoFilterPill(
                        label: '院系服务与电话',
                        icon: Icons.contact_phone_outlined,
                        selected: _viewIndex == 1,
                        expand: false,
                        onPressed: () {
                          if (_viewIndex != 1) {
                            setState(() => _viewIndex = 1);
                          }
                        },
                      ),
                      ThudoFilterPill(
                        label: '全站搜索',
                        icon: Icons.search_rounded,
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
                ),
              ),
            ),
          ),
          Expanded(
            child: switch (_viewIndex) {
              1 => _buildDepartmentGuideTab(context),
              2 => _buildUnifiedSearchTab(context),
              _ => _buildAppsCatalogTab(context),
            },
          ),
        ],
      ),
    );
  }

  Widget _buildAppsCatalogTab(BuildContext context) {
    final catalogState = ref.watch(infoPortalAppsCatalogProvider);
    final colors = ThudoColors.of(context);

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1440),
        child: RefreshIndicator(
          onRefresh: () async {
            ref.invalidate(infoPortalAppsCatalogProvider);
            await ref.read(infoPortalAppsCatalogProvider.future).then<void>(
              (_) {},
              onError: (_) {},
            );
          },
          child: Column(
            children: [
              ThudoFixedProgressSlot(
                active: catalogState.isLoading && catalogState.hasValue,
              ),
              Expanded(
                child: catalogState.when(
                  skipLoadingOnRefresh: true,
                  skipLoadingOnReload: true,
                  loading: () => ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(20, 18, 20, 32),
                    children: const [
                      ThudoListSkeleton(itemCount: 6, showLeadingAccent: true),
                    ],
                  ),
                  error: (error, _) => ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(20, 18, 20, 32),
                    children: [
                      _DirectoryErrorCard(
                        message: infoPortalFailureMessage(error),
                        onRetry: () =>
                            ref.invalidate(infoPortalAppsCatalogProvider),
                      ),
                    ],
                  ),
                  data: (groups) {
            final filterTree = ref.watch(infoPortalFilterTreeProvider).value;
            final searchHistory =
                ref.watch(infoPortalSearchHistoryProvider).value;
            final selfLikedIds =
                (ref.watch(infoSelfLikedAppsProvider).value ?? const <String>[])
                    .toSet();
            final recommendedApps =
                ref.watch(infoRecommendedAppsProvider).value ??
                const <PortalAppEntry>[];
            final hotApps = _selectedDepartmentCode != null
                ? (ref
                          .watch(
                            infoDeptHotAppsProvider(_selectedDepartmentCode!),
                          )
                          .value ??
                      const <PortalAppEntry>[])
                : (ref.watch(infoHotAppsProvider).value ??
                      const <PortalAppEntry>[]);
            final historyKeywords = _collectHistoryKeywords(searchHistory);
            final normalizedQuery = _appQuery.trim().toLowerCase();
            final categorySet = <String>{
              for (final group in groups)
                if (group.categoryName.trim().isNotEmpty)
                  group.categoryName.trim(),
              if (filterTree != null)
                for (final node in filterTree.categories)
                  if (node.name.trim().isNotEmpty) node.name.trim(),
            };
            final categoryCodeByName = <String, String>{
              if (filterTree != null)
                for (final node in filterTree.categories)
                  if (node.name.trim().isNotEmpty &&
                      node.code.trim().isNotEmpty)
                    node.name.trim(): node.code.trim(),
            };
            final categories = categorySet.toList(growable: false);
            final treeDepartments =
                filterTree?.departments ?? const <InfoPortalFilterTreeNode>[];
            final effectiveCategoryCode =
                _selectedCategoryCode ??
                (_selectedCategory != null
                    ? categoryCodeByName[_selectedCategory!]
                    : null);
            final serverAppSize = ref
                .watch(
                  _portalAppSizeProvider((
                    categoryCode: effectiveCategoryCode,
                    departmentCode: _selectedDepartmentCode,
                    keyword: normalizedQuery.isEmpty ? null : _appQuery.trim(),
                  )),
                )
                .value;
            final commonByCategoryGroups =
                effectiveCategoryCode != null &&
                    effectiveCategoryCode.isNotEmpty
                ? (ref
                          .watch(
                            _portalCommonAppsByCategoryProvider(
                              effectiveCategoryCode,
                            ),
                          )
                          .value ??
                      const <PortalAppCategoryGroup>[])
                : const <PortalAppCategoryGroup>[];
            final commonByCategoryApps = <PortalAppEntry>[
              for (final grp in commonByCategoryGroups) ...grp.apps,
            ];

            final filteredGroups = <PortalAppCategoryGroup>[];
            var totalAppsCount = 0;
            var matchedAppsCount = 0;

            for (final group in groups) {
              totalAppsCount += group.apps.length;
              if (_selectedCategory != null &&
                  group.categoryName != _selectedCategory) {
                continue;
              }
              final matched = group.apps
                  .where((app) {
                    if (_favoritesOnly && !_isAppFavorited(app)) {
                      return false;
                    }
                    if (_likedOnly && !_isAppLiked(app, selfLikedIds)) {
                      return false;
                    }
                    if (_selectedDepartment != null &&
                        _selectedDepartment!.isNotEmpty) {
                      final deptName = app.departmentName?.trim() ?? '';
                      if (deptName.isEmpty ||
                          (!deptName.contains(_selectedDepartment!) &&
                              !_selectedDepartment!.contains(deptName))) {
                        return false;
                      }
                    }
                    if (normalizedQuery.isEmpty) return true;
                    return _matchesAppQuery(app, normalizedQuery);
                  })
                  .toList(growable: false);

              if (matched.isNotEmpty) {
                matchedAppsCount += matched.length;
                filteredGroups.add(
                  PortalAppCategoryGroup(
                    categoryName: group.categoryName,
                    apps: matched,
                  ),
                );
              }
            }

            final visibleGroups = <PortalAppCategoryGroup>[];
            var shownAppsCount = 0;
            for (final group in filteredGroups) {
              final remaining = _visibleAppsLimit - shownAppsCount;
              if (remaining <= 0) break;
              if (group.apps.length <= remaining) {
                visibleGroups.add(group);
                shownAppsCount += group.apps.length;
              } else {
                visibleGroups.add(
                  PortalAppCategoryGroup(
                    categoryName: group.categoryName,
                    apps: group.apps.take(remaining).toList(growable: false),
                  ),
                );
                shownAppsCount += remaining;
                break;
              }
            }
            final exactTotalApps = serverAppSize ?? matchedAppsCount;
            final hasMoreApps =
                shownAppsCount < matchedAppsCount ||
                (serverAppSize != null && shownAppsCount < serverAppSize);

            return ListView(
              padding: const EdgeInsets.fromLTRB(20, 10, 20, 28),
              children: [
                ThudoSurface(
                  padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      LayoutBuilder(
                        builder: (context, constraints) {
                          final isWide = constraints.maxWidth >= 720;
                          final searchField = ThudoTextField(
                            key: const Key('info_portal_apps_search_field'),
                            controller: _appSearchController,
                            hint: '搜索应用名称、英文名或归属部门（共 $totalAppsCount 项）',
                            prefixIcon: const Icon(
                              Icons.search_rounded,
                              size: 18,
                            ),
                            suffixIcon: _appQuery.isEmpty
                                ? null
                                : ThudoIconButton(
                                    tooltip: '清空搜索',
                                    onPressed: () {
                                      _appSearchController.clear();
                                      setState(() => _appQuery = '');
                                    },
                                    icon: const Icon(
                                      Icons.close_rounded,
                                      size: 16,
                                    ),
                                  ),
                            textInputAction: TextInputAction.search,
                            onSubmitted: (value) {
                              setState(() => _appQuery = value);
                              unawaited(_recordSearchKeyword(value));
                            },
                            onChanged: (value) =>
                                setState(() => _appQuery = value),
                          );
                          final favoriteToggle = ThudoFilterPill(
                            label: '仅看收藏',
                            icon: Icons.star_rounded,
                            selected: _favoritesOnly,
                            expand: false,
                            onPressed: () => setState(() {
                              _favoritesOnly = !_favoritesOnly;
                            }),
                          );
                          final likedToggle = ThudoFilterPill(
                            key: const Key('info_portal_liked_only_pill'),
                            label: selfLikedIds.isEmpty
                                ? '已点赞'
                                : '已点赞 (${selfLikedIds.length})',
                            icon: Icons.thumb_up_rounded,
                            selected: _likedOnly,
                            expand: false,
                            onPressed: () => setState(() {
                              _likedOnly = !_likedOnly;
                            }),
                          );
                          if (isWide) {
                            return Row(
                              crossAxisAlignment: CrossAxisAlignment.center,
                              children: [
                                ConstrainedBox(
                                  constraints: const BoxConstraints(
                                    maxWidth: 400,
                                  ),
                                  child: searchField,
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Align(
                                    alignment: Alignment.centerRight,
                                    child: Wrap(
                                      spacing: 6,
                                      runSpacing: 6,
                                      children: [
                                        favoriteToggle,
                                        likedToggle,
                                      ],
                                    ),
                                  ),
                                ),
                              ],
                            );
                          }
                          return Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              searchField,
                              const SizedBox(height: 8),
                              Wrap(
                                spacing: 6,
                                runSpacing: 6,
                                children: [favoriteToggle, likedToggle],
                              ),
                            ],
                          );
                        },
                      ),
                      if (historyKeywords.isNotEmpty) ...[
                        const SizedBox(height: 7),
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            Icon(
                              Icons.history_rounded,
                              size: 14,
                              color: colors.muted,
                            ),
                            const SizedBox(width: 6),
                            Text(
                              '历史搜索',
                              style: Theme.of(context).textTheme.labelSmall
                                  ?.copyWith(color: colors.muted),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Wrap(
                                spacing: 6,
                                runSpacing: 6,
                                children: [
                                  for (final kw in historyKeywords)
                                    ThudoFilterPill(
                                      key: Key(
                                        'info_portal_apps_history_$kw',
                                      ),
                                      label: kw,
                                      selected: _appQuery.trim() == kw,
                                      expand: false,
                                      onPressed: () {
                                        _appSearchController.text = kw;
                                        setState(() => _appQuery = kw);
                                      },
                                    ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ],
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          ThudoFilterPill(
                            label: '全部',
                            selected:
                                !_favoritesOnly &&
                                !_likedOnly &&
                                _selectedCategory == null &&
                                _selectedDepartment == null,
                            expand: false,
                            onPressed: () => setState(() {
                              _favoritesOnly = false;
                              _likedOnly = false;
                              _selectedCategory = null;
                              _selectedCategoryCode = null;
                              _selectedDepartment = null;
                              _selectedDepartmentCode = null;
                              _visibleAppsLimit = _kDefaultVisibleAppsPageSize;
                            }),
                          ),
                          for (final category in categories)
                            ThudoFilterPill(
                              key: Key('info_portal_cat_filter_$category'),
                              label: category,
                              selected: _selectedCategory == category,
                              expand: false,
                              onPressed: () => setState(() {
                                final same = _selectedCategory == category;
                                _selectedCategory = same ? null : category;
                                _selectedCategoryCode = same
                                    ? null
                                    : categoryCodeByName[category];
                                _visibleAppsLimit =
                                    _kDefaultVisibleAppsPageSize;
                              }),
                            ),
                        ],
                      ),
                      if (treeDepartments.isNotEmpty) ...[
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: [
                            ThudoFilterPill(
                              key: const Key('info_portal_dept_filter_all'),
                              label: '全部部门',
                              selected: _selectedDepartment == null,
                              expand: false,
                              onPressed: () => setState(() {
                                _selectedDepartment = null;
                                _selectedDepartmentCode = null;
                                _visibleAppsLimit =
                                    _kDefaultVisibleAppsPageSize;
                              }),
                            ),
                            for (final dept in treeDepartments)
                              ThudoFilterPill(
                                key: Key(
                                  'info_portal_dept_filter_${dept.code}',
                                ),
                                label: dept.name,
                                selected: _selectedDepartment == dept.name,
                                expand: false,
                                onPressed: () => setState(() {
                                  final same = _selectedDepartment == dept.name;
                                  _selectedDepartment = same ? null : dept.name;
                                  _selectedDepartmentCode = same
                                      ? null
                                      : dept.code;
                                  _visibleAppsLimit =
                                      _kDefaultVisibleAppsPageSize;
                                }),
                              ),
                          ],
                        ),
                      ],
                      if (normalizedQuery.isNotEmpty ||
                          _selectedCategory != null ||
                          _selectedDepartment != null ||
                          _favoritesOnly ||
                          _likedOnly ||
                          serverAppSize != null) ...[
                        const SizedBox(height: 10),
                        Text(
                          serverAppSize != null
                              ? '当前筛选精确共 $exactTotalApps 个应用（已展示 $shownAppsCount / $matchedAppsCount 项）'
                              : '已筛选出 $matchedAppsCount / $totalAppsCount 个应用',
                          key: const Key('info_portal_apps_count_summary'),
                          style: Theme.of(
                            context,
                          ).textTheme.bodySmall?.copyWith(color: colors.muted),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                if (commonByCategoryApps.isNotEmpty &&
                    _selectedCategory != null &&
                    normalizedQuery.isEmpty &&
                    !_favoritesOnly &&
                    !_likedOnly) ...[
                  _buildHighlightAppsSection(
                    context,
                    sectionKey: const Key(
                      'info_portal_common_apps_by_category_section',
                    ),
                    title: '分类常用应用（$_selectedCategory）',
                    icon: Icons.bolt_rounded,
                    apps: commonByCategoryApps,
                    selfLikedIds: selfLikedIds,
                  ),
                  const SizedBox(height: 14),
                ],
                if (recommendedApps.isNotEmpty &&
                    normalizedQuery.isEmpty &&
                    !_favoritesOnly &&
                    !_likedOnly) ...[
                  _buildHighlightAppsSection(
                    context,
                    sectionKey: const Key('info_portal_recommended_section'),
                    title: '为你推荐',
                    icon: Icons.auto_awesome_rounded,
                    apps: recommendedApps,
                    selfLikedIds: selfLikedIds,
                  ),
                  const SizedBox(height: 14),
                ],
                if (hotApps.isNotEmpty &&
                    normalizedQuery.isEmpty &&
                    !_favoritesOnly &&
                    !_likedOnly) ...[
                  _buildHighlightAppsSection(
                    context,
                    sectionKey: const Key('info_portal_hot_apps_section'),
                    title: _selectedDepartmentCode != null
                        ? '热门应用（$_selectedDepartment）'
                        : '热门应用',
                    icon: Icons.local_fire_department_rounded,
                    apps: hotApps,
                    selfLikedIds: selfLikedIds,
                  ),
                  const SizedBox(height: 14),
                ],
                if (visibleGroups.isEmpty)
                  _DirectoryStatusCard(
                    icon: _favoritesOnly
                        ? Icons.star_border_rounded
                        : Icons.search_off_rounded,
                    title: _favoritesOnly ? '当前筛选下暂无收藏应用' : '未找到匹配的应用',
                    subtitle: '请调整关键词或切换分类筛选条件。',
                  )
                else ...[
                  for (final group in visibleGroups) ...[
                    Padding(
                      padding: const EdgeInsets.only(
                        top: 6,
                        bottom: 8,
                        left: 4,
                      ),
                      child: Row(
                        children: [
                          Container(
                            width: 4,
                            height: 16,
                            decoration: BoxDecoration(
                              color: _categoryAccentColor(
                                context,
                                group.categoryName,
                              ),
                              borderRadius: BorderRadius.circular(2),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Flexible(
                            child: Text(
                              group.categoryName.isEmpty
                                  ? '其他应用'
                                  : group.categoryName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context).textTheme.titleSmall
                                  ?.copyWith(
                                    fontWeight: FontWeight.w700,
                                    color: colors.ink,
                                  ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          ThudoStatusPill(
                            label: '${group.apps.length} 项',
                            tone: _categoryStatusTone(group.categoryName),
                            compact: true,
                          ),
                        ],
                      ),
                    ),
                    overview.ThudoSurface(
                      padding: EdgeInsets.zero,
                      leadingAccentColor: _categoryAccentColor(
                        context,
                        group.categoryName,
                      ),
                      child: Column(
                        children: [
                          for (var i = 0; i < group.apps.length; i++) ...[
                            if (i > 0) const ThudoDivider(),
                            _PortalAppTile(
                              app: group.apps[i],
                              categoryAccent: _categoryAccentColor(
                                context,
                                group.categoryName,
                              ),
                              favorited: _isAppFavorited(group.apps[i]),
                              togglingFavorite: _togglingAppIds.contains(
                                group.apps[i].yyfwId,
                              ),
                              liked: _isAppLiked(group.apps[i], selfLikedIds),
                              togglingLike: _togglingLikeAppIds.contains(
                                group.apps[i].yyfwId,
                              ),
                              onTap: () => _openPortalApp(group.apps[i]),
                              onShowDescription: () =>
                                  _openAppDescriptionDialog(group.apps[i]),
                              onToggleFavorite: () =>
                                  _toggleAppFavorite(group.apps[i]),
                              onToggleLike: () => _toggleAppLike(group.apps[i]),
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),
                  ],
                  if (hasMoreApps)
                    Padding(
                      padding: const EdgeInsets.only(top: 2, bottom: 8),
                      child: Center(
                        child: shownAppsCount < matchedAppsCount
                            ? ThudoButton(
                                key: const Key(
                                  'info_portal_load_more_apps_button',
                                ),
                                variant: FButtonVariant.outline,
                                size: FButtonSizeVariant.sm,
                                mainAxisSize: MainAxisSize.min,
                                onPress: () => setState(() {
                                  _visibleAppsLimit +=
                                      _kDefaultVisibleAppsPageSize;
                                }),
                                prefix: const Icon(
                                  Icons.expand_more_rounded,
                                  size: 16,
                                ),
                                child: Text(
                                  '加载更多应用（已展示 $shownAppsCount / $exactTotalApps）',
                                ),
                              )
                            : Text(
                                '已展示全部本地目录项（$shownAppsCount / 服务端共 $exactTotalApps 项）',
                                style: Theme.of(context).textTheme.bodySmall
                                    ?.copyWith(color: colors.muted),
                              ),
                      ),
                    ),
                ],
              ],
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

  Widget _buildHighlightAppsSection(
    BuildContext context, {
    required Key sectionKey,
    required String title,
    required IconData icon,
    required List<PortalAppEntry> apps,
    required Set<String> selfLikedIds,
  }) {
    final colors = ThudoColors.of(context);
    return Column(
      key: sectionKey,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
          child: Row(
            children: [
              Icon(icon, size: 17, color: colors.primary),
              const SizedBox(width: 6),
              Text(
                title,
                style: Theme.of(context).textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: colors.ink,
                ),
              ),
              const SizedBox(width: 6),
              ThudoStatusPill(
                label: '${apps.length} 项',
                tone: ThudoStatusTone.primary,
                compact: true,
              ),
            ],
          ),
        ),
        overview.ThudoSurface(
          padding: EdgeInsets.zero,
          leadingAccentColor: colors.primary,
          child: Column(
            children: [
              for (var i = 0; i < apps.length && i < 8; i++) ...[
                if (i > 0) const ThudoDivider(),
                _PortalAppTile(
                  app: apps[i],
                  categoryAccent: colors.primary,
                  favorited: _isAppFavorited(apps[i]),
                  togglingFavorite: _togglingAppIds.contains(apps[i].yyfwId),
                  liked: _isAppLiked(apps[i], selfLikedIds),
                  togglingLike: _togglingLikeAppIds.contains(apps[i].yyfwId),
                  onTap: () => _openPortalApp(apps[i]),
                  onShowDescription: () => _openAppDescriptionDialog(apps[i]),
                  onToggleFavorite: () => _toggleAppFavorite(apps[i]),
                  onToggleLike: () => _toggleAppLike(apps[i]),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildDepartmentGuideTab(BuildContext context) {
    final unitsState = ref.watch(infoDepartmentGuideUnitsProvider);
    final colors = ThudoColors.of(context);

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1440),
        child: RefreshIndicator(
          onRefresh: () async {
            ref.invalidate(infoDepartmentGuideUnitsProvider);
            await ref.read(infoDepartmentGuideUnitsProvider.future).then<void>(
              (_) {},
              onError: (_) {},
            );
          },
          child: Column(
            children: [
              ThudoFixedProgressSlot(
                active: unitsState.isLoading && unitsState.hasValue,
              ),
              Expanded(
                child: unitsState.when(
                  skipLoadingOnRefresh: true,
                  skipLoadingOnReload: true,
                  loading: () => ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(20, 18, 20, 32),
                    children: const [
                      ThudoListSkeleton(itemCount: 6, showLeadingAccent: true),
                    ],
                  ),
                  error: (error, _) => ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(20, 18, 20, 32),
                    children: [
                      _DirectoryErrorCard(
                        message: infoPortalFailureMessage(error),
                        onRetry: () =>
                            ref.invalidate(infoDepartmentGuideUnitsProvider),
                      ),
                    ],
                  ),
                  data: (units) {
                    final normalizedQuery = _deptQuery.trim().toLowerCase();
                    final filteredUnits = normalizedQuery.isEmpty
                        ? units
                        : units
                              .where(
                                (unit) =>
                                    unit.name.toLowerCase().contains(
                                      normalizedQuery,
                                    ) ||
                                    unit.code.toLowerCase().contains(
                                      normalizedQuery,
                                    ),
                              )
                              .toList(growable: false);

                    return ListView(
                        physics: const AlwaysScrollableScrollPhysics(),
                        padding: const EdgeInsets.fromLTRB(20, 10, 20, 28),
                        children: [
                ThudoSurface(
                  padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Icon(
                            Icons.call_rounded,
                            size: 16,
                            color: colors.primary,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              '完整校内办公电话与简称反查请使用「93001 校内电话查号」',
                              style: Theme.of(context).textTheme.bodySmall
                                  ?.copyWith(color: colors.muted),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: ThudoButton(
                          key: const Key(
                            'info_portal_open_phonebook_button',
                          ),
                          variant: FButtonVariant.secondary,
                          size: FButtonSizeVariant.sm,
                          mainAxisSize: MainAxisSize.min,
                          prefix: const Icon(
                            Icons.phone_in_talk_rounded,
                            size: 15,
                          ),
                          onPress: () {
                            Navigator.of(context).push(
                              MaterialPageRoute<void>(
                                builder: (_) => const PhonebookPage(),
                              ),
                            );
                          },
                          child: const Text('前往 93001 校内电话查号'),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                ThudoSurface(
                  padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: ThudoTextField(
                              key: const Key('info_portal_dept_search_field'),
                              controller: _deptSearchController,
                              hint: '搜索院系名称或校机关服务指南（共 ${units.length} 个单位）',
                              textInputAction: TextInputAction.search,
                              onSubmitted: _searchServiceGuide,
                              prefixIcon: const Icon(
                                Icons.search_rounded,
                                size: 18,
                              ),
                              suffixIcon: _deptQuery.isEmpty &&
                                      _activeServiceGuideQuery.isEmpty
                                  ? null
                                  : ThudoIconButton(
                                      tooltip: '清空搜索',
                                      onPressed: () {
                                        _deptSearchController.clear();
                                        setState(() {
                                          _deptQuery = '';
                                          _activeServiceGuideQuery = '';
                                          _loadingServiceGuide = false;
                                          _serviceGuideError = null;
                                          _serviceGuideResults =
                                              const <DepartmentServiceItem>[];
                                        });
                                      },
                                      icon: const Icon(
                                        Icons.close_rounded,
                                        size: 16,
                                      ),
                                    ),
                              onChanged: (value) =>
                                  setState(() => _deptQuery = value),
                            ),
                          ),
                          const SizedBox(width: 10),
                          ThudoButton(
                            key: const Key('info_portal_service_search_button'),
                            variant: FButtonVariant.primary,
                            size: FButtonSizeVariant.sm,
                            onPress: _loadingServiceGuide
                                ? null
                                : () => _searchServiceGuide(
                                    _deptSearchController.text,
                                  ),
                            prefix: _loadingServiceGuide
                                ? const ThudoActivityIndicator(size: 14)
                                : const Icon(Icons.search_rounded, size: 16),
                            child: const Text('搜服务指南'),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Text(
                        '输入关键词可实时筛选院系黄页，点击“搜服务指南”可全站检索校机关办事服务事项。',
                        style: Theme.of(
                          context,
                        ).textTheme.bodySmall?.copyWith(color: colors.muted),
                      ),
                    ],
                  ),
                ),
                if (_activeServiceGuideQuery.isNotEmpty) ...[
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Container(
                        width: 4,
                        height: 16,
                        decoration: BoxDecoration(
                          color: colors.primary,
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          '校机关服务指南：“$_activeServiceGuideQuery”',
                          style: Theme.of(context).textTheme.titleSmall
                              ?.copyWith(
                                fontWeight: FontWeight.w700,
                                color: colors.ink,
                              ),
                        ),
                      ),
                      ThudoButton(
                        variant: FButtonVariant.ghost,
                        size: FButtonSizeVariant.xs,
                        onPress: () => setState(() {
                          _activeServiceGuideQuery = '';
                          _serviceGuideError = null;
                          _serviceGuideResults =
                              const <DepartmentServiceItem>[];
                        }),
                        child: const Text('收起结果'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  if (_loadingServiceGuide)
                    const _DirectoryStatusCard(
                      icon: Icons.support_agent_rounded,
                      title: '正在检索校机关服务指南…',
                      loading: true,
                    )
                  else if (_serviceGuideError != null)
                    _DirectoryErrorCard(
                      message: _serviceGuideError!,
                      onRetry: () =>
                          _searchServiceGuide(_activeServiceGuideQuery),
                    )
                  else if (_serviceGuideResults.isEmpty)
                    const _DirectoryStatusCard(
                      icon: Icons.search_off_rounded,
                      title: '未找到匹配的校机关服务指南',
                      subtitle: '可以更换关键词重试，或在下方浏览院系办公电话。',
                    )
                  else
                    for (final item in _serviceGuideResults) ...[
                      _DepartmentServiceItemCard(
                        item: item,
                        onOpenOnline: item.onlineUrl == null ||
                                item.onlineUrl!.trim().isEmpty
                            ? null
                            : () => _openWebUrl(
                                item.title,
                                item.onlineUrl!,
                                subtitle: item.departmentName,
                              ),
                      ),
                      const SizedBox(height: 10),
                    ],
                ],
                const SizedBox(height: 14),
                if (filteredUnits.isEmpty)
                  const _DirectoryStatusCard(
                    icon: Icons.domain_disabled_rounded,
                    title: '未找到匹配的院系或部门',
                    subtitle: '请尝试输入其他关键词。',
                  )
                else
                  ThudoCardGrid(
                    minCardWidth: 420,
                    maxColumns: 2,
                    gap: 12,
                    equalHeights: false,
                    children: [
                      for (final unit in filteredUnits)
                        _DepartmentUnitCard(
                          unit: unit,
                          expanded: _expandedUnitCodes.contains(unit.code),
                          onToggle: () => _toggleDepartmentExpanded(unit.code),
                        ),
                    ],
                  ),
              ],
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

  Widget _buildUnifiedSearchTab(BuildContext context) {
    final colors = ThudoColors.of(context);
    final counts = _unifiedCounts;
    final filteredItems = _unifiedKindFilter == null
        ? _unifiedItems
        : _unifiedItems
              .where((item) => item.kind == _unifiedKindFilter)
              .toList(growable: false);

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1440),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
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
                          key: const Key('info_portal_unified_search_field'),
                          controller: _unifiedSearchController,
                          hint: '全站联合搜索新闻、活动、应用与个人服务',
                          textInputAction: TextInputAction.search,
                          onSubmitted: (_) => _runUnifiedSearch(reset: true),
                          onChanged: (_) => setState(() {}),
                          prefixIcon: const Icon(
                            Icons.travel_explore_rounded,
                            size: 18,
                          ),
                          suffixIcon: _unifiedSearchController.text.isEmpty
                              ? null
                              : ThudoIconButton(
                                  tooltip: '清空搜索',
                                  onPressed: () {
                                    _unifiedSearchController.clear();
                                    unawaited(_runUnifiedSearch(reset: true));
                                  },
                                  icon: const Icon(
                                    Icons.close_rounded,
                                    size: 16,
                                  ),
                                ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      ThudoButton(
                        key: const Key('info_portal_unified_search_button'),
                        variant: FButtonVariant.primary,
                        size: FButtonSizeVariant.sm,
                        onPress: _loadingUnified
                            ? null
                            : () => _runUnifiedSearch(reset: true),
                        prefix: const Icon(Icons.search_rounded, size: 16),
                        child: const Text('搜索'),
                      ),
                    ],
                  ),
                  Builder(
                    builder: (context) {
                      final unifiedHistory = _collectHistoryKeywords(
                        ref.watch(infoPortalSearchHistoryProvider).value,
                      );
                      if (unifiedHistory.isEmpty) {
                        return const SizedBox.shrink();
                      }
                      return Padding(
                        padding: const EdgeInsets.only(top: 10),
                        child: Row(
                          children: [
                            Icon(
                              Icons.history_rounded,
                              size: 14,
                              color: colors.muted,
                            ),
                            const SizedBox(width: 6),
                            Text(
                              '历史搜索',
                              style: Theme.of(context).textTheme.labelSmall
                                  ?.copyWith(color: colors.muted),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Wrap(
                                spacing: 6,
                                runSpacing: 6,
                                children: [
                                  for (final kw in unifiedHistory)
                                    ThudoFilterPill(
                                      key: Key(
                                        'info_portal_unified_history_$kw',
                                      ),
                                      label: kw,
                                      selected: _activeUnifiedQuery == kw,
                                      expand: false,
                                      onPressed: () {
                                        _unifiedSearchController.text = kw;
                                        unawaited(
                                          _runUnifiedSearch(reset: true),
                                        );
                                      },
                                    ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      ThudoFilterPill(
                        key: const Key('info_portal_unified_title_only_pill'),
                        label: '仅搜标题',
                        icon: Icons.title_rounded,
                        selected: _unifiedTitleOnly,
                        expand: false,
                        onPressed: () {
                          setState(() => _unifiedTitleOnly = !_unifiedTitleOnly);
                          if (_activeUnifiedQuery.isNotEmpty) {
                            unawaited(_runUnifiedSearch(reset: true));
                          }
                        },
                      ),
                      ThudoFilterPill(
                        key: const Key('info_portal_unified_exact_match_pill'),
                        label: '精确匹配',
                        icon: Icons.filter_center_focus_rounded,
                        selected: _unifiedMatchExact,
                        expand: false,
                        onPressed: () {
                          setState(
                            () => _unifiedMatchExact = !_unifiedMatchExact,
                          );
                          if (_activeUnifiedQuery.isNotEmpty) {
                            unawaited(_runUnifiedSearch(reset: true));
                          }
                        },
                      ),
                    ],
                  ),
                  if (counts != null) ...[
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        ThudoFilterPill(
                          label: '全部 (${counts.allTotal})',
                          selected: _unifiedKindFilter == null,
                          expand: false,
                          onPressed: () =>
                              setState(() => _unifiedKindFilter = null),
                        ),
                        ThudoFilterPill(
                          label: '新闻 (${counts.newsTotal})',
                          selected: _unifiedKindFilter == 'news',
                          expand: false,
                          onPressed: () =>
                              setState(() => _unifiedKindFilter = 'news'),
                        ),
                        ThudoFilterPill(
                          label: '活动 (${counts.eventsTotal})',
                          selected: _unifiedKindFilter == 'event',
                          expand: false,
                          onPressed: () =>
                              setState(() => _unifiedKindFilter = 'event'),
                        ),
                        ThudoFilterPill(
                          label: '应用 (${counts.appsTotal})',
                          selected: _unifiedKindFilter == 'app',
                          expand: false,
                          onPressed: () =>
                              setState(() => _unifiedKindFilter = 'app'),
                        ),
                        ThudoFilterPill(
                          label: '个人 (${counts.personalTotal})',
                          selected: _unifiedKindFilter == 'personal',
                          expand: false,
                          onPressed: () =>
                              setState(() => _unifiedKindFilter = 'personal'),
                        ),
                      ],
                    ),
                    ..._buildUnifiedFacetDistributionChips(context),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 14),
            if (_activeUnifiedQuery.isEmpty)
              const _DirectoryStatusCard(
                icon: Icons.travel_explore_rounded,
                title: '全站联合搜索',
                subtitle: '输入关键词一次性检索信息门户的新闻公告、校内活动、业务应用及个人事项。',
              )
            else if (_loadingUnified && _unifiedItems.isEmpty)
              const ThudoListSkeleton(itemCount: 5, showLeadingAccent: true)
            else if (_unifiedError != null && _unifiedItems.isEmpty)
              _DirectoryErrorCard(
                message: _unifiedError!,
                onRetry: () => _runUnifiedSearch(reset: true),
              )
            else if (filteredItems.isEmpty)
              const _DirectoryStatusCard(
                icon: Icons.search_off_rounded,
                title: '未找到相关全站结果',
                subtitle: '尝试更换关键词或切换全站分类筛选。',
              )
            else ...[
              ThudoFixedProgressSlot(active: _loadingUnified),
              const SizedBox(height: 6),
              Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (final item in filteredItems) ...[
                      _UnifiedSearchResultCard(
                        item: item,
                        onTap: item.url == null || item.url!.trim().isEmpty
                            ? null
                            : () => _openWebUrl(
                                item.title,
                                item.url!,
                                subtitle: item.department ?? item.category,
                              ),
                      ),
                      const SizedBox(height: 10),
                    ],
                  ],
                ),
              if (_unifiedHasMore && _unifiedKindFilter == null)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Center(
                    child: ThudoButton(
                      variant: FButtonVariant.outline,
                      size: FButtonSizeVariant.sm,
                      mainAxisSize: MainAxisSize.min,
                      loading: _loadingMoreUnified,
                      loadingLabel: '正在加载更多…',
                      onPress: _loadingMoreUnified
                          ? null
                          : () => _runUnifiedSearch(reset: false),
                      prefix: const Icon(
                        Icons.expand_more_rounded,
                        size: 16,
                      ),
                      child: const Text('加载更多结果'),
                    ),
                  ),
                ),
            ],
            if (_activeUnifiedQuery.isNotEmpty &&
                counts != null &&
                !_loadingUnified) ...[
              const SizedBox(height: 8),
              Text(
                '当前共展示 ${filteredItems.length} 条（全站共 ${counts.allTotal} 条）',
                textAlign: TextAlign.center,
                style: Theme.of(
                  context,
                ).textTheme.bodySmall?.copyWith(color: colors.muted),
              ),
            ],
          ],
        ),
      ),
    );
  }

  List<Widget> _buildUnifiedFacetDistributionChips(BuildContext context) {
    final colors = ThudoColors.of(context);
    final entries = <({String label, int count, ThudoStatusTone tone})>[];

    void appendBuckets(
      List<InfoSearchFacetBucket> buckets,
      ThudoStatusTone tone, {
      String? prefix,
      int maxItems = 6,
    }) {
      for (final bucket in buckets) {
        final label = bucket.label.trim();
        if (label.isEmpty || bucket.count <= 0) continue;
        entries.add((
          label: prefix != null ? '$prefix·$label' : label,
          count: bucket.count,
          tone: tone,
        ));
        if (entries.length >= maxItems && prefix == null) break;
      }
    }

    switch (_unifiedKindFilter) {
      case 'news':
        appendBuckets(_unifiedFacetsXnzx, ThudoStatusTone.info, maxItems: 10);
      case 'event':
        appendBuckets(
          _unifiedFacetsHdrc,
          ThudoStatusTone.warning,
          maxItems: 10,
        );
      case 'app':
        appendBuckets(
          _unifiedFacetsYyfw,
          ThudoStatusTone.primary,
          maxItems: 10,
        );
      case null:
        appendBuckets(
          _unifiedFacetsXnzx.take(3).toList(growable: false),
          ThudoStatusTone.info,
          prefix: '新闻',
        );
        appendBuckets(
          _unifiedFacetsHdrc.take(3).toList(growable: false),
          ThudoStatusTone.warning,
          prefix: '活动',
        );
        appendBuckets(
          _unifiedFacetsYyfw.take(3).toList(growable: false),
          ThudoStatusTone.primary,
          prefix: '应用',
        );
      default:
        break;
    }

    if (entries.isEmpty) return const <Widget>[];

    return <Widget>[
      const SizedBox(height: 10),
      Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 3),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.bar_chart_rounded,
                  size: 14,
                  color: colors.muted,
                ),
                const SizedBox(width: 4),
                Text(
                  '命中分布',
                  style: Theme.of(
                    context,
                  ).textTheme.labelSmall?.copyWith(color: colors.muted),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Wrap(
              key: const Key('info_portal_unified_facets_wrap'),
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final entry in entries)
                  ThudoStatusPill(
                    label: '${entry.label} (${entry.count})',
                    tone: entry.tone,
                    compact: true,
                  ),
              ],
            ),
          ),
        ],
      ),
    ];
  }
}

({IconData icon, String label, ThudoStatusTone tone})? _deviceSupportBadge(
  PortalAppEntry app,
) {
  final raw = app.deviceSupport?.trim() ?? '';
  if (raw.isNotEmpty) {
    final lower = raw.toLowerCase();
    final hasPc =
        lower == 'p' ||
        lower.contains('pc') ||
        lower.contains('desktop') ||
        lower.contains('web') ||
        lower.contains('电脑');
    final hasMobile =
        lower == 'm' ||
        lower.contains('mobile') ||
        lower.contains('phone') ||
        lower.contains('app') ||
        lower.contains('手机') ||
        lower.contains('移动');
    final isBoth =
        lower.contains('all') ||
        lower.contains('both') ||
        (hasPc && hasMobile) ||
        (lower.length <= 4 && lower.contains('p') && lower.contains('m'));
    if (isBoth) {
      return (
        icon: Icons.devices_rounded,
        label: 'PC / 手机',
        tone: ThudoStatusTone.success,
      );
    }
    if (hasMobile) {
      return (
        icon: Icons.smartphone_rounded,
        label: '手机端',
        tone: ThudoStatusTone.info,
      );
    }
    if (hasPc) {
      return (
        icon: Icons.computer_rounded,
        label: 'PC 端',
        tone: ThudoStatusTone.neutral,
      );
    }
    return (
      icon: Icons.devices_other_rounded,
      label: raw,
      tone: ThudoStatusTone.info,
    );
  }
  if (app.mobileFriendly) {
    return (
      icon: Icons.smartphone_rounded,
      label: '移动端适配',
      tone: ThudoStatusTone.info,
    );
  }
  return null;
}

class _PortalAppTile extends StatelessWidget {
  const _PortalAppTile({
    required this.app,
    required this.categoryAccent,
    required this.favorited,
    required this.togglingFavorite,
    required this.liked,
    required this.togglingLike,
    required this.onTap,
    required this.onShowDescription,
    required this.onToggleFavorite,
    required this.onToggleLike,
  });

  final PortalAppEntry app;
  final Color categoryAccent;
  final bool favorited;
  final bool togglingFavorite;
  final bool liked;
  final bool togglingLike;
  final VoidCallback onTap;
  final VoidCallback onShowDescription;
  final VoidCallback onToggleFavorite;
  final VoidCallback onToggleLike;

  @override
  Widget build(BuildContext context) {
    final colors = ThudoColors.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final badgeColor = favorited ? colors.amber : categoryAccent;
    final department = app.departmentName?.trim() ?? '';
    final subcategory = app.subcategoryName?.trim() ?? '';
    final showSubcategory =
        subcategory.isNotEmpty && subcategory != app.categoryName?.trim();
    final deviceBadge = _deviceSupportBadge(app);

    return ColoredBox(
      color: favorited
          ? colors.amber.withValues(alpha: isDark ? 0.09 : 0.05)
          : Colors.transparent,
      child: ThudoTappable(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 12, 14, 12),
          child: Row(
            children: [
              _SoftMonogramBadge(
                label: app.name,
                fallbackIcon: Icons.open_in_browser_rounded,
                accentColor: badgeColor,
                highlighted: favorited,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      app.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                        color: colors.ink,
                      ),
                    ),
                    if (department.isNotEmpty) ...[
                      const SizedBox(height: 3),
                      Text(
                        department,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(
                          context,
                        ).textTheme.bodySmall?.copyWith(color: colors.muted),
                      ),
                    ],
                    if (favorited || deviceBadge != null || showSubcategory) ...[
                      const SizedBox(height: 5),
                      Wrap(
                        spacing: 6,
                        runSpacing: 4,
                        children: [
                          if (favorited)
                            const ThudoStatusPill(
                              icon: Icons.star_rounded,
                              label: '已收藏',
                              tone: ThudoStatusTone.warning,
                              compact: true,
                            ),
                          if (showSubcategory)
                            ThudoStatusPill(
                              label: subcategory,
                              tone: ThudoStatusTone.neutral,
                              compact: true,
                            ),
                          if (deviceBadge != null)
                            ThudoStatusPill(
                              icon: deviceBadge.icon,
                              label: deviceBadge.label,
                              tone: deviceBadge.tone,
                              compact: true,
                            ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 6),
              ThudoIconButton(
                key: Key('info_portal_app_desc_${app.yyfwId}'),
                tooltip: '应用详情说明',
                onPressed: onShowDescription,
                icon: Icon(
                  Icons.info_outline_rounded,
                  size: 18,
                  color: colors.muted,
                ),
              ),
              ThudoIconButton(
                key: Key('info_portal_app_like_${app.yyfwId}'),
                tooltip: liked ? '取消点赞' : '点赞应用',
                onPressed: togglingLike ? null : onToggleLike,
                icon: Icon(
                  liked ? Icons.thumb_up_rounded : Icons.thumb_up_outlined,
                  size: 18,
                  color: liked ? colors.primary : colors.muted,
                ),
              ),
              ThudoIconButton(
                tooltip: favorited ? '取消收藏' : '收藏应用',
                onPressed: togglingFavorite ? null : onToggleFavorite,
                icon: Icon(
                  favorited ? Icons.star_rounded : Icons.star_border_rounded,
                  color: favorited ? colors.amber : colors.muted,
                ),
              ),
              Icon(Icons.chevron_right_rounded, size: 18, color: colors.faint),
            ],
          ),
        ),
      ),
    );
  }
}

class _DepartmentUnitCard extends StatelessWidget {
  const _DepartmentUnitCard({
    required this.unit,
    required this.expanded,
    required this.onToggle,
  });

  final DepartmentGuideUnit unit;
  final bool expanded;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    final colors = ThudoColors.of(context);
    final accentColor = expanded ? colors.primary : colors.violet;

    return overview.ThudoSurface(
      padding: EdgeInsets.zero,
      leadingAccentColor: expanded ? colors.primary : colors.borderStrong,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ThudoTappable(
            onTap: onToggle,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 10, 12, 10),
              child: Row(
                children: [
                  _SoftMonogramBadge(
                    label: unit.name,
                    fallbackIcon: Icons.apartment_rounded,
                    accentColor: accentColor,
                    size: 32,
                    highlighted: expanded,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      unit.name,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w600,
                        color: colors.ink,
                      ),
                    ),
                  ),
                  if (expanded) ...[
                    const SizedBox(width: 8),
                    const ThudoStatusPill(
                      label: '已展开',
                      tone: ThudoStatusTone.primary,
                      compact: true,
                    ),
                  ],
                  const SizedBox(width: 6),
                  ThudoExpandChevron(
                    expanded: expanded,
                    color: expanded ? colors.primary : colors.muted,
                  ),
                ],
              ),
            ),
          ),
          ThudoCollapsibleSection(
            expanded: expanded,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const ThudoDivider(),
                _DepartmentPhonebookSection(unitCode: unit.code),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _DepartmentPhonebookSection extends ConsumerWidget {
  const _DepartmentPhonebookSection({required this.unitCode});

  final String unitCode;

  Future<void> _copyPhone(BuildContext context, String phone) async {
    await Clipboard.setData(ClipboardData(text: phone));
    if (!context.mounted) return;
    showThudoToast(context, '已复制电话：$phone');
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final phonebookState = ref.watch(infoDepartmentPhonebookProvider(unitCode));
    final colors = ThudoColors.of(context);

    return phonebookState.when(
      skipLoadingOnRefresh: true,
      skipLoadingOnReload: true,
      loading: () => const Padding(
        padding: EdgeInsets.all(14),
        child: ThudoListSkeleton(itemCount: 2, dense: true),
      ),
      error: (error, _) => Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            Expanded(
              child: Text(
                infoPortalFailureMessage(error),
                style: Theme.of(
                  context,
                ).textTheme.bodySmall?.copyWith(color: colors.danger),
              ),
            ),
            const SizedBox(width: 10),
            ThudoButton(
              variant: FButtonVariant.outline,
              size: FButtonSizeVariant.xs,
              onPress: () =>
                  ref.invalidate(infoDepartmentPhonebookProvider(unitCode)),
              child: const Text('重试'),
            ),
          ],
        ),
      ),
      data: (entries) {
        if (entries.isEmpty) {
          return Padding(
            padding: const EdgeInsets.all(16),
            child: Text(
              '该单位暂无公开的办公电话条目。',
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(color: colors.muted),
            ),
          );
        }

        return Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var i = 0; i < entries.length; i++) ...[
                if (i > 0)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 6),
                    child: ThudoDivider(),
                  ),
                _DepartmentPhoneRow(
                  entry: entries[i],
                  onCopyPhone: entries[i].phone.trim().isEmpty
                      ? null
                      : () => _copyPhone(context, entries[i].phone.trim()),
                ),
              ],
            ],
          ),
        );
      },
    );
  }
}

class _DepartmentPhoneRow extends StatefulWidget {
  const _DepartmentPhoneRow({required this.entry, required this.onCopyPhone});

  final DepartmentPhoneEntry entry;
  final VoidCallback? onCopyPhone;

  @override
  State<_DepartmentPhoneRow> createState() => _DepartmentPhoneRowState();
}

class _DepartmentPhoneRowState extends State<_DepartmentPhoneRow> {
  bool _justCopied = false;
  Timer? _copiedResetTimer;

  @override
  void dispose() {
    _copiedResetTimer?.cancel();
    super.dispose();
  }

  void _handleCopy() {
    widget.onCopyPhone?.call();
    _copiedResetTimer?.cancel();
    setState(() => _justCopied = true);
    _copiedResetTimer = Timer(const Duration(milliseconds: 1400), () {
      if (mounted) {
        setState(() => _justCopied = false);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final colors = ThudoColors.of(context);
    final tokens = ThudoThemeExtension.of(context);
    final phone = widget.entry.phone.trim();
    final location = widget.entry.location?.trim() ?? '';
    final duty = widget.entry.duty?.trim() ?? '';
    final pillAccent = _justCopied ? tokens.success : colors.primary;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Expanded(
              child: Text(
                widget.entry.officeName.trim().isEmpty
                    ? '办公室'
                    : widget.entry.officeName.trim(),
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                  color: colors.ink,
                ),
              ),
            ),
            if (phone.isNotEmpty) ...[
              const SizedBox(width: 8),
              Tooltip(
                message: _justCopied ? '已复制电话' : '点击复制电话',
                child: ThudoTappable(
                  onTap: widget.onCopyPhone == null ? null : _handleCopy,
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 180),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: pillAccent.withValues(alpha: 0.10),
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(
                        color: pillAccent.withValues(alpha: 0.28),
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          _justCopied
                              ? Icons.check_rounded
                              : Icons.phone_outlined,
                          size: 13,
                          color: pillAccent,
                        ),
                        const SizedBox(width: 5),
                        Text(
                          phone,
                          style: Theme.of(context).textTheme.labelSmall
                              ?.copyWith(
                                color: pillAccent,
                                fontWeight: FontWeight.w600,
                                fontFamily: 'monospace',
                                fontFeatures: const [
                                  FontFeature.tabularFigures(),
                                ],
                              ),
                        ),
                        const SizedBox(width: 5),
                        Icon(
                          _justCopied
                              ? Icons.done_all_rounded
                              : Icons.content_copy_rounded,
                          size: 12,
                          color: pillAccent.withValues(alpha: 0.85),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
        if (location.isNotEmpty || duty.isNotEmpty) ...[
          const SizedBox(height: 4),
          Wrap(
            spacing: 10,
            runSpacing: 3,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              if (location.isNotEmpty)
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.location_on_outlined,
                      size: 13,
                      color: colors.muted,
                    ),
                    const SizedBox(width: 3),
                    Flexible(
                      child: Text(
                        location,
                        style: Theme.of(
                          context,
                        ).textTheme.bodySmall?.copyWith(color: colors.muted),
                      ),
                    ),
                  ],
                ),
              if (duty.isNotEmpty)
                Text(
                  '职责：$duty',
                  style: Theme.of(
                    context,
                  ).textTheme.bodySmall?.copyWith(color: colors.muted),
                ),
            ],
          ),
        ],
      ],
    );
  }
}

class _DirectoryStatusCard extends StatelessWidget {
  const _DirectoryStatusCard({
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

class _DirectoryErrorCard extends StatelessWidget {
  const _DirectoryErrorCard({required this.message, required this.onRetry});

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

class _DepartmentServiceItemCard extends StatelessWidget {
  const _DepartmentServiceItemCard({
    required this.item,
    required this.onOpenOnline,
  });

  final DepartmentServiceItem item;
  final VoidCallback? onOpenOnline;

  Future<void> _copyPhone(BuildContext context, String phone) async {
    await Clipboard.setData(ClipboardData(text: phone));
    if (!context.mounted) return;
    showThudoToast(context, '已复制电话：$phone');
  }

  @override
  Widget build(BuildContext context) {
    final colors = ThudoColors.of(context);
    final tokens = ThudoThemeExtension.of(context);
    final phone = item.phone?.trim() ?? '';
    final location = item.location?.trim() ?? '';
    final description = item.description?.trim() ?? '';
    final departmentName = item.departmentName?.trim() ?? '';
    final accentColor = onOpenOnline != null ? colors.primary : tokens.info;

    return overview.ThudoSurface(
      leadingAccentColor: accentColor,
      padding: const EdgeInsets.fromLTRB(18, 15, 15, 15),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _SoftMonogramBadge(
                label: departmentName.isNotEmpty ? departmentName : item.title,
                fallbackIcon: Icons.support_agent_rounded,
                accentColor: accentColor,
                size: 36,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.title.isNotEmpty ? item.title : '服务事项',
                      style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: colors.ink,
                      ),
                    ),
                    if (departmentName.isNotEmpty) ...[
                      const SizedBox(height: 5),
                      ThudoStatusPill(
                        icon: Icons.apartment_rounded,
                        label: departmentName,
                        tone: ThudoStatusTone.primary,
                        compact: true,
                      ),
                    ],
                  ],
                ),
              ),
              if (onOpenOnline != null) ...[
                const SizedBox(width: 8),
                ThudoButton(
                  variant: FButtonVariant.outline,
                  size: FButtonSizeVariant.xs,
                  onPress: onOpenOnline,
                  prefix: const Icon(Icons.open_in_new_rounded, size: 14),
                  child: const Text('在线办理'),
                ),
              ],
            ],
          ),
          if (description.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              description,
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(color: colors.ink, height: 1.45),
            ),
          ],
          if (location.isNotEmpty || phone.isNotEmpty) ...[
            const SizedBox(height: 8),
            Wrap(
              spacing: 10,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                if (location.isNotEmpty)
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.location_on_outlined,
                        size: 14,
                        color: colors.muted,
                      ),
                      const SizedBox(width: 4),
                      Flexible(
                        child: Text(
                          location,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(
                            context,
                          ).textTheme.bodySmall?.copyWith(color: colors.muted),
                        ),
                      ),
                    ],
                  ),
                if (phone.isNotEmpty)
                  ThudoStatusPill(
                    icon: Icons.phone_outlined,
                    label: phone,
                    tone: ThudoStatusTone.primary,
                    compact: true,
                    onTap: () => _copyPhone(context, phone),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _UnifiedSearchResultCard extends StatelessWidget {
  const _UnifiedSearchResultCard({required this.item, required this.onTap});

  final PortalUnifiedSearchItem item;
  final VoidCallback? onTap;

  String _kindLabel(String kind) => switch (kind) {
    'news' => '新闻',
    'event' => '活动',
    'app' => '应用',
    'personal' => '个人',
    _ => kind.isEmpty ? '门户' : kind,
  };

  ThudoStatusTone _kindTone(String kind) => switch (kind) {
    'news' => ThudoStatusTone.info,
    'event' => ThudoStatusTone.warning,
    'app' => ThudoStatusTone.primary,
    'personal' => ThudoStatusTone.success,
    _ => ThudoStatusTone.neutral,
  };

  IconData _kindIcon(String kind) => switch (kind) {
    'news' => Icons.article_outlined,
    'event' => Icons.event_outlined,
    'app' => Icons.apps_rounded,
    'personal' => Icons.person_outline_rounded,
    _ => Icons.travel_explore_rounded,
  };

  Color _kindAccentColor(BuildContext context, String kind) {
    final colors = ThudoColors.of(context);
    final tokens = ThudoThemeExtension.of(context);
    return switch (kind) {
      'news' => tokens.info,
      'event' => tokens.warning,
      'app' => colors.primary,
      'personal' => tokens.success,
      _ => colors.violet,
    };
  }

  @override
  Widget build(BuildContext context) {
    final colors = ThudoColors.of(context);
    final accentColor = _kindAccentColor(context, item.kind);
    final metaParts = <String>[
      if (item.department != null && item.department!.trim().isNotEmpty)
        item.department!.trim(),
      if (item.publishedAt != null && item.publishedAt!.trim().isNotEmpty)
        item.publishedAt!.trim(),
      if (item.location != null && item.location!.trim().isNotEmpty)
        item.location!.trim(),
    ];

    return overview.ThudoSurface(
      padding: EdgeInsets.zero,
      leadingAccentColor: accentColor,
      child: ThudoTappable(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 15, 15, 15),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _SoftMonogramBadge(
                label: '',
                fallbackIcon: _kindIcon(item.kind),
                accentColor: accentColor,
                size: 36,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        ThudoStatusPill(
                          label: _kindLabel(item.kind),
                          tone: _kindTone(item.kind),
                          compact: true,
                        ),
                        if (item.category != null &&
                            item.category!.trim().isNotEmpty)
                          ThudoStatusPill(
                            label: item.category!.trim(),
                            tone: ThudoStatusTone.neutral,
                            compact: true,
                          ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      item.title.isNotEmpty ? item.title : '无标题结果',
                      style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w600,
                        color: colors.ink,
                      ),
                    ),
                    if (item.summary != null &&
                        item.summary!.trim().isNotEmpty) ...[
                      const SizedBox(height: 5),
                      Text(
                        item.summary!.trim(),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(
                          context,
                        ).textTheme.bodySmall?.copyWith(color: colors.muted),
                      ),
                    ],
                    if (metaParts.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Text(
                        metaParts.join(' · '),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(
                          context,
                        ).textTheme.labelSmall?.copyWith(color: colors.faint),
                      ),
                    ],
                  ],
                ),
              ),
              if (onTap != null) ...[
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
      ),
    );
  }
}

class _SoftMonogramBadge extends StatelessWidget {
  const _SoftMonogramBadge({
    required this.label,
    required this.fallbackIcon,
    required this.accentColor,
    this.size = 38,
    this.highlighted = false,
  });

  final String label;
  final IconData fallbackIcon;
  final Color accentColor;
  final double size;
  final bool highlighted;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final trimmed = label.trim();
    final monogram = trimmed.isNotEmpty
        ? String.fromCharCode(trimmed.runes.first).toUpperCase()
        : '';

    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: accentColor.withValues(
          alpha: highlighted
              ? (isDark ? 0.28 : 0.18)
              : (isDark ? 0.20 : 0.11),
        ),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: accentColor.withValues(
            alpha: highlighted
                ? (isDark ? 0.48 : 0.34)
                : (isDark ? 0.30 : 0.18),
          ),
          width: highlighted ? 1 : 0.75,
        ),
      ),
      child: monogram.isNotEmpty
          ? Text(
              monogram,
              maxLines: 1,
              overflow: TextOverflow.clip,
              style: theme.textTheme.titleSmall?.copyWith(
                color: accentColor,
                fontWeight: FontWeight.w700,
              ),
            )
          : Icon(fallbackIcon, size: size * 0.48, color: accentColor),
    );
  }
}

ThudoStatusTone _categoryStatusTone(String categoryName) {
  final trimmed = categoryName.trim();
  if (trimmed.isEmpty) return ThudoStatusTone.primary;
  const tones = <ThudoStatusTone>[
    ThudoStatusTone.primary,
    ThudoStatusTone.info,
    ThudoStatusTone.success,
    ThudoStatusTone.warning,
  ];
  return tones[trimmed.hashCode.abs() % tones.length];
}

Color _categoryAccentColor(BuildContext context, String categoryName) {
  final colors = ThudoColors.of(context);
  final tokens = ThudoThemeExtension.of(context);
  return switch (_categoryStatusTone(categoryName)) {
    ThudoStatusTone.primary => colors.primary,
    ThudoStatusTone.info => tokens.info,
    ThudoStatusTone.success => tokens.success,
    ThudoStatusTone.warning => tokens.warning,
    ThudoStatusTone.danger => tokens.danger,
    ThudoStatusTone.neutral => colors.violet,
  };
}

bool _matchesAppQuery(PortalAppEntry app, String normalizedQuery) {
  if (app.name.toLowerCase().contains(normalizedQuery)) return true;
  if (app.nameEn != null &&
      app.nameEn!.toLowerCase().contains(normalizedQuery)) {
    return true;
  }
  if (app.categoryName != null &&
      app.categoryName!.toLowerCase().contains(normalizedQuery)) {
    return true;
  }
  if (app.subcategoryName != null &&
      app.subcategoryName!.toLowerCase().contains(normalizedQuery)) {
    return true;
  }
  if (app.departmentName != null &&
      app.departmentName!.toLowerCase().contains(normalizedQuery)) {
    return true;
  }
  return false;
}


List<String> _collectHistoryKeywords(InfoPortalSearchHistory? history) {
  if (history == null) return const <String>[];
  final seen = <String>{};
  final result = <String>[];
  void add(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isNotEmpty && seen.add(trimmed)) {
      result.add(trimmed);
    }
  }

  for (final q in history.recentQueries) {
    add(q);
  }
  for (final entry in history.entries) {
    add(entry.keyword);
  }
  for (final q in history.popularQueries) {
    add(q);
  }
  return result;
}

class _PortalAppDetailBottomSheet extends ConsumerStatefulWidget {
  const _PortalAppDetailBottomSheet({
    required this.app,
    required this.onOpenApp,
    required this.onOpenAttachment,
  });

  final PortalAppEntry app;
  final VoidCallback onOpenApp;
  final ValueChanged<PortalAppAttachment> onOpenAttachment;

  @override
  ConsumerState<_PortalAppDetailBottomSheet> createState() =>
      _PortalAppDetailBottomSheetState();
}

class _PortalAppDetailBottomSheetState
    extends ConsumerState<_PortalAppDetailBottomSheet> {
  Future<PortalAppDetailInfo>? _future;

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  Future<PortalAppDetailInfo> _load() async {
    final infoPortal = await _readDirectoryInfoPortalClient(ref);
    if (infoPortal != null) {
      return infoPortal.portalAppDetailInfo(widget.app.yyfwId);
    }
    final gateway = await ref.read(thuKitInfoPortalProvider.future);
    final desc = await gateway.portalAppDescription(widget.app.yyfwId);
    return PortalAppDetailInfo(
      yyfwId: widget.app.yyfwId,
      name: (desc.name?.trim().isNotEmpty ?? false) ? desc.name : widget.app.name,
      description: desc.description,
      departmentName: desc.department ?? widget.app.departmentName,
      contactPhone: desc.contact,
    );
  }

  Future<void> _copyPhone(String phone) async {
    await Clipboard.setData(ClipboardData(text: phone));
    if (!mounted) return;
    showThudoToast(context, '已复制联系方式：$phone');
  }

  @override
  Widget build(BuildContext context) {
    final colors = ThudoColors.of(context);
    final textTheme = Theme.of(context).textTheme;
    final categoryName = widget.app.categoryName?.trim() ?? '';
    final subcategoryName = widget.app.subcategoryName?.trim() ?? '';
    final showSubcategory =
        subcategoryName.isNotEmpty && subcategoryName != categoryName;
    final deviceBadge = _deviceSupportBadge(widget.app);
    final accentColor = _categoryAccentColor(context, categoryName);
    final categoryTone = _categoryStatusTone(categoryName);
    final maxSheetHeight = MediaQuery.sizeOf(context).height * 0.84;

    return Align(
      alignment: Alignment.bottomCenter,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: 640,
          maxHeight: maxSheetHeight,
        ),
        child: Material(
          key: const Key('info_portal_app_detail_bottom_sheet'),
          color: colors.surface,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
          clipBehavior: Clip.antiAlias,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 10, 20, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Container(
                    width: 36,
                    height: 4,
                    decoration: BoxDecoration(
                      color: colors.borderStrong,
                      borderRadius: BorderRadius.circular(999),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    _SoftMonogramBadge(
                      label: widget.app.name,
                      fallbackIcon: Icons.apps_rounded,
                      accentColor: accentColor,
                      size: 40,
                      highlighted: true,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            widget.app.name.isNotEmpty
                                ? widget.app.name
                                : '应用详情说明',
                            style: textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.w700,
                              color: colors.ink,
                            ),
                          ),
                          if (categoryName.isNotEmpty ||
                              showSubcategory ||
                              deviceBadge != null) ...[
                            const SizedBox(height: 4),
                            Wrap(
                              spacing: 6,
                              runSpacing: 4,
                              children: [
                                if (categoryName.isNotEmpty)
                                  ThudoStatusPill(
                                    label: categoryName,
                                    tone: categoryTone,
                                    compact: true,
                                  ),
                                if (showSubcategory)
                                  ThudoStatusPill(
                                    label: subcategoryName,
                                    tone: ThudoStatusTone.neutral,
                                    compact: true,
                                  ),
                                if (deviceBadge != null)
                                  ThudoStatusPill(
                                    icon: deviceBadge.icon,
                                    label: deviceBadge.label,
                                    tone: deviceBadge.tone,
                                    compact: true,
                                  ),
                              ],
                            ),
                          ],
                        ],
                      ),
                    ),
                    ThudoIconButton(
                      tooltip: '关闭',
                      onPressed: () => Navigator.of(context).pop(),
                      icon: const Icon(Icons.close_rounded, size: 18),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Flexible(
                  child: SingleChildScrollView(
                    child: FutureBuilder<PortalAppDetailInfo>(
                      future: _future,
                      builder: (context, snapshot) {
                        if (snapshot.connectionState ==
                            ConnectionState.waiting) {
                          return overview.ThudoSurface(
                            tone: overview.ThudoSurfaceTone.subtle,
                            leadingAccentColor: accentColor,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 16,
                            ),
                            child: const Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                ThudoActivityIndicator(size: 16),
                                SizedBox(width: 8),
                                Text('正在读取应用详情与相关附件…'),
                              ],
                            ),
                          );
                        }
                        if (snapshot.hasError) {
                          return overview.ThudoSurface(
                            tone: overview.ThudoSurfaceTone.subtle,
                            leadingAccentColor: colors.danger,
                            padding: const EdgeInsets.all(14),
                            child: Text(
                              infoPortalFailureMessage(snapshot.error!),
                              style: textTheme.bodySmall?.copyWith(
                                color: colors.danger,
                              ),
                            ),
                          );
                        }
                        final detail = snapshot.data;
                        final desc = detail?.description?.trim() ?? '';
                        final department =
                            (detail?.departmentName?.trim().isNotEmpty ?? false)
                            ? detail!.departmentName!.trim()
                            : (widget.app.departmentName?.trim() ?? '');
                        final contact = detail?.contactPhone?.trim() ?? '';
                        final attachments =
                            detail?.attachments ??
                            const <PortalAppAttachment>[];

                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            overview.ThudoSurface(
                              tone: overview.ThudoSurfaceTone.subtle,
                              leadingAccentColor: accentColor,
                              padding: const EdgeInsets.fromLTRB(
                                16,
                                14,
                                16,
                                14,
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  if (department.isNotEmpty ||
                                      contact.isNotEmpty) ...[
                                    Wrap(
                                      spacing: 8,
                                      runSpacing: 6,
                                      children: [
                                        if (department.isNotEmpty)
                                          ThudoStatusPill(
                                            icon: Icons.apartment_rounded,
                                            label: '负责部门：$department',
                                            tone: ThudoStatusTone.primary,
                                            compact: true,
                                          ),
                                        if (contact.isNotEmpty)
                                          ThudoStatusPill(
                                            icon: Icons.call_outlined,
                                            label: '联系方式：$contact',
                                            tone: ThudoStatusTone.info,
                                            compact: true,
                                            onTap: () => _copyPhone(contact),
                                          ),
                                      ],
                                    ),
                                    const SizedBox(height: 12),
                                  ],
                                  Text(
                                    desc.isNotEmpty ? desc : '暂无应用详情说明。',
                                    style: textTheme.bodyMedium?.copyWith(
                                      color: desc.isNotEmpty
                                          ? colors.ink
                                          : colors.muted,
                                      height: 1.55,
                                      fontFeatures: const [
                                        FontFeature.tabularFigures(),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            if (attachments.isNotEmpty) ...[
                              const SizedBox(height: 14),
                              Row(
                                children: [
                                  Icon(
                                    Icons.attach_file_rounded,
                                    size: 16,
                                    color: colors.primary,
                                  ),
                                  const SizedBox(width: 6),
                                  Text(
                                    '相关附件 (${attachments.length})',
                                    style: textTheme.titleSmall?.copyWith(
                                      fontWeight: FontWeight.w700,
                                      color: colors.ink,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 8),
                              ThudoSurface(
                                key: const Key(
                                  'info_portal_app_detail_attachments',
                                ),
                                padding: EdgeInsets.zero,
                                child: Column(
                                  children: [
                                    for (
                                      var i = 0;
                                      i < attachments.length;
                                      i++
                                    ) ...[
                                      if (i > 0) const ThudoDivider(),
                                      ThudoTappable(
                                        onTap:
                                            attachments[i].url.trim().isEmpty
                                            ? null
                                            : () => widget.onOpenAttachment(
                                                attachments[i],
                                              ),
                                        child: Padding(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 14,
                                            vertical: 11,
                                          ),
                                          child: Row(
                                            children: [
                                              Icon(
                                                Icons.description_outlined,
                                                size: 16,
                                                color: colors.primary,
                                              ),
                                              const SizedBox(width: 8),
                                              Expanded(
                                                child: Text(
                                                  attachments[i]
                                                          .title
                                                          .trim()
                                                          .isNotEmpty
                                                      ? attachments[i]
                                                            .title
                                                            .trim()
                                                      : '相关附件 ${i + 1}',
                                                  maxLines: 2,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: textTheme.bodySmall
                                                      ?.copyWith(
                                                        color: colors.ink,
                                                        fontWeight:
                                                            FontWeight.w500,
                                                      ),
                                                ),
                                              ),
                                              const SizedBox(width: 8),
                                              Icon(
                                                Icons.open_in_new_rounded,
                                                size: 15,
                                                color: colors.muted,
                                              ),
                                            ],
                                          ),
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                            ],
                          ],
                        );
                      },
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Align(
                  alignment: Alignment.centerRight,
                  child: Wrap(
                    alignment: WrapAlignment.end,
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      ThudoButton(
                        variant: FButtonVariant.ghost,
                        size: FButtonSizeVariant.sm,
                        mainAxisSize: MainAxisSize.min,
                        onPress: () => Navigator.of(context).pop(),
                        child: const Text('关闭'),
                      ),
                      ThudoButton(
                        key: const Key('info_portal_app_detail_enter_button'),
                        variant: FButtonVariant.primary,
                        size: FButtonSizeVariant.sm,
                        mainAxisSize: MainAxisSize.min,
                        onPress: widget.onOpenApp,
                        prefix: const Icon(Icons.open_in_new_rounded, size: 15),
                        child: const Text('进入应用'),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
