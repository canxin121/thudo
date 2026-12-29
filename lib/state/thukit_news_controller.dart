import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'swr_async_value.dart';
import 'package:thukit/core.dart' show ThuKitClient;
import 'package:thukit/info_portal.dart' as info_sdk;
import 'package:thukit/news.dart' as sdk;
import 'package:thukit/read.dart' as provenance;

import '../core/service_data_sync.dart';
import '../data/thukit_failure.dart';
import '../data/thukit_news_read.dart';
import 'thukit_client_provider.dart';

/// The app-scope INFO news reader. It resolves to the one Client created by
/// [thuKitClientProvider]; offline tests override this provider with a
/// deterministic fake. Until the production route switches, the legacy news
/// repository remains the only live path.
final thuKitNewsReadProvider = FutureProvider<ThuKitNewsRead>((
  ref,
) async {
  final client = await ref.watch(thuKitClientProvider.future);
  return ClientNewsRead(client);
});

/// Message mapping for INFO news failures shown to the user. Only the SDK's
/// structured error or the generic fallback may be rendered.
String newsFailureMessage(Object error) => switch (error) {
  ThuKitFailure failure => thuKitErrorMessage(failure),
  _ => '信息门户读取失败，请稍后重试',
};

const _initialPolicy = provenance.ReadPolicy.preferFreshCache;
const _refreshPolicy = provenance.ReadPolicy.refresh;

/// The default (unfiltered) first page of the INFO feed. Filtered list
/// reads, search, article details, favorites and subscriptions are one-shot
/// flows that call [ThuKitNewsRead] through the same provider at the
/// cutover, so the never-ending feed keeps a single refreshable state.
final thuKitNewsFeedProvider =
    AsyncNotifierProvider.autoDispose<
      ThuKitNewsFeedController,
      provenance.ReadResult<sdk.NewsPage>
    >(ThuKitNewsFeedController.new, retry: (_, _) => null);

class ThuKitNewsFeedController
    extends AsyncNotifier<provenance.ReadResult<sdk.NewsPage>> {
  static const _syncServiceId = 'info';

  Future<void>? _refresh;
  int _generation = 0;
  int _lastSyncRevision = 0;
  bool _notifyingSync = false;

  @override
  Future<provenance.ReadResult<sdk.NewsPage>> build() async {
    final generation = ++_generation;
    _refresh = null;
    _lastSyncRevision = ServiceDataSyncBus.instance.revisionOf(_syncServiceId);
    var lastResetGen = ServiceDataSyncBus.instance.resetGeneration;
    void handleSync() {
      if (!ref.mounted || generation != _generation || _notifyingSync) return;
      final nextRevision = ServiceDataSyncBus.instance.revisionOf(
        _syncServiceId,
      );
      final nextResetGen = ServiceDataSyncBus.instance.resetGeneration;
      if (nextRevision == _lastSyncRevision && nextResetGen == lastResetGen) {
        return;
      }
      _lastSyncRevision = nextRevision;
      lastResetGen = nextResetGen;
      ref.invalidateSelf();
    }

    ServiceDataSyncBus.instance.addListener(handleSync);
    ref.onDispose(() {
      _generation++;
      ServiceDataSyncBus.instance.removeListener(handleSync);
    });
    final read = await ref.watch(thuKitNewsReadProvider.future);
    final result = await loadSwrReadResult(
      readCacheOnly: () => read.articles(
        page: 1,
        policy: provenance.ReadPolicy.cacheOnly,
      ),
      readPreferFresh: () => read.articles(page: 1, policy: _initialPolicy),
      scheduleBackgroundRefresh: () => scheduleSwrBackgroundRefresh(
        ref,
        isCurrent: () => generation == _generation,
        run: refresh,
      ),
    );
    if (!ref.mounted || generation != _generation) {
      throw StateError('信息列表会话已改变');
    }
    return result;
  }

  void _notifySyncUpdated() {
    _notifyingSync = true;
    try {
      ServiceDataSyncBus.instance.notifyUpdated(_syncServiceId);
    } finally {
      _lastSyncRevision = ServiceDataSyncBus.instance.revisionOf(
        _syncServiceId,
      );
      _notifyingSync = false;
    }
  }

  Future<void> refresh() {
    if (_refresh != null) return _refresh!;
    if (state.isLoading) return Future<void>.value();
    final generation = _generation;
    final requestedPage = state.value?.data.page ?? 1;
    state = state.toSwrLoading();
    return _refresh = () async {
      try {
        final read = await ref.read(thuKitNewsReadProvider.future);
        if (!ref.mounted || generation != _generation) return;
        final result = await read.articles(
          page: requestedPage,
          policy: _refreshPolicy,
        );
        if (ref.mounted && generation == _generation) {
          state = AsyncData(result);
          _notifySyncUpdated();
        }
      } on Object catch (error, stack) {
        if (ref.mounted && generation == _generation) {
          state = state.toSwrError(error, stack);
        }
      } finally {
        if (generation == _generation) _refresh = null;
      }
    }();
  }
}

