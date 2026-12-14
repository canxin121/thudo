import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import 'package:webview_all/webview_all.dart';

/// Standard Safari User-Agent suffixes appended to Apple/WebKit WebView engines
/// whose default UA omits `Version/... Safari/...` (causing Tsinghua Web
/// Learning and other campus portals to display "unsupported browser" gates).
const String kMacOsSafariUserAgentFallback =
    'Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) '
    'AppleWebKit/605.1.15 (KHTML, like Gecko) '
    'Version/18.3 Safari/605.1.15';

const String kIosSafariUserAgentFallback =
    'Mozilla/5.0 (iPhone; CPU iPhone OS 18_3 like Mac OS X) '
    'AppleWebKit/605.1.15 (KHTML, like Gecko) '
    'Version/18.3 Mobile/15E148 Safari/604.1';

/// Computes a standards-compliant browser User-Agent string for [platform] so
/// campus portals recognize the embedded engine as a supported modern browser
/// without misrepresenting the underlying rendering engine.
///
/// Returns `null` when [currentUserAgent] is already recognized and should be
/// left untouched.
String? resolveCompatibleWebViewUserAgent({
  required TargetPlatform platform,
  String? currentUserAgent,
}) {
  final raw = currentUserAgent?.trim() ?? '';
  switch (platform) {
    case TargetPlatform.macOS:
      if (raw.contains('Version/') && raw.contains('Safari/')) {
        return null;
      }
      if (raw.contains('AppleWebKit/')) {
        return '$raw Version/18.3 Safari/605.1.15';
      }
      return kMacOsSafariUserAgentFallback;

    case TargetPlatform.iOS:
      if (raw.contains('Version/') && raw.contains('Safari/')) {
        return null;
      }
      if (raw.contains('AppleWebKit/')) {
        final hasMobile = raw.contains('Mobile/');
        return hasMobile
            ? '$raw Version/18.3 Safari/604.1'
            : '$raw Version/18.3 Mobile/15E148 Safari/604.1';
      }
      return kIosSafariUserAgentFallback;

    case TargetPlatform.android:
      if (raw.isEmpty) {
        return null;
      }
      // Strip Android WebView markers (`; wv)` and `Version/4.0 `) that cause
      // some campus portals to block embedded WebViews while preserving the
      // real Chromium/Android version string.
      final cleaned = raw
          .replaceAll('; wv)', ')')
          .replaceAll(RegExp(r'\s+Version/\d+(?:\.\d+)*\s+'), ' ')
          .replaceAll(RegExp(r'\s{2,}'), ' ')
          .trim();
      return cleaned == raw ? null : cleaned;

    case TargetPlatform.linux:
      if (raw.contains('Safari/') ||
          raw.contains('Chrome/') ||
          raw.contains('Firefox/')) {
        return null;
      }
      if (raw.contains('AppleWebKit/')) {
        return '$raw Version/18.3 Safari/605.1.15';
      }
      return 'Mozilla/5.0 (X11; Linux x86_64) '
          'AppleWebKit/605.1.15 (KHTML, like Gecko) '
          'Version/18.3 Safari/605.1.15';

    case TargetPlatform.windows:
    case TargetPlatform.fuchsia:
      // Windows WebView2 already ships a standard Edge/Chrome/Safari UA.
      return null;
  }
}

/// Whether [error] is a benign navigation interruption (e.g., cancelled load
/// during rapid clicking/SSO redirect or WebKit Frame Load Interrupted during
/// download conversion) that must not replace the WebView with an error screen.
bool isBenignWebViewResourceError(WebResourceError error) {
  // NSURLErrorCancelled (-999) on Apple WebKit, or ERR_ABORTED (-3) on Chromium/Android.
  if (error.errorCode == -999 || error.errorCode == -3) {
    return true;
  }
  // WebKitErrorFrameLoadInterruptedByPolicyChange (102): commonly emitted when
  // a navigation turns into a download or redirects through an external scheme.
  if (error.errorCode == 102) {
    return true;
  }
  final desc = error.description.toLowerCase();
  if (desc.contains('frame load interrupted') ||
      desc.contains('nsurlerrordomain error -999')) {
    return true;
  }
  return false;
}

