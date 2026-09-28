import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tsinghua_kit/campus_card.dart' as sdk;
import 'package:tsinghua_kit/read.dart' as provenance;

import '../data/tsinghua_kit_campus_card_read.dart';
import '../data/tsinghua_kit_failure.dart';
import 'tsinghua_kit_client_provider.dart';

/// The app-scope campus-card reader. It resolves to the one Client created by
/// [tsinghuaKitClientProvider]; offline tests override this provider with a
/// deterministic fake. Until the production route switches, the legacy card
/// repository remains the only live path.
final tsinghuaKitCampusCardReadProvider =
    FutureProvider<TsinghuaKitCampusCardRead>((ref) async {
      final client = await ref.watch(tsinghuaKitClientProvider.future);
      return ClientCampusCardRead(client);
    });

/// Message mapping for campus-card failures shown to the user. Only the SDK's
/// structured error or the generic fallback may be rendered.
String campusCardFailureMessage(Object error) => switch (error) {
  TsinghuaKitFailure failure => tsinghuaKitErrorMessage(failure),
  _ => '校园卡读取失败，请稍后重试',
};

final tsinghuaKitCampusCardAccountProvider =
    AsyncNotifierProvider.autoDispose<
      TsinghuaKitCampusCardAccountController,
      provenance.ReadResult<sdk.CampusCardAccount>
    >(TsinghuaKitCampusCardAccountController.new, retry: (_, _) => null);

class TsinghuaKitCampusCardAccountController
    extends AsyncNotifier<provenance.ReadResult<sdk.CampusCardAccount>> {
  Future<void>? _refresh;
  int _generation = 0;

  @override
  Future<provenance.ReadResult<sdk.CampusCardAccount>> build() async {
    final generation = ++_generation;
    _refresh = null;
    ref.onDispose(() => _generation++);
    final read = await ref.watch(tsinghuaKitCampusCardReadProvider.future);
    final result = await read.account();
    if (!ref.mounted || generation != _generation) {
      throw StateError('校园卡会话已改变');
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
        final read = await ref.read(tsinghuaKitCampusCardReadProvider.future);
        if (!ref.mounted || generation != _generation) return;
        final result = await read.account();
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

  /// Reads a bounded transaction window (at most 31 campus days; enforced by
  /// Rust). The window and type come from the user's explicit selection and
  /// are passed through untouched.
  Future<provenance.ReadResult<sdk.CampusCardTransactions>> loadTransactions({
    required String startDate,
    required String endDate,
    sdk.CampusCardTransactionType type = sdk.CampusCardTransactionType.any,
  }) async {
    final read = await ref.read(tsinghuaKitCampusCardReadProvider.future);
    return read.transactions(
      startDate: startDate,
      endDate: endDate,
      type: type,
    );
  }

  /// Returns a service-password prompt requested by a preceding card read.
  Future<sdk.CampusCardInteraction?> pendingInteraction() async {
    final read = await ref.read(tsinghuaKitCampusCardReadProvider.future);
    return read.pendingInteraction();
  }

  /// Submits one user-entered target password exactly once. Rust owns the
  /// challenge lifetime and never replays an ambiguous submission.
  Future<void> submitPassword(String password) async {
    final read = await ref.read(tsinghuaKitCampusCardReadProvider.future);
    await read.submitPassword(password);
  }

  /// Cancels the active password prompt without making a request.
  Future<bool> cancelPasswordChallenge() async {
    final read = await ref.read(tsinghuaKitCampusCardReadProvider.future);
    return read.cancelPasswordChallenge();
  }
}
