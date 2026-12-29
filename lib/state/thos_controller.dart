import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:thukit/core.dart' show ThuKitException;
import 'package:thukit/read.dart' as provenance;
import 'package:thukit/service_hall.dart' as sdk;

import '../core/service_data_sync.dart';
import '../data/thukit_failure.dart';
import '../data/thukit_service_hall_read.dart';
import 'campus_auth_controller.dart';
import 'swr_async_value.dart';
import 'thukit_thos_controller.dart';


/// Canonical THOS task center root URL used when a task does not have a real
/// upstream task ID.
const String thosTaskCenterUrl =
    'https://thos.tsinghua.edu.cn/fp/view?m=fp#act=fp/taskcenter';

/// Returns true when [id] is empty or a locally fabricated placeholder such as
/// `'service:0'`, `'pending:0'`, or `'completed:0'` rather than a real THOS ID.
bool isSyntheticThosId(String id) {
  final trimmed = id.trim();
  return trimmed.isEmpty || trimmed.contains(':');
}

String _deriveTaskId({
  required String kind,
  required int index,
  required Set<String> seenIds,
  String? workitemId,
  String? procInstId,
  String? serviceId,
}) {
  final wid = workitemId?.trim() ?? '';
  final pid = procInstId?.trim() ?? '';
  final sid = serviceId?.trim() ?? '';
  String? candidate;
  if (wid.isNotEmpty && pid.isNotEmpty) {
    candidate = '$pid/$wid';
  } else if (pid.isNotEmpty) {
    candidate = pid;
  } else if (wid.isNotEmpty) {
    candidate = wid;
  } else if (sid.isNotEmpty) {
    candidate = sid;
  }
  if (candidate != null &&
      !candidate.contains(RegExp(r'[\u0000-\u001F\u007F]')) &&
      seenIds.add(candidate)) {
    return candidate;
  }
  var fallback = '$kind:$index';
  var suffix = 0;
  while (!seenIds.add(fallback)) {
    suffix++;
    fallback = '$kind:$index:$suffix';
  }
  return fallback;
}

/// Pure-Dart view model for a single THOS workflow task item.
typedef ThosTask = ThosTaskData;

class ThosTaskData {
  const ThosTaskData({
    required this.id,
    required this.title,
    required this.status,
    required this.node,
    required this.date,
    this.progress,
    this.procInstId,
    this.serviceId,
    this.workitemId,
    this.starRating,
    this.summary,
  });

  final String id;
  final String title;
  final String status;
  final String node;
  final String date;
  final int? progress;
  final String? procInstId;
  final String? serviceId;
  final String? workitemId;
  final int? starRating;
  final String? summary;
}

/// Pure-Dart view model for pending THOS tasks.
class ThosPendingData {
  const ThosPendingData({
    required this.items,
    required this.reportedTodoCount,
    required this.complete,
    required this.generatedAt,
    required this.source,
    required this.status,
    this.error,
  });

  final List<ThosTaskData> items;
  final int reportedTodoCount;
  final bool complete;
  final String generatedAt;
  final String source;
  final String status;
  final String? error;
}

/// Pure-Dart view model for one THOS task list view (completed, drafts, unread, phases).
class ThosTaskListData {
  const ThosTaskListData({
    required this.kind,
    required this.items,
    required this.reportedTotal,
    required this.complete,
    required this.generatedAt,
    required this.source,
    required this.status,
    this.error,
  });

  final String kind;
  final List<ThosTaskData> items;
  final int reportedTotal;
  final bool complete;
  final String generatedAt;
  final String source;
  final String status;
  final String? error;
}

/// Pure-Dart view model for one item within a THOS workflow phase step.
class ThosPhaseStepItemData {
  const ThosPhaseStepItemData({required this.name, required this.state});

  final String name;
  final String state;
}

/// Pure-Dart view model for one step within a THOS phase workflow.
class ThosPhaseStepData {
  const ThosPhaseStepData({
    required this.order,
    required this.name,
    required this.state,
    required this.items,
  });

  final String order;
  final String name;
  final String state;
  final List<ThosPhaseStepItemData> items;
}

/// Pure-Dart view model for phase step details of a THOS workflow task.
class ThosPhaseStepsData {
  const ThosPhaseStepsData({
    required this.taskId,
    required this.steps,
    required this.generatedAt,
    required this.source,
    required this.status,
  });

