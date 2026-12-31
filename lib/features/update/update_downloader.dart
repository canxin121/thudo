import 'dart:async';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:path_provider/path_provider.dart';

import 'update_models.dart';

class UpdateDownloadCancelledException implements Exception {
  final String message;

  const UpdateDownloadCancelledException([
    this.message = 'Update download cancelled.',
  ]);

  @override
  String toString() => 'UpdateDownloadCancelledException: $message';
}

class UpdateDownloadResult {
  final String filePath;
  final String sha256;
  final bool checksumVerified;

  const UpdateDownloadResult({
    required this.filePath,
    required this.sha256,
    required this.checksumVerified,
  });
}

class _SingleDigestSink implements Sink<Digest> {
  Digest? _value;

  Digest get value {
    final digest = _value;
    if (digest == null) {
      throw StateError('SHA-256 digest was not finalized.');
    }
    return digest;
  }

  @override
  void add(Digest data) {
    _value = data;
  }

  @override
  void close() {}
}

class UpdateDownloader {
  static const String _userAgent = 'THUdo-App';
  static const Duration _connectTimeout = Duration(seconds: 30);
  static const Duration _chunkTimeout = Duration(seconds: 45);

  final HttpClient Function() _httpClientFactory;
  final Future<Directory> Function() _tempDirProvider;
  HttpClient? _activeClient;

  /// Immediately aborts any in-flight HTTP download socket.
  void cancelActiveDownload() {
    final active = _activeClient;
    _activeClient = null;
    if (active != null) {
      try {
        active.close(force: true);
      } on Object {
        // Ignore close errors during cancellation.
      }
    }
  }

  UpdateDownloader({
    HttpClient Function()? httpClientFactory,
    Future<Directory> Function()? tempDirProvider,
  }) : _httpClientFactory = httpClientFactory ?? HttpClient.new,
       _tempDirProvider = tempDirProvider ?? getTemporaryDirectory;

  Future<UpdateDownloadResult> downloadAsset({
    required ReleaseAsset asset,
    void Function(int received, int total)? onProgress,
    bool Function()? isCancelled,
  }) async {
    if (isCancelled?.call() == true) {
      throw const UpdateDownloadCancelledException();
    }

    final uri = Uri.parse(asset.downloadUrl);
    final tempRoot = await _tempDirProvider();
    final updatesDir = Directory(
      '${tempRoot.path}${Platform.pathSeparator}thudo_updates',
    );
    if (!await updatesDir.exists()) {
      await updatesDir.create(recursive: true);
    }

    final safeName = _sanitizeFileName(asset.name);
    final targetFile = File(
      '${updatesDir.path}${Platform.pathSeparator}$safeName',
    );
    final partFile = File('${targetFile.path}.part');

    await _cleanupStaleDownloads(updatesDir, keepFileName: safeName);

    final client = _httpClientFactory();
    client.connectionTimeout = _connectTimeout;
    _activeClient = client;
    IOSink? activeSink;
    try {
      final request = await client.getUrl(uri).timeout(_connectTimeout);
      request.followRedirects = true;
      request.headers.set(HttpHeaders.userAgentHeader, _userAgent);

      final response = await request.close().timeout(_connectTimeout);
      if (response.statusCode < 200 || response.statusCode >= 300) {
        await response.drain<void>();
        throw HttpException(
          'Failed to download ${asset.name} (HTTP ${response.statusCode}).',
          uri: uri,
        );
      }

      final total = response.contentLength > 0
          ? response.contentLength
          : asset.size;

      final sink = partFile.openWrite();
      activeSink = sink;
      final digestSink = _SingleDigestSink();
      final hashInput = sha256.startChunkedConversion(digestSink);

      var received = 0;
      onProgress?.call(0, total);

      await for (final chunk in response.timeout(_chunkTimeout)) {
        if (isCancelled?.call() == true) {
          await _closeSinkQuietly(sink);
          activeSink = null;
          await _deleteFileQuietly(partFile);
          throw const UpdateDownloadCancelledException();
        }
        sink.add(chunk);
        hashInput.add(chunk);
        received += chunk.length;
        onProgress?.call(received, total);
      }

      await sink.flush();
      await sink.close();
      activeSink = null;
      hashInput.close();

      if (isCancelled?.call() == true) {
        await _deleteFileQuietly(partFile);
        throw const UpdateDownloadCancelledException();
      }

      final computedSha256 = digestSink.value.toString().toLowerCase();
      final expectedSha256 = asset.sha256?.trim().toLowerCase();
      var checksumVerified = false;

      if (expectedSha256 != null && expectedSha256.isNotEmpty) {
        if (computedSha256 != expectedSha256) {
          await _deleteFileQuietly(partFile);
          await _deleteFileQuietly(targetFile);
          throw StateError(
            'SHA-256 checksum mismatch for ${asset.name}: '
            'expected $expectedSha256, got $computedSha256.',
          );
        }
        checksumVerified = true;
      }

      if (await targetFile.exists()) {
        await targetFile.delete();
      }
      await partFile.rename(targetFile.path);

      return UpdateDownloadResult(
        filePath: targetFile.path,
        sha256: computedSha256,
        checksumVerified: checksumVerified,
      );
    } catch (_) {
      await _closeSinkQuietly(activeSink);
      await _deleteFileQuietly(partFile);
      rethrow;
    } finally {
      if (identical(_activeClient, client)) {
        _activeClient = null;
      }
      client.close(force: true);
    }
  }

  static String _sanitizeFileName(String rawName) {
    final segments = rawName.split(RegExp(r'[/\\]'));
    final base = segments.isNotEmpty ? segments.last.trim() : '';
    if (base.isEmpty || base == '.' || base == '..') {
      return 'update_asset.bin';
    }
    return base;
  }

  static Future<void> _closeSinkQuietly(IOSink? sink) async {
    if (sink == null) return;
    try {
      await sink.close();
    } on Object {
      // Ignore close errors during cleanup.
    }
  }

  static Future<void> _deleteFileQuietly(File file) async {
    try {
      if (await file.exists()) {
        await file.delete();
      }
    } on Object {
      // Ignore delete errors during cleanup.
    }
  }

  static Future<void> _cleanupStaleDownloads(
    Directory updatesDir, {
    required String keepFileName,
  }) async {
    try {
      await for (final entity in updatesDir.list(followLinks: false)) {
        if (entity is! File) continue;
        final name = entity.uri.pathSegments
            .where((s) => s.isNotEmpty)
            .lastOrNull;
        if (name == null || name == keepFileName || name == '$keepFileName.part') {
          continue;
        }
        await _deleteFileQuietly(entity);
      }
    } on Object {
      // Best-effort cleanup; never block downloads.
    }
  }
}
