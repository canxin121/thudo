import 'dart:async';

import 'package:shuimuli/src/rust/api/runtime.dart' show CampusRuntimeStatusDto;

/// Non-secret backend status only. Authentication, retries and credential I/O
/// remain in Rust; Flutter publishes its outcome and manages presentation.
abstract interface class CampusRuntimeStatusSource {
  Stream<CampusRuntimeStatusDto> get statusChanges;
  void disposeLifecycle();
}

enum RuntimeOperationPriority { interactive, foreground, prefetch }

enum RuntimeCancellationReason {
  hiddenPrefetch,
  noReaders,
  sessionChanged,
  runtimeClosed,
}

/// Cancellation means no backend operation was dispatched. Do not turn it
/// into a server error, or automatically replay a real failed request.
class RuntimeOperationCancelled extends StateError {
  RuntimeOperationCancelled(this.reason) : super('未派发的读取已取消');
  final RuntimeCancellationReason reason;
  bool get mayResumeWhenVisible =>
      reason == RuntimeCancellationReason.hiddenPrefetch ||
      reason == RuntimeCancellationReason.noReaders;
}

/// Page-owned interest in explicitly coalescible read-only operations.
/// Closing a page removes only its queued reads with no remaining consumers;
/// started operations, authentication and writes are never cancelled here.
class RuntimeReadScope {
  RuntimeReadScope({this.priority});
  static final _zoneKey = Object();
  static RuntimeReadScope? get current =>
      Zone.current[_zoneKey] as RuntimeReadScope?;
  final RuntimeOperationPriority? priority;
  bool _closed = false;
  final _listeners = <void Function()>{};
  bool get isClosed => _closed;

  Future<T> run<T>(Future<T> Function() work) {
    if (_closed) {
      return Future.error(
        RuntimeOperationCancelled(RuntimeCancellationReason.noReaders),
      );
    }
    return runZoned(() => Future<T>.sync(work), zoneValues: {_zoneKey: this});
  }

  void Function() _listen(void Function() listener) {
    _listeners.add(listener);
    return () => _listeners.remove(listener);
  }

  void dispose() {
    if (_closed) return;
    _closed = true;
    final listeners = _listeners.toList();
    _listeners.clear();
    for (final listener in listeners) {
      listener();
    }
  }
}

class _ScheduledOperation {
  _ScheduledOperation({
    required this.priority,
    required this.execute,
    required this.cancel,
  });
  RuntimeOperationPriority priority;
  final Future<void> Function() execute;
  final void Function(RuntimeCancellationReason) cancel;
  bool started = false;
  bool _hasUnscopedReader = false;
  final _owners = <RuntimeReadScope, void Function()>{};

  void attach(RuntimeReadScope? scope, void Function() orphaned) {
    if (scope == null) {
      _hasUnscopedReader = true;
      return;
    }
    if (_owners.containsKey(scope)) return;
    _owners[scope] = scope._listen(() {
      _owners.remove(scope)?.call();
      if (!started && !_hasUnscopedReader && _owners.isEmpty) orphaned();
    });
  }

  void detachOwners() {
    for (final detach in _owners.values) {
      detach();
    }
    _owners.clear();
  }
}

class _SharedOperation {
  _SharedOperation(this.future, this.job);
  final Future<dynamic> future;
  final _ScheduledOperation job;
}

/// Schedules high-level bridge operations, not HTTP. Rust still owns cache,
/// transport pacing and authentication. Read-only callers may explicitly
/// share an in-flight result; writes and authentication never get a key.
/// Foreground reads jump ahead of queued speculation. A session boundary
/// invalidates both queued and late results before the Rust mutex is released.
class RuntimeOperationLifecycle {
  RuntimeOperationLifecycle({required this.readStatus});

  final Future<CampusRuntimeStatusDto> Function() readStatus;
  final _changes = StreamController<CampusRuntimeStatusDto>.broadcast(
    sync: true,
  );
  final _queue = <_ScheduledOperation>[];
  final _shared = <String, _SharedOperation>{};
  bool _draining = false;
  int _generation = 0;
  bool _closed = false;

  Stream<CampusRuntimeStatusDto> get changes => _changes.stream;

