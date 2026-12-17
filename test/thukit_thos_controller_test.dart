import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:thudo/core/service_data_sync.dart';
import 'package:thudo/data/thukit_failure.dart';
import 'package:thudo/data/thukit_read.dart';
import 'package:thudo/data/thukit_service_hall_read.dart';
import 'package:thudo/state/thos_controller.dart';
import 'package:thudo/state/thukit_thos_controller.dart';
import 'package:thukit/read.dart' as provenance;
import 'package:thukit/service_hall.dart' as sdk;
// See data/thukit_service_hall_read.dart: the curated entrypoint does
// not yet export ServiceHallDirectory; take it from the main library.
import 'package:thukit/thukit.dart' show ServiceHallDirectory;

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

class _FakeServiceHallRead implements ThuKitServiceHallRead {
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
            status: switch (view) {
              sdk.ServiceHallTaskView.completed => '办理成功',
              sdk.ServiceHallTaskView.drafts => '草稿',
              sdk.ServiceHallTaskView.copies => '未阅',
              sdk.ServiceHallTaskView.phases || sdk.ServiceHallTaskView.unknown => '正在办理',
            },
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
      thuKitServiceHallReadProvider.overrideWith((ref) async => read),
    ],
  );
  addTearDown(container.dispose);
  return container;
}