  final String taskId;
  final List<ThosPhaseStepData> steps;
  final String generatedAt;
  final String source;
  final String status;
}

/// Pure-Dart view model for a single THOS online service directory entry.
class ThosServiceData {
  const ThosServiceData({
    required this.id,
    required this.name,
    required this.department,
    this.kind,
    this.inOpenPeriod,
  });

  final String id;
  final String name;
  final String department;
  final String? kind;
  final bool? inOpenPeriod;
}

/// Pure-Dart view model for the THOS online service directory.
class ThosServicesData {
  const ThosServicesData({
    required this.items,
    required this.reportedTotal,
    required this.complete,
    required this.generatedAt,
    required this.source,
    required this.status,
    this.error,
  });

  final List<ThosServiceData> items;
  final int reportedTotal;
  final bool complete;
  final String generatedAt;
  final String source;
  final String status;
  final String? error;
}

/// Per-container registry mapping synthetic phase task IDs produced by
/// [ThosTaskListController] to the SDK's opaque [sdk.ServiceHallPhaseReference].
final thosPhaseReferencesProvider =
    Provider<Map<String, sdk.ServiceHallPhaseReference>>((ref) => {});

final thosPendingProvider =
    AsyncNotifierProvider.autoDispose<
      ThosPendingController,
      ThosPendingData
    >(ThosPendingController.new, retry: (_, _) => null);

final thosServicesProvider =
    AsyncNotifierProvider.autoDispose<
      ThosServicesController,
      ThosServicesData
    >(ThosServicesController.new, retry: (_, _) => null);

final thosCompletedProvider =
    AsyncNotifierProvider.autoDispose<
      ThosTaskListController,
      ThosTaskListData
    >(() => ThosTaskListController('completed'), retry: (_, _) => null);
final thosDraftsProvider =
    AsyncNotifierProvider.autoDispose<
      ThosTaskListController,
      ThosTaskListData
    >(() => ThosTaskListController('drafts'), retry: (_, _) => null);
final thosUnreadProvider =
    AsyncNotifierProvider.autoDispose<
      ThosTaskListController,
      ThosTaskListData
    >(() => ThosTaskListController('unread'), retry: (_, _) => null);
final thosPhasesProvider =
    AsyncNotifierProvider.autoDispose<
      ThosTaskListController,
      ThosTaskListData
    >(() => ThosTaskListController('phases'), retry: (_, _) => null);

String _sourceLabel(provenance.ReadSource source) => switch (source) {
  provenance.ReadSource.persistentCache => 'cache',
  _ => 'live',
};

sdk.ServiceHallReadPolicy _readPolicy(bool forceRefresh) => forceRefresh
    ? sdk.ServiceHallReadPolicy.refresh
    : sdk.ServiceHallReadPolicy.preferFreshCache;

sdk.ServiceHallTaskView _taskViewForKind(String kind) => switch (kind) {
  'completed' => sdk.ServiceHallTaskView.completed,
  'drafts' => sdk.ServiceHallTaskView.drafts,
  'unread' => sdk.ServiceHallTaskView.copies,
  'phases' => sdk.ServiceHallTaskView.phases,
  _ => throw StateError('网上服务大厅事项类别未确认，已停止读取'),
};

/// Loads phase step details for [taskId] via [ThuKitServiceHallRead] (backed
/// by `thuKitClientProvider` / `client.serviceHall.phaseDetails`).
Future<ThosPhaseStepsData> loadThosPhaseStepsFromServiceHall({
  required ThuKitServiceHallRead read,
  required Map<String, sdk.ServiceHallPhaseReference> phaseRefs,
  required String taskId,
  required bool forceRefresh,
}) async {
  final reference = phaseRefs[taskId];
  if (reference == null) {
    throw StateError('请先刷新完整的阶段性事项列表，再读取步骤');
  }
  final result = await read.phaseDetails(
    reference: reference,
    policy: _readPolicy(forceRefresh),
  );
  final dto = ThosPhaseStepsData(
    taskId: taskId,
    steps: result.data.steps
        .map(
          (step) => ThosPhaseStepData(
            order: step.order,
            name: step.name,
            state: step.state,
            items: step.items
                .map(
                  (item) => ThosPhaseStepItemData(
                    name: item.name,
                    state: item.state,
                  ),
                )
                .toList(growable: false),
          ),
        )
        .toList(growable: false),
    generatedAt: result.metadata.observedAt.toUtc().toIso8601String(),
    source: _sourceLabel(result.metadata.source),
    status: 'ready',
  );
  return validateThosPhaseSteps(dto, expectedTaskId: taskId);
}

