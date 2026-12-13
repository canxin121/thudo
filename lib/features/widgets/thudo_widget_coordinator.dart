import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:widgets_kit/widgets_kit.dart';

import '../../core/course_color.dart';
import '../../data/campus_clock.dart';
import '../../data/campus_runtime.dart';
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

  Timer? _debounceTimer;
  Timer? _desktopTimer;
  int? _desktopTimerMinutes;
  Timer? _midnightTimer;
  Future<void>? _activePush;
  bool _pendingPushAfterActive = false;
  bool _hasSemesterScheduleEvents = false;
  String? _lastAccountUsername;

  DateTime _now() => ref.read(thudoWidgetClockProvider)();

  ThudoWidgetSyncService get _service =>
      ref.read(thudoWidgetSyncServiceProvider);

  @override
  ThudoWidgetCoordinatorState build() {
    ref.onDispose(_disposeTimersAndHooks);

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
      ),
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

    ref.listen<AsyncValue<ThosPending>>(thosPendingProvider, (previous, next) {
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

    unawaited(_bootstrap(initialAuth));
    _armMidnightTimer();
    if (initialAuth?.isAuthenticated == true) {
      _startDesktopPeriodicTimerIfNeeded(
        minutes: initialConfig.desktopRefreshMinutes,
      );
    }

    return initialState;
  }

  void _disposeTimersAndHooks() {
    _debounceTimer?.cancel();
    _debounceTimer = null;
    _desktopTimer?.cancel();
    _desktopTimer = null;
    _desktopTimerMinutes = null;
    _midnightTimer?.cancel();
    _midnightTimer = null;
    ThudoWidgetSyncService.registerBackgroundRefreshHandler(null);
  }

  Future<void> _bootstrap(CampusAuthState? initialAuth) async {
    final service = _service;
    await service.initialize();
    if (!ref.mounted) return;

    final pinSupported = await service.isPinSupported();
    final installed = await service.getInstalledWidgets();
    if (!ref.mounted) return;

    var nextState = state.copyWith(
      pinSupported: pinSupported,
      installedWidgets: installed,
    );

    if (initialAuth == null || initialAuth.phase != CampusAuthPhase.signedOut) {
      final saved = await service.loadSavedSnapshot();
      if (!ref.mounted) return;
      if (saved != null &&
          state.snapshot.schedule.events.isEmpty &&
          state.snapshot.todos.items.isEmpty &&
          state.snapshot.campusStatus.fetchedAtMs == 0) {
        final mappedAuth = initialAuth == null
            ? saved.authState
            : _mapAuthPhase(initialAuth.phase);
        final currentConfig = ref.read(thudoWidgetConfigProvider);
        nextState = nextState.copyWith(
          snapshot: saved
              .withAuthState(
                mappedAuth,
                accountLabel:
                    _normalizeAccount(initialAuth?.username) ??
                    saved.accountLabel,
                now: _now(),
              )
              .copyWith(config: currentConfig),
        );
      }
    }

    state = nextState;

    // If overview data is already loaded at bootstrap time, capture it.
    final currentOverview = ref.read(overviewProvider).value;
    if (currentOverview != null && !currentOverview.isLoading) {
      _handleOverviewUpdate(currentOverview);
    }

    final currentThos = ref.read(thosPendingProvider).value;
    if (currentThos != null) {
      _handleThosPendingUpdate(currentThos);
    }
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

  void _handleThosPendingUpdate(ThosPending pending) {
    if (state.snapshot.authState == ThudoWidgetAuthState.signedOut) {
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
    if (state.snapshot.authState == ThudoWidgetAuthState.signedOut) {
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
      _stopDesktopPeriodicTimer();
      _debounceTimer?.cancel();
      _debounceTimer = null;
      final scrubbed = state.snapshot.scrubForSignedOut(now: now);
      state = state.copyWith(snapshot: scrubbed, clearLastError: true);
      unawaited(_pushImmediately(scrubbed));
      return;
    }

    if (switchedAccount) {
      _hasSemesterScheduleEvents = false;
      final scrubbed = ThudoWidgetSnapshot.empty(
        now: now,
        authState: _mapAuthPhase(auth.phase),
        config: state.snapshot.config,
      ).copyWith(accountLabel: nextAccount);
      _lastAccountUsername = nextAccount;
      state = state.copyWith(snapshot: scrubbed, clearLastError: true);
      unawaited(_pushImmediately(scrubbed));
    } else if (nextAccount != null) {
      _lastAccountUsername = nextAccount;
    }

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
      unawaited(flushNow());
    } else {
      _stopDesktopPeriodicTimer();
      _scheduleDebouncedPush();
    }
  }

  void _handleOverviewUpdate(OverviewData overview) {
    if (state.snapshot.authState == ThudoWidgetAuthState.signedOut) {
      return;
    }
    final now = _now();
    final fetchedAtMs = (overview.generatedAt ?? now).millisecondsSinceEpoch;
    final source = switch (overview.source) {
      OverviewSource.live => ThudoWidgetDataSource.live,
      OverviewSource.cache => ThudoWidgetDataSource.cache,
      OverviewSource.unknown => ThudoWidgetDataSource.unavailable,
    };

    // Todos section from OverviewData.
    final partitioned = partitionTodos(overview.todos, now: now);
    final orderedTodos = <TodoItem>[
      ...partitioned.upcoming,
      ...partitioned.overdue,
    ];
    final widgetTodos = <ThudoWidgetTodoItem>[
      for (final item in orderedTodos.take(12))
        ThudoWidgetTodoItem(
          title: item.title,
          dueLabel: item.dueLabel,
          dueAtMs: item.dueAtUtc?.millisecondsSinceEpoch ?? 0,
          description: item.description ?? '',
          isCompleted: item.isCompleted,
        ),
    ];
    final pendingCount =
        overview.pendingTodoCount ??
        overview.todos.where((t) => !t.isCompleted).length;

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
    var nextSchedule = state.snapshot.schedule;
    if (source != ThudoWidgetDataSource.unavailable &&
        (!_hasSemesterScheduleEvents ||
            state.snapshot.schedule.events.isEmpty)) {
      final baseDate =
          (overview.date != null
              ? parseCampusCalendarDate(overview.date!)
              : null) ??
          _campusDayStartWall(now);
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
    _scheduleDebouncedPush();
  }

  /// Records a validated full-semester schedule report and projects course
  /// events overlapping `[today, today + 3 days)` plus upcoming exams (up to
  /// 60 days ahead) in campus wall time into the widget snapshot.
  void recordSemesterSchedule(SemesterScheduleReport report) {
    if (state.snapshot.authState == ThudoWidgetAuthState.signedOut) {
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
      final startUtc = parseCampusInstant(dto.startsAt);
      final endUtc = dto.endsAt == null
          ? null
          : parseCampusInstant(dto.endsAt!);
      if (startUtc == null || endUtc == null) continue;
      final isExam = dto.kind.trim() == 'exam';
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
          kind: dto.kind.trim().isEmpty ? 'course' : dto.kind.trim(),
          startsAtMs: startUtc.millisecondsSinceEpoch,
          endsAtMs: endUtc.millisecondsSinceEpoch,
          startLabel: formatCampusHm(startUtc),
          endLabel: formatCampusHm(endUtc),
          accentHex: colorToAccentHex(accent),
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

  /// Records the latest campus card balance into the widget snapshot.
  void recordCampusCard({required double? balance, DateTime? updatedAt}) {
    if (state.snapshot.authState == ThudoWidgetAuthState.signedOut) {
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
    if (state.snapshot.authState == ThudoWidgetAuthState.signedOut) {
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
    if (state.snapshot.authState == ThudoWidgetAuthState.signedOut) {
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
    if (state.snapshot.authState == ThudoWidgetAuthState.signedOut) {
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
    if (state.snapshot.authState == ThudoWidgetAuthState.signedOut) {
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
    if (state.snapshot.authState == ThudoWidgetAuthState.signedOut) {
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

  /// Cancels any pending debounce timer and pushes the latest snapshot now.
  Future<void> flushNow() async {
    _debounceTimer?.cancel();
    _debounceTimer = null;
    await _pushImmediately(state.snapshot);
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
    await flushNow();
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

  void _scheduleDebouncedPush() {
    _debounceTimer?.cancel();
    _debounceTimer = Timer(debounceDuration, () {
      if (!ref.mounted) return;
      unawaited(_pushImmediately(state.snapshot));
    });
  }

  Future<void> _pushImmediately(ThudoWidgetSnapshot snapshot) async {
    if (_activePush != null) {
      _pendingPushAfterActive = true;
      return _activePush;
    }
    final work = () async {
      if (!ref.mounted) return;
      state = state.copyWith(isSyncing: true, clearLastError: true);
      try {
        await _service.pushSnapshot(snapshot);
        if (!ref.mounted) return;
        state = state.copyWith(
          isSyncing: false,
          lastSyncedAt: _now(),
          clearLastError: true,
        );
      } on Object catch (error) {
        if (!ref.mounted) return;
        state = state.copyWith(isSyncing: false, lastError: error.toString());
      } finally {
        _activePush = null;
        if (_pendingPushAfterActive && ref.mounted) {
          _pendingPushAfterActive = false;
          unawaited(_pushImmediately(state.snapshot));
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
    id: course.courseId ?? 'overview-$index-${startUtc.millisecondsSinceEpoch}',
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
