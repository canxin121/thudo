import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:thudo/core/core.dart';
import 'package:thudo/features/info_portal/info_events_page.dart';
import 'package:thudo/features/info_portal/info_portal_directory_page.dart';
import 'package:thudo/features/info_portal/info_workbench_page.dart';
import 'package:thudo/state/thukit_info_portal_controller.dart';
import 'package:thukit/info_portal.dart';

class _FakeExtendedInfoPortalGateway
    implements ThuKitInfoPortalExtendedGateway {
  int clearTodoCacheCalls = 0;
  final List<(String eventId, bool liked)> eventLikeUpdates = [];
  final List<(String yyfwId, bool liked)> appLikeUpdates = [];
  final List<String> eventsDayQueries = [];
  final List<String> serviceSearchQueries = [];
  final List<String> unifiedSearchQueries = [];
  final List<String> resolvedRedirectInputs = [];
  int subscribedEventsCalls = 0;

  @override
  Future<InfoWorkbenchSummary> workbenchSummary() async {
    return InfoWorkbenchSummary(
      calendar: const InfoAcademicCalendarState(
        termCode: '2026-2027-1',
        termName: '2026-2027学年秋季学期',
        termNameEn: '2026-2027 Autumn',
        weekLabel: '第14周',
        weekdayLabel: '星期一',
        date: '2026-12-14',
        dateLabel: '12月14日',
        termStartDate: '2026-09-14',
      ),
      todoGroups: [
        InfoWorkbenchTodoGroup(
          id: 'todo-1',
          appId: 'app-1',
          yyfwId: 'yyfw-1',
          appName: '教务审批',
          department: '教务处',
          count: 1,
          updatedAt: '2026-12-14 09:00',
          items: const [
            InfoWorkbenchTodoItem(
              title: '确认培养方案',
              url: 'https://info.tsinghua.edu.cn/todo/1',
              createdAt: '2026-12-12',
            ),
          ],
        ),
      ],
      totalTodoCount: 1,
      deadlines: const [],
      unreadMessageCount: 0,
      recentUnreadMessages: const [],
      lastLoginTime: '2026-12-14 08:00:00',
    );
  }

  @override
  Future<InfoWorkbenchDonePage> workbenchTodosDone({int page = 1}) async {
    return InfoWorkbenchDonePage(
      page: page,
      totalPages: 1,
      totalRows: 1,
      items: const [
        InfoWorkbenchDoneTodo(
          title: '已完成奖学金核对',
          url: 'https://info.tsinghua.edu.cn/done/1',
          createdAt: '2026-12-10 15:20',
        ),
      ],
    );
  }

  @override
  Future<List<InfoWorkbenchTodoGroup>> workbenchTodosMore() async => const [];

  @override
  Future<List<InfoFavoriteDepartment>> workbenchFavoriteDepartments() async =>
      const [
        InfoFavoriteDepartment(code: '010', name: '教务处'),
        InfoFavoriteDepartment(code: '020', name: '研究生院'),
      ];

  @override
  Future<void> clearWorkbenchTodoCache() async {
    clearTodoCacheCalls++;
  }

  @override
  Future<void> updateWorkbenchFavoriteSort(List<String> scids) async {}

  @override
  Future<InfoPortalMessagePage> portalMessages({
    required bool read,
    int page = 1,
  }) async => InfoPortalMessagePage(
    page: page,
    totalPages: 1,
    totalRows: 0,
    items: const [],
  );

  @override
  Future<InfoPortalMessageDetail> portalMessageDetail(String msgId) async =>
      InfoPortalMessageDetail(
        id: msgId,
        title: '消息',
        source: '信息办',
        createdAt: '2026-12-14',
        contentText: '正文',
        contentHtml: '<p>正文</p>',
      );

  @override
  Future<void> markPortalMessageRead(String msgId) async {}

  @override
  Future<InfoWorkbenchApps> workbenchApps() async =>
      InfoWorkbenchApps(frequent: const [], favorite: const []);

  @override
  Future<List<InfoLoginLogEntry>> loginLogs() async => const [];

  @override
  Future<InfoEventPage> events({
    String? category,
    String? department,
    int page = 1,
  }) async {
    return InfoEventPage(
      page: page,
      totalPages: 1,
      totalRows: 1,
      hasMore: false,
      groups: [
        InfoEventDateGroup(
          dateLabel: '2026-12-15',
          events: [
            InfoEventItem(
              id: 'evt-1',
              title: '量子计算专题讲座',
              categoryName: '学术活动',
              date: '2026-12-15',
              startTime: '14:00',
              endTime: '16:00',
              location: '主楼后厅',
            ),
          ],
        ),
      ],
    );
  }

  @override
  Future<InfoEventPage> searchEvents(
    String keyword, {
    String scope = 'future',
    int page = 1,
  }) async => events(page: page);

  @override
  Future<InfoEventDetail> eventDetail(String eventId) async => InfoEventDetail(
    event: InfoEventItem(id: eventId, title: '详情', date: '2026-12-15'),
    bodyText: '正文',
    bodyHtml: '<p>正文</p>',
    externalLinks: const [],
    relatedEvents: const [],
  );

  @override
  Future<InfoEventPage> favoriteEvents({bool past = false, int page = 1}) async =>
      events(page: page);

  @override
  Future<void> setEventFavorite(
    String eventId, {
    required bool favorited,
  }) async {}

  @override
  Future<String> exportEventIcs(InfoEventItem event) async => '';

  @override
  Future<List<InfoEventMonthDay>> eventsMonthCalendar({
    required int year,
    required int month,
  }) async => const [];

  @override
  Future<List<InfoEventItem>> eventsDay(String date) async {
    eventsDayQueries.add(date);
    return [
      InfoEventItem(
        id: 'evt-day-1',
        title: '单日活动示例 $date',
        date: date,
        location: '大礼堂',
      ),
    ];
  }

  @override
  Future<InfoEventPage> subscribedEvents({
    bool past = false,
    int page = 1,
  }) async {
    subscribedEventsCalls++;
    return InfoEventPage(
      page: page,
      totalPages: 1,
      totalRows: 1,
      hasMore: false,
      groups: [
        InfoEventDateGroup(
          dateLabel: '2026-12-18',
          events: [
            InfoEventItem(
              id: 'evt-sub-1',
              title: '已订阅的交叉学科论坛',
              date: '2026-12-18',
              isSubscribed: true,
            ),
          ],
        ),
      ],
    );
  }

  @override
  Future<List<InfoEventSubscriptionRule>> eventSubscriptionRules() async =>
      const [];

  @override
  Future<InfoEventWriteResult> addEventSubscription({
    String? categoryCode,
    String? departmentCode,
    String? keyword,
  }) async => const InfoEventWriteResult(accepted: true);

  @override
  Future<void> deleteEventSubscription(String ruleId) async {}

  @override
  Future<void> setEventLike(String eventId, {required bool liked}) async {
    eventLikeUpdates.add((eventId, liked));
  }

  @override
  Future<List<PortalAppCategoryGroup>> portalAppsAll() async => [
    PortalAppCategoryGroup(
      categoryName: '教学科研',
      apps: const [
        PortalAppEntry(
          yyfwId: 'yyfw-01',
          name: '选课系统',
          categoryName: '教学科研',
          departmentName: '教务处',
          mobileFriendly: true,
          isFavorited: false,
          roamingPath: '/roam/01',
        ),
      ],
    ),
  ];

  @override
  Future<void> setPortalAppFavorite(
    String yyfwId, {
    required bool favorited,
  }) async {}

  @override
  Future<List<PortalAppEntry>> portalApps({
    String? categoryCode,
    String? departmentCode,
    String? keyword,
    int page = 1,
    int pageSize = 20,
  }) async => const [];

  @override
  Future<List<PortalAppEntry>> portalSuggestedApps() async => const [];

  @override
  Future<List<String>> portalSelfFavoriteAppIds() async => const ['yyfw-01'];

  @override
  Future<void> setPortalAppLike(String yyfwId, {required bool liked}) async {
    appLikeUpdates.add((yyfwId, liked));
  }

  @override
  Future<PortalUnifiedSearchCounts> unifiedSearchCounts(String keyword) async {
    return const PortalUnifiedSearchCounts(
      allTotal: 5,
      newsTotal: 2,
      eventsTotal: 1,
      appsTotal: 1,
      personalTotal: 1,
    );
  }

  @override
  Future<PortalUnifiedSearchPage> unifiedSearch({
    required String keyword,
    int page = 1,
    int pageSize = 10,
  }) async {
    unifiedSearchQueries.add(keyword);
    return PortalUnifiedSearchPage(
      page: page,
      pageSize: pageSize,
      totalRows: 1,
      totalPages: 1,
      hasMore: false,
      items: [
        PortalUnifiedSearchItem(
          id: 'u-1',
          kind: 'news',
          title: '全站命中：$keyword 通知',
          department: '教务处',
          publishedAt: '2026-12-14',
          summary: '关于 $keyword 的最新安排',
          url: 'https://info.tsinghua.edu.cn/news/1',
        ),
      ],
    );
  }

  @override
  Future<List<DepartmentGuideUnit>> departmentGuideUnits() async => const [
    DepartmentGuideUnit(code: '010', name: '教务处'),
  ];

  @override
  Future<List<DepartmentPhoneEntry>> departmentPhonebook(
    String unitCode,
  ) async => const [];

  @override
  Future<List<DepartmentServiceItem>> departmentServiceItems(
    String unitCode,
  ) async => const [];

  @override
  Future<List<DepartmentServiceItem>> searchDepartmentServiceItems(
    String keyword,
  ) async {
    serviceSearchQueries.add(keyword);
    return [
      DepartmentServiceItem(
        id: 'svc-1',
        title: '$keyword 办理指南',
        departmentName: '教务处注册中心',
        location: '新清华学堂',
        phone: '010-62780000',
        onlineUrl: 'https://info.tsinghua.edu.cn/svc/1',
        description: '在线提交申请并预约领取。',
      ),
    ];
  }

  @override
  Future<List<InfoHomeNewsItem>> homeNews(String channelId) async => const [];

  @override
  Future<bool> newsIsLike(String xxid) async => false;

  @override
  Future<InfoDownloadedFile> downloadNewsAttachment(String fileId) async =>
      InfoDownloadedFile(bytes: Uint8List(0));

  @override
  Future<GraduateProgressOverview> graduateProgressOverview() async =>
      GraduateProgressOverview(sections: const []);

  @override
  Future<List<SelfPrintApplication>> selfPrintApplications(String kind) async =>
      const [];

  @override
  Future<Uint8List> downloadSelfPrintTranscriptPdf(String sqid) async =>
      Uint8List(0);

  @override
  Future<GraduateEnglishTranscript> graduateEnglishTranscript() async =>
      const GraduateEnglishTranscript(stage: 'master', courses: []);

  @override
  Future<InfoUserProfile> userProfile() async => const InfoUserProfile(
    userId: '2024000001',
    name: '测试同学',
    rawFields: <String, String>{},
  );

  @override
  Future<String> resolveAppRedirectUrl(String yyfwIdOrRoamingUrl) async {
    resolvedRedirectInputs.add(yyfwIdOrRoamingUrl);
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
  group('Info Portal cb981e1 upgrade', () {
    testWidgets(
      'InfoWorkbenchPage shows favorite departments, switches 待办/已办, and clears cache',
      (tester) async {
        addTearDown(() => tester.binding.setSurfaceSize(null));
        await tester.binding.setSurfaceSize(const Size(1200, 900));

        final gateway = _FakeExtendedInfoPortalGateway();
        await tester.pumpWidget(_wrap(const InfoWorkbenchPage(), gateway));
        await tester.pumpAndSettle();

        expect(
          find.byKey(const Key('info_workbench_favorite_departments_strip')),
          findsOneWidget,
        );
        expect(find.text('收藏部门'), findsOneWidget);
        expect(find.text('研究生院'), findsOneWidget);
        expect(find.text('教务审批'), findsOneWidget);

        await tester.tap(
          find.byKey(const Key('info_workbench_todos_done_pill')),
        );
        await tester.pumpAndSettle();
        expect(find.text('已完成奖学金核对'), findsOneWidget);

        await tester.tap(
          find.byKey(const Key('info_workbench_clear_cache_button')),
        );
        await tester.pumpAndSettle();
        expect(gateway.clearTodoCacheCalls, 1);
      },
    );

    testWidgets(
      'InfoEventsPage supports event like, subscribed events tab, and date picker pill',
      (tester) async {
        addTearDown(() => tester.binding.setSurfaceSize(null));
        await tester.binding.setSurfaceSize(const Size(1200, 900));

        final gateway = _FakeExtendedInfoPortalGateway();
        await tester.pumpWidget(_wrap(const InfoEventsPage(), gateway));
        await tester.pumpAndSettle();

        expect(find.text('量子计算专题讲座'), findsOneWidget);
        expect(
          find.byKey(const Key('info_events_date_picker_pill')),
          findsOneWidget,
        );

        await tester.tap(find.byKey(const Key('info_event_like_evt-1')));
        await tester.pumpAndSettle();
        expect(gateway.eventLikeUpdates, [('evt-1', true)]);

        await tester.tap(find.byKey(const Key('info_events_subscribed_pill')));
        await tester.pumpAndSettle();
        expect(gateway.subscribedEventsCalls, 1);
        expect(find.text('已订阅的交叉学科论坛'), findsOneWidget);
      },
    );

    testWidgets(
      'InfoPortalDirectoryPage supports app like, service guide search, and unified search',
      (tester) async {
        addTearDown(() => tester.binding.setSurfaceSize(null));
        await tester.binding.setSurfaceSize(const Size(1200, 900));

        final gateway = _FakeExtendedInfoPortalGateway();
        await tester.pumpWidget(
          _wrap(const InfoPortalDirectoryPage(), gateway),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(const Key('info_portal_app_like_yyfw-01')));
        await tester.pumpAndSettle();
        expect(gateway.appLikeUpdates, [('yyfw-01', true)]);

        await tester.tap(find.text('院系服务与电话'));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.byKey(const Key('info_portal_dept_search_field')),
          '成绩单',
        );
        await tester.tap(
          find.byKey(const Key('info_portal_service_search_button')),
        );
        await tester.pumpAndSettle();
        expect(gateway.serviceSearchQueries, ['成绩单']);
        expect(find.text('成绩单 办理指南'), findsOneWidget);

        await tester.tap(find.text('全站搜索'));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.byKey(const Key('info_portal_unified_search_field')),
          '选课',
        );
        await tester.tap(
          find.byKey(const Key('info_portal_unified_search_button')),
        );
        await tester.pumpAndSettle();
        expect(gateway.unifiedSearchQueries, ['选课']);
        expect(find.text('全部 (5)'), findsOneWidget);
        expect(find.text('全站命中：选课 通知'), findsOneWidget);
      },
    );
  });
}