/// Whether the current platform requires installing a custom Flutter file
/// selector via `WebViewController.setFileSelector` so `<input type="file">`
/// opens a native file picker.
///
/// - macOS: WKWebView has no default open panel; custom selector is required.
/// - Android: Android WebView does not open a chooser unless wired.
/// - Linux: WebKitGTK benefits from consistent file_selector integration.
/// - iOS: WKWebView natively presents Apple's Photo Library / Camera / Files
///   action sheet; overriding it on iOS 18.4+ would hide camera/photos.
/// - Windows: WebView2 natively presents the Windows file dialog.
bool shouldInstallCustomWebViewFileSelector(TargetPlatform platform) {
  return platform == TargetPlatform.macOS ||
      platform == TargetPlatform.android ||
      platform == TargetPlatform.linux;
}

/// Formats a picked local file path for the target WebView engine.
///
/// Android's `WebChromeClient.onShowFileChooser` passes each entry directly to
/// `android.net.Uri.parse(...)`, which requires a `file://` or `content://`
/// scheme; macOS/Linux accept raw absolute paths directly.
String formatPickedFilePathForWebView(
  String rawPath, {
  required TargetPlatform platform,
}) {
  final trimmed = rawPath.trim();
  if (trimmed.isEmpty) return '';
  if (platform == TargetPlatform.android) {
    if (trimmed.startsWith('content://') || trimmed.startsWith('file://')) {
      return trimmed;
    }
    return Uri.file(trimmed).toString();
  }
  return trimmed;
}

/// Maps HTML `<input accept="...">` hints into [XTypeGroup] filters for
/// `file_selector`. Returns an empty list (all files allowed) whenever the
/// accept hints are empty, wildcarded (`*/*`), or contain ambiguous entries so
/// students are never prevented from selecting valid homework files.
List<XTypeGroup> buildWebViewFileTypeGroups(List<String> acceptTypes) {
  if (acceptTypes.isEmpty) return const <XTypeGroup>[];

  final extensions = <String>[];
  final mimeTypes = <String>[];
  for (final raw in acceptTypes) {
    for (final token in raw.split(',')) {
      final cleaned = token.trim().toLowerCase();
      if (cleaned.isEmpty) continue;
      if (cleaned == '*' || cleaned == '*/*') {
        return const <XTypeGroup>[];
      }
      if (cleaned.startsWith('.')) {
        final ext = cleaned.substring(1).trim();
        if (RegExp(r'^[a-z0-9]+$').hasMatch(ext) && !extensions.contains(ext)) {
          extensions.add(ext);
        }
      } else if (cleaned.contains('/')) {
        if (cleaned.endsWith('/*')) {
          // Wildcard MIME categories like `image/*` are best handled with wide
          // acceptance or standard extensions; fall back to allowing all files
          // if mixed with unknown types.
          switch (cleaned) {
            case 'image/*':
              for (final ext in const [
                'png',
                'jpg',
                'jpeg',
                'gif',
                'webp',
                'bmp',
                'heic',
                'svg',
              ]) {
                if (!extensions.contains(ext)) extensions.add(ext);
              }
            case 'video/*':
              for (final ext in const ['mp4', 'mov', 'mkv', 'webm', 'avi']) {
                if (!extensions.contains(ext)) extensions.add(ext);
              }
            case 'audio/*':
              for (final ext in const ['mp3', 'wav', 'm4a', 'aac', 'ogg']) {
                if (!extensions.contains(ext)) extensions.add(ext);
              }
            default:
              return const <XTypeGroup>[];
          }
        } else if (!mimeTypes.contains(cleaned)) {
          mimeTypes.add(cleaned);
        }
      }
    }
  }

  if (extensions.isEmpty && mimeTypes.isEmpty) {
    return const <XTypeGroup>[];
  }
  return <XTypeGroup>[
    XTypeGroup(
      label: '允许的文件',
      extensions: extensions.isEmpty ? null : extensions,
      mimeTypes: mimeTypes.isEmpty ? null : mimeTypes,
    ),
  ];
}

