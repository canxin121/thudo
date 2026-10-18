import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shuimuli/data/tsinghua_kit_failure.dart';
import 'package:shuimuli/data/tsinghua_kit_read.dart';
import 'package:shuimuli/data/tsinghua_kit_service_hall_read.dart';
import 'package:shuimuli/state/tsinghua_kit_thos_controller.dart';
import 'package:tsinghua_kit/read.dart' as provenance;
import 'package:tsinghua_kit/service_hall.dart' as sdk;
// See data/tsinghua_kit_service_hall_read.dart: the curated entrypoint does
// not yet export ServiceHallDirectory; take it from the main library.
import 'package:tsinghua_kit/tsinghua_kit.dart' show ServiceHallDirectory;

provenance.ReadMetadata _metadata({
  provenance.ReadSource source = provenance.ReadSource.live,
  provenance.CacheFreshness freshness = provenance.CacheFreshness.notApplicable,
  provenance.ReadCoverage coverage = provenance.ReadCoverage.complete,
}) => provenance.ReadMetadata(
  source: source,
  freshness: freshness,
  observedAt: DateTime.utc(2026, 9, 26, 8),
  coverage: coverage,
);

class _FakeServiceHallRead implements TsinghuaKitServiceHallRead {
  final pendingPolicies = <sdk.ServiceHallReadPolicy>[];
  final servicePolicies = <sdk.ServiceHallReadPolicy>[];
  final taskCalls = <({sdk.ServiceHallTaskView view, sdk.ServiceHallReadPolicy policy})>[];
  Object? Function(String operation)? failureFor;

  @override
  Future<provenance.ReadResult<sdk.ServiceHallPending>> pending({
    required sdk.ServiceHallReadPolicy policy,
  }) async {
    pendingPolicies.add(policy);
    final failure = failureFor?.call('pending');
    if (failure != null) throw failure;
    return provenance.ReadResult(
      data: sdk.ServiceHallPending(
        tasks: [
          sdk.ServiceHallTask(
            title: '奖学金申请',
            status: '待我处理',
            step: '院系审核',
            applicationTime: '2026-09-25 10:00',
            progressPercent: 40,
          ),
        ],
        reportedPendingCount: 1,
        coverage: provenance.ReadCoverage.complete,
      ),
      metadata: _metadata(),
    );
  }

  @override
  Future<provenance.ReadResult<ServiceHallDirectory>> services({
    required sdk.ServiceHallReadPolicy policy,
  }) async {
    servicePolicies.add(policy);
    return provenance.ReadResult(
      data: ServiceHallDirectory(
        services: [
          sdk.ServiceHallService(
            name: '成绩单打印',
            department: '教务处',
            kind: 'form',
            inOpenPeriod: true,
          ),
        ],
        reportedTotal: 1,
        coverage: provenance.ReadCoverage.complete,
      ),
      metadata: _metadata(),
    );
  }

  @override
  Future<provenance.ReadResult<sdk.ServiceHallTaskList>> tasks({
    required sdk.ServiceHallTaskView view,
    required sdk.ServiceHallReadPolicy policy,
  }) async {
    taskCalls.add((view: view, policy: policy));
    return provenance.ReadResult(
      data: sdk.ServiceHallTaskList(
        view: view,
        tasks: [
          sdk.ServiceHallWorkflowTask(
            title: '事项一',
            status: '正在办理',
            step: '审核中',
            applicationTime: '2026-09-24 09:00',
            progressPercent: null,
          ),
        ],
        reportedTotal: 1,
        coverage: provenance.ReadCoverage.complete,
      ),
      metadata: _metadata(),
    );
  }

  @override
  Future<provenance.ReadResult<sdk.ServiceHallPhaseDetails>> phaseDetails({
    required sdk.ServiceHallPhaseReference reference,
    required sdk.ServiceHallReadPolicy policy,
  }) =>
      throw UnimplementedError('phase references are produced by a real SDK read');
}

ProviderContainer _containerFor(_FakeServiceHallRead read) {
  final container = ProviderContainer(
    overrides: [
      tsinghuaKitServiceHallReadProvider.overrideWith((ref) async => read),
    ],
  );
  addTearDown(container.dispose);
  return container;
}

