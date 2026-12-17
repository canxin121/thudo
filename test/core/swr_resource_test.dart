import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:thudo/core/swr_resource.dart';
import 'package:thudo/data/thukit_failure.dart';

void main() {
  group('SwrState getters and freshnessLabel', () {
    test('reports hasData, isFromCache, and freshnessLabel accurately', () {
      final now = DateTime(2026, 12, 12, 12, 0);

      const initial = SwrState<String>.initial();
      expect(initial.hasData, isFalse);
      expect(initial.isFromCache, isFalse);
      expect(initial.freshnessLabel, isEmpty);

      final liveJustNow = SwrState<String>(
        data: 'live-data',
        metadata: SwrMetadata(
          source: SwrDataSource.live,
          observedAt: now.subtract(const Duration(seconds: 20)),
        ),
      );
      expect(liveJustNow.hasData, isTrue);
      expect(liveJustNow.isFromCache, isFalse);
      expect(liveJustNow.formatFreshnessLabel(now: now), '刚刚更新');

      final cached5Min = SwrState<String>(
        data: 'cached-data',
        metadata: SwrMetadata(
          source: SwrDataSource.persistentCache,
          observedAt: now.subtract(const Duration(minutes: 5)),
          isStale: true,
        ),
      );
      expect(cached5Min.hasData, isTrue);
      expect(cached5Min.isFromCache, isTrue);
      expect(cached5Min.formatFreshnessLabel(now: now), '5 分钟前（缓存）');

      final memory2Hours = SwrState<String>(
        data: 'mem-data',
        metadata: SwrMetadata(
          source: SwrDataSource.memoryCache,
          observedAt: now.subtract(const Duration(hours: 2)),
          isStale: true,
        ),
      );
      expect(memory2Hours.isFromCache, isTrue);
      expect(memory2Hours.formatFreshnessLabel(now: now), '2 小时前（缓存）');

      final cached3Days = SwrState<String>(
        data: 'old-data',
        metadata: SwrMetadata(
          source: SwrDataSource.persistentCache,
          observedAt: now.subtract(const Duration(days: 3)),
          isStale: true,
        ),
      );
      expect(cached3Days.formatFreshnessLabel(now: now), '3 天前（缓存）');
    });
  });

  group('SwrController', () {
    test('cache hit emits instant data then live refresh updates cleanly',
        () async {
      final cacheTime = DateTime(2026, 12, 12, 11, 55);
      final liveTime = DateTime(2026, 12, 12, 12, 0);
      final liveCompleter = Completer<SwrPayload<String>>();

      final controller = SwrController<String>(
        loadCache: () async => SwrPayload.persistentCache(
          'cached-courses',
          observedAt: cacheTime,
        ),
        fetchLive: () => liveCompleter.future,
      );
      addTearDown(controller.dispose);

      final states = <SwrState<String>>[];
      controller.addListener(() => states.add(controller.state));

      final loadFuture = controller.load();
      await Future<void>.delayed(Duration.zero);

      // Phase 1: Cache emitted immediately while live fetch is still in flight.
      expect(controller.state.hasData, isTrue);
      expect(controller.state.data, 'cached-courses');
      expect(controller.state.isFromCache, isTrue);
      expect(controller.state.isInitialLoading, isFalse);
      expect(controller.state.isRefreshing, isTrue);
      expect(controller.state.error, isNull);
      expect(controller.state.refreshError, isNull);

      // Phase 2: Live refresh succeeds and replaces data.
      liveCompleter.complete(
        SwrPayload.live('live-courses', observedAt: liveTime),
      );
      await loadFuture;

      expect(controller.state.hasData, isTrue);
      expect(controller.state.data, 'live-courses');
      expect(controller.state.isFromCache, isFalse);
      expect(controller.state.metadata?.source, SwrDataSource.live);
      expect(controller.state.metadata?.isStale, isFalse);
      expect(controller.state.isInitialLoading, isFalse);
      expect(controller.state.isRefreshing, isFalse);
      expect(controller.state.error, isNull);
      expect(controller.state.refreshError, isNull);
      expect(states.length, 3);
    });

    test('cache hit with failed live refresh keeps cached data and sets refreshError',
        () async {
      final liveCompleter = Completer<SwrPayload<String>>();
      final controller = SwrController<String>(
        loadCache: () async => SwrPayload.memoryCache(
          'cached-balance',
          observedAt: DateTime(2026, 12, 12, 11, 50),
        ),
        fetchLive: () => liveCompleter.future,
      );
      addTearDown(controller.dispose);

      final loadFuture = controller.load();
      await Future<void>.delayed(Duration.zero);

      expect(controller.state.data, 'cached-balance');
      expect(controller.state.isRefreshing, isTrue);

      final thrown = Exception('network timeout');
      liveCompleter.completeError(thrown);
      await loadFuture;

      expect(controller.state.hasData, isTrue);
      expect(controller.state.data, 'cached-balance');
      expect(controller.state.isFromCache, isTrue);
      expect(controller.state.isInitialLoading, isFalse);
      expect(controller.state.isRefreshing, isFalse);
      expect(controller.state.error, isNull);
      expect(controller.state.errorObject, isNull);
      expect(controller.state.refreshError, '操作未完成，请稍后重试');
      expect(controller.state.refreshErrorObject, same(thrown));

      controller.dismissRefreshError();
      expect(controller.state.refreshError, isNull);
      expect(controller.state.refreshErrorObject, isNull);
      expect(controller.state.data, 'cached-balance');
    });

    test('cache miss enters isInitialLoading then populates data on live success',
        () async {
      final liveCompleter = Completer<SwrPayload<int>>();
      final controller = SwrController<int>(
        loadCache: () async => null,
        fetchLive: () => liveCompleter.future,
      );
      addTearDown(controller.dispose);

      final loadFuture = controller.load();
      await Future<void>.delayed(Duration.zero);

      expect(controller.state.hasData, isFalse);
      expect(controller.state.isInitialLoading, isTrue);
      expect(controller.state.isRefreshing, isFalse);
      expect(controller.state.error, isNull);

      liveCompleter.complete(SwrPayload.live(42));
      await loadFuture;

      expect(controller.state.hasData, isTrue);
      expect(controller.state.data, 42);
      expect(controller.state.isInitialLoading, isFalse);
      expect(controller.state.isRefreshing, isFalse);
      expect(controller.state.error, isNull);
      expect(controller.state.refreshError, isNull);
    });

    test('cache miss with live failure populates blocking error', () async {
      final thrown = StateError('server 503');
      final controller = SwrController<String>(
        loadCache: () async => null,
        fetchLive: () async => throw thrown,
      );
      addTearDown(controller.dispose);

      await controller.load();

      expect(controller.state.hasData, isFalse);
      expect(controller.state.data, isNull);
      expect(controller.state.isInitialLoading, isFalse);
      expect(controller.state.isRefreshing, isFalse);
      expect(controller.state.error, '操作未完成，请稍后重试');
      expect(controller.state.errorObject, same(thrown));
      expect(controller.state.refreshError, isNull);
      expect(controller.state.refreshErrorObject, isNull);
    });

    test('defaults formatError to thuKitErrorMessage for ThuKitFailure', () async {
      const failure = ThuKitFailure(
        service: 'identity',
        code: 'session_expired',
      );
      final controller = SwrController<String>(
        loadCache: () async => null,
        fetchLive: () async => throw failure,
      );
      addTearDown(controller.dispose);

      await controller.load();

      expect(controller.state.error, thuKitErrorMessage(failure));
      expect(controller.state.errorObject, same(failure));
    });

    test('concurrent refresh generation guard ignores earlier slow responses',
        () async {
      final firstCompleter = Completer<SwrPayload<String>>();
      final secondCompleter = Completer<SwrPayload<String>>();
      var callCount = 0;

      final controller = SwrController<String>(
        loadCache: () async => SwrPayload.persistentCache('initial-cache'),
        fetchLive: () {
          callCount++;
          if (callCount == 1) return firstCompleter.future;
          return secondCompleter.future;
        },
      );
      addTearDown(controller.dispose);

      // Start first load (hydrates cache, starts slow live fetch #1).
      final firstLoad = controller.load();
      await Future<void>.delayed(Duration.zero);
      expect(controller.state.data, 'initial-cache');
      expect(controller.state.isRefreshing, isTrue);

      // Trigger a newer refresh (#2) before #1 completes.
      final secondRefresh = controller.refresh();
      expect(controller.state.data, 'initial-cache');
      expect(controller.state.isRefreshing, isTrue);

      // Newer request #2 completes first.
      secondCompleter.complete(SwrPayload.live('fresh-v2'));
      await secondRefresh;

      expect(controller.state.data, 'fresh-v2');
      expect(controller.state.isRefreshing, isFalse);
      expect(controller.state.refreshError, isNull);

      // Earlier slow request #1 resolves later — must NOT overwrite fresh-v2.
      firstCompleter.complete(SwrPayload.live('stale-v1'));
      await firstLoad;

      expect(controller.state.data, 'fresh-v2');
      expect(controller.state.isRefreshing, isFalse);
      expect(controller.state.refreshError, isNull);
    });

    test('concurrent refresh generation guard ignores earlier slow errors',
        () async {
      final firstCompleter = Completer<SwrPayload<String>>();
      final secondCompleter = Completer<SwrPayload<String>>();
      var callCount = 0;

      final controller = SwrController<String>(
        loadCache: () async => null,
        fetchLive: () {
          callCount++;
          if (callCount == 1) return firstCompleter.future;
          return secondCompleter.future;
        },
      );
      addTearDown(controller.dispose);

      final firstRefresh = controller.refresh();
      final secondRefresh = controller.refresh();

      secondCompleter.complete(SwrPayload.live('good-data'));
      await secondRefresh;

      firstCompleter.completeError(Exception('late failure'));
      await firstRefresh;

      expect(controller.state.data, 'good-data');
      expect(controller.state.error, isNull);
      expect(controller.state.refreshError, isNull);
    });

    test('dispose safety: in-flight cache and live futures do not throw',
        () async {
      final cacheCompleter = Completer<SwrPayload<String>?>();
      final liveCompleter = Completer<SwrPayload<String>>();

      final controller1 = SwrController<String>(
        loadCache: () => cacheCompleter.future,
        fetchLive: () async => SwrPayload.live('never-used'),
      );

      final loadFuture1 = controller1.load();
      controller1.dispose();
      expect(controller1.isDisposed, isTrue);

      cacheCompleter.complete(SwrPayload.memoryCache('late-cache'));
      await expectLater(loadFuture1, completes);

      final controller2 = SwrController<String>(
        loadCache: () async => SwrPayload.memoryCache('cached'),
        fetchLive: () => liveCompleter.future,
      );

      final loadFuture2 = controller2.load();
      await Future<void>.delayed(Duration.zero);
      controller2.dispose();

      liveCompleter.completeError(Exception('late error after dispose'));
      await expectLater(loadFuture2, completes);
    });
  });

  group('SwrStatusBanner', () {
    testWidgets('shows refreshing spinner while keeping cached content visible',
        (tester) async {
      final now = DateTime(2026, 12, 12, 12, 0);
      final state = SwrState<String>(
        data: 'cached-item',
        metadata: SwrMetadata(
          source: SwrDataSource.persistentCache,
          observedAt: now.subtract(const Duration(minutes: 5)),
          isStale: true,
        ),
        isRefreshing: true,
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Column(
              children: [
                SwrStatusBanner<String>(state: state, now: now),
                Text(state.data!),
              ],
            ),
          ),
        ),
      );

      expect(find.text('正在刷新…'), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expect(find.text('上次更新于 5 分钟前（缓存）'), findsOneWidget);
      expect(find.text('cached-item'), findsOneWidget);
    });

    testWidgets('shows cache badge when idle with cached data', (tester) async {
      final now = DateTime(2026, 12, 12, 12, 0);
      final state = SwrState<String>(
        data: 'cached-item',
        metadata: SwrMetadata(
          source: SwrDataSource.persistentCache,
          observedAt: now.subtract(const Duration(minutes: 10)),
          isStale: true,
        ),
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SwrStatusBanner<String>(state: state, now: now),
          ),
        ),
      );

      expect(find.text('上次更新于 10 分钟前（缓存）'), findsOneWidget);
    });

    testWidgets('shows retryable and dismissible error strip on refreshError',
        (tester) async {
      var retried = false;
      var dismissed = false;
      final state = SwrState<String>(
        data: 'cached-item',
        metadata: const SwrMetadata(
          source: SwrDataSource.persistentCache,
          isStale: true,
        ),
        refreshError: '网络不可用',
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Column(
              children: [
                SwrStatusBanner<String>(
                  state: state,
                  onRetry: () => retried = true,
                  onDismissError: () => dismissed = true,
                ),
                Text(state.data!),
              ],
            ),
          ),
        ),
      );

      expect(find.text('刷新失败：网络不可用'), findsOneWidget);
      expect(find.text('cached-item'), findsOneWidget);

      await tester.tap(find.text('重试'));
      expect(retried, isTrue);

      await tester.tap(find.byIcon(Icons.close_rounded));
      await tester.pump(const Duration(milliseconds: 150));
      expect(dismissed, isTrue);
    });

    testWidgets('renders nothing when data is freshly live', (tester) async {
      final state = SwrState<String>(
        data: 'live-item',
        metadata: SwrMetadata(
          source: SwrDataSource.live,
          observedAt: DateTime(2026, 12, 12, 12, 0),
        ),
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SwrStatusBanner<String>(state: state),
          ),
        ),
      );

      expect(find.byType(SizedBox), findsOneWidget);
      expect(find.text('正在刷新…'), findsNothing);
    });

    test(
      'SwrController skips live fetch when shouldRevalidate returns false, but manual refresh still runs live',
      () async {
        var liveCalls = 0;
        final controller = SwrController<String>(
          loadCache: () async => SwrPayload.persistentCache(
            'fresh-cached',
            observedAt: DateTime.now(),
            isStale: false,
          ),
          shouldRevalidate: (cached) => cached.metadata.isStale,
          fetchLive: () async {
            liveCalls++;
            return SwrPayload.live('fresh-live');
          },
        );
        addTearDown(controller.dispose);

        await controller.load();
        expect(controller.state.data, 'fresh-cached');
        expect(controller.state.isRefreshing, isFalse);
        expect(liveCalls, 0);

        await controller.refresh();
        expect(controller.state.data, 'fresh-live');
        expect(controller.state.isRefreshing, isFalse);
        expect(liveCalls, 1);
      },
    );
  });
}