class ThosTaskListController extends AsyncNotifier<ThosTaskListData> {
  ThosTaskListController(this.kind);

  static const _syncServiceId = 'thos';

  final String kind;
  Future<void>? _refresh;
  int _generation = 0;
  int _lastSyncRevision = 0;
  int _lastResetGeneration = 0;
  bool _notifyingSync = false;

  @override
  Future<ThosTaskListData> build() async {
    final generation = ++_generation;
    _refresh = null;
    final bus = ServiceDataSyncBus.instance;
    _lastSyncRevision = bus.revisionOf(_syncServiceId);
    _lastResetGeneration = bus.resetGeneration;
    void handleSync() {
      if (!ref.mounted || generation != _generation || _notifyingSync) return;
      final nextResetGen = bus.resetGeneration;
      final nextRevision = bus.revisionOf(_syncServiceId);
      if (nextResetGen == _lastResetGeneration &&
          nextRevision == _lastSyncRevision) {
        return;
      }
      _lastResetGeneration = nextResetGen;
      _lastSyncRevision = nextRevision;
      ref.invalidateSelf();
    }

    bus.addListener(handleSync);
    ref.onDispose(() {
      _generation++;
      bus.removeListener(handleSync);
    });
    final read = await ref.watch(thuKitServiceHallReadProvider.future);
    if (!ref.mounted || generation != _generation) {
      throw StateError('服务大厅事项会话已改变');
    }
    _notifyingSync = true;
    final ThosTaskListData result;
    try {
      result = await _load(read, false);
    } finally {
      _lastSyncRevision = bus.revisionOf(_syncServiceId);
      _lastResetGeneration = bus.resetGeneration;
      _notifyingSync = false;
    }
    if (!ref.mounted || generation != _generation) {
      throw StateError('服务大厅事项会话已改变');
    }
    return result;
  }

  Future<ThosTaskListData> _load(
    ThuKitServiceHallRead read,
    bool force,
  ) async {
    final view = _taskViewForKind(kind);
    final result = await read.tasks(view: view, policy: _readPolicy(force));
    final complete = result.data.coverage == provenance.ReadCoverage.complete;
    final phaseRefs = kind == 'phases'
        ? ref.read(thosPhaseReferencesProvider)
        : null;
    phaseRefs?.clear();

    final items = <ThosTaskData>[];
    final seenIds = <String>{};
    for (var i = 0; i < result.data.tasks.length; i++) {
      final task = result.data.tasks[i];
      final id = _deriveTaskId(
        kind: kind,
        index: i,
        seenIds: seenIds,
        workitemId: task.workitemId,
        procInstId: task.procInstId,
        serviceId: task.serviceId,
      );
      if (phaseRefs != null && task.phaseReference != null) {
        phaseRefs[id] = task.phaseReference!;
      }
      items.add(
        ThosTaskData(
          id: id,
          title: task.title,
          status: task.status,
          node: task.step,
          date: task.applicationTime,
          progress: task.progressPercent,
          procInstId: task.procInstId,
          serviceId: task.serviceId,
          workitemId: task.workitemId,
          starRating: task.starRating,
          summary: task.summary,
        ),
      );
    }

    final dto = ThosTaskListData(
      kind: kind,
      items: items,
      reportedTotal: result.data.reportedTotal,
      complete: complete,
      generatedAt: result.metadata.observedAt.toUtc().toIso8601String(),
      source: _sourceLabel(result.metadata.source),
      status: complete ? 'ready' : 'partial',
      error: complete ? null : '部分事项未完整读取，请稍后刷新',
    );
    return validateThosTaskList(dto, expectedKind: kind);
  }

