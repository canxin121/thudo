import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:thudo/core/refresh_policy.dart';
import 'package:thudo/core/service_data_sync.dart';
import 'package:thudo/data/campus_clock.dart';
import 'package:thudo/data/overview_repository.dart';
import 'package:thudo/data/semester_schedule_repository.dart';
import 'package:thudo/data/thukit_failure.dart';
import 'package:thudo/features/overview/overview_data.dart';
import 'package:thudo/state/campus_auth_controller.dart';
import 'package:thudo/state/thukit_client_provider.dart';
import 'package:thukit/core.dart' show ReadPolicy, ThuKitException;

final overviewRepositoryProvider = Provider<OverviewReader>((ref) {
  final clientFuture = ref.watch(thuKitClientProvider.future);
  return ThuKitCompositeOverviewRepository(clientFuture: clientFuture);
});

final overviewProvider =
    AsyncNotifierProvider.autoDispose<OverviewController, OverviewData>(
      OverviewController.new,
      retry: (_, _) => null,
    );

String? _sdkFailureCode(Object error) {
  if (error is ThuKitFailure) return error.code;
  if (error is ThuKitException) return error.code;
  return null;
}

bool _isSessionOrAuthError(Object error) {
  const authCodes = {
    'session_required',
    'session_expired',
    'authentication_rejected',
    'interaction_required',
    'unauthenticated',
  };
  final code = _sdkFailureCode(error);
  return code != null && authCodes.contains(code);
}

bool _isExpectedMissingScheduleError(Object error) {
  if (error is UnimplementedError || error is UnsupportedError) {
    return true;
  }
  const expectedMissingCodes = {'cache_miss', 'not_available', 'unsupported'};
  final code = _sdkFailureCode(error);
  return code != null && expectedMissingCodes.contains(code);
}

/// Unified `thuKitClientProvider`-backed semester schedule provider for the
/// homepage ("今明课程" and current teaching week chip).
///
/// Reads the editable schedule workspace via `client.registrar.scheduleWorkspace()`
/// (falling back to `client.registrar.semesterSchedule()`), sharing the same
/// backend pipeline as `SemesterSchedulePage`. Listens to [ServiceDataSyncBus]
/// for `'schedule'` updates so edits or refreshes stay in sync.
final overviewSemesterScheduleProvider =
    FutureProvider.autoDispose<SemesterScheduleReport?>((ref) async {
      var lastRevision = ServiceDataSyncBus.instance.revisionOf('schedule');
      var notifyingSelf = false;
      void handleSync() {
        if (!ref.mounted || notifyingSelf) return;
        final nextRevision = ServiceDataSyncBus.instance.revisionOf('schedule');
        if (nextRevision != lastRevision) {
          lastRevision = nextRevision;
          ref.invalidateSelf();
        }
      }

      ServiceDataSyncBus.instance.addListener(handleSync);
      ref.onDispose(() => ServiceDataSyncBus.instance.removeListener(handleSync));

      final client = await ref.watch(thuKitClientProvider.future);
      if (!ref.mounted) return null;

      final gateway = ThuKitScheduleWorkspaceGateway(client);
      SemesterScheduleModel? report;
      // Phase 1: 0ms CacheOnly disk read so homepage timetable & teaching week
      // render instantaneously on cold start without blocking on network.
      try {
        final cachedWs = await gateway.loadScheduleWorkspace(
          policy: ReadPolicy.cacheOnly,
        );
        report = cachedWs.schedule;
      } on Object {
        try {
          report = await gateway.loadSemesterSchedule(
            policy: ReadPolicy.cacheOnly,
          );
        } on Object {
          report = null;
        }
      }

      if (report != null) {
        final cachedAt = parseCampusInstant(report.generatedAt);
        final shouldRevalidate =
            report.source != 'live' &&
            (report.status == 'stale' ||
                ServiceRefreshCoordinator.instance.shouldAutoRefreshOnStartup(
                  'schedule',
                  observedAt: cachedAt,
                ));
        if (shouldRevalidate) {
          unawaited(() async {
            try {
              final freshWs = await gateway.loadScheduleWorkspace(
                policy: ReadPolicy.refresh,
              );
              if (freshWs.schedule.source == 'live') {
                ServiceRefreshCoordinator.instance.recordSuccess(
                  'schedule',
                  at: parseCampusInstant(freshWs.schedule.generatedAt),
                );
                ServiceDataSyncBus.instance.notifyUpdated('schedule');
              }
            } on Object {
              ServiceRefreshCoordinator.instance.recordFailure('schedule');
            }
          }());
        }
      } else {
        // Phase 2: Cache miss — fall back to normal live/preferFreshCache fetch.
        try {
          final workspace = await gateway.loadScheduleWorkspace(
            policy: ReadPolicy.preferFreshCache,
          );
          report = workspace.schedule;
        } on Object catch (workspaceError) {
          if (_isSessionOrAuthError(workspaceError)) {
            rethrow;
          }
          try {
            report = await gateway.loadSemesterSchedule(
              policy: ReadPolicy.preferFreshCache,
            );
          } on Object catch (scheduleError) {
            if (_isExpectedMissingScheduleError(scheduleError)) {
              return null;
            }
            rethrow;
          }
        }
      }
      if (report.source == 'live') {
        notifyingSelf = true;
        try {
          ServiceDataSyncBus.instance.notifyUpdated('schedule');
        } finally {
          lastRevision = ServiceDataSyncBus.instance.revisionOf('schedule');
          notifyingSelf = false;
        }
      }
      return report;
    }, retry: (_, _) => null);

