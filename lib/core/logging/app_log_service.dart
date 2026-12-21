import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';

import '../../data/app_storage_layout.dart';
import 'app_log_entry.dart';
import 'app_log_file_sink.dart';
import 'app_log_redactor.dart';
import 'app_log_ring_buffer.dart';
import 'rust_log_bridge.dart';

typedef AppLogConsolePrinter = void Function(String line);

/// Unified zero-duplication logging service for THUdo (Flutter + Rust).
///
/// Owns:
/// - In-memory [AppLogRingBuffer] for the in-app Log Viewer UI.
/// - Rotating [AppLogFileSink] in `AppStorageLayout.logsDir`.
/// - Single-path console printing (once per entry in debug mode; suppresses
///   `trace`/`debug` in release mode).
/// - Global `FlutterError.onError` and `PlatformDispatcher.instance.onError`
///   hooks with deduplication so uncaught errors are never logged twice.
class AppLogService {
  AppLogService._({
    AppLogRingBuffer? buffer,
    RustLogBridge? rustBridge,
    AppLogConsolePrinter? consolePrinter,
    DateTime Function()? clock,
    bool? isDebugModeOverride,
  }) : _buffer = buffer ?? AppLogRingBuffer(),
       _rustBridge = rustBridge ?? RustLogBridge.instance,
       _consolePrinter = consolePrinter ?? _defaultConsolePrinter,
       _clock = clock ?? DateTime.now,
       _isDebugMode = isDebugModeOverride ?? kDebugMode {
    _rustBridge.setEventSink(ingestRustRecord);
  }

  @visibleForTesting
  factory AppLogService.forTest({
    AppLogRingBuffer? buffer,
    RustLogBridge? rustBridge,
    AppLogConsolePrinter? consolePrinter,
    DateTime Function()? clock,
    bool isDebugMode = true,
  }) => AppLogService._(
    buffer: buffer,
    // ignore: invalid_use_of_visible_for_testing_member
    rustBridge: rustBridge ?? RustLogBridge.forTest(clock: clock),
    consolePrinter: consolePrinter,
    clock: clock,
    isDebugModeOverride: isDebugMode,
  );

  static final AppLogService instance = AppLogService._();

  final AppLogRingBuffer _buffer;
  final RustLogBridge _rustBridge;
  final AppLogConsolePrinter _consolePrinter;
  final DateTime Function() _clock;
  final bool _isDebugMode;

  AppLogFileSink? _fileSink;
  int _nextId = 1;
  bool _initialized = false;
  bool _errorHooksInstalled = false;
  FlutterExceptionHandler? _previousFlutterErrorHandler;
  bool Function(Object error, StackTrace stack)? _previousPlatformErrorHandler;
  Object? _lastHookedError;
  DateTime? _lastHookedErrorAt;

  AppLogRingBuffer get buffer => _buffer;
  RustLogBridge get rustBridge => _rustBridge;
  bool get isInitialized => _initialized;
  String? get currentLogFilePath => _fileSink?.currentLogFilePath;
  AppLogFileSink? get fileSink => _fileSink;

  static void _defaultConsolePrinter(String line) {
    debugPrint(line);
  }

  /// Initializes the file sink and installs global Flutter/platform error hooks.
  /// Safe to call multiple times (idempotent).
  Future<void> init({
    AppStorageLayout? layout,
    Future<Directory> Function()? supportDirectoryProvider,
    bool installErrorHooks = true,
    int maxFileBytes = AppLogFileSink.defaultMaxFileBytes,
    int maxRotatedFiles = AppLogFileSink.defaultMaxRotatedFiles,
    String? devSymlinkPath,
    bool? enableDevSymlink,
  }) async {
    if (_initialized) {
      if (_fileSink == null && !kIsWeb) {
        final resolvedLayout =
            layout ??
            await AppStorageLayout.resolveDefault(
              supportDirectoryProvider: supportDirectoryProvider,
            );
        if (resolvedLayout != null) {
          await ensureFileSinkAttached(
            resolvedLayout,
            maxFileBytes: maxFileBytes,
            maxRotatedFiles: maxRotatedFiles,
            devSymlinkPath: devSymlinkPath,
            enableDevSymlink: enableDevSymlink,
          );
        }
      } else if (_fileSink?.isSuspended == true) {
        await _fileSink!.resume();
      }
      return;
    }

    if (!kIsWeb) {
      final resolvedLayout =
          layout ??
          await AppStorageLayout.resolveDefault(
            supportDirectoryProvider: supportDirectoryProvider,
          );
      if (resolvedLayout != null) {
        await ensureFileSinkAttached(
          resolvedLayout,
          maxFileBytes: maxFileBytes,
          maxRotatedFiles: maxRotatedFiles,
          devSymlinkPath: devSymlinkPath,
          enableDevSymlink: enableDevSymlink,
        );
      }
    }

    if (installErrorHooks && !_errorHooksInstalled) {
      _installGlobalErrorHooks();
    }

    _initialized = true;
  }