  Future<void> refresh() {
    if (_refresh != null) return _refresh!;
    if (state.isLoading) return Future<void>.value();
    final generation = _generation;
    state = state.toSwrLoading();
    return _refresh = () async {
      final bus = ServiceDataSyncBus.instance;
      final revBefore = bus.revisionOf(_syncServiceId);
      _notifyingSync = true;
      try {
        final read = await ref.read(thuKitServiceHallReadProvider.future);
        if (!ref.mounted || generation != _generation) return;
        final result = await _load(read, true);
        if (ref.mounted && generation == _generation) {
          state = AsyncData(result);
          if (result.source == 'live' &&
              bus.revisionOf(_syncServiceId) == revBefore) {
            bus.notifyUpdated(_syncServiceId);
          }
        }
      } on Object catch (error, stack) {
        if (ref.mounted && generation == _generation) {
          state = state.toSwrError(error, stack);
        }
      } finally {
        _lastSyncRevision = bus.revisionOf(_syncServiceId);
        _lastResetGeneration = bus.resetGeneration;
        _notifyingSync = false;
        if (generation == _generation) _refresh = null;
      }
    }();
  }
}

ThosTaskListData validateThosTaskList(
  ThosTaskListData value, {
  required String expectedKind,
}) {
  final generated = DateTime.tryParse(value.generatedAt);
  bool safe(String s) => !s.contains(RegExp(r'[\u0000-\u001F\u007F]'));
  const statuses = {
    'completed': {'办理成功', '办理失败', '已撤回', '已办结'},
    'drafts': {'草稿'},
    'unread': {'未阅', '已阅'},
    'phases': {'正在办理', '办理成功', '办理失败', '状态未知'},
  };
  if (value.kind != expectedKind ||
      !statuses.containsKey(value.kind) ||
      !{'live', 'cache'}.contains(value.source) ||
      value.status != (value.complete ? 'ready' : 'partial') ||
      value.complete != (value.error == null) ||
      (!value.complete &&
          (value.error!.trim().isEmpty || !safe(value.error!))) ||
      generated == null ||
      !RegExp(r'(Z|[+-]\d{2}:\d{2})$').hasMatch(value.generatedAt) ||
      value.reportedTotal < 0 ||
      (value.complete && value.items.length != value.reportedTotal) ||
      value.items.map((item) => item.id).toSet().length != value.items.length ||
      value.items.any(
        (item) =>
            item.id.trim().isEmpty ||
            item.title.trim().isEmpty ||
            !statuses[value.kind]!.contains(item.status) ||
            ![item.id, item.title, item.node, item.date].every(safe) ||
            (item.progress != null &&
                (item.progress! < 0 || item.progress! > 100)),
      )) {
    throw StateError('网上服务大厅事项数据格式未确认，请稍后重试');
  }
  return value;
}

ThosPhaseStepsData validateThosPhaseSteps(
  ThosPhaseStepsData value, {
  required String expectedTaskId,
}) {
  bool safe(String text) =>
      text.isNotEmpty && !text.contains(RegExp(r'[\u0000-\u001F\u007F]'));
  const states = {'未开始', '正在办理', '已完成', '办理失败', '状态未知（服务返回）'};
  if (value.taskId != expectedTaskId ||
      !safe(value.taskId) ||
      !{'live', 'cache'}.contains(value.source) ||
      value.status != 'ready' ||
      DateTime.tryParse(value.generatedAt) == null ||
      !RegExp(r'(Z|[+-]\d{2}:\d{2})$').hasMatch(value.generatedAt) ||
      value.steps.length > 200 ||
      value.steps.any(
        (step) =>
            !safe(step.order) ||
            !safe(step.name) ||
            !states.contains(step.state) ||
            step.items.length > 200 ||
            step.items.any(
              (item) => !safe(item.name) || !states.contains(item.state),
            ),
      )) {
    throw StateError('网上服务大厅阶段步骤数据格式未确认，请稍后重试');
  }
  return value;
}

class ThosServicesController extends AsyncNotifier<ThosServicesData> {
  static const _syncServiceId = 'thos';

  Future<void>? _refresh;
  int _generation = 0;
  int _lastSyncRevision = 0;
  int _lastResetGeneration = 0;
  bool _notifyingSync = false;

