import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:thukit/laundry.dart' as laundry_sdk;
import 'package:thukit/read.dart' as provenance;
import 'package:thukit/registrar_calendar.dart' as registrar_sdk;
import 'package:widgets_kit/widgets_kit.dart';

import '../../core/course_color.dart';
import '../../core/service_data_sync.dart';
import '../../data/campus_clock.dart';
import '../../data/thukit_failure.dart';
import 'package:thukit/learn.dart' as learn_sdk;
import '../../data/registrar_repository.dart' show RegistrarExamReportModel;
import '../../data/service_glance_service.dart';
import '../../state/thukit_registrar_controller.dart';
import '../../data/experience_preferences.dart';
import '../../data/laundry_read.dart';
import '../../data/overview_repository.dart' show isOverviewScheduleCourseKind;
import '../../data/residence_preferences.dart';
import '../../data/semester_schedule_repository.dart';
import '../../state/app_settings_controller.dart';
import '../../state/campus_auth_controller.dart';
import '../../state/overview_controller.dart';
import '../../state/residence_preferences_controller.dart';
import '../../state/thos_controller.dart';
import '../overview/overview_data.dart';
import 'thudo_widget_config_controller.dart';
import 'thudo_widget_sync_service.dart';
import 'widget_snapshot.dart';

/// Clock provider for widget freshness & scheduling (overridable in tests).
final thudoWidgetClockProvider = Provider<DateTime Function()>(
  (ref) => DateTime.now,
);

/// Singleton widget sync service provider (overridable in tests).
final thudoWidgetSyncServiceProvider = Provider<ThudoWidgetSyncService>((ref) {
  return ThudoWidgetSyncService(clock: ref.watch(thudoWidgetClockProvider));
});

/// Reactive coordinator state surfaced to the Widget Center UI and app shell.
@immutable
class ThudoWidgetCoordinatorState {
  const ThudoWidgetCoordinatorState({
    required this.snapshot,
    this.isSyncing = false,
    this.lastSyncedAt,
    this.lastError,
    this.pinSupported = false,
    this.installedWidgets = const [],
  });

  final ThudoWidgetSnapshot snapshot;
  final bool isSyncing;
  final DateTime? lastSyncedAt;
  final String? lastError;
  final bool pinSupported;
  final List<WidgetsKitInfo> installedWidgets;

  ThudoWidgetCoordinatorState copyWith({
    ThudoWidgetSnapshot? snapshot,
    bool? isSyncing,
    DateTime? lastSyncedAt,
    bool clearLastSyncedAt = false,
    String? lastError,
    bool clearLastError = false,
    bool? pinSupported,
    List<WidgetsKitInfo>? installedWidgets,
  }) {
    return ThudoWidgetCoordinatorState(
      snapshot: snapshot ?? this.snapshot,
      isSyncing: isSyncing ?? this.isSyncing,
      lastSyncedAt: clearLastSyncedAt
          ? null
          : (lastSyncedAt ?? this.lastSyncedAt),
      lastError: clearLastError ? null : (lastError ?? this.lastError),
      pinSupported: pinSupported ?? this.pinSupported,
      installedWidgets: installedWidgets == null
          ? this.installedWidgets
          : List.unmodifiable(installedWidgets),
    );
  }
}

final _activeWidgetContainers = Expando<bool>('thudoWidgetCoordinatorActive');

/// Returns the active [ThudoWidgetCoordinator] for [container] when the app
/// shell has mounted it, or `null` in isolated leaf widget tests.
ThudoWidgetCoordinator? activeWidgetCoordinatorOrNull(
  ProviderContainer container,
) {
  if (_activeWidgetContainers[container] != true) return null;
  return container.read(thudoWidgetCoordinatorProvider.notifier);
}

final thudoWidgetCoordinatorProvider =
    NotifierProvider<ThudoWidgetCoordinator, ThudoWidgetCoordinatorState>(
      ThudoWidgetCoordinator.new,
    );

/// Coordinates Riverpod campus data providers with [ThudoWidgetSyncService].
///
/// - Debounces rapid provider updates (400ms) into one atomic snapshot push.
/// - Flushes immediately on [flushNow] / [onAppBackgrounded].
/// - Scrubs personal data immediately on sign-out or account switch while
///   preserving [ThudoWidgetConfig].
/// - Listens to [thudoWidgetConfigProvider], [thosPendingProvider],
///   [appSettingsProvider], and [residencePreferencesProvider] for live
///   multi-source freshness.
/// - Runs a configurable desktop periodic refresh timer while authenticated
///   and a campus-midnight (`00:00:05` UTC+8) rollover timer on all platforms.
class ThudoWidgetCoordinator extends Notifier<ThudoWidgetCoordinatorState> {
  static const Duration debounceDuration = Duration(milliseconds: 400);
  static const Duration startupCoalesceDuration = Duration(milliseconds: 1200);
  static const List<String> _syncedServiceIds = <String>[
    'campus_card',
    'electricity',
    'tunet',
    'usereg',
    'library',
    'registrar',
    'learn',
    'schedule',
    'thos',
    'laundry',
  ];

  Timer? _debounceTimer;
  Timer? _desktopTimer;
  int? _desktopTimerMinutes;
  Timer? _midnightTimer;
  Future<void>? _activePush;
  bool _pendingPushAfterActive = false;
  bool _pendingForcePushAfterActive = false;
  bool _hasSemesterScheduleEvents = false;
  bool _hasPushedOverviewSinceAuth = false;
  String? _lastAccountUsername;
  String? _lastPushedContentKey;
  String? _lastFailedContentKey;
  final Map<String, int> _lastServiceRevisions = <String, int>{};

  DateTime _now() => ref.read(thudoWidgetClockProvider)();

  ThudoWidgetSyncService get _service =>
      ref.read(thudoWidgetSyncServiceProvider);

  @override
  ThudoWidgetCoordinatorState build() {
    _activeWidgetContainers[ref.container] = true;
    ref.onDispose(() {
      _activeWidgetContainers[ref.container] = null;
      _disposeTimersAndHooks();
    });

    ThudoWidgetSyncService.registerBackgroundRefreshHandler((scope) async {
      if (!ref.mounted) return;
      await syncNow(forceRefresh: true);
    });

    final initialAuth = ref.read(campusAuthProvider).value;
    final initialConfig = ref.read(thudoWidgetConfigProvider);
    final initialState = ThudoWidgetCoordinatorState(
      snapshot: ThudoWidgetSnapshot.empty(
        now: _now(),
        authState: _mapAuthPhase(initialAuth?.phase),
        config: initialConfig,
      ).copyWith(accountLabel: _normalizeAccount(initialAuth?.username) ?? ''),
    );
    _lastAccountUsername = _normalizeAccount(initialAuth?.username);

    ref.listen<AsyncValue<CampusAuthState>>(campusAuthProvider, (
      previous,
      next,
    ) {
      final auth = next.value;
      if (auth != null) {
        _handleAuthChange(auth);
      }
    });

    ref.listen<AsyncValue<OverviewData>>(overviewProvider, (previous, next) {
      final data = next.value;
      if (data != null && !data.isLoading) {
        _handleOverviewUpdate(data);
      }
    });

    ref.listen<ThudoWidgetConfig>(thudoWidgetConfigProvider, (previous, next) {
      _handleConfigChange(previous, next);
    });

    ref.listen<AsyncValue<ThosPendingData>>(thosPendingProvider, (previous, next) {
      final pending = next.value;
      if (pending != null) {
        _handleThosPendingUpdate(pending);
      }
    });

    ref.listen<AppSettingsState>(appSettingsProvider, (previous, next) {
      _handleAppSettingsChange(previous, next);
    });

    ref.listen<AsyncValue<ResidencePreferences>>(residencePreferencesProvider, (
      previous,
      next,
    ) {
      final prefs = next.value;
      if (prefs != null) {
        _handleResidencePreferencesChange(previous?.value, prefs);
      }
    });

    _lastServiceRevisions.clear();
    for (final serviceId in _syncedServiceIds) {
      _lastServiceRevisions[serviceId] =
          ServiceDataSyncBus.instance.revisionOf(serviceId);
    }
    ServiceDataSyncBus.instance.addListener(_handleServiceDataSync);

    unawaited(_bootstrap());
    _armMidnightTimer();
    if (initialAuth?.isAuthenticated == true) {
      _startDesktopPeriodicTimerIfNeeded(
        minutes: initialConfig.desktopRefreshMinutes,
      );
    }

    return initialState;
  }

