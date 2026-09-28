import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tsinghua_kit/read.dart' as provenance;
import 'package:tsinghua_kit/service_hall.dart' as sdk;
import '../data/tsinghua_kit_failure.dart';
import '../data/tsinghua_kit_service_hall_read.dart';
import 'tsinghua_kit_client_provider.dart';

/// The app-scope service-hall reader. It resolves to the one Client created
/// by [tsinghuaKitClientProvider]; offline tests override this provider with
/// a deterministic fake and never construct a Rust runtime. Until the
/// production route switches, the legacy `thosPendingProvider` family remains
/// the only path performing real service-hall requests.
final tsinghuaKitServiceHallReadProvider =
    FutureProvider<TsinghuaKitServiceHallRead>((ref) async {
      final client = await ref.watch(tsinghuaKitClientProvider.future);
      return ClientServiceHallRead(client.serviceHall);
    });

/// Message mapping for service-hall failures shown to the user. Only the
/// SDK's structured error or the generic fallback may be rendered; raw
/// exception text is never shown.
String thosFailureMessage(Object error) => switch (error) {
  TsinghuaKitFailure failure => tsinghuaKitErrorMessage(failure),
  _ => '网上服务大厅读取失败，请稍后重试',
};

/// The initial read prefers a fresh cache; an explicit refresh always asks
/// the SDK for a live read. A failed refresh surfaces as an error instead of
/// replacing previously displayed rows with fabricated ones.
const _initialPolicy = sdk.ServiceHallReadPolicy.preferFreshCache;
const _refreshPolicy = sdk.ServiceHallReadPolicy.refresh;

final tsinghuaKitThosPendingProvider =
    AsyncNotifierProvider.autoDispose<
      TsinghuaKitThosPendingController,
      provenance.ReadResult<sdk.ServiceHallPending>
    >(TsinghuaKitThosPendingController.new, retry: (_, _) => null);

class TsinghuaKitThosPendingController
    extends AsyncNotifier<provenance.ReadResult<sdk.ServiceHallPending>> {
  Future<void>? _refresh;
  int _generation = 0;

  @override
  Future<provenance.ReadResult<sdk.ServiceHallPending>> build() async {
    final generation = ++_generation;
    _refresh = null;
    ref.onDispose(() => _generation++);
    final read = await ref.watch(tsinghuaKitServiceHallReadProvider.future);
    final result = await read.pending(policy: _initialPolicy);
    if (!ref.mounted || generation != _generation) {
      throw StateError('待办会话已改变');
    }
    return result;
  }

  Future<void> refresh() {
    if (_refresh != null) return _refresh!;
    if (state.isLoading) return Future<void>.value();
    final generation = _generation;
    state = const AsyncLoading();
    return _refresh = () async {
      try {
        final read = await ref.read(tsinghuaKitServiceHallReadProvider.future);
        if (!ref.mounted || generation != _generation) return;
        final result = await read.pending(policy: _refreshPolicy);
        if (ref.mounted && generation == _generation) {
          state = AsyncData(result);
        }
      } on Object catch (error, stack) {
        if (ref.mounted && generation == _generation) {
          state = AsyncError(error, stack);
        }
      } finally {
        if (generation == _generation) _refresh = null;
      }
    }();
  }
}

final tsinghuaKitThosServicesProvider =
    AsyncNotifierProvider.autoDispose<
      TsinghuaKitThosServicesController,
      provenance.ReadResult<sdk.ServiceHallDirectory>
    >(TsinghuaKitThosServicesController.new, retry: (_, _) => null);

