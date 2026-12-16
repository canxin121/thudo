import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:thudo/core/refresh_policy.dart';
import 'package:thudo/core/service_data_sync.dart';
import 'package:thudo/data/overview_repository.dart';
import 'package:thudo/data/campus_runtime.dart';
import 'package:thudo/data/semester_schedule_repository.dart';
import 'package:thudo/features/overview/overview_data.dart';

import 'campus_auth_controller.dart';

final overviewRepositoryProvider = Provider<OverviewReader>((ref) {
  final runtime = ref.watch(campusRuntimeProvider.future);
  return OverviewRepository(
    peekLoader: ({required date}) async {
      final gateway = await runtime;
      return gateway is OverviewSnapshotRuntimeGateway
          ? (gateway as OverviewSnapshotRuntimeGateway).peekOverview(date: date)
          : null;
    },
    refreshLoader: ({required date}) async {
      final gateway = await runtime;
      return gateway is OverviewSnapshotRuntimeGateway
          ? (gateway as OverviewSnapshotRuntimeGateway).refreshOverview(
              date: date,
            )
          : gateway.loadOverview(date: date);
    },
    cachedWorkspaceLoader: () async {
      final gateway = await runtime;
      if (gateway is! SwrPolicyRuntimeGateway) return null;
      final swr = gateway as SwrPolicyRuntimeGateway;
      try {
        return await swr.loadScheduleWorkspaceWithPolicy(
          RuntimeReadPolicy.cacheOnly,
        );
      } on Object {
        return null;
      }
    },
    cachedScheduleLoader: () async {
      final gateway = await runtime;
      if (gateway is! SwrPolicyRuntimeGateway) return null;
      final swr = gateway as SwrPolicyRuntimeGateway;
      try {
        return await swr.loadSemesterScheduleWithPolicy(
          RuntimeReadPolicy.cacheOnly,
        );
      } on Object {
        return null;
      }
    },
    loader: ({required date}) async {
      final gateway = await runtime;
      try {
        return await gateway.loadOverview(date: date);
      } finally {
        if (ref.mounted && gateway is! CampusRuntimeStatusSource) {
          unawaited(
            ref.read(campusAuthProvider.notifier).synchronizeFromRuntime(),
          );
        }
      }
    },
  );
});

final overviewProvider =
    AsyncNotifierProvider.autoDispose<OverviewController, OverviewData>(
      OverviewController.new,
      retry: (_, _) => null,
    );

/// Unified `campusRuntimeProvider`-backed semester schedule provider for the
/// homepage ("今明课程" and current teaching week chip).
///
/// Reads Rust's `registrar-semester-schedule-v1` cache via [CampusRuntime]
/// (`cacheOnly` first, then `preferFreshCache` once when authenticated and
/// overview is live), sharing the exact same pipeline and disk cache as
/// `SemesterSchedulePage`. Listens to [ServiceDataSyncBus] for `'schedule'`
/// updates so edits or refreshes in `SemesterSchedulePage` stay in sync.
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

      final gateway = await ref.watch(campusRuntimeProvider.future);
      if (!ref.mounted) return null;

      if (gateway is SwrPolicyRuntimeGateway) {
        final swr = gateway as SwrPolicyRuntimeGateway;
        try {
          if (gateway is ScheduleEditingRuntimeGateway) {
            final cachedWorkspace = await swr.loadScheduleWorkspaceWithPolicy(
              RuntimeReadPolicy.cacheOnly,
            );
            return cachedWorkspace.schedule;
          }
          return await swr.loadSemesterScheduleWithPolicy(
            RuntimeReadPolicy.cacheOnly,
          );
        } on Object {
          // Cache miss: fall through to preferFreshCache only when live.
        }
        if (!ref.mounted) return null;

        // ignore: deprecated_member_use
        final authState = ref.exists(campusAuthProvider)
            ? ref.read(campusAuthProvider).asData?.value
            : null;
        // ignore: deprecated_member_use
        final overviewState = ref.exists(overviewProvider)
            ? ref.read(overviewProvider).asData?.value
            : null;
        final canFetchLive =
            (authState == null || authState.isAuthenticated) &&
            (overviewState == null ||
                overviewState.source == OverviewSource.live);
        if (!canFetchLive) return null;

        try {
          final SemesterScheduleReport report;
          if (gateway is ScheduleEditingRuntimeGateway) {
            final workspace = await swr.loadScheduleWorkspaceWithPolicy(
              RuntimeReadPolicy.preferFreshCache,
            );
            report = workspace.schedule;
          } else {
            report = await swr.loadSemesterScheduleWithPolicy(
              RuntimeReadPolicy.preferFreshCache,
            );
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
        } on Object {
          return null;
        }
      }

      if (gateway is ScheduleEditingRuntimeGateway) {
        try {
          final workspace = await (gateway as ScheduleEditingRuntimeGateway)
              .loadScheduleWorkspace();
          return workspace.schedule;
        } on Object {
          return null;
        }
      }
      if (gateway is SemesterScheduleRuntimeGateway) {
        try {
          return await (gateway as SemesterScheduleRuntimeGateway)
              .loadSemesterSchedule();
        } on Object {
          return null;
        }
      }
      return null;
    });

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
    }();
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
        state = previous == null
            ? AsyncError(error, stack)
            : AsyncData(
                previous.withRefresh(
                  refreshing: false,
                  error: '更新未完成，正在显示上次成功读取的内容',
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
