import 'package:tsinghua_kit/core.dart' show TsinghuaKitClient;
import 'package:tsinghua_kit/electricity.dart' as sdk;
import 'package:tsinghua_kit/read.dart' as provenance;

import 'tsinghua_kit_failure.dart';

/// Narrow read surface over the SDK's dorm-electricity client.
///
/// Production wraps the single app-scope Client, and offline tests provide a
/// deterministic fake. Numeric values keep the source's unit/scale ambiguity:
/// the App must not invent a unit, and a recorded empty history is only an
/// empty result when the SDK's own `isEmpty` evidence says so.
abstract interface class TsinghuaKitElectricityRead {
  Future<provenance.ReadResult<sdk.ElectricityRemainder>> remainder();

  Future<provenance.ReadResult<sdk.ElectricityPaymentHistory>>
  paymentHistory();
}

/// Adapts the app-scope client's electricity reader to
/// [TsinghuaKitElectricityRead]. It converts SDK errors into
/// [TsinghuaKitFailure] and never caches results itself.
final class ClientElectricityRead implements TsinghuaKitElectricityRead {
  const ClientElectricityRead(this._client);

  final TsinghuaKitClient _client;

  @override
  Future<provenance.ReadResult<sdk.ElectricityRemainder>> remainder() =>
      TsinghuaKitFailure.guard(() => _client.electricity.remainder());

  @override
  Future<provenance.ReadResult<sdk.ElectricityPaymentHistory>>
  paymentHistory() =>
      TsinghuaKitFailure.guard(() => _client.electricity.paymentHistory());
}