  void _disposeTimersAndHooks() {
    ServiceDataSyncBus.instance.removeListener(_handleServiceDataSync);
    _debounceTimer?.cancel();
    _debounceTimer = null;
    _desktopTimer?.cancel();
    _desktopTimer = null;
    _desktopTimerMinutes = null;
    _midnightTimer?.cancel();
    _midnightTimer = null;
    ThudoWidgetSyncService.registerBackgroundRefreshHandler(null);
  }

  void _handleServiceDataSync() {
    if (!ref.mounted) return;
    final updatedServices = <String>[];
    for (final serviceId in _syncedServiceIds) {
      final nextRev = ServiceDataSyncBus.instance.revisionOf(serviceId);
      final prevRev = _lastServiceRevisions[serviceId] ?? 0;
      _lastServiceRevisions[serviceId] = nextRev;
      if (nextRev > prevRev) {
        updatedServices.add(serviceId);
      }
    }
    if (updatedServices.isEmpty || _isSignedOutForDataUpdate()) {
      return;
    }
    for (final serviceId in updatedServices) {
      unawaited(_peekSyncedService(serviceId));
    }
  }

  Future<void> _peekSyncedService(String serviceId) async {
    if (!ref.mounted || _isSignedOutForDataUpdate()) return;
    ServiceGlanceService? glanceService;
    try {
      glanceService = ref.read(thuKitServiceGlanceProvider).value;
    } on Object {
      glanceService = null;
    }
    if (!ref.mounted || _isSignedOutForDataUpdate()) return;

    if (glanceService != null) {
      try {
        final glance = await glanceService.peekServiceGlance(serviceId);
        if (ref.mounted && glance != null) {
          recordServiceGlance(serviceId, glance);
        }
      } on Object {
        // Cache-only peek must never block or trigger live network fetches.
      }
    }

    if (serviceId == 'schedule' && ref.mounted) {
      try {
        final loaded = ref.read(thuKitSemesterScheduleProvider).value;
        if (ref.mounted && loaded != null) {
          recordSemesterSchedule(
            SemesterScheduleModel.fromSdk(loaded),
          );
        }
      } on Object {
        // Best-effort cache-only schedule peek.
      }
    }
  }

  Future<void> _bootstrap() async {
    final service = _service;
    await service.initialize();
    if (!ref.mounted) return;

    final pinSupported = await service.isPinSupported();
    final installed = await service.getInstalledWidgets();
    if (!ref.mounted) return;

    // Merge capability metadata onto the live state so any auth/overview
    // updates that arrived while awaiting initialization are never clobbered.
    state = state.copyWith(
      pinSupported: pinSupported,
      installedWidgets: installed,
    );

    final preLoadAuth = ref.read(campusAuthProvider).value;
    if (preLoadAuth?.phase != CampusAuthPhase.signedOut) {
      final saved = await service.loadSavedSnapshot();
      if (!ref.mounted) return;
      final postLoadAuth = ref.read(campusAuthProvider).value;
      final currentAccount = _normalizeAccount(postLoadAuth?.username);
      final savedAccount = _normalizeAccount(saved?.accountLabel);
      final sameAccountOrUnknown =
          currentAccount == null ||
          savedAccount == null ||
          currentAccount == savedAccount;
      if (saved != null &&
          saved.authState != ThudoWidgetAuthState.signedOut &&
          postLoadAuth?.phase != CampusAuthPhase.signedOut &&
          sameAccountOrUnknown &&
          state.snapshot.schedule.events.isEmpty &&
          state.snapshot.todos.items.isEmpty &&
          state.snapshot.campusStatus.fetchedAtMs == 0) {
        final mappedAuth = postLoadAuth != null
            ? _mapAuthPhase(postLoadAuth.phase)
            : (state.snapshot.authState != ThudoWidgetAuthState.signedOut
                  ? state.snapshot.authState
                  : saved.authState);
        final currentConfig = ref.read(thudoWidgetConfigProvider);
        state = state.copyWith(
          snapshot: saved
              .withAuthState(
                mappedAuth,
                accountLabel:
                    currentAccount ??
                    _normalizeAccount(state.snapshot.accountLabel) ??
                    saved.accountLabel,
                now: _now(),
              )
              .copyWith(config: currentConfig),
        );
      }
    }

    final currentAuth = ref.read(campusAuthProvider).value;
    if (currentAuth != null) {
      final mapped = _mapAuthPhase(currentAuth.phase);
      final currentAccount = _normalizeAccount(currentAuth.username);
      if (state.snapshot.authState != mapped ||
          (currentAccount != null &&
              currentAccount !=
                  _normalizeAccount(state.snapshot.accountLabel))) {
        _handleAuthChange(currentAuth);
      } else if (currentAuth.isAuthenticated) {
        _startDesktopPeriodicTimerIfNeeded(
          minutes: state.snapshot.config.desktopRefreshMinutes,
        );
      }
    }

    // If overview data is already loaded at bootstrap time, capture it.
    final currentOverview = ref.read(overviewProvider).value;
    if (currentOverview != null && !currentOverview.isLoading) {
      _handleOverviewUpdate(currentOverview);
    }

    final currentThos = ref.read(thosPendingProvider).value;
    if (currentThos != null) {
      _handleThosPendingUpdate(currentThos);
    }

    // Push immediately when already authenticated on startup if we already have
    // synced data (or overview is not currently loading). When overview is
    // actively fetching on a fresh install with no cached snapshot yet, wait a
    // short coalescing window so WidgetKit receives one reload with real data
    // instead of throttling right after an empty shell reload.
    if (currentAuth?.isAuthenticated == true &&
        state.lastSyncedAt == null &&
        _activePush == null) {
      final hasSyncedSection =
          state.snapshot.schedule.source != ThudoWidgetDataSource.unavailable ||
          state.snapshot.todos.source != ThudoWidgetDataSource.unavailable;
      if (hasSyncedSection || !ref.read(overviewProvider).isLoading) {
        unawaited(flushNow());
      } else {
        _scheduleDebouncedPush(delay: startupCoalesceDuration);
      }
    }
  }

  bool _isSignedOutForDataUpdate() {
    if (state.snapshot.authState != ThudoWidgetAuthState.signedOut) {
      return false;
    }
    final liveAuth = ref.read(campusAuthProvider).value;
    if (liveAuth == null || liveAuth.phase == CampusAuthPhase.signedOut) {
      return true;
    }
    final mapped = _mapAuthPhase(liveAuth.phase);
    if (mapped == ThudoWidgetAuthState.signedOut) {
      return true;
    }
    final nextAccount = _normalizeAccount(liveAuth.username);
    if (nextAccount != null) {
      _lastAccountUsername = nextAccount;
    }
    state = state.copyWith(
      snapshot: state.snapshot.withAuthState(
        mapped,
        accountLabel: nextAccount ?? state.snapshot.accountLabel,
        now: _now(),
      ),
    );
    return false;
  }

  void _handleConfigChange(
    ThudoWidgetConfig? previous,
    ThudoWidgetConfig next,
  ) {
    final now = _now();
    var nextStatus = state.snapshot.campusStatus;
    if (nextStatus.electricityRemain != null) {
      nextStatus = nextStatus.copyWith(
        electricityLow:
            nextStatus.electricityRemain! < next.electricityLowThreshold,
      );
    }
    state = state.copyWith(
      snapshot: state.snapshot.copyWith(
        generatedAtMs: now.millisecondsSinceEpoch,
        config: next,
        campusStatus: nextStatus,
      ),
    );

    if (previous?.desktopRefreshMinutes != next.desktopRefreshMinutes &&
        _desktopTimer != null) {
      _restartDesktopPeriodicTimer(minutes: next.desktopRefreshMinutes);
    }

    _scheduleDebouncedPush();
  }

