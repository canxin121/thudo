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



/// Narrow action & extended-read surface over [sdk.ServiceHallClient].
abstract interface class ThuKitServiceHallActions {
  Future<sdk.ServiceHallTaskHistory> taskHistory({required String procInstId});

  Future<List<sdk.ServiceHallService>> collectedServices();

  Future<sdk.ServiceHallFilterMetadata> filterMetadata();

  Future<sdk.ServiceHallServiceReminder> serviceReminder({
    required String serviceId,
  });

  Future<void> setServiceCollected({
    required String serviceId,
    required bool collected,
  });

  Future<void> abortTask({required String procInstId});

  Future<void> deleteDraft({required String procInstId});

  Future<void> markUnreadRead({
    required String procInstId,
    required String workitemId,
  });

  Future<void> markAllUnreadRead();

  Future<void> submitServiceComment({
    required String serviceId,
    required String procInstId,
    required int score,
    String content = '',
  });
}

final class ClientServiceHallActions implements ThuKitServiceHallActions {
  const ClientServiceHallActions(this._client);

  final sdk.ServiceHallClient _client;

  @override
  Future<sdk.ServiceHallTaskHistory> taskHistory({required String procInstId}) =>
      ThuKitFailure.guard(() => _client.taskHistory(procInstId: procInstId));

  @override
  Future<List<sdk.ServiceHallService>> collectedServices() =>
      ThuKitFailure.guard(() => _client.collectedServices());

  @override
  Future<sdk.ServiceHallFilterMetadata> filterMetadata() =>
      ThuKitFailure.guard(() => _client.filterMetadata());

  @override
  Future<sdk.ServiceHallServiceReminder> serviceReminder({
    required String serviceId,
  }) => ThuKitFailure.guard(
    () => _client.serviceReminder(serviceId: serviceId),
  );

  @override
  Future<void> setServiceCollected({
    required String serviceId,
    required bool collected,
  }) => ThuKitFailure.guard(
    () => _client.setServiceCollected(
      serviceId: serviceId,
      collected: collected,
    ),
  );

  @override
  Future<void> abortTask({required String procInstId}) =>
      ThuKitFailure.guard(() => _client.abortTask(procInstId: procInstId));

  @override
  Future<void> deleteDraft({required String procInstId}) =>
      ThuKitFailure.guard(() => _client.deleteDraft(procInstId: procInstId));

  @override
  Future<void> markUnreadRead({
    required String procInstId,
    required String workitemId,
  }) => ThuKitFailure.guard(
    () => _client.markUnreadRead(
      procInstId: procInstId,
      workitemId: workitemId,
    ),
  );

  @override
  Future<void> markAllUnreadRead() =>
      ThuKitFailure.guard(() => _client.markAllUnreadRead());

  @override
  Future<void> submitServiceComment({
    required String serviceId,
    required String procInstId,
    required int score,
    String content = '',
  }) => ThuKitFailure.guard(
    () => _client.submitServiceComment(
      serviceId: serviceId,
      procInstId: procInstId,
      score: score,
      content: content,
    ),
  );
}
