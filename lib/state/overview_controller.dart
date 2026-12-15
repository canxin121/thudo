import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:thudo/core/refresh_policy.dart';
import 'package:thudo/data/overview_repository.dart';
import 'package:thudo/data/campus_runtime.dart';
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

class OverviewController extends AsyncNotifier<OverviewData> {
  Future<OverviewData>? _initial;
  Future<void>? _refresh;
  int _generation = 0;

  @override
  FutureOr<OverviewData> build() {
    final generation = ++_generation;
    _refresh = null;
    ref.onDispose(() => _generation++);
    final repository = ref.watch(overviewRepositoryProvider);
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

  Future<void> _hydrateCachedScheduleOverlay(
    OverviewReader repository,
    int generation, {
    bool allowReplaceTomorrow = false,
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
          initialCurrent.source == OverviewSource.cache &&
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
          current.source == OverviewSource.cache &&
          current.sectionErrors.schedule == null;
      final applyTomorrow =
          snapshot.tomorrowCourses.isNotEmpty &&
          (allowReplaceTomorrow || current.tomorrowCourses.isEmpty);
      final applyWeek =
          current.currentWeek == null &&
          snapshot.currentWeek != null &&
          snapshot.currentWeek! > 0;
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
