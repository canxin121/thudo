import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'swr_async_value.dart';
import 'package:thukit/electricity.dart' as sdk;
import 'package:thukit/read.dart' as provenance;

import '../core/service_data_sync.dart';
import '../data/thukit_electricity_read.dart';
import '../data/thukit_failure.dart';
import 'thukit_client_provider.dart';

/// The app-scope dorm-electricity reader. It resolves to the one Client
/// created by [thuKitClientProvider]; offline tests override this
/// provider with a deterministic fake. Until the production route switches,
/// the legacy electricity repository remains the only live path.
final thuKitElectricityReadProvider =
    FutureProvider<ThuKitElectricityRead>((ref) async {
      final client = await ref.watch(thuKitClientProvider.future);
      return ClientElectricityRead(client);
    });

/// Message mapping for electricity failures shown to the user. Only the SDK's
/// structured error or the generic fallback may be rendered.
String electricityFailureMessage(Object error) => switch (error) {
  ThuKitFailure failure => thuKitErrorMessage(failure),
  _ => '电费读取失败，请稍后重试',
};

final thuKitElectricityRemainderProvider =
    AsyncNotifierProvider.autoDispose<
      ThuKitElectricityRemainderController,
      provenance.ReadResult<sdk.ElectricityRemainder>
    >(ThuKitElectricityRemainderController.new, retry: (_, _) => null);

class ThuKitElectricityRemainderController
    extends AsyncNotifier<provenance.ReadResult<sdk.ElectricityRemainder>> {
  static const _syncServiceId = 'electricity';

  Future<void>? _refresh;
  int _generation = 0;
  int _lastSyncRevision = 0;
  bool _notifyingSync = false;

  @override
  Future<provenance.ReadResult<sdk.ElectricityRemainder>> build() async {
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
    final read = await ref.watch(thuKitElectricityReadProvider.future);
    final result = await loadSwrReadResult(
      readCacheOnly: () => read.remainder(
        policy: provenance.ReadPolicy.cacheOnly,
      ),
      readPreferFresh: () => read.remainder(
        policy: provenance.ReadPolicy.preferFreshCache,
      ),
      scheduleBackgroundRefresh: () => scheduleSwrBackgroundRefresh(
        ref,
        isCurrent: () => generation == _generation,
        run: refresh,
      ),
    );
    if (!ref.mounted || generation != _generation) {
      throw StateError('电费会话已改变');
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
        final read = await ref.read(thuKitElectricityReadProvider.future);
        if (!ref.mounted || generation != _generation) return;
        final result = await read.remainder(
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
}

final thuKitElectricityHistoryProvider =
    AsyncNotifierProvider.autoDispose<
      ThuKitElectricityHistoryController,
      provenance.ReadResult<sdk.ElectricityPaymentHistory>
    >(ThuKitElectricityHistoryController.new, retry: (_, _) => null);

class ThuKitElectricityHistoryController
    extends AsyncNotifier<provenance.ReadResult<sdk.ElectricityPaymentHistory>> {
  static const _syncServiceId = 'electricity';

  Future<void>? _refresh;
  int _generation = 0;
  int _lastSyncRevision = 0;
  bool _notifyingSync = false;

  @override
  Future<provenance.ReadResult<sdk.ElectricityPaymentHistory>> build() async {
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
    final read = await ref.watch(thuKitElectricityReadProvider.future);
    final result = await loadSwrReadResult(
      readCacheOnly: () => read.paymentHistory(
        policy: provenance.ReadPolicy.cacheOnly,
      ),
      readPreferFresh: () => read.paymentHistory(
        policy: provenance.ReadPolicy.preferFreshCache,
      ),
      scheduleBackgroundRefresh: () => scheduleSwrBackgroundRefresh(
        ref,
        isCurrent: () => generation == _generation,
        run: refresh,
      ),
    );
    if (!ref.mounted || generation != _generation) {
      throw StateError('电费历史会话已改变');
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
        final read = await ref.read(thuKitElectricityReadProvider.future);
        if (!ref.mounted || generation != _generation) return;
        final result = await read.paymentHistory(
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
}
