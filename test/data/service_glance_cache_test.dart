import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:thudo/core/core.dart';
import 'package:thudo/core/refresh_policy.dart';
import 'package:thudo/core/service_data_sync.dart';
import 'package:thudo/data/experience_preferences.dart';
import 'package:thudo/data/thukit_failure.dart';
import 'package:thudo/features/services/widgets/service_state_views.dart'
    show requiresServiceSecondFactor;
import 'package:thudo/features/overview/widgets/service_glance_preview.dart';
import 'package:thudo/features/services/widgets/service_card.dart';

void main() {
  tearDown(() {
    ServiceDataSyncBus.instance.reset();
  });

  test('ServiceDataSyncBus tracks per-service revisions and notifies listeners', () {
    final bus = ServiceDataSyncBus();
    var notifications = 0;
    bus.addListener(() => notifications++);

    expect(bus.revisionOf('electricity'), 0);
    bus.notifyUpdated('   ');
    expect(notifications, 0);

    bus.notifyUpdated('electricity');
    expect(bus.revisionOf('electricity'), 1);
    expect(bus.revisionOf('campus_card'), 0);
    expect(notifications, 1);

    bus.notifyMany(['electricity', 'campus_card', '']);
    expect(bus.revisionOf('electricity'), 2);
    expect(bus.revisionOf('campus_card'), 1);
    expect(notifications, 2);

    expect(bus.resetGeneration, 0);
    bus.reset();
    expect(bus.revisionOf('electricity'), 0);
    expect(bus.revisionOf('campus_card'), 0);
    expect(bus.resetGeneration, 1);
    expect(notifications, 3);

    // Resetting an already empty bus still advances resetGeneration and
    // notifies listeners so mounted cards clear stale values on logout.
    bus.reset();
    expect(bus.resetGeneration, 2);
    expect(notifications, 4);
  });

  testWidgets(
    'ServiceGlancePreview re-peeks Rust cache immediately when ServiceDataSyncBus notifies while visible',
    (tester) async {
      final now = DateTime.now().toUtc();
      final coordinator = ServiceRefreshCoordinator(clock: () => now);
      var peekCalls = 0;
      var loadCalls = 0;
      var refreshCalls = 0;

      var rustCached = ServiceGlanceData(
        headline: '¥42.50',
        detail: '宿舍电费',
        source: 'cache',
        status: 'ready',
        generatedAt: now.toIso8601String(),
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: ThudoTheme.dark(),
          home: Scaffold(
            body: SizedBox(
              width: 320,
              child: ServiceCardHeaderContext(
                title: '电费',
                icon: Icons.bolt,
                accent: Colors.amber,
                compact: false,
                child: ServiceGlancePreview(
                  serviceId: 'electricity',
                  enabled: true,
                  refreshCoordinator: coordinator,
                  peek: (_) async {
                    peekCalls++;
                    return rustCached;
                  },
                  load: (_) async {
                    loadCalls++;
                    return rustCached;
                  },
                  refresh: (_) async {
                    refreshCalls++;
                    return rustCached;
                  },
                ),
              ),
            ),
          ),
        ),
      );

      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.text('¥42.50'), findsOneWidget);
      expect(peekCalls, 1);
      expect(loadCalls, 0);
      expect(refreshCalls, 0);

      // Unrelated service update does not trigger a re-peek.
      ServiceDataSyncBus.instance.notifyUpdated('campus_card');
      await tester.pump();
      expect(peekCalls, 1);

      // Detail page updates Rust cache and notifies sync bus.
      rustCached = ServiceGlanceData(
        headline: '¥142.50',
        detail: '宿舍电费',
        source: 'cache',
        status: 'ready',
        generatedAt: now.toIso8601String(),
      );
      ServiceDataSyncBus.instance.notifyUpdated('electricity');
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.text('¥142.50'), findsOneWidget);
      expect(peekCalls, 2);
      expect(loadCalls, 0);
      expect(refreshCalls, 0);
    },
  );

  testWidgets(
    'ServiceGlancePreview defers re-peek while obscured by a detail route and updates on return with zero network calls',
    (tester) async {
      final now = DateTime.now().toUtc();
      final coordinator = ServiceRefreshCoordinator(clock: () => now);
      final navigatorKey = GlobalKey<NavigatorState>();
      var peekCalls = 0;
      var loadCalls = 0;

      var rustCached = ServiceGlanceData(
        headline: '¥55.00',
        detail: '校园卡余额',
        source: 'cache',
        status: 'ready',
        generatedAt: now.toIso8601String(),
      );

      await tester.pumpWidget(
        MaterialApp(
          navigatorKey: navigatorKey,
          theme: ThudoTheme.dark(),
          home: Scaffold(
            body: SizedBox(
              width: 320,
              child: ServiceCardHeaderContext(
                title: '校园卡',
                icon: Icons.credit_card,
                accent: Colors.blue,
                compact: false,
                child: ServiceGlancePreview(
                  serviceId: 'campus_card',
                  enabled: true,
                  refreshCoordinator: coordinator,
                  peek: (_) async {
                    peekCalls++;
                    return rustCached;
                  },
                  load: (_) async {
                    loadCalls++;
                    return rustCached;
                  },
                ),
              ),
            ),
          ),
        ),
      );

      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.text('¥55.00'), findsOneWidget);
      expect(peekCalls, 1);
      expect(loadCalls, 0);

      // Push detail route so homepage card becomes non-current.
      navigatorKey.currentState!.push<void>(
        MaterialPageRoute<void>(
          builder: (_) => const Scaffold(body: Text('Campus Card Detail')),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Campus Card Detail'), findsOneWidget);

      // Detail page refreshes Rust cache and fires sync bus while hidden.
      rustCached = ServiceGlanceData(
        headline: '¥155.00',
        detail: '校园卡余额',
        source: 'cache',
        status: 'ready',
        generatedAt: now.toIso8601String(),
      );
      ServiceDataSyncBus.instance.notifyUpdated('campus_card');
      await tester.pump();
      expect(peekCalls, 1);

      // Pop back to homepage -> card re-peeks immediately with 0 network loads.
      navigatorKey.currentState!.pop();
      await tester.pumpAndSettle();

      expect(find.text('¥155.00'), findsOneWidget);
      expect(peekCalls, 2);
      expect(loadCalls, 0);
    },
  );

  testWidgets(
    'ServiceGlancePreview does not re-peek its own _load notification',
    (tester) async {
      final now = DateTime.utc(2026, 12, 15, 3, 0);
      final coordinator = ServiceRefreshCoordinator(clock: () => now);
      var peekCalls = 0;
      var loadCalls = 0;

      await tester.pumpWidget(
        MaterialApp(
          theme: ThudoTheme.dark(),
          home: Scaffold(
            body: SizedBox(
              width: 320,
              child: ServiceCardHeaderContext(
                title: '教务成绩',
                icon: Icons.school,
                accent: Colors.purple,
                compact: false,
                child: ServiceGlancePreview(
                  serviceId: 'registrar',
                  enabled: true,
                  refreshCoordinator: coordinator,
                  peek: (_) async {
                    peekCalls++;
                    return null;
                  },
                  load: (_) async {
                    loadCalls++;
                    ServiceDataSyncBus.instance.notifyUpdated('registrar');
                    return ServiceGlanceData(
                      headline: 'GPA 3.90 · 12 门',
                      detail: '本科成绩',
                      source: 'live',
                      status: 'ready',
                      generatedAt: now.toIso8601String(),
                    );
                  },
                ),
              ),
            ),
          ),
        ),
      );

      await tester.pump();
      await tester.pumpAndSettle();

      expect(find.text('GPA 3.90 · 12 门'), findsOneWidget);
      expect(loadCalls, 1);
      expect(peekCalls, 1);
    },
  );

  testWidgets(
    'ServiceGlancePreview renders stale cache immediately with red top-right badge and updates to fresh live pill',
    (tester) async {
      ServiceDataSyncBus.instance.reset();
      final liveCompleter = Completer<ServiceGlanceData>();
      final coordinator = ServiceRefreshCoordinator(
        clock: () => DateTime.utc(2026, 12, 15, 3, 0),
      );

      final staleCache = ServiceGlanceData(
        headline: '¥18.00',
        detail: '校园卡余额',
        source: 'cache',
        status: 'stale',
        generatedAt: DateTime.utc(2026, 12, 14, 17, 50).toIso8601String(),
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: ThudoTheme.dark(),
          home: Scaffold(
            body: SizedBox(
              width: 320,
              child: ServiceCardHeaderContext(
                title: '校园卡',
                icon: Icons.credit_card,
                accent: Colors.blue,
                compact: false,
                child: ServiceGlancePreview(
                  serviceId: 'campus_card',
                  enabled: true,
                  refreshCoordinator: coordinator,
                  peek: (_) async => staleCache,
                  load: (_) => liveCompleter.future,
                  refresh: (_) => liveCompleter.future,
                ),
              ),
            ),
          ),
        ),
      );

      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      // Cached headline renders immediately (no skeleton blocking it).
      expect(find.text('¥18.00'), findsOneWidget);
      expect(find.byType(ThudoGlanceCardSkeleton), findsNothing);

      // Top-right header tools contain a prominent red stale pill.
      final stalePillFinder = find.descendant(
        of: find.byType(ThudoCardHeaderTools),
        matching: find.byType(ThudoCardHeaderStatusPill),
      );
      expect(stalePillFinder, findsOneWidget);
      final stalePill = tester.widget<ThudoCardHeaderStatusPill>(stalePillFinder);
      expect(stalePill.isStale, isTrue);
      expect(stalePill.label, contains('过期'));

      // Complete live refresh -> pill turns non-stale live.
      liveCompleter.complete(
        ServiceGlanceData(
          headline: '¥68.00',
          detail: '校园卡余额',
          source: 'live',
          status: 'ready',
          generatedAt: DateTime.utc(2026, 12, 15, 3, 0).toIso8601String(),
        ),
      );
      await tester.pump(const Duration(seconds: 2));
      await tester.pumpAndSettle();

      expect(find.text('¥68.00'), findsOneWidget);
      final freshPill = tester.widget<ThudoCardHeaderStatusPill>(stalePillFinder);
      expect(freshPill.isStale, isFalse);
      expect(freshPill.label, contains('在线'));
    },
  );

  testWidgets(
    'ServiceGlancePreview revalidates a cached payload marked stale even when observedAt is within softTtl',
    (tester) async {
      final now = DateTime.utc(2026, 12, 15, 3, 0);
      final coordinator = ServiceRefreshCoordinator(clock: () => now);
      var refreshCalls = 0;

      // generatedAt is only 1 minute ago (well inside campus_card's softTtl),
      // yet Rust marked status == 'stale'. Revalidation must still run.
      final recentButStale = ServiceGlanceData(
        headline: '¥22.00',
        detail: '校园卡余额',
        source: 'cache',
        status: 'stale',
        generatedAt: now.subtract(const Duration(minutes: 1)).toIso8601String(),
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: ThudoTheme.dark(),
          home: Scaffold(
            body: SizedBox(
              width: 320,
              child: ServiceCardHeaderContext(
                title: '校园卡',
                icon: Icons.credit_card,
                accent: Colors.blue,
                compact: false,
                child: ServiceGlancePreview(
                  serviceId: 'campus_card',
                  enabled: true,
                  refreshCoordinator: coordinator,
                  load: (_) async => recentButStale,
                  refresh: (_) async {
                    refreshCalls++;
                    return ServiceGlanceData(
                      headline: '¥99.00',
                      detail: '校园卡余额',
                      source: 'live',
                      status: 'ready',
                      generatedAt: now.toIso8601String(),
                    );
                  },
                ),
              ),
            ),
          ),
        ),
      );

      await tester.pump();
      await tester.pump(const Duration(seconds: 2));
      await tester.pumpAndSettle();

      expect(refreshCalls, 1);
      expect(find.text('¥99.00'), findsOneWidget);
    },
  );

  testWidgets(
    'ServiceGlancePreview normalizes usereg zero-balance cache to traffic usage without warning pill',
    (tester) async {
      final now = DateTime.utc(2026, 12, 15, 8, 0);
      final coordinator = ServiceRefreshCoordinator(clock: () => now);

      // Legacy cached payload saved before removing balance-0 warnings.
      final legacyZeroBalance = ServiceGlanceData(
        headline: '余额 0.00',
        detail: '学生 · 已用 120.747G',
        source: 'cache',
        status: 'ready',
        generatedAt: now.toIso8601String(),
        visualSpec: const GlanceThresholdBarSpec(
          value: 0.0,
          maxValue: 50.0,
          warningThreshold: 10.0,
          isWarning: true,
        ),
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: ThudoTheme.dark(),
          home: Scaffold(
            body: SizedBox(
              width: 320,
              child: ServiceCardHeaderContext(
                title: '网络自助',
                icon: Icons.verified_user_outlined,
                accent: Colors.teal,
                compact: false,
                child: ServiceGlancePreview(
                  serviceId: 'usereg',
                  enabled: true,
                  refreshCoordinator: coordinator,
                  peek: (_) async => legacyZeroBalance,
                  load: (_) async => legacyZeroBalance,
                ),
              ),
            ),
          ),
        ),
      );

      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));

      expect(find.text('已用 120.75 GB'), findsOneWidget);
      expect(find.text('学生'), findsOneWidget);
      expect(find.text('校园网免费'), findsOneWidget);
      expect(find.textContaining('余额 0.00'), findsNothing);
      expect(find.text('预警'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'ServiceGlancePreview clears stale value when ServiceDataSyncBus resets and re-peek returns null',
    (tester) async {
      final now = DateTime.now().toUtc();
      final coordinator = ServiceRefreshCoordinator(clock: () => now);
      ServiceGlanceData? rustCached = ServiceGlanceData(
        headline: '¥88.00',
        detail: '校园卡余额',
        source: 'cache',
        status: 'ready',
        generatedAt: now.toIso8601String(),
      );
      final reloadCompleter = Completer<ServiceGlanceData>();
      var peekCalls = 0;

      await tester.pumpWidget(
        MaterialApp(
          theme: ThudoTheme.dark(),
          home: Scaffold(
            body: SizedBox(
              width: 320,
              child: ServiceCardHeaderContext(
                title: '校园卡',
                icon: Icons.credit_card,
                accent: Colors.blue,
                compact: false,
                child: ServiceGlancePreview(
                  serviceId: 'campus_card',
                  enabled: true,
                  refreshCoordinator: coordinator,
                  peek: (_) async {
                    peekCalls++;
                    return rustCached;
                  },
                  load: (_) => reloadCompleter.future,
                ),
              ),
            ),
          ),
        ),
      );

      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.text('¥88.00'), findsOneWidget);
      expect(peekCalls, 1);

      // Simulate logout / cache clear: Rust cache is empty and bus resets.
      rustCached = null;
      ServiceDataSyncBus.instance.reset();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(peekCalls, 2);
      expect(find.text('¥88.00'), findsNothing);
      expect(find.byType(ThudoGlanceCardSkeleton), findsOneWidget);

      reloadCompleter.complete(
        ServiceGlanceData(
          headline: '¥12.00',
          detail: '新账号校园卡',
          source: 'live',
          status: 'ready',
          generatedAt: now.toIso8601String(),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('¥12.00'), findsOneWidget);
    },
  );

  testWidgets(
    'ServiceGlancePreview surfaces 需要二次验证 instead of generic failure on interaction_required',
    (tester) async {
      final coordinator = ServiceRefreshCoordinator();
      expect(requiresServiceSecondFactor('需要完成当前验证步骤后重试'), isTrue);
      expect(requiresServiceSecondFactor('统一认证需要额外验证，请完成当前验证步骤'), isTrue);
      expect(requiresServiceSecondFactor('请先完成当前服务的二次认证'), isTrue);

      await tester.pumpWidget(
        MaterialApp(
          theme: ThudoTheme.light(),
          home: Scaffold(
            body: ServiceGlancePreview(
              serviceId: 'electricity',
              enabled: true,
              refreshCoordinator: coordinator,
              peek: (_) async => null,
              load: (_) async => throw const ThuKitFailure(
                service: 'electricity',
                code: 'interaction_required',
              ),
            ),
          ),
        ),
      );

      await tester.pumpAndSettle();
      expect(find.text('需要二次验证'), findsOneWidget);
      expect(find.text('概况读取失败'), findsNothing);
    },
  );

  testWidgets(
    'ServiceGlancePreview recovers a failed card when ServiceDataSyncBus resets after verification',
    (tester) async {
      final now = DateTime.now().toUtc();
      final coordinator = ServiceRefreshCoordinator(clock: () => now);
      var shouldFail = true;
      var loadCalls = 0;

      await tester.pumpWidget(
        MaterialApp(
          theme: ThudoTheme.light(),
          home: Scaffold(
            body: ServiceGlancePreview(
              serviceId: 'campus_card',
              enabled: true,
              refreshCoordinator: coordinator,
              peek: (_) async => null,
              load: (_) async {
                loadCalls++;
                if (shouldFail) {
                  throw const ThuKitFailure(
                    service: 'campus_card',
                    code: 'interaction_required',
                  );
                }
                return ServiceGlanceData(
                  headline: '¥123.45',
                  detail: '卡状态：正常',
                  source: 'live',
                  status: 'ok',
                  generatedAt: now.toIso8601String(),
                );
              },
            ),
          ),
        ),
      );

      await tester.pumpAndSettle();
      expect(loadCalls, 1);
      expect(find.text('需要二次验证'), findsOneWidget);

      // Verification completes and resets the sync bus; the failed card must
      // clear its failure state and reload automatically.
      shouldFail = false;
      ServiceDataSyncBus.instance.reset();
      await tester.pumpAndSettle();
      expect(loadCalls, 2);
      expect(find.text('¥123.45'), findsOneWidget);
      expect(find.text('需要二次验证'), findsNothing);
    },
  );

  testWidgets(
    'ServiceGlancePreview cold start with fresh cache renders without skeleton flash or redundant load/refresh on passive overview refreshKey updates',
    (tester) async {
      ServiceDataSyncBus.instance.reset();
      final now = DateTime.now().toUtc();
      final coordinator = ServiceRefreshCoordinator(clock: () => now);
      var peekCalls = 0;
      var loadCalls = 0;
      var refreshCalls = 0;

      final cachedData = ServiceGlanceData(
        headline: '9 门本学期课程',
        detail: '工程硕士数学',
        source: 'cache',
        status: 'ok',
        generatedAt: now.subtract(const Duration(minutes: 10)).toIso8601String(),
      );

      Widget buildTree({Object? refreshKey}) => MaterialApp(
        theme: ThudoTheme.dark(),
        home: Scaffold(
          body: SizedBox(
            width: 320,
            child: ServiceCardHeaderContext(
              title: '网络学堂',
              icon: Icons.school,
              accent: Colors.purple,
              compact: false,
              child: ServiceGlancePreview(
                serviceId: 'learn',
                enabled: true,
                useSharedProvider: false,
                refreshKey: refreshKey,
                refreshCoordinator: coordinator,
                peek: (_) async {
                  peekCalls++;
                  return cachedData;
                },
                load: (_) async {
                  loadCalls++;
                  return cachedData;
                },
                refresh: (_) async {
                  refreshCalls++;
                  return ServiceGlanceData(
                    headline: '10 门本学期课程',
                    detail: '工程硕士数学',
                    source: 'live',
                    status: 'ok',
                    generatedAt: now.toIso8601String(),
                  );
                },
              ),
            ),
          ),
        ),
      );

      // Frame 0: lock-free peek completes within microtask with zero skeleton flash.
      await tester.pumpWidget(buildTree(refreshKey: null));
      expect(find.byType(ThudoGlanceCardSkeleton), findsNothing);
      await tester.pumpAndSettle();

      expect(find.text('9 门本学期课程'), findsOneWidget);
      expect(peekCalls, 1);
      expect(loadCalls, 0);
      expect(refreshCalls, 0);

      // Passive overview timestamp transitions (null -> cachedAt -> liveAt) must
      // NOT trigger _loading spinner or redundant PreferFreshCache load calls.
      await tester.pumpWidget(
        buildTree(refreshKey: now.subtract(const Duration(minutes: 10))),
      );
      await tester.pump();
      expect(find.byKey(const ValueKey('glance-refresh-loading')), findsNothing);
      await tester.pumpAndSettle();

      await tester.pumpWidget(buildTree(refreshKey: now));
      await tester.pump();
      expect(find.byKey(const ValueKey('glance-refresh-loading')), findsNothing);
      await tester.pumpAndSettle();

      expect(peekCalls, 1);
      expect(loadCalls, 0);
      expect(refreshCalls, 0);
      expect(find.text('9 门本学期课程'), findsOneWidget);

      // Explicit manual refresh generation (int) MUST perform a real live refresh
      // instead of bouncing PreferFreshCache.
      await tester.pumpWidget(buildTree(refreshKey: 1));
      await tester.pumpAndSettle();
      expect(loadCalls, 0);
      expect(refreshCalls, 1);
      expect(find.text('10 门本学期课程'), findsOneWidget);
    },
  );

  testWidgets(
    'ServiceGlancePreview honors autoRefreshOnStartup=false even when cache age exceeds softTtl',
    (tester) async {
      ServiceDataSyncBus.instance.reset();
      final now = DateTime.now().toUtc();
      final coordinator = ServiceRefreshCoordinator(clock: () => now);
      var loadCalls = 0;
      var refreshCalls = 0;

      // library has softTtl=12h and autoRefreshOnStartup=false. Even at 24h old
      // with status='ok', reopening the app must keep displaying cache directly.
      final agedLibraryCache = ServiceGlanceData(
        headline: '余座 3000 / 3216',
        detail: '北馆 · 西馆',
        source: 'cache',
        status: 'ok',
        generatedAt: now.subtract(const Duration(hours: 24)).toIso8601String(),
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: ThudoTheme.dark(),
          home: Scaffold(
            body: SizedBox(
              width: 320,
              child: ServiceCardHeaderContext(
                title: '图书馆座位',
                icon: Icons.local_library,
                accent: Colors.brown,
                compact: false,
                child: ServiceGlancePreview(
                  serviceId: 'library',
                  enabled: true,
                  useSharedProvider: false,
                  refreshCoordinator: coordinator,
                  peek: (_) async => agedLibraryCache,
                  load: (_) async {
                    loadCalls++;
                    return agedLibraryCache;
                  },
                  refresh: (_) async {
                    refreshCalls++;
                    return agedLibraryCache;
                  },
                ),
              ),
            ),
          ),
        ),
      );

      await tester.pump();
      await tester.pump(const Duration(seconds: 3));
      await tester.pumpAndSettle();

      expect(find.text('余座 3000 / 3216'), findsOneWidget);
      expect(loadCalls, 0);
      expect(refreshCalls, 0);
    },
  );

  testWidgets(
    'ServiceGlancePreview triggers live refresh on explicit int refreshKey bump without bouncing fresh cache',
    (tester) async {
      ServiceDataSyncBus.instance.reset();
      final now = DateTime.now().toUtc();
      final coordinator = ServiceRefreshCoordinator(clock: () => now);
      final freshAt = now.subtract(const Duration(seconds: 45)).toIso8601String();
      var loadCalls = 0;
      var refreshCalls = 0;

      Widget buildCard(int generation) {
        return MaterialApp(
          theme: ThudoTheme.dark(),
          home: Scaffold(
            body: ServiceGlancePreview(
              serviceId: 'campus_card',
              enabled: true,
              autoRefresh: true,
              useSharedProvider: false,
              refreshCoordinator: coordinator,
              refreshKey: generation,
              peek: (_) async => ServiceGlanceData(
                headline: '¥88.00',
                detail: '校园卡余额',
                source: 'cache',
                status: 'ok',
                generatedAt: freshAt,
              ),
              load: (_) async {
                loadCalls++;
                return ServiceGlanceData(
                  headline: '¥88.00',
                  detail: '校园卡余额',
                  source: 'cache',
                  status: 'ok',
                  generatedAt: freshAt,
                );
              },
              refresh: (_) async {
                refreshCalls++;
                return ServiceGlanceData(
                  headline: '¥99.00',
                  detail: '校园卡余额',
                  source: 'live',
                  status: 'ok',
                  generatedAt: now.toIso8601String(),
                );
              },
            ),
          ),
        );
      }

      await tester.pumpWidget(buildCard(0));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 20));
      expect(find.text('¥88.00'), findsOneWidget);
      expect(loadCalls, 0);
      expect(refreshCalls, 0);

      // Explicit manual refresh generation bump forces live refresh.
      await tester.pumpWidget(buildCard(1));
      await tester.pumpAndSettle();
      expect(loadCalls, 0);
      expect(refreshCalls, 1);
      expect(find.text('¥99.00'), findsOneWidget);
    },
  );
}
