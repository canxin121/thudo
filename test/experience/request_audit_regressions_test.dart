import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:forui/forui.dart';
import 'package:shuimuli/core/core.dart';
import 'package:shuimuli/data/experience_preferences.dart';
import 'package:shuimuli/data/runtime_lifecycle.dart';
import 'package:shuimuli/data/service_catalog_repository.dart';
import 'package:shuimuli/features/overview/overview_data.dart';
import 'package:shuimuli/features/overview/overview_page.dart';
import 'package:shuimuli/features/overview/widgets/service_glance_preview.dart';
import 'package:shuimuli/features/services/service_models.dart';
import 'package:shuimuli/features/services/widgets/service_action_views.dart';
import 'package:shuimuli/src/rust/api/runtime.dart';

Widget host(Widget child) => MaterialApp(
  theme: ShuimuliTheme.light(),
  home: FTheme(
    data: FTheme.neutral.light.desktop,
    platform: .macOS,
    child: child,
  ),
);

CampusRuntimeStatusDto status() => const CampusRuntimeStatusDto(
  state: 'authenticated',
  username: 'fixture-reader',
  secondFactorMethods: [],
  overviewAvailable: true,
  automaticRecoveryEnabled: false,
);

ServiceGlanceData snapshot(int number) => ServiceGlanceData(
  headline: '摘要 $number',
  detail: '合成结果',
  source: 'cache',
  status: 'ready',
  generatedAt: DateTime.now().toUtc().toIso8601String(),
);

class HeldCatalog extends ServiceCatalogRepository {
  HeldCatalog() : super(loadBridgeCatalog: () async => null);
  int reads = 0;
  final first = Completer<List<ServiceItem>>();
  @override
  Future<List<ServiceItem>> load() {
    reads++;
    if (reads == 1) return first.future;
    return Future.value(const [
      ServiceItem(
        id: 'learn',
        title: '网络学堂',
        category: ServiceCategory.academics,
        status: ServiceStatus.available,
        availability: 'available',
        capabilities: ['read_courses'],
      ),
    ]);
  }
}

void main() {
  testWidgets(
    'experience request audit cancelled preview is rescheduled when visible again',
    (tester) async {
      final queue = RuntimeOperationLifecycle(readStatus: () async => status());
      final blocker = Completer<void>();
      final running = queue.run(() => blocker.future);
      var calls = 0;
      Future<ServiceGlanceData> load(String _) => queue.run(
        () async => snapshot(++calls),
        coalesceKey: 'preview',
        priority: RuntimeOperationPriority.prefetch,
      );
      Widget page(bool visible) => host(
        Scaffold(
          body: TickerMode(
            enabled: visible,
            child: ServiceGlancePreview(
              serviceId: 'campus_card',
              enabled: visible,
              load: load,
            ),
          ),
        ),
      );
      await tester.pumpWidget(page(true));
      await tester.pump();
      await tester.pumpWidget(page(false));
      queue.cancelQueuedPrefetch();
      await tester.pump();
      blocker.complete();
      await running;
      await tester.pumpWidget(page(true));
      await tester.pump();
      await tester.pump();
      expect(calls, 1);
      expect(find.text('摘要 1'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      queue.dispose();
    },
  );

  testWidgets(
    'experience request audit visible preview refreshes after its freshness interval',
    (tester) async {
      var calls = 0;
      await tester.pumpWidget(
        host(
          Scaffold(
            body: ServiceGlancePreview(
              serviceId: 'campus_card',
              enabled: true,
              load: (_) async => snapshot(++calls),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump();
      expect(calls, 1);
      await tester.pump(const Duration(minutes: 16));
      await tester.pump();
      await tester.pump();
      expect(calls, 2);
      expect(find.text('摘要 2'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'experience request audit catalog refresh requested while busy is not lost',
    (tester) async {
      final catalog = HeldCatalog();
      Widget page(OverviewData data) => host(
        OverviewPage(
          data: data,
          serviceCatalogRepository: catalog,
          preferences: const DashboardPreferences(preload: false),
        ),
      );
      await tester.pumpWidget(page(const OverviewData.loading()));
      await tester.pump();
      expect(catalog.reads, 1);
      await tester.pumpWidget(
        page(const OverviewData(source: OverviewSource.live)),
      );
      await tester.pump();
      catalog.first.complete(const []);
      await tester.pump();
      await tester.pump();
      expect(catalog.reads, 2);
      expect(find.text('网络学堂'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'experience request audit disposed read page does not dispatch its obsolete queued request',
    (tester) async {
      final queue = RuntimeOperationLifecycle(readStatus: () async => status());
      final blocker = Completer<void>();
      final running = queue.run(() => blocker.future);
      var calls = 0;
      await tester.pumpWidget(
        host(
          ServiceActionDialog<String>(
            title: '合成读取',
            load: () => queue.run(() async {
              calls++;
              return '旧页面数据';
            }, coalesceKey: 'page-read'),
            contentBuilder: (_, text) => Text(text),
          ),
        ),
      );
      await tester.pump();
      await tester.pumpWidget(const SizedBox());
      blocker.complete();
      await running;
      await tester.pump();
      await tester.pump();
      expect(calls, 0);
      queue.dispose();
    },
  );
}