class TsinghuaKitThosServicesController
    extends AsyncNotifier<provenance.ReadResult<sdk.ServiceHallDirectory>> {
  Future<void>? _refresh;
  int _generation = 0;

  @override
  Future<provenance.ReadResult<sdk.ServiceHallDirectory>> build() async {
    final generation = ++_generation;
    _refresh = null;
    ref.onDispose(() => _generation++);
    final read = await ref.watch(tsinghuaKitServiceHallReadProvider.future);
    final result = await read.services(policy: _initialPolicy);
    if (!ref.mounted || generation != _generation) {
      throw StateError('服务目录会话已改变');
    }
    return result;
  }

  Future<void> refresh() {
    if (_refresh != null) return _refresh!;
    if (state.isLoading) return Future<void>.value();
    final generation = _generation;
    state = const AsyncLoading();
    return _refresh = () async {
      try {
        final read = await ref.read(tsinghuaKitServiceHallReadProvider.future);
        if (!ref.mounted || generation != _generation) return;
        final result = await read.services(policy: _refreshPolicy);
        if (ref.mounted && generation == _generation) {
          state = AsyncData(result);
        }
      } on Object catch (error, stack) {
        if (ref.mounted && generation == _generation) {
          state = AsyncError(error, stack);
        }
      } finally {
        if (generation == _generation) _refresh = null;
      }
    }();
  }
}

/// The four fixed task views, each backed by the same reader. The SDK view
/// `copies` corresponds to the old App `unread` (抄送待阅) list.
final tsinghuaKitThosCompletedProvider =
    AsyncNotifierProvider.autoDispose<
      TsinghuaKitThosTaskListController,
      provenance.ReadResult<sdk.ServiceHallTaskList>
    >(
      () => TsinghuaKitThosTaskListController(sdk.ServiceHallTaskView.completed),
      retry: (_, _) => null,
    );

final tsinghuaKitThosDraftsProvider =
    AsyncNotifierProvider.autoDispose<
      TsinghuaKitThosTaskListController,
      provenance.ReadResult<sdk.ServiceHallTaskList>
    >(
      () => TsinghuaKitThosTaskListController(sdk.ServiceHallTaskView.drafts),
      retry: (_, _) => null,
    );

final tsinghuaKitThosCopiesProvider =
    AsyncNotifierProvider.autoDispose<
      TsinghuaKitThosTaskListController,
      provenance.ReadResult<sdk.ServiceHallTaskList>
    >(
      () => TsinghuaKitThosTaskListController(sdk.ServiceHallTaskView.copies),
      retry: (_, _) => null,
    );

final tsinghuaKitThosPhasesProvider =
    AsyncNotifierProvider.autoDispose<
      TsinghuaKitThosTaskListController,
      provenance.ReadResult<sdk.ServiceHallTaskList>
    >(
      () => TsinghuaKitThosTaskListController(sdk.ServiceHallTaskView.phases),
      retry: (_, _) => null,
    );

class TsinghuaKitThosTaskListController
    extends AsyncNotifier<provenance.ReadResult<sdk.ServiceHallTaskList>> {
  TsinghuaKitThosTaskListController(this.view);

  final sdk.ServiceHallTaskView view;
  Future<void>? _refresh;
  int _generation = 0;

  @override
  Future<provenance.ReadResult<sdk.ServiceHallTaskList>> build() async {
    final generation = ++_generation;
    _refresh = null;
    ref.onDispose(() => _generation++);
    final read = await ref.watch(tsinghuaKitServiceHallReadProvider.future);
    final result = await read.tasks(view: view, policy: _initialPolicy);
    if (!ref.mounted || generation != _generation) {
      throw StateError('服务大厅事项会话已改变');
    }
    return result;
  }

  Future<void> refresh() {
    if (_refresh != null) return _refresh!;
    if (state.isLoading) return Future<void>.value();
    final generation = _generation;
    state = const AsyncLoading();
    return _refresh = () async {
      try {
        final read = await ref.read(tsinghuaKitServiceHallReadProvider.future);
        if (!ref.mounted || generation != _generation) return;
        final result = await read.tasks(view: view, policy: _refreshPolicy);
        if (ref.mounted && generation == _generation) {
          state = AsyncData(result);
        }
      } on Object catch (error, stack) {
        if (ref.mounted && generation == _generation) {
          state = AsyncError(error, stack);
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
    final read = await ref.read(tsinghuaKitServiceHallReadProvider.future);
    return read.phaseDetails(
      reference: reference,
      policy: refresh ? _refreshPolicy : _initialPolicy,
    );
  }
}
