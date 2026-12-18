import 'dart:convert';

import 'package:flutter/foundation.dart';

/// Canonical severity levels shared across Flutter and Rust logs.
enum AppLogLevel {
  trace(0, 'TRACE', 'TRACE'),
  debug(1, 'DEBUG', 'DEBUG'),
  info(2, 'INFO', 'INFO '),
  warn(3, 'WARN', 'WARN '),
  error(4, 'ERROR', 'ERROR');

  const AppLogLevel(this.severity, this.label, this.paddedLabel);

  final int severity;
  final String label;
  final String paddedLabel;

  bool get isAtLeastInfo => severity >= AppLogLevel.info.severity;

  static AppLogLevel parse(String? raw, {AppLogLevel fallback = AppLogLevel.info}) {
    final normalized = raw?.trim().toLowerCase();
    return switch (normalized) {
      'trace' || 'verbose' => AppLogLevel.trace,
      'debug' => AppLogLevel.debug,
      'info' => AppLogLevel.info,
      'warn' || 'warning' => AppLogLevel.warn,
      'error' || 'err' || 'fatal' => AppLogLevel.error,
      _ => fallback,
    };
  }
}

/// Origin runtime of a unified log entry.
enum AppLogSource {
  flutter('flutter', 'flutter'),
  rust('rust', 'rust   ');

  const AppLogSource(this.label, this.paddedLabel);

  final String label;
  final String paddedLabel;

  static AppLogSource parse(
    String? raw, {
    AppLogSource fallback = AppLogSource.flutter,
  }) {
    final normalized = raw?.trim().toLowerCase();
    return switch (normalized) {
      'rust' || 'thukit' => AppLogSource.rust,
      'flutter' || 'dart' => AppLogSource.flutter,
      _ => fallback,
    };
  }
}

/// Immutable, already-redacted log record stored in the ring buffer and
/// persisted to disk.
@immutable
class AppLogEntry {
  AppLogEntry({
    required this.id,
    required DateTime timestamp,
    required this.level,
    required this.source,
    required this.tag,
    required this.message,
    this.diagnosticId,
    Map<String, Object?> fields = const <String, Object?>{},
    this.stackTrace,
    this.rustSeq,
  }) : timestamp = timestamp.toUtc(),
       fields = Map<String, Object?>.unmodifiable(fields);

  final int id;
  final DateTime timestamp;
  final AppLogLevel level;
  final AppLogSource source;
  final String tag;
  final String message;
  final String? diagnosticId;
  final Map<String, Object?> fields;
  final String? stackTrace;
  final int? rustSeq;

  /// Canonical UTC ISO-8601 timestamp with millisecond precision:
  /// `YYYY-MM-DDTHH:MM:SS.mmmZ`.
  String get formattedTimestamp => formatUtcTimestamp(timestamp);

  /// Formats a single-line canonical log string:
  /// `YYYY-MM-DDTHH:MM:SS.mmmZ [INFO ] [rust   ] [tag] message diag=...`
  String formatLine() {
    final buf = StringBuffer()
      ..write(formattedTimestamp)
      ..write(' [')
      ..write(level.paddedLabel)
      ..write('] [')
      ..write(source.paddedLabel)
      ..write('] [')
      ..write(_sanitizeSingleLine(tag.isEmpty ? 'app' : tag))
      ..write('] ')
      ..write(_sanitizeSingleLine(message));

    final diag = diagnosticId?.trim();
    if (diag != null && diag.isNotEmpty) {
      buf
        ..write(' diag=')
        ..write(_sanitizeSingleLine(diag));
    }

    if (fields.isNotEmpty) {
      for (final entry in fields.entries) {
        final key = _sanitizeSingleLine(entry.key);
        if (key.isEmpty) continue;
        final val = _formatFieldValue(entry.value);
        buf
          ..write(' ')
          ..write(key)
          ..write('=')
          ..write(val);
      }
    }

    return buf.toString();
  }

  /// Formats the canonical line plus indented stack trace lines when present.
  String formatFull() {
    final line = formatLine();
    final st = stackTrace?.trim();
    if (st == null || st.isEmpty) {
      return line;
    }
    final indented = st
        .split('\n')
        .map((l) => '  $l')
        .join('\n');
    return '$line\n$indented';
  }

  /// Converts this entry into a JSON-encodable map for JSONL export/interchange.
  Map<String, Object?> toJson() => <String, Object?>{
    'id': id,
    'timestamp': formattedTimestamp,
    'level': level.label.toLowerCase(),
    'source': source.label,
    'tag': tag,
    'message': message,
    if (diagnosticId != null && diagnosticId!.isNotEmpty)
      'diagnostic_id': diagnosticId,
    if (fields.isNotEmpty) 'fields': fields,
    if (stackTrace != null && stackTrace!.isNotEmpty) 'stack_trace': stackTrace,
    if (rustSeq != null) 'rust_seq': rustSeq,
  };

  /// Serializes this entry as a single JSONL line (without trailing newline).
  String toJsonLine() => jsonEncode(toJson());

  /// Attempts to parse a JSON object (e.g. from JSONL) back into an
  /// [AppLogEntry].
  static AppLogEntry? tryFromJson(Map<String, Object?> json) {
    final message = json['message']?.toString();
    if (message == null) return null;
    final rawTs = json['timestamp']?.toString();
    final ts = rawTs != null ? DateTime.tryParse(rawTs) : null;
    final rawFields = json['fields'];
    final fields = rawFields is Map
        ? rawFields.map((k, v) => MapEntry(k.toString(), v))
        : const <String, Object?>{};
    return AppLogEntry(
      id: (json['id'] as num?)?.toInt() ?? 0,
      timestamp: (ts ?? DateTime.now()).toUtc(),
      level: AppLogLevel.parse(json['level']?.toString()),
      source: AppLogSource.parse(json['source']?.toString()),
      tag: json['tag']?.toString() ?? 'app',
      message: message,
      diagnosticId: json['diagnostic_id']?.toString(),
      fields: fields,
      stackTrace: json['stack_trace']?.toString(),
      rustSeq: (json['rust_seq'] as num?)?.toInt(),
    );
  }

  static String formatUtcTimestamp(DateTime dt) {
    final utc = dt.toUtc();
    final y = utc.year.toString().padLeft(4, '0');
    final m = utc.month.toString().padLeft(2, '0');
    final d = utc.day.toString().padLeft(2, '0');
    final h = utc.hour.toString().padLeft(2, '0');
    final min = utc.minute.toString().padLeft(2, '0');
    final s = utc.second.toString().padLeft(2, '0');
    final ms = utc.millisecond.toString().padLeft(3, '0');
    return '$y-$m-${d}T$h:$min:$s.${ms}Z';
  }

  static String _sanitizeSingleLine(String value) =>
      value.replaceAll('\r\n', ' ').replaceAll('\n', ' ').replaceAll('\r', ' ');

  static String _formatFieldValue(Object? value) {
    if (value == null) return 'null';
    if (value is num || value is bool) return value.toString();
    final raw = _sanitizeSingleLine(value.toString());
    if (raw.contains(' ') || raw.contains('=')) {
      return jsonEncode(raw);
    }
    return raw;
  }
}
