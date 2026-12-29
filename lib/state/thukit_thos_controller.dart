import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'swr_async_value.dart';
import 'package:thukit/core.dart' show ThuKitException;
import 'package:thukit/read.dart' as provenance;
import 'package:thukit/service_hall.dart' as sdk;
import '../core/service_data_sync.dart';
import '../data/thukit_failure.dart';
import '../data/thukit_service_hall_read.dart';
import 'thukit_client_provider.dart';

/// The app-scope service-hall reader. It resolves to the one Client created
/// by [thuKitClientProvider]; offline tests override this provider with
/// a deterministic fake and never construct a Rust runtime. Until the
/// production route switches, the legacy `thosPendingProvider` family remains
/// the only path performing real service-hall requests.
final thuKitServiceHallReadProvider =
    FutureProvider<ThuKitServiceHallRead>((ref) async {
      final client = await ref.watch(thuKitClientProvider.future);
      return ClientServiceHallRead(client.serviceHall);
    });

final thuKitServiceHallActionsProvider =
    FutureProvider<ThuKitServiceHallActions>((ref) async {
      final client = await ref.watch(thuKitClientProvider.future);
      return ClientServiceHallActions(client.serviceHall);
    });

/// Message mapping for service-hall failures shown to the user. Only the
/// SDK's structured error or the generic fallback may be rendered; raw
/// exception text is never shown.
String thosFailureMessage(Object error) => switch (error) {
  ThuKitFailure failure => thuKitErrorMessage(failure),
  ThuKitException exception => thuKitErrorMessage(exception),
  _ => '网上服务大厅操作失败，请稍后重试',
};

/// The initial read prefers a fresh cache; an explicit refresh always asks
/// the SDK for a live read. A failed refresh surfaces as an error instead of
/// replacing previously displayed rows with fabricated ones.
const _initialPolicy = sdk.ServiceHallReadPolicy.preferFreshCache;
const _refreshPolicy = sdk.ServiceHallReadPolicy.refresh;

final thuKitThosPendingProvider =
    AsyncNotifierProvider.autoDispose<
      ThuKitThosPendingController,
      provenance.ReadResult<sdk.ServiceHallPending>
    >(ThuKitThosPendingController.new, retry: (_, _) => null);