  /// Idempotently attaches or resumes the rotating file sink at [layout].
  ///
  /// When cold-start [init] failed before `path_provider` became available,
  /// calling this method attaches a new [AppLogFileSink] and backfills all
  /// already-redacted startup entries currently in [_buffer] so early logs are
  /// not lost on disk (especially in macOS Release builds launched from
  /// Finder/Dock). If the sink already exists but was suspended (e.g. after a
  /// reset), resumes it.
  Future<void> ensureFileSinkAttached(
    AppStorageLayout layout, {
    int maxFileBytes = AppLogFileSink.defaultMaxFileBytes,
    int maxRotatedFiles = AppLogFileSink.defaultMaxRotatedFiles,
    String? devSymlinkPath,
    bool? enableDevSymlink,
  }) async {
    if (kIsWeb) return;
    final existing = _fileSink;
    if (existing != null) {
      if (existing.isSuspended) {
        try {
          await existing.resume();
        } on Object {
          // Keep in-memory logging operational if disk resume fails.
        }
      }
      return;
    }

    final sink = AppLogFileSink(
      logsDir: layout.logsDir,
      maxFileBytes: maxFileBytes,
      maxRotatedFiles: maxRotatedFiles,
      devSymlinkPath: devSymlinkPath,
      enableDevSymlink: enableDevSymlink,
    );
    try {
      await sink.init();
      _fileSink = sink;
      final buffered = _buffer.entries;
      for (final entry in buffered) {
        await sink.writeLine(
          entry.stackTrace != null ? entry.formatFull() : entry.formatLine(),
        );
      }
      if (buffered.isNotEmpty) {
        await sink.flush();
      }
    } on Object {
      // Continue with in-memory + console logging if disk init fails.
      _fileSink = null;
    }
  }

  void _installGlobalErrorHooks() {
    _errorHooksInstalled = true;
    _previousFlutterErrorHandler = FlutterError.onError;
    FlutterError.onError = (FlutterErrorDetails details) {
      if (_shouldLogHookedError(details.exception)) {
        log(
          level: AppLogLevel.error,
          tag: 'flutter.error',
          message: details.exceptionAsString(),
          stackTrace: details.stack,
          fields: <String, Object?>{
            if (details.library != null) 'library': details.library,
            if (details.context != null)
              'context': details.context!.toDescription(),
          },
        );
      }
      // Forward to previous handler only if it is not FlutterError.presentError
      // in debug mode? We preserve custom/test handlers, while avoiding double
      // console printing from FlutterError.presentError when already logged.
      final previous = _previousFlutterErrorHandler;
      if (previous != null && previous != FlutterError.presentError) {
        previous(details);
      }
    };

    _previousPlatformErrorHandler = PlatformDispatcher.instance.onError;
    PlatformDispatcher.instance.onError = (Object error, StackTrace stack) {
      if (_shouldLogHookedError(error)) {
        log(
          level: AppLogLevel.error,
          tag: 'platform.error',
          message: error.toString(),
          stackTrace: stack,
        );
      }
      final previous = _previousPlatformErrorHandler;
      if (previous != null) {
        return previous(error, stack);
      }
      return false;
    };
  }

  bool _shouldLogHookedError(Object error) {
    final now = _clock();
    final sameError = identical(_lastHookedError, error);
    final recent =
        _lastHookedErrorAt != null &&
        now.difference(_lastHookedErrorAt!) < const Duration(milliseconds: 500);
    if (sameError && recent) {
      return false;
    }
    _lastHookedError = error;
    _lastHookedErrorAt = now;
    return true;
  }

