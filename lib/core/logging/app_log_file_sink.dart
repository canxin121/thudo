import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

/// Rotating, serialized async file sink writing canonical log lines to
/// `<logsDir>/thudo.current.log` with `.1.log`..`.3.log` rotations.
class AppLogFileSink {
  AppLogFileSink({
    required this.logsDir,
    this.maxFileBytes = defaultMaxFileBytes,
    this.maxRotatedFiles = defaultMaxRotatedFiles,
    String? devSymlinkPath,
    bool? enableDevSymlink,
  }) : assert(maxFileBytes > 0, 'maxFileBytes must be positive'),
       assert(maxRotatedFiles >= 1, 'maxRotatedFiles must be at least 1'),
       _devSymlinkPath = devSymlinkPath ?? defaultDevSymlinkPath,
       _enableDevSymlink = enableDevSymlink ?? _defaultShouldEnableDevSymlink();

  static const int defaultMaxFileBytes = 2 * 1024 * 1024; // 2 MB
  static const int defaultMaxRotatedFiles = 3;
  static const String currentFileName = 'thudo.current.log';
  static const String defaultDevSymlinkPath = '/tmp/thudo-dev.log';

  final Directory logsDir;
  final int maxFileBytes;
  final int maxRotatedFiles;
  final String _devSymlinkPath;
  final bool _enableDevSymlink;

  Future<void> _writeQueue = Future<void>.value();
  RandomAccessFile? _raf;
  int _currentBytes = 0;
  bool _suspended = false;
  bool _initialized = false;

  File get currentLogFile =>
      File('${logsDir.path}${Platform.pathSeparator}$currentFileName');

  String get currentLogFilePath => currentLogFile.path;

  File rotatedLogFile(int index) =>
      File('${logsDir.path}${Platform.pathSeparator}thudo.$index.log');

  bool get isSuspended => _suspended;

  static bool _defaultShouldEnableDevSymlink() {
    if (kIsWeb || !kDebugMode) return false;
    return Platform.isMacOS || Platform.isLinux;
  }

  /// Ensures [logsDir] exists, opens the current log file, and creates the
  /// best-effort `/tmp/thudo-dev.log` symlink in debug mode on macOS/Linux.
  Future<void> init() {
    return _enqueue(() async {
      _suspended = false;
      await _ensureOpen();
      _initialized = true;
    });
  }

  /// Enqueues [line] to be written to disk. When [flushImmediately] is true
  /// (e.g. for `error` entries), flushes OS buffers immediately after writing.
  Future<void> writeLine(String line, {bool flushImmediately = false}) {
    final payload = utf8.encode('$line\n');
    return _enqueue(() async {
      if (_suspended) return;
      try {
        await _ensureOpen();
        if (_currentBytes > 0 && _currentBytes + payload.length > maxFileBytes) {
          await _rotateLocked();
        }
        final raf = _raf;
        if (raf == null) return;
        await raf.writeFrom(payload);
        _currentBytes += payload.length;
        if (flushImmediately) {
          await raf.flush();
        }
      } on Object {
        // Logging must never crash the application.
        await _closeHandleQuietly();
      }
    });
  }

  /// Waits for all queued writes and flushes the active file handle.
  Future<void> flush() {
    return _enqueue(() async {
      try {
        await _raf?.flush();
      } on Object {
        // Ignore flush failures during shutdown/reset.
      }
    });
  }

  /// Suspends writes, drains the queue, and closes the underlying file handle
  /// so `app_data_reset.dart` can safely delete `supportDir` without open-file
  /// lock errors.
  Future<void> suspendAndReset() {
    _suspended = true;
    return _enqueue(() async {
      await _closeHandleQuietly();
      _currentBytes = 0;
      _initialized = false;
    });
  }

  /// Re-enables file writes after [suspendAndReset].
  Future<void> resume() {
    return _enqueue(() async {
      _suspended = false;
      if (!_initialized) {
        await _ensureOpen();
        _initialized = true;
      }
    });
  }

  /// Closes the active handle, deletes current + rotated log files, and
  /// reopens a fresh `thudo.current.log`.
  Future<void> clearFiles() {
    return _enqueue(() async {
      await _closeHandleQuietly();
      _currentBytes = 0;
      try {
        if (await currentLogFile.exists()) {
          await currentLogFile.delete();
        }
        for (var i = 1; i <= maxRotatedFiles; i++) {
          final rotated = rotatedLogFile(i);
          if (await rotated.exists()) {
            await rotated.delete();
          }
        }
      } on Object {
        // Best-effort cleanup.
      }
      if (!_suspended) {
        await _ensureOpen();
      }
    });
  }

  Future<void> _enqueue(Future<void> Function() task) {
    final next = _writeQueue.then((_) => task(), onError: (_) => task());
    _writeQueue = next.catchError((Object _) {});
    return next;
  }

  Future<void> _ensureOpen() async {
    if (_raf != null) return;
    if (!await logsDir.exists()) {
      await logsDir.create(recursive: true);
    }
    final file = currentLogFile;
    if (await file.exists()) {
      _currentBytes = await file.length();
    } else {
      _currentBytes = 0;
    }
    _raf = await file.open(mode: FileMode.append);
    await _ensureDevSymlink();
  }

  Future<void> _rotateLocked() async {
    await _closeHandleQuietly();
    try {
      final oldest = rotatedLogFile(maxRotatedFiles);
      if (await oldest.exists()) {
        await oldest.delete();
      }
      for (var i = maxRotatedFiles - 1; i >= 1; i--) {
        final src = rotatedLogFile(i);
        final dst = rotatedLogFile(i + 1);
        if (await src.exists()) {
          await src.rename(dst.path);
        }
      }
      if (await currentLogFile.exists()) {
        await currentLogFile.rename(rotatedLogFile(1).path);
      }
    } on Object {
      // Best-effort rotation; still reopen current file below.
    }
    _currentBytes = 0;
    _raf = await currentLogFile.open(mode: FileMode.append);
    await _ensureDevSymlink();
  }

  Future<void> _ensureDevSymlink() async {
    if (!_enableDevSymlink) return;
    try {
      final link = Link(_devSymlinkPath);
      final entityType = await FileSystemEntity.type(
        _devSymlinkPath,
        followLinks: false,
      );
      if (entityType == FileSystemEntityType.link) {
        final existingTarget = await link.target();
        if (existingTarget == currentLogFile.path) {
          return;
        }
        await link.update(currentLogFile.path);
        return;
      }
      if (entityType == FileSystemEntityType.notFound) {
        await link.create(currentLogFile.path);
      }
      // Never overwrite an existing regular file or directory at _devSymlinkPath.
    } on Object {
      // Best-effort developer convenience symlink.
    }
  }

  Future<void> _closeHandleQuietly() async {
    final raf = _raf;
    _raf = null;
    if (raf == null) return;
    try {
      await raf.flush();
    } on Object {
      // Ignore.
    }
    try {
      await raf.close();
    } on Object {
      // Ignore.
    }
  }
}
