import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:thudo/core/service_data_sync.dart';
import 'package:thudo/data/thukit_failure.dart';
import 'package:thudo/data/thukit_news_read.dart';
import 'package:thudo/state/thukit_news_controller.dart';
import 'dart:typed_data';

import 'package:thukit/info_portal.dart' as info_sdk;
import 'package:thukit/news.dart' as sdk;
import 'package:thukit/read.dart' as provenance;

provenance.ReadMetadata _metadata() => provenance.ReadMetadata(
  source: provenance.ReadSource.live,
  freshness: provenance.CacheFreshness.notApplicable,
  observedAt: DateTime.utc(2026, 9, 26, 8),
  coverage: provenance.ReadCoverage.complete,
);

class _FakeNewsRead implements ThuKitNewsRead {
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
      thuKitNewsReadProvider.overrideWith((ref) async => read),
    ],
  );
  addTearDown(container.dispose);
  return container;
}

void main() {
  test('the news feed starts fresh-cached and refreshes live', () async {
    final read = _FakeNewsRead();
    final container = _containerFor(read);

    final loaded = await container.read(thuKitNewsFeedProvider.future);
    expect(loaded.data.page, 1);
    expect(loaded.data.articles, isEmpty);
    expect(read.articleCalls, [
      (page: 1, pageSize: 20, policy: provenance.ReadPolicy.preferFreshCache),
    ]);

    await container.read(thuKitNewsFeedProvider.notifier).refresh();
    expect(
      read.articleCalls.last,
      (page: 1, pageSize: 20, policy: provenance.ReadPolicy.refresh),
    );
  });

  test('a news session failure maps through the shared code table', () async {
    final read = _FakeNewsRead();
    read.failureFor = (operation) => operation == 'articles'
        ? const ThuKitFailure(service: 'news', code: 'session_expired')
        : null;
    final container = _containerFor(read);

    Object? thrown;
    try {
      await container.read(thuKitNewsFeedProvider.future);
    } on Object catch (error) {
      thrown = error;
    }
    expect(thrown, isA<ThuKitFailure>());
    expect(newsFailureMessage(thrown!), '登录会话已过期，请重新登录');
  });

  test('a non-structured news failure keeps the generic page message', () {
    expect(newsFailureMessage(StateError('raw detail')), '信息门户读取失败，请稍后重试');
  });

  test('catalog, favorites and subscriptions read through the same seam',
      () async {
    final read = _FakeNewsRead();
    final container = _containerFor(read);

    final seam = await container.read(thuKitNewsReadProvider.future);
    final catalog = await seam.catalog();
    expect(catalog.data.channelCoverage, sdk.NewsCatalogCoverage.complete);
    expect(read.catalogReads, 1);

    final favorites = await seam.favorites();
    expect(favorites.data.articles, isEmpty);
    final subscriptions = await seam.subscriptions();
    expect(subscriptions.data.rules, isEmpty);
  });


  test(
    'ThuKitNewsActions provider wires favorites, subscriptions, likes, and attachments',
    () async {
      final actions = _FakeNewsActions();
      final container = ProviderContainer(
        overrides: [
          thuKitNewsActionsProvider.overrideWith((ref) async => actions),
        ],
      );
      addTearDown(container.dispose);

      final resolved = await container.read(thuKitNewsActionsProvider.future);
      expect(await resolved.newsIsLike('xxid-42'), isFalse);
      await resolved.setNewsLike('xxid-42', liked: true);
      expect(await resolved.newsIsLike('xxid-42'), isTrue);

      await resolved.addSubscription(keyword: '奖学金');
      expect(actions.addedKeywords, ['奖学金']);

      final file = await resolved.downloadNewsAttachment('file-99');
      expect(actions.downloadedFileIds, ['file-99']);
      expect(file.filename, 'notice_file-99.pdf');
      expect(file.bytes, isNotEmpty);
    },
  );

  test(
    'news feed emits info sync on refresh without looping and reloads on external info sync',
    () async {
      final read = _FakeNewsRead();
      final container = _containerFor(read);

      final sub = container.listen(thuKitNewsFeedProvider, (_, _) {});
      addTearDown(sub.close);

      await container.read(thuKitNewsFeedProvider.future);
      expect(read.articleCalls.length, 1);

      final revBefore = ServiceDataSyncBus.instance.revisionOf('info');
      await container.read(thuKitNewsFeedProvider.notifier).refresh();
      await Future<void>.delayed(Duration.zero);

      expect(ServiceDataSyncBus.instance.revisionOf('info'), revBefore + 1);
      expect(read.articleCalls.length, 2);

      // External update (e.g. homepage INFO card refresh) invalidates the controller.
      ServiceDataSyncBus.instance.notifyUpdated('info');
      await container.read(thuKitNewsFeedProvider.future);
      expect(read.articleCalls.length, 3);
    },
  );
}


class _FakeNewsActions implements ThuKitNewsActions {
  final List<String> addedKeywords = [];
  final Map<String, bool> likes = {};
  final List<String> downloadedFileIds = [];

  @override
  Future<void> addFavorite(sdk.NewsArticleReference reference) async {}

  @override
  Future<void> removeFavorite(sdk.NewsArticleReference reference) async {}

  @override
  Future<void> addSubscription({
    sdk.NewsChannelReference? channel,
    sdk.NewsSourceReference? source,
    String? keyword,
  }) async {
    if (keyword != null) addedKeywords.add(keyword);
  }

  @override
  Future<void> removeSubscription(
    sdk.NewsSubscriptionReference reference,
  ) async {}

  @override
  Future<bool> newsIsLike(String xxid) async => likes[xxid] ?? false;

  @override
  Future<void> setNewsLike(String xxid, {required bool liked}) async {
    likes[xxid] = liked;
  }

  @override
  Future<info_sdk.InfoDownloadedFile> downloadNewsAttachment(
    String fileId,
  ) async {
    downloadedFileIds.add(fileId);
    return info_sdk.InfoDownloadedFile(
      filename: 'notice_$fileId.pdf',
      contentType: 'application/pdf',
      bytes: Uint8List.fromList([0x25, 0x50, 0x44, 0x46]),
    );
  }
}
