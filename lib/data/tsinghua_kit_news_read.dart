import 'package:tsinghua_kit/core.dart' show TsinghuaKitClient;
import 'package:tsinghua_kit/news.dart' as sdk;
import 'package:tsinghua_kit/read.dart' as provenance;

import 'tsinghua_kit_failure.dart';

/// Narrow read surface over the SDK's INFO news client.
///
/// Production wraps the single app-scope Client, and offline tests provide a
/// deterministic fake. Article/source/channel/subscription follow-up reads
/// only accept references produced by this Client's latest catalog or page
/// read; Flutter never builds one from an article id or a raw source name.
abstract interface class TsinghuaKitNewsRead {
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

/// Adapts the app-scope client's news reader to [TsinghuaKitNewsRead]. It
/// converts SDK errors into [TsinghuaKitFailure] and never caches results
/// itself.
final class ClientNewsRead implements TsinghuaKitNewsRead {
  const ClientNewsRead(this._client);

  final TsinghuaKitClient _client;

  @override
  Future<provenance.ReadResult<sdk.NewsCatalog>> catalog() =>
      TsinghuaKitFailure.guard(() => _client.news.catalog());

  @override
  Future<provenance.ReadResult<sdk.NewsPage>> articles({
    required int page,
    int pageSize = 20,
    sdk.NewsSourceReference? source,
    sdk.NewsChannelReference? channel,
    required provenance.ReadPolicy policy,
  }) => TsinghuaKitFailure.guard(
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
  }) => TsinghuaKitFailure.guard(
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
  }) => TsinghuaKitFailure.guard(
    () => _client.news.article(reference: reference, policy: policy),
  );

  @override
  Future<provenance.ReadResult<sdk.NewsFavorites>> favorites() =>
      TsinghuaKitFailure.guard(() => _client.news.favorites());

  @override
  Future<provenance.ReadResult<sdk.NewsSubscriptions>> subscriptions() =>
      TsinghuaKitFailure.guard(() => _client.news.subscriptions());

  @override
  Future<provenance.ReadResult<sdk.NewsPage>> subscriptionArticles({
    required sdk.NewsSubscriptionReference reference,
    required int page,
  }) => TsinghuaKitFailure.guard(
    () => _client.news.subscriptionArticles(reference: reference, page: page),
  );
}
