import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:thudo/core/core.dart';
import 'package:thudo/features/info_portal/info_service_hall_page.dart';
import 'package:thudo/state/thukit_info_portal_controller.dart';
import 'package:thukit/info_portal.dart' as thukit;

class _FakeServiceHallGateway extends Fake
    implements ThuKitInfoPortalServiceHallGateway {
  final List<
    ({
      int currentPage,
      int perPageNum,
      String? keyword,
      String? roleCode,
      String? handlingModeCode,
    })
  >
  listQueries = [];
  final List<String> detailUrlQueries = [];
  final List<String> redirectUrlQueries = [];

  @override
  Future<thukit.InfoServiceHallCount> serviceHallCount() async {
    return const thukit.InfoServiceHallCount(
      onlineCount: 312,
      totalItems: 538,
      totalViews: 123456,
    );
  }

  @override
  Future<thukit.InfoServiceHallInitCodes> serviceHallInitCodes() async {
    return const thukit.InfoServiceHallInitCodes(
      roles: [
        thukit.InfoServiceHallCodeOption(code: 'student', name: '学生'),
        thukit.InfoServiceHallCodeOption(code: 'faculty', name: '教职工'),
      ],
      businessTypes: [],
      handlingModes: [
        thukit.InfoServiceHallCodeOption(code: 'online', name: '线上办理'),
        thukit.InfoServiceHallCodeOption(code: 'window', name: '窗口办理'),
      ],
      departments: [],
    );
  }

  @override
  Future<thukit.InfoServiceHallPage> serviceHallList({
    int currentPage = 1,
    int perPageNum = 10,
    String? keyword,
    String? roleCode,
    String? businessTypeCode,
    String? handlingModeCode,
    String? departmentCode,
    String? orderBy,
  }) async {
    listQueries.add((
      currentPage: currentPage,
      perPageNum: perPageNum,
      keyword: keyword,
      roleCode: roleCode,
      handlingModeCode: handlingModeCode,
    ));

    if (keyword != null && keyword.isNotEmpty) {
      return thukit.InfoServiceHallPage(
        currentPage: 1,
        perPage: perPageNum,
        totalRows: 1,
        totalPages: 1,
        items: [
          thukit.InfoServiceHallItem(
            sxid: 'sx-search-1',
            name: '$keyword 办理服务',
            department: '教务处',
            handlingMode: '线上办理',
            userRoles: const ['学生'],
            views: 4200,
            appId: 'yyfw-search-1',
            windowLocation: '新清华学堂一层大厅',
            detailUrl: 'https://info.tsinghua.edu.cn/detail/sx-search-1',
          ),
        ],
      );
    }

    if (currentPage == 2) {
      return const thukit.InfoServiceHallPage(
        currentPage: 2,
        perPage: 10,
        totalRows: 3,
        totalPages: 2,
        items: [
          thukit.InfoServiceHallItem(
            sxid: 'sx-3',
            name: '出国（境）审批',
            department: '国际处',
            handlingMode: '线上办理',
            userRoles: ['学生', '教职工'],
            views: 980,
            appId: 'yyfw-3',
            windowLocation: '工字厅西厅',
            detailUrl: 'https://info.tsinghua.edu.cn/detail/sx-3',
          ),
        ],
      );
    }

    return const thukit.InfoServiceHallPage(
      currentPage: 1,
      perPage: 10,
      totalRows: 3,
      totalPages: 2,
      items: [
        thukit.InfoServiceHallItem(
          sxid: 'sx-1',
          name: '中英文成绩单申请',
          department: '注册中心',
          handlingMode: '线上办理',
          userRoles: ['学生'],
          views: 15800,
          appId: 'yyfw-101',
          windowLocation: '李兆基科技大楼一层窗口',
          detailUrl: 'https://info.tsinghua.edu.cn/detail/sx-1',
        ),
        thukit.InfoServiceHallItem(
          sxid: 'sx-2',
          name: '线下档案借阅登记',
          department: '档案馆',
          handlingMode: '窗口办理',
          userRoles: ['教职工'],
          views: 320,
          windowLocation: '档案馆102室',
          detailUrl: 'https://info.tsinghua.edu.cn/detail/sx-2',
        ),
      ],
    );
  }

  @override
  Future<List<thukit.InfoServiceHallItem>> serviceHallCommonList() async {
    return const [
      thukit.InfoServiceHallItem(
        sxid: 'sx-common-1',
        name: '校园卡挂失与补办',
        department: '信息化技术中心',
        handlingMode: '线上办理',
        userRoles: ['学生', '教职工'],
        views: 28900,
        appId: 'yyfw-card',
        windowLocation: '李兆基科技大楼B1',
        detailUrl: 'https://info.tsinghua.edu.cn/detail/sx-common-1',
      ),
    ];
  }

  @override
  Future<List<thukit.InfoServiceHallItem>> serviceHallFavoritesList() async {
    return const [
      thukit.InfoServiceHallItem(
        sxid: 'sx-fav-1',
        name: '博士学位论文送审申请',
        department: '研究生院',
        handlingMode: '线上办理',
        userRoles: ['学生'],
        views: 6420,
        appId: 'yyfw-thesis',
        windowLocation: '研院学位办',
        detailUrl: 'https://info.tsinghua.edu.cn/detail/sx-fav-1',
      ),
    ];
  }

  @override
  Future<String> serviceHallDetailUrl(String sxid) async {
    detailUrlQueries.add(sxid);
    return 'https://info.tsinghua.edu.cn/f/info/portal_fg/serviceHall/detail?sxid=$sxid';
  }

  @override
  Future<String> resolveAppRedirectUrl(String yyfwIdOrRoamingUrl) async {
    redirectUrlQueries.add(yyfwIdOrRoamingUrl);
    return 'https://resolved.tsinghua.edu.cn/app/$yyfwIdOrRoamingUrl';
  }
}

