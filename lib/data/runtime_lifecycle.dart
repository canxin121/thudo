import 'dart:async';

import 'package:thyou/src/rust/api/runtime.dart' show CampusRuntimeStatusDto;

/// Non-secret backend status only. Authentication, retries and credential I/O
/// remain in Rust; Flutter publishes its outcome and manages presentation.
abstract interface class CampusRuntimeStatusSource {
  Stream<CampusRuntimeStatusDto> get statusChanges;
  void disposeLifecycle();
}

/// Serializes each bridge operation with its status snapshot. A logout/new
/// login invalidates queued and late results immediately, before the Rust
/// mutex becomes available. No operation is retried here.
class RuntimeOperationLifecycle {
  RuntimeOperationLifecycle({required this.readStatus});

  final Future<CampusRuntimeStatusDto> Function() readStatus;
  final _changes = StreamController<CampusRuntimeStatusDto>.broadcast(
    sync: true,
  );
  Future<void> _tail = Future<void>.value();
  int _generation = 0;
  bool _closed = false;

  Stream<CampusRuntimeStatusDto> get changes => _changes.stream;

  Future<T> run<T>(
    Future<T> Function() operation, {
    bool sessionBoundary = false,
    bool accountBound = false,
  }) {
    if (sessionBoundary) _generation++;
    final generation = _generation;
    final previous = _tail;
    final result = () async {
      await previous;
      void checkCurrent() {
        if (_closed || generation != _generation) {
          throw StateError('登录会话已改变，请重新打开页面');
        }
      }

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
      // A successful stale-cache return can still carry an auth transition.
      // Observe successes as well as errors; never infer login from strings.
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
      if (failure != null) Error.throwWithStackTrace(failure, failureStack!);
      if (accountBound && status?.state == 'signed_out') {
        throw StateError('登录会话已退出或被其他窗口替换，请重新登录');
      }
      return value as T;
    }();
    _tail = result.then<void>((_) {}, onError: (Object _, StackTrace _) {});
    return result;
  }

  void dispose() {
    if (_closed) return;
    _closed = true;
    _generation++;
    unawaited(_changes.close());
  }
}
