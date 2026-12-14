import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:forui/forui.dart';
import 'package:thudo/core/core.dart';
import 'package:thudo/features/services/extra_campus_services_page.dart';
import 'package:thudo/features/services/p2_campus_read_views.dart';
import 'package:thudo/features/services/peer_service_registry.dart';
import 'package:thudo/features/services/service_catalog_page.dart';
import 'package:thudo/features/services/service_models.dart';
import 'package:thudo/features/services/widgets/service_card.dart';

Widget _pageHost(Widget child) => MaterialApp(
  theme: ThudoTheme.light(),
  home: FTheme(
    data: FTheme.neutral.light.desktop,
    platform: FPlatformVariant.macOS,
    child: child,
  ),
);

const _sampleNativeServices = [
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
  tearDown(() {
    AppWebViewBridge.instance.reset();
  });

  group('Info Portal registry integrity', () {
    test('registers all 56 high-frequency portal shortcuts backed by exact CampusWebViewRegistry URLs', () {
      expect(allInfoPortalServices, hasLength(62));
      expect(infoPortalServiceById, hasLength(62));

      expect(
        infoPortalServicesForGroup(InfoPortalGroup.academics),
        hasLength(18),
      );
      expect(
        infoPortalServicesForGroup(InfoPortalGroup.finance),
        hasLength(11),
      );
      expect(
        infoPortalServicesForGroup(InfoPortalGroup.campusLife),
        hasLength(17),
      );
      expect(
        infoPortalServicesForGroup(InfoPortalGroup.digitalAndResearch),
        hasLength(16),
      );

      for (final spec in allInfoPortalServices) {
        final dest = CampusWebViewRegistry.findById(spec.destinationId);
        expect(
          dest,
          isNotNull,
          reason: '${spec.destinationId} must exist in CampusWebViewRegistry',
        );
        expect(spec.url, dest!.url);
        expect(spec.yyfwid, dest.yyfwid);
        if (spec.yyfwid != null) {
          expect(
            spec.url,
            CampusWebViewRegistry.infoRoamingUrl(spec.yyfwid!),
          );
        }
      }

      // Existing native peer contracts remain untouched.
      expect(allPeerServices, hasLength(24));
      expect(allDashboardServiceLabels, hasLength(33));
    });
  });

  group('InfoPortalServicesSection category & search filtering', () {
    testWidgets(
      'filters portal shortcuts uniformly via top ServiceCategoryFilter without secondary tabs',
      (tester) async {
        addTearDown(() => tester.binding.setSurfaceSize(null));
        await tester.binding.setSurfaceSize(const Size(1280, 1000));

        await tester.pumpWidget(
          _pageHost(
            ServiceCatalogPage(
              state: ServiceCatalogState.ready(_sampleNativeServices),
              availableCategories: const [
                ServiceCategory.academics,
                ServiceCategory.administration,
                ServiceCategory.campus,
                ServiceCategory.life,
                ServiceCategory.connectivity,
                ServiceCategory.library,
              ],
              onServiceTap: (_) {},
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Unified flat catalog: no secondary section headers or portal group tabs.
        expect(find.byType(ServiceCard), findsNWidgets(2));
        expect(find.text('实时概况'), findsNothing);
        expect(find.text('常用服务'), findsNothing);
        expect(find.text('信息门户'), findsNothing);
        expect(find.text('信息门户免登录直达'), findsNothing);
        expect(find.byKey(const ValueKey<String>('portal-group-all')), findsNothing);
        expect(find.byKey(const ValueKey<String>('portal-group-finance')), findsNothing);

        // Native-duplicated portal shortcuts are hidden from catalog render.
        expect(
          find.byKey(const ValueKey<String>('portal-service-grad_course_selection')),
          findsNothing,
        );
        expect(
          find.byKey(const ValueKey<String>('portal-service-undergrad_course_selection')),
          findsNothing,
        );
        expect(
          find.byKey(const ValueKey<String>('portal-service-campus_mailbox')),
          findsNothing,
        );

        // Initial collapsed state renders the first 12 deduplicated portal entries.
        expect(
          find.byKey(const ValueKey<String>('portal-service-chinese_transcript')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey<String>('portal-service-grad_pre_graduation')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey<String>('portal-service-online_payment')),
          findsNothing,
        );
        expect(find.text('展开其余 39 项'), findsOneWidget);

        // Filter by top-level 教学教务 (academics)
        await tester.tap(
          find.byKey(const ValueKey<String>('service-category-academics')),
        );
        await tester.pumpAndSettle();

        expect(
          find.byKey(const ValueKey<String>('portal-service-grad_pre_graduation')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey<String>('portal-service-campus_deepseek')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey<String>('portal-service-online_payment')),
          findsNothing,
        );

        // Filter by top-level 事务办理 / 财务与行政 (administration)
        await tester.tap(
          find.byKey(const ValueKey<String>('service-category-administration')),
        );
        await tester.pumpAndSettle();

        expect(
          find.byKey(const ValueKey<String>('portal-service-online_payment')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey<String>('portal-service-self_service_reimbursement')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey<String>('portal-service-chinese_transcript')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey<String>('portal-service-grad_pre_graduation')),
          findsNothing,
        );

        // Filter by top-level 校园综合 (campus)
        await tester.tap(
          find.byKey(const ValueKey<String>('service-category-campus')),
        );
        await tester.pumpAndSettle();

        expect(
          find.byKey(const ValueKey<String>('portal-service-visitor_registration')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey<String>('portal-service-history_museum_booking')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey<String>('portal-service-online_payment')),
          findsNothing,
        );

        // Filter by top-level 生活服务 (life)
        await tester.tap(
          find.byKey(const ValueKey<String>('service-category-life')),
        );
        await tester.pumpAndSettle();

        expect(
          find.byKey(const ValueKey<String>('portal-service-hospital_registration')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey<String>('portal-service-dorm_repair')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey<String>('portal-service-visitor_registration')),
          findsNothing,
        );

        // Filter by top-level 网络连接 (connectivity)
        await tester.tap(
          find.byKey(const ValueKey<String>('service-category-connectivity')),
        );
        await tester.pumpAndSettle();

        expect(
          find.byKey(const ValueKey<String>('portal-service-account_password_change')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey<String>('portal-service-campus_webvpn')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey<String>('portal-service-campus_deepseek')),
          findsNothing,
        );

        // Switch back to 全部 and expand all 51 deduplicated portal shortcuts
        await tester.tap(
          find.byKey(const ValueKey<String>('service-category-all')),
        );
        await tester.pumpAndSettle();

        await tester.ensureVisible(find.text('展开其余 39 项'));
        await tester.tap(find.text('展开其余 39 项'));
        await tester.pumpAndSettle();

        expect(find.text('收起部分入口'), findsOneWidget);
        expect(
          find.byKey(const ValueKey<String>('portal-service-chinese_transcript')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey<String>('portal-service-campus_deepseek')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey<String>('portal-service-account_password_change')),
          findsOneWidget,
        );
      },
    );

    testWidgets('searches across all portal groups from ServiceCatalogPage search bar', (
      tester,
    ) async {
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.binding.setSurfaceSize(const Size(1280, 1000));

      await tester.pumpWidget(
        _pageHost(
          ServiceCatalogPage(
            state: ServiceCatalogState.ready(_sampleNativeServices),
            onServiceTap: (_) {},
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Search for a digital tool while default group is 教务与培养
      await tester.enterText(find.byType(ThudoTextField), 'DeepSeek');
      await tester.pumpAndSettle();

      expect(find.text('没有匹配服务'), findsNothing);
      expect(
        find.byKey(const ValueKey<String>('portal-service-campus_deepseek')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey<String>('portal-service-grad_course_selection')),
        findsNothing,
      );

      // Search for visitor registration
      await tester.enterText(find.byType(ThudoTextField), '亲友来访');
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey<String>('portal-service-visitor_registration')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey<String>('portal-service-campus_deepseek')),
        findsNothing,
      );

      // Search for direct URL destination
      await tester.enterText(find.byType(ThudoTextField), '修改密码');
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey<String>('portal-service-account_password_change')),
        findsOneWidget,
      );
    });
  });

  group('Info Portal authenticated WebView handoff', () {
    testWidgets('tapping an SSO roaming portal shortcut opens full-page AuthenticatedWebViewPage with exact yyfwid URL', (
      tester,
    ) async {
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.binding.setSurfaceSize(const Size(1280, 1000));

      String? capturedUrl;
      AppWebViewBridge.instance.registerSessionLoader(
        (targetUrl) async => CampusWebViewSession(
          targetUrl: targetUrl,
          authenticated: true,
        ),
      );
      AppWebViewBridge.instance.configureTestingOverrides(
        webViewBuilder: (context, webViewCtx) {
        capturedUrl = webViewCtx.currentUrl;
          return Center(child: Text('PORTAL_WEBVIEW:${webViewCtx.currentUrl}'));
        },
      );

      await tester.pumpWidget(
        _pageHost(
          ServiceCatalogPage(
            state: ServiceCatalogState.ready(_sampleNativeServices),
            onServiceTap: (_) {},
          ),
        ),
      );
      await tester.pumpAndSettle();

      final targetTile = find.byKey(
        const ValueKey<String>('portal-service-chinese_transcript'),
      );
      await tester.ensureVisible(targetTile);
      await tester.tap(targetTile);
      await tester.pumpAndSettle();

      const expectedUrl =
          'https://info.tsinghua.edu.cn/f/info/portal_fg/common/roamingToApp?yyfwid=E35232808C08C8C5F199F13BF6B7F5D0';
      expect(find.byType(AuthenticatedWebViewPage), findsOneWidget);
      expect(find.text('中文成绩单'), findsOneWidget);
      expect(capturedUrl, expectedUrl);
      expect(find.text('PORTAL_WEBVIEW:$expectedUrl'), findsOneWidget);
    });

    testWidgets('tapping a direct-URL portal shortcut opens full-page AuthenticatedWebViewPage with exact URL', (
      tester,
    ) async {
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.binding.setSurfaceSize(const Size(1280, 1000));

      String? capturedUrl;
      AppWebViewBridge.instance.registerSessionLoader(
        (targetUrl) async => CampusWebViewSession(
          targetUrl: targetUrl,
          authenticated: true,
        ),
      );
      AppWebViewBridge.instance.configureTestingOverrides(
        webViewBuilder: (context, webViewCtx) {
        capturedUrl = webViewCtx.currentUrl;
          return Center(child: Text('PORTAL_WEBVIEW:${webViewCtx.currentUrl}'));
        },
      );

      await tester.pumpWidget(
        _pageHost(
          ServiceCatalogPage(
            state: ServiceCatalogState.ready(_sampleNativeServices),
            onServiceTap: (_) {},
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(ThudoTextField), '修改密码');
      await tester.pumpAndSettle();

      final targetTile = find.byKey(
        const ValueKey<String>('portal-service-account_password_change'),
      );
      await tester.ensureVisible(targetTile);
      await tester.tap(targetTile);
      await tester.pumpAndSettle();

      expect(find.byType(AuthenticatedWebViewPage), findsOneWidget);
      expect(find.text('统一身份修改密码'), findsOneWidget);
      expect(capturedUrl, CampusWebViewRegistry.accountPasswordChangeUrl);
    });
  });

  group('Promoted first-class peer service cards', () {
    testWidgets(
      'surfaces 选课查询, 清华邮箱 and 清华云盘 in ServiceCatalogPage and opens dialogs via openPeerService',
      (tester) async {
        addTearDown(() => tester.binding.setSurfaceSize(null));
        await tester.binding.setSurfaceSize(const Size(1280, 1000));

        await tester.pumpWidget(
          ProviderScope(
            child: _pageHost(
              Builder(
                builder: (context) => ServiceCatalogPage(
                  state: ServiceCatalogState.ready(_sampleNativeServices),
                  peerServices: buildPeerServiceItems(),
                  onServiceTap: (_) {},
                  onPeerServiceTap: (service) =>
                      openPeerService(context, service.id),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // 1. Search and open 选课查询
        await tester.enterText(find.byType(ThudoTextField), '选课查询');
        await tester.pumpAndSettle();
        final courseSelectionCard = find.widgetWithText(ServiceCard, '选课查询');
        expect(courseSelectionCard, findsOneWidget);
        await tester.tap(courseSelectionCard);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 250));
        expect(find.byType(CourseSelectionReadDialog), findsOneWidget);

        // Close dialog
        Navigator.of(tester.element(find.byType(CourseSelectionReadDialog)))
            .pop();
        await tester.pumpAndSettle();

        // 2. Search and open 清华邮箱
        await tester.enterText(find.byType(ThudoTextField), '清华邮箱');
        await tester.pumpAndSettle();
        final mailCard = find.widgetWithText(ServiceCard, '清华邮箱');
        expect(mailCard, findsOneWidget);
        await tester.tap(mailCard);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 250));
        expect(find.byType(CampusMailReadDialog), findsOneWidget);

        // Close dialog
        Navigator.of(tester.element(find.byType(CampusMailReadDialog))).pop();
        await tester.pumpAndSettle();

        // 3. Verify 清华云盘 is searchable and maps to cloud tab index 5
        await tester.enterText(find.byType(ThudoTextField), '清华云盘');
        await tester.pumpAndSettle();
        expect(find.widgetWithText(ServiceCard, '清华云盘'), findsOneWidget);
        expect(peerServiceById['extra_cloud']?.extraTabIndex, 5);
      },
    );
  });
}
