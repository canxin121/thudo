import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'swr_async_value.dart';

import '../core/service_data_sync.dart';
import '../data/campus_runtime.dart';
import 'campus_auth_controller.dart';

final thosPendingProvider =
    AsyncNotifierProvider.autoDispose<ThosPendingController, ThosPending>(
      ThosPendingController.new,
      retry: (_, _) => null,
    );

final thosServicesProvider =
    AsyncNotifierProvider.autoDispose<ThosServicesController, ThosServices>(
      ThosServicesController.new,
      retry: (_, _) => null,
    );

final thosCompletedProvider =
    AsyncNotifierProvider.autoDispose<ThosTaskListController, ThosTaskList>(
      () => ThosTaskListController('completed'),
      retry: (_, _) => null,
    );
final thosDraftsProvider =
    AsyncNotifierProvider.autoDispose<ThosTaskListController, ThosTaskList>(
      () => ThosTaskListController('drafts'),
      retry: (_, _) => null,
    );
final thosUnreadProvider =
    AsyncNotifierProvider.autoDispose<ThosTaskListController, ThosTaskList>(
      () => ThosTaskListController('unread'),
      retry: (_, _) => null,
    );
final thosPhasesProvider =
    AsyncNotifierProvider.autoDispose<ThosTaskListController, ThosTaskList>(
      () => ThosTaskListController('phases'),
      retry: (_, _) => null,
    );

class ThosTaskListController extends AsyncNotifier<ThosTaskList> {
  ThosTaskListController(this.kind);

  final String kind;
  Future<void>? _refresh;
  int _generation = 0;

  @override
  Future<ThosTaskList> build() async {
    final generation = ++_generation;
    _refresh = null;
    ref.onDispose(() => _generation++);
    final gateway = await ref.watch(campusRuntimeProvider.future);
    if (!ref.mounted || generation != _generation) {
      throw StateError('服务大厅事项会话已改变');
    }
    final result = await _load(gateway, false);
    if (!ref.mounted || generation != _generation) {
      throw StateError('服务大厅事项会话已改变');
    }
    return result;
  }

  Future<ThosTaskList> _load(CampusRuntimeGateway gateway, bool force) async {
    if (gateway is! ThosRuntimeGateway) {
      throw StateError('当前版本不支持网上服务大厅事项');
    }
    return validateThosTaskList(
      await (gateway as ThosRuntimeGateway).loadThosTaskList(
        kind: kind,
        forceRefresh: force,
      ),
      expectedKind: kind,
    );
  }

  Future<void> refresh() {
    if (_refresh != null) return _refresh!;
    if (state.isLoading) return Future<void>.value();
    final generation = _generation;
    state = state.toSwrLoading();
    return _refresh = () async {
      try {
        final gateway = await ref.read(campusRuntimeProvider.future);
        if (!ref.mounted || generation != _generation) return;
        final result = await _load(gateway, true);
        if (ref.mounted && generation == _generation) state = AsyncData(result);
      } on Object catch (error, stack) {
        if (ref.mounted && generation == _generation) {
          state = AsyncError(error, stack);
        }
      } finally {
        if (generation == _generation) _refresh = null;
      }
    }();
  }
}

ThosTaskList validateThosTaskList(
  ThosTaskList value, {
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

ThosPhaseSteps validateThosPhaseSteps(
  ThosPhaseSteps value, {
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

class ThosServicesController extends AsyncNotifier<ThosServices> {
  Future<void>? _refresh;
  int _generation = 0;

  @override
  Future<ThosServices> build() async {
    final generation = ++_generation;
    _refresh = null;
    ref.onDispose(() => _generation++);
    final gateway = await ref.watch(campusRuntimeProvider.future);
    if (!ref.mounted || generation != _generation) {
      throw StateError('服务目录会话已改变');
    }
    final result = await _load(gateway, false);
    if (!ref.mounted || generation != _generation) {
      throw StateError('服务目录会话已改变');
    }
    return result;
  }

  Future<ThosServices> _load(CampusRuntimeGateway gateway, bool force) async {
    if (gateway is! ThosRuntimeGateway) {
      throw StateError('当前版本不支持网上服务大厅服务目录');
    }
    return validateThosServices(
      await (gateway as ThosRuntimeGateway).loadThosServices(
        forceRefresh: force,
      ),
    );
  }

  Future<void> refresh() {
    if (_refresh != null) return _refresh!;
    if (state.isLoading) return Future<void>.value();
    final generation = _generation;
    state = state.toSwrLoading();
    return _refresh = () async {
      try {
        final gateway = await ref.read(campusRuntimeProvider.future);
        if (!ref.mounted || generation != _generation) return;
        final result = await _load(gateway, true);
        if (ref.mounted && generation == _generation) state = AsyncData(result);
      } on Object catch (error, stack) {
        if (ref.mounted && generation == _generation) {
          state = AsyncError(error, stack);
        }
      } finally {
        if (generation == _generation) _refresh = null;
      }
    }();
  }
}

ThosServices validateThosServices(ThosServices value) {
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

class ThosPendingController extends AsyncNotifier<ThosPending> {
  static const _syncServiceId = 'thos';

  Future<void>? _refresh;
  int _generation = 0;
  int _lastSyncRevision = 0;
  bool _notifyingSync = false;

  @override
  Future<ThosPending> build() async {
    final generation = ++_generation;
    _refresh = null;
    _lastSyncRevision = ServiceDataSyncBus.instance.revisionOf(_syncServiceId);
    void handleSync() {
      if (!ref.mounted || generation != _generation || _notifyingSync) return;
      final nextRevision = ServiceDataSyncBus.instance.revisionOf(
        _syncServiceId,
      );
      if (nextRevision == _lastSyncRevision) return;
      _lastSyncRevision = nextRevision;
      ref.invalidateSelf();
    }

    ServiceDataSyncBus.instance.addListener(handleSync);
    ref.onDispose(() {
      _generation++;
      ServiceDataSyncBus.instance.removeListener(handleSync);
    });
    final gateway = await ref.watch(campusRuntimeProvider.future);
    if (!ref.mounted || generation != _generation) {
      throw StateError('待办会话已改变');
    }
    _notifyingSync = true;
    final ThosPending result;
    try {
      result = await _load(gateway, false);
    } finally {
      _lastSyncRevision = ServiceDataSyncBus.instance.revisionOf(
        _syncServiceId,
      );
      _notifyingSync = false;
    }
    if (!ref.mounted || generation != _generation) {
      throw StateError('待办会话已改变');
    }
    return result;
  }

  Future<ThosPending> _load(CampusRuntimeGateway gateway, bool force) async {
    if (gateway is! ThosRuntimeGateway) {
      throw StateError('当前版本不支持网上服务大厅待办');
    }
    return validateThosPending(
      await (gateway as ThosRuntimeGateway).loadThosPending(
        forceRefresh: force,
      ),
    );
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
        final gateway = await ref.read(campusRuntimeProvider.future);
        if (!ref.mounted || generation != _generation) return;
        final result = await _load(gateway, true);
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
          state = AsyncError(error, stack);
        }
      } finally {
        _lastSyncRevision = ServiceDataSyncBus.instance.revisionOf(
          _syncServiceId,
        );
        _notifyingSync = false;
        if (generation == _generation) _refresh = null;
      }
    }();
  }
}

/// Bridge shape validation only. Pagination, merging, account proof and
/// deciding whether the list is complete are all owned by Rust.
ThosPending validateThosPending(ThosPending value) {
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
