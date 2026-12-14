import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:thudo/core/core.dart';
import 'package:forui/forui.dart';
import 'package:thudo/features/overview/widgets/service_glance_preview.dart';
import 'package:thudo/features/services/peer_service_registry.dart';
import 'package:thudo/features/services/service_catalog_page.dart';
import 'package:thudo/features/services/service_models.dart';
import 'package:thudo/features/services/widgets/service_card.dart';
import 'package:thudo/features/services/widgets/unified_extra_services_section.dart';

Widget _host(Widget child) => MaterialApp(
  theme: ThudoTheme.light(),
  home: FTheme(
    data: FTheme.neutral.light.desktop,
    platform: FPlatformVariant.macOS,
    child: Scaffold(
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: child,
      ),
    ),
  ),
);

Widget _pageHost(Widget child) => MaterialApp(
  theme: ThudoTheme.light(),
  home: FTheme(
    data: FTheme.neutral.light.desktop,
    platform: FPlatformVariant.macOS,
    child: child,
  ),
);

const _sampleCoreServices = [
  ServiceItem(
    id: 'learn',
    title: '网络学堂',
    summary: '课程、公告与作业',
    category: ServiceCategory.academics,
    icon: ServiceIcon.grade,
    status: ServiceStatus.available,
    capabilities: ['read_courses'],
  ),
  ServiceItem(
    id: 'library',
    title: '图书馆',
    summary: '座位与开放区域',
    category: ServiceCategory.library,
    icon: ServiceIcon.library,
    status: ServiceStatus.available,
    capabilities: ['read_library_areas'],
  ),
];

