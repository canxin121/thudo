import 'package:thukit/campus_card.dart' as sdk;
import 'package:thukit/core.dart' show ThuKitClient;
import 'package:thukit/read.dart' as provenance;

import 'thukit_failure.dart';

/// Narrow read surface over the SDK's campus-card client.
///
/// Production wraps the single app-scope Client, and offline tests provide a
/// deterministic fake. The target password is not an Auth account: it is a
/// one-shot interaction requested by the service, submitted once by the
/// user, and owned by Rust afterwards.
abstract interface class ThuKitCampusCardRead {
  Future<provenance.ReadResult<sdk.CampusCardAccount>> account({
    provenance.ReadPolicy policy = provenance.ReadPolicy.preferFreshCache,
  });

  Future<provenance.ReadResult<sdk.CampusCardTransactions>> transactions({
    required String startDate,
    required String endDate,
    sdk.CampusCardTransactionType type = sdk.CampusCardTransactionType.any,
    provenance.ReadPolicy policy = provenance.ReadPolicy.preferFreshCache,
  });

  /// Returns a service-password prompt requested by a preceding card read.
  Future<sdk.CampusCardInteraction?> pendingInteraction();

  /// Submits one user-entered target password to the active Rust challenge.
  Future<void> submitPassword(String password);

  /// Cancels the current password prompt without making a request.
  Future<bool> cancelPasswordChallenge();
}

/// Adapts the app-scope client's campus-card reader to
/// [ThuKitCampusCardRead]. It converts SDK errors into
/// [ThuKitFailure] and never caches results itself.
final class ClientCampusCardRead implements ThuKitCampusCardRead {
  const ClientCampusCardRead(this._client);

  final ThuKitClient _client;

  @override
  Future<provenance.ReadResult<sdk.CampusCardAccount>> account({
    provenance.ReadPolicy policy = provenance.ReadPolicy.preferFreshCache,
  }) => ThuKitFailure.guard(() => _client.campusCard.account(policy: policy));

  @override
  Future<provenance.ReadResult<sdk.CampusCardTransactions>> transactions({
    required String startDate,
    required String endDate,
    sdk.CampusCardTransactionType type = sdk.CampusCardTransactionType.any,
    provenance.ReadPolicy policy = provenance.ReadPolicy.preferFreshCache,
  }) => ThuKitFailure.guard(
    () => _client.campusCard.transactions(
      startDate: startDate,
      endDate: endDate,
      type: type,
      policy: policy,
    ),
  );

  @override
  Future<sdk.CampusCardInteraction?> pendingInteraction() =>
      ThuKitFailure.guard(() => _client.campusCard.pendingInteraction());

  @override
  Future<void> submitPassword(String password) =>
      ThuKitFailure.guard(() => _client.campusCard.submitPassword(password));

  @override
  Future<bool> cancelPasswordChallenge() => ThuKitFailure.guard(
    () => _client.campusCard.cancelPasswordChallenge(),
  );
}