  Future<T> run<T>(
    Future<T> Function() operation, {
    bool sessionBoundary = false,
    bool accountBound = false,
    String? coalesceKey,
    RuntimeOperationPriority priority = RuntimeOperationPriority.foreground,
  }) {
    if (_closed) return Future<T>.error(StateError('运行时已关闭'));
    if (sessionBoundary) {
      _generation++;
      _shared.clear();
      priority = RuntimeOperationPriority.interactive;
    }
    final generation = _generation;
    // A key explicitly opts into the read-only contract. Never inherit page
    // cancellation for a write, authentication action or session boundary.
    final scope = !sessionBoundary && coalesceKey != null
        ? RuntimeReadScope.current
        : null;
    if (scope?.isClosed == true) {
      return Future.error(
        RuntimeOperationCancelled(RuntimeCancellationReason.noReaders),
      );
    }
    if (scope?.priority case final override?
        when override.index < priority.index) {
      priority = override;
    }
    // Include result type and account semantics so differently validated
    // readers can never accidentally share a result under the same label.
    final key = sessionBoundary || coalesceKey == null
        ? null
        : '$generation:$T:$accountBound:$coalesceKey';
    final shared = key == null ? null : _shared[key];
    if (shared != null) {
      shared.job.attach(scope, () {
        if (_queue.remove(shared.job)) {
          shared.job.cancel(RuntimeCancellationReason.noReaders);
        }
      });
      if (priority.index < shared.job.priority.index) {
        shared.job.priority = priority;
      }
      return shared.future as Future<T>;
    }
    final completer = Completer<T>();
    void forget() {
      if (key != null && identical(_shared[key]?.future, completer.future)) {
        _shared.remove(key);
      }
    }

    late final _ScheduledOperation job;
    job = _ScheduledOperation(
      priority: priority,
      execute: () async {
        void checkCurrent() {
          if (_closed || generation != _generation) {
            throw StateError('登录会话已改变，请重新打开页面');
          }
        }

        try {
          checkCurrent();
          T? value;
          Object? failure;
          StackTrace? failureStack;
          try {
            value = await operation();
          } on Object catch (error, stack) {
            failure = error;
            failureStack = stack;
          }
          checkCurrent();
          // A stale-cache success can still carry a backend auth transition.
          CampusRuntimeStatusDto? status;
          try {
            status = await readStatus();
          } on Object {
            if (failure == null) {
              throw StateError('运行时状态未确认，请稍后重试');
            }
          }
          checkCurrent();
          if (status != null) _changes.add(status);
          checkCurrent();
          if (failure != null) {
            Error.throwWithStackTrace(failure, failureStack!);
          }
          if (accountBound && status?.state == 'signed_out') {
            throw StateError('登录会话已退出或被其他窗口替换，请重新登录');
          }
          completer.complete(value as T);
        } on Object catch (error, stack) {
          completer.completeError(error, stack);
        } finally {
          job.detachOwners();
          forget();
        }
      },
      cancel: (reason) {
        job.detachOwners();
        forget();
        if (!completer.isCompleted) {
          completer.completeError(RuntimeOperationCancelled(reason));
        }
      },
    );
    if (key != null) _shared[key] = _SharedOperation(completer.future, job);
    _queue.add(job);
    job.attach(scope, () {
      if (_queue.remove(job)) job.cancel(RuntimeCancellationReason.noReaders);
    });
    if (!_draining) {
      _draining = true;
      scheduleMicrotask(_drain);
    }
    return completer.future;
  }

  Future<void> _drain() async {
    while (_queue.isNotEmpty) {
      var next = 0;
      for (var index = 1; index < _queue.length; index++) {
        if (_queue[index].priority.index < _queue[next].priority.index) {
          next = index;
        }
      }
      final job = _queue.removeAt(next);
      job.started = true;
      await job.execute();
    }
    _draining = false;
  }

  /// Only undispatched speculation is cancelled. Never cancel/replay a Rust
  /// authentication exchange whose outcome may already be committed.
  void cancelQueuedPrefetch() {
    final cancelled = _queue
        .where((job) => job.priority == RuntimeOperationPriority.prefetch)
        .toList();
    _queue.removeWhere(
      (job) => job.priority == RuntimeOperationPriority.prefetch,
    );
    for (final job in cancelled) {
      job.cancel(RuntimeCancellationReason.hiddenPrefetch);
    }
  }

  void dispose() {
    if (_closed) return;
    _closed = true;
    _generation++;
    final pending = _queue.toList();
    _queue.clear();
    for (final job in pending) {
      job.cancel(RuntimeCancellationReason.runtimeClosed);
    }
    _shared.clear();
    // A synchronous status listener may dispose the runtime while add() is
    // firing. Invalidate immediately, but send the done event afterwards.
    scheduleMicrotask(() => unawaited(_changes.close()));
  }
}
