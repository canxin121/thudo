import 'dart:async';

import 'package:flutter/services.dart';

import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';
import 'p2_campus_read_views.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'teaching_study_room_page.dart';
import 'package:thudo/core/core.dart' hide ThudoSurface, ThudoSurfaceTone;
import 'package:thudo/core/refresh_policy.dart';
import 'package:thudo/core/service_data_sync.dart';
import 'package:thudo/data/campus_clock.dart';
import 'package:thudo/data/extra_services_repository.dart';
import 'package:thudo/data/thukit_failure.dart';
import 'package:thudo/state/thukit_client_provider.dart';
import 'package:thudo/state/app_settings_controller.dart';
import 'package:thudo/state/student_capabilities_controller.dart';
import 'package:thukit/thukit.dart' show StudentKind;
import 'package:thukit/extra_services.dart' as extra_sdk;

import '../overview/widgets/overview_components.dart'
    show ThudoSurface, ThudoSurfaceTone;

/// Public campus services backed by ThuKit extra-services endpoints.
enum PublicCampusServiceKind {
  libraryTraffic,
  cloud,
  hall,
  career,
  discover,
  bus,
  campusExtras;

  /// Standalone page AppBar title for this public campus service.
  String get title => switch (this) {
    PublicCampusServiceKind.libraryTraffic => '图书馆馆情',
    PublicCampusServiceKind.cloud => '清华云盘',
    PublicCampusServiceKind.hall => '新清华学堂',
    PublicCampusServiceKind.career => '就业宣讲与招聘',
    PublicCampusServiceKind.discover => '图书与电子资源',
    PublicCampusServiceKind.bus => '校园班车',
    PublicCampusServiceKind.campusExtras => '校园综合服务',
  };
}

/// Standalone single-purpose page for a [PublicCampusServiceKind] using
/// Stale-While-Revalidate (SWR): instantiates and loads ONLY that single
/// service's [SwrController], showing cached data immediately (0ms) and
/// revalidating in the background without wiping visible content on error.
class PublicCampusServicePage extends ConsumerStatefulWidget {
  const PublicCampusServicePage({
    super.key,
    required this.kind,
    this.repository = const ThukitExtraServicesRepository(),
  });

  final PublicCampusServiceKind kind;
  final ThukitExtraServicesRepository repository;

  @override
  ConsumerState<PublicCampusServicePage> createState() =>
      _PublicCampusServicePageState();
}

/// Compatibility entry point mapping legacy [initialTabIndex] values onto a
/// standalone [PublicCampusServicePage].
///
/// Legacy indices:
/// 0 = 图书馆馆情, 1 = 新清华学堂, 2 = 今日宣讲会, 3 = 水木搜索, 4 = 校园班车,
/// 5 = 清华云盘.
class ExtraCampusServicesPage extends StatelessWidget {
  const ExtraCampusServicesPage({
    super.key,
    this.repository = const ThukitExtraServicesRepository(),
    this.initialTabIndex = 0,
  });

  final ThukitExtraServicesRepository repository;
  final int initialTabIndex;

  static PublicCampusServiceKind kindForTabIndex(int index) => switch (index) {
    1 => PublicCampusServiceKind.hall,
    2 => PublicCampusServiceKind.career,
    3 => PublicCampusServiceKind.discover,
    4 => PublicCampusServiceKind.bus,
    5 => PublicCampusServiceKind.cloud,
    6 => PublicCampusServiceKind.campusExtras,
    _ => PublicCampusServiceKind.libraryTraffic,
  };

  @override
  Widget build(BuildContext context) {
    return PublicCampusServicePage(
      kind: kindForTabIndex(initialTabIndex),
      repository: repository,
    );
  }
}

