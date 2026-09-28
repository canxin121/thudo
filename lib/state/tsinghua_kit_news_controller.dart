import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tsinghua_kit/news.dart' as sdk;
import 'package:tsinghua_kit/read.dart' as provenance;

import '../data/tsinghua_kit_failure.dart';
import '../data/tsinghua_kit_news_read.dart';
import 'tsinghua_kit_client_provider.dart';

/// The app-scope INFO news reader. It resolves to the one Client created by
/// [tsinghuaKitClientProvider]; offline tests override this provider with a
/// deterministic fake. Until the production route switches, the legacy news
/// repository remains the only live path.
final tsinghuaKitNewsReadProvider = FutureProvider<TsinghuaKitNewsRead>((
  ref,
) async {
  final client = await ref.watch(tsinghuaKitClientProvider.future);
  return ClientNewsRead(client);
});

/// Message mapping for INFO news failures shown to the user. Only the SDK's
/// structured error or the generic fallback may be rendered.
String newsFailureMessage(Object error) => switch (error) {
  TsinghuaKitFailure failure => tsinghuaKitErrorMessage(failure),
  _ => '信息门户读取失败，请稍后重试',
};

const _initialPolicy = provenance.ReadPolicy.preferFreshCache;
const _refreshPolicy = provenance.ReadPolicy.refresh;

/// The default (unfiltered) first page of the INFO feed. Filtered list
/// reads, search, article details, favorites and subscriptions are one-shot
/// flows that call [TsinghuaKitNewsRead] through the same provider at the
/// cutover, so the never-ending feed keeps a single refreshable state.
final tsinghuaKitNewsFeedProvider =
    AsyncNotifierProvider.autoDispose<
      TsinghuaKitNewsFeedController,
      provenance.ReadResult<sdk.NewsPage>
    >(TsinghuaKitNewsFeedController.new, retry: (_, _) => null);

class TsinghuaKitNewsFeedController
    extends AsyncNotifier<provenance.ReadResult<sdk.NewsPage>> {
  Future<void>? _refresh;
  int _generation = 0;

  @override
  Future<provenance.ReadResult<sdk.NewsPage>> build() async {
    final generation = ++_generation;
    _refresh = null;
    ref.onDispose(() => _generation++);
    final read = await ref.watch(tsinghuaKitNewsReadProvider.future);
    final result = await read.articles(page: 1, policy: _initialPolicy);
    if (!ref.mounted || generation != _generation) {
      throw StateError('信息列表会话已改变');
    }
    return result;
  }

  Future<void> refresh() {
    if (_refresh != null) return _refresh!;
    if (state.isLoading) return Future<void>.value();
    final generation = _generation;
    final requestedPage = state.value?.data.page ?? 1;
    state = const AsyncLoading();
    return _refresh = () async {
      try {
        final read = await ref.read(tsinghuaKitNewsReadProvider.future);
        if (!ref.mounted || generation != _generation) return;
        final result = await read.articles(
          page: requestedPage,
          policy: _refreshPolicy,
        );
        if (ref.mounted && generation == _generation) {
          state = AsyncData(result);
        }
      } on Object catch (error, stack) {
        if (ref.mounted && generation == _generation) {
          state = AsyncError(error, stack);
        }
      } finally {
        if (generation == _generation) _refresh = null;
      }
    }();
  }
}
