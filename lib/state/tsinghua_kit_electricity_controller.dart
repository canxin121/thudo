import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tsinghua_kit/electricity.dart' as sdk;
import 'package:tsinghua_kit/read.dart' as provenance;

import '../data/tsinghua_kit_electricity_read.dart';
import '../data/tsinghua_kit_failure.dart';
import 'tsinghua_kit_client_provider.dart';

/// The app-scope dorm-electricity reader. It resolves to the one Client
/// created by [tsinghuaKitClientProvider]; offline tests override this
/// provider with a deterministic fake. Until the production route switches,
/// the legacy electricity repository remains the only live path.
final tsinghuaKitElectricityReadProvider =
    FutureProvider<TsinghuaKitElectricityRead>((ref) async {
      final client = await ref.watch(tsinghuaKitClientProvider.future);
      return ClientElectricityRead(client);
    });

/// Message mapping for electricity failures shown to the user. Only the SDK's
/// structured error or the generic fallback may be rendered.
String electricityFailureMessage(Object error) => switch (error) {
  TsinghuaKitFailure failure => tsinghuaKitErrorMessage(failure),
  _ => '电费读取失败，请稍后重试',
};

final tsinghuaKitElectricityRemainderProvider =
    AsyncNotifierProvider.autoDispose<
      TsinghuaKitElectricityRemainderController,
      provenance.ReadResult<sdk.ElectricityRemainder>
    >(TsinghuaKitElectricityRemainderController.new, retry: (_, _) => null);

class TsinghuaKitElectricityRemainderController
    extends AsyncNotifier<provenance.ReadResult<sdk.ElectricityRemainder>> {
  Future<void>? _refresh;
  int _generation = 0;

  @override
  Future<provenance.ReadResult<sdk.ElectricityRemainder>> build() async {
    final generation = ++_generation;
    _refresh = null;
    ref.onDispose(() => _generation++);
    final read = await ref.watch(tsinghuaKitElectricityReadProvider.future);
    final result = await read.remainder();
    if (!ref.mounted || generation != _generation) {
      throw StateError('电费会话已改变');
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
        final read = await ref.read(tsinghuaKitElectricityReadProvider.future);
        if (!ref.mounted || generation != _generation) return;
        final result = await read.remainder();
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

final tsinghuaKitElectricityHistoryProvider =
    AsyncNotifierProvider.autoDispose<
      TsinghuaKitElectricityHistoryController,
      provenance.ReadResult<sdk.ElectricityPaymentHistory>
    >(TsinghuaKitElectricityHistoryController.new, retry: (_, _) => null);

class TsinghuaKitElectricityHistoryController
    extends AsyncNotifier<provenance.ReadResult<sdk.ElectricityPaymentHistory>> {
  Future<void>? _refresh;
  int _generation = 0;

  @override
  Future<provenance.ReadResult<sdk.ElectricityPaymentHistory>> build() async {
    final generation = ++_generation;
    _refresh = null;
    ref.onDispose(() => _generation++);
    final read = await ref.watch(tsinghuaKitElectricityReadProvider.future);
    final result = await read.paymentHistory();
    if (!ref.mounted || generation != _generation) {
      throw StateError('电费历史会话已改变');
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
        final read = await ref.read(tsinghuaKitElectricityReadProvider.future);
        if (!ref.mounted || generation != _generation) return;
        final result = await read.paymentHistory();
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
