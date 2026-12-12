import 'dart:async';

import 'package:flutter/material.dart';
import 'package:forui/forui.dart';
import 'package:thudo/data/service_catalog_repository.dart';
import 'package:thudo/features/services/peer_service_registry.dart';
import 'package:thudo/features/services/service_catalog_page.dart';
import 'package:thudo/features/services/service_detail_page.dart';
import 'package:thudo/features/services/service_models.dart';
import 'package:thudo/core/refresh_policy.dart';
import 'package:thudo/core/widgets/thudo_responsive.dart';

import '../../data/experience_preferences.dart';
import '../../data/residence_preferences.dart';
import '../../data/campus_clock.dart';
import '../../data/runtime_lifecycle.dart';
import 'widgets/overview_customization_dialog.dart';
import 'widgets/overview_glance_strip.dart';
import 'overview_data.dart';
import 'overview_theme.dart';
import 'pages/overview_destination_pages.dart';
import 'widgets/overview_cards.dart';
import 'widgets/overview_hero_card.dart';
import 'widgets/overview_components.dart';
import 'widgets/overview_navigation.dart';
import 'widgets/overview_states.dart';
import 'widgets/service_glance_preview.dart';
import '../services/widgets/service_card.dart';

const _overviewStackBreakpoint = 840.0;
const _overviewSidebarBreakpoint = 1100.0;

class OverviewPage extends StatefulWidget {
  const OverviewPage({
    super.key,
    this.data = const OverviewData(),
    this.accountLabel,
    this.accountManagement,
    this.cacheOnly = false,
    this.recoveryNotice,
    this.sectionErrors,
    this.onRetry,
    this.onRefreshOverview,
    this.onPullToRefresh,
    this.onNotifications,
    this.onSchedule,
    this.onTodos,
    this.todosSection,
    this.onServices,
    this.onServiceAction,
    this.serviceCatalogRepository,
    this.onLogout,
    this.onRequestLogin,
    this.schedulePageBuilder,
    this.coursesPageBuilder,
    this.preferences = const DashboardPreferences(),
    this.preferencesReady = true,
    this.preferencesError,
    this.onSavePreferences,
    this.residencePreferences = const ResidencePreferences(),
    this.residencePreferencesReady = true,
    this.residencePreferencesError,
    this.onAutomaticRefresh,
    this.onPrefetch,
    this.onCancelPrefetch,
    this.onLoadServiceGlance,
    this.onPeekServiceGlance,
    this.onRefreshServiceGlance,
    this.onOpenLaundry,
    this.peerServices,
    this.onPeerServiceTap,
  });

  final OverviewData data;
  final String? accountLabel;
  final Widget? accountManagement;
  final bool cacheOnly;
  final Widget? recoveryNotice;
  final OverviewSectionErrors? sectionErrors;
  final VoidCallback? onRetry;

  /// Card-level refresh for the course and todo cards.  Both cards render the
  /// same Rust overview snapshot, so they share this callback instead of
  /// opening a second request path.  Falls back to [onRetry].
  final VoidCallback? onRefreshOverview;

  /// Async pull-to-refresh callback for the Home overview tab.  When omitted,
  /// falls back to [onRefreshOverview] or [onRetry].
  final Future<void> Function()? onPullToRefresh;
  final VoidCallback? onNotifications;
  final VoidCallback? onSchedule;
  final VoidCallback? onTodos;
  final Widget? todosSection;
  final VoidCallback? onServices;
  final void Function(ServiceItem service, ServiceAction action)?
  onServiceAction;
  final ServiceCatalogRepository? serviceCatalogRepository;
  final VoidCallback? onLogout;
  final VoidCallback? onRequestLogin;
  final WidgetBuilder? schedulePageBuilder;
  final WidgetBuilder? coursesPageBuilder;

  final DashboardPreferences preferences;
  final bool preferencesReady;
  final String? preferencesError;
  final Future<void> Function(DashboardPreferences)? onSavePreferences;
  final ResidencePreferences residencePreferences;
  final bool residencePreferencesReady;
  final String? residencePreferencesError;
  final VoidCallback? onAutomaticRefresh;
  final Future<void> Function()? onPrefetch;
  final VoidCallback? onCancelPrefetch;
  final Future<ServiceGlanceData> Function(String)? onLoadServiceGlance;
  final Future<ServiceGlanceData?> Function(String)? onPeekServiceGlance;
  final Future<ServiceGlanceData> Function(String)? onRefreshServiceGlance;
  final VoidCallback? onOpenLaundry;
  final List<ServiceItem>? peerServices;
  final ValueChanged<ServiceItem>? onPeerServiceTap;

  @override
  State<OverviewPage> createState() => _OverviewPageState();
}

