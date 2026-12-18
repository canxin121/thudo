import 'dart:async';

import 'package:flutter/foundation.dart';

import 'app_log_entry.dart';

/// Normalized log event emitted by the Rust runtime bridge.
@immutable
class RustLogBridgeEvent {
  const RustLogBridgeEvent({
    this.seq,
    required this.timestamp,
    required this.level,
    required this.tag,
    required this.message,
    this.diagnosticId,
    this.fields = const <String, Object?>{},
  });

  /// Monotonic sequence number assigned by Rust's logging ring/stream.
  /// When present, events with `seq <= _lastRustSeq` are strictly dropped.
  final int? seq;
  final DateTime timestamp;
  final AppLogLevel level;
  final String tag;
  final String message;
  final String? diagnosticId;
  final Map<String, Object?> fields;
}

/// Clean adapter interface so Wave 2 can wire `ThuKitLogging.initStream()`
/// into [RustLogBridge] in a few lines without coupling core logging to FRB.
abstract interface class RustLogStreamAdapter {
  Stream<RustLogBridgeEvent> openLogStream();
}

/// Process-once singleton bridge ingesting Rust log events into Flutter's
/// unified logging pipeline with zero-duplication guarantees.
///
/// Deduplication layers:
/// 1. Strict monotonic `rustSeq`: any event with `seq <= lastRustSeq` is
///    dropped (survives hot restart / stream reconnect).
/// 2. 500 ms fallback content-hash guard: drops identical `(level, tag,
///    message, diagnosticId)` tuples arriving within 500 ms when `seq` is null
///    or repeated across transports.
class RustLogBridge {
  RustLogBridge._({
    DateTime Function()? clock,
    Duration fallbackDedupeWindow = defaultFallbackDedupeWindow,
  }) : _clock = clock ?? DateTime.now,
       _dedupeWindow = fallbackDedupeWindow;

  @visibleForTesting
  factory RustLogBridge.forTest({
    DateTime Function()? clock,
    Duration fallbackDedupeWindow = defaultFallbackDedupeWindow,
  }) => RustLogBridge._(
    clock: clock,
    fallbackDedupeWindow: fallbackDedupeWindow,
  );

  static const Duration defaultFallbackDedupeWindow = Duration(
    milliseconds: 500,
  );
  static const int _maxRecentHashes = 256;

  static final RustLogBridge instance = RustLogBridge._();

  final DateTime Function() _clock;
  final Duration _dedupeWindow;

  StreamSubscription<RustLogBridgeEvent>? _subscription;
  void Function(RustLogBridgeEvent event)? _sink;

  int _lastRustSeq = 0;
  final Map<String, DateTime> _recentContentTimestamps = <String, DateTime>{};

  bool get isAttached => _subscription != null;
  int get lastRustSeq => _lastRustSeq;

  /// Configures the downstream consumer (wired by `AppLogService`).
  void setEventSink(void Function(RustLogBridgeEvent event)? sink) {
    _sink = sink;
  }

  /// Attaches a Rust log [stream] to this bridge.
  ///
  /// By default (`replace: false`), behaves as a process-once attach: if a
  /// stream is already attached, subsequent calls are ignored to prevent
  /// duplicate subscriptions across rebuilds or hot restarts.
  void attachStream(
    Stream<RustLogBridgeEvent> stream, {
    bool replace = false,
  }) {
    if (_subscription != null) {
      if (!replace) return;
      unawaited(_subscription!.cancel());
      _subscription = null;
    }
    _subscription = stream.listen(
      ingest,
      onError: (Object _) {
        // Never allow Rust log stream errors to crash the UI isolate.
      },
      onDone: () {
        _subscription = null;
      },
      cancelOnError: false,
    );
  }

  /// Convenience helper to attach via a [RustLogStreamAdapter].
  void attachAdapter(
    RustLogStreamAdapter adapter, {
    bool replace = false,
  }) {
    if (_subscription != null && !replace) return;
    attachStream(adapter.openLogStream(), replace: replace);
  }

  /// Directly ingests a single [RustLogBridgeEvent], returning `true` if
  /// accepted or `false` if dropped as a duplicate.
  bool ingest(RustLogBridgeEvent event) {
    final seq = event.seq;
    if (seq != null) {
      if (seq <= _lastRustSeq) {
        return false;
      }
      _lastRustSeq = seq;
    } else {
      if (_isDuplicateByContentHash(event)) {
        return false;
      }
    }
    _sink?.call(event);
    return true;
  }

  bool _isDuplicateByContentHash(RustLogBridgeEvent event) {
    final now = _clock();
    _pruneExpiredHashes(now);
    final key =
        '${event.level.name}|${event.tag}|${event.message}|${event.diagnosticId ?? ''}';
    final previous = _recentContentTimestamps[key];
    if (previous != null && now.difference(previous) <= _dedupeWindow) {
      return true;
    }
    _recentContentTimestamps[key] = now;
    if (_recentContentTimestamps.length > _maxRecentHashes) {
      _recentContentTimestamps.remove(_recentContentTimestamps.keys.first);
    }
    return false;
  }

  void _pruneExpiredHashes(DateTime now) {
    if (_recentContentTimestamps.isEmpty) return;
    _recentContentTimestamps.removeWhere(
      (_, ts) => now.difference(ts) > _dedupeWindow,
    );
  }

  /// Cancels any active stream subscription while preserving `_lastRustSeq` so
  /// a reconnected stream cannot replay already-ingested sequence numbers.
  Future<void> detach() async {
    final sub = _subscription;
    _subscription = null;
    await sub?.cancel();
  }

  /// Resets all state (for unit tests only).
  @visibleForTesting
  Future<void> resetForTest() async {
    await detach();
    _lastRustSeq = 0;
    _recentContentTimestamps.clear();
    _sink = null;
  }
}
