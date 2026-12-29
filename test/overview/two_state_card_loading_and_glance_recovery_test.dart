import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:thudo/core/core.dart';
import 'package:thudo/core/service_data_sync.dart';
import 'package:thudo/data/experience_preferences.dart';
import 'package:thudo/features/overview/overview_data.dart';
import 'package:thudo/features/services/widgets/service_card.dart';
import 'package:thudo/features/overview/widgets/overview_cards.dart';
import 'package:thudo/features/overview/widgets/service_glance_preview.dart';

Widget _wrap(Widget child) => MaterialApp(
  theme: ThudoTheme.light(),
  home: Scaffold(body: Center(child: SizedBox(width: 360, child: child))),
);

void main() {
  testWidgets(
    'ServiceGlancePreview shows skeleton only without cache; with cache keeps content calm and spins only top-right refresh button',
    (tester) async {
      final firstLoad = Completer<ServiceGlanceData>();
      final refreshCompleter = Completer<ServiceGlanceData>();
      
      await tester.pumpWidget(
        _wrap(
          ServiceCardHeaderContext(
            icon: Icons.credit_card_outlined,
            title: '校园卡',
            accent: Colors.blue,
            compact: false,
            child: ServiceGlancePreview(
              serviceId: 'campus_card',
              enabled: true,
              load: (_) => firstLoad.future,
              refresh: (_) => refreshCompleter.future,
              autoRefresh: false,
            ),
          ),
        ),
      );
      await tester.pump();

      // State 1: No cached data -> full-card skeleton is shown.
      expect(find.byType(ThudoGlanceCardSkeleton), findsOneWidget);

      // Complete initial load with cached balance.
      firstLoad.complete(
        ServiceGlanceData(
          headline: '余额 88.50 元',
          detail: '校园卡状态正常',
          source: 'cache',
          status: 'ok',
          generatedAt: DateTime.now().toIso8601String(),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(ThudoGlanceCardSkeleton), findsNothing);
      expect(find.text('余额 88.50 元'), findsOneWidget);

      // Trigger manual refresh on the top-right refresh button.
      final refreshButtonFinder = find.byType(IconButton);
      expect(refreshButtonFinder, findsOneWidget);
      await tester.tap(refreshButtonFinder);
      await tester.pump();

      // State 2: Has cached data while refreshing ->
      // 1) cached content stays visible, NO skeleton;
      // 2) status pill does NOT switch to '同步中';
      // 3) ONLY top-right refresh icon spins and is disabled.
      expect(find.byType(ThudoGlanceCardSkeleton), findsNothing);
      expect(find.text('余额 88.50 元'), findsOneWidget);
      expect(find.text('同步中'), findsNothing);
      expect(find.byKey(const ValueKey('glance-refresh-loading')), findsOneWidget);
      final button = tester.widget<IconButton>(refreshButtonFinder);
      expect(button.onPressed, isNull);

      // Complete refresh with live data.
      refreshCompleter.complete(
        ServiceGlanceData(
          headline: '余额 95.00 元',
          detail: '校园卡状态正常',
          source: 'live',
          status: 'ok',
          generatedAt: DateTime.now().toIso8601String(),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('余额 95.00 元'), findsOneWidget);
      expect(find.byKey(const ValueKey('glance-refresh-loading')), findsNothing);
    },
  );

  testWidgets(
    'ServiceGlancePreview recovers and loads when sync bus fires while offscreen and peek returns null',
    (tester) async {
      var loadCalls = 0;
      var visible = false;
      late StateSetter setHostState;

      await tester.pumpWidget(
        _wrap(
          StatefulBuilder(
            builder: (context, setState) {
              setHostState = setState;
              return TickerMode(
                enabled: visible,
                child: ServiceGlancePreview(
                  serviceId: 'campus_card',
                  enabled: true,
                  peek: (_) async => null,
                  load: (_) async {
                    loadCalls++;
                    return ServiceGlanceData(
                      headline: '余额 120.00 元',
                      detail: '已从在线恢复',
                      source: 'live',
                      status: 'ok',
                      generatedAt: DateTime.now().toIso8601String(),
                    );
                  },
                  autoRefresh: false,
                ),
              );
            },
          ),
        ),
      );
      await tester.pump();

      // Sync event happens while card is offscreen.
      ServiceDataSyncBus.instance.notifyUpdated('campus_card');
      await tester.pump();

      // Now card becomes visible; peek returns null -> must NOT stay stuck on skeleton.
      setHostState(() => visible = true);
      await tester.pumpAndSettle();

      expect(loadCalls, greaterThanOrEqualTo(1));
      expect(find.text('余额 120.00 元'), findsOneWidget);
      expect(find.byType(ThudoGlanceCardSkeleton), findsNothing);
    },
  );

  testWidgets(
    'TodayCoursesCard and TodoCard keep verified empty state instead of skeleton when cached source is known and refreshing',
    (tester) async {
      await tester.pumpWidget(
        _wrap(
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TodayCoursesCard(
                courses: const [],
                source: OverviewSource.cache,
                freshness: OverviewFreshness.ready,
                isLoading: true,
                isRefreshing: true,
                onRefresh: () {},
              ),
              const SizedBox(height: 12),
              TodoCard(
                items: const [],
                completed: const [],
                source: OverviewSource.cache,
                freshness: OverviewFreshness.ready,
                isLoading: true,
                isRefreshing: true,
                onRefresh: () {},
              ),
            ],
          ),
        ),
      );
      await tester.pump();

      expect(find.byType(ThudoListSkeleton), findsNothing);
      expect(find.text('今天没有课程'), findsOneWidget);
      expect(find.text('今天没有待办'), findsOneWidget);
    },
  );
}
