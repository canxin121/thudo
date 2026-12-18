import 'package:thukit/thukit.dart'
    show ThuKitLogLevel, ThuKitLogRecord, ThuKitLogging;

import 'app_log_entry.dart';
import 'rust_log_bridge.dart';

/// Adapts [ThuKitLogging.initStream] into [RustLogBridge] so Rust logs flow
/// directly into THUdo's single unified logging pipeline with zero duplication.
class ThuKitRustLogAdapter implements RustLogStreamAdapter {
  const ThuKitRustLogAdapter({this.level = ThuKitLogLevel.info});

  final ThuKitLogLevel level;

  @override
  Stream<RustLogBridgeEvent> openLogStream() {
    return ThuKitLogging.initStream(level: level).map(_convertRecord);
  }

  static RustLogBridgeEvent _convertRecord(ThuKitLogRecord record) {
    Map<String, Object?> fields = const <String, Object?>{};
    try {
      fields = record.fields ?? const <String, Object?>{};
    } on Object {
      // Ignore malformed JSON fields; keep the primary log message intact.
    }

    final diagnosticId =
        _extractDiagnosticId(fields) ??
        (fields['operation_id'] != null ? 'op:${fields['operation_id']}' : null);

    return RustLogBridgeEvent(
      seq: record.seq,
      timestamp: DateTime.fromMillisecondsSinceEpoch(
        record.timestampMs,
        isUtc: true,
      ),
      level: _convertLevel(record.level),
      tag: _normalizeTag(record.target),
      message: record.message,
      diagnosticId: diagnosticId,
      fields: fields,
    );
  }

  static AppLogLevel _convertLevel(ThuKitLogLevel level) => switch (level) {
    ThuKitLogLevel.trace => AppLogLevel.trace,
    ThuKitLogLevel.debug => AppLogLevel.debug,
    ThuKitLogLevel.info => AppLogLevel.info,
    ThuKitLogLevel.warn => AppLogLevel.warn,
    ThuKitLogLevel.error => AppLogLevel.error,
  };

  static String _normalizeTag(String target) {
    final trimmed = target.trim();
    if (trimmed.isEmpty) return 'rust';
    const prefixes = <String>[
      'thukit::',
      'thukit_engine::',
      'thukit_sdk::',
      'thukit_ffi::',
    ];
    for (final prefix in prefixes) {
      if (trimmed.startsWith(prefix)) {
        final rest = trimmed.substring(prefix.length);
        if (rest.isNotEmpty) return rest;
      }
    }
    return trimmed;
  }

  static String? _extractDiagnosticId(Map<String, Object?> fields) {
    final raw = fields['diagnostic_id'] ?? fields['diagnosticId'];
    if (raw == null) return null;
    final text = raw.toString().trim();
    return text.isEmpty ? null : text;
  }
}