  void _handleThosPendingUpdate(ThosPendingData pending) {
    if (_isSignedOutForDataUpdate()) {
      return;
    }
    final now = _now();
    final updatedMs =
        (parseCampusInstant(pending.generatedAt) ?? now).millisecondsSinceEpoch;
    final count = pending.items.length > pending.reportedTodoCount
        ? pending.items.length
        : pending.reportedTodoCount;
    final currentStatus = state.snapshot.campusStatus;
    final nextStatus = currentStatus.copyWith(
      fetchedAtMs: updatedMs > currentStatus.fetchedAtMs
          ? updatedMs
          : currentStatus.fetchedAtMs,
      thosPendingCount: count,
      thosUpdatedAtMs: updatedMs,
    );
    state = state.copyWith(
      snapshot: state.snapshot.copyWith(
        generatedAtMs: now.millisecondsSinceEpoch,
        campusStatus: nextStatus,
      ),
    );
    _scheduleDebouncedPush();
  }

  void _handleAppSettingsChange(
    AppSettingsState? previous,
    AppSettingsState next,
  ) {
    if (previous == null) return;
    final semesterChanged = previous.selectedSemester != next.selectedSemester;
    final themeChanged = previous.themeMode != next.themeMode;
    if (!semesterChanged && !themeChanged) return;

    final now = _now();
    var nextSnapshot = state.snapshot.copyWith(
      generatedAtMs: now.millisecondsSinceEpoch,
    );
    if (semesterChanged &&
        next.selectedSemester != defaultSelectedSemester &&
        state.snapshot.authState != ThudoWidgetAuthState.signedOut) {
      nextSnapshot = nextSnapshot.copyWith(
        semesterLabel: next.selectedSemester,
      );
    }
    state = state.copyWith(snapshot: nextSnapshot);
    _scheduleDebouncedPush();
  }

  void _handleResidencePreferencesChange(
    ResidencePreferences? previous,
    ResidencePreferences next,
  ) {
    if (_isSignedOutForDataUpdate()) {
      return;
    }
    final dormChanged = previous?.dormitory != next.dormitory;
    final laundryChanged = previous?.laundryBuilding != next.laundryBuilding;
    if (!dormChanged && !laundryChanged) return;

    final now = _now();
    var nextLaundry = state.snapshot.laundry;
    var nextStatus = state.snapshot.campusStatus;

    final preferredBuilding =
        next.laundryBuilding?.label ?? next.dormitory?.building ?? '';
    if (laundryChanged ||
        (dormChanged && preferredBuilding != nextLaundry.buildingName)) {
      nextLaundry = ThudoWidgetLaundrySection(
        fetchedAtMs: 0,
        staleAfterSec: kThudoLaundryStaleAfterSec,
        source: ThudoWidgetDataSource.unavailable,
        buildingName: preferredBuilding,
      );
    }

    if (dormChanged && previous?.dormitory != null) {
      nextStatus = nextStatus.copyWith(
        clearElectricityRemain: true,
        electricityLow: false,
        clearElectricityUpdatedAtMs: true,
      );
    }

    state = state.copyWith(
      snapshot: state.snapshot.copyWith(
        generatedAtMs: now.millisecondsSinceEpoch,
        campusStatus: nextStatus,
        laundry: nextLaundry,
      ),
    );
    _scheduleDebouncedPush();
  }

  void _handleAuthChange(CampusAuthState auth) {
    final now = _now();
    final nextAccount = _normalizeAccount(auth.username);
    final previousAccount = _lastAccountUsername;
    final switchedAccount =
        previousAccount != null &&
        nextAccount != null &&
        previousAccount != nextAccount;

    if (auth.phase == CampusAuthPhase.signedOut) {
      _lastAccountUsername = null;
      _hasSemesterScheduleEvents = false;
      _hasPushedOverviewSinceAuth = false;
      _stopDesktopPeriodicTimer();
      _debounceTimer?.cancel();
      _debounceTimer = null;
      final scrubbed = state.snapshot.scrubForSignedOut(now: now);
      state = state.copyWith(snapshot: scrubbed, clearLastError: true);
      unawaited(_pushImmediately(scrubbed, force: true));
      return;
    }

    if (switchedAccount) {
      _hasSemesterScheduleEvents = false;
      _hasPushedOverviewSinceAuth = false;
      final scrubbed = ThudoWidgetSnapshot.empty(
        now: now,
        authState: _mapAuthPhase(auth.phase),
        config: state.snapshot.config,
      ).copyWith(accountLabel: nextAccount);
      _lastAccountUsername = nextAccount;
      state = state.copyWith(snapshot: scrubbed, clearLastError: true);
      unawaited(_pushImmediately(scrubbed, force: true));
    } else if (nextAccount != null) {
      _lastAccountUsername = nextAccount;
    }

    final wasAuthenticated =
        state.snapshot.authState == ThudoWidgetAuthState.authenticated;
    final mapped = _mapAuthPhase(auth.phase);
    final updated = state.snapshot.withAuthState(
      mapped,
      accountLabel: nextAccount ?? state.snapshot.accountLabel,
      now: now,
    );
    state = state.copyWith(snapshot: updated);

    if (auth.isAuthenticated) {
      _startDesktopPeriodicTimerIfNeeded(
        minutes: state.snapshot.config.desktopRefreshMinutes,
      );
      if (!wasAuthenticated ||
          (state.snapshot.schedule.events.isEmpty &&
              state.snapshot.todos.items.isEmpty)) {
        final currentOverview = ref.read(overviewProvider).value;
        if (currentOverview != null && !currentOverview.isLoading) {
          _handleOverviewUpdate(currentOverview);
        }
        final currentThos = ref.read(thosPendingProvider).value;
        if (currentThos != null) {
          _handleThosPendingUpdate(currentThos);
        }
      }
      final hasSyncedSection =
          state.snapshot.schedule.source != ThudoWidgetDataSource.unavailable ||
          state.snapshot.todos.source != ThudoWidgetDataSource.unavailable;
      if (hasSyncedSection || !ref.read(overviewProvider).isLoading) {
        unawaited(flushNow());
      } else {
        _scheduleDebouncedPush(delay: startupCoalesceDuration);
      }
    } else {
      _stopDesktopPeriodicTimer();
      _scheduleDebouncedPush();
    }
  }

