import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shuimuli/data/tsinghua_kit_failure.dart';
import 'package:shuimuli/data/tsinghua_kit_news_read.dart';
import 'package:shuimuli/state/tsinghua_kit_news_controller.dart';
import 'package:tsinghua_kit/news.dart' as sdk;
import 'package:tsinghua_kit/read.dart' as provenance;

provenance.ReadMetadata _metadata() => provenance.ReadMetadata(
  source: provenance.ReadSource.live,
  freshness: provenance.CacheFreshness.notApplicable,
  observedAt: DateTime.utc(2026, 9, 26, 8),
  coverage: provenance.ReadCoverage.complete,
);

class _FakeNewsRead implements TsinghuaKitNewsRead {
  final articleCalls =
      <({int page, int pageSize, provenance.ReadPolicy policy})>[];
  int catalogReads = 0;
  Object? Function(String operation)? failureFor;

  Object? _fail(String operation) => failureFor?.call(operation);

  @override
  Future<provenance.ReadResult<sdk.NewsCatalog>> catalog() async {
    catalogReads++;
    return provenance.ReadResult(
      data: sdk.NewsCatalog(
        sources: const [],
        channels: const [],
        channelCoverage: sdk.NewsCatalogCoverage.complete,
      ),
      metadata: _metadata(),
    );
  }

  @override
  Future<provenance.ReadResult<sdk.NewsPage>> articles({
    required int page,
    int pageSize = 20,
    sdk.NewsSourceReference? source,
    sdk.NewsChannelReference? channel,
    required provenance.ReadPolicy policy,
  }) async {
    articleCalls.add((page: page, pageSize: pageSize, policy: policy));
    final failure = _fail('articles');
    if (failure != null) throw failure;
    return provenance.ReadResult(
      data: sdk.NewsPage(page: page, articles: const []),
      metadata: _metadata(),
    );
  }

  @override
  Future<provenance.ReadResult<sdk.NewsPage>> search({
    required int page,
    required String keyword,
    sdk.NewsChannelReference? channel,
    bool exactMatch = false,
    required provenance.ReadPolicy policy,
  }) async => provenance.ReadResult(
    data: sdk.NewsPage(page: page, articles: const []),
    metadata: _metadata(),
  );

  @override
  Future<provenance.ReadResult<sdk.NewsArticleDetail>> article({
    required sdk.NewsArticleReference reference,
    required provenance.ReadPolicy policy,
  }) =>
      throw UnimplementedError('article references come from a real read');

  @override
  Future<provenance.ReadResult<sdk.NewsFavorites>> favorites() async =>
      provenance.ReadResult(
        data: sdk.NewsFavorites(articles: const []),
        metadata: _metadata(),
      );

  @override
  Future<provenance.ReadResult<sdk.NewsSubscriptions>> subscriptions() async =>
      provenance.ReadResult(
        data: sdk.NewsSubscriptions(rules: const []),
        metadata: _metadata(),
      );

  @override
  Future<provenance.ReadResult<sdk.NewsPage>> subscriptionArticles({
    required sdk.NewsSubscriptionReference reference,
    required int page,
  }) =>
      throw UnimplementedError('subscription references come from a real read');
}

ProviderContainer _containerFor(_FakeNewsRead read) {
  final container = ProviderContainer(
    overrides: [
      tsinghuaKitNewsReadProvider.overrideWith((ref) async => read),
    ],
  );
  addTearDown(container.dispose);
  return container;
}

void main() {
  test('the news feed starts fresh-cached and refreshes live', () async {
    final read = _FakeNewsRead();
    final container = _containerFor(read);

    final loaded = await container.read(tsinghuaKitNewsFeedProvider.future);
    expect(loaded.data.page, 1);
    expect(loaded.data.articles, isEmpty);
    expect(read.articleCalls, [
      (page: 1, pageSize: 20, policy: provenance.ReadPolicy.preferFreshCache),
    ]);

    await container.read(tsinghuaKitNewsFeedProvider.notifier).refresh();
    expect(
      read.articleCalls.last,
      (page: 1, pageSize: 20, policy: provenance.ReadPolicy.refresh),
    );
  });

  test('a news session failure maps through the shared code table', () async {
    final read = _FakeNewsRead();
    read.failureFor = (operation) => operation == 'articles'
        ? const TsinghuaKitFailure(service: 'news', code: 'session_expired')
        : null;
    final container = _containerFor(read);

    Object? thrown;
    try {
      await container.read(tsinghuaKitNewsFeedProvider.future);
    } on Object catch (error) {
      thrown = error;
    }
    expect(thrown, isA<TsinghuaKitFailure>());
    expect(newsFailureMessage(thrown!), '登录会话已过期，请重新登录');
  });

  test('a non-structured news failure keeps the generic page message', () {
    expect(newsFailureMessage(StateError('raw detail')), '信息门户读取失败，请稍后重试');
  });

  test('catalog, favorites and subscriptions read through the same seam',
      () async {
    final read = _FakeNewsRead();
    final container = _containerFor(read);

    final seam = await container.read(tsinghuaKitNewsReadProvider.future);
    final catalog = await seam.catalog();
    expect(catalog.data.channelCoverage, sdk.NewsCatalogCoverage.complete);
    expect(read.catalogReads, 1);

    final favorites = await seam.favorites();
    expect(favorites.data.articles, isEmpty);
    final subscriptions = await seam.subscriptions();
    expect(subscriptions.data.rules, isEmpty);
  });
}