  @override
  Future<ThosServicesData> build() async {
    final generation = ++_generation;
    _refresh = null;
    final bus = ServiceDataSyncBus.instance;
    _lastSyncRevision = bus.revisionOf(_syncServiceId);
    _lastResetGeneration = bus.resetGeneration;
    void handleSync() {
      if (!ref.mounted || generation != _generation || _notifyingSync) return;
      final nextResetGen = bus.resetGeneration;
      final nextRevision = bus.revisionOf(_syncServiceId);
      if (nextResetGen == _lastResetGeneration &&
          nextRevision == _lastSyncRevision) {
        return;
      }
      _lastResetGeneration = nextResetGen;
      _lastSyncRevision = nextRevision;
      ref.invalidateSelf();
    }

    bus.addListener(handleSync);
    ref.onDispose(() {
      _generation++;
      bus.removeListener(handleSync);
    });
    final read = await ref.watch(thuKitServiceHallReadProvider.future);
    if (!ref.mounted || generation != _generation) {
      throw StateError('服务目录会话已改变');
    }
    _notifyingSync = true;
    final ThosServicesData result;
    try {
      result = await _load(read, false);
    } finally {
      _lastSyncRevision = bus.revisionOf(_syncServiceId);
      _lastResetGeneration = bus.resetGeneration;
      _notifyingSync = false;
    }
    if (!ref.mounted || generation != _generation) {
      throw StateError('服务目录会话已改变');
    }
    return result;
  }

  Future<ThosServicesData> _load(
    ThuKitServiceHallRead read,
    bool force,
  ) async {
    final result = await read.services(policy: _readPolicy(force));
    final complete = result.data.coverage == provenance.ReadCoverage.complete;
    final seenIds = <String>{};
    final items = <ThosServiceData>[
      for (var i = 0; i < result.data.services.length; i++)
        () {
          final rawId = result.data.services[i].id?.trim() ?? '';
          final id = (rawId.isNotEmpty && seenIds.add(rawId))
              ? rawId
              : 'service:$i';
          return ThosServiceData(
            id: id,
            name: result.data.services[i].name,
            department: result.data.services[i].department,
            kind: result.data.services[i].kind,
            inOpenPeriod: result.data.services[i].inOpenPeriod,
          );
        }(),
    ];
    final dto = ThosServicesData(
      items: items,
      reportedTotal: result.data.reportedTotal,
      complete: complete,
      generatedAt: result.metadata.observedAt.toUtc().toIso8601String(),
      source: _sourceLabel(result.metadata.source),
      status: complete ? 'ready' : 'partial',
      error: complete ? null : '部分服务目录未完整读取，请稍后刷新',
    );
    return validateThosServices(dto);
  }

  Future<void> refresh() {
    if (_refresh != null) return _refresh!;
    if (state.isLoading) return Future<void>.value();
    final generation = _generation;
    state = state.toSwrLoading();
    return _refresh = () async {
      try {
        final read = await ref.read(thuKitServiceHallReadProvider.future);
        if (!ref.mounted || generation != _generation) return;
        final result = await _load(read, true);
        if (ref.mounted && generation == _generation) {
          state = AsyncData(result);
          _notifySyncUpdated();
        }
      } on Object catch (error, stack) {
        if (ref.mounted && generation == _generation) {
          state = state.toSwrError(error, stack);
        }
      } finally {
        if (generation == _generation) _refresh = null;
      }
    }();
  }

  void _notifySyncUpdated() {
    final bus = ServiceDataSyncBus.instance;
    _notifyingSync = true;
    try {
      bus.notifyUpdated(_syncServiceId);
      _lastSyncRevision = bus.revisionOf(_syncServiceId);
      _lastResetGeneration = bus.resetGeneration;
    } finally {
      _notifyingSync = false;
    }
  }
}

ThosServicesData validateThosServices(ThosServicesData value) {
  final generated = DateTime.tryParse(value.generatedAt);
  bool safe(String s) => !s.contains(RegExp(r'[\u0000-\u001F\u007F]'));
  if (!{'live', 'cache'}.contains(value.source) ||
      value.status != (value.complete ? 'ready' : 'partial') ||
      value.complete != (value.error == null) ||
      (!value.complete &&
          (value.error!.trim().isEmpty || !safe(value.error!))) ||
      generated == null ||
      !RegExp(r'(Z|[+-]\d{2}:\d{2})$').hasMatch(value.generatedAt) ||
      value.reportedTotal < 0 ||
      (value.complete && value.items.length != value.reportedTotal) ||
      value.items.map((item) => item.id).toSet().length != value.items.length ||
      value.items.any(
        (item) =>
            item.id.trim().isEmpty ||
            item.name.trim().isEmpty ||
            ![item.id, item.name, item.department].every(safe) ||
            (item.kind != null &&
                !{'form', 'guide', 'integration', 'group'}.contains(item.kind)),
      )) {
    throw StateError('网上服务大厅服务目录数据格式未确认，请稍后重试');
  }
  return value;
}