  void _handleOverviewUpdate(OverviewData overview) {
    if (_isSignedOutForDataUpdate()) {
      return;
    }
    final now = _now();
    final fetchedAtMs = (overview.generatedAt ?? now).millisecondsSinceEpoch;
    final source = switch (overview.source) {
      OverviewSource.live => ThudoWidgetDataSource.live,
      OverviewSource.cache => ThudoWidgetDataSource.cache,
      OverviewSource.unknown => ThudoWidgetDataSource.unavailable,
    };

    // Todos section from OverviewData: mirror the main app's hero/list view
    // (`partitionTodos`) by surfacing only active non-overdue DDLs rather than
    // expired historical assignments.
    final partitioned = partitionTodos(overview.todos, now: now);
    final widgetTodos = <ThudoWidgetTodoItem>[
      for (final item in partitioned.upcoming.take(12))
        ThudoWidgetTodoItem(
          title: item.title,
          dueLabel: item.dueLabel,
          dueAtMs: item.dueAtUtc?.millisecondsSinceEpoch ?? 0,
          description: _cleanWidgetTodoDescription(item.description),
          isCompleted: item.isCompleted,
        ),
    ];
    final pendingCount = overview.todos.isNotEmpty
        ? partitioned.upcoming.length
        : (overview.pendingTodoCount ?? 0);

    final nextTodos = ThudoWidgetTodosSection(
      fetchedAtMs: source == ThudoWidgetDataSource.unavailable
          ? state.snapshot.todos.fetchedAtMs
          : fetchedAtMs,
      staleAfterSec: kThudoTodosStaleAfterSec,
      source: source == ThudoWidgetDataSource.unavailable
          ? state.snapshot.todos.source
          : source,
      pendingCount: pendingCount,
      items: source == ThudoWidgetDataSource.unavailable
          ? state.snapshot.todos.items
          : widgetTodos,
    );

    // Schedule section from OverviewData (if full-semester schedule has not
    // already populated a multi-day window, or if overview has live courses).
    // Preserve any future-day courses/exams (e.g. tomorrow or upcoming exams)
    // hydrated from disk or an earlier exam report so overview refreshes never
    // erase them.
    var nextSchedule = state.snapshot.schedule;
    if (source != ThudoWidgetDataSource.unavailable &&
        (!_hasSemesterScheduleEvents ||
            state.snapshot.schedule.events.isEmpty)) {
      final baseDate =
          (overview.date != null
              ? parseCampusCalendarDate(overview.date!)
              : null) ??
          _campusDayStartWall(now);
      final tomorrowBaseDate = baseDate.add(const Duration(days: 1));
      final tomorrowStartMs = tomorrowBaseDate
          .subtract(const Duration(hours: 8))
          .millisecondsSinceEpoch;
      final dayAfterTomorrowStartMs = baseDate
          .add(const Duration(days: 2))
          .subtract(const Duration(hours: 8))
          .millisecondsSinceEpoch;
      final events = <ThudoWidgetScheduleEvent>[];
      for (var i = 0; i < overview.courses.length; i++) {
        final course = overview.courses[i];
        final event = _courseToWidgetEvent(
          course,
          index: i,
          baseDate: baseDate,
        );
        if (event != null) {
          events.add(event);
        }
      }
      for (var i = 0; i < overview.tomorrowCourses.length; i++) {
        final course = overview.tomorrowCourses[i];
        final event = _courseToWidgetEvent(
          course,
          index: overview.courses.length + i,
          baseDate: tomorrowBaseDate,
        );
        if (event != null) {
          events.add(event);
        }
      }
      final preservedFuture = state.snapshot.schedule.events.where(
        (existing) => overview.tomorrowCourses.isNotEmpty
            ? (existing.startsAtMs >= dayAfterTomorrowStartMs ||
                  (existing.startsAtMs >= tomorrowStartMs &&
                      existing.kind == 'exam' &&
                      existing.id.startsWith('exam-report-')))
            : existing.startsAtMs >= tomorrowStartMs,
      );
      events.addAll(preservedFuture);
      events.sort((a, b) => a.startsAtMs.compareTo(b.startsAtMs));
      nextSchedule = ThudoWidgetScheduleSection(
        fetchedAtMs: fetchedAtMs,
        staleAfterSec: kThudoScheduleStaleAfterSec,
        source: source,
        events: events,
      );
    }

    final nextSnapshot = state.snapshot.copyWith(
      generatedAtMs: now.millisecondsSinceEpoch,
      semesterLabel: overview.semesterLabel.isNotEmpty
          ? overview.semesterLabel
          : state.snapshot.semesterLabel,
      currentWeek: overview.currentWeek ?? state.snapshot.currentWeek,
      weekCount: overview.weekCount ?? state.snapshot.weekCount,
      schedule: nextSchedule,
      todos: nextTodos,
    );

    state = state.copyWith(snapshot: nextSnapshot);
    if (source != ThudoWidgetDataSource.unavailable &&
        !_hasPushedOverviewSinceAuth &&
        state.snapshot.authState == ThudoWidgetAuthState.authenticated) {
      _hasPushedOverviewSinceAuth = true;
      unawaited(flushNow());
    } else {
      _scheduleDebouncedPush();
    }
  }

  /// Records a validated full-semester schedule report and projects course
  /// events overlapping `[today, today + 3 days)` plus upcoming exams (up to
  /// 60 days ahead) in campus wall time into the widget snapshot.
  void recordSemesterSchedule(SemesterScheduleReport report) {
    if (_isSignedOutForDataUpdate()) {
      return;
    }
    final now = _now();
    final todayWall = _campusDayStartWall(now);
    final windowStartUtc = todayWall.subtract(const Duration(hours: 8));
    final courseWindowEndUtc = todayWall
        .add(const Duration(days: 3))
        .subtract(const Duration(hours: 8));
    final examWindowEndUtc = todayWall
        .add(const Duration(days: 60))
        .subtract(const Duration(hours: 8));

    final events = <ThudoWidgetScheduleEvent>[];
    for (final dto in report.events) {
      final normalizedKind = dto.kind.trim();
      if (normalizedKind.isNotEmpty &&
          !isOverviewScheduleCourseKind(normalizedKind)) {
        continue;
      }
      final startUtc = parseCampusInstant(dto.startsAt);
      final endUtc = dto.endsAt == null
          ? null
          : parseCampusInstant(dto.endsAt!);
      if (startUtc == null || endUtc == null) continue;
      final isExam = isExamScheduleEvent(kind: dto.kind, title: dto.title);
      final windowEndUtc = isExam ? examWindowEndUtc : courseWindowEndUtc;
      if (!endUtc.isAfter(windowStartUtc) || !startUtc.isBefore(windowEndUtc)) {
        continue;
      }
      final accent = isExam
          ? const Color(0xFFC62828)
          : courseAccentColor(title: dto.title, courseId: dto.courseId);
      events.add(
        ThudoWidgetScheduleEvent(
          id: dto.id,
          title: dto.title,
          location: (dto.location ?? '').trim(),
          kind: isExam
              ? 'exam'
              : (normalizedKind.isEmpty ? 'course' : normalizedKind),
          startsAtMs: startUtc.millisecondsSinceEpoch,
          endsAtMs: endUtc.millisecondsSinceEpoch,
          startLabel: formatCampusHm(startUtc),
          endLabel: formatCampusHm(endUtc),
          accentHex: colorToAccentHex(accent),
        ),
      );
    }
    final hasAnyExam = events.any((event) => event.kind == 'exam');
    if (!hasAnyExam) {
      events.addAll(
        state.snapshot.schedule.events.where(
          (existing) =>
              existing.kind == 'exam' &&
              existing.id.startsWith('exam-report-') &&
              existing.endsAtMs > windowStartUtc.millisecondsSinceEpoch,
        ),
      );
    }
    events.sort((a, b) => a.startsAtMs.compareTo(b.startsAtMs));

    final generatedAt = parseCampusInstant(report.generatedAt) ?? now;
    final source = switch (report.source.trim()) {
      'live' => ThudoWidgetDataSource.live,
      'cache' => ThudoWidgetDataSource.cache,
      _ => ThudoWidgetDataSource.unavailable,
    };

    final firstDayWall = parseCampusCalendarDate(report.firstDay);
    final lastDayWall = parseCampusCalendarDate(report.lastDay);
    final firstDayMs = firstDayWall
        ?.subtract(const Duration(hours: 8))
        .millisecondsSinceEpoch;
    final lastDayMs = lastDayWall
        ?.subtract(const Duration(hours: 8))
        .millisecondsSinceEpoch;

    _hasSemesterScheduleEvents = true;
    final nextSnapshot = state.snapshot.copyWith(
      generatedAtMs: now.millisecondsSinceEpoch,
      semesterLabel: report.semester.trim().isNotEmpty
          ? report.semester.trim()
          : state.snapshot.semesterLabel,
      currentWeek: report.currentWeek,
      weekCount: report.weekCount,
      semesterFirstDayMs: firstDayMs ?? state.snapshot.semesterFirstDayMs,
      semesterLastDayMs: lastDayMs ?? state.snapshot.semesterLastDayMs,
      schedule: ThudoWidgetScheduleSection(
        fetchedAtMs: generatedAt.millisecondsSinceEpoch,
        staleAfterSec: kThudoScheduleStaleAfterSec,
        source: source,
        events: events,
      ),
    );
    state = state.copyWith(snapshot: nextSnapshot);
    _scheduleDebouncedPush();
  }

