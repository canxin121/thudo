import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'swr_async_value.dart';
import 'package:thukit/campus_card.dart' as sdk;
import 'package:thukit/read.dart' as provenance;

import '../data/thukit_campus_card_read.dart';
import '../data/thukit_failure.dart';
import 'thukit_client_provider.dart';

/// The app-scope campus-card reader. It resolves to the one Client created by
/// [thuKitClientProvider]; offline tests override this provider with a
/// deterministic fake. Until the production route switches, the legacy card
/// repository remains the only live path.
final thuKitCampusCardReadProvider =
    FutureProvider<ThuKitCampusCardRead>((ref) async {
      final client = await ref.watch(thuKitClientProvider.future);
      return ClientCampusCardRead(client);
    });

/// Message mapping for campus-card failures shown to the user. Only the SDK's
/// structured error or the generic fallback may be rendered.
String campusCardFailureMessage(Object error) => switch (error) {
  ThuKitFailure failure => thuKitErrorMessage(failure),
  _ => '校园卡读取失败，请稍后重试',
};

final thuKitCampusCardAccountProvider =
    AsyncNotifierProvider.autoDispose<
      ThuKitCampusCardAccountController,
      provenance.ReadResult<sdk.CampusCardAccount>
    >(ThuKitCampusCardAccountController.new, retry: (_, _) => null);

class ThuKitCampusCardAccountController
    extends AsyncNotifier<provenance.ReadResult<sdk.CampusCardAccount>> {
  Future<void>? _refresh;
  int _generation = 0;

  @override
  Future<provenance.ReadResult<sdk.CampusCardAccount>> build() async {
    final generation = ++_generation;
    _refresh = null;
    ref.onDispose(() => _generation++);
    final read = await ref.watch(thuKitCampusCardReadProvider.future);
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
    state = state.toSwrLoading();
    return _refresh = () async {
      try {
        final read = await ref.read(thuKitCampusCardReadProvider.future);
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
    final read = await ref.read(thuKitCampusCardReadProvider.future);
    return read.transactions(
      startDate: startDate,
      endDate: endDate,
      type: type,
    );
  }

  /// Returns a service-password prompt requested by a preceding card read.
  Future<sdk.CampusCardInteraction?> pendingInteraction() async {
    final read = await ref.read(thuKitCampusCardReadProvider.future);
    return read.pendingInteraction();
  }

  /// Submits one user-entered target password exactly once. Rust owns the
  /// challenge lifetime and never replays an ambiguous submission.
  Future<void> submitPassword(String password) async {
    final read = await ref.read(thuKitCampusCardReadProvider.future);
    await read.submitPassword(password);
  }

  /// Cancels the active password prompt without making a request.
  Future<bool> cancelPasswordChallenge() async {
    final read = await ref.read(thuKitCampusCardReadProvider.future);
    return read.cancelPasswordChallenge();
  }
}