  /// Records a single log entry through the unified pipeline:
  /// redact -> ring buffer -> rotating file sink -> single-path console output.
  AppLogEntry log({
    required AppLogLevel level,
    required String tag,
    required String message,
    AppLogSource source = AppLogSource.flutter,
    String? diagnosticId,
    Map<String, Object?>? fields,
    Object? error,
    StackTrace? stackTrace,
    DateTime? timestamp,
    int? rustSeq,
  }) {
    final combinedMessage = error == null
        ? message
        : '$message: $error';
    final redactedMessage = AppLogRedactor.redactText(combinedMessage);
    final redactedTag = AppLogRedactor.redactText(
      tag.trim().isEmpty ? 'app' : tag.trim(),
      maxLength: 64,
    );
    final redactedDiag = diagnosticId == null || diagnosticId.trim().isEmpty
        ? null
        : AppLogRedactor.redactText(diagnosticId.trim(), maxLength: 128);
    final redactedFields = AppLogRedactor.redactFields(fields);
    final redactedStack = AppLogRedactor.redactStackTrace(
      stackTrace?.toString(),
    );

    final entry = AppLogEntry(
      id: _nextId++,
      timestamp: (timestamp ?? _clock()).toUtc(),
      level: level,
      source: source,
      tag: redactedTag,
      message: redactedMessage,
      diagnosticId: redactedDiag,
      fields: redactedFields,
      stackTrace: redactedStack,
      rustSeq: rustSeq,
    );

    _buffer.add(entry);

    final line = entry.formatLine();
    final sink = _fileSink;
    if (sink != null && !sink.isSuspended) {
      unawaited(
        sink.writeLine(
          entry.stackTrace != null ? entry.formatFull() : line,
          flushImmediately: level == AppLogLevel.error,
        ),
      );
    }

    if (_shouldPrintToConsole(level)) {
      _consolePrinter(line);
    }

    return entry;
  }

  bool _shouldPrintToConsole(AppLogLevel level) {
    if (_isDebugMode) return true;
    return level.isAtLeastInfo;
  }

  /// Ingests an event coming from [RustLogBridge].
  AppLogEntry ingestRustRecord(RustLogBridgeEvent event) {
    return log(
      level: event.level,
      tag: event.tag,
      message: event.message,
      source: AppLogSource.rust,
      diagnosticId: event.diagnosticId,
      fields: event.fields,
      timestamp: event.timestamp,
      rustSeq: event.seq,
    );
  }

  /// Filters buffered entries by optional source, minimum level, tag, and
  /// case-insensitive keyword (matching message, tag, diagnosticId, or fields).
  List<AppLogEntry> filterEntries({
    AppLogSource? source,
    AppLogLevel? minLevel,
    String? tag,
    String? keyword,
  }) {
    final normalizedTag = tag?.trim();
    final normalizedKeyword = keyword?.trim().toLowerCase();
    final hasKeyword =
        normalizedKeyword != null && normalizedKeyword.isNotEmpty;
    final hasTag = normalizedTag != null && normalizedTag.isNotEmpty;

    final all = _buffer.entries;
    if (source == null && minLevel == null && !hasTag && !hasKeyword) {
      return all;
    }

    return all
        .where((entry) {
          if (source != null && entry.source != source) return false;
          if (minLevel != null && entry.level.severity < minLevel.severity) {
            return false;
          }
          if (hasTag && entry.tag != normalizedTag) return false;
          if (hasKeyword) {
            final inMessage = entry.message.toLowerCase().contains(
              normalizedKeyword,
            );
            final inTag = entry.tag.toLowerCase().contains(normalizedKeyword);
            final inDiag =
                entry.diagnosticId?.toLowerCase().contains(normalizedKeyword) ??
                false;
            if (!inMessage && !inTag && !inDiag) {
              return false;
            }
          }
          return true;
        })
        .toList(growable: false);
  }

  /// Formats filtered entries into plain text suitable for clipboard or file
  /// export.
  String exportText({
    AppLogSource? source,
    AppLogLevel? minLevel,
    String? tag,
    String? keyword,
    bool includeStackTrace = true,
  }) {
    final entries = filterEntries(
      source: source,
      minLevel: minLevel,
      tag: tag,
      keyword: keyword,
    );
    if (entries.isEmpty) return '';
    return entries
        .map((e) => includeStackTrace ? e.formatFull() : e.formatLine())
        .join('\n');
  }

  /// Clears in-memory logs and (by default) persisted log files.
  Future<void> clear({bool clearFiles = true}) async {
    _buffer.clear();
    if (clearFiles) {
      await _fileSink?.clearFiles();
    }
  }

  /// Suspends and closes the active file handle so `app_data_reset.dart` can
  /// delete `supportDir` cleanly without file lock conflicts.
  Future<void> suspendAndResetFileSink() async {
    await _fileSink?.suspendAndReset();
  }

  /// Resumes the file sink after a reset if it was previously initialized.
  Future<void> resumeFileSink() async {
    await _fileSink?.resume();
  }

  /// Flushes any queued disk writes.
  Future<void> flush() async {
    await _fileSink?.flush();
  }

  /// Tears down state for isolated unit tests.
  @visibleForTesting
  Future<void> disposeForTest() async {
    await _fileSink?.suspendAndReset();
    _fileSink = null;
    _buffer.clear();
    _initialized = false;
    _nextId = 1;
    // ignore: invalid_use_of_visible_for_testing_member
    await _rustBridge.resetForTest();
  }
}