Widget _wrap(Widget child, ThuKitInfoPortalGateway gateway) {
  return ProviderScope(
    overrides: [thuKitInfoPortalProvider.overrideWith((ref) async => gateway)],
    child: MaterialApp(
      theme: ThudoTheme.light(),
      home: FTheme(
        data: FTheme.neutral.light.desktop,
        platform: FPlatformVariant.macOS,
        child: FToaster(child: Scaffold(body: child)),
      ),
    ),
  );
}

void main() {
  group('InfoServiceHallPage', () {
    testWidgets(
      'renders stats bar, switches 全部/常用/收藏 tabs, searches, paginates, and opens guide/action WebViews',
      (tester) async {
        addTearDown(() => tester.binding.setSurfaceSize(null));
        await tester.binding.setSurfaceSize(const Size(1200, 960));

        final gateway = _FakeServiceHallGateway();
        final openedWebViews =
            <({String title, String url, String? subtitle})>[];

        await tester.pumpWidget(
          _wrap(
            InfoServiceHallPage(
              onOpenWebView:
                  (
                    context, {
                    required String title,
                    required String url,
                    String? subtitle,
                  }) async {
                    openedWebViews.add((
                      title: title,
                      url: url,
                      subtitle: subtitle,
                    ));
                  },
            ),
            gateway,
          ),
        );
        await tester.pumpAndSettle();

        // 1. Stats bar renders serviceHallCount metrics.
        expect(
          find.byKey(const Key('info_service_hall_stats_bar')),
          findsOneWidget,
        );
        expect(find.text('可线上办理'), findsOneWidget);
        expect(find.text('312'), findsOneWidget);
        expect(find.text('服务项目'), findsOneWidget);
        expect(find.text('538'), findsOneWidget);
        expect(find.text('累计服务师生'), findsOneWidget);
        expect(find.text('123,456'), findsOneWidget);

        // 2. All items tab renders item fields & conditional apply button.
        expect(find.text('中英文成绩单申请'), findsOneWidget);
        expect(find.text('注册中心'), findsOneWidget);
        expect(find.text('李兆基科技大楼一层窗口'), findsOneWidget);
        expect(find.text('访问 15,800'), findsOneWidget);
        expect(
          find.byKey(const Key('info_service_hall_guide_sx-1')),
          findsOneWidget,
        );
        expect(
          find.byKey(const Key('info_service_hall_apply_sx-1')),
          findsOneWidget,
        );
        // Item without appId hides 立即办理 button.
        expect(find.text('线下档案借阅登记'), findsOneWidget);
        expect(
          find.byKey(const Key('info_service_hall_guide_sx-2')),
          findsOneWidget,
        );
        expect(
          find.byKey(const Key('info_service_hall_apply_sx-2')),
          findsNothing,
        );

        // 3. Guide and Apply buttons resolve URLs and invoke WebView opener.
        await tester.ensureVisible(
          find.byKey(const Key('info_service_hall_guide_sx-1')),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('info_service_hall_guide_sx-1')));
        await tester.pumpAndSettle();
        expect(gateway.detailUrlQueries, ['sx-1']);
        expect(openedWebViews.last.url, contains('sxid=sx-1'));
        expect(openedWebViews.last.title, '中英文成绩单申请 · 办事指南');

        await tester.ensureVisible(
          find.byKey(const Key('info_service_hall_apply_sx-1')),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('info_service_hall_apply_sx-1')));
        await tester.pumpAndSettle();
        expect(
          openedWebViews.last.url,
          CampusWebViewRegistry.infoRoamingUrl('yyfw-101'),
        );
        expect(openedWebViews.last.title, '中英文成绩单申请');

        // 4. Pagination loads page 2.
        await tester.tap(
          find.byKey(const Key('info_service_hall_load_more_button')),
        );
        await tester.pumpAndSettle();
        expect(find.text('出国（境）审批'), findsOneWidget);

        // 5. Faculty role pill is filtered out; only student role pill is rendered.
        expect(
          find.byKey(const Key('info_service_hall_role_faculty')),
          findsNothing,
        );
        await tester.tap(
          find.byKey(const Key('info_service_hall_role_student')),
        );
        await tester.pumpAndSettle();
        expect(gateway.listQueries.last.roleCode, 'student');

        await tester.enterText(
          find.byKey(const Key('info_service_hall_search_field')),
          '在读证明',
        );
        await tester.tap(
          find.byKey(const Key('info_service_hall_search_button')),
        );
        await tester.pumpAndSettle();
        expect(gateway.listQueries.last.keyword, '在读证明');
        expect(find.text('在读证明 办理服务'), findsOneWidget);

        // 6. Switch to 常用服务 tab.
        await tester.tap(find.text('常用服务'));
        await tester.pumpAndSettle();
        expect(find.text('校园卡挂失与补办'), findsOneWidget);
        expect(find.text('信息化技术中心'), findsOneWidget);

        // 7. Switch to 收藏服务 tab.
        await tester.tap(find.text('收藏服务'));
        await tester.pumpAndSettle();
        expect(find.text('博士学位论文送审申请'), findsOneWidget);
        expect(find.text('研究生院'), findsOneWidget);
      },
    );
  });
}