class ThosPendingController extends AsyncNotifier<ThosPendingData> {
  static const _syncServiceId = 'thos';

  Future<void>? _refresh;
  int _generation = 0;
  int _lastSyncRevision = 0;
  int _lastResetGeneration = 0;
  bool _notifyingSync = false;

  @override
  Future<ThosPendingData> build() async {
    final generation = ++_generation;
    _refresh = null;
    final bus = ServiceDataSyncBus.instance;
    _lastSyncRevision = bus.revisionOf(_syncServiceId);
    _lastResetGeneration = bus.resetGeneration;
    void handleSync() {
      if (!ref.mounted || generation != _generation || _notifyingSync) return;
      final nextResetGen = bus.resetGeneration;
      final nextRevision = bus.revisionOf(_syncServiceId);
      if (nextResetGen == _lastResetGeneration &&
          nextRevision == _lastSyncRevision) {
        return;
      }
      _lastResetGeneration = nextResetGen;
      _lastSyncRevision = nextRevision;
      ref.invalidateSelf();
    }

    bus.addListener(handleSync);
    ref.onDispose(() {
      _generation++;
      bus.removeListener(handleSync);
    });
    // ignore: deprecated_member_use
    final isRecoveringAuth = ref.exists(campusAuthProvider) &&
        ref.watch(
          campusAuthProvider.select(
            (auth) => auth.isLoading || auth.value?.isRecoveringSession == true,
          ),
        );
    final read = await ref.watch(thuKitServiceHallReadProvider.future);
    if (!ref.mounted || generation != _generation) {
      throw StateError('待办会话已改变');
    }
    if (isRecoveringAuth) {
      // Cold-start silent trusted-device recovery is actively running (~350ms).
      // Serve cached THOS tasks immediately if present; otherwise stay cleanly
      // in loading state until recovery finishes and Riverpod rebuilds this
      // provider, preventing a transient `service_hall:session_expired` flash.
      try {
        return await _load(read, false, cacheOnly: true);
      } on Object {
        return Completer<ThosPendingData>().future;
      }
    }
    _notifyingSync = true;
    final ThosPendingData result;
    try {
      result = await _load(read, false);
    } finally {
      _lastSyncRevision = bus.revisionOf(_syncServiceId);
      _lastResetGeneration = bus.resetGeneration;
      _notifyingSync = false;
    }
    if (!ref.mounted || generation != _generation) {
      throw StateError('待办会话已改变');
    }
    return result;
  }

  Future<ThosPendingData> _load(
    ThuKitServiceHallRead read,
    bool force, {
    bool cacheOnly = false,
  }) async {
    final result = await read.pending(
      policy: cacheOnly
          ? sdk.ServiceHallReadPolicy.cacheOnly
          : _readPolicy(force),
    );
    final complete = result.data.coverage == provenance.ReadCoverage.complete;
    final seenIds = <String>{};
    final items = <ThosTaskData>[
      for (var i = 0; i < result.data.tasks.length; i++)
        ThosTaskData(
          id: _deriveTaskId(
            kind: 'pending',
            index: i,
            seenIds: seenIds,
            workitemId: result.data.tasks[i].workitemId,
            procInstId: result.data.tasks[i].procInstId,
            serviceId: result.data.tasks[i].serviceId,
          ),
          title: result.data.tasks[i].title,
          status: result.data.tasks[i].status,
          node: result.data.tasks[i].step,
          date: result.data.tasks[i].applicationTime,
          progress: result.data.tasks[i].progressPercent,
          procInstId: result.data.tasks[i].procInstId,
          serviceId: result.data.tasks[i].serviceId,
          workitemId: result.data.tasks[i].workitemId,
          starRating: result.data.tasks[i].starRating,
          summary: result.data.tasks[i].summary,
        ),
    ];
    final dto = ThosPendingData(
      items: items,
      reportedTodoCount: result.data.reportedPendingCount,
      complete: complete,
      generatedAt: result.metadata.observedAt.toUtc().toIso8601String(),
      source: _sourceLabel(result.metadata.source),
      status: complete ? 'ready' : 'partial',
      error: complete ? null : '部分待办未完整读取，请稍后刷新',
    );
    return validateThosPending(dto);
  }

