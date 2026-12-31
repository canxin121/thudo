import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'update_models.dart';

const String kDefaultGitHubOwner = 'canxin121';
const String kDefaultGitHubRepo = 'thudo';

class UpdateNetworkException implements Exception {
  final String message;
  final int? statusCode;

  const UpdateNetworkException(this.message, {this.statusCode});

  @override
  String toString() => statusCode != null
      ? 'UpdateNetworkException($statusCode): $message'
      : 'UpdateNetworkException: $message';
}

class GitHubReleaseClient {
  static const String _userAgent = 'THUdo-App';
  static const Duration _requestTimeout = Duration(seconds: 20);

  final String owner;
  final String repo;
  final HttpClient Function() _httpClientFactory;

  GitHubReleaseClient({
    this.owner = kDefaultGitHubOwner,
    this.repo = kDefaultGitHubRepo,
    HttpClient Function()? httpClientFactory,
  }) : _httpClientFactory = httpClientFactory ?? HttpClient.new;

  Future<List<ReleaseInfo>> fetchReleases({int perPage = 20}) async {
    final uri = Uri.https(
      'api.github.com',
      '/repos/$owner/$repo/releases',
      <String, String>{'per_page': '$perPage'},
    );

    final client = _httpClientFactory();
    try {
      final request = await client.getUrl(uri).timeout(_requestTimeout);
      request.headers.set(HttpHeaders.acceptHeader, 'application/vnd.github+json');
      request.headers.set(HttpHeaders.userAgentHeader, _userAgent);
      request.headers.set('X-GitHub-Api-Version', '2022-11-28');

      final response = await request.close().timeout(_requestTimeout);
      final body = await utf8.decodeStream(response).timeout(_requestTimeout);

      if (response.statusCode == HttpStatus.notFound) {
        throw UpdateNetworkException(
          'Releases not found for $owner/$repo (HTTP 404). '
          'The repository may be private, renamed, or have no releases yet.',
          statusCode: response.statusCode,
        );
      }

      if (response.statusCode == HttpStatus.forbidden) {
        final remaining = response.headers.value('x-ratelimit-remaining');
        final isRateLimit =
            remaining == '0' || body.toLowerCase().contains('rate limit');
        throw UpdateNetworkException(
          isRateLimit
              ? 'GitHub API rate limit exceeded (HTTP 403). Please try again later.'
              : 'Access forbidden by GitHub API for $owner/$repo (HTTP 403).',
          statusCode: response.statusCode,
        );
      }

      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw UpdateNetworkException(
          'Failed to fetch releases for $owner/$repo '
          '(HTTP ${response.statusCode}).',
          statusCode: response.statusCode,
        );
      }

      final decoded = jsonDecode(body);
      if (decoded is! List) {
        throw const UpdateNetworkException(
          'Unexpected GitHub releases response format.',
        );
      }

      final releases = <ReleaseInfo>[];
      for (final item in decoded) {
        if (item is! Map<String, dynamic>) continue;
        final parsed = _parseReleaseItem(item);
        if (parsed != null) {
          releases.add(parsed);
        }
      }

      return releases;
    } on UpdateNetworkException {
      rethrow;
    } on TimeoutException {
      throw const UpdateNetworkException(
        'Timed out while checking GitHub releases.',
      );
    } on SocketException catch (e) {
      throw UpdateNetworkException(
        'Network error while checking GitHub releases: ${e.message}',
      );
    } on HttpException catch (e) {
      throw UpdateNetworkException(
        'HTTP error while checking GitHub releases: ${e.message}',
      );
    } on FormatException catch (e) {
      throw UpdateNetworkException(
        'Invalid JSON received from GitHub releases API: ${e.message}',
      );
    } finally {
      client.close(force: true);
    }
  }

  Future<String?> fetchTextUrl(String url) async {
    final uri = Uri.tryParse(url);
    if (uri == null) return null;

    final client = _httpClientFactory();
    try {
      final request = await client.getUrl(uri).timeout(_requestTimeout);
      request.followRedirects = true;
      request.headers.set(HttpHeaders.userAgentHeader, _userAgent);

      final response = await request.close().timeout(_requestTimeout);
      if (response.statusCode < 200 || response.statusCode >= 300) {
        await response.drain<void>();
        return null;
      }

      return await utf8.decodeStream(response).timeout(_requestTimeout);
    } on Object {
      return null;
    } finally {
      client.close(force: true);
    }
  }

  Future<ReleaseInfo?> findLatestRelease({
    required bool includePrerelease,
    bool resolveSha256 = true,
  }) async {
    final releases = await fetchReleases();
    final candidates = releases
        .where((release) => includePrerelease || !release.prerelease)
        .toList();

    if (candidates.isEmpty) {
      if (!includePrerelease) {
        final latestStable = await fetchLatestStableRelease();
        if (latestStable != null) {
          candidates.add(latestStable);
        }
      }
      if (candidates.isEmpty) {
        return null;
      }
    }

    ReleaseInfo best = candidates.first;
    SemanticVersion? bestVersion =
        SemanticVersion.tryParse(best.tagName) ??
        SemanticVersion.tryParse(best.version);

    for (var i = 1; i < candidates.length; i++) {
      final candidate = candidates[i];
      final candidateVersion =
          SemanticVersion.tryParse(candidate.tagName) ??
          SemanticVersion.tryParse(candidate.version);

      if (candidateVersion != null &&
          (bestVersion == null || candidateVersion > bestVersion)) {
        best = candidate;
        bestVersion = candidateVersion;
      }
    }

    if (!resolveSha256) {
      return best;
    }

    ReleaseAsset? checksumAsset;
    for (final asset in best.assets) {
      if (asset.name.toUpperCase() == 'SHA256SUMS.TXT') {
        checksumAsset = asset;
        break;
      }
    }

    if (checksumAsset == null) {
      return best;
    }

    final checksumContent = await fetchTextUrl(checksumAsset.downloadUrl);
    if (checksumContent == null || checksumContent.trim().isEmpty) {
      return best;
    }

    final checksums = parseSha256Sums(checksumContent);
    if (checksums.isEmpty) {
      return best;
    }

    final updatedAssets = best.assets.map((asset) {
      final hash = checksums[asset.name];
      return hash != null ? asset.copyWith(sha256: hash) : asset;
    }).toList();

    return best.copyWith(assets: updatedAssets);
  }

  ReleaseInfo? _parseReleaseItem(Map<String, dynamic> item) {
    if (item['draft'] == true) return null;

    final tagName = (item['tag_name'] as String?)?.trim() ?? '';
    if (tagName.isEmpty) return null;

    final parsedSemVer = SemanticVersion.tryParse(tagName);
    final version =
        parsedSemVer?.toString() ?? tagName.replaceFirst(RegExp(r'^[vV]'), '');
    final rawName = (item['name'] as String?)?.trim();
    final name = (rawName != null && rawName.isNotEmpty) ? rawName : tagName;
    final releaseBody = (item['body'] as String?) ?? '';
    final htmlUrl =
        (item['html_url'] as String?) ??
        'https://github.com/$owner/$repo/releases/tag/$tagName';
    final prerelease = (item['prerelease'] as bool?) ?? false;
    final publishedAtRaw = item['published_at'] as String?;
    final publishedAt = publishedAtRaw != null
        ? DateTime.tryParse(publishedAtRaw)
        : null;

    final rawAssets = item['assets'];
    final assets = <ReleaseAsset>[];
    if (rawAssets is List) {
      for (final rawAsset in rawAssets) {
        if (rawAsset is! Map<String, dynamic>) continue;
        final assetName = (rawAsset['name'] as String?)?.trim() ?? '';
        final downloadUrl =
            (rawAsset['browser_download_url'] as String?)?.trim() ?? '';
        if (assetName.isEmpty || downloadUrl.isEmpty) continue;
        final size = (rawAsset['size'] as num?)?.toInt() ?? 0;
        assets.add(
          ReleaseAsset(
            name: assetName,
            downloadUrl: downloadUrl,
            size: size,
          ),
        );
      }
    }

    return ReleaseInfo(
      tagName: tagName,
      version: version,
      name: name,
      body: releaseBody,
      htmlUrl: htmlUrl,
      prerelease: prerelease,
      publishedAt: publishedAt,
      assets: assets,
    );
  }

  /// Fetches `/repos/$owner/$repo/releases/latest` as a fallback when the
  /// first page of `/releases` contains only prereleases.
  Future<ReleaseInfo?> fetchLatestStableRelease() async {
    final uri = Uri.https('api.github.com', '/repos/$owner/$repo/releases/latest');
    final client = _httpClientFactory();
    try {
      final request = await client.getUrl(uri).timeout(_requestTimeout);
      request.headers.set(HttpHeaders.acceptHeader, 'application/vnd.github+json');
      request.headers.set(HttpHeaders.userAgentHeader, _userAgent);
      request.headers.set('X-GitHub-Api-Version', '2022-11-28');

      final response = await request.close().timeout(_requestTimeout);
      if (response.statusCode == HttpStatus.notFound) {
        await response.drain<void>();
        return null;
      }
      if (response.statusCode < 200 || response.statusCode >= 300) {
        await response.drain<void>();
        return null;
      }
      final body = await utf8.decodeStream(response).timeout(_requestTimeout);
      final decoded = jsonDecode(body);
      if (decoded is! Map<String, dynamic>) return null;
      final parsed = _parseReleaseItem(decoded);
      if (parsed == null || parsed.prerelease) return null;
      return parsed;
    } on Object {
      return null;
    } finally {
      client.close(force: true);
    }
  }
}