void main() {
  test('pending starts from a fresh-cache read and refreshes live', () async {
    final read = _FakeServiceHallRead();
    final container = _containerFor(read);

    final loaded = await container.read(thuKitThosPendingProvider.future);
    expect(loaded.data.tasks.single.title, '奖学金申请');
    expect(loaded.data.reportedPendingCount, 1);
    expect(loaded.isComplete, isTrue);
    expect(loaded.fromCache, isFalse);
    expect(read.pendingPolicies, [sdk.ServiceHallReadPolicy.preferFreshCache]);

    await container.read(thuKitThosPendingProvider.notifier).refresh();
    expect(read.pendingPolicies, [
      sdk.ServiceHallReadPolicy.preferFreshCache,
      sdk.ServiceHallReadPolicy.refresh,
    ]);
  });

  test('the service directory keeps SDK categories and totals', () async {
    final read = _FakeServiceHallRead();
    final container = _containerFor(read);

    final loaded = await container.read(thuKitThosServicesProvider.future);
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

    await container.read(thuKitThosCompletedProvider.future);
    await container.read(thuKitThosDraftsProvider.future);
    await container.read(thuKitThosCopiesProvider.future);
    await container.read(thuKitThosPhasesProvider.future);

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
        .read(thuKitThosCompletedProvider)
        .requireValue;
    expect(completed.data.view, sdk.ServiceHallTaskView.completed);
  });

  test('a structured failure stays typed and maps to the hall message'
      , () async {
    final read = _FakeServiceHallRead();
    read.failureFor = (operation) => operation == 'pending'
        ? const ThuKitFailure(
            service: 'service_hall',
            code: 'session_expired',
          )
        : null;
    final container = _containerFor(read);

    Object? thrown;
    try {
      await container.read(thuKitThosPendingProvider.future);
    } on Object catch (error) {
      thrown = error;
    }
    expect(thrown, isA<ThuKitFailure>());
    expect(thrown, isA<ThuKitFailure>().having((f) => f.service, 'service', 'service_hall'));
    expect(thosFailureMessage(thrown!), '网上服务大厅会话已失效，请重新登录');
  });

  test('a failed refresh becomes an AsyncError without invented rows',
      () async {
    final read = _FakeServiceHallRead();
    final container = _containerFor(read);
    await container.read(thuKitThosPendingProvider.future);

    read.failureFor = (operation) => operation == 'pending'
        ? const ThuKitFailure(
            service: 'service_hall',
            code: 'network_unavailable',
          )
        : null;
    await container.read(thuKitThosPendingProvider.notifier).refresh();

    final value = container.read(thuKitThosPendingProvider);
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

  test('legacy-shaped thos_controller providers route through thuKitServiceHallReadProvider', () async {
    final read = _FakeServiceHallRead();
    final container = _containerFor(read);

    final pending = await container.read(thosPendingProvider.future);
    expect(pending.items.single.title, '奖学金申请');
    expect(pending.complete, isTrue);

    final services = await container.read(thosServicesProvider.future);
    expect(services.items.single.name, '成绩单打印');
    expect(services.complete, isTrue);

    final completed = await container.read(thosCompletedProvider.future);
    expect(completed.kind, 'completed');
    expect(completed.items.single.title, '事项一');

    final unread = await container.read(thosUnreadProvider.future);
    expect(unread.kind, 'unread');
    expect(read.taskCalls.last.view, sdk.ServiceHallTaskView.copies);
  });

  test('thos_controller derives task IDs from real upstream IDs with fallback', () async {
    final read = _IdFakeServiceHallRead();
    final container = _containerFor(read);

    final pending = await container.read(thosPendingProvider.future);
    expect(pending.items.map((e) => e.id).toList(), [
      'proc-1/wi-1',
      'proc-2',
      'srv-3',
      'pending:3',
    ]);

    final completed = await container.read(thosCompletedProvider.future);
    expect(completed.items.map((e) => e.id).toList(), [
      'proc-10/wi-10',
      'completed:1',
    ]);
  });

  test('ServiceDataSyncBus.reset invalidates task list and ThuKit controllers', () async {
    final read = _FakeServiceHallRead();
    final container = _containerFor(read);

    final sub1 = container.listen(thosCompletedProvider, (_, _) {});
    final sub2 = container.listen(thuKitThosPendingProvider, (_, _) {});
    addTearDown(sub1.close);
    addTearDown(sub2.close);

    await container.read(thosCompletedProvider.future);
    await container.read(thuKitThosPendingProvider.future);
    final taskCallsBefore = read.taskCalls.length;
    final pendingCallsBefore = read.pendingPolicies.length;

    ServiceDataSyncBus.instance.reset();

    await container.read(thosCompletedProvider.future);
    await container.read(thuKitThosPendingProvider.future);
    expect(read.taskCalls.length, greaterThan(taskCallsBefore));
    expect(read.pendingPolicies.length, greaterThan(pendingCallsBefore));
  });

  test('thosFailureMessage uses neutral fallback for unknown errors', () {
    expect(thosFailureMessage(StateError('raw')), '网上服务大厅操作失败，请稍后重试');
  });

  test('ThosServicesController invalidates on ServiceDataSyncBus.reset and notifies on refresh', () async {
    final read = _FakeServiceHallRead();
    final container = _containerFor(read);

    final sub = container.listen(thosServicesProvider, (_, _) {});
    addTearDown(sub.close);

    await container.read(thosServicesProvider.future);
    final beforeReset = read.servicePolicies.length;
    ServiceDataSyncBus.instance.reset();
    await container.read(thosServicesProvider.future);
    expect(read.servicePolicies.length, greaterThan(beforeReset));

    final revBefore = ServiceDataSyncBus.instance.revisionOf('thos');
    await container.read(thosServicesProvider.notifier).refresh();
    expect(ServiceDataSyncBus.instance.revisionOf('thos'), greaterThan(revBefore));
  });

  test('ThosCollectedServicesController & thosFilterMetadataProvider propagate errors and sync on reset/mutation', () async {
    final actions = _FakeActionsForControllerTest();
    final container = ProviderContainer(
      overrides: [
        thuKitServiceHallActionsProvider.overrideWith((ref) async => actions),
      ],
    );
    addTearDown(container.dispose);

    final subCollected = container.listen(thosCollectedServicesProvider, (_, _) {});
    final subMeta = container.listen(thosFilterMetadataProvider, (_, _) {});
    addTearDown(subCollected.close);
    addTearDown(subMeta.close);

    // Initial load succeeds.
    final initial = await container.read(thosCollectedServicesProvider.future);
    expect(initial.single.id, 'svc-1');
    final meta = await container.read(thosFilterMetadataProvider.future);
    expect(meta?.units.single.id, 'u-1');

    // Mutation emits ServiceDataSyncBus update for 'thos'.
    final revBefore = ServiceDataSyncBus.instance.revisionOf('thos');
    await container
        .read(thosCollectedServicesProvider.notifier)
        .setCollected('svc-2', true);
    expect(ServiceDataSyncBus.instance.revisionOf('thos'), greaterThan(revBefore));

    // Account-switch reset invalidates both providers and errors propagate instead of being swallowed.
    actions.shouldThrow = true;
    ServiceDataSyncBus.instance.reset();

    await expectLater(
      container.read(thosCollectedServicesProvider.future),
      throwsA(isA<ThuKitFailure>()),
    );
    await expectLater(
      container.read(thosFilterMetadataProvider.future),
      throwsA(isA<ThuKitFailure>()),
    );
  });
}

class _FakeActionsForControllerTest implements ThuKitServiceHallActions {
  bool shouldThrow = false;
  final List<sdk.ServiceHallService> _collected = [
    const sdk.ServiceHallService(
      id: 'svc-1',
      name: '在学证明',
      department: '教务处',
      kind: 'form',
      inOpenPeriod: true,
    ),
  ];

  @override
  Future<List<sdk.ServiceHallService>> collectedServices() async {
    if (shouldThrow) {
      throw const ThuKitFailure(service: 'service_hall', code: 'session_expired');
    }
    return List.of(_collected);
  }

  @override
  Future<sdk.ServiceHallFilterMetadata> filterMetadata() async {
    if (shouldThrow) {
      throw const ThuKitFailure(service: 'service_hall', code: 'session_expired');
    }
    return sdk.ServiceHallFilterMetadata(
      units: const [sdk.ServiceHallFilterOption(id: 'u-1', name: '教务处')],
      categories: const [],
      scenes: const [],
      recentSearches: const [],
    );
  }

  @override
  Future<void> setServiceCollected({
    required String serviceId,
    required bool collected,
  }) async {
    if (collected) {
      _collected.add(
        sdk.ServiceHallService(
          id: serviceId,
          name: '新收藏服务',
          department: '教务处',
          kind: 'form',
          inOpenPeriod: true,
        ),
      );
    } else {
      _collected.removeWhere((s) => s.id == serviceId);
    }
  }

  @override
  Future<void> abortTask({required String procInstId}) async {}
  @override
  Future<void> deleteDraft({required String procInstId}) async {}
  @override
  Future<void> markAllUnreadRead() async {}
  @override
  Future<void> markUnreadRead({
    required String procInstId,
    required String workitemId,
  }) async {}
  @override
  Future<sdk.ServiceHallServiceReminder> serviceReminder({
    required String serviceId,
  }) => throw UnimplementedError();
  @override
  Future<void> submitServiceComment({
    required String serviceId,
    required String procInstId,
    required int score,
    String content = '',
  }) async {}
  @override
  Future<sdk.ServiceHallTaskHistory> taskHistory({
    required String procInstId,
  }) => throw UnimplementedError();
}

class _IdFakeServiceHallRead extends _FakeServiceHallRead {
  @override
  Future<provenance.ReadResult<sdk.ServiceHallPending>> pending({
    required sdk.ServiceHallReadPolicy policy,
  }) async => provenance.ReadResult(
    data: sdk.ServiceHallPending(
      tasks: [
        sdk.ServiceHallTask(
          title: '待办A',
          status: '待我处理',
          step: '审核',
          applicationTime: '2026-09-25 10:00',
          procInstId: 'proc-1',
          workitemId: 'wi-1',
        ),
        sdk.ServiceHallTask(
          title: '待办B',
          status: '待我处理',
          step: '审核',
          applicationTime: '2026-09-25 10:01',
          procInstId: 'proc-2',
        ),
        sdk.ServiceHallTask(
          title: '待办C',
          status: '待我处理',
          step: '审核',
          applicationTime: '2026-09-25 10:02',
          serviceId: 'srv-3',
        ),
        sdk.ServiceHallTask(
          title: '待办D',
          status: '待我处理',
          step: '审核',
          applicationTime: '2026-09-25 10:03',
        ),
      ],
      reportedPendingCount: 4,
      coverage: provenance.ReadCoverage.complete,
    ),
    metadata: _metadata(),
  );

  @override
  Future<provenance.ReadResult<sdk.ServiceHallTaskList>> tasks({
    required sdk.ServiceHallTaskView view,
    required sdk.ServiceHallReadPolicy policy,
  }) async => provenance.ReadResult(
    data: sdk.ServiceHallTaskList(
      view: view,
      tasks: [
        sdk.ServiceHallWorkflowTask(
          title: '事项A',
          status: '办理成功',
          step: '结束',
          applicationTime: '2026-09-24 09:00',
          progressPercent: null,
          procInstId: 'proc-10',
          workitemId: 'wi-10',
        ),
        sdk.ServiceHallWorkflowTask(
          title: '事项B',
          status: '办理成功',
          step: '结束',
          applicationTime: '2026-09-24 09:05',
          progressPercent: null,
        ),
      ],
      reportedTotal: 2,
      coverage: provenance.ReadCoverage.complete,
    ),
    metadata: _metadata(),
  );
}