  /// Records a verified `thukit` SDK [registrar_sdk.SemesterSchedule] read
  /// (already fetched by the overview week badge or registrar workspace).
  void recordSdkSemesterSchedule(
    provenance.ReadResult<registrar_sdk.SemesterSchedule> result,
  ) {
    if (_isSignedOutForDataUpdate()) {
      return;
    }
    final schedule = result.data;
    final now = _now();
    final todayWall = _campusDayStartWall(now);
    final windowStartUtc = todayWall.subtract(const Duration(hours: 8));
    final courseWindowEndUtc = todayWall
        .add(const Duration(days: 3))
        .subtract(const Duration(hours: 8));
    final examWindowEndUtc = todayWall
        .add(const Duration(days: 60))
        .subtract(const Duration(hours: 8));

    final events = <ThudoWidgetScheduleEvent>[];
    for (var i = 0; i < schedule.events.length; i++) {
      final item = schedule.events[i];
      final startUtc = item.startsAtUtc.toUtc();
      final endUtc = (item.endsAtUtc ?? startUtc.add(const Duration(minutes: 95)))
          .toUtc();
      final rawKind = switch (item.kind) {
        registrar_sdk.ScheduleEventKind.exam => 'exam',
        registrar_sdk.ScheduleEventKind.course => 'course',
        registrar_sdk.ScheduleEventKind.event => 'event',
        registrar_sdk.ScheduleEventKind.deadline => 'deadline',
        registrar_sdk.ScheduleEventKind.reminder => 'reminder',
        registrar_sdk.ScheduleEventKind.unknown => 'course',
      };
      if (!isOverviewScheduleCourseKind(rawKind)) {
        continue;
      }
      final isExam = isExamScheduleEvent(kind: rawKind, title: item.title);
      final windowEndUtc = isExam ? examWindowEndUtc : courseWindowEndUtc;
      if (!endUtc.isAfter(windowStartUtc) || !startUtc.isBefore(windowEndUtc)) {
        continue;
      }
      final accent = isExam
          ? const Color(0xFFC62828)
          : courseAccentColor(title: item.title, courseId: null);
      events.add(
        ThudoWidgetScheduleEvent(
          id: 'sdk-$rawKind-$i-${startUtc.millisecondsSinceEpoch}',
          title: item.title,
          location: (item.location ?? '').trim(),
          kind: isExam ? 'exam' : rawKind,
          startsAtMs: startUtc.millisecondsSinceEpoch,
          endsAtMs: endUtc.millisecondsSinceEpoch,
          startLabel: formatCampusHm(startUtc),
          endLabel: formatCampusHm(endUtc),
          accentHex: colorToAccentHex(accent),
        ),
      );
    }
    final hasAnyExam = events.any((event) => event.kind == 'exam');
    if (!hasAnyExam) {
      events.addAll(
        state.snapshot.schedule.events.where(
          (existing) =>
              existing.kind == 'exam' &&
              existing.id.startsWith('exam-report-') &&
              existing.endsAtMs > windowStartUtc.millisecondsSinceEpoch,
        ),
      );
    }
    events.sort((a, b) => a.startsAtMs.compareTo(b.startsAtMs));

    final source = switch (result.metadata.source) {
      provenance.ReadSource.live => ThudoWidgetDataSource.live,
      provenance.ReadSource.memoryCache ||
      provenance.ReadSource.clientCache ||
      provenance.ReadSource.persistentCache => ThudoWidgetDataSource.cache,
      provenance.ReadSource.unknown => ThudoWidgetDataSource.unavailable,
    };
    final observedAt = result.metadata.observedAt;
    final firstDayWall = parseCampusCalendarDate(schedule.firstDay);
    final lastDayWall = parseCampusCalendarDate(schedule.lastDay);
    final firstDayMs = firstDayWall
        ?.subtract(const Duration(hours: 8))
        .millisecondsSinceEpoch;
    final lastDayMs = lastDayWall
        ?.subtract(const Duration(hours: 8))
        .millisecondsSinceEpoch;

    _hasSemesterScheduleEvents = true;
    final nextSnapshot = state.snapshot.copyWith(
      generatedAtMs: now.millisecondsSinceEpoch,
      semesterLabel: schedule.semester.trim().isNotEmpty
          ? schedule.semester.trim()
          : state.snapshot.semesterLabel,
      currentWeek: schedule.currentWeek > 0
          ? schedule.currentWeek
          : state.snapshot.currentWeek,
      weekCount: schedule.weekCount > 0
          ? schedule.weekCount
          : state.snapshot.weekCount,
      semesterFirstDayMs: firstDayMs ?? state.snapshot.semesterFirstDayMs,
      semesterLastDayMs: lastDayMs ?? state.snapshot.semesterLastDayMs,
      schedule: ThudoWidgetScheduleSection(
        fetchedAtMs: observedAt.millisecondsSinceEpoch,
        staleAfterSec: kThudoScheduleStaleAfterSec,
        source: source == ThudoWidgetDataSource.unavailable
            ? state.snapshot.schedule.source
            : source,
        events: events,
      ),
    );
    state = state.copyWith(snapshot: nextSnapshot);
    _scheduleDebouncedPush();
  }

  /// Merges verified registrar examination entries into the schedule section so
  /// `ThudoExamWidget` displays upcoming exam countdowns without duplicating or
  /// wiping course events.
  void recordExamReport(RegistrarExamReportModel report) {
    if (_isSignedOutForDataUpdate()) {
      return;
    }
    final now = _now();
    final todayWall = _campusDayStartWall(now);
    final windowStartUtc = todayWall.subtract(const Duration(hours: 8));
    final examWindowEndUtc = todayWall
        .add(const Duration(days: 60))
        .subtract(const Duration(hours: 8));

    final examEvents = <ThudoWidgetScheduleEvent>[];
    for (final exam in report.exams) {
      if (exam.examMonth < 1 ||
          exam.examMonth > 12 ||
          exam.examDay < 1 ||
          exam.examDay > 31) {
        continue;
      }
      var year = todayWall.year;
      var examDate = DateTime.utc(year, exam.examMonth, exam.examDay);
      if (examDate.month != exam.examMonth || examDate.day != exam.examDay) {
        continue;
      }
      if (examDate.isBefore(todayWall.subtract(const Duration(days: 60)))) {
        year += 1;
        examDate = DateTime.utc(year, exam.examMonth, exam.examDay);
      }
      final timeRange = _parseExamTimeRange(
        exam.examSession,
        exam.scheduleRaw,
      );
      final startUtc = DateTime.utc(
        examDate.year,
        examDate.month,
        examDate.day,
        timeRange.$1,
        timeRange.$2,
      ).subtract(const Duration(hours: 8));
      final endUtc = DateTime.utc(
        examDate.year,
        examDate.month,
        examDate.day,
        timeRange.$3,
        timeRange.$4,
      ).subtract(const Duration(hours: 8));
      if (!endUtc.isAfter(windowStartUtc) ||
          !startUtc.isBefore(examWindowEndUtc)) {
        continue;
      }
      examEvents.add(
        ThudoWidgetScheduleEvent(
          id: 'exam-report-${exam.courseCode}-${exam.courseSequence}-${startUtc.millisecondsSinceEpoch}',
          title: exam.courseName.trim(),
          location: exam.location.trim(),
          kind: 'exam',
          startsAtMs: startUtc.millisecondsSinceEpoch,
          endsAtMs: endUtc.millisecondsSinceEpoch,
          startLabel: formatCampusHm(startUtc),
          endLabel: formatCampusHm(endUtc),
          accentHex: colorToAccentHex(const Color(0xFFC62828)),
        ),
      );
    }

    final preservedCourses = state.snapshot.schedule.events
        .where((event) => !event.id.startsWith('exam-report-'))
        .toList();
    final existingExamKeys = preservedCourses
        .where((e) => e.kind == 'exam')
        .map((e) => '${e.title}|${e.startsAtMs}')
        .toSet();
    for (final exam in examEvents) {
      if (existingExamKeys.add('${exam.title}|${exam.startsAtMs}')) {
        preservedCourses.add(exam);
      }
    }
    preservedCourses.sort((a, b) => a.startsAtMs.compareTo(b.startsAtMs));

    final generatedAt = (report.generatedAt == null
            ? null
            : parseCampusInstant(report.generatedAt!)) ??
        now;
    final incomingSource = switch (report.source?.trim()) {
      'live' => ThudoWidgetDataSource.live,
      'cache' => ThudoWidgetDataSource.cache,
      _ => ThudoWidgetDataSource.live,
    };
    final currentSchedule = state.snapshot.schedule;
    final nextSchedule = ThudoWidgetScheduleSection(
      fetchedAtMs: generatedAt.millisecondsSinceEpoch > currentSchedule.fetchedAtMs
          ? generatedAt.millisecondsSinceEpoch
          : currentSchedule.fetchedAtMs,
      staleAfterSec: kThudoScheduleStaleAfterSec,
      source: currentSchedule.source == ThudoWidgetDataSource.unavailable
          ? incomingSource
          : currentSchedule.source,
      events: preservedCourses,
    );
    state = state.copyWith(
      snapshot: state.snapshot.copyWith(
        generatedAtMs: now.millisecondsSinceEpoch,
        schedule: nextSchedule,
      ),
    );
    _scheduleDebouncedPush();
  }