const Map<String, String> _kMimeToExtension = <String, String>{
  'application/pdf': '.pdf',
  'application/zip': '.zip',
  'application/x-zip-compressed': '.zip',
  'application/x-rar-compressed': '.rar',
  'application/vnd.rar': '.rar',
  'application/x-7z-compressed': '.7z',
  'application/gzip': '.gz',
  'application/x-tar': '.tar',
  'application/msword': '.doc',
  'application/vnd.openxmlformats-officedocument.wordprocessingml.document':
      '.docx',
  'application/vnd.ms-excel': '.xls',
  'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet': '.xlsx',
  'application/vnd.ms-powerpoint': '.ppt',
  'application/vnd.openxmlformats-officedocument.presentationml.presentation':
      '.pptx',
  'text/plain': '.txt',
  'text/csv': '.csv',
  'text/html': '.html',
  'text/markdown': '.md',
  'application/json': '.json',
  'image/png': '.png',
  'image/jpeg': '.jpg',
  'image/gif': '.gif',
  'image/webp': '.webp',
  'image/svg+xml': '.svg',
  'video/mp4': '.mp4',
  'audio/mpeg': '.mp3',
};

/// Decodes and sanitizes a safe basename from a [WebViewDownloadRequest],
/// handling RFC 5987 `filename*=UTF-8''...` as well as percent-encoded plain
/// `filename="%E4%BD%9C%E4%B8%9A.pdf"` headers common on Tsinghua Web Learning.
String resolveWebViewDownloadFilename(WebViewDownloadRequest request) {
  final fromHeader = _extractFilenameFromDisposition(
    request.contentDisposition,
  );
  final engineSuggested = request.suggestedFilename?.trim() ?? '';
  final fromUrl = _extractFilenameFromUrl(request.url);

  // Prefer Content-Disposition filename when present, then engine's suggested
  // filename, and finally the URL path segment.
  String candidate = fromHeader != null && fromHeader.isNotEmpty
      ? fromHeader
      : (engineSuggested.isNotEmpty ? engineSuggested : (fromUrl ?? ''));

  candidate = _tryPercentDecode(candidate);
  candidate = _sanitizeFilename(candidate);

  if (candidate.isEmpty) {
    candidate = 'download';
  }

  // Append an extension inferred from MIME type only if the filename lacks one.
  final hasExtension =
      candidate.contains('.') &&
      !candidate.startsWith('.') &&
      !candidate.endsWith('.');
  if (!hasExtension) {
    final mime = request.mimeType?.split(';').first.trim().toLowerCase() ?? '';
    final inferredExt = _kMimeToExtension[mime];
    if (inferredExt != null) {
      candidate = '$candidate$inferredExt';
    }
  }

  return candidate;
}

String? _extractFilenameFromDisposition(String? contentDisposition) {
  final disposition = contentDisposition?.trim() ?? '';
  if (disposition.isEmpty) return null;

  final extended = RegExp(
    r'''(?:^|;)\s*filename\*\s*=\s*([^;]+)''',
    caseSensitive: false,
  ).firstMatch(disposition);
  if (extended != null) {
    final value = extended.group(1)!.trim().replaceAll(RegExp(r'^"|"$'), '');
    final parts = value.split("'");
    if (parts.length >= 3) {
      final encoded = parts.skip(2).join("'");
      final decoded = _tryPercentDecode(encoded);
      if (decoded.trim().isNotEmpty) {
        return decoded.trim();
      }
    }
  }

  final plain = RegExp(
    r'''(?:^|;)\s*filename\s*=\s*(?:"((?:[^"\\]|\\.)*)"|([^;]*))''',
    caseSensitive: false,
  ).firstMatch(disposition);
  final raw =
      plain
          ?.group(1)
          ?.replaceAllMapped(RegExp(r'\\(.)'), (match) => match.group(1)!) ??
      plain?.group(2)?.trim();
  if (raw != null && raw.trim().isNotEmpty) {
    return raw.trim();
  }
  return null;
}

