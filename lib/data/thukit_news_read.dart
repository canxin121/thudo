import 'package:thukit/core.dart' show ThuKitClient;
import 'package:thukit/news.dart' as sdk;
import 'package:thukit/read.dart' as provenance;

import 'thukit_failure.dart';

/// Narrow read surface over the SDK's INFO news client.
///
/// Production wraps the single app-scope Client, and offline tests provide a
/// deterministic fake. Article/source/channel/subscription follow-up reads
/// only accept references produced by this Client's latest catalog or page
/// read; Flutter never builds one from an article id or a raw source name.
abstract interface class ThuKitNewsRead {
  /// Reads the current source and channel choices. A refresh invalidates the
  /// references returned by the previous catalog.
  Future<provenance.ReadResult<sdk.NewsCatalog>> catalog();

  Future<provenance.ReadResult<sdk.NewsPage>> articles({
    required int page,
    int pageSize = 20,
    sdk.NewsSourceReference? source,
    sdk.NewsChannelReference? channel,
    required provenance.ReadPolicy policy,
  });

  Future<provenance.ReadResult<sdk.NewsPage>> search({
    required int page,
    required String keyword,
    sdk.NewsChannelReference? channel,
    bool exactMatch = false,
    required provenance.ReadPolicy policy,
  });

  Future<provenance.ReadResult<sdk.NewsArticleDetail>> article({
    required sdk.NewsArticleReference reference,
    required provenance.ReadPolicy policy,
  });

  Future<provenance.ReadResult<sdk.NewsFavorites>> favorites();

  Future<provenance.ReadResult<sdk.NewsSubscriptions>> subscriptions();

  Future<provenance.ReadResult<sdk.NewsPage>> subscriptionArticles({
    required sdk.NewsSubscriptionReference reference,
    required int page,
  });
}

/// Adapts the app-scope client's news reader to [ThuKitNewsRead]. It
/// converts SDK errors into [ThuKitFailure] and never caches results
/// itself.
final class ClientNewsRead implements ThuKitNewsRead {
  const ClientNewsRead(this._client);

  final ThuKitClient _client;

  @override
  Future<provenance.ReadResult<sdk.NewsCatalog>> catalog() =>
      ThuKitFailure.guard(() => _client.news.catalog());

  @override
  Future<provenance.ReadResult<sdk.NewsPage>> articles({
    required int page,
    int pageSize = 20,
    sdk.NewsSourceReference? source,
    sdk.NewsChannelReference? channel,
    required provenance.ReadPolicy policy,
  }) => ThuKitFailure.guard(
    () => _client.news.articles(
      page: page,
      pageSize: pageSize,
      source: source,
      channel: channel,
      policy: policy,
    ),
  );

  @override
  Future<provenance.ReadResult<sdk.NewsPage>> search({
    required int page,
    required String keyword,
    sdk.NewsChannelReference? channel,
    bool exactMatch = false,
    required provenance.ReadPolicy policy,
  }) => ThuKitFailure.guard(
    () => _client.news.search(
      page: page,
      keyword: keyword,
      channel: channel,
      exactMatch: exactMatch,
      policy: policy,
    ),
  );

  @override
  Future<provenance.ReadResult<sdk.NewsArticleDetail>> article({
    required sdk.NewsArticleReference reference,
    required provenance.ReadPolicy policy,
  }) => ThuKitFailure.guard(
    () => _client.news.article(reference: reference, policy: policy),
  );

  @override
  Future<provenance.ReadResult<sdk.NewsFavorites>> favorites() =>
      ThuKitFailure.guard(() => _client.news.favorites());

  @override
  Future<provenance.ReadResult<sdk.NewsSubscriptions>> subscriptions() =>
      ThuKitFailure.guard(() => _client.news.subscriptions());

  @override
  Future<provenance.ReadResult<sdk.NewsPage>> subscriptionArticles({
    required sdk.NewsSubscriptionReference reference,
    required int page,
  }) => ThuKitFailure.guard(
    () => _client.news.subscriptionArticles(reference: reference, page: page),
  );
}