class _OverviewPageState extends State<OverviewPage>
    with WidgetsBindingObserver {
  int _selectedIndex = 0;
  final _visited = <int>{0};
  Timer? _preparationTimer;
  Timer? _refreshTimer;
  String? _revalidatedSnapshot;
  bool _prefetchAttempted = false;
  String? _preparationStatus;
  bool _catalogLoading = false;
  bool _catalogReloadRequested = false;
  bool _inForeground = true;
  late List<bool> _todoCompletion;
  late ServiceCatalogState _homepageServiceState;
  var _serviceCatalogLoadGeneration = 0;
  bool _wasBackgrounded = false;
  DateTime? _lastForegroundRefresh;

  static const _foregroundRefreshCooldown = Duration(seconds: 30);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _resetTodoCompletion();
    _homepageServiceState = _initialServiceCatalogState();
    _schedulePreparation();
    if (widget.serviceCatalogRepository != null) {
      _loadHomepageServiceCatalog();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _schedulePreparation();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _preparationTimer?.cancel();
    _refreshTimer?.cancel();
    widget.onCancelPrefetch?.call();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden ||
        state == AppLifecycleState.detached) {
      _wasBackgrounded = true;
      _inForeground = false;
      _preparationTimer?.cancel();
      _refreshTimer?.cancel();
      widget.onCancelPrefetch?.call();
      return;
    }
    if (state != AppLifecycleState.resumed || !_wasBackgrounded) return;
    _wasBackgrounded = false;
    _inForeground = true;
    _schedulePreparation();
    if (_selectedIndex != 0 ||
        !widget.preferences.autoRefresh ||
        !widget.preferencesReady ||
        !(ModalRoute.of(context)?.isCurrent ?? true)) {
      return;
    }

    final now = DateTime.now();
    final previous = _lastForegroundRefresh;
    if (previous != null &&
        now.difference(previous) < _foregroundRefreshCooldown) {
      return;
    }
    if (!ServiceRefreshCoordinator.instance.shouldAutoRefresh(
      'overview',
      observedAt: widget.data.generatedAt,
    )) {
      return;
    }
    _lastForegroundRefresh = now;

    // The callback is owned by the app boundary and ultimately calls the Rust
    // overview reader.  This lifecycle hook never performs HTTP or handoff in
    // Flutter.  The Rust reader decides whether a fresh cache can satisfy it,
    // whether a stale value gets one bounded live refresh, or whether an
    // explicit source error must remain visible.
    (widget.onAutomaticRefresh ?? widget.onRetry)?.call();
    if (widget.serviceCatalogRepository != null) {
      unawaited(_loadHomepageServiceCatalog());
    }
  }

  @override
  void didUpdateWidget(covariant OverviewPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!widget.preferences.preload) widget.onCancelPrefetch?.call();
    if (oldWidget.accountLabel != widget.accountLabel) {
      _visited
        ..clear()
        ..add(0);
      _selectedIndex = 0;
      _prefetchAttempted = false;
      _revalidatedSnapshot = null;
      _preparationStatus = null;
      widget.onCancelPrefetch?.call();
    }
    _schedulePreparation();
    if (oldWidget.data != widget.data) {
      _resetTodoCompletion();
    }
    if (oldWidget.serviceCatalogRepository != widget.serviceCatalogRepository) {
      _serviceCatalogLoadGeneration++;
      _catalogLoading = false;
      _catalogReloadRequested = false;
      _homepageServiceState = _initialServiceCatalogState();
      if (widget.serviceCatalogRepository != null) {
        _loadHomepageServiceCatalog();
      }
    } else if (widget.serviceCatalogRepository != null &&
        !widget.data.isLoading &&
        !widget.data.isRefreshing &&
        widget.data.source != OverviewSource.unknown &&
        (oldWidget.data.isLoading ||
            oldWidget.data.isRefreshing ||
            oldWidget.data.source != widget.data.source ||
            oldWidget.data.generatedAt != widget.data.generatedAt)) {
      // A source read can establish a service after the initial local catalog
      // snapshot. Refresh only the local capability metadata, never a login.
      unawaited(_loadHomepageServiceCatalog());
    }
  }

  ServiceCatalogState _initialServiceCatalogState() {
    return widget.serviceCatalogRepository == null
        ? const ServiceCatalogState.error('服务目录未配置，无法确认可用能力')
        : const ServiceCatalogState.loading();
  }

  Future<void> _loadHomepageServiceCatalog() async {
    final repository = widget.serviceCatalogRepository;
    if (repository == null) return;
    if (_catalogLoading) {
      _catalogReloadRequested = true;
      return;
    }
    _catalogLoading = true;
    _catalogReloadRequested = false;

    final generation = ++_serviceCatalogLoadGeneration;
    if (mounted && _homepageServiceState is! ServiceCatalogReadyState) {
      setState(
        () => _homepageServiceState = const ServiceCatalogState.loading(),
      );
    }
    try {
      final services = await repository.load();
      if (!mounted || generation != _serviceCatalogLoadGeneration) {
        return;
      }
      setState(
        () => _homepageServiceState = ServiceCatalogState.ready(services),
      );
    } on Object catch (error) {
      if (!mounted || generation != _serviceCatalogLoadGeneration) {
        return;
      }
      setState(
        () => _homepageServiceState = ServiceCatalogState.error(
          serviceCatalogErrorMessage(error),
        ),
      );
    } finally {
      if (generation == _serviceCatalogLoadGeneration) {
        _catalogLoading = false;
        if (mounted && _catalogReloadRequested) {
          unawaited(_loadHomepageServiceCatalog());
        }
      }
      if (mounted) _schedulePreparation();
    }
  }

  void _schedulePreparation() {
    _preparationTimer?.cancel();
    _refreshTimer?.cancel();
    if (!_inForeground ||
        !widget.preferencesReady ||
        widget.cacheOnly ||
        _selectedIndex != 0 ||
        widget.data.isLoading ||
        widget.data.isRefreshing) {
      return;
    }
    _preparationTimer = Timer(
      ServiceRefreshCoordinator.instance.startupDelayFor('overview'),
      () async {
      if (!mounted ||
          !_inForeground ||
          _selectedIndex != 0 ||
          !(ModalRoute.of(context)?.isCurrent ?? true)) {
        return;
      }
      _armAutomaticRefresh();
      final data = widget.data;
      final snapshot = '${data.date}:${data.generatedAt}';
      if (widget.preferences.autoRefresh &&
          data.source == OverviewSource.cache &&
          data.refreshError == null &&
          _revalidatedSnapshot != snapshot) {
        if (data.freshness == OverviewFreshness.stale ||
            ServiceRefreshCoordinator.instance.shouldAutoRefresh(
              'overview',
              observedAt: data.generatedAt,
            )) {
          _revalidatedSnapshot = snapshot;
          widget.onAutomaticRefresh?.call();
          return;
        }
      }
      if ((widget.onLoadServiceGlance != null &&
              widget.preferences.pinnedServices.contains('learn') &&
              !widget.preferences.hiddenSections.contains('services')) ||
          _prefetchAttempted ||
          !widget.preferences.preload ||
          widget.onPrefetch == null ||
          data.source != OverviewSource.live ||
          data.sectionErrors.courses != null ||
          data.refreshError != null) {
        return;
      }
      _prefetchAttempted = true;
      final account = widget.accountLabel;
      setState(() => _preparationStatus = '正在准备常用课程…');
      try {
        await widget.onPrefetch!();
        if (mounted && widget.accountLabel == account) {
          setState(() => _preparationStatus = '常用课程已准备');
        }
      } on RuntimeOperationCancelled catch (error) {
        if (mounted &&
            widget.accountLabel == account &&
            error.mayResumeWhenVisible) {
          setState(() {
            _prefetchAttempted = false;
            _preparationStatus = null;
          });
          _schedulePreparation();
        }
      } on Object {
        if (mounted && widget.accountLabel == account) {
          setState(() => _preparationStatus = '课程预加载未完成，打开课程页可重试');
        }
      }
    });
  }

  void _armAutomaticRefresh() {
    _refreshTimer?.cancel();
    final data = widget.data;
    if (widget.onAutomaticRefresh == null ||
        !widget.preferences.autoRefresh ||
        data.source == OverviewSource.unknown ||
        data.freshness == OverviewFreshness.stale ||
        data.refreshError != null) {
      return;
    }
    final now = DateTime.now();
    final observed = data.generatedAt ?? now;
    final age = now.difference(observed);
    // Align with the Rust overview freshness window. Never run a tight loop
    // for a recently saved cache whose source timestamp is a little older.
    var delay = const Duration(minutes: 15) - age;
    if (delay < const Duration(seconds: 30)) {
      delay = const Duration(seconds: 30);
    }
    if (delay > const Duration(minutes: 15)) {
      delay = const Duration(minutes: 15);
    }
    final campusNow = campusWallTime(now);
    final nextDay = DateTime.utc(
      campusNow.year,
      campusNow.month,
      campusNow.day + 1,
    );
    final untilMidnight = nextDay.difference(campusNow);
    if (untilMidnight < delay) {
      delay = untilMidnight;
    }
    if (data.date != null && data.date != campusDate(now)) {
      delay = Duration.zero;
    }
    _refreshTimer = Timer(delay, () {
      if (mounted &&
          _inForeground &&
          _selectedIndex == 0 &&
          (ModalRoute.of(context)?.isCurrent ?? true)) {
        widget.onAutomaticRefresh?.call();
      }
    });
  }

  List<ServiceItem> get _peerServices =>
      widget.peerServices ?? const <ServiceItem>[];

  Future<void> _customize() async {
    final save = widget.onSavePreferences;
    if (save == null || !widget.preferencesReady) return;
    final catalog = _homepageServiceState;
    final catalogServices = catalog is ServiceCatalogReadyState
        ? catalog.services
        : const <ServiceItem>[];
    await showDialog<void>(
      context: context,
      builder: (_) => OverviewCustomizationDialog(
        value: widget.preferences,
        catalogServices: catalogServices,
        peerServices: _peerServices,
        onSave: save,
      ),
    );
  }

  Future<void> _updatePinnedServices(List<String> pinnedServices) async {
    final save = widget.onSavePreferences;
    if (save == null || !widget.preferencesReady) return;
    await save(widget.preferences.copyWith(pinnedServices: pinnedServices));
  }

  void _retryHomepageServices() {
    if (widget.serviceCatalogRepository != null) {
      _loadHomepageServiceCatalog();
    }
  }

  void _resetTodoCompletion() {
    _todoCompletion = [for (final item in widget.data.todos) item.isCompleted];
  }

  void _selectDestination(int index) {
    if (_selectedIndex == index) {
      return;
    }
    setState(() {
      _selectedIndex = index;
      _visited.add(index);
    });
    if (index != 0) {
      _preparationTimer?.cancel();
      _refreshTimer?.cancel();
      widget.onCancelPrefetch?.call();
    } else {
      _schedulePreparation();
      if (widget.preferences.autoRefresh &&
          widget.data.date != null &&
          widget.data.date != campusDate(DateTime.now())) {
        widget.onAutomaticRefresh?.call();
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final sectionErrors = _effectiveSectionErrors();
    return LayoutBuilder(
      builder: (context, constraints) {
        final showSidebar = constraints.maxWidth >= _overviewSidebarBreakpoint;
        final visibleIndex =
            _selectedIndex >= 0 && _selectedIndex < overviewDestinations.length
            ? _selectedIndex
            : 0;

        return PopScope<void>(
          canPop: visibleIndex == 0,
          onPopInvokedWithResult: (didPop, _) {
            if (!didPop && visibleIndex != 0) {
              _selectDestination(0);
            }
          },
          child: Semantics(
            container: true,
            namesRoute: true,
            label: overviewDestinations[visibleIndex].label,
            child: Scaffold(
              backgroundColor: ThudoColors.of(context).background,
              body: Row(
                children: [
                  if (showSidebar)
                    OverviewSidebar(
                      selectedIndex: visibleIndex,
                      accountLabel: widget.accountLabel,
                      onSelected: _selectDestination,
                    ),
                  Expanded(
                    child: SafeArea(
                      top: true,
                      bottom: showSidebar,
                      child: IndexedStack(
                        index: visibleIndex,
                        children: [
                          for (
                            var index = 0;
                            index < overviewDestinations.length;
                            index++
                          )
                            TickerMode(
                              enabled: index == visibleIndex,
                              child: ExcludeFocus(
                                excluding: index != visibleIndex,
                                child: !_visited.contains(index)
                                    ? const SizedBox.shrink()
                                    : index == 0
                                    ? _OverviewContent(
                                        data: widget.data,
                                        todosSection: widget.todosSection,
                                        onRefreshOverview:
                                            widget.onRefreshOverview,
                                        onPullToRefresh: widget.onPullToRefresh,
                                        onLoadServiceGlance:
                                            widget.onLoadServiceGlance,
                                        onPeekServiceGlance:
                                            widget.onPeekServiceGlance,
                                        onRefreshServiceGlance:
                                            widget.onRefreshServiceGlance,
                                        onOpenLaundry: widget.onOpenLaundry,
                                        peerServices: _peerServices,
                                        onPeerServiceTap:
                                            widget.onPeerServiceTap,
                                        preferences: widget.preferences,
                                        residencePreferences:
                                            widget.residencePreferences,
                                        onCustomize:
                                            widget.onSavePreferences != null &&
                                                widget.preferencesReady
                                            ? _customize
                                            : null,
                                        onUpdatePinnedServices:
                                            widget.onSavePreferences != null &&
                                                widget.preferencesReady
                                            ? _updatePinnedServices
                                            : null,
                                        preferencesError:
                                            widget.preferencesError,
                                        preparationStatus: _preparationStatus,
                                        cacheOnly: widget.cacheOnly,
                                        recoveryNotice: widget.recoveryNotice,
                                        onLogin: widget.onRequestLogin,
                                        sectionErrors: sectionErrors,
                                        todoCompletion: _todoCompletion,
                                        // Todo completion has no Rust write capability.
                                        // Keep the checkbox read-only until such a
                                        // capability is exposed and verified.
                                        onTodoChanged: null,
                                        onRetry: widget.onRetry,
                                        onNotifications: widget.onNotifications,
                                        onSchedule:
                                            widget.onSchedule ??
                                            () => _selectDestination(1),
                                        onTodos: widget.onTodos,
                                        onServices:
                                            widget.onServices ??
                                            () => _selectDestination(3),
                                        catalogServiceState:
                                            _homepageServiceState,
                                        hasServiceCatalogRepository:
                                            widget.serviceCatalogRepository !=
                                            null,
                                        onCatalogServiceTap: (service) =>
                                            _openServiceDetail(
                                              context,
                                              service,
                                            ),
                                        onServiceCatalogRetry:
                                            _retryHomepageServices,
                                        onLogout: widget.onLogout,
                                      )
                                    : _destinationPage(
                                        context,
                                        index,
                                        sectionErrors,
                                      ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
              bottomNavigationBar: showSidebar
                  ? null
                  : OverviewBottomNavigation(
                      selectedIndex: visibleIndex,
                      onSelected: _selectDestination,
                    ),
            ),
          ),
        );
      },
    );
  }

  OverviewSectionErrors _effectiveSectionErrors() {
    final supplied = widget.sectionErrors ?? widget.data.sectionErrors;
    if (widget.data.isLoading || widget.data.source != OverviewSource.unknown) {
      return supplied;
    }

    // The authenticated shell may stay mounted while the Rust overview
    // request fails.  Its empty shell value is deliberately marked as
    // unavailable here so empty lists cannot look like a successful response.
    return OverviewSectionErrors(
      courses: supplied.courses ?? '概览数据未确认',
      schedule: supplied.schedule ?? '概览数据未确认',
      todos: supplied.todos ?? '概览数据未确认',
      services: supplied.services,
      updates: supplied.updates,
    );
  }

  Widget _destinationPage(
    BuildContext context,
    int index,
    OverviewSectionErrors sectionErrors,
  ) {
    return switch (index) {
      1 =>
        widget.schedulePageBuilder?.call(context) ??
            SchedulePage(
              data: widget.data,
              sectionErrors: sectionErrors,
              onRetry: widget.onRetry,
            ),
      2 =>
        widget.coursesPageBuilder?.call(context) ??
            CoursesPage(
              data: widget.data,
              sectionErrors: sectionErrors,
              onRetry: widget.onRetry,
            ),
      3 => ServiceCatalogPage(
        state: _serviceCatalogState(sectionErrors),
        peerServices: _peerServices,
        onPeerServiceTap:
            widget.onPeerServiceTap ??
            (service) => openPeerService(
              context,
              service.id,
              onOpenLaundry: widget.onOpenLaundry,
            ),
        onOpenLaundry: widget.onOpenLaundry,
        onRetry: widget.serviceCatalogRepository == null
            ? widget.onRetry
            : _retryHomepageServices,
        onServiceTap: (service) {
          _openServiceDetail(context, service);
        },
        previewBuilder: _catalogPreview,
      ),
      4 => SettingsPage(
        data: widget.data,
        preferences: widget.preferences,
        preferencesReady: widget.preferencesReady,
        preferencesError: widget.preferencesError,
        residencePreferences: widget.residencePreferences,
        residencePreferencesReady: widget.residencePreferencesReady,
        residencePreferencesError: widget.residencePreferencesError,
        onOpenLaundry: widget.onOpenLaundry,
        onCustomize: widget.onSavePreferences != null && widget.preferencesReady
            ? _customize
            : null,
        accountLabel: widget.accountLabel,
        accountManagement: widget.accountManagement,
        onLogout: widget.onLogout,
      ),
      _ => _SectionPlaceholder(destination: overviewDestinations[index]),
    };
  }

  ServiceCatalogState _serviceCatalogState(
    OverviewSectionErrors sectionErrors,
  ) {
    if (widget.serviceCatalogRepository == null) {
      return ServiceCatalogState.error(
        sectionErrors.services ?? '服务目录未配置，无法确认可用能力',
      );
    }
    return _homepageServiceState;
  }

  Widget? _catalogPreview(BuildContext context, ServiceItem service) {
    final load = widget.onLoadServiceGlance;
    if (service.id == 'laundry') {
      final location = widget.residencePreferences.laundryBuilding;
      final message = !widget.residencePreferencesReady
          ? '正在读取宿舍设置…'
          : widget.residencePreferencesError;
      if (message != null || !widget.residencePreferences.hasLaundryBuilding) {
        return Padding(
          padding: const EdgeInsets.only(top: 10),
          child: Text(
            message ?? '选择宿舍楼栋',
            style: Theme.of(context).textTheme.bodySmall,
          ),
        );
      }
      if (load == null) return null;
      return ServiceGlancePreview(
        key: ValueKey((
          'catalog-preview-laundry',
          location?.catalogId,
          location?.provider,
          location?.buildingId,
        )),
        serviceId: 'laundry',
        load: load,
        peek: widget.onPeekServiceGlance,
        refresh: widget.onRefreshServiceGlance,
        enabled: true,
        accent: serviceCategoryAccent(context, service.category),
        autoRefresh: widget.preferences.autoRefresh,
        refreshInterval: const Duration(minutes: 3),
        refreshKey: widget.data.generatedAt,
      );
    }
    if (load == null ||
        !widget.preferencesReady ||
        !widget.preferences.preload ||
        !serviceSupportsGlance(service)) {
      return null;
    }
    return ServiceGlancePreview(
      key: ValueKey('catalog-preview-${service.id}'),
      serviceId: service.id,
      load: load,
      peek: widget.onPeekServiceGlance,
      refresh: widget.onRefreshServiceGlance,
      enabled: !widget.cacheOnly,
      accent: serviceCategoryAccent(context, service.category),
      autoRefresh: widget.preferences.autoRefresh,
      refreshKey: widget.data.generatedAt,
      disabledMessage: '登录后更新概况',
    );
  }

  void _openServiceDetail(BuildContext context, ServiceItem service) {
    final serviceIsUsable = service.canRead;
    final requiresPrimaryAuthentication =
        service.availability == 'requires_authentication' ||
        service.resolvedStatusLabel == '需登录';
    // A proven service can open its full workspace directly. A service that
    // still needs the primary identity login keeps its detail action visible;
    // service-session and second-factor flows use the workspace because that
    // page owns the explicit connection and verification handoff.
    if (widget.onServiceAction != null &&
        (serviceIsUsable || !requiresPrimaryAuthentication)) {
      widget.onServiceAction!(
        service,
        const ServiceAction(id: 'open_page', label: '打开功能'),
      );
      return;
    }
    final theme = FTheme.of(context);
    final platform = FAdaptiveScope.of(context);
    Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (detailContext) => Semantics(
          container: true,
          namesRoute: true,
          label: '${service.title}详情',
          child: FTheme(
            data: theme,
            platform: platform,
            child: ServiceDetailPage.fromService(
              service: service,
              onBack: () => Navigator.of(detailContext).maybePop(),
              onAction: widget.onServiceAction == null
                  ? null
                  : (action) => widget.onServiceAction!(service, action),
            ),
          ),
        ),
      ),
    );
  }
}

class _OverviewContent extends StatelessWidget {
  const _OverviewContent({
    required this.data,
    required this.preferences,
    this.residencePreferences = const ResidencePreferences(),
    this.onCustomize,
    this.onUpdatePinnedServices,
    this.preferencesError,
    this.preparationStatus,
    this.cacheOnly = false,
    this.recoveryNotice,
    this.onLogin,
    this.onLoadServiceGlance,
    this.onPeekServiceGlance,
    this.onRefreshServiceGlance,
    this.onOpenLaundry,
    this.peerServices = const [],
    this.onPeerServiceTap,
    required this.sectionErrors,
    required this.todoCompletion,
    required this.onTodoChanged,
    required this.onRetry,
    this.onRefreshOverview,
    this.onPullToRefresh,
    required this.onNotifications,
    required this.onSchedule,
    required this.onTodos,
    this.todosSection,
    required this.onServices,
    required this.catalogServiceState,
    required this.hasServiceCatalogRepository,
    required this.onCatalogServiceTap,
    required this.onServiceCatalogRetry,
    required this.onLogout,
  });

  final OverviewData data;
  final DashboardPreferences preferences;
  final ResidencePreferences residencePreferences;
  final VoidCallback? onCustomize;
  final Future<void> Function(List<String>)? onUpdatePinnedServices;
  final String? preferencesError;
  final String? preparationStatus;
  final bool cacheOnly;
  final Widget? recoveryNotice;
  final VoidCallback? onLogin;
  final Future<ServiceGlanceData> Function(String)? onLoadServiceGlance;
  final Future<ServiceGlanceData?> Function(String)? onPeekServiceGlance;
  final Future<ServiceGlanceData> Function(String)? onRefreshServiceGlance;
  final VoidCallback? onOpenLaundry;
  final List<ServiceItem> peerServices;
  final ValueChanged<ServiceItem>? onPeerServiceTap;
  final OverviewSectionErrors sectionErrors;
  final List<bool> todoCompletion;
  final void Function(int index, bool value)? onTodoChanged;
  final VoidCallback? onRetry;
  final VoidCallback? onRefreshOverview;
  final Future<void> Function()? onPullToRefresh;
  final VoidCallback? onNotifications;
  final VoidCallback? onSchedule;
  final VoidCallback? onTodos;
  final Widget? todosSection;
  final VoidCallback? onServices;
  final ServiceCatalogState catalogServiceState;
  final bool hasServiceCatalogRepository;
  final ValueChanged<ServiceItem>? onCatalogServiceTap;
  final VoidCallback? onServiceCatalogRetry;
  final VoidCallback? onLogout;

  String? get _catalogErrorMessage {
    final state = catalogServiceState;
    return state is ServiceCatalogErrorState ? state.message : null;
  }

  @override
  Widget build(BuildContext context) {
    final refreshOverview = onRefreshOverview ?? onRetry;
    // A historical day is a record, so it keeps every course it had.  Today is
    // a plan: only the course running now and the ones still ahead are worth
    // the space, and the finished ones are dropped before the compact limit is
    // applied so a finished course never uses up a slot.
    final today = campusDate(DateTime.now());
    final recordDate = data.date != null && data.date != today
        ? data.date
        : null;
    final dayCourses = recordDate == null
        ? upcomingCourses(data.courses)
        : data.courses;
    final schedule = TodayCoursesCard(
      recordDate: recordDate,
      courses: preferences.compact ? dayCourses.take(3).toList() : dayCourses,
      allFinished:
          recordDate == null && dayCourses.isEmpty && data.courses.isNotEmpty,
      source: data.source,
      freshness: data.freshness,
      generatedAt: data.generatedAt,
      isLoading: data.isLoading,
      isRefreshing: data.isRefreshing,
      errorMessage: sectionErrors.schedule,
      onRetry: onRetry,
      onRefresh: refreshOverview,
      onViewAll: onSchedule,
    );
    final todos =
        todosSection ??
        TodoCard(
          items: preferences.compact ? data.todos.take(4).toList() : data.todos,
          completed: preferences.compact
              ? todoCompletion.take(4).toList()
              : todoCompletion,
          source: data.source,
          freshness: data.freshness,
          generatedAt: data.generatedAt,
          isLoading: data.isLoading,
          isRefreshing: data.isRefreshing,
          errorMessage: sectionErrors.todos,
          onRetry: onRetry,
          onRefresh: refreshOverview,
          onChanged: onTodoChanged,
          onViewAll: onTodos,
        );
    final catalog = catalogServiceState;
    final available = catalog is ServiceCatalogReadyState
        ? catalog.services
        : null;
    final modules = <String, Widget>{
      'schedule': schedule,
      'todos': todos,
      'services': CampusServicesSection(
        catalogServices: available,
        peerServices: peerServices,
        pinnedServiceIds: preferences.pinnedServices,
        hasLaundryLocation: residencePreferences.hasLaundryBuilding,
        laundryLocationKey: (
          residencePreferences.laundryBuilding?.catalogId,
          residencePreferences.laundryBuilding?.provider,
          residencePreferences.laundryBuilding?.buildingId,
          residencePreferences.laundryBuilding?.roomName,
        ),
        onLaundryTap: onOpenLaundry,
        onPeerServiceTap: onPeerServiceTap,
        onEditOverview: onCustomize,
        onUpdatePinnedServices: onUpdatePinnedServices,
        isLoading:
            hasServiceCatalogRepository &&
            catalog is ServiceCatalogLoadingState,
        previewLoader: onLoadServiceGlance,
        peekPreviewLoader: onPeekServiceGlance,
        refreshPreviewLoader: onRefreshServiceGlance,
        previewsEnabled: !cacheOnly && preferences.preload,
        previewsAutoRefresh: preferences.autoRefresh,
        previewDisabledMessage: cacheOnly ? '登录后更新概况' : '点开查看最新概况',
        previewRefreshKey: data.generatedAt,
        errorMessage: sectionErrors.services ?? _catalogErrorMessage,
        onRetry: onServiceCatalogRetry ?? onRetry,
        onCatalogServiceTap: onCatalogServiceTap,
        onViewAll: onServices,
      ),
    };
    return LayoutBuilder(
      builder: (context, constraints) {
        final narrow = constraints.maxWidth < _overviewStackBreakpoint;
        final spacing = narrow || preferences.compact ? 10.0 : 16.0;
        final order = preferences.sectionOrder
            .where((id) => !preferences.hiddenSections.contains(id))
            .toList();
        final sections = <Widget>[];
        for (var i = 0; i < order.length; i++) {
          final id = order[i];
          if (i + 1 < order.length &&
              {id, order[i + 1]}.containsAll({'schedule', 'todos'})) {
            sections.add(
              ThudoCardGrid(
                minColumns: 2,
                maxColumns: 2,
                gap: spacing,
                equalHeights: true,
                children: [modules[id]!, modules[order[++i]]!],
              ),
            );
          } else {
            sections.add(modules[id]!);
          }
        }
        final pullRefresh =
            onPullToRefresh ??
            (refreshOverview != null
                ? () async {
                    refreshOverview();
                  }
                : null);
        final scrollView = SingleChildScrollView(
          key: const PageStorageKey('overview-scroll'),
          physics: const AlwaysScrollableScrollPhysics(),
          padding: EdgeInsets.symmetric(
            horizontal: narrow ? 12 : 28,
            vertical: narrow || preferences.compact ? 12 : 24,
          ),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(
                maxWidth: ThudoMetrics.pageMaxWidth,
              ),
              child: SizedBox(
                width: double.infinity,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _OverviewHeader(
                      data: data,
                      isLoading: data.isLoading,
                      onNotifications: onNotifications,
                      onLogout: onLogout,
                      onRefresh: onRetry,
                      onCustomize: onCustomize,
                    ),
                    if (recoveryNotice != null)
                      recoveryNotice!
                    else if (cacheOnly && onLogin != null)
                      Align(
                        alignment: Alignment.centerLeft,
                        child: TextButton.icon(
                          onPressed: onLogin,
                          icon: const Icon(Icons.login, size: 18),
                          label: const Text('登录'),
                        ),
                      ),
                    if (preferencesError != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: Text(
                          preferencesError!,
                          style: TextStyle(
                            color: Theme.of(context).colorScheme.error,
                          ),
                        ),
                      ),
                    SizedBox(height: spacing),
                    OverviewHeroCard(
                      data: data,
                      todoCompletion: todoCompletion,
                      onOpenSchedule: onSchedule,
                      onOpenTodos: onTodos,
                    ),
                    SizedBox(height: spacing),
                    for (var index = 0; index < sections.length; index++) ...[
                      if (index > 0) SizedBox(height: spacing),
                      sections[index],
                    ],
                  ],
                ),
              ),
            ),
          ),
        );
        if (pullRefresh == null) {
          return scrollView;
        }
        return RefreshIndicator(
          onRefresh: pullRefresh,
          child: scrollView,
        );
      },
    );
  }
}

class _OverviewHeader extends StatelessWidget {
  const _OverviewHeader({
    required this.data,
    required this.isLoading,
    required this.onNotifications,
    required this.onLogout,
    required this.onRefresh,
    required this.onCustomize,
  });
  final OverviewData data;
  final bool isLoading;
  final VoidCallback? onNotifications, onLogout, onRefresh, onCustomize;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final showEditLabel = constraints.maxWidth >= 460;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  '概览',
                  style: Theme.of(context).textTheme.displaySmall,
                ),
              ),
              IconButton(
                tooltip: '概览数据状态',
                onPressed: () => showDialog<void>(
                  context: context,
                  builder: (context) => AlertDialog(
                    title: const Text('概览数据状态'),
                    content: Text(
                      [
                        data.semesterLabel,
                        overviewProvenance(data),
                        if (data.date != null) '课程记录日期：${data.date}',
                        if (data.refreshError != null)
                          data.refreshError!
                        else if (data.freshness == OverviewFreshness.stale)
                          '正在显示上次记录，内容可能已有变化',
                      ].join('\n'),
                    ),
                    actions: [
                      TextButton(
                        onPressed: () => Navigator.of(context).pop(),
                        child: const Text('关闭'),
                      ),
                    ],
                  ),
                ),
                icon: Icon(
                  data.refreshError != null
                      ? Icons.error_outline
                      : Icons.info_outline,
                  size: 20,
                  color:
                      data.refreshError != null ||
                          data.freshness == OverviewFreshness.stale
                      ? Theme.of(context).colorScheme.tertiary
                      : Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
              IconButton(
                tooltip: '更新概览',
                onPressed: isLoading || data.isRefreshing ? null : onRefresh,
                icon: data.isRefreshing
                    ? const SizedBox.square(
                        dimension: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.refresh_rounded),
              ),
              if (onCustomize != null)
                if (showEditLabel)
                  TextButton.icon(
                    key: const ValueKey('edit-overview-button'),
                    onPressed: onCustomize,
                    style: TextButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                    ),
                    icon: const Icon(
                      Icons.dashboard_customize_outlined,
                      size: 18,
                    ),
                    label: const Text('编辑概览'),
                  )
                else
                  IconButton(
                    key: const ValueKey('edit-overview-button'),
                    tooltip: '编辑概览',
                    onPressed: onCustomize,
                    icon: const Icon(
                      Icons.dashboard_customize_outlined,
                      size: 20,
                    ),
                  ),
              if (onCustomize != null ||
                  onNotifications != null ||
                  onLogout != null)
                PopupMenuButton<String>(
                  tooltip: '概览操作',
                  icon: const Icon(Icons.more_horiz),
                  onSelected: (value) {
                    switch (value) {
                      case 'customize':
                        onCustomize?.call();
                      case 'notifications':
                        onNotifications?.call();
                      case 'logout':
                        onLogout?.call();
                    }
                  },
                  itemBuilder: (_) => [
                    if (onCustomize != null)
                      const PopupMenuItem(
                        value: 'customize',
                        child: Text('定制首页'),
                      ),
                    if (onNotifications != null)
                      const PopupMenuItem(
                        value: 'notifications',
                        child: Text('通知'),
                      ),
                    if (onLogout != null)
                      const PopupMenuItem(
                        value: 'logout',
                        child: Text('退出校园账号'),
                      ),
                  ],
                ),
            ],
          ),
          const SizedBox(height: 6),
          if (isLoading)
            const ThudoSkeletonBox(width: 220, height: 16)
          else
            Text(
              '${data.greeting}  ·  ${_formatToday(campusWallTime(DateTime.now()))}',
              style: Theme.of(context).textTheme.bodyMedium,
            ),
        ],
      );
    },
  );
}

class _SectionPlaceholder extends StatelessWidget {
  const _SectionPlaceholder({required this.destination});

  final OverviewDestination destination;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 440),
          child: ThudoSurface(
            padding: const EdgeInsets.fromLTRB(28, 14, 28, 14),
            child: ThudoEmptyState(
              icon: destination.selectedIcon,
              title: '${destination.label}还没有内容',
              message: '稍后再来看看',
            ),
          ),
        ),
      ),
    );
  }
}

String _formatToday(DateTime date) {
  const weekdays = <String>['星期一', '星期二', '星期三', '星期四', '星期五', '星期六', '星期日'];
  return '${date.month}月${date.day}日 · ${weekdays[date.weekday - 1]}';
}
