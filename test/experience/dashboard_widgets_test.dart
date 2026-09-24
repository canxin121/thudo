import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:forui/forui.dart';
import 'package:thyou/core/core.dart';
import 'package:thyou/data/experience_preferences.dart';
import 'package:thyou/features/overview/overview_data.dart';
import 'package:thyou/features/overview/overview_page.dart';
import 'package:thyou/features/overview/widgets/overview_cards.dart';
import 'package:thyou/features/overview/widgets/overview_customization_dialog.dart';
import 'package:thyou/features/overview/widgets/overview_navigation.dart';
import 'package:thyou/features/overview/widgets/service_glance_preview.dart';
import 'package:thyou/features/services/widgets/service_action_views.dart';
import 'package:thyou/features/shell/app_bootstrap.dart';

const value = OverviewData(
  source: OverviewSource.live,
  pendingTodoCount: 2,
  nextSchedule: Course(
    startTime: '14:00',
    endTime: '15:35',
    title: '下一项课程',
    location: '测试教室',
    accent: Colors.blue,
  ),
);

Widget host(Widget child, {double textScale = 1}) => MaterialApp(
  theme: ThyouTheme.light(),
  home: FTheme(
    data: FTheme.neutral.light.desktop,
    platform: .macOS,
    child: MediaQuery(
      data: MediaQueryData(textScaler: TextScaler.linear(textScale)),
      child: child,
    ),
  ),
);

class Probe extends StatefulWidget {
  const Probe({super.key, required this.onInit});
  final VoidCallback onInit;
  @override
  State<Probe> createState() => _ProbeState();
}

class _ProbeState extends State<Probe> {
  int count = 0;
  @override
  void initState() {
    super.initState();
    widget.onInit();
  }

  @override
  Widget build(BuildContext context) => Center(
    child: TextButton(
      onPressed: () => setState(() => count++),
      child: Text('kept:$count'),
    ),
  );
}