  Future<void> refresh() {
    if (_refresh != null) return _refresh!;
    if (state.isLoading) return Future<void>.value();
    final generation = _generation;
    state = state.toSwrLoading();
    return _refresh = () async {
      final revBefore = ServiceDataSyncBus.instance.revisionOf(_syncServiceId);
      _notifyingSync = true;
      try {
        final read = await ref.read(thuKitServiceHallReadProvider.future);
        if (!ref.mounted || generation != _generation) return;
        final result = await _load(read, true);
        if (ref.mounted && generation == _generation) {
          state = AsyncData(result);
          if (result.source == 'live' &&
              ServiceDataSyncBus.instance.revisionOf(_syncServiceId) ==
                  revBefore) {
            ServiceDataSyncBus.instance.notifyUpdated(_syncServiceId);
          }
        }
      } on Object catch (error, stack) {
        if (ref.mounted && generation == _generation) {
          state = state.toSwrError(error, stack);
        }
      } finally {
        _lastSyncRevision = ServiceDataSyncBus.instance.revisionOf(
          _syncServiceId,
        );
        _lastResetGeneration = ServiceDataSyncBus.instance.resetGeneration;
        _notifyingSync = false;
        if (generation == _generation) _refresh = null;
      }
    }();
  }
}

/// Bridge shape validation only. Pagination, merging, account proof and
/// deciding whether the list is complete are all owned by Rust.
ThosPendingData validateThosPending(ThosPendingData value) {
  final generated = DateTime.tryParse(value.generatedAt);
  bool safe(String s) => !s.contains(RegExp(r'[\u0000-\u001F\u007F]'));
  if (!{'live', 'cache'}.contains(value.source) ||
      value.status != (value.complete ? 'ready' : 'partial') ||
      value.complete != (value.error == null) ||
      (!value.complete &&
          (value.error!.trim().isEmpty || !safe(value.error!))) ||
      generated == null ||
      !RegExp(r'(Z|[+-]\d{2}:\d{2})$').hasMatch(value.generatedAt) ||
      value.reportedTodoCount < 0 ||
      value.items.map((task) => task.id).toSet().length != value.items.length ||
      value.items.any(
        (task) =>
            task.id.trim().isEmpty ||
            task.title.trim().isEmpty ||
            !{'待我处理', '退回修改'}.contains(task.status) ||
            ![task.id, task.title, task.node, task.date].every(safe) ||
            (task.progress != null &&
                (task.progress! < 0 || task.progress! > 100)),
      )) {
    throw StateError('网上服务大厅待办数据格式未确认，请稍后重试');
  }
  return value;
}

String thosErrorMessage(Object error) {
  final failure = switch (error) {
    ThuKitFailure() => error,
    ThuKitException() => ThuKitFailure.fromSdk(error),
    _ => null,
  };
  if (failure != null) {
    return thuKitErrorMessage(failure);
  }
  final message = error.toString();
  // Only Rust's fixed public errors may be shown, never arbitrary bridge text.
  const messages = [
    '网上服务大厅会话已失效，请重新建立登录会话',
    '网上服务大厅网络连接失败，请稍后重试',
    '网上服务大厅请求失败，请稍后重试',
    '网上服务大厅返回了未允许的地址，已停止读取',
    '网上服务大厅待办数据格式未确认，请稍后重试',
    '网上服务大厅未能完成待办查询，请稍后重试',
    '网上服务大厅会话续接未确认，请重新建立登录会话',
    '网上服务大厅账号会话未确认，请重新登录',
    '网上服务大厅所需的门户会话未建立，请重试',
    '请先完成统一认证后读取网上服务大厅待办',
    '当前版本不支持网上服务大厅待办',
    '网上服务大厅服务目录数据格式未确认，请稍后重试',
    '请先完成统一认证后读取网上服务大厅服务目录',
    '当前版本不支持网上服务大厅服务目录',
    '网上服务大厅事项类别未确认，已停止读取',
    '请先完成统一认证后读取网上服务大厅事项',
    '网上服务大厅事项数据格式未确认，请稍后重试',
    '当前版本不支持网上服务大厅事项',
    '网上服务大厅阶段步骤账号会话未确认',
    '网上服务大厅阶段步骤数据格式未确认，请稍后重试',
    '请先刷新完整的阶段性事项列表，再读取步骤',
    '当前版本不支持网上服务大厅阶段步骤',
  ];
  for (final known in messages) {
    if (message.contains(known)) return known;
  }
  return '网上服务大厅待办读取失败，请稍后重试';
}