class ThuKitThosPendingController
    extends AsyncNotifier<provenance.ReadResult<sdk.ServiceHallPending>> {
  static const _syncServiceId = 'thos';

  Future<void>? _refresh;
  int _generation = 0;
  int _lastSyncRevision = 0;
  int _lastResetGeneration = 0;
  bool _notifyingSync = false;

  @override
  Future<provenance.ReadResult<sdk.ServiceHallPending>> build() async {
    final generation = ++_generation;
    _refresh = null;
    final bus = ServiceDataSyncBus.instance;
    _lastSyncRevision = bus.revisionOf(_syncServiceId);
    _lastResetGeneration = bus.resetGeneration;
    void handleSync() {
      if (!ref.mounted || generation != _generation || _notifyingSync) return;
      final nextResetGen = bus.resetGeneration;
      final nextRevision = bus.revisionOf(_syncServiceId);
      if (nextResetGen == _lastResetGeneration &&
          nextRevision == _lastSyncRevision) {
        return;
      }
      _lastResetGeneration = nextResetGen;
      _lastSyncRevision = nextRevision;
      ref.invalidateSelf();
    }

    bus.addListener(handleSync);
    ref.onDispose(() {
      _generation++;
      bus.removeListener(handleSync);
    });
    final read = await ref.watch(thuKitServiceHallReadProvider.future);
    final result = await loadSwrReadResult(
      readCacheOnly: () => read.pending(policy: sdk.ServiceHallReadPolicy.cacheOnly),
      readPreferFresh: () => read.pending(policy: _initialPolicy),
      scheduleBackgroundRefresh: () => scheduleSwrBackgroundRefresh(
        ref,
        isCurrent: () => generation == _generation,
        run: refresh,
      ),
    );
    if (!ref.mounted || generation != _generation) {
      throw StateError('待办会话已改变');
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
      _lastResetGeneration = ServiceDataSyncBus.instance.resetGeneration;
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
        final read = await ref.read(thuKitServiceHallReadProvider.future);
        if (!ref.mounted || generation != _generation) return;
        final result = await read.pending(policy: _refreshPolicy);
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

final thuKitThosServicesProvider =
    AsyncNotifierProvider.autoDispose<
      ThuKitThosServicesController,
      provenance.ReadResult<sdk.ServiceHallDirectory>
    >(ThuKitThosServicesController.new, retry: (_, _) => null);

class ThuKitThosServicesController
    extends AsyncNotifier<provenance.ReadResult<sdk.ServiceHallDirectory>> {
  static const _syncServiceId = 'thos';

  Future<void>? _refresh;
  int _generation = 0;
  int _lastSyncRevision = 0;
  int _lastResetGeneration = 0;
  bool _notifyingSync = false;

  @override
  Future<provenance.ReadResult<sdk.ServiceHallDirectory>> build() async {
    final generation = ++_generation;
    _refresh = null;
    final bus = ServiceDataSyncBus.instance;
    _lastSyncRevision = bus.revisionOf(_syncServiceId);
    _lastResetGeneration = bus.resetGeneration;
    void handleSync() {
      if (!ref.mounted || generation != _generation || _notifyingSync) return;
      final nextResetGen = bus.resetGeneration;
      final nextRevision = bus.revisionOf(_syncServiceId);
      if (nextResetGen == _lastResetGeneration &&
          nextRevision == _lastSyncRevision) {
        return;
      }
      _lastResetGeneration = nextResetGen;
      _lastSyncRevision = nextRevision;
      ref.invalidateSelf();
    }

    bus.addListener(handleSync);
    ref.onDispose(() {
      _generation++;
      bus.removeListener(handleSync);
    });
    final read = await ref.watch(thuKitServiceHallReadProvider.future);
    final result = await loadSwrReadResult(
      readCacheOnly: () => read.services(policy: sdk.ServiceHallReadPolicy.cacheOnly),
      readPreferFresh: () => read.services(policy: _initialPolicy),
      scheduleBackgroundRefresh: () => scheduleSwrBackgroundRefresh(
        ref,
        isCurrent: () => generation == _generation,
        run: refresh,
      ),
    );
    if (!ref.mounted || generation != _generation) {
      throw StateError('服务目录会话已改变');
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
      _lastResetGeneration = ServiceDataSyncBus.instance.resetGeneration;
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
        final read = await ref.read(thuKitServiceHallReadProvider.future);
        if (!ref.mounted || generation != _generation) return;
        final result = await read.services(policy: _refreshPolicy);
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

/// The four fixed task views, each backed by the same reader. The SDK view
/// `copies` corresponds to the old App `unread` (抄送待阅) list.
final thuKitThosCompletedProvider =
    AsyncNotifierProvider.autoDispose<
      ThuKitThosTaskListController,
      provenance.ReadResult<sdk.ServiceHallTaskList>
    >(
      () => ThuKitThosTaskListController(sdk.ServiceHallTaskView.completed),
      retry: (_, _) => null,
    );

final thuKitThosDraftsProvider =
    AsyncNotifierProvider.autoDispose<
      ThuKitThosTaskListController,
      provenance.ReadResult<sdk.ServiceHallTaskList>
    >(
      () => ThuKitThosTaskListController(sdk.ServiceHallTaskView.drafts),
      retry: (_, _) => null,
    );

final thuKitThosCopiesProvider =
    AsyncNotifierProvider.autoDispose<
      ThuKitThosTaskListController,
      provenance.ReadResult<sdk.ServiceHallTaskList>
    >(
      () => ThuKitThosTaskListController(sdk.ServiceHallTaskView.copies),
      retry: (_, _) => null,
    );

final thuKitThosPhasesProvider =
    AsyncNotifierProvider.autoDispose<
      ThuKitThosTaskListController,
      provenance.ReadResult<sdk.ServiceHallTaskList>
    >(
      () => ThuKitThosTaskListController(sdk.ServiceHallTaskView.phases),
      retry: (_, _) => null,
    );

class ThuKitThosTaskListController
    extends AsyncNotifier<provenance.ReadResult<sdk.ServiceHallTaskList>> {
  ThuKitThosTaskListController(this.view);

  static const _syncServiceId = 'thos';

  final sdk.ServiceHallTaskView view;
  Future<void>? _refresh;
  int _generation = 0;
  int _lastSyncRevision = 0;
  int _lastResetGeneration = 0;
  bool _notifyingSync = false;

  @override
  Future<provenance.ReadResult<sdk.ServiceHallTaskList>> build() async {
    final generation = ++_generation;
    _refresh = null;
    final bus = ServiceDataSyncBus.instance;
    _lastSyncRevision = bus.revisionOf(_syncServiceId);
    _lastResetGeneration = bus.resetGeneration;
    void handleSync() {
      if (!ref.mounted || generation != _generation || _notifyingSync) return;
      final nextResetGen = bus.resetGeneration;
      final nextRevision = bus.revisionOf(_syncServiceId);
      if (nextResetGen == _lastResetGeneration &&
          nextRevision == _lastSyncRevision) {
        return;
      }
      _lastResetGeneration = nextResetGen;
      _lastSyncRevision = nextRevision;
      ref.invalidateSelf();
    }

    bus.addListener(handleSync);
    ref.onDispose(() {
      _generation++;
      bus.removeListener(handleSync);
    });
    final read = await ref.watch(thuKitServiceHallReadProvider.future);
    final result = await read.tasks(view: view, policy: _initialPolicy);
    if (!ref.mounted || generation != _generation) {
      throw StateError('服务大厅事项会话已改变');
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
      _lastResetGeneration = ServiceDataSyncBus.instance.resetGeneration;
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
        final read = await ref.read(thuKitServiceHallReadProvider.future);
        if (!ref.mounted || generation != _generation) return;
        final result = await read.tasks(view: view, policy: _refreshPolicy);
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

  /// Loads stage details for one row of the current phase list. The reference
  /// must come from the latest phase-list read; it is invalidated by a list
  /// refresh and must never be rebuilt from display text or a task id.
  Future<provenance.ReadResult<sdk.ServiceHallPhaseDetails>> loadPhaseDetails(
    sdk.ServiceHallPhaseReference reference, {
    bool refresh = false,
  }) async {
    final read = await ref.read(thuKitServiceHallReadProvider.future);
    return read.phaseDetails(
      reference: reference,
      policy: refresh ? _refreshPolicy : _initialPolicy,
    );
  }
}

/// Server-side search and WebView URL resolution surface backed by
/// `package:thukit/service_hall.dart` ([sdk.ServiceHallClient]).
abstract interface class ThuKitServiceHallSearch {
  Future<provenance.ReadResult<sdk.ServiceHallDirectory>> searchServices({
    String? keyword,
    String? categoryIds,
    String? unitId,
    String? firstCharacter,
    String? department,
    String? kind,
    bool openOnly = false,
    bool forceRefresh = false,
  });

  Future<String> serviceWebViewUrl(String serviceId);
}

/// Live adapter over [sdk.ServiceHallClient.searchServices] and
/// [sdk.ServiceHallClient.serviceWebViewUrl].
final class ClientServiceHallSearch implements ThuKitServiceHallSearch {
  const ClientServiceHallSearch(this._serviceHall);

  final sdk.ServiceHallClient _serviceHall;

  @override
  Future<provenance.ReadResult<sdk.ServiceHallDirectory>> searchServices({
    String? keyword,
    String? categoryIds,
    String? unitId,
    String? firstCharacter,
    String? department,
    String? kind,
    bool openOnly = false,
    bool forceRefresh = false,
  }) => ThuKitFailure.guard(
    () => _serviceHall.searchServices(
      keyword: keyword,
      categoryIds: categoryIds,
      unitId: unitId,
      firstCharacter: firstCharacter,
      department: department,
      kind: kind,
      openOnly: openOnly,
      forceRefresh: forceRefresh,
    ),
  );

  @override
  Future<String> serviceWebViewUrl(String serviceId) => ThuKitFailure.guard(
    () => sdk.ServiceHallClient.serviceWebViewUrl(serviceId),
  );
}

/// App-scope THOS search and WebView URL provider backed by
/// [thuKitClientProvider].
final thuKitServiceHallSearchProvider =
    FutureProvider<ThuKitServiceHallSearch>((ref) async {
      final client = await ref.watch(thuKitClientProvider.future);
      return ClientServiceHallSearch(client.serviceHall);
    });