  /// Extracts real washer/dryer availability from a verified
  /// [laundry_sdk.LaundryRoomsReport] and records it into the widget snapshot.
  void recordLaundryReport({
    required String buildingName,
    required laundry_sdk.LaundryRoomsReport report,
    String? roomName,
  }) {
    if (_isSignedOutForDataUpdate()) {
      return;
    }
    final rooms = laundryRoomsForSelection(report, roomName: roomName);
    final machines = rooms.expand((room) => room.machines).toList();
    if (machines.isEmpty) {
      return;
    }
    var freeWashers = 0;
    var totalWashers = 0;
    var freeDryers = 0;
    var totalDryers = 0;
    int? soonestMinutes;

    for (final machine in machines) {
      final text = '${machine.kind} ${machine.name}'.toLowerCase();
      final isDryer = text.contains('烘') || text.contains('dry');
      final isShoe = text.contains('鞋') || text.contains('shoe');
      if (isShoe) continue;
      final isIdle = machine.status == laundry_sdk.LaundryStatus.idle;
      if (isDryer) {
        totalDryers++;
        if (isIdle) freeDryers++;
      } else {
        totalWashers++;
        if (isIdle) freeWashers++;
        final eta = machine.etaMinutes;
        if (!isIdle &&
            machine.status == laundry_sdk.LaundryStatus.working &&
            eta != null &&
            eta > 0 &&
            (soonestMinutes == null || eta < soonestMinutes)) {
          soonestMinutes = eta;
        }
      }
    }
    if (totalWashers == 0 && totalDryers == 0) {
      return;
    }
    recordLaundry(
      buildingName: buildingName,
      freeWashers: freeWashers,
      totalWashers: totalWashers,
      freeDryers: freeDryers,
      totalDryers: totalDryers,
      soonestFreeMinutes: freeWashers == 0 ? soonestMinutes : null,
      source: ThudoWidgetDataSource.live,
      updatedAt: report.fetchedAt ?? _now(),
    );
  }

  /// Passively ingests structured metrics from a verified [ServiceGlanceData]
  /// read already performed by the overview glance cards (zero extra requests).
  void recordServiceGlance(String serviceId, ServiceGlanceData data) {
    if (_isSignedOutForDataUpdate()) {
      return;
    }
    final updatedAt = parseCampusInstant(data.generatedAt) ?? _now();
    final source = switch (data.source.trim()) {
      'live' => ThudoWidgetDataSource.live,
      'cache' => ThudoWidgetDataSource.cache,
      _ => ThudoWidgetDataSource.live,
    };
    switch (serviceId) {
      case 'campus_card':
        final balance = _extractAmountFromGlance(data);
        if (balance != null) {
          recordCampusCard(balance: balance, updatedAt: updatedAt);
        }
      case 'electricity':
        final remain = _extractAmountFromGlance(data);
        if (remain != null) {
          recordElectricity(remain: remain, updatedAt: updatedAt);
        }
      case 'usereg':
      case 'tunet':
        final current = state.snapshot.tunet;
        double? balanceYuan = current.balanceYuan;
        double? usedGb = current.usedGb;
        int? onlineDevices = current.onlineDevices;

        final combined = '${data.headline} ${data.detail}';
        if (serviceId == 'usereg') {
          if (data.visualSpec case final GlanceThresholdBarSpec bar) {
            balanceYuan = bar.value;
          } else {
            final balMatch = RegExp(
              r'(?:¥|￥)\s*(\d+(?:\.\d+)?)|(\d+(?:\.\d+)?)\s*元',
            ).firstMatch(combined);
            final raw = balMatch?.group(1) ?? balMatch?.group(2);
            if (raw != null) {
              balanceYuan = double.tryParse(raw) ?? balanceYuan;
            }
          }
        }
        final gbMatch = RegExp(
          r'(\d+(?:\.\d+)?)\s*(?:GB|G)\b',
          caseSensitive: false,
        ).firstMatch(combined);
        if (gbMatch != null) {
          usedGb = double.tryParse(gbMatch.group(1)!) ?? usedGb;
        }
        final devMatch = RegExp(r'(\d+)\s*(?:台|个设备|在线)').firstMatch(combined);
        if (devMatch != null) {
          onlineDevices = int.tryParse(devMatch.group(1)!) ?? onlineDevices;
        }

        if (balanceYuan != null || usedGb != null || onlineDevices != null) {
          recordTunet(
            usedGb: usedGb,
            freeQuotaGb: current.freeQuotaGb,
            balanceYuan: balanceYuan,
            onlineDevices: onlineDevices,
            source: source,
            updatedAt: updatedAt,
          );
        }
    }
  }

  /// Records verified Web Learning (网络学堂) course announcements into the
  /// learn-updates widget section without inventing unread counts.
  void recordLearnAnnouncements({
    required String courseName,
    required List<learn_sdk.LearnAnnouncement> announcements,
    DateTime? updatedAt,
    ThudoWidgetDataSource source = ThudoWidgetDataSource.live,
  }) {
    if (_isSignedOutForDataUpdate()) {
      return;
    }
    final now = _now();
    final trimmedCourse = courseName.trim();
    final incoming = <ThudoWidgetLearnUpdateItem>[];
    var unreadIncoming = 0;
    for (final item in announcements) {
      final title = item.title.trim();
      if (title.isEmpty) continue;
      if (item.isRead == false) unreadIncoming++;
      final pub = item.publishedAt;
      incoming.add(
        ThudoWidgetLearnUpdateItem(
          id: '$trimmedCourse:${item.title}:${pub.millisecondsSinceEpoch}',
          courseName: trimmedCourse,
          title: title,
          kind: 'notice',
          publishedAtMs: pub.millisecondsSinceEpoch,
        ),
      );
    }
    // Merge with existing items from other courses, newest first.
    final incomingIds = incoming.map((e) => e.id).toSet();
    final merged = <ThudoWidgetLearnUpdateItem>[
      ...incoming,
      for (final existing in state.snapshot.learnUpdates.items)
        if (!incomingIds.contains(existing.id) &&
            (trimmedCourse.isEmpty || existing.courseName != trimmedCourse))
          existing,
    ]..sort((a, b) => b.publishedAtMs.compareTo(a.publishedAtMs));
    recordLearnUpdates(
      unreadCount: unreadIncoming,
      items: merged.take(8).toList(growable: false),
      source: source,
      updatedAt: updatedAt ?? now,
    );
  }

  /// Records the latest campus card balance into the widget snapshot.
  void recordCampusCard({required double? balance, DateTime? updatedAt}) {
    if (_isSignedOutForDataUpdate()) {
      return;
    }
    final now = _now();
    final updatedMs = (updatedAt ?? now).millisecondsSinceEpoch;
    final currentStatus = state.snapshot.campusStatus;
    final nextStatus = currentStatus.copyWith(
      fetchedAtMs: updatedMs,
      campusCardBalance: balance,
      campusCardBalanceNum: balance,
      clearCampusCardBalance: balance == null,
      campusCardUpdatedAtMs: balance == null ? null : updatedMs,
      clearCampusCardUpdatedAtMs: balance == null,
    );
    state = state.copyWith(
      snapshot: state.snapshot.copyWith(
        generatedAtMs: now.millisecondsSinceEpoch,
        campusStatus: nextStatus,
      ),
    );
    _scheduleDebouncedPush();
  }

  /// Records the latest dorm electricity remainder into the widget snapshot.
  void recordElectricity({
    required double? remain,
    bool? low,
    DateTime? updatedAt,
  }) {
    if (_isSignedOutForDataUpdate()) {
      return;
    }
    final now = _now();
    final updatedMs = (updatedAt ?? now).millisecondsSinceEpoch;
    final threshold = state.snapshot.config.electricityLowThreshold;
    final isLow = low ?? (remain != null && remain < threshold);
    final currentStatus = state.snapshot.campusStatus;
    final nextStatus = currentStatus.copyWith(
      fetchedAtMs: updatedMs,
      electricityRemain: remain,
      electricityRemainNum: remain,
      clearElectricityRemain: remain == null,
      electricityLow: isLow,
      electricityUpdatedAtMs: remain == null ? null : updatedMs,
      clearElectricityUpdatedAtMs: remain == null,
    );
    state = state.copyWith(
      snapshot: state.snapshot.copyWith(
        generatedAtMs: now.millisecondsSinceEpoch,
        campusStatus: nextStatus,
      ),
    );
    _scheduleDebouncedPush();
  }