final thosCollectedServicesProvider =
    AsyncNotifierProvider.autoDispose<
      ThosCollectedServicesController,
      List<ThosServiceData>
    >(ThosCollectedServicesController.new, retry: (_, _) => null);

class ThosCollectedServicesController
    extends AsyncNotifier<List<ThosServiceData>> {
  static const _syncServiceId = 'thos';

  int _generation = 0;
  int _lastSyncRevision = 0;
  int _lastResetGeneration = 0;
  bool _notifyingSync = false;

  @override
  Future<List<ThosServiceData>> build() async {
    final generation = ++_generation;
    final bus = ServiceDataSyncBus.instance;
    _lastSyncRevision = bus.revisionOf(_syncServiceId);
    _lastResetGeneration = bus.resetGeneration;
    void handleSync() {
      if (!ref.mounted || generation != _generation || _notifyingSync) return;
      final nextResetGen = bus.resetGeneration;
      final nextRevision = bus.revisionOf(_syncServiceId);
      if (nextResetGen == _lastResetGeneration &&
          nextRevision == _lastSyncRevision) {
        return;
      }
      _lastResetGeneration = nextResetGen;
      _lastSyncRevision = nextRevision;
      ref.invalidateSelf();
    }

    bus.addListener(handleSync);
    ref.onDispose(() {
      _generation++;
      bus.removeListener(handleSync);
    });

    final actions = await ref.watch(thuKitServiceHallActionsProvider.future);
    if (!ref.mounted || generation != _generation) {
      throw StateError('服务收藏会话已改变');
    }
    final items = await actions.collectedServices();
    if (!ref.mounted || generation != _generation) {
      throw StateError('服务收藏会话已改变');
    }
    return _mapCollected(items);
  }

  List<ThosServiceData> _mapCollected(List<sdk.ServiceHallService> items) =>
      items
          .map(
            (s) => ThosServiceData(
              id: s.id ?? '',
              name: s.name,
              department: s.department,
              kind: s.kind,
              inOpenPeriod: s.inOpenPeriod,
            ),
          )
          .where((s) => s.id.isNotEmpty)
          .toList(growable: false);

  Future<void> setCollected(String serviceId, bool collected) async {
    final generation = _generation;
    final actions = await ref.read(thuKitServiceHallActionsProvider.future);
    await actions.setServiceCollected(
      serviceId: serviceId,
      collected: collected,
    );
    final items = await actions.collectedServices();
    if (!ref.mounted || generation != _generation) return;
    state = AsyncData(_mapCollected(items));
    final bus = ServiceDataSyncBus.instance;
    _notifyingSync = true;
    try {
      bus.notifyUpdated(_syncServiceId);
      _lastSyncRevision = bus.revisionOf(_syncServiceId);
      _lastResetGeneration = bus.resetGeneration;
    } finally {
      _notifyingSync = false;
    }
  }
}

final thosFilterMetadataProvider =
    FutureProvider.autoDispose<sdk.ServiceHallFilterMetadata?>((ref) async {
      final bus = ServiceDataSyncBus.instance;
      var lastResetGen = bus.resetGeneration;
      void handleSync() {
        if (bus.resetGeneration == lastResetGen) return;
        lastResetGen = bus.resetGeneration;
        ref.invalidateSelf();
      }

      bus.addListener(handleSync);
      ref.onDispose(() => bus.removeListener(handleSync));

      final actions = await ref.watch(thuKitServiceHallActionsProvider.future);
      return actions.filterMetadata();
    }, retry: (_, _) => null);