class OverviewController extends AsyncNotifier<OverviewData> {
  Future<OverviewData>? _initial;
  Future<void>? _refresh;
  Future<void>? _rehydrate;
  int _generation = 0;

  @override
  FutureOr<OverviewData> build() {
    final generation = ++_generation;
    _refresh = null;
    _rehydrate = null;
    final repository = ref.watch(overviewRepositoryProvider);
    var lastScheduleRevision = ServiceDataSyncBus.instance.revisionOf(
      'schedule',
    );
    var lastLearnRevision = ServiceDataSyncBus.instance.revisionOf('learn');
    void handleServiceSync() {
      if (!ref.mounted || generation != _generation) return;
      final nextScheduleRevision = ServiceDataSyncBus.instance.revisionOf(
        'schedule',
      );
      final nextLearnRevision = ServiceDataSyncBus.instance.revisionOf('learn');
      final scheduleChanged = nextScheduleRevision != lastScheduleRevision;
      final learnChanged = nextLearnRevision != lastLearnRevision;
      if (!scheduleChanged && !learnChanged) return;
      lastScheduleRevision = nextScheduleRevision;
      lastLearnRevision = nextLearnRevision;
      if (state.value == null) return;
      if (learnChanged) {
        unawaited(_rehydrateCachedOverview(repository, generation));
      } else if (scheduleChanged) {
        unawaited(
          _hydrateCachedScheduleOverlay(
            repository,
            generation,
            allowReplaceTomorrow: true,
            forceOverlayToday: true,
          ),
        );
      }
    }

    ServiceDataSyncBus.instance.addListener(handleServiceSync);
    ref.onDispose(() {
      _generation++;
      ServiceDataSyncBus.instance.removeListener(handleServiceSync);
    });
    return _initial = () async {
      try {
        final cached = await repository.loadCached();
        if (!ref.mounted || generation != _generation) {
          throw StateError('概览会话已改变');
        }
        final result = cached ?? await repository.load();
        if (!ref.mounted || generation != _generation) {
          throw StateError('概览会话已改变');
        }
        if (result.source == OverviewSource.cache ||
            result.tomorrowCourses.isEmpty ||
            result.currentWeek == null) {
          Future<void>.microtask(
            () => _hydrateCachedScheduleOverlay(repository, generation),
          );
        }
        return result;
      } on Object catch (error) {
        if (ref.mounted && generation == _generation) {
          _notifySessionSyncIfNeeded(error);
        }
        rethrow;
      }
    }();
  }

  void _notifySessionSyncIfNeeded(Object error) {
    if (!_isSessionOrAuthError(error) || !ref.mounted) return;
    // ignore: deprecated_member_use
    if (ref.exists(campusAuthProvider)) {
      unawaited(ref.read(campusAuthProvider.notifier).synchronizeFromRuntime());
    }
  }

  Future<void> _rehydrateCachedOverview(
    OverviewReader repository,
    int generation,
  ) {
    if (_refresh != null) return Future<void>.value();
    if (_rehydrate != null) return _rehydrate!;
    final work = () async {
      try {
        final cached = await repository.loadCached();
        if (!ref.mounted || generation != _generation || cached == null) {
          return;
        }
        final previous = state.value;
        final merged = cached.withCachedScheduleOverlay(
          tomorrowCourses:
              cached.tomorrowCourses.isEmpty &&
                  previous != null &&
                  previous.tomorrowCourses.isNotEmpty
              ? previous.tomorrowCourses
              : null,
          currentWeek: cached.currentWeek == null
              ? previous?.currentWeek
              : null,
          weekCount: cached.weekCount == null ? previous?.weekCount : null,
        );
        state = AsyncData(merged);
        if (cached.source == OverviewSource.cache ||
            cached.tomorrowCourses.isEmpty ||
            cached.currentWeek == null) {
          await _hydrateCachedScheduleOverlay(
            repository,
            generation,
            allowReplaceTomorrow: true,
            forceOverlayToday: true,
          );
        }
      } on Object {
        // Keep current overview visible if lightweight cache re-hydration fails.
      } finally {
        if (generation == _generation) _rehydrate = null;
      }
    }();
    _rehydrate = work;
    return work;
  }