void main() {
  group('peer_service_registry', () {
    test('registers all 24 peer services and all 33 dashboard labels', () {
      expect(allPeerServices, hasLength(24));
      expect(peerServiceById.length, 24);
      expect(allDashboardServiceLabels.length, 33);

      const expectedPeerIds = {
        'laundry',
        'thos',
        'sports_availability',
        'sports_my_records',
        'finance_graduate_income',
        'finance_bank_ledger',
        'finance_invoices',
        'academic_program',
        'academic_physical_exam',
        'academic_assessment',
        'academic_course_score',
        'academic_course_selection',
        'academic_yuketang',
        'campus_mail',
        'campus_reserves',
        'campus_library_rooms',
        'campus_water',
        'extra_library_traffic',
        'extra_cloud',
        'extra_hall',
        'extra_career',
        'extra_discover',
        'extra_discover_library_account',
        'extra_bus',
      };
      expect(peerServiceById.keys.toSet(), expectedPeerIds);

      final items = buildPeerServiceItems();
      expect(items, hasLength(24));
      for (final item in items) {
        expect(item.canRead, isTrue);
        expect(item.summary?.trim(), isNotEmpty);
        expect(item.keywords, isNotEmpty);
        expect(item.resolvedIcon, isNotNull);
      }

      final glanceIds = items
          .where(serviceSupportsGlance)
          .map((item) => item.id)
          .toSet();
      expect(glanceIds, {
        'laundry',
        'thos',
        'extra_library_traffic',
        'extra_cloud',
        'extra_hall',
        'extra_career',
        'extra_bus',
      });

      final busSpec = peerServiceById['extra_bus']!;
      expect(peerServiceSearchText(busSpec), contains('校车'));
      expect(peerServiceSearchText(busSpec), contains('bus'));
    });
  });

  group('ServiceCatalogPage equal peer cards', () {
    testWidgets(
      'renders core and peer services as equal ServiceCards without special sections',
      (tester) async {
        addTearDown(() => tester.binding.setSurfaceSize(null));
        await tester.binding.setSurfaceSize(const Size(1280, 1200));

        final tappedCore = <String>[];
        final tappedPeer = <String>[];
        var laundryTaps = 0;

        await tester.pumpWidget(
          _pageHost(
            ServiceCatalogPage(
              state: ServiceCatalogState.ready(_sampleCoreServices),
              peerServices: buildPeerServiceItems(),
              onServiceTap: (service) => tappedCore.add(service.id),
              onPeerServiceTap: (service) => tappedPeer.add(service.id),
              onOpenLaundry: () => laundryTaps++,
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('扩展直达'), findsNothing);
        expect(find.text('扩展校园服务'), findsNothing);
        expect(find.text('点开读取最新概况'), findsNothing);
        // 2 core + 24 peer - 3 deduplicated (`sports_my_records`,
        // `extra_discover_library_account`, `extra_library_traffic` covered by
        // core `library`) = 23 ServiceCards.
        expect(find.byType(ServiceCard), findsNWidgets(23));
        expect(find.text('网络学堂'), findsOneWidget);
        expect(find.text('体育场馆'), findsOneWidget);
        expect(find.text('我的体育预约'), findsNothing);
        expect(find.text('水木图书馆'), findsNothing);
        expect(find.text('图书馆馆情'), findsNothing);
        expect(find.text('校园班车'), findsOneWidget);
        expect(find.text('查询场馆空闲时段与快速预约'), findsOneWidget);

        await tester.tap(find.text('网络学堂'));
        await tester.pumpAndSettle();
        expect(tappedCore, ['learn']);

        await tester.ensureVisible(find.text('体育场馆'));
        await tester.tap(find.text('体育场馆'));
        await tester.pumpAndSettle();
        expect(tappedPeer, ['sports_availability']);

        await tester.ensureVisible(find.text('洗衣机'));
        await tester.tap(find.text('洗衣机'));
        await tester.pumpAndSettle();
        expect(laundryTaps, 1);
      },
    );

    testWidgets(
      'category filter and search operate uniformly across core and peer cards',
      (tester) async {
        addTearDown(() => tester.binding.setSurfaceSize(null));
        await tester.binding.setSurfaceSize(const Size(1280, 1000));

        await tester.pumpWidget(
          _pageHost(
            ServiceCatalogPage(
              state: ServiceCatalogState.ready(_sampleCoreServices),
              peerServices: buildPeerServiceItems(),
              onServiceTap: (_) {},
              onPeerServiceTap: (_) {},
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(
          find.byKey(const ValueKey<String>('service-category-library')),
        );
        await tester.pumpAndSettle();

        // Core `library` + 3 peer library cards (`campus_reserves`,
        // `campus_library_rooms`, `extra_discover`); `extra_library_traffic` is
        // deduplicated because core `library` is present, and
        // `extra_discover_library_account` is merged into `extra_discover`.
        expect(find.byType(ServiceCard), findsNWidgets(4));
        expect(find.text('图书馆'), findsWidgets);
        expect(find.text('教参检索'), findsOneWidget);
        expect(find.text('图书馆研讨间'), findsOneWidget);
        expect(find.text('水木搜索'), findsOneWidget);
        expect(find.text('水木图书馆'), findsNothing);
        expect(find.text('图书馆馆情'), findsNothing);
        expect(find.text('宿舍订水'), findsNothing);

        await tester.tap(
          find.byKey(const ValueKey<String>('service-category-all')),
        );
        await tester.pumpAndSettle();

        await tester.enterText(find.byType(ThudoTextField), 'GPA');
        await tester.pumpAndSettle();
        expect(find.byType(ServiceCard), findsOneWidget);
        expect(find.text('单科成绩速查'), findsOneWidget);

        await tester.enterText(find.byType(ThudoTextField), '校车');
        await tester.pumpAndSettle();
        expect(find.byType(ServiceCard), findsOneWidget);
        expect(find.text('校园班车'), findsOneWidget);
      },
    );

    testWidgets(
      'keeps peer cards available below a compact notice when core catalog fails',
      (tester) async {
        addTearDown(() => tester.binding.setSurfaceSize(null));
        await tester.binding.setSurfaceSize(const Size(1200, 1000));
        var retries = 0;

        await tester.pumpWidget(
          _pageHost(
            ServiceCatalogPage(
              state: const ServiceCatalogState.error('核心服务目录暂不可用'),
              peerServices: buildPeerServiceItems(),
              onRetry: () => retries++,
              onPeerServiceTap: (_) {},
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('核心服务目录暂不可用'), findsOneWidget);
        // 24 peer - 2 deduplicated (`sports_my_records`,
        // `extra_discover_library_account`); `extra_library_traffic` remains
        // available when core `library` failed to load.
        expect(find.byType(ServiceCard), findsNWidgets(22));
        expect(find.text('我的体育预约'), findsNothing);
        expect(find.text('水木图书馆'), findsNothing);
        expect(find.text('图书馆馆情'), findsOneWidget);
        expect(find.text('校园班车'), findsOneWidget);

        await tester.tap(find.text('重试'));
        await tester.pumpAndSettle();
        expect(retries, 1);
      },
    );
  });

  group('UnifiedExtraServicesSection legacy widget', () {
    testWidgets('renders all 12 extra service entries when unfiltered', (
      tester,
    ) async {
      await tester.pumpWidget(
        _host(UnifiedExtraServicesSection(onOpen: (_) {})),
      );

      expect(find.text('扩展直达'), findsOneWidget);
      expect(find.text('12'), findsOneWidget);
      expect(allExtraServiceEntries, hasLength(12));

      for (final entry in allExtraServiceEntries) {
        expect(find.text(entry.title), findsOneWidget);
      }
    });

    testWidgets('invokes onOpen with exact destination when tapped', (
      tester,
    ) async {
      final opened = <ExtraServiceDestination>[];

      await tester.pumpWidget(
        _host(UnifiedExtraServicesSection(onOpen: opened.add)),
      );

      await tester.ensureVisible(find.text('图书馆研讨间'));
      await tester.tap(find.text('图书馆研讨间'));
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.text('宿舍订水'));
      await tester.tap(find.text('宿舍订水'));
      await tester.pumpAndSettle();

      expect(opened, [
        ExtraServiceDestination.campusLibraryRooms,
        ExtraServiceDestination.campusWater,
      ]);
    });
  });
}