/// Write, like, and attachment download actions backed by
/// `package:thukit/news.dart` ([sdk.NewsClient]) and
/// `package:thukit/info_portal.dart` ([info_sdk.InfoPortalClient]).
abstract interface class ThuKitNewsActions {
  Future<void> addFavorite(sdk.NewsArticleReference reference);

  Future<void> removeFavorite(sdk.NewsArticleReference reference);

  Future<void> addSubscription({
    sdk.NewsChannelReference? channel,
    sdk.NewsSourceReference? source,
    String? keyword,
  });

  Future<void> removeSubscription(sdk.NewsSubscriptionReference reference);

  Future<bool> newsIsLike(String xxid);

  Future<void> setNewsLike(String xxid, {required bool liked});

  Future<info_sdk.InfoDownloadedFile> downloadNewsAttachment(String fileId);
}

/// Adapts the app-scope [ThuKitClient]'s news and info-portal endpoints to
/// [ThuKitNewsActions].
final class ClientNewsActions implements ThuKitNewsActions {
  const ClientNewsActions(this._client);

  final ThuKitClient _client;

  @override
  Future<void> addFavorite(sdk.NewsArticleReference reference) async {
    await ThuKitFailure.guard(() => _client.news.addFavorite(reference));
    ServiceDataSyncBus.instance.notifyUpdated('info');
  }

  @override
  Future<void> removeFavorite(sdk.NewsArticleReference reference) async {
    await ThuKitFailure.guard(() => _client.news.removeFavorite(reference));
    ServiceDataSyncBus.instance.notifyUpdated('info');
  }

  @override
  Future<void> addSubscription({
    sdk.NewsChannelReference? channel,
    sdk.NewsSourceReference? source,
    String? keyword,
  }) async {
    await ThuKitFailure.guard(
      () => _client.news.addSubscription(
        channel: channel,
        source: source,
        keyword: keyword,
      ),
    );
    ServiceDataSyncBus.instance.notifyUpdated('info');
  }

  @override
  Future<void> removeSubscription(
    sdk.NewsSubscriptionReference reference,
  ) async {
    await ThuKitFailure.guard(
      () => _client.news.removeSubscription(reference),
    );
    ServiceDataSyncBus.instance.notifyUpdated('info');
  }

  @override
  Future<bool> newsIsLike(String xxid) =>
      ThuKitFailure.guard(() => _client.infoPortal.newsIsLike(xxid));

  @override
  Future<void> setNewsLike(String xxid, {required bool liked}) =>
      ThuKitFailure.guard(
        () => _client.infoPortal.setNewsLike(xxid, liked: liked),
      );

  @override
  Future<info_sdk.InfoDownloadedFile> downloadNewsAttachment(String fileId) =>
      ThuKitFailure.guard(
        () => _client.infoPortal.downloadNewsAttachment(fileId),
      );
}

/// App-scope INFO news write/like/attachment action provider.
final thuKitNewsActionsProvider = FutureProvider<ThuKitNewsActions>((
  ref,
) async {
  final client = await ref.watch(thuKitClientProvider.future);
  return ClientNewsActions(client);
});

void _listenNewsSync(Ref ref) {
  var lastRevision = ServiceDataSyncBus.instance.revisionOf('info');
  var lastResetGen = ServiceDataSyncBus.instance.resetGeneration;
  void handleSync() {
    if (!ref.mounted) return;
    final nextRevision = ServiceDataSyncBus.instance.revisionOf('info');
    final nextResetGen = ServiceDataSyncBus.instance.resetGeneration;
    if (nextRevision == lastRevision && nextResetGen == lastResetGen) return;
    lastRevision = nextRevision;
    lastResetGen = nextResetGen;
    ref.invalidateSelf();
  }

  ServiceDataSyncBus.instance.addListener(handleSync);
  ref.onDispose(() => ServiceDataSyncBus.instance.removeListener(handleSync));
}

/// Channel and source catalog for subscription creation and filtering.
final thuKitNewsCatalogProvider =
    FutureProvider.autoDispose<provenance.ReadResult<sdk.NewsCatalog>>((
      ref,
    ) async {
      _listenNewsSync(ref);
      final read = await ref.watch(thuKitNewsReadProvider.future);
      return read.catalog();
    });

/// Saved favorite articles for the current account.
final thuKitNewsFavoritesProvider =
    FutureProvider.autoDispose<provenance.ReadResult<sdk.NewsFavorites>>((
      ref,
    ) async {
      _listenNewsSync(ref);
      final read = await ref.watch(thuKitNewsReadProvider.future);
      return read.favorites();
    });

/// Saved subscription rules for the current account.
final thuKitNewsSubscriptionsProvider =
    FutureProvider.autoDispose<provenance.ReadResult<sdk.NewsSubscriptions>>((
      ref,
    ) async {
      _listenNewsSync(ref);
      final read = await ref.watch(thuKitNewsReadProvider.future);
      return read.subscriptions();
    });