String? _extractFilenameFromUrl(String url) {
  try {
    final segments = Uri.parse(url).pathSegments;
    if (segments.isEmpty) return null;
    final last = segments.last.trim();
    return last.isEmpty ? null : last;
  } on Object {
    return null;
  }
}

String _tryPercentDecode(String value) {
  if (!RegExp(r'%[0-9A-Fa-f]{2}').hasMatch(value)) {
    return value;
  }
  try {
    return Uri.decodeComponent(value);
  } on Object {
    return value;
  }
}

String _sanitizeFilename(String raw) {
  var name = raw
      .replaceAll('\\', '/')
      .split('/')
      .last
      .replaceAll(RegExp(r'[\x00-\x1f\x7f]'), '')
      .replaceAll(RegExp(r'[:*?"<>|]'), '_')
      .trim();
  while (name.startsWith('.')) {
    name = name.substring(1).trim();
  }
  if (name.isEmpty || name == '.' || name == '..') {
    return 'download';
  }
  if (name.runes.length > 180) {
    final dot = name.lastIndexOf('.');
    if (dot > 0 && name.length - dot <= 16) {
      final ext = name.substring(dot);
      final stem = String.fromCharCodes(name.substring(0, dot).runes.take(160));
      return '$stem$ext';
    }
    return String.fromCharCodes(name.runes.take(180));
  }
  return name;
}

/// Resolves a writable Downloads directory for native WebView file downloads.
Future<Directory> resolveWebViewDownloadsDirectory({
  Future<Directory?> Function()? downloadsDirectoryProvider,
  Future<Directory> Function()? documentsDirectoryProvider,
}) async {
  try {
    final downloads = await (downloadsDirectoryProvider ?? getDownloadsDirectory)();
    if (downloads != null) {
      if (!await downloads.exists()) {
        await downloads.create(recursive: true);
      }
      return downloads;
    }
  } on Object {
    // Fall back to app documents directory if Downloads is unavailable.
  }
  final docs =
      await (documentsDirectoryProvider ?? getApplicationDocumentsDirectory)();
  final fallback = Directory(
    '${docs.path}${Platform.pathSeparator}Downloads',
  );
  if (!await fallback.exists()) {
    await fallback.create(recursive: true);
  }
  return fallback;
}

/// Allocates a guaranteed non-existent absolute file path inside [directory]
/// for [filename], appending ` (1)`, ` (2)`, etc. when a file already exists.
///
/// `webview_all_wkwebview`'s native `DownloadBridge` strictly requires the
/// destination path not to already exist on disk.
Future<String> allocateUniqueDownloadPath(
  Directory directory,
  String filename,
) async {
  final safeName = _sanitizeFilename(filename);
  final sep = Platform.pathSeparator;
  final dot = safeName.lastIndexOf('.');
  final hasExt = dot > 0 && dot < safeName.length - 1;
  final stem = hasExt ? safeName.substring(0, dot) : safeName;
  final ext = hasExt ? safeName.substring(dot) : '';

  var candidate = '${directory.path}$sep$safeName';
  if (!await File(candidate).exists() && !await Directory(candidate).exists()) {
    return candidate;
  }
  for (var index = 1; index <= 9999; index++) {
    candidate = '${directory.path}$sep$stem ($index)$ext';
    if (!await File(candidate).exists() &&
        !await Directory(candidate).exists()) {
      return candidate;
    }
  }
  final ts = DateTime.now().millisecondsSinceEpoch;
  return '${directory.path}$sep${stem}_$ts$ext';
}

/// Formats a byte count cleanly for the in-page download progress banner.
String formatDownloadBytes(int bytes) {
  if (bytes < 0) return '0 B';
  if (bytes < 1024) return '$bytes B';
  final kb = bytes / 1024;
  if (kb < 1024) return '${kb.toStringAsFixed(kb >= 100 ? 0 : 1)} KB';
  final mb = kb / 1024;
  if (mb < 1024) return '${mb.toStringAsFixed(mb >= 100 ? 0 : 1)} MB';
  final gb = mb / 1024;
  return '${gb.toStringAsFixed(2)} GB';
}
