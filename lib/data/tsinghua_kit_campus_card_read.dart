import 'package:tsinghua_kit/campus_card.dart' as sdk;
import 'package:tsinghua_kit/core.dart' show TsinghuaKitClient;
import 'package:tsinghua_kit/read.dart' as provenance;

import 'tsinghua_kit_failure.dart';

/// Narrow read surface over the SDK's campus-card client.
///
/// Production wraps the single app-scope Client, and offline tests provide a
/// deterministic fake. The target password is not an Auth account: it is a
/// one-shot interaction requested by the service, submitted once by the
/// user, and owned by Rust afterwards.
abstract interface class TsinghuaKitCampusCardRead {
  Future<provenance.ReadResult<sdk.CampusCardAccount>> account();

  Future<provenance.ReadResult<sdk.CampusCardTransactions>> transactions({
    required String startDate,
    required String endDate,
    sdk.CampusCardTransactionType type = sdk.CampusCardTransactionType.any,
  });

  /// Returns a service-password prompt requested by a preceding card read.
  Future<sdk.CampusCardInteraction?> pendingInteraction();

  /// Submits one user-entered target password to the active Rust challenge.
  Future<void> submitPassword(String password);

  /// Cancels the current password prompt without making a request.
  Future<bool> cancelPasswordChallenge();
}

/// Adapts the app-scope client's campus-card reader to
/// [TsinghuaKitCampusCardRead]. It converts SDK errors into
/// [TsinghuaKitFailure] and never caches results itself.
final class ClientCampusCardRead implements TsinghuaKitCampusCardRead {
  const ClientCampusCardRead(this._client);

  final TsinghuaKitClient _client;

  @override
  Future<provenance.ReadResult<sdk.CampusCardAccount>> account() =>
      TsinghuaKitFailure.guard(() => _client.campusCard.account());

  @override
  Future<provenance.ReadResult<sdk.CampusCardTransactions>> transactions({
    required String startDate,
    required String endDate,
    sdk.CampusCardTransactionType type = sdk.CampusCardTransactionType.any,
  }) => TsinghuaKitFailure.guard(
    () => _client.campusCard.transactions(
      startDate: startDate,
      endDate: endDate,
      type: type,
    ),
  );

  @override
  Future<sdk.CampusCardInteraction?> pendingInteraction() =>
      TsinghuaKitFailure.guard(() => _client.campusCard.pendingInteraction());

  @override
  Future<void> submitPassword(String password) =>
      TsinghuaKitFailure.guard(() => _client.campusCard.submitPassword(password));

  @override
  Future<bool> cancelPasswordChallenge() => TsinghuaKitFailure.guard(
    () => _client.campusCard.cancelPasswordChallenge(),
  );
}
