import 'dart:async';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:thudo/data/runtime_lifecycle.dart';
import 'package:thudo/data/experience_preferences.dart';
import 'package:thudo/features/overview/overview_data.dart';
import 'package:thudo/features/overview/overview_page.dart';
import 'package:thudo/features/overview/widgets/overview_navigation.dart';
import 'package:thudo/features/overview/widgets/service_glance_preview.dart';
import 'package:thudo/features/services/service_models.dart';
import 'package:thudo/features/services/service_workspace_page.dart';
import 'package:thudo/features/services/widgets/service_action_views.dart';
import 'request_audit_regressions_test.dart' as fixtures;

void main() {
  testWidgets(
    'experience request audit cancelled fallback prefetch is retried after returning home',
    (tester) async {
      var calls = 0;
      await tester.pumpWidget(
        fixtures.host(
          OverviewPage(
            data: const OverviewData(source: OverviewSource.live),
            preferences: const DashboardPreferences(
              pinnedServices: ['library'],
            ),
            schedulePageBuilder: (_) => const Text('schedule fixture'),
            onPrefetch: () async {
              calls++;
              if (calls == 1) {
                throw RuntimeOperationCancelled(
                  RuntimeCancellationReason.hiddenPrefetch,
                );
              }
            },
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 250));
      expect(calls, 1);
      tester
          .widget<OverviewNavigationRail>(
            find.byType(OverviewNavigationRail),
          )
          .onSelected(1);
      await tester.pump();
      tester
          .widget<OverviewNavigationRail>(
            find.byType(OverviewNavigationRail),
          )
          .onSelected(0);
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pump();
      expect(calls, 2);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'experience request audit foreground signal does not replay a previously failed reader',
    (tester) async {
      var reads = 0;
      const service = ServiceItem(
        id: 'learn',
        title: '网络学堂',
        category: ServiceCategory.academics,
        status: ServiceStatus.available,
        availability: 'available',
        capabilities: ['read_courses'],
      );
      await tester.pumpWidget(
        fixtures.host(
          ServiceWorkspacePage(
            serviceId: 'learn',
            embedded: true,
            loadCatalog: () async => [service],
            connect: (_) async {},
            buildFeature: (_, _, _, _, _) => ServiceActionDialog<String>(
              title: '课程',
              load: () async {
                reads++;
                throw StateError('actual fixture failure');
              },
              contentBuilder: (_, text) => Text(text),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(reads, 1);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'experience request audit retained visible reader updates after foreground without remounting',
    (tester) async {
      var reads = 0;
      const service = ServiceItem(
        id: 'learn',
        title: '网络学堂',
        category: ServiceCategory.academics,
        status: ServiceStatus.available,
        availability: 'available',
        capabilities: ['read_courses'],
      );
      await tester.pumpWidget(
        fixtures.host(
          ServiceWorkspacePage(
            serviceId: 'learn',
            embedded: true,
            loadCatalog: () async => [service],
            connect: (_) async {},
            buildFeature: (_, _, _, _, _) => ServiceActionDialog<String>(
              title: '课程',
              load: () async => '结果 ${++reads}',
              contentBuilder: (_, text) => Text(text),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(reads, 1);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(reads, 2);
      expect(find.text('结果 2'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    },
  );

  test(
    'experience request audit shared read survives one page closing',
    () async {
      final queue = RuntimeOperationLifecycle(
        readStatus: () async => fixtures.status(),
      );
      addTearDown(queue.dispose);
      final blocker = Completer<void>();
      final running = queue.run(() => blocker.future);
      await Future<void>.delayed(Duration.zero);
      final a = RuntimeReadScope();
      final b = RuntimeReadScope();
      var calls = 0;
      final first = a.run(
        () => queue.run(() async {
          calls++;
          return 7;
        }, coalesceKey: 'shared'),
      );
      final second = b.run(
        () => queue.run(() async => 99, coalesceKey: 'shared'),
      );
      a.dispose();
      blocker.complete();
      await running;
      expect(await first, 7);
      expect(await second, 7);
      expect(calls, 1);
      b.dispose();
    },
  );

  test(
    'experience request audit last reader cancellation drops only the queued operation',
    () async {
      final queue = RuntimeOperationLifecycle(
        readStatus: () async => fixtures.status(),
      );
      addTearDown(queue.dispose);
      final blocker = Completer<void>();
      final running = queue.run(() => blocker.future);
      await Future<void>.delayed(Duration.zero);
      final scope = RuntimeReadScope();
      var calls = 0;
      final pending = scope.run(
        () => queue.run(() async {
          calls++;
          return 7;
        }, coalesceKey: 'orphan'),
      );
      final rejected = expectLater(
        pending,
        throwsA(isA<RuntimeOperationCancelled>()),
      );
      scope.dispose();
      await rejected;
      blocker.complete();
      await running;
      expect(calls, 0);
      expect(await queue.run(() async => 8, coalesceKey: 'orphan'), 8);
    },
  );

  test(
    'experience request audit active reader is not preempted when its page closes',
    () async {
      final queue = RuntimeOperationLifecycle(
        readStatus: () async => fixtures.status(),
      );
      addTearDown(queue.dispose);
      final scope = RuntimeReadScope();
      final active = Completer<int>();
      final pending = scope.run(
        () => queue.run(() => active.future, coalesceKey: 'active'),
      );
      await Future<void>.delayed(Duration.zero);
      scope.dispose();
      var followingCalls = 0;
      final following = queue.run(() async {
        followingCalls++;
        return 8;
      });
      await Future<void>.delayed(Duration.zero);
      expect(followingCalls, 0);
      active.complete(7);
      expect(await pending, 7);
      expect(await following, 8);
    },
  );

  test(
    'experience request audit unscoped shared consumer retains a queued read',
    () async {
      final queue = RuntimeOperationLifecycle(
        readStatus: () async => fixtures.status(),
      );
      addTearDown(queue.dispose);
      final blocker = Completer<void>();
      final running = queue.run(() => blocker.future);
      await Future<void>.delayed(Duration.zero);
      final scope = RuntimeReadScope();
      final a = scope.run(
        () => queue.run(() async => 7, coalesceKey: 'unscoped'),
      );
      final b = queue.run(() async => 99, coalesceKey: 'unscoped');
      scope.dispose();
      blocker.complete();
      await running;
      expect(await a, 7);
      expect(await b, 7);
    },
  );

  test(
    'experience request audit page scope never cancels unkeyed mutations',
    () async {
      final queue = RuntimeOperationLifecycle(
        readStatus: () async => fixtures.status(),
      );
      addTearDown(queue.dispose);
      final blocker = Completer<void>();
      final running = queue.run(() => blocker.future);
      await Future<void>.delayed(Duration.zero);
      final scope = RuntimeReadScope();
      var writes = 0;
      final mutation = scope.run(
        () => queue.run(() async {
          writes++;
          return 'committed';
        }),
      );
      scope.dispose();
      blocker.complete();
      await running;
      expect(await mutation, 'committed');
      expect(writes, 1);
    },
  );

  test(
    'experience request audit late async preparation cannot enqueue after page disposal',
    () async {
      final queue = RuntimeOperationLifecycle(
        readStatus: () async => fixtures.status(),
      );
      addTearDown(queue.dispose);
      final scope = RuntimeReadScope();
      final prepare = Completer<void>();
      var calls = 0;
      final late = scope.run(() async {
        await prepare.future;
        return queue.run(() async {
          calls++;
          return 1;
        }, coalesceKey: 'late');
      });
      final rejected = expectLater(
        late,
        throwsA(isA<RuntimeOperationCancelled>()),
      );
      scope.dispose();
      prepare.complete();
      await rejected;
      expect(calls, 0);
    },
  );

  testWidgets(
    'experience request audit background stops preview timer and does not repeatedly retry failure',
    (tester) async {
      var calls = 0;
      await tester.pumpWidget(
        fixtures.host(
          Scaffold(
            body: ServiceGlancePreview(
              serviceId: 'campus_card',
              enabled: true,
              load: (_) async {
                calls++;
                throw StateError('actual fixture failure');
              },
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump();
      expect(calls, 1);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      await tester.pump(const Duration(minutes: 20));
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();
      await tester.pump(const Duration(minutes: 20));
      expect(calls, 1);
      expect(find.text('概况读取失败'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'experience preview retries an initial failure after a completed overview refresh',
    (tester) async {
      var calls = 0;
      Widget page(int refreshKey) => fixtures.host(
        Scaffold(
          body: ServiceGlancePreview(
            serviceId: 'campus_card',
            enabled: true,
            refreshKey: refreshKey,
            load: (_) async {
              calls++;
              if (calls == 1) throw StateError('temporary fixture failure');
              return fixtures.snapshot(calls);
            },
          ),
        ),
      );

      await tester.pumpWidget(page(1));
      await tester.pump();
      await tester.pump();
      expect(calls, 1);
      expect(find.text('概况读取失败'), findsOneWidget);

      await tester.pumpWidget(page(2));
      await tester.pump();
      await tester.pump();

      expect(calls, 2);
      expect(find.text('摘要 2'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'experience request audit disabled automatic refresh keeps preview idle',
    (tester) async {
      var calls = 0;
      await tester.pumpWidget(
        fixtures.host(
          Scaffold(
            body: ServiceGlancePreview(
              serviceId: 'campus_card',
              enabled: true,
              autoRefresh: false,
              load: (_) async => fixtures.snapshot(++calls),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump();
      await tester.pump(const Duration(minutes: 30));
      expect(calls, 1);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'experience request audit preview refresh token requests once without erasing content',
    (tester) async {
      var calls = 0;
      final refresh = Completer<dynamic>();
      Widget page(int token) => fixtures.host(
        Scaffold(
          body: ServiceGlancePreview(
            serviceId: 'campus_card',
            enabled: true,
            refreshKey: token,
            load: (_) async {
              calls++;
              return calls == 1 ? ServiceGlanceData(headline: '摘要 1', detail: '合成结果', source: 'live', status: 'ready', generatedAt: DateTime.now().toUtc().toIso8601String()) : await refresh.future;
            },
          ),
        ),
      );
      await tester.pumpWidget(page(1));
      await tester.pump();
      await tester.pump();
      await tester.pumpWidget(page(2));
      await tester.pump();
      expect(calls, 2);
      expect(find.text('摘要 1'), findsOneWidget);
      await tester.pumpWidget(page(2));
      await tester.pump();
      expect(calls, 2);
      refresh.complete(fixtures.snapshot(2));
      await tester.pump();
      await tester.pump();
      expect(find.text('摘要 2'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'experience request audit hidden successful preview does not periodically fetch',
    (tester) async {
      var calls = 0;
      Widget page(bool visible) => fixtures.host(
        Scaffold(
          body: TickerMode(
            enabled: visible,
            child: ServiceGlancePreview(
              serviceId: 'campus_card',
              enabled: true,
              load: (_) async => fixtures.snapshot(++calls),
            ),
          ),
        ),
      );
      await tester.pumpWidget(page(true));
      await tester.pump();
      await tester.pump();
      await tester.pumpWidget(page(false));
      await tester.pump(const Duration(minutes: 30));
      expect(calls, 1);
      await tester.pumpWidget(const SizedBox());
    },
  );
}