Future<void> openCustomization(
  WidgetTester tester,
  Future<void> Function(DashboardPreferences) save,
) async {
  await tester.pumpWidget(
    host(
      Scaffold(
        body: Builder(
          builder: (context) => TextButton(
            onPressed: () => showDialog<void>(
              context: context,
              builder: (_) => OverviewCustomizationDialog(
                value: const DashboardPreferences(),
                onSave: save,
              ),
            ),
            child: const Text('open'),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets(
    'experience navigation mounts on demand and keeps visited page state',
    (tester) async {
      var scheduleStarts = 0;
      var courseStarts = 0;
      await tester.pumpWidget(
        host(
          OverviewPage(
            data: value,
            schedulePageBuilder: (_) => Probe(onInit: () => scheduleStarts++),
            coursesPageBuilder: (_) => Probe(onInit: () => courseStarts++),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 400));
      expect(scheduleStarts, 0);
      expect(courseStarts, 0);
      void select(int index) => tester
          .widget<OverviewBottomNavigation>(
            find.byType(OverviewBottomNavigation),
          )
          .onSelected(index);
      select(1);
      await tester.pumpAndSettle();
      await tester.tap(find.text('kept:0'));
      await tester.pump();
      select(0);
      await tester.pump();
      select(1);
      await tester.pumpAndSettle();
      expect(find.text('kept:1'), findsOneWidget);
      expect(scheduleStarts, 1);
      expect(courseStarts, 0);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'experience homepage presents next event and pending count without opening details',
    (tester) async {
      await tester.pumpWidget(host(const OverviewPage(data: value)));
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.textContaining('接下来 14:00'), findsOneWidget);
      expect(find.text('2 项待完成'), findsOneWidget);
      expect(find.textContaining('在线数据'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('experience customization controls visible sections', (
    tester,
  ) async {
    await tester.pumpWidget(
      host(
        const OverviewPage(
          data: value,
          preferences: DashboardPreferences(
            hiddenSections: ['schedule', 'services'],
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byType(TodayCoursesCard), findsNothing);
    expect(find.byType(TodoCard), findsOneWidget);
    expect(find.byType(CampusServicesSection), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'experience stale snapshot receives only one automatic revalidation',
    (tester) async {
      var calls = 0;
      const cached = OverviewData(
        source: OverviewSource.cache,
        freshness: OverviewFreshness.stale,
        date: '2026-09-21',
      );
      Widget page() =>
          host(OverviewPage(data: cached, onAutomaticRefresh: () => calls++));
      await tester.pumpWidget(page());
      await tester.pump(const Duration(milliseconds: 400));
      expect(calls, 1);
      await tester.pumpWidget(page());
      await tester.pump(const Duration(milliseconds: 400));
      expect(calls, 1);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('experience auto refresh and preparation switches prevent work', (
    tester,
  ) async {
    var calls = 0;
    await tester.pumpWidget(
      host(
        OverviewPage(
          data: value,
          preferences: const DashboardPreferences(
            autoRefresh: false,
            preload: false,
          ),
          onAutomaticRefresh: () => calls++,
          onPrefetch: () async {
            calls++;
          },
        ),
      ),
    );
    await tester.pump(const Duration(seconds: 1));
    expect(calls, 0);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'experience customization saves selected order only after explicit save',
    (tester) async {
      DashboardPreferences? saved;
      final completion = Completer<void>();
      await openCustomization(tester, (draft) async {
        saved = draft;
        await completion.future;
      });
      await tester.tap(find.byTooltip('上移待办事项'));
      await tester.pump();
      expect(saved, isNull);
      await tester.tap(find.text('保存'));
      await tester.pump();
      expect(saved!.sectionOrder, ['todos', 'schedule', 'services']);
      expect(find.text('正在保存…'), findsOneWidget);
      completion.complete();
      await tester.pumpAndSettle();
      expect(find.byType(OverviewCustomizationDialog), findsNothing);
    },
  );

  testWidgets(
    'experience customization keeps draft and exposes failed persistence',
    (tester) async {
      await openCustomization(
        tester,
        (_) async => throw StateError('fixture storage failure'),
      );
      await tester.tap(find.text('保存'));
      await tester.pumpAndSettle();
      expect(find.byType(OverviewCustomizationDialog), findsOneWidget);
      expect(find.text('设置未保存，请检查登录状态后重试'), findsOneWidget);
    },
  );

  testWidgets(
    'experience preview waits for permission and preserves stale provenance',
    (tester) async {
      var calls = 0;
      final pending = Completer<ServiceGlanceData>();
      Future<ServiceGlanceData> load(String _) {
        calls++;
        return pending.future;
      }

      Widget page(bool enabled) => host(
        Scaffold(
          body: ServiceGlancePreview(
            serviceId: 'campus_card',
            load: load,
            enabled: enabled,
          ),
        ),
      );
      await tester.pumpWidget(page(false));
      await tester.pump();
      expect(calls, 0);
      await tester.pumpWidget(page(true));
      await tester.pump();
      expect(calls, 1);
      pending.complete(
        const ServiceGlanceData(
          headline: '¥20.00',
          detail: '校园卡余额',
          source: 'cache',
          status: 'stale',
          generatedAt: '2026-09-21T10:00:00Z',
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('¥20.00'), findsOneWidget);
      expect(find.textContaining('缓存 · 可能已变化'), findsOneWidget);
    },
  );

  testWidgets(
    'experience service refresh keeps previous content on non-auth failure',
    (tester) async {
      var loads = 0;
      final pending = Completer<String>();
      await tester.pumpWidget(
        host(
          ServiceActionDialog<String>(
            title: 'fixture',
            height: 320,
            load: () {
              loads++;
              return loads == 1
                  ? Future.value('last verified value')
                  : pending.future;
            },
            errorMessage: (_) => 'fixture outage',
            contentBuilder: (_, text) => Text(text),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('刷新'));
      await tester.pump();
      expect(find.text('last verified value'), findsOneWidget);
      pending.completeError(StateError('fixture outage'));
      await tester.pumpAndSettle();
      expect(find.text('last verified value'), findsOneWidget);
      expect(find.textContaining('更新未完成'), findsOneWidget);
      expect(loads, 2);
    },
  );

  testWidgets(
    'experience startup paints loading before initialization completes',
    (tester) async {
      final pending = Completer<void>();
      await tester.pumpWidget(
        ThyouBootstrap(
          initialize: () => pending.future,
          child: const MaterialApp(home: Text('ready')),
        ),
      );
      expect(find.text('正在加载'), findsOneWidget);
      expect(find.text('ready'), findsNothing);
      pending.complete();
      await tester.pumpAndSettle();
      expect(find.text('ready'), findsOneWidget);
    },
  );

  testWidgets(
    'experience startup failure stays visible and supports explicit retry',
    (tester) async {
      var attempts = 0;
      await tester.pumpWidget(
        ThyouBootstrap(
          initialize: () async {
            if (++attempts == 1) throw StateError('fixture initialization');
          },
          child: const MaterialApp(home: Text('ready')),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('启动未完成，请重试'), findsOneWidget);
      await tester.tap(find.text('重新启动'));
      await tester.pumpAndSettle();
      expect(find.text('ready'), findsOneWidget);
      expect(attempts, 2);
    },
  );

  testWidgets(
    'experience overview fits 360px with enlarged text and update warning',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(360, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(
        host(
          OverviewPage(
            data: value.withRefresh(refreshing: false, error: '更新失败，保留旧内容'),
            onRetry: () {},
            onLogout: () {},
            onNotifications: () {},
          ),
          textScale: 1.5,
        ),
      );
      await tester.pump(const Duration(milliseconds: 400));
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );
}