  /// Records the current active library seat booking (or clears it when `null`).
  void recordLibraryBooking(
    ThudoWidgetLibraryBooking? booking, {
    DateTime? updatedAt,
  }) {
    if (_isSignedOutForDataUpdate()) {
      return;
    }
    final now = _now();
    final updatedMs = (updatedAt ?? now).millisecondsSinceEpoch;
    final nextStatus = state.snapshot.campusStatus.copyWith(
      fetchedAtMs: updatedMs,
      libraryBooking: booking,
      clearLibraryBooking: booking == null,
    );
    state = state.copyWith(
      snapshot: state.snapshot.copyWith(
        generatedAtMs: now.millisecondsSinceEpoch,
        campusStatus: nextStatus,
      ),
    );
    _scheduleDebouncedPush();
  }

  /// Records live dorm laundry availability into the widget snapshot.
  void recordLaundry({
    required String buildingName,
    required int freeWashers,
    required int totalWashers,
    required int freeDryers,
    required int totalDryers,
    int? soonestFreeMinutes,
    ThudoWidgetDataSource source = ThudoWidgetDataSource.live,
    DateTime? updatedAt,
  }) {
    if (_isSignedOutForDataUpdate()) {
      return;
    }
    final now = _now();
    final updatedMs = (updatedAt ?? now).millisecondsSinceEpoch;
    final nextLaundry = ThudoWidgetLaundrySection(
      fetchedAtMs: updatedMs,
      staleAfterSec: kThudoLaundryStaleAfterSec,
      source: source,
      buildingName: buildingName.trim(),
      freeWashers: freeWashers,
      totalWashers: totalWashers,
      freeDryers: freeDryers,
      totalDryers: totalDryers,
      soonestFreeMinutes: soonestFreeMinutes,
    );
    state = state.copyWith(
      snapshot: state.snapshot.copyWith(
        generatedAtMs: now.millisecondsSinceEpoch,
        laundry: nextLaundry,
      ),
    );
    _scheduleDebouncedPush();
  }

  /// Records TUNET campus network usage and balance into the widget snapshot.
  void recordTunet({
    double? usedGb,
    double? freeQuotaGb,
    double? balanceYuan,
    int? onlineDevices,
    ThudoWidgetDataSource source = ThudoWidgetDataSource.live,
    DateTime? updatedAt,
  }) {
    if (_isSignedOutForDataUpdate()) {
      return;
    }
    final now = _now();
    final updatedMs = (updatedAt ?? now).millisecondsSinceEpoch;
    final nextTunet = ThudoWidgetTunetSection(
      fetchedAtMs: updatedMs,
      staleAfterSec: kThudoTunetStaleAfterSec,
      source: source,
      usedGb: usedGb,
      freeQuotaGb: freeQuotaGb,
      balanceYuan: balanceYuan,
      onlineDevices: onlineDevices,
    );
    state = state.copyWith(
      snapshot: state.snapshot.copyWith(
        generatedAtMs: now.millisecondsSinceEpoch,
        tunet: nextTunet,
      ),
    );
    _scheduleDebouncedPush();
  }

  /// Records recent Web Learning (网络学堂) updates into the widget snapshot.
  void recordLearnUpdates({
    required int unreadCount,
    required List<ThudoWidgetLearnUpdateItem> items,
    ThudoWidgetDataSource source = ThudoWidgetDataSource.live,
    DateTime? updatedAt,
  }) {
    if (_isSignedOutForDataUpdate()) {
      return;
    }
    final now = _now();
    final updatedMs = (updatedAt ?? now).millisecondsSinceEpoch;
    final nextLearn = ThudoWidgetLearnUpdatesSection(
      fetchedAtMs: updatedMs,
      staleAfterSec: kThudoLearnUpdatesStaleAfterSec,
      source: source,
      unreadCount: unreadCount,
      items: List.unmodifiable(items.take(8)),
    );
    state = state.copyWith(
      snapshot: state.snapshot.copyWith(
        generatedAtMs: now.millisecondsSinceEpoch,
        learnUpdates: nextLearn,
      ),
    );
    _scheduleDebouncedPush();
  }

  /// Wipes all cached campus data sections in memory and in shared widget
  /// storage while keeping the current authentication state, account label,
  /// and user widget configuration intact.
  Future<void> clearCachedCampusData() async {
    if (!ref.mounted) return;
    final now = _now();
    _debounceTimer?.cancel();
    _debounceTimer = null;
    _hasSemesterScheduleEvents = false;
    _hasPushedOverviewSinceAuth = false;
    _lastPushedContentKey = null;
    _lastFailedContentKey = null;

    final cleared = ThudoWidgetSnapshot.empty(
      now: now,
      authState: state.snapshot.authState,
      config: state.snapshot.config,
    ).copyWith(accountLabel: state.snapshot.accountLabel);

    state = state.copyWith(snapshot: cleared, clearLastError: true);
    await _pushImmediately(cleared, force: true);
  }

  /// Cancels any pending debounce timer and pushes the latest snapshot now.
  Future<void> flushNow({bool force = false}) async {
    _debounceTimer?.cancel();
    _debounceTimer = null;
    await _pushImmediately(state.snapshot, force: force);
  }

  /// Synchronizes campus data and pushes an immediate snapshot update.
  Future<void> syncNow({bool forceRefresh = false}) async {
    if (!ref.mounted) return;
    final auth = ref.read(campusAuthProvider).value;
    if (forceRefresh && auth?.isAuthenticated == true) {
      try {
        await ref.read(overviewProvider.notifier).refresh(force: true);
      } on Object {
        // OverviewController retains its own error state; still flush snapshot.
      }
      if (!ref.mounted) return;
    }
    await flushNow(force: true);
    await refreshInstalledWidgets();
  }

  /// Called by the app lifecycle observer when the app returns to foreground.
  Future<void> onAppResumed() async {
    if (!ref.mounted) return;
    _armMidnightTimer();
    final auth = ref.read(campusAuthProvider).value;
    if (auth?.isAuthenticated == true) {
      _startDesktopPeriodicTimerIfNeeded(
        minutes: state.snapshot.config.desktopRefreshMinutes,
      );
      await syncNow(forceRefresh: false);
    } else {
      await refreshInstalledWidgets();
    }
  }

  /// Called by the app lifecycle observer when the app moves to background.
  Future<void> onAppBackgrounded() async {
    if (!ref.mounted) return;
    await flushNow();
  }

  /// Requests Android launcher widget pinning and refreshes installed widgets.
  Future<bool> requestPinWidget(ThudoWidgetKind kind) async {
    final ok = await _service.requestPinWidget(kind);
    await refreshInstalledWidgets();
    return ok;
  }

  /// Refreshes the list of currently installed native widgets.
  Future<void> refreshInstalledWidgets() async {
    if (!ref.mounted) return;
    final installed = await _service.getInstalledWidgets();
    if (!ref.mounted) return;
    state = state.copyWith(installedWidgets: installed);
  }

  void _scheduleDebouncedPush({Duration delay = debounceDuration}) {
    final contentKey = _contentKeyFor(state.snapshot);
    if (_lastFailedContentKey != null && _lastFailedContentKey == contentKey) {
      return;
    }
    _debounceTimer?.cancel();
    _debounceTimer = Timer(delay, () {
      if (!ref.mounted) return;
      unawaited(_pushImmediately(state.snapshot));
    });
  }

  String _contentKeyFor(ThudoWidgetSnapshot snapshot) =>
      snapshot.copyWith(generatedAtMs: 0).encode();

