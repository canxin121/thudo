import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'swr_async_value.dart';
import 'package:thukit/classrooms.dart' as sdk;
import 'package:thukit/read.dart' as provenance;

import '../core/service_data_sync.dart';
import '../data/thukit_classrooms_read.dart';
import '../data/thukit_failure.dart';
import 'thukit_client_provider.dart';

/// The app-scope classrooms reader. It resolves to the one Client created by
/// [thuKitClientProvider]; offline tests override this provider with a
/// deterministic fake. Until the production route switches, the legacy
/// classroom repository remains the only live path.
final thuKitClassroomsReadProvider =
    FutureProvider<ThuKitClassroomsRead>((ref) async {
      final client = await ref.watch(thuKitClientProvider.future);
      return ClientClassroomsRead(client);
    });

/// Message mapping for classroom failures shown to the user. Only the SDK's
/// structured error or the generic fallback may be rendered.
String classroomsFailureMessage(Object error) => switch (error) {
  ThuKitFailure failure => thuKitErrorMessage(failure),
  _ => '教室信息读取失败，请稍后重试',
};

/// The building directory is the prerequisite of every weekly matrix read;
/// its building references become invalid after a successful refresh.
final thuKitClassroomBuildingsProvider =
    AsyncNotifierProvider.autoDispose<
      ThuKitClassroomBuildingsController,
      provenance.ReadResult<sdk.ClassroomBuildings>
    >(ThuKitClassroomBuildingsController.new, retry: (_, _) => null);

class ThuKitClassroomBuildingsController
    extends AsyncNotifier<provenance.ReadResult<sdk.ClassroomBuildings>> {
  static const _syncServiceId = 'classroom';

  Future<void>? _refresh;
  int _generation = 0;
  int _lastSyncRevision = 0;
  bool _notifyingSync = false;

  @override
  Future<provenance.ReadResult<sdk.ClassroomBuildings>> build() async {
    final generation = ++_generation;
    _refresh = null;
    _lastSyncRevision = ServiceDataSyncBus.instance.revisionOf(_syncServiceId);
    var lastResetGen = ServiceDataSyncBus.instance.resetGeneration;
    void handleSync() {
      if (!ref.mounted || generation != _generation || _notifyingSync) return;
      final nextRevision = ServiceDataSyncBus.instance.revisionOf(
        _syncServiceId,
      );
      final nextResetGen = ServiceDataSyncBus.instance.resetGeneration;
      if (nextRevision == _lastSyncRevision && nextResetGen == lastResetGen) {
        return;
      }
      _lastSyncRevision = nextRevision;
      lastResetGen = nextResetGen;
      ref.invalidateSelf();
    }

    ServiceDataSyncBus.instance.addListener(handleSync);
    ref.onDispose(() {
      _generation++;
      ServiceDataSyncBus.instance.removeListener(handleSync);
    });
    final read = await ref.watch(thuKitClassroomsReadProvider.future);
    final result = await loadSwrReadResult(
      readCacheOnly: () => read.buildings(
        policy: provenance.ReadPolicy.cacheOnly,
      ),
      readPreferFresh: () => read.buildings(
        policy: provenance.ReadPolicy.preferFreshCache,
      ),
      scheduleBackgroundRefresh: () => scheduleSwrBackgroundRefresh(
        ref,
        isCurrent: () => generation == _generation,
        run: refresh,
      ),
    );
    if (!ref.mounted || generation != _generation) {
      throw StateError('教室楼栋会话已改变');
    }
    return result;
  }

  void _notifySyncUpdated() {
    _notifyingSync = true;
    try {
      ServiceDataSyncBus.instance.notifyUpdated(_syncServiceId);
    } finally {
      _lastSyncRevision = ServiceDataSyncBus.instance.revisionOf(
        _syncServiceId,
      );
      _notifyingSync = false;
    }
  }

  Future<void> refresh() {
    if (_refresh != null) return _refresh!;
    if (state.isLoading) return Future<void>.value();
    final generation = _generation;
    state = state.toSwrLoading();
    return _refresh = () async {
      try {
        final read = await ref.read(thuKitClassroomsReadProvider.future);
        if (!ref.mounted || generation != _generation) return;
        final result = await read.buildings(
          policy: provenance.ReadPolicy.refresh,
        );
        if (ref.mounted && generation == _generation) {
          state = AsyncData(result);
          _notifySyncUpdated();
        }
      } on Object catch (error, stack) {
        if (ref.mounted && generation == _generation) {
          state = state.toSwrError(error, stack);
        }
      } finally {
        if (generation == _generation) _refresh = null;
      }
    }();
  }

  /// Weekly room matrix for one building from the latest directory. Omit
  /// [week] to use the source-provided building default; Rust bounds explicit
  /// weeks before any request is sent.
  Future<provenance.ReadResult<sdk.ClassroomAvailability>> loadAvailability({
    required sdk.ClassroomBuildingReference building,
    int? week,
  }) async {
    final read = await ref.read(thuKitClassroomsReadProvider.future);
    return read.availability(building: building, week: week);
  }
}