class _PublicCampusServicePageState
    extends ConsumerState<PublicCampusServicePage> {
  SwrController<LibraryTrafficDto>? _trafficCtrl;
  SwrController<CampusBusInfoDto>? _busCtrl;
  SwrController<List<HallEventDto>>? _hallCtrl;
  SwrController<List<CareerTalkDto>>? _careerCtrl;
  int _careerDayOffset = 0; // 0 = 今天, 1 = 明天, 2 = 后天
  String _careerSectionFilter = 'all'; // 'all' | 'talks' | 'categories' | 'jobs'
  SwrController<List<DiscoverSearchHitDto>>? _discoverCtrl;
  TextEditingController? _searchController;
  TextEditingController? _busStopSearchController;

  static const List<DiscoverScopeDto> _defaultDiscoverScopes = [
    DiscoverScopeDto(code: 'default_scope', name: '清华馆藏'),
    DiscoverScopeDto(code: 'print_scope', name: '纸本馆藏'),
    DiscoverScopeDto(code: 'online_scope', name: '电子资源'),
    DiscoverScopeDto(code: 'thumain_scope', name: '主馆'),
    DiscoverScopeDto(code: 'thuhum_scope', name: '文科馆'),
    DiscoverScopeDto(code: 'thuother_scope', name: '专业分馆'),
    DiscoverScopeDto(code: 'thu_guji', name: '古籍特藏'),
  ];

  String _activeDiscoverQuery = '';
  String _activeDiscoverScope = 'default_scope';
  String _discoverScope = 'default_scope';
  List<DiscoverScopeDto> _discoverScopes = _defaultDiscoverScopes;
  int _discoverPage = 1;
  int _discoverTotal = 0;
  bool _discoverLoadingMore = false;
  List<DiscoverSearchHitDto> _discoverExtraHits = const <DiscoverSearchHitDto>[];
  bool _discoverSearched = false;
  int _discoverSectionIndex = 0;
  String _busStopQuery = '';

  _DiscoverLibLoansResult? _myLoansResult;
  bool _myLoansLoading = false;
  String? _myLoansError;
  final Set<String> _renewingLoanIds = <String>{};
  bool _renewingAllLoans = false;
  int _myLoansGeneration = 0;

  @override
  void initState() {
    super.initState();
    _initActiveService();
  }

  @override
  void didUpdateWidget(covariant PublicCampusServicePage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.kind != widget.kind ||
        oldWidget.repository != widget.repository) {
      _disposeActiveService();
      _initActiveService();
    }
  }

  @override
  void dispose() {
    _disposeActiveService();
    super.dispose();
  }

  bool _shouldRevalidateExtra(String serviceId, SwrPayload<dynamic> cached) =>
      ServiceRefreshCoordinator.instance.shouldRevalidateCached(
        serviceId,
        status: cached.metadata.isStale ? 'stale' : 'ready',
        observedAt: cached.metadata.observedAt,
      );

  void _initActiveService() {
    switch (widget.kind) {
      case PublicCampusServiceKind.libraryTraffic:
        _trafficCtrl = SwrController<LibraryTrafficDto>(
          loadCache: () => widget.repository.fetchLibraryTrafficWithPolicy(
            policy: ExtraReadPolicy.cacheOnly,
          ),
          shouldRevalidate: (cached) =>
              _shouldRevalidateExtra('library_traffic', cached),
          fetchLive: () async {
            final res = await widget.repository.fetchLibraryTrafficWithPolicy(
              policy: ExtraReadPolicy.refresh,
            );
            if (res == null) {
              throw StateError('未返回图书馆馆情数据');
            }
            ServiceRefreshCoordinator.instance.recordSuccess(
              'extra_library_traffic',
              at: res.metadata.observedAt,
            );
            ServiceDataSyncBus.instance.notifyMany(const [
              'extra_library_traffic',
              'library',
            ]);
            return res;
          },
        );
        unawaited(_trafficCtrl!.load());
      case PublicCampusServiceKind.cloud:
        break;
      case PublicCampusServiceKind.hall:
        _hallCtrl = SwrController<List<HallEventDto>>(
          loadCache: () => widget.repository.fetchHallEventsWithPolicy(
            page: 1,
            policy: ExtraReadPolicy.cacheOnly,
          ),
          shouldRevalidate: (cached) => _shouldRevalidateExtra('hall', cached),
          fetchLive: () async {
            final res = await widget.repository.fetchHallEventsWithPolicy(
              page: 1,
              policy: ExtraReadPolicy.refresh,
            );
            if (res == null) {
              throw StateError('未返回新清华学堂演出数据');
            }
            ServiceRefreshCoordinator.instance.recordSuccess(
              'extra_hall',
              at: res.metadata.observedAt,
            );
            ServiceDataSyncBus.instance.notifyUpdated('extra_hall');
            return res;
          },
        );
        unawaited(_hallCtrl!.load());
      case PublicCampusServiceKind.career:
        _careerCtrl = SwrController<List<CareerTalkDto>>(
          loadCache: () => widget.repository.fetchCareerTalksWithPolicy(
            dateYyyymmdd: _careerDateYyyymmdd(_careerDayOffset),
            policy: ExtraReadPolicy.cacheOnly,
          ),
          shouldRevalidate: (cached) =>
              _shouldRevalidateExtra('career', cached),
          fetchLive: () async {
            final res = await widget.repository.fetchCareerTalksWithPolicy(
              dateYyyymmdd: _careerDateYyyymmdd(_careerDayOffset),
              policy: ExtraReadPolicy.refresh,
            );
            if (res == null) {
              throw StateError('未返回宣讲会数据');
            }
            if (_careerDayOffset == 0) {
              ServiceRefreshCoordinator.instance.recordSuccess(
                'extra_career',
                at: res.metadata.observedAt,
              );
              ServiceDataSyncBus.instance.notifyUpdated('extra_career');
            }
            return res;
          },
        );
        unawaited(_careerCtrl!.load());
      case PublicCampusServiceKind.discover:
        _searchController = TextEditingController();
        _discoverCtrl = _createDiscoverController('', _discoverScope);
        unawaited(Future<void>.microtask(_loadMyLoans));
        unawaited(Future<void>.microtask(_loadDiscoverScopes));
      case PublicCampusServiceKind.bus:
        _busStopSearchController = TextEditingController();
        _busCtrl = SwrController<CampusBusInfoDto>(
          loadCache: () => widget.repository.fetchCampusBusInfoWithPolicy(
            policy: ExtraReadPolicy.cacheOnly,
          ),
          shouldRevalidate: (cached) =>
              _shouldRevalidateExtra('campus_bus', cached),
          fetchLive: () async {
            final res = await widget.repository.fetchCampusBusInfoWithPolicy(
              policy: ExtraReadPolicy.refresh,
            );
            if (res == null) {
              throw StateError('未返回校园班车信息');
            }
            ServiceRefreshCoordinator.instance.recordSuccess(
              'extra_bus',
              at: res.metadata.observedAt,
            );
            ServiceDataSyncBus.instance.notifyUpdated('extra_bus');
            return res;
          },
        );
        unawaited(_busCtrl!.load());
      case PublicCampusServiceKind.campusExtras:
        break;
    }
  }

  SwrController<List<DiscoverSearchHitDto>> _createDiscoverController(
    String query,
    String scope,
  ) {
    return SwrController<List<DiscoverSearchHitDto>>(
      loadCache: () async {
        final res = await widget.repository.searchDiscoverLibPageWithPolicy(
          query: query,
          scope: scope,
          page: 1,
          policy: ExtraReadPolicy.cacheOnly,
        );
        if (res == null) return null;
        if (mounted) {
          setState(() {
            _discoverTotal = res.data.total;
            _discoverPage = 1;
            _discoverExtraHits = const <DiscoverSearchHitDto>[];
          });
        }
        return SwrPayload<List<DiscoverSearchHitDto>>(
          data: res.data.hits,
          metadata: res.metadata,
        );
      },
      fetchLive: () async {
        final res = await widget.repository.searchDiscoverLibPageWithPolicy(
          query: query,
          scope: scope,
          page: 1,
          policy: ExtraReadPolicy.refresh,
        );
        if (res == null) {
          throw StateError('未返回水木搜索结果');
        }
        if (mounted) {
          setState(() {
            _discoverTotal = res.data.total;
            _discoverPage = 1;
            _discoverExtraHits = const <DiscoverSearchHitDto>[];
          });
        }
        return SwrPayload<List<DiscoverSearchHitDto>>(
          data: res.data.hits,
          metadata: res.metadata,
        );
      },
    );
  }

  Future<void> _loadDiscoverScopes() async {
    try {
      final fetched = await widget.repository.fetchDiscoverLibScopes();
      if (!mounted || fetched.isEmpty) return;
      setState(() => _discoverScopes = fetched);
    } on Object {
      // Keep built-in Chinese scope labels as fallback.
    }
  }

  void _disposeActiveService() {
    _trafficCtrl?.dispose();
    _trafficCtrl = null;
    _busCtrl?.dispose();
    _busCtrl = null;
    _hallCtrl?.dispose();
    _hallCtrl = null;
    _careerCtrl?.dispose();
    _careerCtrl = null;
    _discoverCtrl?.dispose();
    _discoverCtrl = null;
    _searchController?.dispose();
    _searchController = null;
    _busStopSearchController?.dispose();
    _busStopSearchController = null;
    _activeDiscoverQuery = '';
    _activeDiscoverScope = 'default_scope';
    _discoverPage = 1;
    _discoverTotal = 0;
    _discoverLoadingMore = false;
    _discoverExtraHits = const <DiscoverSearchHitDto>[];
    _discoverSearched = false;
    _busStopQuery = '';
    _myLoansGeneration++;
    _myLoansResult = null;
    _myLoansLoading = false;
    _myLoansError = null;
    _renewingLoanIds.clear();
    _renewingAllLoans = false;
  }

  String _careerDateYyyymmdd(int dayOffset) {
    final dt = campusWallTime(DateTime.now()).add(Duration(days: dayOffset));
    final y = dt.year.toString().padLeft(4, '0');
    final m = dt.month.toString().padLeft(2, '0');
    final d = dt.day.toString().padLeft(2, '0');
    return '$y$m$d';
  }

  static String _careerDayLabel(int dayOffset) => switch (dayOffset) {
    0 => '今天',
    1 => '明天',
    2 => '后天',
    _ => '$dayOffset 天后',
  };

  final GlobalKey<CampusExtrasOverviewSectionState> _campusExtrasKey =
      GlobalKey<CampusExtrasOverviewSectionState>();
  final GlobalKey<CloudLibrariesBrowserCardState> _cloudLibrariesKey =
      GlobalKey<CloudLibrariesBrowserCardState>();

  Future<void> _handleRefresh() {
    return switch (widget.kind) {
      PublicCampusServiceKind.libraryTraffic => _trafficCtrl!.refresh(),
      PublicCampusServiceKind.cloud =>
        _cloudLibrariesKey.currentState?.refresh() ?? Future<void>.value(),
      PublicCampusServiceKind.hall => _hallCtrl!.refresh(),
      PublicCampusServiceKind.career => _careerCtrl!.refresh(),
      PublicCampusServiceKind.bus => _busCtrl!.refresh(),
      PublicCampusServiceKind.discover => _refreshDiscover(),
      PublicCampusServiceKind.campusExtras =>
        _campusExtrasKey.currentState?.refresh() ?? Future<void>.value(),
    };
  }

  Future<void> _refreshDiscover() async {
    final futures = <Future<void>>[_loadMyLoans()];
    final pendingQuery = _searchController?.text.trim() ?? '';
    if (pendingQuery.isNotEmpty && pendingQuery != _activeDiscoverQuery) {
      futures.add(_runDiscoverSearch());
    } else if (_activeDiscoverQuery.isNotEmpty && _discoverCtrl != null) {
      futures.add(_discoverCtrl!.refresh());
    }
    await Future.wait<void>(futures);
  }

  Future<_DiscoverLibGateway?> _resolveSafeActionsGateway() async {
    final client = await ref.read(thuKitClientProvider.future);
    return _ThuKitDiscoverLibAdapter(client.discoverLib);
  }

  Future<void> _loadMyLoans() async {
    final generation = ++_myLoansGeneration;
    if (mounted) {
      setState(() {
        _myLoansLoading = true;
        _myLoansError = null;
      });
    }
    try {
      final gateway = await _resolveSafeActionsGateway();
      if (!mounted || generation != _myLoansGeneration) return;
      if (gateway == null) {
        setState(() {
          _myLoansLoading = false;
          _myLoansError = '当前运行时暂不支持读取我的借阅，请登录后重试';
        });
        return;
      }
      final result = await gateway.loadDiscoverLibMyLoans();
      if (!mounted || generation != _myLoansGeneration) return;
      setState(() {
        _myLoansResult = result;
        _myLoansLoading = false;
        final err = result.error?.trim();
        _myLoansError = (err != null && err.isNotEmpty) ? err : null;
      });
    } on Object catch (error) {
      if (!mounted || generation != _myLoansGeneration) return;
      setState(() {
        _myLoansLoading = false;
        _myLoansError = '加载我的借阅失败：${thuKitErrorMessage(error)}';
      });
    }
  }

  Future<void> _renewLoans(
    List<String> loanIds, {
    bool isBatch = false,
  }) async {
    if (loanIds.isEmpty) return;
    if (isBatch && _renewingAllLoans) return;
    setState(() {
      if (isBatch) {
        _renewingAllLoans = true;
      } else {
        _renewingLoanIds.addAll(loanIds);
      }
    });
    try {
      final gateway = await _resolveSafeActionsGateway();
      if (!mounted) return;
      if (gateway == null) {
        showThudoToast(context, '当前运行时暂不支持续借操作，请登录后重试', isError: true);
        return;
      }
      final result = await gateway.renewDiscoverLibLoans(loanIds: loanIds);
      if (!mounted) return;
      final message = _formatRenewResultMessage(result);
      showThudoToast(context, message);
      await _loadMyLoans();
    } on Object catch (error) {
      if (!mounted) return;
      showThudoToast(context, '续借失败：${thuKitErrorMessage(error)}', isError: true);
    } finally {
      if (mounted) {
        setState(() {
          if (isBatch) {
            _renewingAllLoans = false;
          } else {
            _renewingLoanIds.removeAll(loanIds);
          }
        });
      }
    }
  }

  String _formatRenewResultMessage(_DiscoverLibRenewResult result) {
    final err = result.error?.trim();
    if (err != null && err.isNotEmpty) {
      return '续借失败：$err';
    }
    final renewed = result.renewedCount.toInt();
    final failed = result.failedCount.toInt();
    if (failed == 0 && renewed > 0) {
      if (result.items.length == 1) {
        final due = result.items.first.newDueDate?.trim();
        if (due != null && due.isNotEmpty) {
          return '续借成功，新应还日期：$due';
        }
      }
      return '续借成功（共 $renewed 本）';
    }
    if (renewed > 0 && failed > 0) {
      return '部分续借完成：成功 $renewed 本，失败 $failed 本';
    }
    if (result.items.length == 1) {
      final status = result.items.first.loanStatus?.trim();
      if (status != null && status.isNotEmpty) {
        return '续借未成功：$status';
      }
    }
    return '未能完成续借（失败 ${failed > 0 ? failed : 1} 本）';
  }

  Future<void> _runDiscoverSearch() async {
    final query = _searchController?.text.trim() ?? '';
    if (query.isEmpty) return;

    if (_discoverCtrl != null &&
        _activeDiscoverQuery == query &&
        _activeDiscoverScope == _discoverScope) {
      if (!_discoverSearched) {
        setState(() => _discoverSearched = true);
      }
      await _discoverCtrl!.refresh();
      return;
    }

    _discoverCtrl?.dispose();
    final nextController = _createDiscoverController(query, _discoverScope);
    setState(() {
      _discoverCtrl = nextController;
      _activeDiscoverQuery = query;
      _activeDiscoverScope = _discoverScope;
      _discoverPage = 1;
      _discoverTotal = 0;
      _discoverExtraHits = const <DiscoverSearchHitDto>[];
      _discoverSearched = true;
    });
    await nextController.load();
  }

  Future<void> _showDiscoverBookDetailSheet(
    BuildContext context,
    DiscoverSearchHitDto hit,
  ) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _DiscoverBookHoldingsSheet(
        hit: hit,
        repository: widget.repository,
      ),
    );
  }

  Future<void> _loadMoreDiscoverHits() async {
    if (_discoverLoadingMore || _activeDiscoverQuery.isEmpty) return;
    final nextPage = _discoverPage + 1;
    setState(() => _discoverLoadingMore = true);
    try {
      final res = await widget.repository.searchDiscoverLibPageWithPolicy(
        query: _activeDiscoverQuery,
        scope: _activeDiscoverScope,
        page: nextPage,
        policy: ExtraReadPolicy.refresh,
      );
      if (!mounted) return;
      if (res != null && res.data.hits.isNotEmpty) {
        setState(() {
          _discoverPage = nextPage;
          _discoverTotal = res.data.total > 0 ? res.data.total : _discoverTotal;
          _discoverExtraHits = [..._discoverExtraHits, ...res.data.hits];
        });
      }
    } on Object catch (error) {
      if (mounted) {
        showThudoToast(
          context,
          '加载更多失败：${thuKitErrorMessage(error)}',
          isError: true,
        );
      }
    } finally {
      if (mounted) {
        setState(() => _discoverLoadingMore = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return ThudoPageScaffold(
      title: Text(widget.kind.title),
      maxWidth: ThudoBreakpoints.maxContentWidth,
      actions: [
        if (widget.kind == PublicCampusServiceKind.libraryTraffic)
          _foruiButton(
            context,
            variant: FButtonVariant.ghost,
            size: FButtonSizeVariant.sm,
            onPress: () => unawaited(
              showThudoDialog<void>(
                context: context,
                builder: (_) => const CourseSelectionReadDialog(),
              ),
            ),
            prefix: const Icon(Icons.school_outlined, size: 15),
            child: const Text('选课查询'),
          ),
        if (widget.kind == PublicCampusServiceKind.cloud)
          _foruiButton(
            context,
            key: const ValueKey<String>('cloud-open-web-action'),
            variant: FButtonVariant.ghost,
            size: FButtonSizeVariant.sm,
            onPress: () => openAuthenticatedWebView(
              context,
              title: '清华云盘',
              url: CampusWebViewRegistry.campusCloudDriveUrl,
              subtitle: 'cloud.tsinghua.edu.cn · 免登录文件管理',
            ),
            prefix: const Icon(Icons.open_in_new_rounded, size: 15),
            child: const Text('打开网页'),
          ),
        ThudoIconButton(
          tooltip: '刷新',
          icon: const Icon(Icons.refresh),
          onPressed: _handleRefresh,
        ),
      ],
      child: SafeArea(
        top: false,
        child: RefreshIndicator(
          onRefresh: _handleRefresh,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 28),
            children: [
              _buildBody(context),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildBody(BuildContext context) => switch (widget.kind) {
    PublicCampusServiceKind.libraryTraffic => _buildLibraryTrafficBody(context),
    PublicCampusServiceKind.cloud => _buildCloudBody(context),
    PublicCampusServiceKind.hall => _buildHallBody(context),
    PublicCampusServiceKind.career => _buildCareerBody(context),
    PublicCampusServiceKind.discover => _buildDiscoverAndEresourcesBody(context),
    PublicCampusServiceKind.bus => _buildBusBody(context),
    PublicCampusServiceKind.campusExtras => CampusExtrasOverviewSection(
      key: _campusExtrasKey,
    ),
  };

  Widget _buildLibraryTrafficBody(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final tokens = ThudoThemeExtension.of(context);
    final ctrl = _trafficCtrl!;
    return ListenableBuilder(
      listenable: ctrl,
      builder: (context, _) {
        final state = ctrl.state;
        final data = state.data;
        final occupancy = data != null && data.totalSeats > 0
            ? (data.usedSeats / data.totalSeats).clamp(0.0, 1.0)
            : null;
        final (occupancyColor, occupancyTone) = occupancy == null
            ? (scheme.primary, ThudoStatusTone.primary)
            : occupancy >= 0.85
            ? (tokens.danger, ThudoStatusTone.danger)
            : occupancy >= 0.65
            ? (tokens.warning, ThudoStatusTone.warning)
            : (tokens.success, ThudoStatusTone.success);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (state.hasData)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: SwrStatusBanner<LibraryTrafficDto>(
                  state: state,
                  onRetry: ctrl.refresh,
                  onDismissError: ctrl.dismissRefreshError,
                ),
              ),
            if (state.isInitialLoading)
              const _ExtraCompactStatus(loading: true, text: '正在加载图书馆实时馆情…')
            else if (state.error != null && !state.hasData)
              _ExtraCompactError(
                text: '图书馆实时在馆人数加载失败：${state.error}',
                onRetry: ctrl.refresh,
              )
            else if (data == null)
              const _ExtraCompactStatus(text: '暂无馆情数据')
            else ...[
              ThudoSurface(
                padding: const EdgeInsets.all(16),
                leadingAccentColor: occupancyColor,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(
                          Icons.local_library_outlined,
                          size: 18,
                          color: occupancyColor,
                        ),
                        const SizedBox(width: 7),
                        Expanded(
                          child: Text(
                            '实时在馆概况',
                            style: theme.textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        if (occupancy != null)
                          ThudoStatusPill(
                            label: '占用 ${(occupancy * 100).round()}%',
                            tone: occupancyTone,
                            compact: true,
                          ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Text(
                      '当前在馆 ${data.inLibraryCount} 人',
                      style: theme.textTheme.headlineSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      '座位已用 ${data.usedSeats}/${data.totalSeats}（剩余 ${data.availableSeats}）',
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: scheme.onSurfaceVariant,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                    if (occupancy != null) ...[
                      const SizedBox(height: 12),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(999),
                        child: LinearProgressIndicator(
                          value: occupancy,
                          minHeight: 8,
                          valueColor: AlwaysStoppedAnimation<Color>(
                            occupancyColor,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 12),
              ThudoCardGrid(
                minCardWidth: 160,
                maxColumns: 3,
                gap: 10,
                equalHeights: true,
                children: [
                  _MetricTile(
                    label: '已用座位',
                    value: '${data.usedSeats}',
                    accentColor: occupancyColor,
                  ),
                  _MetricTile(
                    label: '剩余座位',
                    value: '${data.availableSeats}',
                    accentColor: tokens.success,
                  ),
                  _MetricTile(
                    label: '总座位数',
                    value: '${data.totalSeats}',
                    accentColor: scheme.primary,
                  ),
                ],
              ),
            ],
          ],
        );
      },
    );
  }

  Widget _buildCloudBody(BuildContext context) {
    return CloudLibrariesBrowserCard(key: _cloudLibrariesKey);
  }

  Widget _buildHallBody(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final ctrl = _hallCtrl!;
    return ListenableBuilder(
      listenable: ctrl,
      builder: (context, _) {
        final state = ctrl.state;
        final events = state.data ?? const [];
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (state.hasData)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: SwrStatusBanner<List<HallEventDto>>(
                  state: state,
                  onRetry: ctrl.refresh,
                  onDismissError: ctrl.dismissRefreshError,
                ),
              ),
            if (state.isInitialLoading)
              const _ExtraCompactStatus(loading: true, text: '正在加载新清华学堂演出…')
            else if (state.error != null && !state.hasData)
              _ExtraCompactError(
                text: '加载新清华学堂失败：${state.error}',
                onRetry: ctrl.refresh,
              )
            else if (events.isEmpty)
              const _ExtraCompactStatus(text: '暂无近期演出活动')
            else ...[
              _ExtraSectionSummary(
                icon: Icons.theater_comedy_outlined,
                title: '近期演出',
                trailing: '${events.length} 场演出',
              ),
              const SizedBox(height: 8),
              ThudoCardGrid(
                minCardWidth: 320,
                maxColumns: 3,
                gap: 10,
                equalHeights: true,
                perRowHeights: true,
                children: [
                  for (var i = 0; i < events.length; i++)
                    ThudoSurface(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 9,
                  ),
                  leadingAccentColor: scheme.primary,
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _ExtraDateCalendarBlock(
                        rawText: events[i].showTime,
                        fallbackTop: '演出',
                        fallbackBottom: '近期',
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
                                    events[i].title,
                                    style: theme.textTheme.titleSmall?.copyWith(
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                                if (events[i].id.trim().isNotEmpty)
                                  _foruiButton(
                                    context,
                                    variant: FButtonVariant.ghost,
                                    size: FButtonSizeVariant.sm,
                                    onPress: () => unawaited(
                                      showHallEventDetailDialog(
                                        context,
                                        eventId: events[i].id,
                                        title: events[i].title,
                                      ),
                                    ),
                                    child: const Text('详情'),
                                  ),
                              ],
                            ),
                            if (events[i].showTime.isNotEmpty ||
                                events[i].venue.isNotEmpty) ...[
                              const SizedBox(height: 4),
                              Text(
                                [
                                  if (events[i].showTime.isNotEmpty)
                                    events[i].showTime,
                                  if (events[i].venue.isNotEmpty)
                                    events[i].venue,
                                ].join(' · '),
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: scheme.onSurfaceVariant,
                                  fontFeatures: const [
                                    FontFeature.tabularFigures(),
                                  ],
                                ),
                              ),
                            ],
                            if (events[i].category.isNotEmpty ||
                                events[i].priceInfo.isNotEmpty) ...[
                              const SizedBox(height: 6),
                              Wrap(
                                crossAxisAlignment: WrapCrossAlignment.center,
                                spacing: 6,
                                runSpacing: 6,
                                children: [
                                  if (events[i].category.isNotEmpty)
                                    _ExtraPillTag(
                                      label: events[i].category,
                                      highlighted: false,
                                    ),
                                  if (events[i].priceInfo.isNotEmpty)
                                    _ExtraPillTag(
                                      label: events[i].priceInfo,
                                      highlighted: true,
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
                ],
              ),
            ],
          ],
        );
      },
    );
  }

  Widget _buildCareerBody(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final ctrl = _careerCtrl!;
    return ListenableBuilder(
      listenable: ctrl,
      builder: (context, _) {
        final state = ctrl.state;
        final talks = state.data ?? const [];
        final dayLabel = _careerDayLabel(_careerDayOffset);
        final showTalks =
            _careerSectionFilter == 'all' || _careerSectionFilter == 'talks';
        final showCategories =
            _careerSectionFilter == 'all' ||
            _careerSectionFilter == 'categories';
        final showJobs =
            _careerSectionFilter == 'all' || _careerSectionFilter == 'jobs';
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 6,
              runSpacing: 6,
              children: [
                ThudoFilterPill(
                  key: const ValueKey<String>('career-filter-all'),
                  label: '全部',
                  selected: _careerSectionFilter == 'all',
                  expand: false,
                  onPressed: () =>
                      setState(() => _careerSectionFilter = 'all'),
                ),
                ThudoFilterPill(
                  key: const ValueKey<String>('career-filter-talks'),
                  label: '宣讲会 (${talks.length})',
                  selected: _careerSectionFilter == 'talks',
                  expand: false,
                  onPressed: () =>
                      setState(() => _careerSectionFilter = 'talks'),
                ),
                ThudoFilterPill(
                  key: const ValueKey<String>('career-filter-categories'),
                  label: '招聘分类',
                  selected: _careerSectionFilter == 'categories',
                  expand: false,
                  onPressed: () =>
                      setState(() => _careerSectionFilter = 'categories'),
                ),
                ThudoFilterPill(
                  key: const ValueKey<String>('career-filter-jobs'),
                  label: '最新岗位',
                  selected: _careerSectionFilter == 'jobs',
                  expand: false,
                  onPressed: () =>
                      setState(() => _careerSectionFilter = 'jobs'),
                ),
              ],
            ),
            const SizedBox(height: 12),
            if (showTalks) ...[
              Row(
                children: [
                  Expanded(
                    child: _ExtraSectionSummary(
                      icon: Icons.work_outline_rounded,
                      title: '$dayLabel宣讲会',
                      trailing: '${talks.length} 场',
                    ),
                  ),
                  const SizedBox(width: 8),
                  for (final offset in const [0, 1, 2]) ...[
                    if (offset > 0) const SizedBox(width: 4),
                    ThudoFilterPill(
                      key: ValueKey<String>('career-day-$offset'),
                      label: _careerDayLabel(offset),
                      selected: _careerDayOffset == offset,
                      expand: false,
                      onPressed: () {
                        if (_careerDayOffset == offset) return;
                        setState(() => _careerDayOffset = offset);
                        unawaited(ctrl.load());
                      },
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 8),
              if (state.hasData)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: SwrStatusBanner<List<CareerTalkDto>>(
                    state: state,
                    onRetry: ctrl.refresh,
                    onDismissError: ctrl.dismissRefreshError,
                  ),
                ),
              if (state.isInitialLoading)
                _ExtraCompactStatus(loading: true, text: '正在加载$dayLabel宣讲会…')
              else if (state.error != null && !state.hasData)
                _ExtraCompactError(
                  text: '加载宣讲会失败：${state.error}',
                  onRetry: ctrl.refresh,
                )
              else if (talks.isEmpty)
                _ExtraCompactStatus(text: '$dayLabel暂无宣讲会安排，可切换其他日期或浏览下方招聘岗位')
              else ...[
              const SizedBox(height: 8),
              ThudoCardGrid(
                minCardWidth: 320,
                maxColumns: 3,
                gap: 10,
                equalHeights: true,
                perRowHeights: true,
                children: [
                  for (var i = 0; i < talks.length; i++)
                    ThudoSurface(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 9,
                  ),
                  leadingAccentColor: ThudoThemeExtension.of(context).info,
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      _ExtraDateCalendarBlock(
                        rawText: talks[i].time,
                        fallbackTop: '今日',
                        fallbackBottom: '宣讲',
                        accentColor: ThudoThemeExtension.of(context).info,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.center,
                              children: [
                                Expanded(
                                  child: Text(
                                    talks[i].title,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: theme.textTheme.titleSmall?.copyWith(
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                const _ExtraPillTag(
                                  label: '宣讲会',
                                  highlighted: false,
                                ),
                              ],
                            ),
                            if (talks[i].time.isNotEmpty ||
                                talks[i].location.isNotEmpty) ...[
                              const SizedBox(height: 3),
                              Text(
                                [
                                  if (talks[i].time.isNotEmpty) talks[i].time,
                                  if (talks[i].location.isNotEmpty)
                                    talks[i].location,
                                ].join(' · '),
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: scheme.onSurfaceVariant,
                                  fontFeatures: const [
                                    FontFeature.tabularFigures(),
                                  ],
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                ],
              ),
            ],
            ],
            if (showCategories) ...[
              if (showTalks) const SizedBox(height: 16),
              const CareerJobPostTabsSection(),
            ],
            if (showJobs) ...[
              if (showTalks || showCategories) const SizedBox(height: 16),
              const CareerJobsReadSection(),
            ],
          ],
        );
      },
    );
  }

  Widget _buildMyLibraryLoansCard(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final loans = _myLoansResult?.loans ?? const <_DiscoverLibLoanRecord>[];
    final renewableLoanIds = [
      for (final loan in loans)
        if (loan.renewable) loan.loanId,
    ];
    final canRenewAll =
        renewableLoanIds.isNotEmpty &&
        !_renewingAllLoans &&
        _renewingLoanIds.isEmpty &&
        !_myLoansLoading;

    return ThudoSurface(
      padding: const EdgeInsets.all(14),
      leadingAccentColor: scheme.primary,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(
                Icons.library_books_outlined,
                size: 18,
                color: scheme.primary,
              ),
              const SizedBox(width: 7),
              Flexible(
                child: Text(
                  '我的借阅与续借',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              if (_myLoansResult != null) ...[
                const SizedBox(width: 8),
                ThudoStatusPill(
                  label: '${loans.length} 本在借',
                  tone: ThudoStatusTone.primary,
                  compact: true,
                ),
              ],
              const Spacer(),
              ThudoIconButton(
                tooltip: '刷新借阅',
                onPressed: _myLoansLoading
                    ? null
                    : () => unawaited(_loadMyLoans()),
                icon: const Icon(Icons.refresh, size: 18),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            runSpacing: 8,
            children: [
              ThudoButton(
                variant: FButtonVariant.outline,
                size: FButtonSizeVariant.sm,
                mainAxisSize: MainAxisSize.min,
                onPress: () =>
                    unawaited(showDiscoverLibraryAccountDialog(context)),
                prefix: const Icon(Icons.account_balance_outlined, size: 16),
                child: const Text('我的图书馆'),
              ),
              ThudoButton(
                variant: FButtonVariant.secondary,
                size: FButtonSizeVariant.sm,
                mainAxisSize: MainAxisSize.min,
                onPress: canRenewAll
                    ? () => unawaited(
                          _renewLoans(renewableLoanIds, isBatch: true),
                        )
                    : null,
                prefix: _renewingAllLoans
                    ? const ThudoActivityIndicator(size: 14, label: '正在续借')
                    : const Icon(Icons.autorenew_rounded, size: 16),
                child: const Text('一键全部续借'),
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (_myLoansLoading && _myLoansResult == null)
            Row(
              children: [
                const ThudoActivityIndicator(size: 15, label: '正在加载我的借阅列表'),
                const SizedBox(width: 10),
                Text(
                  '正在加载我的借阅列表…',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ],
            )
          else if (_myLoansError != null && loans.isEmpty)
            Row(
              children: [
                Icon(Icons.error_outline_rounded, size: 18, color: scheme.error),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    _myLoansError!,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: scheme.error,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                _foruiButton(
          context,
                  variant: FButtonVariant.outline,
                  size: FButtonSizeVariant.sm,
                  onPress: () => unawaited(_loadMyLoans()),
                  child: const Text('重试'),
                ),
              ],
            )
          else if (loans.isEmpty)
            Text(
              '当前暂无在借图书',
              style: theme.textTheme.bodySmall?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            )
          else ...[
            if (_myLoansError != null) ...[
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(
                  _myLoansError!,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: scheme.error,
                  ),
                ),
              ),
            ],
            for (var i = 0; i < loans.length; i++) ...[
              if (i > 0) ...[
                const SizedBox(height: 8),
                const ThudoDivider(),
                const SizedBox(height: 8),
              ],
              _buildLoanRow(context, loans[i]),
            ],
          ],
        ],
      ),
    );
  }

  Widget _buildLoanRow(
    BuildContext context,
    _DiscoverLibLoanRecord loan,
  ) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final isRenewing = _renewingAllLoans || _renewingLoanIds.contains(loan.loanId);
    final dueParts = [
      if (loan.dueDate != null && loan.dueDate!.trim().isNotEmpty)
        loan.dueDate!.trim(),
      if (loan.dueHour != null && loan.dueHour!.trim().isNotEmpty)
        loan.dueHour!.trim(),
    ];
    final dueText = dueParts.isEmpty ? '应还日期未知' : '应还：${dueParts.join(' ')}';
    final dueUrgency = _loanDueUrgency(context, loan.dueDate);
    final statusText = loan.renewed == true
        ? '已续借'
        : (loan.loanStatus != null && loan.loanStatus!.trim().isNotEmpty)
            ? loan.loanStatus!.trim()
            : (loan.renewable ? '可续借' : '不可续借');
    final metaParts = [
      dueText,
      statusText,
      if (loan.location != null && loan.location!.trim().isNotEmpty)
        loan.location!.trim(),
      if (loan.callNumber != null && loan.callNumber!.trim().isNotEmpty)
        loan.callNumber!.trim(),
    ];

    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        if (_tryParseTearOffDate(loan.dueDate) case final parsed?) ...[
          ThudoTearOffDateBadge(
            topLabel: parsed.$1,
            dayText: parsed.$2,
            accentColor: dueUrgency?.$2 ?? scheme.primary,
            width: 44,
            compact: true,
          ),
          const SizedBox(width: 10),
        ],
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      loan.title,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  if (dueUrgency != null) ...[
                    const SizedBox(width: 8),
                    ThudoStatusPill(
                      icon: Icons.schedule_rounded,
                      label: dueUrgency.$1,
                      tone: dueUrgency.$3,
                      compact: true,
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 3),
              Text(
                metaParts.join(' · '),
                style: theme.textTheme.bodySmall?.copyWith(
                  color: dueUrgency != null
                      ? dueUrgency.$2
                      : scheme.onSurfaceVariant,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 10),
        _foruiButton(
          context,
          variant: FButtonVariant.outline,
          size: FButtonSizeVariant.sm,
          onPress: (!loan.renewable || isRenewing)
              ? null
              : () => unawaited(_renewLoans([loan.loanId])),
          child: isRenewing
              ? const ThudoActivityIndicator(size: 14, label: '正在续借')
              : const Text('续借'),
        ),
      ],
    );
  }

  Widget _buildDiscoverAndEresourcesBody(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 8,
          runSpacing: 8,
          children: [
            ThudoFilterPill(
              label: '水木搜索',
              icon: Icons.manage_search_rounded,
              selected: _discoverSectionIndex == 0,
              expand: false,
              onPressed: () {
                if (_discoverSectionIndex != 0) {
                  setState(() => _discoverSectionIndex = 0);
                }
              },
            ),
            ThudoFilterPill(
              label: '校外电子资源',
              icon: Icons.public_rounded,
              selected: _discoverSectionIndex == 1,
              expand: false,
              onPressed: () {
                if (_discoverSectionIndex != 1) {
                  setState(() => _discoverSectionIndex = 1);
                }
              },
            ),
          ],
        ),
        const SizedBox(height: 14),
        if (_discoverSectionIndex == 0)
          _buildDiscoverBody(context)
        else
          const CampusExtrasOverviewSection(
            topic: CampusExtrasTopic.offCampusEresources,
          ),
      ],
    );
  }

  Widget _buildDiscoverBody(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final ctrl = _discoverCtrl!;
    final searchController = _searchController!;
    return ListenableBuilder(
      listenable: ctrl,
      builder: (context, _) {
        final state = ctrl.state;
        final hits = state.data ?? const [];
        final busy = state.isInitialLoading || state.isRefreshing;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _buildMyLibraryLoansCard(context),
            const SizedBox(height: 12),
            ThudoSurface(
              padding: const EdgeInsets.all(14),
              leadingAccentColor: scheme.primary,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Icon(
                        Icons.search_rounded,
                        size: 18,
                        color: scheme.primary,
                      ),
                      const SizedBox(width: 7),
                      Expanded(
                        child: Text(
                          '清华图书馆馆藏书目',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: ThudoTextField(
                          controller: searchController,
                          textInputAction: TextInputAction.search,
                          hint: '搜索清华图书馆馆藏书目…',
                          onSubmitted: (_) => unawaited(_runDiscoverSearch()),
                        ),
                      ),
                      const SizedBox(width: 8),
                      _foruiButton(
                        context,
                        variant: FButtonVariant.primary,
                        size: FButtonSizeVariant.sm,
                        onPress: busy
                            ? null
                            : () => unawaited(_runDiscoverSearch()),
                        child: const Text('检索'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        for (var i = 0; i < _discoverScopes.length; i++) ...[
                          if (i > 0) const SizedBox(width: 6),
                          _DiscoverScopeChip(
                            label: _discoverScopes[i].name,
                            selected: _discoverScope == _discoverScopes[i].code,
                            onTap: () {
                              final nextScope = _discoverScopes[i].code;
                              if (_discoverScope == nextScope) return;
                              setState(() => _discoverScope = nextScope);
                              if (_discoverSearched &&
                                  (_searchController?.text.trim().isNotEmpty ??
                                      false)) {
                                unawaited(_runDiscoverSearch());
                              }
                            },
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            if (state.hasData)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: SwrStatusBanner<List<DiscoverSearchHitDto>>(
                  state: state,
                  onRetry: ctrl.refresh,
                  onDismissError: ctrl.dismissRefreshError,
                ),
              ),
            if (state.isInitialLoading)
              const _ExtraCompactStatus(loading: true, text: '正在检索馆藏书目…')
            else if (state.error != null && !state.hasData)
              _ExtraCompactError(
                text: '检索失败：${state.error}',
                onRetry: ctrl.refresh,
              )
            else if (!_discoverSearched)
              const _ExtraCompactStatus(text: '输入关键词以检索清华图书馆馆藏书目')
            else if (hits.isEmpty)
              const _ExtraCompactStatus(text: '未找到匹配的馆藏书目')
            else ...[
              Builder(
                builder: (context) {
                  final allHits = [...hits, ..._discoverExtraHits];
                  final hasMore =
                      _discoverTotal > 0 && allHits.length < _discoverTotal;
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _ExtraSectionSummary(
                        icon: Icons.menu_book_outlined,
                        title: '检索结果',
                        trailing: _discoverTotal > allHits.length
                            ? '${allHits.length} / $_discoverTotal 条'
                            : '${allHits.length} 条',
                      ),
                      const SizedBox(height: 8),
                      ThudoCardGrid(
                        minCardWidth: 360,
                        maxColumns: 2,
                        gap: 10,
                        equalHeights: true,
                        perRowHeights: true,
                        children: [
                          for (var i = 0; i < allHits.length; i++)
                            _DiscoverSearchHitCard(
                              hit: allHits[i],
                              onTap: () => unawaited(
                                _showDiscoverBookDetailSheet(
                                  context,
                                  allHits[i],
                                ),
                              ),
                            ),
                        ],
                      ),
                      if (hasMore) ...[
                        const SizedBox(height: 12),
                        Center(
                          child: ThudoButton(
                            variant: FButtonVariant.outline,
                            size: FButtonSizeVariant.sm,
                            mainAxisSize: MainAxisSize.min,
                            onPress: _discoverLoadingMore
                                ? null
                                : () => unawaited(_loadMoreDiscoverHits()),
                            prefix: _discoverLoadingMore
                                ? const ThudoActivityIndicator(
                                    size: 14,
                                    label: '正在加载更多书目',
                                  )
                                : const Icon(Icons.expand_more_rounded, size: 16),
                            child: Text(
                              _discoverLoadingMore
                                  ? '正在加载…'
                                  : '加载更多（剩余 ${_discoverTotal - allHits.length} 条）',
                            ),
                          ),
                        ),
                      ],
                    ],
                  );
                },
              ),
            ],
          ],
        );
      },
    );
  }

  Widget _buildBusBody(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final tokens = ThudoThemeExtension.of(context);
    final ctrl = _busCtrl!;
    final stopController = _busStopSearchController;
    return ListenableBuilder(
      listenable: ctrl,
      builder: (context, _) {
        final state = ctrl.state;
        final bus = state.data;
        final query = _busStopQuery.trim();
        final lowerQuery = query.toLowerCase();
        final filteredRoutes = bus == null
            ? const <CampusBusRouteDto>[]
            : lowerQuery.isEmpty
            ? bus.routes
            : bus.routes
                  .where(
                    (route) =>
                        route.stops.any(
                          (stop) => stop.toLowerCase().contains(lowerQuery),
                        ) ||
                        route.name.toLowerCase().contains(lowerQuery) ||
                        route.departure.toLowerCase().contains(lowerQuery),
                  )
                  .toList(growable: false);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (state.hasData)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: SwrStatusBanner<CampusBusInfoDto>(
                  state: state,
                  onRetry: ctrl.refresh,
                  onDismissError: ctrl.dismissRefreshError,
                ),
              ),
            if (state.isInitialLoading)
              const _ExtraCompactStatus(loading: true, text: '正在加载校园班车信息…')
            else if (state.error != null && !state.hasData)
              _ExtraCompactError(
                text: '加载校园班车信息失败：${state.error}',
                onRetry: ctrl.refresh,
              )
            else if (bus == null)
              const _ExtraCompactStatus(text: '暂无校园班车信息')
            else ...[
              ThudoSurface(
                tone: ThudoSurfaceTone.subtle,
                leadingAccentColor: tokens.info,
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 10,
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      Icons.schedule_outlined,
                      size: 18,
                      color: tokens.info,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '运营时间',
                            style: theme.textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '工作日：${bus.weekdayHours}\n周末及节假日：${bus.weekendHours}',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: scheme.onSurfaceVariant,
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              if (bus.routes.isNotEmpty) ...[
                const SizedBox(height: 10),
                ThudoSurface(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 9,
                  ),
                  leadingAccentColor: scheme.primary,
                  child: Row(
                    children: [
                      Expanded(
                        child: ThudoTextField(
                          controller: stopController,
                          hint: '按站点搜索线路（如：西门、紫荆、六教）…',
                          prefixIcon: const Icon(
                            Icons.search_rounded,
                            size: 18,
                          ),
                          onChanged: (value) =>
                              setState(() => _busStopQuery = value),
                        ),
                      ),
                      if (query.isNotEmpty) ...[
                        const SizedBox(width: 8),
                        _foruiButton(
                          context,
                          variant: FButtonVariant.ghost,
                          size: FButtonSizeVariant.sm,
                          onPress: () {
                            stopController?.clear();
                            setState(() => _busStopQuery = '');
                          },
                          child: const Text('清除'),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                _ExtraSectionSummary(
                  icon: Icons.directions_bus_outlined,
                  title: '班车线路',
                  trailing: query.isEmpty
                      ? '${bus.routes.length} 条线路'
                      : '命中 ${filteredRoutes.length} / ${bus.routes.length} 条线路',
                ),
                if (filteredRoutes.isEmpty) ...[
                  const SizedBox(height: 8),
                  _ExtraCompactStatus(
                    text: '未找到经过「$query」的班车线路',
                  ),
                ],
              ],
              for (final route in filteredRoutes) ...[
                const SizedBox(height: 8),
                ThudoSurface(
                  leadingAccentColor: scheme.primary,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 10,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(
                            Icons.directions_bus_outlined,
                            size: 18,
                            color: scheme.primary,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              route.name,
                              style: theme.textTheme.titleSmall?.copyWith(
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          if (route.stops.isNotEmpty) ...[
                            const SizedBox(width: 8),
                            ThudoStatusPill(
                              label: '${route.stops.length} 站',
                              tone: ThudoStatusTone.primary,
                              compact: true,
                            ),
                          ],
                        ],
                      ),
                      if (route.departure.isNotEmpty ||
                          route.scheduleSummary.isNotEmpty) ...[
                        const SizedBox(height: 3),
                        Text(
                          [
                            if (route.departure.isNotEmpty)
                              '发车点：${route.departure}',
                            if (route.scheduleSummary.isNotEmpty)
                              route.scheduleSummary,
                          ].join(' · '),
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: scheme.onSurfaceVariant,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ],
                      if (route.stops.isNotEmpty) ...[
                        const SizedBox(height: 12),
                        _ShuttleRouteStopBar(
                          stops: route.stops,
                          highlightQuery: query,
                        ),
                      ],
                    ],
                  ),
                ),
              ],
              for (final notice in bus.notices) ...[
                const SizedBox(height: 8),
                ThudoSurface(
                  tone: ThudoSurfaceTone.subtle,
                  leadingAccentColor: tokens.warning,
                  padding: const EdgeInsets.all(11),
                  child: Text(notice, style: theme.textTheme.bodySmall),
                ),
              ],
            ],
          ],
        );
      },
    );
  }
}

(String, Color, ThudoStatusTone)? _loanDueUrgency(
  BuildContext context,
  String? rawDueDate,
) {
  final raw = rawDueDate?.trim() ?? '';
  if (raw.isEmpty) return null;
  DateTime? parsed;
  final ymdMatch = RegExp(r'(\d{4})[-/.](\d{1,2})[-/.](\d{1,2})').firstMatch(raw);
  if (ymdMatch != null) {
    final y = int.tryParse(ymdMatch.group(1)!);
    final m = int.tryParse(ymdMatch.group(2)!);
    final d = int.tryParse(ymdMatch.group(3)!);
    if (y != null && m != null && d != null) {
      parsed = DateTime(y, m, d);
    }
  } else if (RegExp(r'^\d{8}$').hasMatch(raw)) {
    final y = int.tryParse(raw.substring(0, 4));
    final m = int.tryParse(raw.substring(4, 6));
    final d = int.tryParse(raw.substring(6, 8));
    if (y != null && m != null && d != null) {
      parsed = DateTime(y, m, d);
    }
  }
  if (parsed == null) return null;
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  final diff = parsed.difference(today).inDays;
  final tokens = ThudoThemeExtension.of(context);
  if (diff < 0) {
    return ('已逾期 ${-diff} 天', tokens.danger, ThudoStatusTone.danger);
  }
  if (diff == 0) {
    return ('今日到期', tokens.danger, ThudoStatusTone.danger);
  }
  if (diff <= 3) {
    return ('$diff 天后到期', tokens.warning, ThudoStatusTone.warning);
  }
  return null;
}

(String, String)? _tryParseTearOffDate(String? rawDate) {
  final text = rawDate?.trim() ?? '';
  if (text.isEmpty) return null;
  final ymd = RegExp(r'(?:\d{4}[-/.])?(\d{1,2})[-/.月](\d{1,2})').firstMatch(text);
  if (ymd != null) {
    final month = int.tryParse(ymd.group(1)!) ?? 0;
    final day = ymd.group(2)!.padLeft(2, '0');
    if (month >= 1 && month <= 12) {
      return ('$month月', day);
    }
  }
  if (RegExp(r'^\d{8}$').hasMatch(text)) {
    final month = int.tryParse(text.substring(4, 6)) ?? 0;
    final day = text.substring(6, 8);
    if (month >= 1 && month <= 12) {
      return ('$month月', day);
    }
  }
  return null;
}

class _ExtraDateCalendarBlock extends StatelessWidget {
  const _ExtraDateCalendarBlock({
    required this.rawText,
    required this.fallbackTop,
    required this.fallbackBottom,
    this.accentColor,
  });

  final String rawText;
  final String fallbackTop;
  final String fallbackBottom;
  final Color? accentColor;

  (String, String) _parse() {
    final parsedDate = _tryParseTearOffDate(rawText);
    if (parsedDate != null) return parsedDate;
    final text = rawText.trim();
    final hm = RegExp(r'(\d{1,2}:\d{2})').firstMatch(text);
    if (hm != null) {
      return (fallbackTop, hm.group(1)!);
    }
    return (fallbackTop, fallbackBottom);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final (top, bottom) = _parse();
    return ThudoTearOffDateBadge(
      topLabel: top,
      dayText: bottom,
      accentColor: accentColor ?? scheme.primary,
      width: 52,
      compact: true,
    );
  }
}

class _ExtraPillTag extends StatelessWidget {
  const _ExtraPillTag({required this.label, required this.highlighted});

  final String label;
  final bool highlighted;

  @override
  Widget build(BuildContext context) {
    return ThudoStatusPill(
      label: label,
      tone: highlighted ? ThudoStatusTone.primary : ThudoStatusTone.neutral,
      compact: true,
    );
  }
}

class _ShuttleRouteStopBar extends StatelessWidget {
  const _ShuttleRouteStopBar({
    required this.stops,
    this.highlightQuery = '',
  });

  final List<String> stops;
  final String highlightQuery;

  static const double _minStopWidth = 112.0;
  static const double _maxStopWidth = 176.0;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final tokens = ThudoThemeExtension.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final lowerQuery = highlightQuery.trim().toLowerCase();

    return LayoutBuilder(
      builder: (context, constraints) {
        final availableWidth = constraints.maxWidth.isFinite
            ? constraints.maxWidth
            : stops.length * _minStopWidth;
        final innerWidth = (availableWidth - 16).clamp(0.0, double.infinity);
        final naturalTotal = stops.length * _minStopWidth;
        final fitsInline = stops.isNotEmpty && naturalTotal <= innerWidth;
        final stopWidth = fitsInline
            ? (innerWidth / stops.length)
                  .floorToDouble()
                  .clamp(_minStopWidth, _maxStopWidth)
            : _minStopWidth;
        final railColor = scheme.primary.withValues(alpha: isDark ? 0.42 : 0.34);

        final row = Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (var i = 0; i < stops.length; i++)
              _buildStopNode(
                context: context,
                index: i,
                stopWidth: stopWidth,
                lowerQuery: lowerQuery,
                railColor: railColor,
                isDark: isDark,
              ),
          ],
        );

        return Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
          decoration: BoxDecoration(
            color: tokens.surfaceSubtle,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: scheme.outlineVariant.withValues(
                alpha: isDark ? 0.35 : 0.5,
              ),
            ),
          ),
          child: fitsInline
              ? Align(
                  alignment: Alignment.centerLeft,
                  child: row,
                )
              : SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: row,
                ),
        );
      },
    );
  }

  Widget _buildStopNode({
    required BuildContext context,
    required int index,
    required double stopWidth,
    required String lowerQuery,
    required Color railColor,
    required bool isDark,
  }) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final label = stops[index];
    final isFirst = index == 0;
    final isLast = index == stops.length - 1;
    final isTerminal = isFirst || isLast;
    final isMatched =
        lowerQuery.isNotEmpty && label.toLowerCase().contains(lowerQuery);
    final dotSize = isMatched ? 13.0 : (isTerminal ? 11.0 : 9.0);

    return SizedBox(
      width: stopWidth,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            height: 22,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Expanded(
                  child: isFirst
                      ? const SizedBox.shrink()
                      : Container(
                          height: 2.5,
                          decoration: BoxDecoration(
                            color: railColor,
                            borderRadius: const BorderRadius.horizontal(
                              left: Radius.circular(2),
                            ),
                          ),
                        ),
                ),
                AnimatedContainer(
                  duration: ThudoMotion.durationOf(
                    context,
                    ThudoMotion.fast,
                  ),
                  curve: ThudoMotion.standard,
                  width: dotSize,
                  height: dotSize,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: isMatched || isTerminal
                        ? scheme.primary
                        : scheme.surface,
                    border: Border.all(
                      color: scheme.primary,
                      width: isMatched ? 2.5 : 2,
                    ),
                    boxShadow: isMatched
                        ? [
                            BoxShadow(
                              color: scheme.primary.withValues(alpha: 0.42),
                              blurRadius: 7,
                              spreadRadius: 1.5,
                            ),
                          ]
                        : isTerminal
                        ? [
                            BoxShadow(
                              color: scheme.primary.withValues(
                                alpha: isDark ? 0.28 : 0.22,
                              ),
                              blurRadius: 4,
                              spreadRadius: 1,
                            ),
                          ]
                        : null,
                  ),
                ),
                Expanded(
                  child: isLast
                      ? const SizedBox.shrink()
                      : Container(
                          height: 2.5,
                          decoration: BoxDecoration(
                            color: railColor,
                            borderRadius: const BorderRadius.horizontal(
                              right: Radius.circular(2),
                            ),
                          ),
                        ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 6),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6),
            child: AnimatedContainer(
              duration: ThudoMotion.durationOf(
                context,
                ThudoMotion.fast,
              ),
              curve: ThudoMotion.standard,
              padding: isMatched
                  ? const EdgeInsets.symmetric(horizontal: 7, vertical: 2.5)
                  : const EdgeInsets.symmetric(horizontal: 2, vertical: 1),
              decoration: BoxDecoration(
                color: isMatched
                    ? scheme.primaryContainer
                    : Colors.transparent,
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(
                label,
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.labelSmall?.copyWith(
                  fontSize: 11.5,
                  height: 1.32,
                  color: isMatched
                      ? scheme.onPrimaryContainer
                      : (isTerminal
                            ? scheme.onSurface
                            : scheme.onSurfaceVariant),
                  fontWeight: isMatched || isTerminal
                      ? FontWeight.w700
                      : FontWeight.w500,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _MetricTile extends StatelessWidget {
  const _MetricTile({
    required this.label,
    required this.value,
    this.accentColor,
  });

  final String label;
  final String value;
  final Color? accentColor;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return ThudoSurface(
      tone: ThudoSurfaceTone.subtle,
      leadingAccentColor: accentColor,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            label,
            style: theme.textTheme.bodySmall?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            value,
            style: theme.textTheme.titleLarge?.copyWith(
              fontWeight: FontWeight.w700,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }
}

class _ExtraSectionSummary extends StatelessWidget {
  const _ExtraSectionSummary({
    required this.icon,
    required this.title,
    this.trailing,
  });

  final IconData icon;
  final String title;
  final String? trailing;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Row(
      children: [
        Icon(icon, size: 18, color: scheme.primary),
        const SizedBox(width: 7),
        Expanded(
          child: Text(
            title,
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        if (trailing != null)
          ThudoStatusPill(
            label: trailing!,
            tone: ThudoStatusTone.neutral,
            compact: true,
          ),
      ],
    );
  }
}

class _CourseSelectionEmptyCard extends StatelessWidget {
  const _CourseSelectionEmptyCard({
    super.key,
    required this.icon,
    required this.title,
    required this.subtitle,
    this.actionLabel,
    this.onAction,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    return ThudoSurface(
      tone: ThudoSurfaceTone.subtle,
      padding: const EdgeInsets.all(16),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 20, color: muted),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  subtitle,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: muted,
                    height: 1.45,
                  ),
                ),
                if (actionLabel != null && onAction != null) ...[
                  const SizedBox(height: 10),
                  ThudoButton(
                    variant: FButtonVariant.outline,
                    size: FButtonSizeVariant.sm,
                    mainAxisSize: MainAxisSize.min,
                    onPress: onAction,
                    prefix: const Icon(Icons.refresh_rounded, size: 15),
                    child: Text(actionLabel!),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ExtraCompactStatus extends StatelessWidget {
  const _ExtraCompactStatus({this.loading = false, required this.text});

  final bool loading;
  final String text;

  @override
  Widget build(BuildContext context) {
    if (loading) {
      return const ThudoListSkeleton(itemCount: 3, dense: true);
    }
    final scheme = Theme.of(context).colorScheme;
    return ThudoSurface(
      tone: ThudoSurfaceTone.subtle,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: Row(
        children: [
          Expanded(
            child: Text(
              text,
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
            ),
          ),
        ],
      ),
    );
  }
}

class _ExtraCompactError extends StatelessWidget {
  const _ExtraCompactError({required this.text, required this.onRetry});

  final String text;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return ThudoSurface(
      leadingAccentColor: ThudoThemeExtension.of(context).danger,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
      child: Row(
        children: [
          Icon(Icons.error_outline_rounded, size: 18, color: scheme.error),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              text,
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(color: scheme.error),
            ),
          ),
          const SizedBox(width: 8),
          _foruiButton(
          context,
            variant: FButtonVariant.outline,
            size: FButtonSizeVariant.sm,
            onPress: onRetry,
            child: const Text('重试'),
          ),
        ],
      ),
    );
  }
}


/// Opens the centered read-only course selection, catalog search, and wish list dialog.
Future<void> showCourseSelectionReadDialog(
  BuildContext context, {
  Object? gateway,
  Object? p3Gateway,
  String? initialTerm,
}) {
  return showThudoDialog<void>(
    context: context,
    builder: (_) => CourseSelectionReadDialog(
      gateway: gateway,
      p3Gateway: p3Gateway,
      initialTerm: initialTerm,
    ),
  );
}

/// Read-only dialog displaying selected courses, course catalog search, and
/// undergraduate wish list, paired with one-tap authenticated WebView handoffs
/// for course add/drop.
class CourseSelectionReadDialog extends ConsumerStatefulWidget {
  const CourseSelectionReadDialog({
    super.key,
    this.gateway,
    this.p3Gateway,
    this.initialTerm,
  });

  final Object? gateway;
  final Object? p3Gateway;
  final String? initialTerm;

  @override
  ConsumerState<CourseSelectionReadDialog> createState() =>
      _CourseSelectionReadDialogState();
}

class _CourseSelectionReadDialogState
    extends ConsumerState<CourseSelectionReadDialog> {
  int _activeTabIndex = 0;
  final TextEditingController _catalogQueryController = TextEditingController();

  _CourseSelectionSelectedResult? _selectedResult;
  bool _selectedLoading = true;
  String? _selectedError;
  int _selectedGeneration = 0;

  _CourseCatalogSearchResult? _catalogResult;
  bool _catalogLoading = false;
  bool _catalogSearched = false;
  String? _catalogError;
  int _catalogGeneration = 0;

  _CourseSelectionSelectedResult? _wishListResult;
  bool _wishListLoading = false;
  bool _wishListLoaded = false;
  String? _wishListError;
  bool _wishListUnsupported = false;
  int _wishListGeneration = 0;

  @override
  void initState() {
    super.initState();
    unawaited(
      Future<void>.microtask(() async {
        await Future.wait<void>([_loadSelectedCourses(), _loadWishList()]);
      }),
    );
  }

  @override
  void dispose() {
    _selectedGeneration++;
    _catalogGeneration++;
    _wishListGeneration++;
    _catalogQueryController.dispose();
    super.dispose();
  }

  void _handleTabChange(int index) {
    if (index == _activeTabIndex) return;
    setState(() => _activeTabIndex = index);
    if (index == 2 &&
        _isWishListVisible() &&
        !_wishListLoaded &&
        !_wishListLoading) {
      unawaited(_loadWishList());
    }
  }

  String _resolveCourseSelectionStage() {
    final kind = ref.read(currentStudentKindProvider);
    final fallbackStage = ref.read(appSettingsProvider).academicStage;
    return resolveCourseSelectionStage(kind, fallbackStage: fallbackStage);
  }

  bool _isWishListVisible() {
    final kind = ref.read(currentStudentKindProvider);
    if (kind == StudentKind.graduate) return false;
    return ref
        .read(featureAvailabilityProvider('undergraduate_course_wishlist'))
        .available;
  }

  Future<_CourseSelectionGateway?> _resolveGateway() async {
    final injected = widget.gateway;
    if (injected is _CourseSelectionGateway) return injected;
    if (injected != null) return _DynamicCourseSelectionGateway(injected);
    final client = await ref.read(thuKitClientProvider.future);
    return _ThuKitCourseSelectionAdapter(
      client.courseSelection,
      stage: _resolveCourseSelectionStage(),
    );
  }

  Future<_CourseSelectionGateway?> _resolveP3Gateway() async {
    final injectedP3 = widget.p3Gateway;
    if (injectedP3 is _CourseSelectionGateway) return injectedP3;
    if (injectedP3 != null) return _DynamicCourseSelectionGateway(injectedP3);
    final injected = widget.gateway;
    if (injected is _CourseSelectionGateway) return injected;
    if (injected != null) return _DynamicCourseSelectionGateway(injected);
    final client = await ref.read(thuKitClientProvider.future);
    return _ThuKitCourseSelectionAdapter(
      client.courseSelection,
      stage: _resolveCourseSelectionStage(),
    );
  }

  bool _isWishListUnsupported(_CourseSelectionSelectedResult res) {
    final status = res.status.toLowerCase();
    final err = (res.error ?? '').toLowerCase();
    return status.contains('unsupported') ||
        err.contains('不支持') ||
        err.contains('仅支持本科') ||
        err.contains('研究生') ||
        err.contains('unsupported') ||
        err.contains('undergrad');
  }

  Future<void> _loadSelectedCourses() async {
    final generation = ++_selectedGeneration;
    if (mounted) {
      setState(() {
        _selectedLoading = true;
        _selectedError = null;
      });
    }
    try {
      final gateway = await _resolveGateway();
      if (!mounted || generation != _selectedGeneration) return;
      if (gateway == null) {
        setState(() {
          _selectedLoading = false;
          _selectedError = '当前运行时暂不支持选课查询，请登录后重试';
        });
        return;
      }
      final result = await gateway.loadCourseSelectionSelected(
        term: widget.initialTerm,
      );
      if (!mounted || generation != _selectedGeneration) return;
      final err = result.error?.trim();
      setState(() {
        _selectedResult = result;
        _selectedLoading = false;
        _selectedError = (err != null && err.isNotEmpty) ? err : null;
      });
    } on Object catch (error) {
      if (!mounted || generation != _selectedGeneration) return;
      setState(() {
        _selectedLoading = false;
        _selectedError = '加载已选课程失败：${thuKitErrorMessage(error)}';
      });
    }
  }

  Future<void> _searchCatalog({bool switchToCatalogTab = false}) async {
    final query = _catalogQueryController.text.trim();
    if (query.isEmpty) return;
    if (switchToCatalogTab && _activeTabIndex != 1) {
      setState(() => _activeTabIndex = 1);
    }
    final generation = ++_catalogGeneration;
    setState(() {
      _catalogLoading = true;
      _catalogSearched = true;
      _catalogError = null;
    });
    try {
      final gateway = await _resolveGateway();
      if (!mounted || generation != _catalogGeneration) return;
      if (gateway == null) {
        setState(() {
          _catalogLoading = false;
          _catalogError = '当前运行时暂不支持课程目录检索，请登录后重试';
        });
        return;
      }
      final result = await gateway.searchCourseCatalog(
        query: query,
        term: widget.initialTerm,
      );
      if (!mounted || generation != _catalogGeneration) return;
      final err = result.error?.trim();
      setState(() {
        _catalogResult = result;
        _catalogLoading = false;
        _catalogError = (err != null && err.isNotEmpty) ? err : null;
      });
    } on Object catch (error) {
      if (!mounted || generation != _catalogGeneration) return;
      setState(() {
        _catalogLoading = false;
        _catalogError = '检索课程目录失败：${thuKitErrorMessage(error)}';
      });
    }
  }

  Future<void> _loadWishList() async {
    final generation = ++_wishListGeneration;
    if (mounted) {
      setState(() {
        _wishListLoading = true;
        _wishListError = null;
        _wishListUnsupported = false;
      });
    }
    try {
      final gateway = await _resolveP3Gateway();
      if (!mounted || generation != _wishListGeneration) return;
      if (gateway == null) {
        setState(() {
          _wishListLoading = false;
          _wishListLoaded = true;
          _wishListUnsupported = true;
          _wishListError = '当前运行时暂不支持志愿单查询';
        });
        return;
      }
      final result = await gateway.loadCourseSelectionWishList(
        term: widget.initialTerm,
      );
      if (!mounted || generation != _wishListGeneration) return;
      final err = result.error?.trim();
      final unsupported = _isWishListUnsupported(result);
      setState(() {
        _wishListResult = result;
        _wishListLoading = false;
        _wishListLoaded = true;
        _wishListUnsupported = unsupported;
        _wishListError = (err != null && err.isNotEmpty) ? err : null;
      });
    } on Object catch (error) {
      if (!mounted || generation != _wishListGeneration) return;
      setState(() {
        _wishListLoading = false;
        _wishListLoaded = true;
        _wishListError = '加载选课志愿单失败：${thuKitErrorMessage(error)}';
      });
    }
  }

  void _refreshAll() {
    unawaited(_loadSelectedCourses());
    unawaited(_loadWishList());
    if (_catalogSearched && _catalogQueryController.text.trim().isNotEmpty) {
      unawaited(_searchCatalog());
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final selectedCourses =
        _selectedResult?.courses ?? const <_SelectedCourseRecord>[];
    final catalogEntries =
        _catalogResult?.entries ?? const <_CourseCatalogEntry>[];
    final wishCourses =
        _wishListResult?.courses ?? const <_SelectedCourseRecord>[];
    final anyBusy = _selectedLoading || _catalogLoading || _wishListLoading;

    final viewport = MediaQuery.sizeOf(context);
    final dialogWidth = (viewport.width - 48).clamp(320.0, 1140.0);
    final dialogHeight = (viewport.height - 100).clamp(360.0, 760.0);
    return ThudoDialog(
      constraints: BoxConstraints(minWidth: 320, maxWidth: dialogWidth + 40),
      title: Row(
        children: [
          Icon(Icons.school_outlined, color: scheme.primary),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '选课查询与课程目录',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                Text(
                  '只读查看已选课程、课程目录与本科生志愿单；退补选请前往选课系统',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          ThudoIconButton(
            tooltip: '刷新',
            onPressed: anyBusy ? null : _refreshAll,
            icon: const Icon(Icons.refresh),
          ),
          ThudoIconButton(
            tooltip: '关闭',
            onPressed: () => Navigator.of(context).pop(),
            icon: const Icon(Icons.close),
          ),
        ],
      ),
      body: SizedBox(
        width: dialogWidth,
        height: dialogHeight,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Builder(
              builder: (context) {
                final studentKind = ref.watch(currentStudentKindProvider);
                final gradAllowed = ref
                    .watch(
                      featureAvailabilityProvider('graduate_course_selection'),
                    )
                    .available;
                final undergradAllowed = ref
                    .watch(
                      featureAvailabilityProvider(
                        'undergraduate_course_selection',
                      ),
                    )
                    .available;
                final showGradButton = switch (studentKind) {
                  StudentKind.graduate => true,
                  StudentKind.undergraduate => false,
                  StudentKind.unknown => gradAllowed,
                };
                final showUndergradButton = switch (studentKind) {
                  StudentKind.undergraduate => true,
                  StudentKind.graduate => false,
                  StudentKind.unknown => undergradAllowed,
                };
                return ThudoSurface(
                  tone: ThudoSurfaceTone.subtle,
                  leadingAccentColor: scheme.primary,
                  padding: const EdgeInsets.all(10),
                  child: Wrap(
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      if (showGradButton)
                        ThudoButton(
                          key: const ValueKey(
                            'course-selection-grad-webview-btn',
                          ),
                          variant: FButtonVariant.primary,
                          size: FButtonSizeVariant.sm,
                          mainAxisSize: MainAxisSize.min,
                          onPress: () => openAuthenticatedWebView(
                            context,
                            title: '研究生选课系统',
                            url: CampusWebViewRegistry.gradCourseSelectionUrl,
                          ),
                          prefix: const Icon(
                            Icons.open_in_new_rounded,
                            size: 16,
                          ),
                          child: const Text(
                            '前往研究生选课系统',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      if (showUndergradButton)
                        ThudoButton(
                          key: const ValueKey(
                            'course-selection-undergrad-webview-btn',
                          ),
                          variant: showGradButton
                              ? FButtonVariant.outline
                              : FButtonVariant.primary,
                          size: FButtonSizeVariant.sm,
                          mainAxisSize: MainAxisSize.min,
                          onPress: () => openAuthenticatedWebView(
                            context,
                            title: '本科生选课',
                            url:
                                CampusWebViewRegistry.undergradCourseSelectionUrl,
                          ),
                          prefix: const Icon(
                            Icons.open_in_new_rounded,
                            size: 16,
                          ),
                          child: const Text(
                            '本科生选课',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                    ],
                  ),
                );
              },
            ),
            const SizedBox(height: 10),
            Expanded(
              child: Builder(
                builder: (context) {
                  final studentKind = ref.watch(currentStudentKindProvider);
                  final wishListAllowed = ref
                      .watch(
                        featureAvailabilityProvider(
                          'undergraduate_course_wishlist',
                        ),
                      )
                      .available;
                  final showWishList =
                      studentKind != StudentKind.graduate && wishListAllowed;
                  final effectiveTabIndex =
                      (!showWishList && _activeTabIndex == 2)
                      ? 0
                      : _activeTabIndex;

                  return LayoutBuilder(
                    builder: (context, constraints) {
                      if (constraints.maxWidth >= 860) {
                        return Row(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Expanded(
                              flex: 3,
                              child: _buildCatalogTab(
                                context,
                                catalogEntries,
                                padding: const EdgeInsets.fromLTRB(
                                  4,
                                  4,
                                  14,
                                  16,
                                ),
                              ),
                            ),
                            Container(
                              width: 1,
                              margin: const EdgeInsets.symmetric(vertical: 4),
                              color: scheme.outlineVariant.withValues(
                                alpha: 0.45,
                              ),
                            ),
                            Expanded(
                              flex: 2,
                              child: ListView(
                                padding: const EdgeInsets.fromLTRB(
                                  14,
                                  4,
                                  4,
                                  16,
                                ),
                                children: [
                                  ..._buildSelectedSectionWidgets(
                                    context,
                                    selectedCourses,
                                    showQuickSearch: false,
                                  ),
                                  if (showWishList) ...[
                                    const SizedBox(height: 18),
                                    ..._buildWishListSectionWidgets(
                                      context,
                                      wishCourses,
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          ],
                        );
                      }

                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Wrap(
                            crossAxisAlignment: WrapCrossAlignment.center,
                            spacing: 6,
                            runSpacing: 6,
                            children: [
                              ThudoFilterPill(
                                label: '已选课程',
                                selected: effectiveTabIndex == 0,
                                expand: false,
                                onPressed: () => _handleTabChange(0),
                              ),
                              ThudoFilterPill(
                                label: '课程目录',
                                selected: effectiveTabIndex == 1,
                                expand: false,
                                onPressed: () => _handleTabChange(1),
                              ),
                              if (showWishList)
                                ThudoFilterPill(
                                  label: '志愿单',
                                  selected: effectiveTabIndex == 2,
                                  expand: false,
                                  onPressed: () => _handleTabChange(2),
                                ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Expanded(
                            child: switch (effectiveTabIndex) {
                              0 => _buildSelectedTab(context, selectedCourses),
                              1 => _buildCatalogTab(context, catalogEntries),
                              _ => _buildWishListTab(context, wishCourses),
                            },
                          ),
                        ],
                      );
                    },
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCatalogSearchBar({required bool switchToCatalogTab}) {
    return ThudoSurface(
      leadingAccentColor: Theme.of(context).colorScheme.primary,
      padding: const EdgeInsets.all(12),
      child: Row(
        children: [
          Expanded(
            child: ThudoTextField(
              controller: _catalogQueryController,
              textInputAction: TextInputAction.search,
              hint: '输入课程名、课程号或教师关键词…',
              onSubmitted: (_) => unawaited(
                _searchCatalog(switchToCatalogTab: switchToCatalogTab),
              ),
            ),
          ),
          const SizedBox(width: 8),
          _foruiButton(
            context,
            variant: FButtonVariant.primary,
            size: FButtonSizeVariant.sm,
            onPress: _catalogLoading
                ? null
                : () => unawaited(
                    _searchCatalog(switchToCatalogTab: switchToCatalogTab),
                  ),
            child: const Text('检索'),
          ),
        ],
      ),
    );
  }

  List<Widget> _buildSelectedSectionWidgets(
    BuildContext context,
    List<_SelectedCourseRecord> selectedCourses, {
    required bool showQuickSearch,
  }) {
    return [
      _ExtraSectionSummary(
        icon: Icons.fact_check_outlined,
        title: '已选课程',
        trailing: _selectedResult == null
            ? null
            : [
                if (_selectedResult!.term.isNotEmpty) _selectedResult!.term,
                '${selectedCourses.length} 门',
              ].join(' · '),
      ),
      const SizedBox(height: 8),
      if (_selectedLoading && _selectedResult == null)
        const _ExtraCompactStatus(loading: true, text: '正在加载已选课程…')
      else if (_selectedError != null && selectedCourses.isEmpty)
        _ExtraCompactError(
          text: _selectedError!,
          onRetry: () => unawaited(_loadSelectedCourses()),
        )
      else if (selectedCourses.isEmpty)
        _CourseSelectionEmptyCard(
          key: const Key('course_selection_selected_empty'),
          icon: Icons.event_busy_outlined,
          title: '当前学期暂无已选课程',
          subtitle: '可能当前处于非选课时间、尚未开始选课，或所选学期暂未同步课表。可刷新重试或前往选课系统核实。',
          actionLabel: '重新加载',
          onAction: () => unawaited(_loadSelectedCourses()),
        )
      else
        ThudoCardGrid(
          minCardWidth: 320,
          maxColumns: 3,
          gap: 10,
          equalHeights: true,
          perRowHeights: true,
          children: [
            for (var i = 0; i < selectedCourses.length; i++)
              _buildSelectedCourseCard(context, selectedCourses[i]),
          ],
        ),
      if (showQuickSearch) ...[
        const SizedBox(height: 18),
        const _ExtraSectionSummary(
          icon: Icons.search_rounded,
          title: '快捷目录检索',
        ),
        const SizedBox(height: 8),
        _buildCatalogSearchBar(switchToCatalogTab: true),
      ],
    ];
  }

  Widget _buildSelectedTab(
    BuildContext context,
    List<_SelectedCourseRecord> selectedCourses,
  ) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(4, 6, 4, 16),
      children: _buildSelectedSectionWidgets(
        context,
        selectedCourses,
        showQuickSearch: true,
      ),
    );
  }

  Widget _buildCatalogTab(
    BuildContext context,
    List<_CourseCatalogEntry> catalogEntries, {
    EdgeInsetsGeometry padding = const EdgeInsets.fromLTRB(4, 6, 4, 16),
  }) {
    return ListView(
      padding: padding,
      children: [
        _ExtraSectionSummary(
          icon: Icons.search_rounded,
          title: '课程目录检索',
          trailing: _catalogSearched && _catalogResult != null
              ? '${catalogEntries.length} 门'
              : null,
        ),
        const SizedBox(height: 8),
        _buildCatalogSearchBar(switchToCatalogTab: false),
        const SizedBox(height: 6),
        ThudoFixedProgressSlot(
          active: _catalogLoading && _catalogResult != null,
          borderRadius: BorderRadius.circular(999),
        ),
        const SizedBox(height: 4),
        if (_catalogLoading && _catalogResult == null)
          const _ExtraCompactStatus(loading: true, text: '正在检索课程目录…')
        else if (_catalogError != null && catalogEntries.isEmpty)
          _ExtraCompactError(
            text: _catalogError!,
            onRetry: () => unawaited(_searchCatalog()),
          )
        else if (!_catalogSearched)
          const _CourseSelectionEmptyCard(
            key: Key('course_selection_catalog_idle'),
            icon: Icons.manage_search_rounded,
            title: '检索全校开课目录',
            subtitle: '在上方输入课程名、课程号或教师姓名进行检索。非选课时间部分学期开课目录可能暂未开放。',
          )
        else if (catalogEntries.isEmpty)
          _CourseSelectionEmptyCard(
            key: const Key('course_selection_catalog_empty'),
            icon: Icons.search_off_rounded,
            title: '未找到匹配的课程目录条目',
            subtitle: '当前未检索到匹配课程，可能是关键词无结果或当前处于非选课时间，建议更换关键词或稍后重试。',
            actionLabel: '重新检索',
            onAction: () => unawaited(_searchCatalog()),
          )
        else
          ThudoCardGrid(
            minCardWidth: 320,
            maxColumns: 3,
            gap: 10,
            equalHeights: true,
            perRowHeights: true,
            children: [
              for (var i = 0; i < catalogEntries.length; i++)
                _buildCatalogEntryCard(context, catalogEntries[i]),
            ],
          ),
      ],
    );
  }

  List<Widget> _buildWishListSectionWidgets(
    BuildContext context,
    List<_SelectedCourseRecord> wishCourses,
  ) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return [
      _ExtraSectionSummary(
        icon: Icons.playlist_add_check_rounded,
        title: '本科生选课志愿单',
        trailing: _wishListResult == null || _wishListUnsupported
            ? null
            : [
                if (_wishListResult!.term.isNotEmpty) _wishListResult!.term,
                '${wishCourses.length} 门',
              ].join(' · '),
      ),
      const SizedBox(height: 8),
      if (_wishListLoading && _wishListResult == null)
        const _ExtraCompactStatus(loading: true, text: '正在加载选课志愿单…')
      else if (_wishListUnsupported)
        ThudoSurface(
          tone: ThudoSurfaceTone.subtle,
          leadingAccentColor: ThudoThemeExtension.of(context).info,
          padding: const EdgeInsets.all(14),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                Icons.info_outline_rounded,
                size: 18,
                color: ThudoThemeExtension.of(context).info,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '志愿单仅支持本科生选课系统',
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      _wishListError ??
                          '当前账号（如研究生选课系统）不支持志愿单接口，请点击上方「前往选课系统退补选」在网页端查看。',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        )
      else if (_wishListError != null && wishCourses.isEmpty)
        _ExtraCompactError(
          text: _wishListError!,
          onRetry: () => unawaited(_loadWishList()),
        )
      else if (wishCourses.isEmpty)
        const _CourseSelectionEmptyCard(
          key: Key('course_selection_wishlist_empty'),
          icon: Icons.playlist_remove_rounded,
          title: '当前学期志愿单为空',
          subtitle: '本科生在选课开放期间填报的志愿课程会显示在此处；非选课时间通常为空。',
        )
      else
        ThudoCardGrid(
          minCardWidth: 320,
          maxColumns: 3,
          gap: 10,
          equalHeights: true,
          perRowHeights: true,
          children: [
            for (var i = 0; i < wishCourses.length; i++)
              _buildSelectedCourseCard(context, wishCourses[i]),
          ],
        ),
    ];
  }

  Widget _buildWishListTab(
    BuildContext context,
    List<_SelectedCourseRecord> wishCourses,
  ) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(4, 6, 4, 16),
      children: _buildWishListSectionWidgets(context, wishCourses),
    );
  }

  Widget _buildSelectedCourseCard(
    BuildContext context,
    _SelectedCourseRecord course,
  ) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final code = course.courseSequence.isNotEmpty
        ? '${course.courseCode}-${course.courseSequence}'
        : course.courseCode;
    final statusTrimmed = course.status.trim();
    final priorityTrimmed = course.priorityTier?.trim() ?? '';
    final (accentColor, statusTone) = _resolveCourseStatusVisual(
      context,
      statusTrimmed,
      hasPriority: priorityTrimmed.isNotEmpty,
    );
    final meta = [
      if (code.isNotEmpty) code,
      if (course.credits != null) '${course.credits} 学分',
      if (course.instructor != null && course.instructor!.trim().isNotEmpty)
        course.instructor!.trim(),
      if (course.scheduleText != null && course.scheduleText!.trim().isNotEmpty)
        course.scheduleText!.trim(),
      if (course.location != null && course.location!.trim().isNotEmpty)
        course.location!.trim(),
      if (course.remark != null && course.remark!.trim().isNotEmpty)
        course.remark!.trim(),
    ];

    return ThudoSurface(
      leadingAccentColor: accentColor,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  course.courseName,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              if (priorityTrimmed.isNotEmpty) ...[
                const SizedBox(width: 8),
                ThudoStatusPill(
                  label: priorityTrimmed,
                  tone: ThudoStatusTone.info,
                  compact: true,
                ),
              ],
              if (statusTrimmed.isNotEmpty) ...[
                const SizedBox(width: 8),
                ThudoStatusPill(
                  label: statusTrimmed,
                  tone: statusTone,
                  compact: true,
                ),
              ],
            ],
          ),
          if (meta.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              meta.join(' · '),
              style: theme.textTheme.bodySmall?.copyWith(
                color: scheme.onSurfaceVariant,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ],
        ],
      ),
    );
  }

  (Color, ThudoStatusTone) _resolveCourseStatusVisual(
    BuildContext context,
    String status, {
    required bool hasPriority,
  }) {
    final scheme = Theme.of(context).colorScheme;
    final tokens = ThudoThemeExtension.of(context);
    final lower = status.toLowerCase();
    if (status.contains('待抽签') ||
        status.contains('候选') ||
        status.contains('等待') ||
        lower.contains('pending')) {
      return (tokens.warning, ThudoStatusTone.warning);
    }
    if (status.contains('退') ||
        status.contains('未中') ||
        status.contains('失败') ||
        lower.contains('drop') ||
        lower.contains('fail')) {
      return (tokens.danger, ThudoStatusTone.danger);
    }
    if (status.contains('已选') ||
        status.contains('已中') ||
        lower.contains('selected')) {
      return (tokens.success, ThudoStatusTone.success);
    }
    if (hasPriority) {
      return (tokens.info, ThudoStatusTone.info);
    }
    return (scheme.primary, ThudoStatusTone.primary);
  }

  Widget _buildCatalogEntryCard(
    BuildContext context,
    _CourseCatalogEntry entry,
  ) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final code = entry.courseSequence.isNotEmpty
        ? '${entry.courseCode}-${entry.courseSequence}'
        : entry.courseCode;
    final seatInfo = (entry.remainingSeats != null && entry.capacity != null)
        ? '余量 ${entry.remainingSeats}/${entry.capacity}'
        : (entry.capacity != null ? '容量 ${entry.capacity}' : null);
    final meta = [
      if (code.isNotEmpty) code,
      if (entry.credits != null) '${entry.credits} 学分',
      if (entry.instructor != null && entry.instructor!.trim().isNotEmpty)
        entry.instructor!.trim(),
      if (entry.department != null && entry.department!.trim().isNotEmpty)
        entry.department!.trim(),
      if (entry.scheduleText != null && entry.scheduleText!.trim().isNotEmpty)
        entry.scheduleText!.trim(),
    ];

    final remainingSeats = entry.remainingSeats;
    final capacity = entry.capacity;
    final hasRatio =
        remainingSeats != null && capacity != null && capacity > 0;
    final remainingRatio = hasRatio
        ? (remainingSeats / capacity).clamp(0.0, 1.0)
        : 0.0;
    final tokens = ThudoThemeExtension.of(context);
    final (barColor, seatTone) = !hasRatio
        ? (scheme.primary, ThudoStatusTone.primary)
        : remainingSeats == 0
        ? (tokens.danger, ThudoStatusTone.danger)
        : remainingRatio <= 0.2
        ? (tokens.warning, ThudoStatusTone.warning)
        : (tokens.success, ThudoStatusTone.success);

    return ThudoSurface(
      leadingAccentColor: barColor,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  entry.courseName,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              if (seatInfo != null) ...[
                const SizedBox(width: 8),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    ThudoStatusPill(
                      label: seatInfo,
                      tone: seatTone,
                      compact: true,
                    ),
                    if (hasRatio) ...[
                      const SizedBox(height: 4),
                      SizedBox(
                        width: 72,
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(999),
                          child: LinearProgressIndicator(
                            value: remainingRatio,
                            minHeight: 5,
                            backgroundColor: scheme.surfaceContainerHighest,
                            valueColor: AlwaysStoppedAnimation<Color>(barColor),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ],
            ],
          ),
          if (meta.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              meta.join(' · '),
              style: theme.textTheme.bodySmall?.copyWith(
                color: scheme.onSurfaceVariant,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Opens the centered multi-tab Tsinghua Waterwood Discover Library account &
/// catalog dialog (Current Loans, Loan History, Holds, Fines, Catalog Search).
Future<void> showDiscoverLibraryAccountDialog(
  BuildContext context, {
  Object? safeGateway,
  Object? p3Gateway,
}) {
  return showThudoDialog<void>(
    context: context,
    builder: (_) => DiscoverLibraryAccountDialog(
      safeGateway: safeGateway,
      p3Gateway: p3Gateway,
    ),
  );
}

class DiscoverLibraryAccountDialog extends ConsumerStatefulWidget {
  const DiscoverLibraryAccountDialog({
    super.key,
    this.safeGateway,
    this.p3Gateway,
  });

  final Object? safeGateway;
  final Object? p3Gateway;

  @override
  ConsumerState<DiscoverLibraryAccountDialog> createState() =>
      _DiscoverLibraryAccountDialogState();
}

class _DiscoverLibraryAccountDialogState
    extends ConsumerState<DiscoverLibraryAccountDialog> {
  bool _historyExpanded = true;

  _DiscoverAccountCountersResult? _counters;
  String? _countersError;

  _DiscoverLibLoansResult? _loansResult;
  bool _loansLoading = true;
  String? _loansError;
  final Set<String> _renewingLoanIds = <String>{};
  bool _renewingAllLoans = false;

  _DiscoverLibLoansResult? _historyResult;
  bool _historyLoading = true;
  String? _historyError;

  _DiscoverHoldsResult? _holdsResult;
  bool _holdsLoading = true;
  String? _holdsError;
  final Set<String> _cancellingHoldIds = <String>{};

  _DiscoverFinesResult? _finesResult;
  bool _finesLoading = true;
  String? _finesError;

  @override
  void initState() {
    super.initState();
    unawaited(
      Future<void>.microtask(() async {
        await Future.wait<void>([
          _loadCounters(),
          _loadLoans(),
          _loadHolds(),
          _loadFines(),
          _loadHistory(),
        ]);
      }),
    );
  }

  Future<_DiscoverLibGateway?> _resolveSafeGateway() async {
    final injected = widget.safeGateway;
    if (injected is _DiscoverLibGateway) return injected;
    if (injected != null) return _DynamicDiscoverLibGateway(injected);
    final client = await ref.read(thuKitClientProvider.future);
    return _ThuKitDiscoverLibAdapter(client.discoverLib);
  }

  Future<_DiscoverLibGateway?> _resolveP3Gateway() async {
    final injectedP3 = widget.p3Gateway;
    if (injectedP3 is _DiscoverLibGateway) return injectedP3;
    if (injectedP3 != null) return _DynamicDiscoverLibGateway(injectedP3);
    final injected = widget.safeGateway;
    if (injected is _DiscoverLibGateway) return injected;
    if (injected != null) return _DynamicDiscoverLibGateway(injected);
    final client = await ref.read(thuKitClientProvider.future);
    return _ThuKitDiscoverLibAdapter(client.discoverLib);
  }

  Future<void> _loadCounters() async {
    try {
      final p3 = await _resolveP3Gateway();
      if (!mounted || p3 == null) return;
      final res = await p3.loadDiscoverAccountCounters();
      if (!mounted) return;
      setState(() {
        _counters = res;
        _countersError = null;
      });
    } on Object catch (error) {
      if (!mounted) return;
      setState(() {
        _countersError = thuKitErrorMessage(error);
      });
    }
  }

  Future<void> _loadLoans() async {
    if (mounted) {
      setState(() {
        _loansLoading = true;
        _loansError = null;
      });
    }
    try {
      final gw = await _resolveSafeGateway();
      if (!mounted) return;
      if (gw == null) {
        setState(() {
          _loansLoading = false;
          _loansError = '当前运行时暂不支持读取当前借阅';
        });
        return;
      }
      final res = await gw.loadDiscoverLibMyLoans();
      if (!mounted) return;
      final err = res.error?.trim();
      setState(() {
        _loansResult = res;
        _loansLoading = false;
        _loansError = (err != null && err.isNotEmpty) ? err : null;
      });
    } on Object catch (e) {
      if (!mounted) return;
      setState(() {
        _loansLoading = false;
        _loansError = '加载当前借阅失败：${thuKitErrorMessage(e)}';
      });
    }
  }

  Future<void> _renewLoans(
    List<String> loanIds, {
    bool isBatch = false,
  }) async {
    if (loanIds.isEmpty) return;
    if (isBatch && _renewingAllLoans) return;
    setState(() {
      if (isBatch) {
        _renewingAllLoans = true;
      } else {
        _renewingLoanIds.addAll(loanIds);
      }
    });
    try {
      final gw = await _resolveSafeGateway();
      if (!mounted) return;
      if (gw == null) {
        showThudoToast(context, '当前运行时暂不支持续借', isError: true);
        return;
      }
      final res = await gw.renewDiscoverLibLoans(loanIds: loanIds);
      if (!mounted) return;
      final err = res.error?.trim();
      final msg = (err != null && err.isNotEmpty)
          ? '续借失败：$err'
          : res.failedCount == BigInt.zero && res.renewedCount > BigInt.zero
          ? '续借成功（共 ${res.renewedCount} 本）'
          : '续借完成：成功 ${res.renewedCount} 本，失败 ${res.failedCount} 本';
      showThudoToast(context, msg, isError: err != null && err.isNotEmpty);
      await Future.wait<void>([_loadLoans(), _loadCounters()]);
    } on Object catch (e) {
      if (!mounted) return;
      showThudoToast(context, '续借失败：${thuKitErrorMessage(e)}', isError: true);
    } finally {
      if (mounted) {
        setState(() {
          if (isBatch) {
            _renewingAllLoans = false;
          } else {
            _renewingLoanIds.removeAll(loanIds);
          }
        });
      }
    }
  }

  Future<void> _loadHistory() async {
    if (mounted) {
      setState(() {
        _historyLoading = true;
        _historyError = null;
      });
    }
    try {
      final p3 = await _resolveP3Gateway();
      if (!mounted) return;
      if (p3 == null) {
        setState(() {
          _historyLoading = false;
          _historyError = '当前运行时暂不支持借阅历史查询';
        });
        return;
      }
      final res = await p3.loadDiscoverLoanHistory(offset: 0, bulk: 20);
      if (!mounted) return;
      final err = res.error?.trim();
      setState(() {
        _historyResult = res;
        _historyLoading = false;
        _historyError = (err != null && err.isNotEmpty) ? err : null;
      });
    } on Object catch (e) {
      if (!mounted) return;
      setState(() {
        _historyLoading = false;
        _historyError = '加载借阅历史失败：${thuKitErrorMessage(e)}';
      });
    }
  }

  Future<void> _loadHolds() async {
    if (mounted) {
      setState(() {
        _holdsLoading = true;
        _holdsError = null;
      });
    }
    try {
      final p3 = await _resolveP3Gateway();
      if (!mounted) return;
      if (p3 == null) {
        setState(() {
          _holdsLoading = false;
          _holdsError = '当前运行时暂不支持预约书查询';
        });
        return;
      }
      final res = await p3.loadDiscoverHolds();
      if (!mounted) return;
      final err = res.error?.trim();
      setState(() {
        _holdsResult = res;
        _holdsLoading = false;
        _holdsError = (err != null && err.isNotEmpty) ? err : null;
      });
    } on Object catch (e) {
      if (!mounted) return;
      setState(() {
        _holdsLoading = false;
        _holdsError = '加载预约书失败：${thuKitErrorMessage(e)}';
      });
    }
  }

  Future<void> _confirmAndCancelHold(_DiscoverHoldRecord hold) async {
    if (_cancellingHoldIds.contains(hold.requestId)) return;
    final confirmed = await showThudoDialog<bool>(
      context: context,
      builder: (dialogContext) => ThudoDialog(
        title: const Text('确认取消预约'),
        body: Text('确定要取消《${hold.title}》的图书预约吗？'),
        actions: [
          _foruiButton(
          context,
            variant: FButtonVariant.ghost,
            size: FButtonSizeVariant.sm,
            onPress: () => Navigator.of(dialogContext).pop(false),
            child: const Text('返回'),
          ),
          _foruiButton(
          context,
            variant: FButtonVariant.destructive,
            size: FButtonSizeVariant.sm,
            onPress: () => Navigator.of(dialogContext).pop(true),
            child: const Text('确认取消'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() => _cancellingHoldIds.add(hold.requestId));
    try {
      final p3 = await _resolveP3Gateway();
      if (!mounted) return;
      if (p3 == null) {
        showThudoToast(context, '当前运行时暂不支持取消预约', isError: true);
        return;
      }
      final res = await p3.cancelDiscoverHold(requestId: hold.requestId);
      if (!mounted) return;
      final err = res.error?.trim();
      if (res.cancelled && (err == null || err.isEmpty)) {
        showThudoToast(context, '已取消《${hold.title}》的预约');
        await Future.wait<void>([_loadHolds(), _loadCounters()]);
      } else {
        showThudoToast(context, '取消预约失败：${err ?? '请稍后重试'}', isError: true);
      }
    } on Object catch (e) {
      if (!mounted) return;
      showThudoToast(
        context,
        '取消预约失败：${thuKitErrorMessage(e)}',
        isError: true,
      );
    } finally {
      if (mounted) {
        setState(() => _cancellingHoldIds.remove(hold.requestId));
      }
    }
  }

  Future<void> _loadFines() async {
    if (mounted) {
      setState(() {
        _finesLoading = true;
        _finesError = null;
      });
    }
    try {
      final p3 = await _resolveP3Gateway();
      if (!mounted) return;
      if (p3 == null) {
        setState(() {
          _finesLoading = false;
          _finesError = '当前运行时暂不支持欠费记录查询';
        });
        return;
      }
      final res = await p3.loadDiscoverFines();
      if (!mounted) return;
      final err = res.error?.trim();
      setState(() {
        _finesResult = res;
        _finesLoading = false;
        _finesError = (err != null && err.isNotEmpty) ? err : null;
      });
    } on Object catch (e) {
      if (!mounted) return;
      setState(() {
        _finesLoading = false;
        _finesError = '加载欠费记录失败：${thuKitErrorMessage(e)}';
      });
    }
  }

  void _refreshAll() {
    unawaited(_loadCounters());
    unawaited(_loadLoans());
    unawaited(_loadHolds());
    unawaited(_loadFines());
    unawaited(_loadHistory());
  }

  double _computeUnpaidFinesTotal(
    List<_DiscoverFineRecord> fines,
  ) {
    var total = 0.0;
    for (final fine in fines) {
      final statusTrimmed = (fine.fineStatus ?? '').trim();
      final isSettled =
          statusTrimmed.contains('已缴') || statusTrimmed.contains('已结');
      if (isSettled) continue;
      final match = RegExp(r'-?\d+(?:\.\d+)?').firstMatch(
        fine.amount.replaceAll(',', ''),
      );
      if (match != null) {
        final parsed = double.tryParse(match.group(0)!);
        if (parsed != null && parsed > 0) {
          total += parsed;
        }
      }
    }
    return total;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final tokens = ThudoThemeExtension.of(context);
    final counters = _counters;
    final loans =
        _loansResult?.loans ?? const <_DiscoverLibLoanRecord>[];
    final holds =
        _holdsResult?.holds ?? const <_DiscoverHoldRecord>[];
    final fines =
        _finesResult?.fines ?? const <_DiscoverFineRecord>[];
    final history =
        _historyResult?.loans ?? const <_DiscoverLibLoanRecord>[];

    final loansCount = _loansResult != null
        ? loans.length
        : (counters?.loans.toInt() ?? 0);
    final holdsCount = _holdsResult != null
        ? holds.length
        : (counters?.requests.toInt() ?? 0);
    final finesTotal = _computeUnpaidFinesTotal(fines);
    final hasUnpaidFines =
        finesTotal > 0 ||
        fines.any((fine) {
          final status = (fine.fineStatus ?? '').trim();
          return !status.contains('已缴') && !status.contains('已结');
        }) ||
        (_finesResult == null &&
            counters != null &&
            counters.fines > BigInt.zero);

    final hasHoldsSection = holds.isNotEmpty || _holdsError != null;
    final hasFinesSection = fines.isNotEmpty || _finesError != null;
    final hasSideSections = hasHoldsSection || hasFinesSection;

    final viewport = MediaQuery.sizeOf(context);
    final dialogWidth = (viewport.width - 48).clamp(320.0, 1080.0);
    final dialogHeight = (viewport.height - 100).clamp(360.0, 760.0);
    final anyBusy =
        _loansLoading || _holdsLoading || _finesLoading || _historyLoading;

    return ThudoDialog(
      constraints: BoxConstraints(minWidth: 320, maxWidth: dialogWidth + 40),
      title: Row(
        children: [
          Icon(Icons.local_library_outlined, color: scheme.primary),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              '我的图书馆',
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          _foruiButton(
            context,
            variant: FButtonVariant.ghost,
            size: FButtonSizeVariant.sm,
            onPress: () {
              Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => const PublicCampusServicePage(
                    kind: PublicCampusServiceKind.discover,
                  ),
                ),
              );
            },
            prefix: const Icon(Icons.search_rounded, size: 15),
            child: const Text('馆藏检索'),
          ),
          ThudoIconButton(
            tooltip: '刷新',
            onPressed: anyBusy ? null : _refreshAll,
            icon: const Icon(Icons.refresh),
          ),
          ThudoIconButton(
            tooltip: '关闭',
            onPressed: () => Navigator.of(context).pop(),
            icon: const Icon(Icons.close),
          ),
        ],
      ),
      body: SizedBox(
        width: dialogWidth,
        height: dialogHeight,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _buildSummaryStrip(
              context,
              loansCount: loansCount,
              holdsCount: holdsCount,
              finesTotal: finesTotal,
              hasUnpaidFines: hasUnpaidFines,
              tokens: tokens,
            ),
            if (_counters == null && _countersError != null) ...[
              const SizedBox(height: 6),
              Text(
                '借阅统计摘要暂不可用：$_countersError',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: scheme.error,
                ),
              ),
            ],
            const SizedBox(height: 12),
            Expanded(
              child: LayoutBuilder(
                builder: (context, constraints) {
                  if (constraints.maxWidth >= 820 && hasSideSections) {
                    return Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Expanded(
                          flex: 3,
                          child: ListView(
                            padding: const EdgeInsets.fromLTRB(4, 2, 14, 16),
                            children: [
                              ..._buildCurrentLoansSection(context, loans),
                              const SizedBox(height: 18),
                              ..._buildHistorySection(context, history),
                            ],
                          ),
                        ),
                        Container(
                          width: 1,
                          margin: const EdgeInsets.symmetric(vertical: 4),
                          color: scheme.outlineVariant.withValues(alpha: 0.45),
                        ),
                        Expanded(
                          flex: 2,
                          child: ListView(
                            padding: const EdgeInsets.fromLTRB(14, 2, 4, 16),
                            children: [
                              if (hasFinesSection) ...[
                                ..._buildFinesSection(context, fines),
                                if (hasHoldsSection) const SizedBox(height: 18),
                              ],
                              if (hasHoldsSection)
                                ..._buildHoldsSection(context, holds),
                            ],
                          ),
                        ),
                      ],
                    );
                  }

                  return ListView(
                    padding: const EdgeInsets.fromLTRB(4, 2, 4, 16),
                    children: [
                      ..._buildCurrentLoansSection(context, loans),
                      if (hasFinesSection) ...[
                        const SizedBox(height: 18),
                        ..._buildFinesSection(context, fines),
                      ],
                      if (hasHoldsSection) ...[
                        const SizedBox(height: 18),
                        ..._buildHoldsSection(context, holds),
                      ],
                      const SizedBox(height: 18),
                      ..._buildHistorySection(context, history),
                    ],
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSummaryStrip(
    BuildContext context, {
    required int loansCount,
    required int holdsCount,
    required double finesTotal,
    required bool hasUnpaidFines,
    required ThudoThemeExtension tokens,
  }) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final finesAccent = hasUnpaidFines
        ? tokens.danger
        : scheme.onSurfaceVariant;
    final finesText = finesTotal > 0
        ? '¥${finesTotal.toStringAsFixed(2)}'
        : (hasUnpaidFines && _counters != null
              ? '${_counters!.fines} 条待缴'
              : '¥0.00');

    Widget metricCard({
      required IconData icon,
      required String label,
      required String value,
      required Color accentColor,
      bool highlightDanger = false,
    }) {
      return ThudoSurface(
        tone: ThudoSurfaceTone.subtle,
        leadingAccentColor: accentColor,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        child: Row(
          children: [
            Icon(icon, size: 17, color: accentColor),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: highlightDanger
                          ? tokens.danger
                          : scheme.onSurfaceVariant,
                      fontWeight: highlightDanger
                          ? FontWeight.w600
                          : FontWeight.w500,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    value,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleSmall?.copyWith(
                      color: highlightDanger ? tokens.danger : null,
                      fontWeight: FontWeight.w700,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    }

    return ThudoEqualRow(
      spacing: 10,
      runSpacing: 8,
      minItemWidth: 120,
      maxColumns: 3,
      children: [
        metricCard(
          icon: Icons.menu_book_outlined,
          label: '当前借阅',
          value: '$loansCount 本',
          accentColor: scheme.primary,
        ),
        metricCard(
          icon: Icons.bookmark_added_outlined,
          label: '我的预约',
          value: '$holdsCount 本',
          accentColor: holdsCount > 0 ? tokens.info : scheme.onSurfaceVariant,
        ),
        metricCard(
          icon: hasUnpaidFines
              ? Icons.warning_amber_rounded
              : Icons.receipt_long_outlined,
          label: '欠费',
          value: finesText,
          accentColor: finesAccent,
          highlightDanger: hasUnpaidFines,
        ),
      ],
    );
  }

  List<Widget> _buildCurrentLoansSection(
    BuildContext context,
    List<_DiscoverLibLoanRecord> loans,
  ) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final tokens = ThudoThemeExtension.of(context);
    final renewableIds = [
      for (final loan in loans)
        if (loan.renewable) loan.loanId,
    ];
    final canRenewAll =
        renewableIds.isNotEmpty &&
        !_renewingAllLoans &&
        _renewingLoanIds.isEmpty &&
        !_loansLoading;

    return [
      Row(
        children: [
          Icon(Icons.menu_book_outlined, size: 16, color: scheme.primary),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              '当前借阅（${loans.length} 本）',
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w700,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
          _foruiButton(
            context,
            variant: FButtonVariant.secondary,
            size: FButtonSizeVariant.sm,
            onPress: canRenewAll
                ? () => unawaited(_renewLoans(renewableIds, isBatch: true))
                : null,
            prefix: _renewingAllLoans
                ? const ThudoActivityIndicator(size: 14, label: '正在续借')
                : const Icon(Icons.autorenew_rounded, size: 16),
            child: const Text('一键全部续借'),
          ),
        ],
      ),
      const SizedBox(height: 10),
      if (_loansLoading && _loansResult == null)
        const _ExtraCompactStatus(loading: true, text: '正在加载当前借阅…')
      else if (_loansError != null && loans.isEmpty)
        _ExtraCompactError(
          text: _loansError!,
          onRetry: () => unawaited(_loadLoans()),
        )
      else if (loans.isEmpty)
        const _ExtraCompactStatus(text: '当前没有在借图书')
      else
        ThudoCardGrid(
          minCardWidth: 320,
          maxColumns: 3,
          gap: 10,
          equalHeights: true,
          perRowHeights: true,
          children: [
            for (var i = 0; i < loans.length; i++)
              Builder(
                builder: (context) {
                  final loan = loans[i];
              final dueUrgency = _loanDueUrgency(context, loan.dueDate);
              final statusText = loan.renewed == true
                  ? '已续借'
                  : (loan.loanStatus?.trim().isNotEmpty == true)
                  ? loan.loanStatus!.trim()
                  : (loan.renewable ? '可续借' : '不可续借');
              final statusTone = loan.renewed == true
                  ? ThudoStatusTone.success
                  : loan.renewable
                  ? ThudoStatusTone.primary
                  : ThudoStatusTone.neutral;
              final accentColor =
                  dueUrgency?.$2 ??
                  (loan.renewed == true ? tokens.success : scheme.primary);
              final parsedDue = _tryParseTearOffDate(loan.dueDate);
              return ThudoSurface(
                leadingAccentColor: accentColor,
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 10,
                ),
                child: Row(
                  children: [
                    if (parsedDue != null) ...[
                      ThudoTearOffDateBadge(
                        topLabel: parsedDue.$1,
                        dayText: parsedDue.$2,
                        accentColor: accentColor,
                        width: 44,
                        compact: true,
                      ),
                      const SizedBox(width: 10),
                    ],
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Wrap(
                            spacing: 6,
                            runSpacing: 4,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              Text(
                                loan.title,
                                style: theme.textTheme.titleSmall?.copyWith(
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              if (dueUrgency != null)
                                ThudoStatusPill(
                                  icon: Icons.schedule_rounded,
                                  label: dueUrgency.$1,
                                  tone: dueUrgency.$3,
                                  compact: true,
                                ),
                              ThudoStatusPill(
                                label: statusText,
                                tone: statusTone,
                                compact: true,
                              ),
                            ],
                          ),
                          const SizedBox(height: 4),
                          Text(
                            [
                              if ((loan.dueDate ?? '').trim().isNotEmpty)
                                '应还：${loan.dueDate!.trim()}',
                              if ((loan.location ?? '').trim().isNotEmpty)
                                loan.location!.trim(),
                              if ((loan.callNumber ?? '').trim().isNotEmpty)
                                loan.callNumber!.trim(),
                            ].join(' · '),
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: dueUrgency != null
                                  ? dueUrgency.$2
                                  : scheme.onSurfaceVariant,
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    _foruiButton(
                      context,
                      variant: FButtonVariant.outline,
                      size: FButtonSizeVariant.sm,
                      onPress:
                          (!loan.renewable ||
                              _renewingAllLoans ||
                              _renewingLoanIds.contains(loan.loanId))
                          ? null
                          : () => unawaited(_renewLoans([loan.loanId])),
                      child: const Text('续借'),
                    ),
                  ],
                ),
              );
            },
          ),
          ],
        ),
    ];
  }

  List<Widget> _buildHistorySection(
    BuildContext context,
    List<_DiscoverLibLoanRecord> items,
  ) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final tokens = ThudoThemeExtension.of(context);
    return [
      Row(
        children: [
          Icon(Icons.history_rounded, size: 16, color: tokens.info),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              '借阅历史${_historyResult != null ? '（${items.length} 条）' : ''}',
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w700,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
          _foruiButton(
            context,
            variant: FButtonVariant.ghost,
            size: FButtonSizeVariant.sm,
            onPress: () =>
                setState(() => _historyExpanded = !_historyExpanded),
            prefix: ThudoExpandChevron(expanded: _historyExpanded, size: 16),
            child: Text(_historyExpanded ? '收起' : '展开'),
          ),
        ],
      ),
      ThudoCollapsibleSection(
        expanded: _historyExpanded,
        child: Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (_historyLoading && _historyResult == null)
                const ThudoListSkeleton(itemCount: 3, dense: true)
              else if (_historyError != null && items.isEmpty)
                _ExtraCompactError(
                  text: _historyError!,
                  onRetry: () => unawaited(_loadHistory()),
                )
              else if (items.isEmpty)
                const _ExtraCompactStatus(text: '暂无历史借阅记录')
              else
                ThudoCardGrid(
                  minCardWidth: 320,
                  maxColumns: 3,
                  gap: 10,
                  equalHeights: true,
                  perRowHeights: true,
                  children: [
                    for (var i = 0; i < items.length; i++)
                      Builder(
                        builder: (context) {
                          final item = items[i];
                final parsedDate =
                    _tryParseTearOffDate(item.returnTime) ??
                    _tryParseTearOffDate(item.loanDate);
                final statusLabel =
                    (item.loanStatus ?? '').trim().isNotEmpty
                    ? item.loanStatus!.trim()
                    : '已归还';
                return ThudoSurface(
                  leadingAccentColor: tokens.info,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 10,
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      if (parsedDate != null) ...[
                        ThudoTearOffDateBadge(
                          topLabel: parsedDate.$1,
                          dayText: parsedDate.$2,
                          accentColor: tokens.info,
                          width: 44,
                          compact: true,
                        ),
                        const SizedBox(width: 10),
                      ],
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    item.title,
                                    style: theme.textTheme.titleSmall?.copyWith(
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                ThudoStatusPill(
                                  label: statusLabel,
                                  tone: ThudoStatusTone.neutral,
                                  compact: true,
                                ),
                              ],
                            ),
                            const SizedBox(height: 3),
                            Text(
                              [
                                if ((item.author ?? '').trim().isNotEmpty)
                                  item.author!.trim(),
                                if ((item.loanDate ?? '').trim().isNotEmpty)
                                  '借阅：${item.loanDate!.trim()}',
                                if ((item.returnTime ?? '').trim().isNotEmpty)
                                  '归还：${item.returnTime!.trim()}',
                                if ((item.location ?? '').trim().isNotEmpty)
                                  item.location!.trim(),
                              ].join(' · '),
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: scheme.onSurfaceVariant,
                                fontFeatures: const [
                                  FontFeature.tabularFigures(),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
                  ],
                ),
            ],
          ),
        ),
      ),
    ];
  }

  List<Widget> _buildHoldsSection(
    BuildContext context,
    List<_DiscoverHoldRecord> holds,
  ) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final tokens = ThudoThemeExtension.of(context);
    return [
      _ExtraSectionSummary(
        icon: Icons.bookmark_added_outlined,
        title: '我的预约',
        trailing: '${holds.length} 本',
      ),
      const SizedBox(height: 8),
      if (_holdsError != null && holds.isEmpty)
        _ExtraCompactError(
          text: _holdsError!,
          onRetry: () => unawaited(_loadHolds()),
        )
      else
        ThudoCardGrid(
          minCardWidth: 320,
          maxColumns: 3,
          gap: 10,
          equalHeights: true,
          perRowHeights: true,
          children: [
            for (var i = 0; i < holds.length; i++)
              Builder(
                builder: (context) {
                  final hold = holds[i];
              final statusTrimmed = (hold.holdStatus ?? '').trim();
              final isReady =
                  statusTrimmed.contains('可取') ||
                  statusTrimmed.contains('到馆') ||
                  statusTrimmed.toLowerCase().contains('ready');
              final holdAccent = isReady ? tokens.success : tokens.info;
              final holdTone =
                  isReady ? ThudoStatusTone.success : ThudoStatusTone.info;
              final parsedDate = _tryParseTearOffDate(hold.requestDate);
              return ThudoSurface(
                leadingAccentColor: holdAccent,
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 10,
                ),
                child: Row(
                  children: [
                    if (parsedDate != null) ...[
                      ThudoTearOffDateBadge(
                        topLabel: parsedDate.$1,
                        dayText: parsedDate.$2,
                        accentColor: holdAccent,
                        width: 44,
                        compact: true,
                      ),
                      const SizedBox(width: 10),
                    ],
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Wrap(
                            spacing: 6,
                            runSpacing: 4,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              Text(
                                hold.title,
                                style: theme.textTheme.titleSmall?.copyWith(
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              if (statusTrimmed.isNotEmpty)
                                ThudoStatusPill(
                                  label: statusTrimmed,
                                  tone: holdTone,
                                  compact: true,
                                ),
                            ],
                          ),
                          const SizedBox(height: 3),
                          Text(
                            [
                              if ((hold.author ?? '').trim().isNotEmpty)
                                hold.author!.trim(),
                              if ((hold.pickupLocation ?? '')
                                  .trim()
                                  .isNotEmpty)
                                '取书点：${hold.pickupLocation!.trim()}',
                              if ((hold.requestDate ?? '').trim().isNotEmpty)
                                hold.requestDate!.trim(),
                            ].join(' · '),
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: scheme.onSurfaceVariant,
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    _foruiButton(
                      context,
                      variant: FButtonVariant.outline,
                      size: FButtonSizeVariant.sm,
                      onPress: _cancellingHoldIds.contains(hold.requestId)
                          ? null
                          : () => unawaited(_confirmAndCancelHold(hold)),
                      child: _cancellingHoldIds.contains(hold.requestId)
                          ? const ThudoActivityIndicator(
                              size: 14,
                              label: '正在取消预约',
                            )
                          : const Text('取消预约'),
                    ),
                  ],
                ),
              );
            },
          ),
          ],
        ),
    ];
  }

  List<Widget> _buildFinesSection(
    BuildContext context,
    List<_DiscoverFineRecord> fines,
  ) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final tokens = ThudoThemeExtension.of(context);
    return [
      _ExtraSectionSummary(
        icon: Icons.warning_amber_rounded,
        title: '欠费记录',
        trailing: '${fines.length} 条',
      ),
      const SizedBox(height: 8),
      if (_finesError != null && fines.isEmpty)
        _ExtraCompactError(
          text: _finesError!,
          onRetry: () => unawaited(_loadFines()),
        )
      else
        ThudoCardGrid(
          minCardWidth: 300,
          maxColumns: 3,
          gap: 10,
          equalHeights: true,
          perRowHeights: true,
          children: [
            for (var i = 0; i < fines.length; i++)
              Builder(
                builder: (context) {
                  final fine = fines[i];
              final parsedDate = _tryParseTearOffDate(fine.fineDate);
              final statusTrimmed = (fine.fineStatus ?? '').trim();
              final isSettled =
                  statusTrimmed.contains('已缴') ||
                  statusTrimmed.contains('已结');
              final fineAccent = isSettled ? tokens.success : tokens.danger;
              return ThudoSurface(
                leadingAccentColor: fineAccent,
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 10,
                ),
                child: Row(
                  children: [
                    if (parsedDate != null) ...[
                      ThudoTearOffDateBadge(
                        topLabel: parsedDate.$1,
                        dayText: parsedDate.$2,
                        accentColor: fineAccent,
                        width: 44,
                        compact: true,
                      ),
                      const SizedBox(width: 10),
                    ],
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Wrap(
                            spacing: 6,
                            runSpacing: 4,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              Text(
                                (fine.title ?? '').trim().isNotEmpty
                                    ? fine.title!.trim()
                                    : ((fine.description ?? '')
                                              .trim()
                                              .isNotEmpty
                                          ? fine.description!.trim()
                                          : '图书馆欠费记录'),
                                style: theme.textTheme.titleSmall?.copyWith(
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              if (statusTrimmed.isNotEmpty)
                                ThudoStatusPill(
                                  label: statusTrimmed,
                                  tone: isSettled
                                      ? ThudoStatusTone.success
                                      : ThudoStatusTone.danger,
                                  compact: true,
                                ),
                            ],
                          ),
                          const SizedBox(height: 3),
                          Text(
                            [
                              if ((fine.description ?? '').trim().isNotEmpty)
                                fine.description!.trim(),
                              if ((fine.fineDate ?? '').trim().isNotEmpty)
                                fine.fineDate!.trim(),
                            ].join(' · '),
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: scheme.onSurfaceVariant,
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      fine.amount,
                      style: theme.textTheme.titleSmall?.copyWith(
                        color: fineAccent,
                        fontWeight: FontWeight.w700,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
          ],
        ),
    ];
  }
}


Widget _foruiButton(
  BuildContext context, {
  Key? key,
  FButtonVariant variant = FButtonVariant.primary,
  FButtonSizeVariant size = FButtonSizeVariant.sm,
  bool expand = false,
  required VoidCallback? onPress,
  Widget? prefix,
  required Widget child,
}) {
  final button = ThudoButton(
    key: key,
    variant: variant,
    size: size,
    mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
    onPress: onPress,
    prefix: prefix,
    child: child,
  );
  if (hasForuiTheme(context)) return button;
  final isDark = Theme.of(context).brightness == Brightness.dark;
  return FTheme(
    data: isDark ? FTheme.neutral.dark.desktop : FTheme.neutral.light.desktop,
    child: button,
  );
}


int _exInt(dynamic value, [int fallback = 0]) {
  if (value is int) return value;
  if (value is num) return value.isFinite ? value.toInt() : fallback;
  if (value is String) return int.tryParse(value.trim()) ?? fallback;
  return fallback;
}

double? _exDoubleOrNull(dynamic value) {
  if (value is double) return value.isFinite ? value : null;
  if (value is num) return value.isFinite ? value.toDouble() : null;
  if (value is String) {
    final parsed = double.tryParse(value.trim());
    return (parsed != null && parsed.isFinite) ? parsed : null;
  }
  return null;
}

BigInt _exBigInt(dynamic value, [BigInt? fallback]) {
  if (value is BigInt) return value;
  if (value is int) return BigInt.from(value);
  if (value is num) {
    return value.isFinite ? BigInt.from(value.toInt()) : (fallback ?? BigInt.zero);
  }
  if (value is String) {
    final parsed = BigInt.tryParse(value.trim());
    if (parsed != null) return parsed;
  }
  return fallback ?? BigInt.zero;
}

String? _exOptStr(dynamic value) {
  if (value == null) return null;
  final s = value.toString().trim();
  return s.isEmpty ? null : s;
}

List<String> _exStrList(dynamic value) {
  if (value is! List<dynamic>) return const [];
  return value.map((e) => e.toString()).where((s) => s.isNotEmpty).toList(growable: false);
}

String _exFirstNonEmptyStr(List<dynamic> candidates) {
  for (final c in candidates) {
    if (c == null) continue;
    final text = c.toString().trim();
    if (text.isNotEmpty) return text;
  }
  return '';
}

@visibleForTesting
LibraryTrafficDto parseLibraryTrafficFromJson({
  required Map<String, dynamic> snapshot,
  int? fallbackInsideCount,
  List<Map<String, dynamic>>? fallbackOverview,
}) {
  var inLibrary = _exInt(
    snapshot['in_library_count'] ??
        snapshot['inLibraryCount'] ??
        snapshot['inside_count'],
    -1,
  );
  var usedSeats = _exInt(snapshot['used_seats'] ?? snapshot['usedSeats'], -1);
  var totalSeats = _exInt(snapshot['total_seats'] ?? snapshot['totalSeats'], -1);
  var availableSeats = _exInt(
    snapshot['available_seats'] ?? snapshot['availableSeats'],
    -1,
  );

  if (inLibrary < 0) {
    inLibrary = fallbackInsideCount ?? 0;
  }
  if (inLibrary < 0) {
    inLibrary = 0;
  }
  if ((totalSeats < 0 || usedSeats < 0) && fallbackOverview != null) {
    var sumUsed = 0;
    var sumTotal = 0;
    var sumAvail = 0;
    var hasAnyAvail = false;
    for (final row in fallbackOverview) {
      final rowTotal = _exInt(
        row['total_seats'] ?? row['totalSeats'] ?? row['total'],
      );
      final rawAvail = _exInt(
        row['available_seats'] ?? row['availableSeats'] ?? row['available'],
        -1,
      );
      final rawUsed = _exInt(
        row['occupied_seats'] ??
            row['occupiedSeats'] ??
            row['used'] ??
            row['used_seats'],
        -1,
      );
      final safeTotal = rowTotal < 0 ? 0 : rowTotal;
      final rowUsed = rawUsed >= 0
          ? rawUsed
          : (rawAvail >= 0 && safeTotal > 0
                ? (safeTotal - rawAvail).clamp(0, safeTotal)
                : 0);
      sumTotal += safeTotal;
      sumUsed += rowUsed;
      if (rawAvail >= 0) {
        hasAnyAvail = true;
        sumAvail += rawAvail;
      }
    }
    if (totalSeats < 0) totalSeats = sumTotal;
    if (usedSeats < 0) usedSeats = sumUsed;
    if (availableSeats < 0) {
      availableSeats = hasAnyAvail
          ? sumAvail
          : (totalSeats - usedSeats).clamp(0, totalSeats);
    }
  }
  totalSeats = totalSeats < 0 ? 0 : totalSeats;
  if (usedSeats < 0 && totalSeats > 0 && availableSeats >= 0) {
    usedSeats = (totalSeats - availableSeats).clamp(0, totalSeats);
  }
  usedSeats = usedSeats < 0 ? 0 : usedSeats;
  if (availableSeats < 0) {
    availableSeats = (totalSeats - usedSeats).clamp(0, totalSeats);
  }
  return LibraryTrafficDto(
    inLibraryCount: inLibrary,
    usedSeats: usedSeats,
    totalSeats: totalSeats,
    availableSeats: availableSeats,
  );
}

@visibleForTesting
HallEventDto parseHallEventSummaryJson(
  Map<String, dynamic> m, {
  required String fallbackCategory,
}) {
  return HallEventDto(
    id: (m['id'] ?? '').toString(),
    title: (m['title'] ?? '').toString(),
    category: _exFirstNonEmptyStr([m['category'], fallbackCategory]),
    venue: (m['venue'] ?? '').toString(),
    showTime: _exFirstNonEmptyStr([m['show_time'], m['showTime'], m['time']]),
    priceInfo: _exFirstNonEmptyStr([
      m['ticket_price'],
      m['ticketPrice'],
      m['price_info'],
      m['priceInfo'],
      m['price'],
    ]),
    detailUrl: _exFirstNonEmptyStr([m['detail_url'], m['detailUrl'], m['url']]),
  );
}

@visibleForTesting
CareerTalkDto parseCareerTalkJson(
  Map<String, dynamic> m, {
  required String fallbackDate,
}) {
  var time = _exFirstNonEmptyStr([m['time_slot'], m['timeSlot']]);
  if (time.isEmpty) {
    final start = _exFirstNonEmptyStr([m['start_time'], m['startTime']]);
    final end = _exFirstNonEmptyStr([m['end_time'], m['endTime']]);
    if (start.isNotEmpty && end.isNotEmpty) {
      time = '$start-$end';
    } else if (start.isNotEmpty) {
      time = start;
    } else if (end.isNotEmpty) {
      time = end;
    } else {
      time = _exFirstNonEmptyStr([m['time'], m['hold_time']]);
    }
  }
  return CareerTalkDto(
    title: _exFirstNonEmptyStr([m['title'], m['name']]),
    date: _exFirstNonEmptyStr([m['date'], fallbackDate]),
    time: time,
    location: _exFirstNonEmptyStr([
      m['venue'],
      m['location'],
      m['address'],
      m['place'],
    ]),
    detailUrl: _exFirstNonEmptyStr([m['detail_url'], m['detailUrl'], m['url']]),
  );
}

List<String> _parseCampusBusStops(dynamic rawStops) {
  if (rawStops is! List<dynamic>) return const [];
  final result = <String>[];
  for (final item in rawStops) {
    if (item is String) {
      final trimmed = item.trim();
      if (trimmed.isNotEmpty) result.add(trimmed);
    } else if (item is Map) {
      final stop = Map<String, dynamic>.from(item);
      final name = _exFirstNonEmptyStr([stop['name'], stop['stop_name']]);
      if (name.isEmpty) continue;
      final landmark = _exFirstNonEmptyStr([stop['landmark']]);
      final times = _exStrList(
        stop['departure_times'] ?? stop['departureTimes'],
      );
      final buffer = StringBuffer(name);
      if (landmark.isNotEmpty) {
        buffer.write('（$landmark）');
      }
      if (times.isNotEmpty) {
        buffer.write(' · ${times.join('/')}');
      }
      result.add(buffer.toString());
    }
  }
  return result;
}

List<String> _parseCampusBusNotices(dynamic rawNotices) {
  if (rawNotices is! List<dynamic>) return const [];
  final result = <String>[];
  for (final item in rawNotices) {
    if (item is String) {
      final trimmed = item.trim();
      if (trimmed.isNotEmpty) result.add(trimmed);
    } else if (item is Map) {
      final notice = Map<String, dynamic>.from(item);
      final title = _exFirstNonEmptyStr([notice['title']]);
      final body = _exFirstNonEmptyStr([notice['body'], notice['content']]);
      if (title.isNotEmpty && body.isNotEmpty) {
        result.add(body.startsWith(title) ? body : '$title：$body');
      } else if (title.isNotEmpty) {
        result.add(title);
      } else if (body.isNotEmpty) {
        result.add(body);
      }
    }
  }
  return result;
}

@visibleForTesting
CampusBusInfoDto parseCampusBusSnapshotJson(Map<String, dynamic> map) {
  final rawOpHours = map['operating_hours'] ?? map['operatingHours'];
  final opHours = rawOpHours is Map
      ? Map<String, dynamic>.from(rawOpHours)
      : const <String, dynamic>{};

  final rawRoutes = map['routes'];
  final routes = <CampusBusRouteDto>[];
  if (rawRoutes is List<dynamic>) {
    for (final rawRoute in rawRoutes) {
      if (rawRoute is! Map) continue;
      final r = Map<String, dynamic>.from(rawRoute);
      routes.add(
        CampusBusRouteDto(
          name: _exFirstNonEmptyStr([r['name']]),
          departure: _exFirstNonEmptyStr([
            r['departure_hub'],
            r['departureHub'],
            r['departure'],
          ]),
          scheduleSummary: _exFirstNonEmptyStr([
            r['operating_hours'],
            r['operatingHours'],
            r['schedule_summary'],
            r['scheduleSummary'],
          ]),
          stops: _parseCampusBusStops(r['stops']),
        ),
      );
    }
  }
  return CampusBusInfoDto(
    weekdayHours: _exFirstNonEmptyStr([
      opHours['weekday'],
      map['weekday_hours'],
      map['weekdayHours'],
    ]),
    weekendHours: _exFirstNonEmptyStr([
      opHours['weekend_holiday'],
      opHours['weekendHoliday'],
      map['weekend_hours'],
      map['weekendHours'],
    ]),
    routes: routes,
    notices: _parseCampusBusNotices(map['notices']),
  );
}

@visibleForTesting
String resolveDefaultDiscoverScope(List<Map<String, dynamic>> scopes) {
  if (scopes.isEmpty) return 'default_scope';
  final first = scopes.first;
  final resolved = _exFirstNonEmptyStr([
    first['scope_id'],
    first['scopeId'],
    first['code'],
    first['scope'],
  ]);
  return resolved.isEmpty ? 'default_scope' : resolved;
}

/// Adapts [extra_sdk.CourseSelectionClient] (`package:thukit/extra_services.dart`)
/// to the course-selection read surfaces.
class _ThuKitCourseSelectionAdapter implements _CourseSelectionGateway {
  const _ThuKitCourseSelectionAdapter(this._client, {required this.stage});

  final extra_sdk.CourseSelectionClient _client;
  final String stage;

  String get _now => DateTime.now().toUtc().toIso8601String();

  String _resolvedTerm(String? term) {
    final trimmed = term?.trim() ?? '';
    if (trimmed.isNotEmpty) return trimmed;
    final now = DateTime.now();
    if (now.month >= 8) return '${now.year}-${now.year + 1}-1';
    if (now.month >= 2) return '${now.year - 1}-${now.year}-2';
    return '${now.year - 1}-${now.year}-1';
  }

  List<_SelectedCourseRecord> _parseSelectedCourses(
    List<Map<String, dynamic>> list,
  ) => list
      .map(
        (m) => _SelectedCourseRecord(
          stage: (m['stage'] ?? stage).toString(),
          courseCode: (m['course_code'] ?? m['courseCode'] ?? '').toString(),
          courseSequence: (m['course_sequence'] ?? m['courseSequence'] ?? '').toString(),
          courseName: (m['course_name'] ?? m['courseName'] ?? '').toString(),
          credits: _exDoubleOrNull(m['credits']),
          instructor: _exOptStr(m['instructor']),
          scheduleText: _exOptStr(m['schedule_text'] ?? m['scheduleText']),
          location: _exOptStr(m['location']),
          department: _exOptStr(m['department']),
          courseCategory: _exOptStr(m['course_category'] ?? m['courseCategory']),
          priorityTier: _exOptStr(m['priority_tier'] ?? m['priorityTier']),
          status: (m['status'] ?? 'selected').toString(),
          remark: _exOptStr(m['remark']),
        ),
      )
      .toList(growable: false);

  @override
  Future<_CourseSelectionSelectedResult>
  loadCourseSelectionSelected({String? term}) async {
    final t = _resolvedTerm(term);
    final raw = await ThuKitFailure.guard(
      () => _client.selectedCourses(term: t),
    );
    return _CourseSelectionSelectedResult(
      term: t,
      stage: stage,
      courses: _parseSelectedCourses(raw),
      generatedAt: _now,
      source: 'live',
      status: 'ready',
    );
  }

  @override
  Future<_CourseSelectionSelectedResult>
  loadCourseSelectionWishList({String? term}) async {
    final t = _resolvedTerm(term);
    final raw = await ThuKitFailure.guard(
      () => _client.wishList(term: t),
    );
    return _CourseSelectionSelectedResult(
      term: t,
      stage: stage,
      courses: _parseSelectedCourses(raw),
      generatedAt: _now,
      source: 'live',
      status: 'ready',
    );
  }

  @override
  Future<_CourseCatalogSearchResult> searchCourseCatalog({
    required String query,
    String? term,
  }) async {
    final t = _resolvedTerm(term);
    final raw = await ThuKitFailure.guard(
      () => _client.searchCatalog(term: t, courseName: query),
    );
    final entries = raw
        .map(
          (m) => _CourseCatalogEntry(
            stage: (m['stage'] ?? stage).toString(),
            courseCode: (m['course_code'] ?? m['courseCode'] ?? '').toString(),
            courseSequence: (m['course_sequence'] ?? m['courseSequence'] ?? '').toString(),
            courseName: (m['course_name'] ?? m['courseName'] ?? '').toString(),
            credits: _exDoubleOrNull(m['credits']),
            department: _exOptStr(m['department']),
            instructor: _exOptStr(m['instructor']),
            capacity: m['capacity'] == null ? null : _exInt(m['capacity']),
            enrolledCount: m['enrolled_count'] == null && m['enrolledCount'] == null
                ? null
                : _exInt(m['enrolled_count'] ?? m['enrolledCount']),
            remainingSeats: m['remaining_seats'] == null && m['remainingSeats'] == null
                ? null
                : _exInt(m['remaining_seats'] ?? m['remainingSeats']),
            scheduleText: _exOptStr(m['schedule_text'] ?? m['scheduleText']),
            courseCategory: _exOptStr(m['course_category'] ?? m['courseCategory']),
            remark: _exOptStr(m['remark']),
          ),
        )
        .toList(growable: false);
    return _CourseCatalogSearchResult(
      term: t,
      stage: stage,
      query: query,
      entries: entries,
      generatedAt: _now,
      source: 'live',
      status: 'ready',
    );
  }

}

/// Adapts [extra_sdk.DiscoverLibClient] (`package:thukit/extra_services.dart`)
/// to Discover Library read and safe-action surfaces (renew loans, cancel hold).
class _ThuKitDiscoverLibAdapter implements _DiscoverLibGateway {
  const _ThuKitDiscoverLibAdapter(this._client);

  final extra_sdk.DiscoverLibClient _client;

  String get _now => DateTime.now().toUtc().toIso8601String();

  _DiscoverLibLoansResult _parseLoansResult(
    Map<String, dynamic> map, {
    int defaultOffset = 0,
    int defaultBulk = 20,
  }) {
    final rawLoans = map['loans'] ?? map['items'] ?? const [];
    final loans = <_DiscoverLibLoanRecord>[];
    if (rawLoans is List<dynamic>) {
      for (final m in rawLoans.whereType<Map<String, dynamic>>()) {
        loans.add(
          _DiscoverLibLoanRecord(
            loanId: (m['loan_id'] ?? m['loanId'] ?? m['id'] ?? '').toString(),
            title: (m['title'] ?? '').toString(),
            author: _exOptStr(m['author']),
            loanDate: _exOptStr(m['loan_date'] ?? m['loanDate']),
            dueDate: _exOptStr(m['due_date'] ?? m['dueDate']),
            dueHour: _exOptStr(m['due_hour'] ?? m['dueHour']),
            returnTime: _exOptStr(m['return_time'] ?? m['returnTime']),
            location: _exOptStr(m['location']),
            callNumber: _exOptStr(m['call_number'] ?? m['callNumber']),
            renewable: m['renewable'] == true,
            renewed: m['renewed'] is bool ? m['renewed'] as bool : null,
            loanStatus: _exOptStr(m['loan_status'] ?? m['loanStatus']),
            barcode: _exOptStr(m['barcode']),
            mmsId: _exOptStr(m['mms_id'] ?? m['mmsId']),
          ),
        );
      }
    }
    return _DiscoverLibLoansResult(
      loans: loans,
      hasMore: map['has_more'] == true || map['hasMore'] == true,
      offset: _exInt(map['offset'], defaultOffset),
      bulk: _exInt(map['bulk'], defaultBulk),
      generatedAt: _now,
      source: 'live',
      status: 'ready',
    );
  }

  @override
  Future<_DiscoverLibLoansResult> loadDiscoverLibMyLoans() async {
    final map = await ThuKitFailure.guard(() => _client.loans());
    return _parseLoansResult(map);
  }

  @override
  Future<_DiscoverLibLoansResult> loadDiscoverLoanHistory({
    required int offset,
    required int bulk,
  }) async {
    final map = await ThuKitFailure.guard(
      () => _client.loanHistory(offset: offset, bulk: bulk),
    );
    return _parseLoansResult(map, defaultOffset: offset, defaultBulk: bulk);
  }

  @override
  Future<_DiscoverAccountCountersResult>
  loadDiscoverAccountCounters() async {
    final map = await ThuKitFailure.guard(() => _client.counters());
    return _DiscoverAccountCountersResult(
      loans: _exBigInt(map['loans']),
      requests: _exBigInt(map['requests']),
      fines: _exBigInt(map['fines']),
      generatedAt: _now,
      source: 'live',
      status: 'ready',
    );
  }

  @override
  Future<_DiscoverHoldsResult> loadDiscoverHolds() async {
    final list = await ThuKitFailure.guard(() => _client.requests());
    final holds = list
        .map(
          (m) => _DiscoverHoldRecord(
            requestId: (m['request_id'] ?? m['requestId'] ?? m['id'] ?? '').toString(),
            title: (m['title'] ?? '').toString(),
            author: _exOptStr(m['author']),
            requestDate: _exOptStr(m['request_date'] ?? m['requestDate']),
            holdStatus: _exOptStr(m['hold_status'] ?? m['holdStatus'] ?? m['status']),
            pickupLocation: _exOptStr(m['pickup_location'] ?? m['pickupLocation']),
            institutionName: _exOptStr(m['institution_name'] ?? m['institutionName']),
          ),
        )
        .toList(growable: false);
    return _DiscoverHoldsResult(
      holds: holds,
      generatedAt: _now,
      source: 'live',
      status: 'ready',
    );
  }

  @override
  Future<_DiscoverFinesResult> loadDiscoverFines() async {
    final list = await ThuKitFailure.guard(() => _client.fines());
    final fines = list
        .map(
          (m) => _DiscoverFineRecord(
            fineId: (m['fine_id'] ?? m['fineId'] ?? m['id'] ?? '').toString(),
            title: _exOptStr(m['title']),
            description: _exOptStr(m['description']),
            fineDate: _exOptStr(m['fine_date'] ?? m['fineDate']),
            fineStatus: _exOptStr(m['fine_status'] ?? m['fineStatus'] ?? m['status']),
            amount: (m['amount'] ?? '0').toString(),
            institutionName: _exOptStr(m['institution_name'] ?? m['institutionName']),
          ),
        )
        .toList(growable: false);
    return _DiscoverFinesResult(
      fines: fines,
      generatedAt: _now,
      source: 'live',
      status: 'ready',
    );
  }

  @override
  Future<_DiscoverLibRenewResult> renewDiscoverLibLoans({
    required List<String> loanIds,
  }) async {
    final map = await ThuKitFailure.guard(() => _client.renewLoans(loanIds));
    final rawItems = map['items'] ?? const [];
    final items = <_DiscoverLibRenewItem>[];
    if (rawItems is List<dynamic>) {
      for (final m in rawItems.whereType<Map<String, dynamic>>()) {
        items.add(
          _DiscoverLibRenewItem(
            loanId: (m['loan_id'] ?? m['loanId'] ?? '').toString(),
            renewed: m['renewed'] == true,
            newDueDate: _exOptStr(m['new_due_date'] ?? m['newDueDate']),
            loanStatus: _exOptStr(m['loan_status'] ?? m['loanStatus']),
            message: _exOptStr(m['message']),
          ),
        );
      }
    }
    return _DiscoverLibRenewResult(
      renewedCount: _exBigInt(map['renewed_count'] ?? map['renewedCount']),
      failedCount: _exBigInt(map['failed_count'] ?? map['failedCount']),
      items: items,
      generatedAt: (map['generated_at'] ?? map['generatedAt'] ?? _now)
          .toString(),
      source: (map['source'] ?? 'live').toString(),
      status: (map['status'] ?? 'ready').toString(),
      error: _exOptStr(map['error']),
    );
  }

  @override
  Future<_DiscoverCancelHoldResult> cancelDiscoverHold({
    required String requestId,
  }) async {
    final map = await ThuKitFailure.guard(() => _client.cancelHold(requestId));
    return _DiscoverCancelHoldResult(
      requestId: (map['request_id'] ?? map['requestId'] ?? requestId)
          .toString(),
      cancelled: map['cancelled'] == true,
      generatedAt: (map['generated_at'] ?? map['generatedAt'] ?? _now)
          .toString(),
      source: (map['source'] ?? 'live').toString(),
      status: (map['status'] ?? 'ready').toString(),
      error: _exOptStr(map['error']),
    );
  }
}

// ---------------------------------------------------------------------------
// Career Job Post Tabs & Detail Dialog (ThuKitClient.career.jobPostTabs / jobPostDetail)
// ---------------------------------------------------------------------------

typedef ExtraServiceWebViewOpener =
    Future<void> Function(
      BuildContext context, {
      required String title,
      required String url,
      String? subtitle,
    });

/// Displays Tsinghua Career Center job post category tabs (`CareerClient.jobPostTabs`)
/// and opens a detail dialog (`CareerClient.jobPostDetail`) on tap.
class CareerJobPostTabsSection extends ConsumerStatefulWidget {
  const CareerJobPostTabsSection({
    super.key,
    this.jobPostTabsLoader,
    this.jobPostDetailLoader,
    this.onOpenUrl,
  });

  final Future<List<Map<String, dynamic>>> Function()? jobPostTabsLoader;
  final Future<Map<String, dynamic>> Function(String zpxxid)?
  jobPostDetailLoader;
  final ExtraServiceWebViewOpener? onOpenUrl;

  @override
  ConsumerState<CareerJobPostTabsSection> createState() =>
      _CareerJobPostTabsSectionState();
}

class _CareerJobPostTabsSectionState
    extends ConsumerState<CareerJobPostTabsSection> {
  List<Map<String, dynamic>> _posts = const [];
  bool _loading = true;
  Object? _error;
  String? _selectedCategory;

  @override
  void initState() {
    super.initState();
    unawaited(_loadTabs());
  }

  Future<void> _loadTabs() async {
    if (mounted) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final loader =
          widget.jobPostTabsLoader ??
          () async {
            final client = await ref.read(thuKitClientProvider.future);
            return ThuKitFailure.guard(() => client.career.jobPostTabs());
          };
      final rows = await loader();
      if (!mounted) return;
      setState(() {
        _posts = rows;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error;
        _loading = false;
      });
    }
  }

  Future<void> _openJobDetail(Map<String, dynamic> post) async {
    final zpxxid = _extraStr(post['zpxxid']);
    if (zpxxid == null) return;
    final fallbackTitle = _extraStr(post['title']) ?? '招聘岗位详情';
    await showThudoDialog<void>(
      context: context,
      builder: (dialogContext) => _CareerJobPostDetailDialog(
        zpxxid: zpxxid,
        fallbackTitle: fallbackTitle,
        jobPostDetailLoader:
            widget.jobPostDetailLoader ??
            (id) async {
              final client = await ref.read(thuKitClientProvider.future);
              return ThuKitFailure.guard(() => client.career.jobPostDetail(id));
            },
        onOpenUrl: widget.onOpenUrl,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final categories = <String>{
      for (final p in _posts)
        if (_extraStr(p['category']) != null) _extraStr(p['category'])!,
    }.toList(growable: false);

    final visiblePosts = _selectedCategory == null
        ? _posts
        : _posts
              .where((p) => _extraStr(p['category']) == _selectedCategory)
              .toList(growable: false);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _ExtraSectionSummary(
          icon: Icons.badge_outlined,
          title: '招聘信息分类精选',
          trailing: _loading ? '加载中' : '${visiblePosts.length} 条',
        ),
        const SizedBox(height: 6),
        ThudoFixedProgressSlot(
          active: _loading && _posts.isNotEmpty,
          borderRadius: BorderRadius.circular(999),
        ),
        const SizedBox(height: 4),
        if (_loading && _posts.isEmpty)
          const ThudoListSkeleton(itemCount: 4, dense: true)
        else if (_error != null && _posts.isEmpty)
          _ExtraCompactError(
            text: '招聘分类加载失败：${thuKitErrorMessage(_error!)}',
            onRetry: _loadTabs,
          )
        else if (_posts.isEmpty)
          const _ExtraCompactStatus(text: '暂无招聘分类信息')
        else
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (categories.isNotEmpty) ...[
                  Wrap(
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      ThudoFilterPill(
                        label: '全部 (${_posts.length})',
                        selected: _selectedCategory == null,
                        expand: false,
                        onPressed: () =>
                            setState(() => _selectedCategory = null),
                      ),
                      for (final cat in categories)
                        ThudoFilterPill(
                          label: cat,
                          selected: _selectedCategory == cat,
                          expand: false,
                          onPressed: () => setState(() {
                            _selectedCategory =
                                _selectedCategory == cat ? null : cat;
                          }),
                        ),
                    ],
                  ),
                  const SizedBox(height: 8),
                ],
                ThudoCardGrid(
                  minCardWidth: 320,
                  maxColumns: 3,
                  gap: 10,
                  equalHeights: true,
                  perRowHeights: true,
                  children: [
                    for (var i = 0; i < visiblePosts.length; i++)
                      Builder(
              builder: (context) {
                final post = visiblePosts[i];
                final zpxxid = _extraStr(post['zpxxid']) ?? '$i';
                final title = _extraStr(post['title']) ?? '未命名招聘岗位';
                final date = _extraStr(post['date']);
                final category = _extraStr(post['category']);
                return ThudoSurface(
                  padding: EdgeInsets.zero,
                  leadingAccentColor: scheme.primary,
                  child: ThudoTappable(
                    key: Key('career_job_post_$zpxxid'),
                    onTap: () => unawaited(_openJobDetail(post)),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 10,
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  title,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.titleSmall?.copyWith(
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                if (date != null || category != null) ...[
                                  const SizedBox(height: 4),
                                  Text(
                                    [?category, ?date].join(' · '),
                                    style: theme.textTheme.bodySmall?.copyWith(
                                      color: scheme.onSurfaceVariant,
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
                            color: scheme.onSurfaceVariant,
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
                  ],
                ),
              ],
            ),
      ],
    );
  }
}

class _CareerJobPostDetailDialog extends StatefulWidget {
  const _CareerJobPostDetailDialog({
    required this.zpxxid,
    required this.fallbackTitle,
    required this.jobPostDetailLoader,
    this.onOpenUrl,
  });

  final String zpxxid;
  final String fallbackTitle;
  final Future<Map<String, dynamic>> Function(String zpxxid)
  jobPostDetailLoader;
  final ExtraServiceWebViewOpener? onOpenUrl;

  @override
  State<_CareerJobPostDetailDialog> createState() =>
      _CareerJobPostDetailDialogState();
}

class _CareerJobPostDetailDialogState
    extends State<_CareerJobPostDetailDialog> {
  Map<String, dynamic>? _detail;
  bool _loading = true;
  Object? _error;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    if (mounted) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final data = await widget.jobPostDetailLoader(widget.zpxxid);
      if (!mounted) return;
      setState(() {
        _detail = data;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error;
        _loading = false;
      });
    }
  }

  Future<void> _openDetailUrl(String url, String title) async {
    final opener = widget.onOpenUrl;
    if (opener != null) {
      await opener(context, title: title, url: url, subtitle: '清华就业信息网');
      return;
    }
    await openAuthenticatedWebView(
      context,
      title: title,
      url: url,
      subtitle: '清华就业信息网',
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final detail = _detail;
    final title = _extraStr(detail?['title']) ?? widget.fallbackTitle;
    final company = _extraStr(detail?['company']);
    final location = _extraStr(detail?['location']);
    final detailUrl = _extraStr(detail?['detail_url']);
    final description =
        _extraStr(detail?['content_text']) ??
        _stripHtmlTags(_extraStr(detail?['content_html']) ?? '');

    final metaPairs = <(String, String)>[
      if (company != null) ('用人单位', company),
      if (location != null) ('工作地点', location),
      if (_extraStr(detail?['job_type']) != null)
        ('职位性质', _extraStr(detail?['job_type'])!),
      if (_extraStr(detail?['job_category']) != null)
        ('职位类别', _extraStr(detail?['job_category'])!),
      if (_extraStr(detail?['degree']) != null)
        ('学历要求', _extraStr(detail?['degree'])!),
      if (_extraStr(detail?['headcount']) != null)
        ('招聘人数', _extraStr(detail?['headcount'])!),
      if (_extraStr(detail?['industry']) != null)
        ('所属行业', _extraStr(detail?['industry'])!),
      if (_extraStr(detail?['company_nature']) != null)
        ('单位性质', _extraStr(detail?['company_nature'])!),
      if (_extraStr(detail?['company_scale']) != null)
        ('单位规模', _extraStr(detail?['company_scale'])!),
      if (_extraStr(detail?['publish_time']) != null)
        ('发布时间', _extraStr(detail?['publish_time'])!),
    ];

    final screenSize = MediaQuery.sizeOf(context);
    final maxWidth = (screenSize.width - 32).clamp(280.0, 580.0);
    final maxHeight = (screenSize.height * 0.62).clamp(220.0, 500.0);

    return ThudoDialog(
      title: Text(title),
      subtitle: company != null
          ? Text([company, ?location].join(' · '))
          : null,
      constraints: BoxConstraints(minWidth: 280, maxWidth: maxWidth),
      body: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: maxHeight),
        child: _loading
            ? const SingleChildScrollView(
                child: ThudoDetailDialogSkeleton(minHeight: 200, lineCount: 5),
              )
            : _error != null
            ? Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '加载岗位详情失败：${thuKitErrorMessage(_error!)}',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: scheme.error,
                    ),
                  ),
                  const SizedBox(height: 10),
                  ThudoButton(
                    variant: FButtonVariant.outline,
                    size: FButtonSizeVariant.sm,
                    onPress: _load,
                    child: const Text('重试'),
                  ),
                ],
              )
            : SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (metaPairs.isNotEmpty) ...[
                      Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        children: [
                          for (final (label, value) in metaPairs)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: scheme.surfaceContainerHighest
                                    .withValues(alpha: 0.45),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(
                                '$label：$value',
                                style: theme.textTheme.bodySmall,
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 12),
                    ],
                    Text(
                      description.isEmpty ? '暂无详细职位描述。' : description,
                      style: theme.textTheme.bodyMedium?.copyWith(height: 1.55),
                    ),
                  ],
                ),
              ),
      ),
      actions: [
        if (detailUrl != null && !_loading)
          ThudoButton(
            variant: FButtonVariant.outline,
            size: FButtonSizeVariant.sm,
            onPress: () => unawaited(_openDetailUrl(detailUrl, title)),
            child: const Text('打开原页面'),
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

// ---------------------------------------------------------------------------
// Campus Extras Overview Section (ThuKitClient.campusExtras.*)
// ---------------------------------------------------------------------------

/// Clean read-only cards for all 4 `ThuKitClient.campusExtras` endpoints:
/// - `offCampusEresources` (校外电子资源导航)
/// - `regulationsIndex` (清华大学规章制度检索)
/// - `teachingBuildingRoomsOverview` (教学楼研讨间概览)
/// - `archiveDestinationOverview` (人事档案去向查询)
/// Focused topic for [CampusExtrasOverviewSection] when rendered as a
/// standalone atomic page instead of a bundled overview.
enum CampusExtrasTopic {
  offCampusEresources,
  regulations,
  studyRooms,
  archive,
}

/// Standalone atomic page for Tsinghua University regulations search (`清华大学规章制度`).
class CampusRulesPage extends StatelessWidget {
  const CampusRulesPage({super.key});

  @override
  Widget build(BuildContext context) {
    return ThudoPageScaffold(
      title: const Text('清华大学规章制度'),
      child: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1120),
            child: const SingleChildScrollView(
              padding: EdgeInsets.fromLTRB(20, 14, 20, 32),
              child: CampusExtrasOverviewSection(
                topic: CampusExtrasTopic.regulations,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Standalone atomic page for personnel archive destination query (`档案去向查询`).
class CampusArchivePage extends StatelessWidget {
  const CampusArchivePage({super.key});

  @override
  Widget build(BuildContext context) {
    return ThudoPageScaffold(
      title: const Text('档案去向查询'),
      child: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1120),
            child: const SingleChildScrollView(
              padding: EdgeInsets.fromLTRB(20, 14, 20, 32),
              child: CampusExtrasOverviewSection(
                topic: CampusExtrasTopic.archive,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Standalone atomic page for off-campus e-resources access guide (`校外电子资源`).
class OffCampusEresourcesPage extends StatelessWidget {
  const OffCampusEresourcesPage({super.key});

  @override
  Widget build(BuildContext context) {
    return ThudoPageScaffold(
      title: const Text('校外电子资源'),
      child: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1120),
            child: const SingleChildScrollView(
              padding: EdgeInsets.fromLTRB(20, 14, 20, 32),
              child: CampusExtrasOverviewSection(
                topic: CampusExtrasTopic.offCampusEresources,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class CampusExtrasOverviewSection extends ConsumerStatefulWidget {
  const CampusExtrasOverviewSection({
    super.key,
    this.topic,
    this.offCampusEresourcesLoader,
    this.regulationsIndexLoader,
    this.teachingBuildingRoomsLoader,
    this.archiveDestinationLoader,
    this.onOpenUrl,
  });

  final CampusExtrasTopic? topic;
  final Future<Map<String, dynamic>> Function()? offCampusEresourcesLoader;
  final Future<Map<String, dynamic>> Function()? regulationsIndexLoader;
  final Future<Map<String, dynamic>> Function()? teachingBuildingRoomsLoader;
  final Future<Map<String, dynamic>> Function()? archiveDestinationLoader;
  final ExtraServiceWebViewOpener? onOpenUrl;

  @override
  ConsumerState<CampusExtrasOverviewSection> createState() =>
      CampusExtrasOverviewSectionState();
}

class CampusExtrasOverviewSectionState
    extends ConsumerState<CampusExtrasOverviewSection> {
  Map<String, dynamic>? _eresources;
  Object? _eresourcesError;
  bool _loadingEresources = true;

  Map<String, dynamic>? _regulations;
  Object? _regulationsError;
  bool _loadingRegulations = true;

  Map<String, dynamic>? _studyRooms;
  Object? _studyRoomsError;
  bool _loadingStudyRooms = true;

  Map<String, dynamic>? _archive;
  Object? _archiveError;
  bool _loadingArchive = true;

  @override
  void initState() {
    super.initState();
    unawaited(refresh());
  }

  bool _includes(CampusExtrasTopic t) =>
      widget.topic == null || widget.topic == t;

  Future<void> refresh() => Future.wait<void>([
    if (_includes(CampusExtrasTopic.offCampusEresources)) _loadEresources(),
    if (_includes(CampusExtrasTopic.regulations)) _loadRegulations(),
    if (_includes(CampusExtrasTopic.studyRooms)) _loadStudyRooms(),
    if (_includes(CampusExtrasTopic.archive)) _loadArchive(),
  ]);

  Future<void> _loadEresources() async {
    if (mounted) {
      setState(() {
        _loadingEresources = true;
        _eresourcesError = null;
      });
    }
    try {
      final loader =
          widget.offCampusEresourcesLoader ??
          () async {
            final client = await ref.read(thuKitClientProvider.future);
            return ThuKitFailure.guard(
              () => client.campusExtras.offCampusEresources(),
            );
          };
      final data = await loader();
      if (!mounted) return;
      setState(() {
        _eresources = data;
        _loadingEresources = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _eresourcesError = error;
        _loadingEresources = false;
      });
    }
  }

  Future<void> _loadRegulations() async {
    if (mounted) {
      setState(() {
        _loadingRegulations = true;
        _regulationsError = null;
      });
    }
    try {
      final loader =
          widget.regulationsIndexLoader ??
          () async {
            final client = await ref.read(thuKitClientProvider.future);
            return ThuKitFailure.guard(
              () => client.campusExtras.regulationsIndex(),
            );
          };
      final data = await loader();
      if (!mounted) return;
      setState(() {
        _regulations = data;
        _loadingRegulations = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _regulationsError = error;
        _loadingRegulations = false;
      });
    }
  }

  Future<void> _loadStudyRooms() async {
    if (mounted) {
      setState(() {
        _loadingStudyRooms = true;
        _studyRoomsError = null;
      });
    }
    try {
      final loader =
          widget.teachingBuildingRoomsLoader ??
          () async {
            final client = await ref.read(thuKitClientProvider.future);
            return ThuKitFailure.guard(
              () => client.campusExtras.teachingBuildingRoomsOverview(),
            );
          };
      final data = await loader();
      if (!mounted) return;
      setState(() {
        _studyRooms = data;
        _loadingStudyRooms = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _studyRoomsError = error;
        _loadingStudyRooms = false;
      });
    }
  }

  Future<void> _loadArchive() async {
    if (mounted) {
      setState(() {
        _loadingArchive = true;
        _archiveError = null;
      });
    }
    try {
      final loader =
          widget.archiveDestinationLoader ??
          () async {
            final client = await ref.read(thuKitClientProvider.future);
            return ThuKitFailure.guard(
              () => client.campusExtras.archiveDestinationOverview(),
            );
          };
      final data = await loader();
      if (!mounted) return;
      setState(() {
        _archive = data;
        _loadingArchive = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _archiveError = error;
        _loadingArchive = false;
      });
    }
  }

  Future<void> _openUrl({
    required String title,
    required String url,
    String? subtitle,
  }) async {
    final trimmed = url.trim();
    if (trimmed.isEmpty) return;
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

  @override
  Widget build(BuildContext context) {
    final cards = <Widget>[
      if (_includes(CampusExtrasTopic.offCampusEresources))
        _buildExtrasCard(
          context,
          cardKey: const Key('campus_extras_eresources_card'),
          icon: Icons.public_rounded,
          title: '校外电子资源导航',
          loading: _loadingEresources,
          hasData: _eresources != null,
          error: _eresourcesError,
          onRetry: _loadEresources,
          child: _buildEresourcesContent(context, _eresources),
        ),
      if (_includes(CampusExtrasTopic.regulations))
        _buildExtrasCard(
          context,
          cardKey: const Key('campus_extras_regulations_card'),
          icon: Icons.gavel_rounded,
          title: '清华大学规章制度检索',
          loading: _loadingRegulations,
          hasData: _regulations != null,
          error: _regulationsError,
          onRetry: _loadRegulations,
          child: _buildRegulationsContent(context, _regulations),
        ),
      if (_includes(CampusExtrasTopic.studyRooms))
        _buildExtrasCard(
          context,
          cardKey: const Key('campus_extras_study_rooms_card'),
          icon: Icons.meeting_room_outlined,
          title: '教学楼研讨间概览',
          loading: _loadingStudyRooms,
          hasData: _studyRooms != null,
          error: _studyRoomsError,
          onRetry: _loadStudyRooms,
          child: _buildStudyRoomsContent(context, _studyRooms),
        ),
      if (_includes(CampusExtrasTopic.archive))
        _buildExtrasCard(
          context,
          cardKey: const Key('campus_extras_archive_card'),
          icon: Icons.folder_shared_outlined,
          title: '人事档案去向查询',
          loading: _loadingArchive,
          hasData: _archive != null,
          error: _archiveError,
          onRetry: _loadArchive,
          child: _buildArchiveContent(context, _archive),
        ),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < cards.length; i++) ...[
          if (i > 0) const SizedBox(height: 12),
          cards[i],
        ],
      ],
    );
  }

  Widget _buildExtrasCard(
    BuildContext context, {
    required Key cardKey,
    required IconData icon,
    required String title,
    required bool loading,
    required bool hasData,
    required Object? error,
    required Future<void> Function() onRetry,
    required Widget child,
  }) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return ThudoSurface(
      key: cardKey,
      leadingAccentColor: scheme.primary,
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 18, color: scheme.primary),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  title,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          ThudoFixedProgressSlot(
            active: loading && hasData,
            borderRadius: BorderRadius.circular(999),
          ),
          const SizedBox(height: 4),
          if (loading && !hasData)
            const ThudoListSkeleton(itemCount: 3, dense: true)
          else if (error != null && !hasData)
            _ExtraCompactError(
              text: '加载失败：${thuKitErrorMessage(error)}',
              onRetry: onRetry,
            )
          else
            child,
        ],
      ),
    );
  }

  Widget _buildEresourcesContent(
    BuildContext context,
    Map<String, dynamic>? data,
  ) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final categories = _extraStringList(data?['categories']);
    final items = _extraMapList(data?['items']);
    final sourceUrl = _extraStr(data?['source_url']);
    if (categories.isEmpty && items.isEmpty) {
      return const _ExtraCompactStatus(text: '暂无校外电子资源条目');
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (categories.isNotEmpty) ...[
          Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final cat in categories)
                _ExtraPillTag(label: cat, highlighted: false),
            ],
          ),
          const SizedBox(height: 8),
        ],
        for (final item in items) ...[
          Builder(
            builder: (context) {
              final name = _extraStr(item['name']) ?? '电子资源';
              final url = _extraStr(item['url']) ?? sourceUrl ?? '';
              final meta = [
                if (_extraStr(item['category']) != null)
                  _extraStr(item['category'])!,
                if (_extraStr(item['access_type']) != null)
                  _extraStr(item['access_type'])!,
              ].join(' · ');
              final desc = _extraStr(item['description']);
              return Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: ThudoTappable(
                  onTap: url.isEmpty
                      ? null
                      : () => unawaited(
                          _openUrl(
                            title: name,
                            url: url,
                            subtitle: '校外电子资源导航',
                          ),
                        ),
                  child: Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: scheme.surfaceContainerHighest.withValues(
                        alpha: 0.35,
                      ),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                name,
                                style: theme.textTheme.bodyMedium?.copyWith(
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                            if (url.isNotEmpty)
                              Icon(
                                Icons.open_in_new_rounded,
                                size: 15,
                                color: scheme.onSurfaceVariant,
                              ),
                          ],
                        ),
                        if (meta.isNotEmpty) ...[
                          const SizedBox(height: 2),
                          Text(
                            meta,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                        if (desc != null) ...[
                          const SizedBox(height: 4),
                          Text(
                            desc,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodySmall,
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        ],
      ],
    );
  }

  Widget _buildRegulationsContent(
    BuildContext context,
    Map<String, dynamic>? data,
  ) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final categories = _extraMapList(data?['categories']);
    final notices = _extraMapList(data?['notices']);
    final sourceUrl = _extraStr(data?['source_url']);
    final requiresSso = data?['requires_sso'] == true;
    if (categories.isEmpty && notices.isEmpty) {
      return const _ExtraCompactStatus(text: '暂无规章制度分类与公告');
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (requiresSso) ...[
          const _ExtraPillTag(label: '需校内统一身份认证', highlighted: true),
          const SizedBox(height: 8),
        ],
        if (categories.isNotEmpty) ...[
          Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final cat in categories)
                _ExtraPillTag(
                  label: cat['count'] != null
                      ? '${_extraStr(cat['name']) ?? '分类'} (${cat['count']})'
                      : (_extraStr(cat['name']) ?? '分类'),
                  highlighted: false,
                ),
            ],
          ),
          const SizedBox(height: 8),
        ],
        for (final notice in notices) ...[
          Builder(
            builder: (context) {
              final title = _extraStr(notice['title']) ?? '规章公告';
              final url = _extraStr(notice['url']) ?? sourceUrl ?? '';
              final meta = [
                if (_extraStr(notice['category']) != null)
                  _extraStr(notice['category'])!,
                if (_extraStr(notice['publish_date']) != null)
                  _extraStr(notice['publish_date'])!,
              ].join(' · ');
              return Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: ThudoTappable(
                  onTap: url.isEmpty
                      ? null
                      : () => unawaited(
                          _openUrl(
                            title: title,
                            url: url,
                            subtitle: '清华大学规章制度检索',
                          ),
                        ),
                  child: Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: scheme.surfaceContainerHighest.withValues(
                        alpha: 0.35,
                      ),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        if (meta.isNotEmpty) ...[
                          const SizedBox(height: 2),
                          Text(
                            meta,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        ],
      ],
    );
  }

  Widget _buildStudyRoomsContent(
    BuildContext context,
    Map<String, dynamic>? data,
  ) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final buildings = _extraMapList(data?['buildings']);
    final notices = _extraStringList(data?['notices']);
    if (buildings.isEmpty && notices.isEmpty) {
      return const _ExtraCompactStatus(text: '暂无教学楼研讨间概览数据');
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final notice in notices) ...[
          Text(
            '• $notice',
            style: theme.textTheme.bodySmall?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 4),
        ],
        if (notices.isNotEmpty && buildings.isNotEmpty)
          const SizedBox(height: 6),
        for (final b in buildings) ...[
          Builder(
            builder: (context) {
              final name = _extraStr(b['building_name']) ?? '教学楼';
              final avail = b['available_count'];
              final total = b['room_count'];
              final openHours = _extraStr(b['open_hours']);
              final countLabel = (avail != null && total != null)
                  ? '可用 $avail / $total 间'
                  : (total != null ? '共 $total 间' : null);
              return Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: ThudoTappable(
                  onTap: () => unawaited(
                    Navigator.of(context).push<void>(
                      MaterialPageRoute<void>(
                        builder: (_) => TeachingStudyRoomPage(
                          initialBuildingName: name,
                        ),
                      ),
                    ),
                  ),
                  child: Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: scheme.surfaceContainerHighest.withValues(
                        alpha: 0.35,
                      ),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                name,
                                style: theme.textTheme.bodyMedium?.copyWith(
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              if (countLabel != null || openHours != null) ...[
                                const SizedBox(height: 2),
                                Text(
                                  [?countLabel, ?openHours].join(' · '),
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: scheme.onSurfaceVariant,
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                        Icon(
                          Icons.chevron_right_rounded,
                          size: 18,
                          color: scheme.onSurfaceVariant,
                        ),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        ],
      ],
    );
  }

  Widget _buildArchiveContent(
    BuildContext context,
    Map<String, dynamic>? data,
  ) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final heading = _extraStr(data?['heading']);
    final subtitle = _extraStr(data?['subtitle']);
    final fields = _extraMapList(data?['query_fields']);
    final notices = _extraStringList(data?['notices']);
    final sourceUrl = _extraStr(data?['source_url']);
    if (heading == null && fields.isEmpty && notices.isEmpty) {
      return const _ExtraCompactStatus(text: '暂无档案去向查询信息');
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (heading != null) ...[
          Text(
            heading,
            style: theme.textTheme.bodyMedium?.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 4),
        ],
        if (subtitle != null) ...[
          Text(
            subtitle,
            style: theme.textTheme.bodySmall?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 8),
        ],
        if (fields.isNotEmpty) ...[
          Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final f in fields)
                _ExtraPillTag(
                  label: f['required'] == true
                      ? '${_extraStr(f['name']) ?? '字段'}*'
                      : (_extraStr(f['name']) ?? '字段'),
                  highlighted: f['required'] == true,
                ),
            ],
          ),
          const SizedBox(height: 8),
        ],
        for (final notice in notices) ...[
          Text(
            '• $notice',
            style: theme.textTheme.bodySmall?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 4),
        ],
        if (sourceUrl != null) ...[
          const SizedBox(height: 6),
          Align(
            alignment: Alignment.centerLeft,
            child: ThudoButton(
              variant: FButtonVariant.outline,
              size: FButtonSizeVariant.sm,
              mainAxisSize: MainAxisSize.min,
              prefix: const Icon(Icons.open_in_new_rounded, size: 15),
              onPress: () => unawaited(
                _openUrl(
                  title: heading ?? '人事档案去向查询',
                  url: sourceUrl,
                  subtitle: '清华大学档案馆',
                ),
              ),
              child: const Text('前往官方档案查询'),
            ),
          ),
        ],
      ],
    );
  }
}

String? _extraStr(Object? raw) {
  if (raw == null) return null;
  final s = raw.toString().trim();
  return s.isEmpty ? null : s;
}

List<Map<String, dynamic>> _extraMapList(Object? raw) {
  if (raw is! List) return const [];
  return raw
      .whereType<Map>()
      .map((item) => item.map((k, v) => MapEntry(k.toString(), v)))
      .toList(growable: false);
}

List<String> _extraStringList(Object? raw) {
  if (raw is! List) return const [];
  return raw
      .map((e) => e?.toString().trim() ?? '')
      .where((s) => s.isNotEmpty)
      .toList(growable: false);
}

String _stripHtmlTags(String html) {
  if (html.isEmpty) return '';
  return html
      .replaceAll(RegExp(r'<[^>]*>'), ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
}


abstract interface class _CourseSelectionGateway {
  Future<_CourseSelectionSelectedResult> loadCourseSelectionSelected({
    String? term,
  });

  Future<_CourseSelectionSelectedResult> loadCourseSelectionWishList({
    String? term,
  });

  Future<_CourseCatalogSearchResult> searchCourseCatalog({
    required String query,
    String? term,
  });
}

abstract interface class _DiscoverLibGateway {
  Future<_DiscoverLibLoansResult> loadDiscoverLibMyLoans();

  Future<_DiscoverLibLoansResult> loadDiscoverLoanHistory({
    required int offset,
    required int bulk,
  });

  Future<_DiscoverAccountCountersResult> loadDiscoverAccountCounters();

  Future<_DiscoverHoldsResult> loadDiscoverHolds();

  Future<_DiscoverFinesResult> loadDiscoverFines();

  Future<_DiscoverLibRenewResult> renewDiscoverLibLoans({
    required List<String> loanIds,
  });

  Future<_DiscoverCancelHoldResult> cancelDiscoverHold({
    required String requestId,
  });
}

class _SelectedCourseRecord {
  const _SelectedCourseRecord({
    required this.stage,
    required this.courseCode,
    required this.courseSequence,
    required this.courseName,
    this.credits,
    this.instructor,
    this.scheduleText,
    this.location,
    this.department,
    this.courseCategory,
    this.priorityTier,
    required this.status,
    this.remark,
  });

  final String stage;
  final String courseCode;
  final String courseSequence;
  final String courseName;
  final double? credits;
  final String? instructor;
  final String? scheduleText;
  final String? location;
  final String? department;
  final String? courseCategory;
  final String? priorityTier;
  final String status;
  final String? remark;
}

class _CourseSelectionSelectedResult {
  const _CourseSelectionSelectedResult({
    required this.term,
    required this.stage,
    required this.courses,
    required this.generatedAt,
    required this.source,
    required this.status,
    this.error,
  });

  final String term;
  final String stage;
  final List<_SelectedCourseRecord> courses;
  final String generatedAt;
  final String source;
  final String status;
  final String? error;
}

class _CourseCatalogEntry {
  const _CourseCatalogEntry({
    required this.stage,
    required this.courseCode,
    required this.courseSequence,
    required this.courseName,
    this.credits,
    this.department,
    this.instructor,
    this.capacity,
    this.enrolledCount,
    this.remainingSeats,
    this.scheduleText,
    this.courseCategory,
    this.remark,
  });

  final String stage;
  final String courseCode;
  final String courseSequence;
  final String courseName;
  final double? credits;
  final String? department;
  final String? instructor;
  final int? capacity;
  final int? enrolledCount;
  final int? remainingSeats;
  final String? scheduleText;
  final String? courseCategory;
  final String? remark;
}

class _CourseCatalogSearchResult {
  const _CourseCatalogSearchResult({
    required this.term,
    required this.stage,
    required this.query,
    required this.entries,
    required this.generatedAt,
    required this.source,
    required this.status,
    this.error,
  });

  final String term;
  final String stage;
  final String query;
  final List<_CourseCatalogEntry> entries;
  final String generatedAt;
  final String source;
  final String status;
  final String? error;
}

class _DiscoverAccountCountersResult {
  const _DiscoverAccountCountersResult({
    required this.loans,
    required this.requests,
    required this.fines,
    required this.generatedAt,
    required this.source,
    required this.status,
    this.error,
  });

  final BigInt loans;
  final BigInt requests;
  final BigInt fines;
  final String generatedAt;
  final String source;
  final String status;
  final String? error;
}

class _DiscoverLibLoanRecord {
  const _DiscoverLibLoanRecord({
    required this.loanId,
    required this.title,
    this.author,
    this.loanDate,
    this.dueDate,
    this.dueHour,
    this.returnTime,
    this.location,
    this.callNumber,
    required this.renewable,
    this.renewed,
    this.loanStatus,
    this.barcode,
    this.mmsId,
  });

  final String loanId;
  final String title;
  final String? author;
  final String? loanDate;
  final String? dueDate;
  final String? dueHour;
  final String? returnTime;
  final String? location;
  final String? callNumber;
  final bool renewable;
  final bool? renewed;
  final String? loanStatus;
  final String? barcode;
  final String? mmsId;
}

class _DiscoverLibLoansResult {
  const _DiscoverLibLoansResult({
    required this.loans,
    required this.hasMore,
    required this.offset,
    required this.bulk,
    required this.generatedAt,
    required this.source,
    required this.status,
    this.error,
  });

  final List<_DiscoverLibLoanRecord> loans;
  final bool hasMore;
  final int offset;
  final int bulk;
  final String generatedAt;
  final String source;
  final String status;
  final String? error;
}

class _DiscoverHoldRecord {
  const _DiscoverHoldRecord({
    required this.requestId,
    required this.title,
    this.author,
    this.requestDate,
    this.holdStatus,
    this.pickupLocation,
    this.institutionName,
  });

  final String requestId;
  final String title;
  final String? author;
  final String? requestDate;
  final String? holdStatus;
  final String? pickupLocation;
  final String? institutionName;
}

class _DiscoverHoldsResult {
  const _DiscoverHoldsResult({
    required this.holds,
    required this.generatedAt,
    required this.source,
    required this.status,
    this.error,
  });

  final List<_DiscoverHoldRecord> holds;
  final String generatedAt;
  final String source;
  final String status;
  final String? error;
}

class _DiscoverFineRecord {
  const _DiscoverFineRecord({
    required this.fineId,
    this.title,
    this.description,
    this.fineDate,
    this.fineStatus,
    required this.amount,
    this.institutionName,
  });

  final String fineId;
  final String? title;
  final String? description;
  final String? fineDate;
  final String? fineStatus;
  final String amount;
  final String? institutionName;
}

class _DiscoverFinesResult {
  const _DiscoverFinesResult({
    required this.fines,
    required this.generatedAt,
    required this.source,
    required this.status,
    this.error,
  });

  final List<_DiscoverFineRecord> fines;
  final String generatedAt;
  final String source;
  final String status;
  final String? error;
}

class _DiscoverLibRenewItem {
  const _DiscoverLibRenewItem({
    required this.loanId,
    required this.renewed,
    this.newDueDate,
    this.loanStatus,
    this.message,
  });

  final String loanId;
  final bool renewed;
  final String? newDueDate;
  final String? loanStatus;
  final String? message;
}

class _DiscoverLibRenewResult {
  const _DiscoverLibRenewResult({
    required this.renewedCount,
    required this.failedCount,
    required this.items,
    required this.generatedAt,
    required this.source,
    required this.status,
    this.error,
  });

  final BigInt renewedCount;
  final BigInt failedCount;
  final List<_DiscoverLibRenewItem> items;
  final String generatedAt;
  final String source;
  final String status;
  final String? error;
}

class _DiscoverCancelHoldResult {
  const _DiscoverCancelHoldResult({
    required this.requestId,
    required this.cancelled,
    required this.generatedAt,
    required this.source,
    required this.status,
    this.error,
  });

  final String requestId;
  final bool cancelled;
  final String generatedAt;
  final String source;
  final String status;
  final String? error;
}

/// Duck-typed adapter for legacy injected test doubles on [CourseSelectionReadDialog].
class _DynamicCourseSelectionGateway implements _CourseSelectionGateway {
  const _DynamicCourseSelectionGateway(this._raw);

  final dynamic _raw;

  _CourseSelectionSelectedResult _mapSelected(dynamic res) =>
      _CourseSelectionSelectedResult(
        term: res.term as String,
        stage: res.stage as String,
        courses: [
          for (final dynamic c in res.courses as Iterable)
            _SelectedCourseRecord(
              stage: c.stage as String,
              courseCode: c.courseCode as String,
              courseSequence: c.courseSequence as String,
              courseName: c.courseName as String,
              credits: c.credits as double?,
              instructor: c.instructor as String?,
              scheduleText: c.scheduleText as String?,
              location: c.location as String?,
              department: c.department as String?,
              courseCategory: c.courseCategory as String?,
              priorityTier: c.priorityTier as String?,
              status: c.status as String,
              remark: c.remark as String?,
            ),
        ],
        generatedAt: res.generatedAt as String,
        source: res.source as String,
        status: res.status as String,
        error: res.error as String?,
      );

  @override
  Future<_CourseSelectionSelectedResult> loadCourseSelectionSelected({
    String? term,
  }) async =>
      _mapSelected(await _raw.loadCourseSelectionSelected(term: term));

  @override
  Future<_CourseSelectionSelectedResult> loadCourseSelectionWishList({
    String? term,
  }) async =>
      _mapSelected(await _raw.loadCourseSelectionWishList(term: term));

  @override
  Future<_CourseCatalogSearchResult> searchCourseCatalog({
    required String query,
    String? term,
  }) async {
    final dynamic res = await _raw.searchCourseCatalog(
      query: query,
      term: term,
    );
    return _CourseCatalogSearchResult(
      term: res.term as String,
      stage: res.stage as String,
      query: res.query as String,
      entries: [
        for (final dynamic e in res.entries as Iterable)
          _CourseCatalogEntry(
            stage: e.stage as String,
            courseCode: e.courseCode as String,
            courseSequence: e.courseSequence as String,
            courseName: e.courseName as String,
            credits: e.credits as double?,
            department: e.department as String?,
            instructor: e.instructor as String?,
            capacity: e.capacity as int?,
            enrolledCount: e.enrolledCount as int?,
            remainingSeats: e.remainingSeats as int?,
            scheduleText: e.scheduleText as String?,
            courseCategory: e.courseCategory as String?,
            remark: e.remark as String?,
          ),
      ],
      generatedAt: res.generatedAt as String,
      source: res.source as String,
      status: res.status as String,
      error: res.error as String?,
    );
  }
}

/// Duck-typed adapter for legacy injected test doubles on [DiscoverLibraryAccountDialog].
class _DynamicDiscoverLibGateway implements _DiscoverLibGateway {
  const _DynamicDiscoverLibGateway(this._raw);

  final dynamic _raw;

  _DiscoverLibLoansResult _mapLoans(dynamic res) => _DiscoverLibLoansResult(
    loans: [
      for (final dynamic l in res.loans as Iterable)
        _DiscoverLibLoanRecord(
          loanId: l.loanId as String,
          title: l.title as String,
          author: l.author as String?,
          loanDate: l.loanDate as String?,
          dueDate: l.dueDate as String?,
          dueHour: l.dueHour as String?,
          returnTime: l.returnTime as String?,
          location: l.location as String?,
          callNumber: l.callNumber as String?,
          renewable: l.renewable as bool,
          renewed: l.renewed as bool?,
          loanStatus: l.loanStatus as String?,
          barcode: l.barcode as String?,
          mmsId: l.mmsId as String?,
        ),
    ],
    hasMore: res.hasMore as bool,
    offset: res.offset as int,
    bulk: res.bulk as int,
    generatedAt: res.generatedAt as String,
    source: res.source as String,
    status: res.status as String,
    error: res.error as String?,
  );

  @override
  Future<_DiscoverLibLoansResult> loadDiscoverLibMyLoans() async =>
      _mapLoans(await _raw.loadDiscoverLibMyLoans());

  @override
  Future<_DiscoverLibLoansResult> loadDiscoverLoanHistory({
    required int offset,
    required int bulk,
  }) async =>
      _mapLoans(await _raw.loadDiscoverLoanHistory(offset: offset, bulk: bulk));

  @override
  Future<_DiscoverAccountCountersResult> loadDiscoverAccountCounters() async {
    final dynamic res = await _raw.loadDiscoverAccountCounters();
    return _DiscoverAccountCountersResult(
      loans: _exBigInt(res.loans),
      requests: _exBigInt(res.requests),
      fines: _exBigInt(res.fines),
      generatedAt: res.generatedAt as String,
      source: res.source as String,
      status: res.status as String,
      error: res.error as String?,
    );
  }

  @override
  Future<_DiscoverHoldsResult> loadDiscoverHolds() async {
    final dynamic res = await _raw.loadDiscoverHolds();
    return _DiscoverHoldsResult(
      holds: [
        for (final dynamic h in res.holds as Iterable)
          _DiscoverHoldRecord(
            requestId: h.requestId as String,
            title: h.title as String,
            author: h.author as String?,
            requestDate: h.requestDate as String?,
            holdStatus: h.holdStatus as String?,
            pickupLocation: h.pickupLocation as String?,
            institutionName: h.institutionName as String?,
          ),
      ],
      generatedAt: res.generatedAt as String,
      source: res.source as String,
      status: res.status as String,
      error: res.error as String?,
    );
  }

  @override
  Future<_DiscoverFinesResult> loadDiscoverFines() async {
    final dynamic res = await _raw.loadDiscoverFines();
    return _DiscoverFinesResult(
      fines: [
        for (final dynamic f in res.fines as Iterable)
          _DiscoverFineRecord(
            fineId: f.fineId as String,
            title: f.title as String?,
            description: f.description as String?,
            fineDate: f.fineDate as String?,
            fineStatus: f.fineStatus as String?,
            amount: f.amount as String,
            institutionName: f.institutionName as String?,
          ),
      ],
      generatedAt: res.generatedAt as String,
      source: res.source as String,
      status: res.status as String,
      error: res.error as String?,
    );
  }

  @override
  Future<_DiscoverLibRenewResult> renewDiscoverLibLoans({
    required List<String> loanIds,
  }) async {
    final dynamic res = await _raw.renewDiscoverLibLoans(loanIds: loanIds);
    return _DiscoverLibRenewResult(
      renewedCount: _exBigInt(res.renewedCount),
      failedCount: _exBigInt(res.failedCount),
      items: [
        for (final dynamic i in res.items as Iterable)
          _DiscoverLibRenewItem(
            loanId: i.loanId as String,
            renewed: i.renewed as bool,
            newDueDate: i.newDueDate as String?,
            loanStatus: i.loanStatus as String?,
            message: i.message as String?,
          ),
      ],
      generatedAt: res.generatedAt as String,
      source: res.source as String,
      status: res.status as String,
      error: res.error as String?,
    );
  }

  @override
  Future<_DiscoverCancelHoldResult> cancelDiscoverHold({
    required String requestId,
  }) async {
    final dynamic res = await _raw.cancelDiscoverHold(requestId: requestId);
    return _DiscoverCancelHoldResult(
      requestId: res.requestId as String,
      cancelled: res.cancelled as bool,
      generatedAt: res.generatedAt as String,
      source: res.source as String,
      status: res.status as String,
      error: res.error as String?,
    );
  }
}


String _formatDiscoverMaterialType(String raw) {
  final lower = raw.trim().toLowerCase();
  return switch (lower) {
    'book' || 'books' => '图书',
    'article' || 'articles' => '文章',
    'journal' || 'journals' => '期刊',
    'dissertation' || 'dissertations' => '学位论文',
    'conference_proceeding' || 'conference_proceedings' => '会议论文',
    'audio_visual' || 'video' || 'videos' => '视听资料',
    'reference_entry' => '工具书',
    'text_resource' => '文本资源',
    '' => '',
    _ => raw.trim(),
  };
}

class _DiscoverScopeChip extends StatelessWidget {
  const _DiscoverScopeChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Material(
      color: selected
          ? scheme.primary.withValues(alpha: 0.16)
          : scheme.surfaceContainerHighest.withValues(alpha: 0.45),
      shape: StadiumBorder(
        side: BorderSide(
          color: selected
              ? scheme.primary.withValues(alpha: 0.6)
              : scheme.outlineVariant.withValues(alpha: 0.5),
        ),
      ),
      child: InkWell(
        onTap: onTap,
        customBorder: const StadiumBorder(),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
          child: Text(
            label,
            style: theme.textTheme.labelMedium?.copyWith(
              color: selected ? scheme.primary : scheme.onSurfaceVariant,
              fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
            ),
          ),
        ),
      ),
    );
  }
}

class _DiscoverSearchHitCard extends StatelessWidget {
  const _DiscoverSearchHitCard({
    required this.hit,
    required this.onTap,
  });

  final DiscoverSearchHitDto hit;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final tokens = ThudoThemeExtension.of(context);
    final typeLabel = _formatDiscoverMaterialType(hit.materialType);
    final location = hit.displayLocation;
    final extraHoldingsCount =
        hit.holdings.length > 1 ? hit.holdings.length - 1 : 0;

    final accentColor = hit.isPhysicalAvailable
        ? tokens.success
        : hit.onlineAccess
        ? scheme.primary
        : hit.isPhysicalUnavailable
        ? tokens.warning
        : scheme.primary;

    return ThudoSurface(
      padding: EdgeInsets.zero,
      leadingAccentColor: accentColor,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Text(
                      hit.title,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Wrap(
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 5,
                    runSpacing: 4,
                    children: [
                      if (hit.isPhysicalAvailable)
                        const ThudoStatusPill(
                          label: '在架',
                          tone: ThudoStatusTone.success,
                          compact: true,
                        )
                      else if (hit.isPhysicalUnavailable)
                        const ThudoStatusPill(
                          label: '不可获取',
                          tone: ThudoStatusTone.warning,
                          compact: true,
                        ),
                      if (hit.onlineAccess)
                        const ThudoStatusPill(
                          label: '在线访问',
                          tone: ThudoStatusTone.primary,
                          compact: true,
                        ),
                      if (typeLabel.isNotEmpty)
                        ThudoStatusPill(
                          label: typeLabel,
                          tone: ThudoStatusTone.neutral,
                          compact: true,
                        ),
                    ],
                  ),
                ],
              ),
              if (hit.author.isNotEmpty ||
                  hit.publisher.isNotEmpty ||
                  hit.year.isNotEmpty) ...[
                const SizedBox(height: 4),
                Text(
                  [
                    if (hit.author.isNotEmpty) hit.author,
                    if (hit.publisher.isNotEmpty) hit.publisher,
                    if (hit.year.isNotEmpty) hit.year,
                  ].join(' · '),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ],
              if (location.isNotEmpty || hit.callNumber.isNotEmpty) ...[
                const SizedBox(height: 6),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Icon(
                      Icons.location_on_outlined,
                      size: 14,
                      color: accentColor,
                    ),
                    const SizedBox(width: 4),
                    Expanded(
                      child: Wrap(
                        spacing: 6,
                        runSpacing: 4,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          if (location.isNotEmpty)
                            Text(
                              location,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: scheme.onSurface,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          if (hit.callNumber.isNotEmpty)
                            ThudoStatusPill(
                              label: hit.callNumber,
                              tone: ThudoStatusTone.neutral,
                              compact: true,
                            ),
                          if (extraHoldingsCount > 0)
                            Text(
                              '等 ${hit.holdings.length} 处馆藏',
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: scheme.primary,
                              ),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 4),
                    Icon(
                      Icons.chevron_right_rounded,
                      size: 18,
                      color: scheme.onSurfaceVariant,
                    ),
                  ],
                ),
              ] else ...[
                const SizedBox(height: 4),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    Text(
                      hit.onlineAccess && !hit.hasPhysicalHoldingsLookup
                          ? '在线访问与详情'
                          : '查看馆藏与复本',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: scheme.primary,
                      ),
                    ),
                    Icon(
                      Icons.chevron_right_rounded,
                      size: 16,
                      color: scheme.primary,
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _DiscoverBookHoldingsSheet extends StatefulWidget {
  const _DiscoverBookHoldingsSheet({
    required this.hit,
    required this.repository,
  });

  final DiscoverSearchHitDto hit;
  final ThukitExtraServicesRepository repository;

  @override
  State<_DiscoverBookHoldingsSheet> createState() =>
      _DiscoverBookHoldingsSheetState();
}

class _DiscoverBookHoldingsSheetState
    extends State<_DiscoverBookHoldingsSheet> {
  AlmaHoldingsReportDto? _report;
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    unawaited(_loadHoldings());
  }

  Future<void> _loadHoldings({bool forceRefresh = false}) async {
    final target = widget.hit.almaLookupTarget.trim();
    if (target.isEmpty) {
      if (mounted) {
        setState(() {
          _loading = false;
          _error = null;
        });
      }
      return;
    }
    if (mounted) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final res = await widget.repository.fetchDiscoverLibAlmaHoldingsWithPolicy(
        target,
        policy: forceRefresh
            ? ExtraReadPolicy.refresh
            : ExtraReadPolicy.preferFreshCache,
      );
      if (!mounted) return;
      setState(() {
        _report = res?.data;
        _loading = false;
      });
    } on Object catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = thuKitErrorMessage(error);
      });
    }
  }

  Future<void> _copyCallNumber(String callNumber) async {
    final clean = callNumber.trim();
    if (clean.isEmpty) return;
    await Clipboard.setData(ClipboardData(text: clean));
    if (!mounted) return;
    showThudoToast(context, '已复制索书号：$clean');
  }

  Future<void> _openInWebView(String url, {String? subtitle}) async {
    final clean = url.trim();
    if (clean.isEmpty) return;
    await openAuthenticatedWebView(
      context,
      title: widget.hit.title,
      url: clean,
      subtitle: subtitle,
    );
  }

  Future<void> _showShelfMap(String title, String mapUrl) async {
    final cleanUrl = mapUrl.trim();
    if (cleanUrl.isEmpty) return;
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        fullscreenDialog: true,
        builder: (_) => _DiscoverShelfMapViewerPage(
          title: title.isNotEmpty ? '$title · 馆藏布局图' : '馆藏布局图',
          mapUrl: cleanUrl,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final tokens = ThudoThemeExtension.of(context);
    final hit = widget.hit;
    final report = _report;
    final items = report?.items ?? const <AlmaHoldingCopyDto>[];
    final onlineLinks = hit.effectiveOnlineLinks;
    final detailUrl = hit.detailUrl.trim();
    final hasPhysicalLookup = hit.hasPhysicalHoldingsLookup;

    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.82,
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          hit.title,
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        if (hit.author.isNotEmpty ||
                            hit.publisher.isNotEmpty ||
                            hit.year.isNotEmpty) ...[
                          const SizedBox(height: 4),
                          Text(
                            [
                              if (hit.author.isNotEmpty) hit.author,
                              if (hit.publisher.isNotEmpty) hit.publisher,
                              if (hit.year.isNotEmpty) hit.year,
                            ].join(' · '),
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  if (hasPhysicalLookup)
                    ThudoIconButton(
                      tooltip: '刷新实时复本',
                      onPressed: _loading
                          ? null
                          : () => unawaited(_loadHoldings(forceRefresh: true)),
                      icon: const Icon(Icons.refresh_rounded, size: 18),
                    ),
                ],
              ),
              const SizedBox(height: 10),
              Wrap(
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 6,
                runSpacing: 6,
                children: [
                  if (report != null && items.isNotEmpty) ...[
                    ThudoStatusPill(
                      label: '共 ${report.totalCopies} 本',
                      tone: ThudoStatusTone.primary,
                      compact: true,
                    ),
                    ThudoStatusPill(
                      label: '${report.availableCopies} 本在架',
                      tone: report.availableCopies > 0
                          ? ThudoStatusTone.success
                          : ThudoStatusTone.warning,
                      compact: true,
                    ),
                    if (report.requestsCount > 0)
                      ThudoStatusPill(
                        label: '${report.requestsCount} 个预约',
                        tone: ThudoStatusTone.warning,
                        compact: true,
                      ),
                  ],
                  if (hit.onlineAccess)
                    const ThudoStatusPill(
                      label: '支持在线访问',
                      tone: ThudoStatusTone.primary,
                      compact: true,
                    ),
                  if (hit.callNumber.isNotEmpty)
                    InkWell(
                      onTap: () => unawaited(_copyCallNumber(hit.callNumber)),
                      borderRadius: BorderRadius.circular(999),
                      child: ThudoStatusPill(
                        icon: Icons.copy_rounded,
                        label: '索书号 ${hit.callNumber}',
                        tone: ThudoStatusTone.neutral,
                        compact: true,
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 12),
              Flexible(
                child: SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (onlineLinks.isNotEmpty) ...[
                        for (var i = 0; i < onlineLinks.length; i++) ...[
                          if (i > 0) const SizedBox(height: 8),
                          ThudoSurface(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 10,
                            ),
                            leadingAccentColor: scheme.primary,
                            child: Row(
                              children: [
                                Icon(
                                  Icons.public_rounded,
                                  size: 18,
                                  color: scheme.primary,
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        onlineLinks[i].label,
                                        style: theme.textTheme.titleSmall
                                            ?.copyWith(
                                              fontWeight: FontWeight.w600,
                                            ),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        Uri.tryParse(onlineLinks[i].url)
                                                ?.host ??
                                            onlineLinks[i].url,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: theme.textTheme.bodySmall
                                            ?.copyWith(
                                              color: scheme.onSurfaceVariant,
                                            ),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 8),
                                ThudoButton(
                                  variant: i == 0
                                      ? FButtonVariant.primary
                                      : FButtonVariant.outline,
                                  size: FButtonSizeVariant.sm,
                                  mainAxisSize: MainAxisSize.min,
                                  onPress: () => unawaited(
                                    _openInWebView(
                                      onlineLinks[i].url,
                                      subtitle: onlineLinks[i].label,
                                    ),
                                  ),
                                  prefix: const Icon(
                                    Icons.open_in_new_rounded,
                                    size: 14,
                                  ),
                                  child: const Text('打开'),
                                ),
                              ],
                            ),
                          ),
                        ],
                        if (hasPhysicalLookup || hit.holdings.isNotEmpty)
                          const SizedBox(height: 12),
                      ],
                      if (_loading)
                        const Padding(
                          padding: EdgeInsets.symmetric(vertical: 20),
                          child: _ExtraCompactStatus(
                            loading: true,
                            text: '正在查询各馆藏地实时复本与在架数量…',
                          ),
                        )
                      else if (_error != null && items.isEmpty) ...[
                        _ExtraCompactError(
                          text: '实时复本查询失败：$_error',
                          onRetry: () =>
                              unawaited(_loadHoldings(forceRefresh: true)),
                        ),
                        if (hit.holdings.isNotEmpty) ...[
                          const SizedBox(height: 10),
                          for (final h in hit.holdings) ...[
                            ThudoSurface(
                              padding: const EdgeInsets.all(10),
                              leadingAccentColor: h.isAvailable
                                  ? tokens.success
                                  : tokens.warning,
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      [
                                        h.displayLocation,
                                        if (h.callNumber.isNotEmpty) h.callNumber,
                                      ].join(' · '),
                                      style: theme.textTheme.bodySmall,
                                    ),
                                  ),
                                  ThudoStatusPill(
                                    label: h.isAvailable ? '在架' : '不可获取',
                                    tone: h.isAvailable
                                        ? ThudoStatusTone.success
                                        : ThudoStatusTone.warning,
                                    compact: true,
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 6),
                          ],
                        ],
                      ] else if (items.isEmpty) ...[
                        if (onlineLinks.isEmpty)
                          _ExtraCompactStatus(
                            text: hit.onlineAccess
                                ? '该条目为在线电子资源，可前往水木搜索详情页获取全文'
                                : '未查询到纸本馆藏复本信息',
                          ),
                      ] else
                        for (var i = 0; i < items.length; i++) ...[
                          if (i > 0) const SizedBox(height: 8),
                          ThudoSurface(
                            padding: const EdgeInsets.all(12),
                            leadingAccentColor:
                                (items[i].availableCopies ?? 0) > 0
                                ? tokens.success
                                : tokens.warning,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Expanded(
                                      child: Text(
                                        [
                                          if (items[i].libraryName.isNotEmpty)
                                            items[i].libraryName,
                                          if (items[i].locationName.isNotEmpty &&
                                              items[i].locationName !=
                                                  items[i].libraryName)
                                            items[i].locationName,
                                        ].join(' · '),
                                        style: theme.textTheme.titleSmall
                                            ?.copyWith(
                                              fontWeight: FontWeight.w600,
                                            ),
                                      ),
                                    ),
                                    if (items[i].mapUrl.isNotEmpty) ...[
                                      const SizedBox(width: 8),
                                      ThudoButton(
                                        variant: FButtonVariant.outline,
                                        size: FButtonSizeVariant.sm,
                                        mainAxisSize: MainAxisSize.min,
                                        onPress: () => unawaited(
                                          _showShelfMap(
                                            items[i].locationName,
                                            items[i].mapUrl,
                                          ),
                                        ),
                                        prefix: const Icon(
                                          Icons.map_outlined,
                                          size: 14,
                                        ),
                                        child: const Text('布局图'),
                                      ),
                                    ],
                                  ],
                                ),
                                const SizedBox(height: 6),
                                Wrap(
                                  spacing: 6,
                                  runSpacing: 4,
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  children: [
                                    if (items[i].callNumber.isNotEmpty)
                                      InkWell(
                                        onTap: () => unawaited(
                                          _copyCallNumber(items[i].callNumber),
                                        ),
                                        borderRadius: BorderRadius.circular(
                                          999,
                                        ),
                                        child: ThudoStatusPill(
                                          icon: Icons.copy_rounded,
                                          label: items[i].callNumber,
                                          tone: ThudoStatusTone.neutral,
                                          compact: true,
                                        ),
                                      ),
                                    if (items[i].availabilityText.isNotEmpty)
                                      ThudoStatusPill(
                                        label: items[i].availabilityText
                                            .replaceAll('(', '')
                                            .replaceAll(')', ''),
                                        tone:
                                            (items[i].availableCopies ?? 0) > 0
                                            ? ThudoStatusTone.success
                                            : ThudoStatusTone.warning,
                                        compact: true,
                                      ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ],
                      if (detailUrl.isNotEmpty) ...[
                        const SizedBox(height: 12),
                        ThudoButton(
                          variant: FButtonVariant.outline,
                          size: FButtonSizeVariant.sm,
                          onPress: () => unawaited(
                            _openInWebView(
                              detailUrl,
                              subtitle: '水木搜索详情页',
                            ),
                          ),
                          prefix: const Icon(
                            Icons.open_in_browser_rounded,
                            size: 16,
                          ),
                          child: const Text('在水木搜索中查看完整详情'),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DiscoverShelfMapViewerPage extends StatefulWidget {
  const _DiscoverShelfMapViewerPage({
    required this.title,
    required this.mapUrl,
  });

  final String title;
  final String mapUrl;

  @override
  State<_DiscoverShelfMapViewerPage> createState() =>
      _DiscoverShelfMapViewerPageState();
}

class _DiscoverShelfMapViewerPageState
    extends State<_DiscoverShelfMapViewerPage> {
  final TransformationController _transformCtrl = TransformationController();
  Offset? _doubleTapLocalPosition;
  double _currentScale = 1.0;

  @override
  void initState() {
    super.initState();
    _transformCtrl.addListener(_onTransformChanged);
  }

  @override
  void dispose() {
    _transformCtrl.removeListener(_onTransformChanged);
    _transformCtrl.dispose();
    super.dispose();
  }

  void _onTransformChanged() {
    final scale = _transformCtrl.value.getMaxScaleOnAxis();
    if ((scale - _currentScale).abs() >= 0.02 && mounted) {
      setState(() => _currentScale = scale);
    }
  }

  void _setScale(double targetScale, {Size? viewportSize, Offset? focalPoint}) {
    final clamped = targetScale.clamp(0.5, 8.0);
    if ((clamped - 1.0).abs() < 0.01) {
      _transformCtrl.value = Matrix4.identity();
      return;
    }
    final size = viewportSize ?? MediaQuery.sizeOf(context);
    final anchor = focalPoint ?? Offset(size.width / 2, size.height / 2);
    final tx = anchor.dx * (1 - clamped);
    final ty = anchor.dy * (1 - clamped);
    _transformCtrl.value = Matrix4.identity()
      ..translateByDouble(tx, ty, 0, 1)
      ..scaleByDouble(clamped, clamped, 1, 1);
  }

  void _handleDoubleTap(Size viewportSize) {
    if (_currentScale > 1.25) {
      _setScale(1.0, viewportSize: viewportSize);
    } else {
      _setScale(
        2.8,
        viewportSize: viewportSize,
        focalPoint: _doubleTapLocalPosition,
      );
    }
  }

  Future<void> _openInWebView() async {
    await openAuthenticatedWebView(
      context,
      title: widget.title,
      url: widget.mapUrl,
      subtitle: '馆藏布局图',
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black87,
        foregroundColor: Colors.white,
        elevation: 0,
        title: Text(
          widget.title,
          style: theme.textTheme.titleSmall?.copyWith(
            color: Colors.white,
            fontWeight: FontWeight.w600,
          ),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        actions: [
          IconButton(
            tooltip: '在 WebView 中打开',
            onPressed: () => unawaited(_openInWebView()),
            icon: const Icon(Icons.open_in_new_rounded, size: 20),
          ),
        ],
      ),
      body: LayoutBuilder(
        builder: (context, constraints) {
          final viewportSize = constraints.biggest;
          return Stack(
            children: [
              Positioned.fill(
                child: GestureDetector(
                  onDoubleTapDown: (details) =>
                      _doubleTapLocalPosition = details.localPosition,
                  onDoubleTap: () => _handleDoubleTap(viewportSize),
                  child: InteractiveViewer(
                    transformationController: _transformCtrl,
                    minScale: 0.5,
                    maxScale: 8.0,
                    boundaryMargin: const EdgeInsets.all(240),
                    child: SizedBox(
                      width: viewportSize.width,
                      height: viewportSize.height,
                      child: Center(
                        child: Container(
                          color: Colors.white,
                          child: Image.network(
                            widget.mapUrl,
                            width: viewportSize.width,
                            height: viewportSize.height,
                            fit: BoxFit.contain,
                            loadingBuilder: (context, child, loadingProgress) {
                              if (loadingProgress == null) return child;
                              final expected =
                                  loadingProgress.expectedTotalBytes;
                              final loaded =
                                  loadingProgress.cumulativeBytesLoaded;
                              return SizedBox(
                                width: viewportSize.width,
                                height: viewportSize.height,
                                child: ColoredBox(
                                  color: Colors.black,
                                  child: Center(
                                    child: CircularProgressIndicator(
                                      value: expected != null && expected > 0
                                          ? loaded / expected
                                          : null,
                                    ),
                                  ),
                                ),
                              );
                            },
                            errorBuilder: (_, _, _) => ColoredBox(
                              color: Colors.black,
                              child: Center(
                                child: Padding(
                                  padding: const EdgeInsets.all(24),
                                  child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      const Icon(
                                        Icons.broken_image_outlined,
                                        color: Colors.white70,
                                        size: 40,
                                      ),
                                      const SizedBox(height: 12),
                                      const Text(
                                        '布局图加载失败',
                                        style: TextStyle(color: Colors.white),
                                      ),
                                      const SizedBox(height: 12),
                                      ThudoButton(
                                        variant: FButtonVariant.outline,
                                        size: FButtonSizeVariant.sm,
                                        mainAxisSize: MainAxisSize.min,
                                        onPress: () =>
                                            unawaited(_openInWebView()),
                                        prefix: const Icon(
                                          Icons.open_in_new_rounded,
                                          size: 14,
                                        ),
                                        child: const Text('在 WebView 中打开'),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              Positioned(
                left: 0,
                right: 0,
                bottom: 20,
                child: SafeArea(
                  top: false,
                  child: Center(
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: scheme.surface.withValues(alpha: 0.92),
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(
                          color: scheme.outlineVariant.withValues(alpha: 0.6),
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          IconButton(
                            tooltip: '缩小',
                            visualDensity: VisualDensity.compact,
                            onPressed: () => _setScale(
                              _currentScale / 1.5,
                              viewportSize: viewportSize,
                            ),
                            icon: const Icon(Icons.zoom_out_rounded, size: 20),
                          ),
                          InkWell(
                            onTap: () =>
                                _setScale(1.0, viewportSize: viewportSize),
                            borderRadius: BorderRadius.circular(999),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 4,
                              ),
                              child: Text(
                                '${(_currentScale * 100).round()}%',
                                style: theme.textTheme.labelMedium?.copyWith(
                                  fontWeight: FontWeight.w600,
                                  fontFeatures: const [
                                    FontFeature.tabularFigures(),
                                  ],
                                ),
                              ),
                            ),
                          ),
                          IconButton(
                            tooltip: '放大',
                            visualDensity: VisualDensity.compact,
                            onPressed: () => _setScale(
                              _currentScale * 1.5,
                              viewportSize: viewportSize,
                            ),
                            icon: const Icon(Icons.zoom_in_rounded, size: 20),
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
    );
  }
}
