import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:thudo/core/app_version.dart';
import 'package:path_provider/path_provider.dart';

import '../../core/logging/app_log_entry.dart';

enum LogExportStatus {
  savedToFile,
  savedToTempAndCopied,
  copiedOnly,
  cancelled,
}

@immutable
class LogExportResult {
  const LogExportResult({
    required this.status,
    required this.message,
    this.filePath,
  });

  final LogExportStatus status;
  final String message;
  final String? filePath;
}

typedef LogSaveLocationPicker =
    Future<FileSaveLocation?> Function({
      required String suggestedName,
      required List<XTypeGroup> acceptedTypeGroups,
    });

/// Builds structured diagnostic export text and saves it via `file_selector`,
/// with graceful fallback to a temp file + clipboard copy on platforms without
/// a native save dialog.
class LogExportService {
  const LogExportService({
    this.packageInfoProvider,
    this.saveLocationPicker,
    this.tempDirectoryProvider,
    this.clipboardWriter,
    this.clock,
  });

  final Future<PackageInfo> Function()? packageInfoProvider;
  final LogSaveLocationPicker? saveLocationPicker;
  final Future<Directory> Function()? tempDirectoryProvider;
  final Future<void> Function(String text)? clipboardWriter;
  final DateTime Function()? clock;

  static String suggestedFileName(DateTime now) {
    final local = now.toLocal();
    final y = local.year.toString().padLeft(4, '0');
    final mo = local.month.toString().padLeft(2, '0');
    final d = local.day.toString().padLeft(2, '0');
    final h = local.hour.toString().padLeft(2, '0');
    final mi = local.minute.toString().padLeft(2, '0');
    final s = local.second.toString().padLeft(2, '0');
    return 'thudo-logs-$y$mo$d-$h$mi$s.log';
  }

  Future<String> buildExportContent({
    required List<AppLogEntry> entries,
    AppLogSource? sourceFilter,
    AppLogLevel? minLevelFilter,
    String? tagFilter,
    String? keywordFilter,
  }) async {
    final now = (clock ?? DateTime.now)();
    var appVersion = 'unknown';
    try {
      final info = await (packageInfoProvider ?? PackageInfo.fromPlatform)();
      final resolvedVersion = resolveAppVersion(platformVersion: info.version);
      final build = info.buildNumber.trim();
      appVersion = build.isEmpty
          ? '${info.appName} $resolvedVersion'
          : '${info.appName} $resolvedVersion+$build';
    } on Object {
      appVersion = 'THUdo (unknown)';
    }

    final platformLabel = kIsWeb
        ? 'web'
        : '${Platform.operatingSystem} (${Platform.operatingSystemVersion})';

    final filterParts = <String>[
      'source=${sourceFilter?.label ?? 'all'}',
      'minLevel=${minLevelFilter?.label ?? 'ALL'}',
      if (tagFilter != null && tagFilter.trim().isNotEmpty)
        'tag=${tagFilter.trim()}',
      if (keywordFilter != null && keywordFilter.trim().isNotEmpty)
        'keyword=${keywordFilter.trim()}',
    ];

    final buf = StringBuffer()
      ..writeln('# THUdo Diagnostic Logs')
      ..writeln('# App: $appVersion')
      ..writeln('# Platform: $platformLabel')
      ..writeln('# ExportedAt: ${AppLogEntry.formatUtcTimestamp(now)}')
      ..writeln('# Entries: ${entries.length}')
      ..writeln('# Filters: ${filterParts.join(', ')}')
      ..writeln(
        '# Privacy: Credentials, cookies, tokens, and URL queries are redacted.',
      )
      ..writeln();

    for (final entry in entries) {
      buf.writeln(entry.formatFull());
    }

    return buf.toString();
  }

  Future<LogExportResult> exportLogs({
    required List<AppLogEntry> entries,
    AppLogSource? sourceFilter,
    AppLogLevel? minLevelFilter,
    String? tagFilter,
    String? keywordFilter,
  }) async {
    final now = (clock ?? DateTime.now)();
    final suggestedName = suggestedFileName(now);
    final content = await buildExportContent(
      entries: entries,
      sourceFilter: sourceFilter,
      minLevelFilter: minLevelFilter,
      tagFilter: tagFilter,
      keywordFilter: keywordFilter,
    );

    const typeGroups = <XTypeGroup>[
      XTypeGroup(label: 'Log Files', extensions: <String>['log', 'txt']),
    ];

    try {
      final picker =
          saveLocationPicker ??
          ({
            required String suggestedName,
            required List<XTypeGroup> acceptedTypeGroups,
          }) => getSaveLocation(
            suggestedName: suggestedName,
            acceptedTypeGroups: acceptedTypeGroups,
          );
      final location = await picker(
        suggestedName: suggestedName,
        acceptedTypeGroups: typeGroups,
      );
      if (location == null || location.path.trim().isEmpty) {
        return const LogExportResult(
          status: LogExportStatus.cancelled,
          message: '已取消导出',
        );
      }
      final file = File(location.path);
      await file.parent.create(recursive: true);
      await file.writeAsString(content, flush: true);
      return LogExportResult(
        status: LogExportStatus.savedToFile,
        filePath: file.path,
        message: '已导出日志到：${file.path}',
      );
    } on Object {
      // Graceful fallback for platforms without native save dialog (e.g. mobile
      // or headless environments): write to temp file + copy to clipboard.
      String? tempPath;
      if (!kIsWeb) {
        try {
          final tempDir =
              await (tempDirectoryProvider ?? getTemporaryDirectory)();
          final file = File(
            '${tempDir.path}${Platform.pathSeparator}$suggestedName',
          );
          await file.writeAsString(content, flush: true);
          tempPath = file.path;
        } on Object {
          tempPath = null;
        }
      }

      await _writeClipboard(content);
      if (tempPath != null) {
        return LogExportResult(
          status: LogExportStatus.savedToTempAndCopied,
          filePath: tempPath,
          message: '已复制日志到剪贴板，并保存到临时文件：$tempPath',
        );
      }
      return const LogExportResult(
        status: LogExportStatus.copiedOnly,
        message: '当前平台不支持保存对话框，已将完整日志复制到剪贴板',
      );
    }
  }

  Future<void> _writeClipboard(String text) async {
    final writer = clipboardWriter;
    if (writer != null) {
      await writer(text);
      return;
    }
    await Clipboard.setData(ClipboardData(text: text));
  }
}
