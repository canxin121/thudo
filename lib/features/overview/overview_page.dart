import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../core/core.dart'
    show
        ThudoButton,
        ThudoDialog,
        ThudoIconButton,
        ThudoMenuItem,
        ThudoMotion,
        ThudoPopoverMenu,
        showThudoDialog,
        thudoEnsureForuiTheme;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:forui/forui.dart';
import 'package:intl/intl.dart';
import 'package:thukit/thukit.dart' as sdk;
import '../../core/course_color.dart';
import 'package:thudo/data/service_catalog_repository.dart';
import 'package:thudo/features/services/peer_service_registry.dart';
import 'package:thudo/features/services/service_catalog_page.dart';
import 'package:thudo/features/services/service_detail_page.dart';
import 'package:thudo/features/services/service_models.dart';
import 'package:thudo/core/navigation/app_input_navigation.dart';
import 'package:thudo/core/refresh_policy.dart';
import 'package:thudo/core/widgets/thudo_responsive.dart';

import '../../data/experience_preferences.dart';
import '../../data/overview_repository.dart';
import '../../data/residence_preferences.dart';
import '../../data/campus_clock.dart';
import 'widgets/overview_customization_dialog.dart';
import 'widgets/overview_glance_strip.dart';
import '../../state/overview_controller.dart';
import 'overview_data.dart';
import 'overview_theme.dart';
import 'pages/overview_destination_pages.dart';
import 'widgets/overview_cards.dart';
import 'widgets/overview_components.dart';
import 'widgets/overview_freshness.dart';
import 'widgets/overview_navigation.dart';
import 'widgets/overview_states.dart';
import 'widgets/service_glance_preview.dart';
import '../services/widgets/service_card.dart';
import '../widgets/thudo_widget_coordinator.dart';

