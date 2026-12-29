import 'dart:async';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:forui/forui.dart';
import 'package:thudo/core/core.dart';
import 'package:thudo/data/experience_preferences.dart';
import 'package:thudo/data/residence_preferences.dart';
import 'package:thudo/features/overview/overview_data.dart';
import 'package:thudo/features/overview/overview_page.dart';
import 'package:thudo/features/overview/widgets/overview_cards.dart';
import 'package:thudo/features/overview/widgets/overview_customization_dialog.dart';
import 'package:thudo/features/overview/widgets/overview_navigation.dart';
import 'package:thudo/features/overview/widgets/service_glance_preview.dart';
import 'package:thudo/features/services/peer_service_registry.dart';
import 'package:thudo/features/services/service_models.dart';
import 'package:thudo/features/services/widgets/service_action_views.dart';
import 'package:thudo/features/services/widgets/service_card.dart';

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
  theme: ThudoTheme.light(),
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
    'homepage keeps stale status and refresh errors inside its info button',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(320, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      var refreshes = 0;
      for (final error in [null, '更新失败，保留旧内容']) {
        await tester.pumpWidget(
          host(
            OverviewPage(
              data: OverviewData(
                source: OverviewSource.cache,
                freshness: OverviewFreshness.stale,
                refreshError: error,
                generatedAt: DateTime.utc(2026, 10, 4),
                date: '2026-10-04',
              ),
              preferences: const DashboardPreferences(
                autoRefresh: false,
                preload: false,
              ),
              onRetry: () => refreshes++,
            ),
            textScale: 1.8,
          ),
        );
        await tester.pumpAndSettle();
        expect(find.textContaining('正在显示上次记录'), findsNothing);
        expect(find.textContaining('更新失败'), findsNothing);
        expect(find.textContaining('本地缓存'), findsNothing);
        expect(find.text('更新'), findsNothing);
        expect(find.byTooltip('更新概览'), findsOneWidget);
        expect(find.byTooltip('概览数据状态'), findsNothing);
        expect(find.byType(ThudoCardHeaderStatusPill), findsAtLeastNWidgets(1));
        if (error != null) {
          expect(find.text('刷新失败'), findsOneWidget);
          expect(find.byTooltip(error), findsOneWidget);
        } else {
          expect(find.textContaining('过期'), findsAtLeastNWidgets(1));
        }
        expect(find.byType(ThudoDialog), findsNothing);
        expect(refreshes, 0);
        expect(tester.takeException(), isNull);
      }
      await tester.tap(find.byTooltip('更新概览'));
      await tester.pump(const Duration(milliseconds: 150));
      expect(refreshes, 1);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('partial laundry summary identifies incomplete source data', (
    tester,
  ) async {
    await tester.pumpWidget(
      host(
        Scaffold(
          body: ServiceGlancePreview(
            serviceId: 'laundry',
            enabled: true,
            load: (_) async => const ServiceGlanceData(
              headline: '1 台空闲',
              detail: '示例公寓 · 部分设备状态暂缺',
              source: 'live',
              status: 'partial',
              generatedAt: '2026-10-03T05:00:00Z',
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byTooltip('在线数据 · 部分数据 · 10/3 13:00 更新'), findsOneWidget);
    expect(find.text('在线数据 · 部分数据'), findsNothing);
    expect(find.text('1 台空闲'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'laundry preview ignores late data after the default location changes',
    (tester) async {
      final firstRead = Completer<ServiceGlanceData>();
      final secondRead = Completer<ServiceGlanceData>();
      Widget section(String location, Future<ServiceGlanceData> result) => host(
        Scaffold(
          body: SingleChildScrollView(
            child: CampusServicesSection(
              catalogServices: const [],
              hasLaundryLocation: true,
              laundryLocationKey: location,
              pinnedServiceIds: const ['laundry'],
              onLaundryTap: () {},
              previewLoader: (_) => result,
            ),
          ),
        ),
      );
      await tester.pumpWidget(section('building-a', firstRead.future));
      await tester.pump();
      await tester.pumpWidget(section('building-b', secondRead.future));
      await tester.pump();
      secondRead.complete(
        const ServiceGlanceData(
          headline: '2 台空闲',
          detail: '新楼栋',
          source: 'live',
          status: 'ready',
          generatedAt: '2026-10-03T05:00:00Z',
        ),
      );
      await tester.pumpAndSettle();
      firstRead.complete(
        const ServiceGlanceData(
          headline: '9 台空闲',
          detail: '旧楼栋',
          source: 'live',
          status: 'ready',
          generatedAt: '2026-10-03T05:00:00Z',
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('2 台空闲'), findsOneWidget);
      expect(find.text('新楼栋'), findsOneWidget);
      expect(find.text('9 台空闲'), findsNothing);
      expect(find.text('旧楼栋'), findsNothing);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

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
          .widget<OverviewNavigationRail>(
            find.byType(OverviewNavigationRail),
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
    'experience homepage has one course section without competing summaries',
    (tester) async {
      await tester.pumpWidget(host(const OverviewPage(data: value)));
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.textContaining('下一节课程 · 14:00'), findsNothing);
      expect(find.text('今日课程'), findsOneWidget);
      expect(find.text('2 项待完成'), findsNothing);
      expect(find.byTooltip('课程 · 在线数据'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'home no longer inserts a laundry promotion when campus catalog is unconfirmed',
    (tester) async {
      var openedLaundry = 0;
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.binding.setSurfaceSize(const Size(390, 844));
      await tester.pumpWidget(
        host(OverviewPage(data: value, onOpenLaundry: () => openedLaundry++)),
      );
      await tester.pump(const Duration(milliseconds: 400));

      expect(find.text('洗衣机'), findsNothing);
      expect(find.text('服务目录未配置，无法确认可用能力'), findsOneWidget);
      expect(openedLaundry, 0);
      expect(tester.takeException(), isNull);

      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('settings shows the saved dorm and laundry destinations', (
    tester,
  ) async {
    var openedLaundry = 0;
    await tester.pumpWidget(
      host(
        OverviewPage(
          data: value,
          accountLabel: 'student-test-01',
          residencePreferences: const ResidencePreferences(
            dormitory: DormitoryLocationPreference(
              building: '紫荆公寓 1 号楼',
              floor: '3',
              room: '321',
            ),
            laundryBuilding: LaundryBuildingPreference(
              provider: 'jieli',
              buildingId: 'building-17',
              buildingName: '紫荆公寓 1 号楼洗衣房',
            ),
          ),
          onOpenLaundry: () => openedLaundry++,
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 400));
    tester
        .widget<OverviewNavigationRail>(find.byType(OverviewNavigationRail))
        .onSelected(4);
    await tester.pumpAndSettle();

    expect(find.text('紫荆公寓 1 号楼 · 3 层 · 321 室'), findsOneWidget);
    expect(find.text('紫荆公寓 1 号楼洗衣房'), findsOneWidget);
    await tester.ensureVisible(find.byTooltip('查看洗衣设备'));
    await tester.tap(find.byTooltip('查看洗衣设备'));
    await tester.pump(const Duration(milliseconds: 150));
    expect(openedLaundry, 1);

    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('settings summarizes the saved homepage and opens its editor', (
    tester,
  ) async {
    await tester.pumpWidget(
      host(
        OverviewPage(
          data: value,
          accountLabel: '2026000000',
          preferences: const DashboardPreferences(
            pinnedServices: ['learn', 'electricity'],
            autoRefresh: false,
          ),
          onSavePreferences: (_) async {},
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 400));
    tester
        .widget<OverviewNavigationRail>(find.byType(OverviewNavigationRail))
        .onSelected(4);
    await tester.pumpAndSettle();

    expect(find.text('首页与常用服务'), findsOneWidget);
    expect(find.text('网络学堂'), findsOneWidget);
    expect(find.text('宿舍电费'), findsOneWidget);
    expect(find.text('手动更新'), findsOneWidget);
    expect(find.text('自动获取摘要'), findsOneWidget);

    await tester.tap(find.text('定制首页'));
    await tester.pumpAndSettle();
    expect(find.byType(OverviewCustomizationDialog), findsOneWidget);
    expect(find.text('首页显示服务数据'), findsOneWidget);
    expect(find.textContaining('关闭后停止自动加载'), findsOneWidget);

    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('settings does not present fallback preferences as saved', (
    tester,
  ) async {
    await tester.pumpWidget(
      host(
        const OverviewPage(
          data: value,
          preferences: DashboardPreferences(autoRefresh: false, preload: false),
          preferencesReady: false,
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 400));
    tester
        .widget<OverviewNavigationRail>(find.byType(OverviewNavigationRail))
        .onSelected(4);
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('home-prefs-loading')), findsOneWidget);
    expect(find.text('首页模块'), findsNothing);
    expect(find.text('手动更新'), findsNothing);

    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('settings can repair unreadable preferences from defaults', (
    tester,
  ) async {
    await tester.pumpWidget(
      host(
        OverviewPage(
          data: value,
          preferences: const DashboardPreferences(autoRefresh: false),
          preferencesReady: true,
          preferencesError: '首页设置读取失败',
          onSavePreferences: (_) async {},
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 400));
    tester
        .widget<OverviewNavigationRail>(find.byType(OverviewNavigationRail))
        .onSelected(4);
    await tester.pumpAndSettle();

    expect(find.text('首页设置读取失败'), findsOneWidget);
    expect(find.textContaining('编辑器将从默认选项开始'), findsOneWidget);
    expect(find.text('网络学堂'), findsNothing);
    await tester.tap(find.text('重新设置'));
    await tester.pumpAndSettle();
    expect(find.byType(OverviewCustomizationDialog), findsOneWidget);

    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();
    await tester.pumpWidget(const SizedBox());
  });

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
            disabledMessage: '离线缓存中，登录后可更新服务摘要',
          ),
        ),
      );
      await tester.pumpWidget(page(false));
      await tester.pump();
      expect(calls, 0);
      expect(find.text('离线缓存中，登录后可更新服务摘要'), findsOneWidget);
      await tester.pumpWidget(page(true));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(calls, 1);
      expect(find.text('离线缓存中，登录后可更新服务摘要'), findsNothing);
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
      expect(find.byTooltip('本地缓存 · 可能已变化 · 9/21 18:00 更新'), findsOneWidget);
      expect(find.text('入口摘要'), findsNothing);
    },
  );

  testWidgets('service glance remains legible in a narrow card', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(360, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      host(
        Scaffold(
          body: ListView(
            padding: const EdgeInsets.all(20),
            children: [
              ServiceCard(
                service: const ServiceItem(
                  id: 'campus_card',
                  title: '校园卡',
                  category: ServiceCategory.campus,
                  status: ServiceStatus.available,
                  capabilities: ['read_card_balance'],
                ),
                onTap: () {},
                compact: true,
                preview: ServiceGlancePreview(
                  serviceId: 'campus_card',
                  enabled: true,
                  accent: Colors.indigo,
                  load: (_) async => const ServiceGlanceData(
                    headline: '¥123.45',
                    detail: '校园卡可用余额 · 最近一次交易后更新',
                    source: 'cache',
                    status: 'stale',
                    generatedAt: '2026-10-03T05:00:00Z',
                  ),
                ),
              ),
            ],
          ),
        ),
        textScale: 1.4,
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('¥123.45'), findsOneWidget);
    expect(find.byTooltip('本地缓存 · 可能已变化 · 10/3 13:00 更新'), findsOneWidget);
    expect(find.textContaining('北京时间更新'), findsNothing);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('service glance omits ambiguous offsetless timestamps', (
    tester,
  ) async {
    await tester.pumpWidget(
      host(
        Scaffold(
          body: ServiceGlancePreview(
            serviceId: 'campus_card',
            enabled: true,
            load: (_) async => const ServiceGlanceData(
              headline: '¥123.45',
              detail: '校园卡可用余额',
              source: 'live',
              status: 'ready',
              generatedAt: '2026-10-03T05:00:00',
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('¥123.45'), findsOneWidget);
    expect(find.textContaining('北京时间更新'), findsNothing);
    expect(tester.takeException(), isNull);
  });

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

  testWidgets(
    'customization dialog supports adding any peer cards beyond 6, reordering, and removing',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(1000, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      DashboardPreferences? saved;
      await openCustomization(tester, (draft) async {
        saved = draft;
      });

      expect(find.text('校园服务卡片 · 已选 6 项'), findsOneWidget);
      await tester.ensureVisible(
        find.byKey(const ValueKey('add-service-card-button')),
      );
      await tester.tap(find.byKey(const ValueKey('add-service-card-button')));
      await tester.pumpAndSettle();

      expect(find.text('添加服务卡片'), findsOneWidget);
      await tester.enterText(
        find.byKey(const ValueKey('service-picker-search')),
        '体育场馆',
      );
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const ValueKey('picker-option-sports_availability')),
      );
      await tester.pump();

      await tester.enterText(
        find.byKey(const ValueKey('service-picker-search')),
        '班车',
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('picker-option-extra_bus')));
      await tester.pump();

      await tester.tap(find.byKey(const ValueKey('confirm-add-services')));
      await tester.pumpAndSettle();

      expect(find.text('校园服务卡片 · 已选 8 项'), findsOneWidget);
      await tester.ensureVisible(find.byTooltip('上移校园班车'));
      await tester.tap(find.byTooltip('上移校园班车'));
      await tester.pump();

      await tester.ensureVisible(find.byTooltip('移除校园资讯'));
      await tester.tap(find.byTooltip('移除校园资讯'));
      await tester.pump();

      expect(find.text('校园服务卡片 · 已选 7 项'), findsOneWidget);
      await tester.tap(find.text('保存'));
      await tester.pumpAndSettle();

      expect(saved, isNotNull);
      expect(saved!.pinnedServices, [
        'learn',
        'registrar',
        'electricity',
        'campus_card',
        'library',
        'extra_bus',
        'sports_availability',
      ]);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'CampusServicesSection renders pinned peer cards with glance and supports inline editing',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(1000, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final coreServices = const [
        ServiceItem(
          id: 'learn',
          title: '网络学堂',
          category: ServiceCategory.academics,
          status: ServiceStatus.available,
          capabilities: ['read_courses'],
        ),
      ];
      final peerItems = buildPeerServiceItems();
      var pinned = <String>['learn', 'sports_availability', 'extra_bus'];
      final tappedPeers = <String>[];
      final savedHistory = <List<String>>[];

      await tester.pumpWidget(
        host(
          StatefulBuilder(
            builder: (context, setState) => Scaffold(
              body: SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                child: CampusServicesSection(
                  catalogServices: coreServices,
                  peerServices: peerItems,
                  pinnedServiceIds: pinned,
                  previewsEnabled: true,
                  previewsAutoRefresh: false,
                  previewLoader: (id) async => ServiceGlanceData(
                    headline: id == 'extra_bus' ? '4 条线路运行中' : '3 门课程',
                    detail: id == 'extra_bus' ? '校园班车' : '本学期',
                    source: 'live',
                    status: 'ready',
                    generatedAt: '2026-10-03T05:00:00Z',
                  ),
                  onCatalogServiceTap: (_) {},
                  onPeerServiceTap: (service) => tappedPeers.add(service.id),
                  onUpdatePinnedServices: (next) async {
                    savedHistory.add(next);
                    setState(() => pinned = next);
                  },
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(ServiceCard), findsNWidgets(3));
      expect(find.text('3 门课程'), findsOneWidget);
      expect(find.text('4 条线路运行中'), findsOneWidget);
      expect(find.text('查询场馆空闲时段与快速预约'), findsOneWidget);

      await tester.tap(find.text('体育场馆余量'));
      await tester.pump();
      expect(tappedPeers, ['sports_availability']);

      await tester.tap(find.byKey(const ValueKey('edit-services-button')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('inline-add-service-card')),
        findsOneWidget,
      );

      await tester.tap(find.byTooltip('后移网络学堂'));
      await tester.pumpAndSettle();
      expect(
        tester.getTopLeft(find.text('体育场馆余量')).dx,
        lessThan(tester.getTopLeft(find.text('网络学堂')).dx),
      );
      expect(savedHistory, isEmpty);

      await tester.tap(find.byTooltip('移除体育场馆余量'));
      await tester.pumpAndSettle();
      expect(find.text('体育场馆余量'), findsNothing);

      await tester.ensureVisible(
        find.byKey(const ValueKey('inline-add-service-card')),
      );
      await tester.tap(find.byKey(const ValueKey('inline-add-service-card')));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const ValueKey('service-picker-search')),
        '发票',
      );
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const ValueKey('picker-option-finance_invoices')),
      );
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('confirm-add-services')));
      await tester.pumpAndSettle();

      expect(find.text('电子发票'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('done-edit-services-button')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('inline-add-service-card')),
        findsNothing,
      );
      expect(pinned, ['learn', 'extra_bus', 'finance_invoices']);
      expect(savedHistory, hasLength(1));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'overview header exposes edit button and settings shows peer service labels',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(1200, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(
        host(
          OverviewPage(
            data: value,
            peerServices: buildPeerServiceItems(),
            preferences: const DashboardPreferences(
              pinnedServices: ['learn', 'sports_availability', 'extra_bus'],
              autoRefresh: false,
              preload: false,
            ),
            onSavePreferences: (_) async {},
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('edit-overview-button')), findsOneWidget);
      expect(find.text('编辑概览'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('edit-overview-button')));
      await tester.pumpAndSettle();
      expect(find.byType(OverviewCustomizationDialog), findsOneWidget);

      await tester.tap(find.text('取消'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('设置').first);
      await tester.pumpAndSettle();
      expect(find.text('网络学堂'), findsOneWidget);
      expect(find.text('体育场馆余量'), findsOneWidget);
      expect(find.text('校园班车'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );
}