  Future<void> _pushImmediately(
    ThudoWidgetSnapshot snapshot, {
    bool force = false,
  }) async {
    final contentKey = _contentKeyFor(snapshot);
    if (!force &&
        _activePush == null &&
        _lastPushedContentKey != null &&
        _lastPushedContentKey == contentKey) {
      return;
    }
    if (_activePush != null) {
      _pendingPushAfterActive = true;
      if (force) {
        _pendingForcePushAfterActive = true;
      }
      return _activePush;
    }
    final work = () async {
      if (!ref.mounted) return;
      state = state.copyWith(isSyncing: true, clearLastError: true);
      try {
        final saved = await _service.pushSnapshot(snapshot);
        if (!ref.mounted) return;
        if (!saved) {
          _lastFailedContentKey = contentKey;
          state = state.copyWith(
            isSyncing: false,
            lastError: '小组件数据写入失败，请稍后重试',
          );
          return;
        }
        _lastFailedContentKey = null;
        _lastPushedContentKey = contentKey;
        state = state.copyWith(
          isSyncing: false,
          lastSyncedAt: _now(),
          clearLastError: true,
        );
      } on Object catch (error) {
        if (!ref.mounted) return;
        _lastFailedContentKey = contentKey;
        state = state.copyWith(
          isSyncing: false,
          lastError: thuKitErrorMessage(error),
        );
      } finally {
        _activePush = null;
        if (_pendingPushAfterActive && ref.mounted) {
          final nextForce = _pendingForcePushAfterActive;
          _pendingPushAfterActive = false;
          _pendingForcePushAfterActive = false;
          unawaited(_pushImmediately(state.snapshot, force: nextForce));
        }
      }
    }();
    _activePush = work;
    return work;
  }

  void _startDesktopPeriodicTimerIfNeeded({required int minutes}) {
    if (!_service.isDesktopPlatform) return;
    if (_desktopTimer != null && _desktopTimerMinutes == minutes) return;
    _restartDesktopPeriodicTimer(minutes: minutes);
  }

  void _restartDesktopPeriodicTimer({required int minutes}) {
    _desktopTimer?.cancel();
    _desktopTimer = null;
    _desktopTimerMinutes = null;
    if (!_service.isDesktopPlatform) return;
    final clampedMinutes = minutes.clamp(15, 60);
    _desktopTimerMinutes = clampedMinutes;
    _desktopTimer = Timer.periodic(Duration(minutes: clampedMinutes), (_) {
      if (!ref.mounted) return;
      final auth = ref.read(campusAuthProvider).value;
      if (auth?.isAuthenticated == true) {
        unawaited(syncNow(forceRefresh: false));
      } else {
        _stopDesktopPeriodicTimer();
      }
    });
  }

  void _stopDesktopPeriodicTimer() {
    _desktopTimer?.cancel();
    _desktopTimer = null;
    _desktopTimerMinutes = null;
  }

  void _armMidnightTimer() {
    _midnightTimer?.cancel();
    final nowUtc = _now().toUtc();
    final wall = campusWallTime(nowUtc);
    final nextMidnightRolloverUtc = DateTime.utc(
      wall.year,
      wall.month,
      wall.day + 1,
      0,
      0,
      5,
    ).subtract(const Duration(hours: 8));
    final delay = nextMidnightRolloverUtc.difference(nowUtc);
    if (delay.isNegative) return;
    _midnightTimer = Timer(delay, () {
      if (!ref.mounted) return;
      _armMidnightTimer();
      if (state.snapshot.authState != ThudoWidgetAuthState.signedOut) {
        unawaited(syncNow(forceRefresh: false));
      }
    });
  }
}

ThudoWidgetAuthState _mapAuthPhase(CampusAuthPhase? phase) => switch (phase) {
  CampusAuthPhase.authenticated => ThudoWidgetAuthState.authenticated,
  CampusAuthPhase.expired => ThudoWidgetAuthState.expired,
  CampusAuthPhase.requiresSecondFactor => ThudoWidgetAuthState.secondFactor,
  CampusAuthPhase.authenticating => ThudoWidgetAuthState.expired,
  CampusAuthPhase.signedOut || null => ThudoWidgetAuthState.signedOut,
};

String? _normalizeAccount(String? username) {
  final trimmed = username?.trim();
  if (trimmed == null || trimmed.isEmpty) return null;
  return trimmed;
}

DateTime _campusDayStartWall(DateTime instant) {
  final wall = campusWallTime(instant);
  return DateTime.utc(wall.year, wall.month, wall.day);
}

ThudoWidgetScheduleEvent? _courseToWidgetEvent(
  Course course, {
  required int index,
  required DateTime baseDate,
}) {
  final startHm = _parseHm(course.startTime);
  final endHm = _parseHm(course.endTime);

  DateTime? startUtc;
  if (startHm != null) {
    startUtc = DateTime.utc(
      baseDate.year,
      baseDate.month,
      baseDate.day,
      startHm.$1,
      startHm.$2,
    ).subtract(const Duration(hours: 8));
  }

  DateTime? endUtc;
  if (course.endsAt != null) {
    // Course.endsAt is campus wall-clock DateTime (UTC fields = UTC+8 wall).
    endUtc = course.endsAt!.subtract(const Duration(hours: 8));
  } else if (endHm != null) {
    endUtc = DateTime.utc(
      baseDate.year,
      baseDate.month,
      baseDate.day,
      endHm.$1,
      endHm.$2,
    ).subtract(const Duration(hours: 8));
  }

  if (startUtc == null && endUtc == null) {
    return null;
  }
  startUtc ??= endUtc!.subtract(const Duration(minutes: 95));
  endUtc ??= startUtc.add(const Duration(minutes: 95));
  if (!endUtc.isAfter(startUtc)) {
    endUtc = startUtc.add(const Duration(minutes: 45));
  }

  return ThudoWidgetScheduleEvent(
    id: course.courseId != null && course.courseId!.trim().isNotEmpty
        ? '${course.courseId!.trim()}-${startUtc.millisecondsSinceEpoch}'
        : 'overview-$index-${startUtc.millisecondsSinceEpoch}',
    title: course.title,
    location: course.location,
    kind: course.isExam ? 'exam' : 'course',
    startsAtMs: startUtc.millisecondsSinceEpoch,
    endsAtMs: endUtc.millisecondsSinceEpoch,
    startLabel: course.startTime,
    endLabel: course.endTime,
    accentHex: colorToAccentHex(course.accent),
  );
}

(int, int)? _parseHm(String raw) {
  final match = RegExp(r'(\d{1,2}):(\d{2})').firstMatch(raw.trim());
  if (match == null) return null;
  final h = int.tryParse(match[1]!);
  final m = int.tryParse(match[2]!);
  if (h == null || m == null || h < 0 || h > 23 || m < 0 || m > 59) {
    return null;
  }
  return (h, m);
}

(int, int, int, int) _parseExamTimeRange(String session, String raw) {
  final combined = '$session $raw';
  final matches = RegExp(r'(\d{1,2})[:：](\d{2})').allMatches(combined).toList();
  if (matches.length >= 2) {
    final sh = int.tryParse(matches[0].group(1)!) ?? 9;
    final sm = int.tryParse(matches[0].group(2)!) ?? 0;
    final eh = int.tryParse(matches[1].group(1)!) ?? (sh + 2);
    final em = int.tryParse(matches[1].group(2)!) ?? sm;
    if (sh >= 0 && sh <= 23 && sm >= 0 && sm <= 59 && eh >= 0 && eh <= 23 && em >= 0 && em <= 59) {
      return (sh, sm, eh, em);
    }
  }
  if (combined.contains('上午')) return (8, 30, 10, 30);
  if (combined.contains('下午')) return (14, 0, 16, 0);
  if (combined.contains('晚上') || combined.contains('晚')) return (19, 0, 21, 0);
  return (9, 0, 11, 0);
}

double? _extractAmountFromGlance(ServiceGlanceData data) {
  if (data.visualSpec case final GlanceThresholdBarSpec bar) {
    return bar.value;
  }
  if (data.visualSpec case final GlanceSparklineSpec spark when spark.points.isNotEmpty) {
    return spark.points.last;
  }
  final match = RegExp(r'(-?\d+(?:\.\d+)?)').firstMatch(data.headline);
  if (match == null) return null;
  return double.tryParse(match.group(1)!);
}

String _cleanWidgetTodoDescription(String? raw) {
  if (raw == null) return '';
  var text = raw.trim();
  for (final prefix in const ['课程：', '课程:', '所属课程：', '所属课程:']) {
    if (text.startsWith(prefix)) {
      text = text.substring(prefix.length).trim();
      break;
    }
  }
  return text;
}