void main() {
  test('pending starts from a fresh-cache read and refreshes live', () async {
    final read = _FakeServiceHallRead();
    final container = _containerFor(read);

    final loaded = await container.read(tsinghuaKitThosPendingProvider.future);
    expect(loaded.data.tasks.single.title, '奖学金申请');
    expect(loaded.data.reportedPendingCount, 1);
    expect(loaded.isComplete, isTrue);
    expect(loaded.fromCache, isFalse);
    expect(read.pendingPolicies, [sdk.ServiceHallReadPolicy.preferFreshCache]);

    await container.read(tsinghuaKitThosPendingProvider.notifier).refresh();
    expect(read.pendingPolicies, [
      sdk.ServiceHallReadPolicy.preferFreshCache,
      sdk.ServiceHallReadPolicy.refresh,
    ]);
  });

  test('the service directory keeps SDK categories and totals', () async {
    final read = _FakeServiceHallRead();
    final container = _containerFor(read);

    final loaded = await container.read(tsinghuaKitThosServicesProvider.future);
    final service = loaded.data.services.single;
    expect(service.name, '成绩单打印');
    expect(service.department, '教务处');
    expect(service.kind, 'form');
    expect(service.inOpenPeriod, isTrue);
    expect(loaded.data.reportedTotal, 1);
    expect(read.servicePolicies, [sdk.ServiceHallReadPolicy.preferFreshCache]);
  });

  test('each task list requests its own SDK view', () async {
    final read = _FakeServiceHallRead();
    final container = _containerFor(read);

    await container.read(tsinghuaKitThosCompletedProvider.future);
    await container.read(tsinghuaKitThosDraftsProvider.future);
    await container.read(tsinghuaKitThosCopiesProvider.future);
    await container.read(tsinghuaKitThosPhasesProvider.future);

    expect(read.taskCalls.map((call) => call.view), [
      sdk.ServiceHallTaskView.completed,
      sdk.ServiceHallTaskView.drafts,
      sdk.ServiceHallTaskView.copies,
      sdk.ServiceHallTaskView.phases,
    ]);
    expect(
      read.taskCalls.map((call) => call.policy),
      everyElement(sdk.ServiceHallReadPolicy.preferFreshCache),
    );
    final completed = container
        .read(tsinghuaKitThosCompletedProvider)
        .requireValue;
    expect(completed.data.view, sdk.ServiceHallTaskView.completed);
  });

  test('a structured failure stays typed and maps to the hall message'
      , () async {
    final read = _FakeServiceHallRead();
    read.failureFor = (operation) => operation == 'pending'
        ? const TsinghuaKitFailure(
            service: 'service_hall',
            code: 'session_expired',
          )
        : null;
    final container = _containerFor(read);

    Object? thrown;
    try {
      await container.read(tsinghuaKitThosPendingProvider.future);
    } on Object catch (error) {
      thrown = error;
    }
    expect(thrown, isA<TsinghuaKitFailure>());
    expect(thrown, isA<TsinghuaKitFailure>().having((f) => f.service, 'service', 'service_hall'));
    expect(thosFailureMessage(thrown!), '网上服务大厅会话已失效，请重新登录');
  });

  test('a failed refresh becomes an AsyncError without invented rows',
      () async {
    final read = _FakeServiceHallRead();
    final container = _containerFor(read);
    await container.read(tsinghuaKitThosPendingProvider.future);

    read.failureFor = (operation) => operation == 'pending'
        ? const TsinghuaKitFailure(
            service: 'service_hall',
            code: 'network_unavailable',
          )
        : null;
    await container.read(tsinghuaKitThosPendingProvider.notifier).refresh();

    final value = container.read(tsinghuaKitThosPendingProvider);
    expect(value.hasError, isTrue);
    expect(thosFailureMessage(value.error!), '网上服务大厅网络连接失败，请稍后重试');
  });

  test('read-only presentation helpers describe SDK metadata', () async {
    final cached = provenance.ReadResult(
      data: 'value',
      metadata: _metadata(
        source: provenance.ReadSource.persistentCache,
        freshness: provenance.CacheFreshness.stale,
        coverage: provenance.ReadCoverage.partialReadLimitReached,
      ),
    );
    expect(cached.isComplete, isFalse);
    expect(cached.fromCache, isTrue);

    final live = provenance.ReadResult(data: 'value', metadata: _metadata());
    expect(live.isComplete, isTrue);
    expect(live.fromCache, isFalse);
  });
}