const _overviewStackBreakpoint = 840.0;
const _overviewScheduleGridStackBreakpoint = 680.0;
const _overviewRailBreakpoint = 760.0;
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
    this.onCourseTap,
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
  final ValueChanged<Course>? onCourseTap;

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
  final _tabHistory = AppTabHistoryController();
  Timer? _preparationTimer;
  Timer? _refreshTimer;
  String? _revalidatedSnapshot;
  String? _dateRolloverRefreshAttemptedSnapshot;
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
  int _manualRefreshGeneration = 0;

  static const _foregroundRefreshCooldown = Duration(seconds: 30);

  void _handleManualRefresh() {
    if (mounted) {
      setState(() => _manualRefreshGeneration++);
    }
    (widget.onRefreshOverview ?? widget.onRetry)?.call();
  }

  void _handleManualRetry() {
    if (mounted) {
      setState(() => _manualRefreshGeneration++);
    }
    widget.onRetry?.call();
  }

  Future<void> _handlePullToRefresh() async {
    if (mounted) {
      setState(() => _manualRefreshGeneration++);
    }
    final pull = widget.onPullToRefresh;
    if (pull != null) {
      await pull();
    } else {
      (widget.onRefreshOverview ?? widget.onRetry)?.call();
    }
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    AppNavigationBus.instance.registerShell(
      selectTab: _selectDestination,
      goBackTab: _goBackTab,
      goForwardTab: _goForwardTab,
      onRefresh: _handleManualRefresh,
    );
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
    AppNavigationBus.instance.unregisterShell(selectTab: _selectDestination);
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
    final isDateStale =
        widget.data.date != null &&
        widget.data.date != campusDate(DateTime.now());
    if (widget.data.freshness != OverviewFreshness.stale &&
        !isDateStale &&
        !ServiceRefreshCoordinator.instance.shouldAutoRefresh(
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
      final sameAccount = oldWidget.accountLabel == widget.accountLabel;
      if (!sameAccount ||
          widget.serviceCatalogRepository == null ||
          _homepageServiceState is! ServiceCatalogReadyState) {
        _homepageServiceState = _initialServiceCatalogState();
      }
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
      if (_homepageServiceState is! ServiceCatalogReadyState) {
        setState(
          () => _homepageServiceState = ServiceCatalogState.error(
            serviceCatalogErrorMessage(error),
          ),
        );
      }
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
        final isDateStale =
            data.date != null && data.date != campusDate(DateTime.now());
        if (data.freshness == OverviewFreshness.stale ||
            isDateStale ||
            ServiceRefreshCoordinator.instance.shouldAutoRefreshOnStartup(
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
      final snapshot = '${data.date}:${data.generatedAt}';
      if (_dateRolloverRefreshAttemptedSnapshot != snapshot) {
        _dateRolloverRefreshAttemptedSnapshot = snapshot;
        delay = Duration.zero;
      } else if (delay < const Duration(minutes: 1)) {
        delay = const Duration(minutes: 1);
      }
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
    await showThudoDialog<void>(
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

  bool _goBackTab() {
    final previous = _tabHistory.popBack(_selectedIndex);
    if (previous == null) return false;
    _selectDestination(previous, recordHistory: false);
    return true;
  }

  bool _goForwardTab() {
    final next = _tabHistory.popForward(_selectedIndex);
    if (next == null) return false;
    _selectDestination(next, recordHistory: false);
    return true;
  }

  void _selectDestination(int index, {bool recordHistory = true}) {
    if (index < 0 || index >= overviewDestinations.length) {
      return;
    }
    if (_selectedIndex == index) {
      return;
    }
    if (recordHistory) {
      _tabHistory.recordNavigation(from: _selectedIndex, to: index);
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
        final showRail =
            !showSidebar && constraints.maxWidth >= _overviewRailBreakpoint;
        final hasSideNav = showSidebar || showRail;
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
            child: thudoEnsureForuiTheme(
              context,
              FScaffold(
                childPad: false,
                scaffoldStyle: FScaffoldStyleDelta.delta(
                  backgroundColor: ThudoColors.of(context).background,
                ),
                footer: hasSideNav
                    ? null
                    : OverviewBottomNavigation(
                        selectedIndex: visibleIndex,
                        onSelected: _selectDestination,
                      ),
                child: Material(
                  type: MaterialType.transparency,
                  child: Row(
                children: [
                  if (showSidebar)
                    OverviewSidebar(
                      selectedIndex: visibleIndex,
                      accountLabel: widget.accountLabel,
                      onSelected: _selectDestination,
                      onProfileTap: () => _selectDestination(4),
                    )
                  else if (showRail)
                    OverviewNavigationRail(
                      selectedIndex: visibleIndex,
                      accountLabel: widget.accountLabel,
                      onSelected: _selectDestination,
                      onProfileTap: () => _selectDestination(4),
                    ),
                  Expanded(
                    child: SafeArea(
                      top: true,
                      bottom: hasSideNav,
                      child: IndexedStack(
                        index: visibleIndex,
                        children: [
                          for (
                            var index = 0;
                            index < overviewDestinations.length;
                            index++
                          )
                            AnimatedOpacity(
                              opacity: index == visibleIndex ? 1.0 : 0.0,
                              duration: ThudoMotion.durationOf(
                                context,
                                const Duration(milliseconds: 200),
                              ),
                              curve: ThudoMotion.standard,
                              child: AnimatedSlide(
                                offset: index == visibleIndex
                                    ? Offset.zero
                                    : const Offset(0, 0.012),
                                duration: ThudoMotion.durationOf(
                                  context,
                                  const Duration(milliseconds: 200),
                                ),
                                curve: ThudoMotion.standard,
                                child: TickerMode(
                                  enabled: index == visibleIndex,
                                  child: RepaintBoundary(
                                    child: ExcludeFocus(
                                    excluding: index != visibleIndex,
                                    child: !_visited.contains(index)
                                        ? const SizedBox.shrink()
                                        : index == 0
                                        ? _OverviewContent(
                                            data: widget.data,
                                            todosSection: widget.todosSection,
                                            previewRefreshKey:
                                                _manualRefreshGeneration,
                                            onRefreshOverview:
                                                (widget.onRefreshOverview ??
                                                            widget.onRetry) ==
                                                        null
                                                    ? null
                                                    : _handleManualRefresh,
                                            onPullToRefresh:
                                                (widget.onPullToRefresh ??
                                                            widget
                                                                .onRefreshOverview ??
                                                            widget.onRetry) ==
                                                        null
                                                    ? null
                                                    : _handlePullToRefresh,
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
                                                widget.onSavePreferences !=
                                                        null &&
                                                    widget.preferencesReady
                                                ? _customize
                                                : null,
                                            onUpdatePinnedServices:
                                                widget.onSavePreferences !=
                                                        null &&
                                                    widget.preferencesReady
                                                ? _updatePinnedServices
                                                : null,
                                            preferencesError:
                                                widget.preferencesError,
                                            preparationStatus:
                                                _preparationStatus,
                                            cacheOnly: widget.cacheOnly,
                                            recoveryNotice:
                                                widget.recoveryNotice,
                                            onLogin: widget.onRequestLogin,
                                            sectionErrors: sectionErrors,
                                            todoCompletion: _todoCompletion,
                                            // Todo completion has no Rust write capability.
                                            // Keep the checkbox read-only until such a
                                            // capability is exposed and verified.
                                            onTodoChanged: null,
                                            onRetry: widget.onRetry == null
                                                ? null
                                                : _handleManualRetry,
                                            onNotifications:
                                                widget.onNotifications,
                                            onSchedule:
                                                widget.onSchedule ??
                                                () => _selectDestination(1),
                                            onCourseTap: widget.onCourseTap,
                                            onTodos: widget.onTodos,
                                            onServices:
                                                widget.onServices ??
                                                () => _selectDestination(3),
                                            catalogServiceState:
                                                _homepageServiceState,
                                            hasServiceCatalogRepository:
                                                widget
                                                    .serviceCatalogRepository !=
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
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
                ),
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
        return LaundryBindLocationChip(
          message: message,
          accent: serviceCategoryAccent(context, service.category),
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
        refreshKey: _manualRefreshGeneration,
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
      refreshKey: _manualRefreshGeneration,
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
    this.previewRefreshKey,
    this.onRefreshOverview,
    this.onPullToRefresh,
    required this.onNotifications,
    required this.onSchedule,
    this.onCourseTap,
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
  final Object? previewRefreshKey;
  final VoidCallback? onRetry;
  final VoidCallback? onRefreshOverview;
  final Future<void> Function()? onPullToRefresh;
  final VoidCallback? onNotifications;
  final VoidCallback? onSchedule;
  final ValueChanged<Course>? onCourseTap;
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
    Widget buildScheduleCard(List<Course> tomorrowCourses) => TodayCoursesCard(
      recordDate: recordDate,
      courses: dayCourses,
      tomorrowCourses: tomorrowCourses,
      maxVisibleItems: recordDate == null
          ? TodayCoursesCard.defaultPreviewLimit
          : null,
      totalCount: recordDate == null ? data.courses.length : null,
      completedCount: recordDate == null
          ? (data.courses.length - dayCourses.length).clamp(
              0,
              data.courses.length,
            )
          : null,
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
      onCourseTap: onCourseTap,
    );
    final hasProviderScope =
        context.findAncestorWidgetOfExactType<UncontrolledProviderScope>() !=
        null;
    final Widget schedule = recordDate != null
        ? buildScheduleCard(const <Course>[])
        : data.tomorrowCourses.isNotEmpty || !hasProviderScope
        ? buildScheduleCard(data.tomorrowCourses)
        : Consumer(
            builder: (context, ref, _) {
              final scheduleAsync = ref.watch(overviewSemesterScheduleProvider);
              final semesterSchedule = scheduleAsync.asData?.value;
              final tomorrow = semesterSchedule == null
                  ? const <Course>[]
                  : const OverviewRepository().extractTomorrowCourses(
                      semesterSchedule,
                    );
              return buildScheduleCard(tomorrow);
            },
          );
    final todos =
        todosSection ??
        TodoCard(
          items: data.todos,
          completed: todoCompletion,
          maxVisibleItems: TodoCard.defaultPreviewLimit,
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
        previewRefreshKey: previewRefreshKey,
        errorMessage: sectionErrors.services ?? _catalogErrorMessage,
        onRetry: onServiceCatalogRetry ?? onRetry,
        onCatalogServiceTap: onCatalogServiceTap,
        onViewAll: onServices,
      ),
    };
    return LayoutBuilder(
      builder: (context, constraints) {
        final narrow = constraints.maxWidth < _overviewStackBreakpoint;
        final stackScheduleGrid =
            constraints.maxWidth < _overviewScheduleGridStackBreakpoint;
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
                minColumns: stackScheduleGrid ? 1 : 2,
                maxColumns: stackScheduleGrid ? 1 : 2,
                gap: spacing,
                equalHeights: !stackScheduleGrid,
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
                      Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: ThudoSurface(
                          tone: ThudoSurfaceTone.subtle,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 10,
                          ),
                          child: Row(
                            children: [
                              Icon(
                                Icons.cloud_off_outlined,
                                size: 18,
                                color: Theme.of(
                                  context,
                                ).colorScheme.onSurfaceVariant,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  '当前展示本地缓存，登录后可同步最新概览数据',
                                  style: Theme.of(context).textTheme.bodySmall
                                      ?.copyWith(
                                        color: Theme.of(
                                          context,
                                        ).colorScheme.onSurfaceVariant,
                                      ),
                                ),
                              ),
                              const SizedBox(width: 10),
                              ThudoButton(
                                variant: FButtonVariant.outline,
                                size: FButtonSizeVariant.sm,
                                mainAxisSize: MainAxisSize.min,
                                onPress: onLogin,
                                prefix: const Icon(Icons.login, size: 16),
                                child: const Text('登录'),
                              ),
                            ],
                          ),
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

  void _showStatusDialog(BuildContext context) {
    int? resolvedWeek = data.currentWeek;
    int? resolvedWeekCount = data.weekCount;
    if ((resolvedWeek == null || resolvedWeek <= 0) &&
        context.findAncestorWidgetOfExactType<UncontrolledProviderScope>() !=
            null) {
      final schedule = ProviderScope.containerOf(
        context,
        listen: false,
      ).read(overviewSemesterScheduleProvider).asData?.value;
      if (schedule != null && schedule.currentWeek > 0) {
        resolvedWeek = schedule.currentWeek;
        resolvedWeekCount = schedule.weekCount;
      }
    }
    showThudoDialog<void>(
      context: context,
      builder: (context) => ThudoDialog(
        title: const Text('概览数据状态'),
        body: Text(
          [
            data.semesterLabel,
            if (resolvedWeek != null && resolvedWeek > 0)
              resolvedWeekCount != null && resolvedWeekCount >= resolvedWeek
                  ? '当前教学周：第 $resolvedWeek / $resolvedWeekCount 周'
                  : '当前教学周：第 $resolvedWeek 周',
            overviewProvenance(data),
            if (data.date != null) '课程记录日期：${data.date}',
            if (data.refreshError != null)
              data.refreshError!
            else if (data.freshness == OverviewFreshness.stale)
              '正在显示上次记录，内容可能已有变化',
          ].join('\n'),
        ),
        actions: [
          FButton(
            variant: FButtonVariant.ghost,
            size: FButtonSizeVariant.sm,
            onPress: () => Navigator.of(context).pop(),
            child: const Text('关闭'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final showEditLabel = constraints.maxWidth >= 460;
      final showFreshnessBadge =
          data.source != OverviewSource.unknown && constraints.maxWidth >= 320;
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
              if (showFreshnessBadge)
                Padding(
                  padding: const EdgeInsets.only(right: 4),
                  child: OverviewFreshnessBadge(
                    scope: '概览',
                    source: data.source,
                    freshness: data.freshness,
                    generatedAt: data.generatedAt,
                    hasError: data.refreshError != null,
                    tooltip: '概览数据状态',
                    onTap: () => _showStatusDialog(context),
                  ),
                )
              else
                ThudoIconButton(
                  tooltip: '概览数据状态',
                  onPressed: () => _showStatusDialog(context),
                  icon: Icon(
                    data.refreshError != null
                        ? Icons.error_outline
                        : Icons.info_outline,
                    size: 20,
                    color:
                        data.refreshError != null ||
                            data.freshness == OverviewFreshness.stale
                        ? Theme.of(context).colorScheme.error
                        : Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
              ThudoIconButton(
                tooltip: '更新概览',
                onPressed: isLoading || data.isRefreshing ? null : onRefresh,
                icon: AnimatedSwitcher(
                  duration: ThudoMotion.durationOf(context, ThudoMotion.fast),
                  switchInCurve: ThudoMotion.standard,
                  switchOutCurve: Curves.easeInCubic,
                  child: data.isRefreshing
                      ? Semantics(
                          key: const ValueKey('overview-refresh-loading'),
                          label: '正在更新概览',
                          child: RepaintBoundary(
                            child: SizedBox(
                              width: 14,
                              height: 14,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                value: ThudoMotion.shouldAnimateLoop(context)
                                    ? null
                                    : 0.72,
                              ),
                            ),
                          ),
                        )
                      : const Icon(
                          Icons.refresh_rounded,
                          key: ValueKey('overview-refresh-icon'),
                        ),
                ),
              ),
              if (onCustomize != null)
                if (showEditLabel)
                  FButton(
                    key: const ValueKey('edit-overview-button'),
                    variant: FButtonVariant.ghost,
                    size: FButtonSizeVariant.sm,
                    mainAxisSize: MainAxisSize.min,
                    onPress: onCustomize,
                    prefix: const Icon(
                      Icons.dashboard_customize_outlined,
                      size: 16,
                    ),
                    child: const Text('编辑概览'),
                  )
                else
                  ThudoIconButton(
                    key: const ValueKey('edit-overview-button'),
                    tooltip: '编辑概览',
                    onPressed: onCustomize,
                    icon: const Icon(
                      Icons.dashboard_customize_outlined,
                      size: 20,
                    ),
                  ),
              if (onNotifications != null || onLogout != null)
                ThudoPopoverMenu<String>(
                  tooltip: '概览操作',
                  icon: Icons.more_horiz,
                  onSelected: (value) {
                    switch (value) {
                      case 'notifications':
                        onNotifications?.call();
                      case 'logout':
                        onLogout?.call();
                    }
                  },
                  items: [
                    if (onNotifications != null)
                      const ThudoMenuItem(
                        value: 'notifications',
                        label: '通知',
                      ),
                    if (onLogout != null)
                      const ThudoMenuItem(
                        value: 'logout',
                        label: '退出校园账号',
                      ),
                  ],
                ),
            ],
          ),
          const SizedBox(height: 6),
          if (isLoading && data.source == OverviewSource.unknown)
            const ThudoSkeletonBox(width: 220, height: 16)
          else
            Wrap(
              spacing: 8,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  '${data.greeting}  ·  ${_formatToday(campusWallTime(DateTime.now()))}',
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
                _OverviewCurrentWeekBadge(data: data),
              ],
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
      padding: const EdgeInsets.all(16),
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

class _OverviewCurrentWeekBadge extends StatefulWidget {
  const _OverviewCurrentWeekBadge({required this.data});

  final OverviewData data;

  @override
  State<_OverviewCurrentWeekBadge> createState() =>
      _OverviewCurrentWeekBadgeState();
}

class _OverviewCurrentWeekBadgeState extends State<_OverviewCurrentWeekBadge> {
  String? _lastRecordedScheduleKey;

  @override
  Widget build(BuildContext context) {
    final directWeek = widget.data.currentWeek;
    if (directWeek != null && directWeek > 0) {
      return _WeekChip(
        currentWeek: directWeek,
        weekCount: widget.data.weekCount,
      );
    }
    if (context.findAncestorWidgetOfExactType<UncontrolledProviderScope>() ==
        null) {
      return const SizedBox.shrink();
    }
    return Consumer(
      builder: (context, ref, _) {
        final scheduleAsync = ref.watch(overviewSemesterScheduleProvider);
        final schedule = scheduleAsync.asData?.value;
        if (schedule != null) {
          final scheduleKey =
              '${schedule.semester}:${schedule.currentWeek}:${schedule.generatedAt}:${schedule.events.length}';
          if (_lastRecordedScheduleKey != scheduleKey) {
            _lastRecordedScheduleKey = scheduleKey;
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (!mounted) return;
              final container = ProviderScope.containerOf(
                context,
                listen: false,
              );
              activeWidgetCoordinatorOrNull(
                container,
              )?.recordSemesterSchedule(schedule);
            });
          }
        }
        if (schedule == null || schedule.currentWeek <= 0) {
          return const SizedBox.shrink();
        }
        return _WeekChip(
          currentWeek: schedule.currentWeek,
          weekCount: schedule.weekCount,
        );
      },
    );
  }
}

class _WeekChip extends StatelessWidget {
  const _WeekChip({required this.currentWeek, this.weekCount});

  final int currentWeek;
  final int? weekCount;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final hasTotal = weekCount != null && weekCount! > 0;
    final label = weekCount != null && weekCount! >= currentWeek
        ? '第 $currentWeek / $weekCount 周'
        : '第 $currentWeek 周';
    final progress = hasTotal
        ? (currentWeek / weekCount!).clamp(0.0, 1.0)
        : null;

    final row = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(
          Icons.calendar_view_week_rounded,
          size: 13,
          color: scheme.onPrimaryContainer,
        ),
        const SizedBox(width: 4),
        Text(
          label,
          style: theme.textTheme.labelSmall?.copyWith(
            color: scheme.onPrimaryContainer,
            fontWeight: FontWeight.w600,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ],
    );

    return Container(
      key: const ValueKey('overview-current-week-badge'),
      padding: EdgeInsets.fromLTRB(8, hasTotal ? 3 : 2, 8, hasTotal ? 4 : 2),
      decoration: BoxDecoration(
        color: scheme.primaryContainer.withValues(alpha: 0.72),
        borderRadius: BorderRadius.circular(hasTotal ? 10 : 999),
        border: Border.all(color: scheme.primary.withValues(alpha: 0.22)),
      ),
      child: progress == null
          ? row
          : IntrinsicWidth(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  row,
                  const SizedBox(height: 3),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(99),
                    child: Container(
                      height: 2.5,
                      color: scheme.primary.withValues(alpha: 0.16),
                      alignment: Alignment.centerLeft,
                      child: AnimatedFractionallySizedBox(
                        duration: ThudoMotion.durationOf(
                          context,
                          ThudoMotion.slow,
                        ),
                        curve: ThudoMotion.standard,
                        alignment: Alignment.centerLeft,
                        widthFactor: progress,
                        child: ColoredBox(color: scheme.primary),
                      ),
                    ),
                  ),
                ],
              ),
            ),
    );
  }
}

/// Extracts tomorrow's courses/exams from [schedule] in campus wall-clock order.
List<Course> tomorrowCoursesFromSemesterSchedule(
  sdk.SemesterSchedule schedule, {
  DateTime? now,
}) {
  final reference = now ?? DateTime.now();
  final tomorrowDate = campusDate(reference.add(const Duration(days: 1)));
  final matching = schedule.events
      .where(
        (event) =>
            (event.kind == sdk.ScheduleEventKind.course ||
                event.kind == sdk.ScheduleEventKind.exam ||
                event.kind == sdk.ScheduleEventKind.event) &&
            campusDate(event.startsAtUtc) == tomorrowDate,
      )
      .toList(growable: false)
    ..sort((a, b) => a.startsAtUtc.compareTo(b.startsAtUtc));
  return matching
      .map((event) {
        final start = campusWallTime(event.startsAtUtc);
        final end = event.endsAtUtc == null
            ? null
            : campusWallTime(event.endsAtUtc!);
        final isExam =
            event.kind == sdk.ScheduleEventKind.exam ||
            isExamScheduleEvent(kind: event.kind.name, title: event.title);
        return Course(
          startTime: DateFormat('HH:mm').format(start),
          endTime: end == null
              ? '待确认'
              : '${DateUtils.isSameDay(start, end) ? '' : '${end.month}/${end.day} '}${DateFormat('HH:mm').format(end)}',
          title: event.title,
          location: event.location ?? '待确认地点',
          accent: isExam
              ? const Color(0xFFC62828)
              : courseAccentColor(title: event.title),
          isCurrent: false,
          isExam: isExam,
          description: event.description,
          endsAt: end,
        );
      })
      .toList(growable: false);
}
