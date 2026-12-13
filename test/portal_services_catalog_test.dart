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
    testWidgets('filters cleanly across all four official portal groups and All', (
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

      // Native cards remain crisp and separate from portal tiles.
      expect(find.byType(ServiceCard), findsNWidgets(2));
      expect(find.text('信息门户免登录直达'), findsOneWidget);

      // Default portal group: 教务与培养 (16)
      expect(
        find.byKey(const ValueKey<String>('portal-service-grad_course_selection')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey<String>('portal-service-undergrad_course_selection')),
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

      // Switch to 财务与资助 (10)
      await tester.ensureVisible(
        find.byKey(const ValueKey<String>('portal-group-finance')),
      );
      await tester.tap(
        find.byKey(const ValueKey<String>('portal-group-finance')),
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
        find.byKey(const ValueKey<String>('portal-service-grad_course_selection')),
        findsNothing,
      );

      // Switch to 校园生活与访客 (15)
      await tester.tap(
        find.byKey(const ValueKey<String>('portal-group-campusLife')),
      );
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey<String>('portal-service-visitor_registration')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey<String>('portal-service-hospital_registration')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey<String>('portal-service-history_museum_booking')),
        findsOneWidget,
      );

      // Switch to 网信与科研工具 (15)
      await tester.tap(
        find.byKey(const ValueKey<String>('portal-group-digitalAndResearch')),
      );
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey<String>('portal-service-campus_mailbox')),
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

      // Switch to 全部 (56)
      await tester.tap(
        find.byKey(const ValueKey<String>('portal-group-all')),
      );
      await tester.pumpAndSettle();

      expect(find.text('62'), findsOneWidget);
      expect(
        find.byKey(const ValueKey<String>('portal-service-grad_course_selection')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey<String>('portal-service-campus_deepseek')),
        findsOneWidget,
      );
    });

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
        const ValueKey<String>('portal-service-grad_course_selection'),
      );
      await tester.ensureVisible(targetTile);
      await tester.tap(targetTile);
      await tester.pumpAndSettle();

      const expectedUrl =
          'https://info.tsinghua.edu.cn/f/info/portal_fg/common/roamingToApp?yyfwid=1A31E069DEC5B045258D3C2C5F77606C';
      expect(find.byType(AuthenticatedWebViewPage), findsOneWidget);
      expect(find.text('研究生选课'), findsOneWidget);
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