  Future<void> _hydrateCachedScheduleOverlay(
    OverviewReader repository,
    int generation, {
    bool allowReplaceTomorrow = false,
    bool forceOverlayToday = false,
  }) async {
    if (state.value == null && _initial != null) {
      await _initial!.then<void>((_) {}, onError: (Object _, StackTrace _) {});
    }
    if (!ref.mounted || generation != _generation) return;
    final initialCurrent = state.value;
    if (initialCurrent == null) return;

    if (repository is OverviewCachedScheduleReader) {
      final reader = repository as OverviewCachedScheduleReader;
      final shouldOverlayToday =
          (forceOverlayToday || initialCurrent.source == OverviewSource.cache) &&
          initialCurrent.sectionErrors.schedule == null;
      final snapshot = await reader.loadCachedScheduleSnapshot(
        overviewDate: initialCurrent.date,
        overlayToday: shouldOverlayToday,
      );
      if (!ref.mounted || generation != _generation || snapshot == null) {
        return;
      }
      final current = state.value;
      if (current == null) return;

      final applyToday =
          snapshot.replaceTodayCourses &&
          (forceOverlayToday || current.source == OverviewSource.cache) &&
          current.sectionErrors.schedule == null;
      final applyTomorrow = forceOverlayToday
          ? (snapshot.tomorrowCourses.isNotEmpty ||
                current.tomorrowCourses.isNotEmpty)
          : (snapshot.tomorrowCourses.isNotEmpty &&
                (allowReplaceTomorrow || current.tomorrowCourses.isEmpty));
      final applyWeek =
          snapshot.currentWeek != null &&
          snapshot.currentWeek! > 0 &&
          (current.currentWeek == null || forceOverlayToday);
      if (!applyToday && !applyTomorrow && !applyWeek) return;

      state = AsyncData(
        current.withCachedScheduleOverlay(
          courses: applyToday ? snapshot.todayCourses : null,
          nextSchedule: applyToday ? snapshot.nextSchedule : null,
          replaceNextSchedule: applyToday,
          tomorrowCourses: applyTomorrow ? snapshot.tomorrowCourses : null,
          currentWeek: applyWeek ? snapshot.currentWeek : null,
          weekCount: applyWeek ? snapshot.weekCount : null,
        ),
      );
      return;
    }

    if (repository is! OverviewTomorrowCacheReader) return;
    final tomorrowReader = repository as OverviewTomorrowCacheReader;
    final tomorrow = await tomorrowReader.loadCachedTomorrowCourses();
    if (!ref.mounted || generation != _generation || tomorrow.isEmpty) {
      return;
    }
    final current = state.value;
    if (current == null ||
        (!allowReplaceTomorrow && current.tomorrowCourses.isNotEmpty)) {
      return;
    }
    state = AsyncData(current.withTomorrowCourses(tomorrow));
  }

  Future<void> refresh({bool force = true}) {
    if (_refresh != null) return _refresh!;
    if (state.isLoading && !state.hasValue && _initial != null) {
      return _initial!.then<void>((_) {}, onError: (Object _, StackTrace _) {});
    }
    if (force) {
      ServiceRefreshCoordinator.instance.clearBackoff('overview');
    }
    final generation = _generation;
    final previous = state.value;
    state = previous == null
        ? const AsyncLoading()
        : AsyncData(previous.withRefresh(refreshing: true));
    final repository = ref.read(overviewRepositoryProvider);
    final work = () async {
      try {
        final rawResult = await (force
            ? repository.refresh()
            : repository.load());
        final result = rawResult.withCachedScheduleOverlay(
          tomorrowCourses:
              rawResult.tomorrowCourses.isEmpty &&
                  previous != null &&
                  previous.tomorrowCourses.isNotEmpty
              ? previous.tomorrowCourses
              : null,
          currentWeek:
              rawResult.currentWeek == null ? previous?.currentWeek : null,
          weekCount: rawResult.weekCount == null ? previous?.weekCount : null,
        );
        if (result.source == OverviewSource.live) {
          ServiceRefreshCoordinator.instance.recordSuccess(
            'overview',
            at: result.generatedAt,
          );
        }
        if (ref.mounted && generation == _generation) {
          state = AsyncData(result);
          if (rawResult.source == OverviewSource.cache ||
              rawResult.tomorrowCourses.isEmpty ||
              rawResult.currentWeek == null) {
            unawaited(
              _hydrateCachedScheduleOverlay(
                repository,
                generation,
                allowReplaceTomorrow: true,
              ),
            );
          }
        }
      } on Object catch (error, stack) {
        ServiceRefreshCoordinator.instance.recordFailure('overview');
        if (!ref.mounted || generation != _generation) return;
        _notifySessionSyncIfNeeded(error);
        final fallbackError = (error is ThuKitFailure || error is ThuKitException)
            ? '${overviewFailureMessage(error)}（当前显示上次成功读取的内容）'
            : '更新未完成，正在显示上次成功读取的内容';
        state = previous == null
            ? AsyncError(error, stack)
            : AsyncData(
                previous.withRefresh(
                  refreshing: false,
                  error: fallbackError,
                ),
              );
      } finally {
        if (generation == _generation) _refresh = null;
      }
    }();
    _refresh = work;
    return work;
  }
}
