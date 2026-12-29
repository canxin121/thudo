import 'package:thukit/core.dart' show ThuKitClient;
import 'package:thukit/electricity.dart' as sdk;
import 'package:thukit/read.dart' as provenance;

import 'thukit_failure.dart';

/// Narrow read surface over the SDK's dorm-electricity client.
///
/// Production wraps the single app-scope Client, and offline tests provide a
/// deterministic fake. Numeric values keep the source's unit/scale ambiguity:
/// the App must not invent a unit, and a recorded empty history is only an
/// empty result when the SDK's own `isEmpty` evidence says so.
abstract interface class ThuKitElectricityRead {
  Future<provenance.ReadResult<sdk.ElectricityRemainder>> remainder({
    provenance.ReadPolicy policy = provenance.ReadPolicy.preferFreshCache,
  });

  Future<provenance.ReadResult<sdk.ElectricityPaymentHistory>> paymentHistory({
    provenance.ReadPolicy policy = provenance.ReadPolicy.preferFreshCache,
  });
}

/// Adapts the app-scope client's electricity reader to
/// [ThuKitElectricityRead]. It converts SDK errors into
/// [ThuKitFailure] and never caches results itself.
final class ClientElectricityRead implements ThuKitElectricityRead {
  const ClientElectricityRead(this._client);

  final ThuKitClient _client;

  @override
  Future<provenance.ReadResult<sdk.ElectricityRemainder>> remainder({
    provenance.ReadPolicy policy = provenance.ReadPolicy.preferFreshCache,
  }) => ThuKitFailure.guard(() => _client.electricity.remainder(policy: policy));

  @override
  Future<provenance.ReadResult<sdk.ElectricityPaymentHistory>> paymentHistory({
    provenance.ReadPolicy policy = provenance.ReadPolicy.preferFreshCache,
  }) => ThuKitFailure.guard(
    () => _client.electricity.paymentHistory(policy: policy),
  );
}
