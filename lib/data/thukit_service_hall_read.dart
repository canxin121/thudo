import 'package:thukit/read.dart' as provenance;
import 'package:thukit/service_hall.dart' as sdk;
import 'thukit_failure.dart';

/// Narrow read surface over the SDK's service-hall client.
///
/// It exists as one explicit seam: production wraps the single app-scope
/// Client, and offline tests provide a deterministic fake without a Rust
/// runtime. It adds no HTTP, caching, selector, pagination, or retry logic;
/// every read stays inside the SDK's Rust runtime, and the SDK's own domain
/// types (including the opaque [sdk.ServiceHallPhaseReference]) are what the
/// pages consume. The App never rebuilds a task id, selector, or reference.
abstract interface class ThuKitServiceHallRead {
  Future<provenance.ReadResult<sdk.ServiceHallPending>> pending({
    required sdk.ServiceHallReadPolicy policy,
  });

  Future<provenance.ReadResult<sdk.ServiceHallDirectory>> services({
    required sdk.ServiceHallReadPolicy policy,
  });

  Future<provenance.ReadResult<sdk.ServiceHallTaskList>> tasks({
    required sdk.ServiceHallTaskView view,
    required sdk.ServiceHallReadPolicy policy,
  });

  Future<provenance.ReadResult<sdk.ServiceHallPhaseDetails>> phaseDetails({
    required sdk.ServiceHallPhaseReference reference,
    required sdk.ServiceHallReadPolicy policy,
  });
}

/// Adapts the app-scope service-hall client to [ThuKitServiceHallRead].
///
/// The adapter never owns the client's lifetime and never caches results; it
/// only converts the SDK's structured errors into [ThuKitFailure].
final class ClientServiceHallRead implements ThuKitServiceHallRead {
  const ClientServiceHallRead(this._client);

  final sdk.ServiceHallClient _client;

  @override
  Future<provenance.ReadResult<sdk.ServiceHallPending>> pending({
    required sdk.ServiceHallReadPolicy policy,
  }) => ThuKitFailure.guard(() => _client.pending(policy: policy));

  @override
  Future<provenance.ReadResult<sdk.ServiceHallDirectory>> services({
    required sdk.ServiceHallReadPolicy policy,
  }) => ThuKitFailure.guard(() => _client.services(policy: policy));

  @override
  Future<provenance.ReadResult<sdk.ServiceHallTaskList>> tasks({
    required sdk.ServiceHallTaskView view,
    required sdk.ServiceHallReadPolicy policy,
  }) => ThuKitFailure.guard(() => _client.tasks(view: view, policy: policy));

  @override
  Future<provenance.ReadResult<sdk.ServiceHallPhaseDetails>> phaseDetails({
    required sdk.ServiceHallPhaseReference reference,
    required sdk.ServiceHallReadPolicy policy,
  }) => ThuKitFailure.guard(
    () => _client.phaseDetails(reference: reference, policy: policy),
  );
}

