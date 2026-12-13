import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:thudo/core/core.dart';
import 'package:thudo/features/academic_extra/academic_extra_page.dart';
import 'package:thudo/features/info_portal/info_events_page.dart';
import 'package:thudo/features/info_portal/info_portal_directory_page.dart';
import 'package:thudo/features/info_portal/info_workbench_page.dart';
import 'package:thudo/state/thukit_info_portal_controller.dart';
import 'package:thukit/info_portal.dart';
import 'package:thukit/webview.dart';

class _MinimalLegacyGateway implements ThuKitInfoPortalGateway {
  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError();
}

class _FullWiringFakeGateway
    implements
        ThuKitInfoPortalServiceHallGateway,
        ThuKitInfoPortalEventFiltersGateway {
  final List<String> downloadedPdfSqids = <String>[];
  final List<List<String>> favoriteSortCalls = <List<String>>[];
  final List<({String? category, String? department})> eventQueryCalls = [];
  final List<({String? categoryCode, String? departmentCode, String? keyword})>
  addedSubscriptionRules = [];
  final List<String> deletedRuleIds = <String>[];
  final List<String> queriedAppDescriptions = <String>[];

  List<InfoEventSubscriptionRule> rules = <InfoEventSubscriptionRule>[
    const InfoEventSubscriptionRule(
      id: 'rule-1',
      categories: <String>['学术活动'],
      departments: <String>['计算机系'],
      keyword: '大模型',
    ),
  ];

  @override
  Future<InfoUserProfile> userProfile() async => const InfoUserProfile(
    userId: '2026012345',
    name: '清小华',
    unitCode: '024',
    unitName: '计算机科学与技术系',
    identityType: '硕士生',
    email: 'qxh@mails.tsinghua.edu.cn',
    rawFields: <String, String>{},
  );

  @override
  Future<InfoWorkbenchSummary> workbenchSummary() async => InfoWorkbenchSummary(
    calendar: null,
    lastLoginTime: null,
    totalTodoCount: 0,
    unreadMessageCount: 0,
    todoGroups: const <InfoWorkbenchTodoGroup>[],
    deadlines: const <InfoWorkbenchDeadline>[],
    recentUnreadMessages: const <InfoPortalMessage>[],
  );

  @override
  Future<InfoWorkbenchApps> workbenchApps() async => InfoWorkbenchApps(
    frequent: const <InfoWorkbenchApp>[],
    favorite: const <InfoWorkbenchApp>[
      InfoWorkbenchApp(
        favoriteId: 'scid-1',
        yyfwId: 'app-1',
        name: '网络学堂',
        nameEn: 'Web Learning',
        category: '教务教学',
        department: '信息化技术中心',
        url: 'https://learn.tsinghua.edu.cn/',
        mobileFriendly: true,
      ),
      InfoWorkbenchApp(
        favoriteId: 'scid-2',
        yyfwId: 'app-2',
        name: '研究生选课',
        nameEn: 'Course Selection',
        category: '教务教学',
        department: '研究生院',
        url: 'https://info.tsinghua.edu.cn/',
        mobileFriendly: false,
      ),
    ],
  );

  @override
  Future<void> updateWorkbenchFavoriteSort(List<String> scids) async {
    favoriteSortCalls.add(List<String>.from(scids));
  }

  @override
  Future<List<InfoFavoriteDepartment>> workbenchFavoriteDepartments() async =>
      const <InfoFavoriteDepartment>[];

  @override
  Future<List<InfoWorkbenchTodoGroup>> workbenchTodosMore() async =>
      const <InfoWorkbenchTodoGroup>[];

  @override
  Future<InfoWorkbenchDonePage> workbenchTodosDone({int page = 1}) async =>
      const InfoWorkbenchDonePage(
        page: 1,
        totalPages: 1,
        totalRows: 0,
        items: <InfoWorkbenchDoneTodo>[],
      );

  @override
  Future<void> clearWorkbenchTodoCache() async {}

  @override
  Future<List<InfoLoginLogEntry>> loginLogs() async =>
      const <InfoLoginLogEntry>[];

  @override
  Future<InfoEventFilters> eventFilters() async => InfoEventFilters(
    categories: <InfoEventCategoryOption>[
      InfoEventCategoryOption(code: '100', name: '前沿学术', count: 5),
      InfoEventCategoryOption(code: '800', name: '文体活动', count: 2),
    ],
    departments: const <InfoEventDepartmentOption>[
      InfoEventDepartmentOption(code: 'dept-cs', name: '计算机系'),
      InfoEventDepartmentOption(code: 'dept-ee', name: '电子系'),
    ],
  );

  @override
  Future<InfoEventPage> events({
    String? category,
    String? department,
    int page = 1,
  }) async {
    eventQueryCalls.add((category: category, department: department));
    return InfoEventPage(
      page: 1,
      totalPages: 1,
      totalRows: 1,
      hasMore: false,
      groups: <InfoEventDateGroup>[
        InfoEventDateGroup(
          dateLabel: '2026-12-14',
          events: <InfoEventItem>[
            InfoEventItem(
              id: 'evt-1',
              title: 'AI Systems Seminar',
              categoryName: '前沿学术',
              date: '2026-12-14',
              startTime: '14:00',
              endTime: '16:00',
              location: 'FIT楼',
              isFavorited: false,
            ),
          ],
        ),
      ],
    );
  }

  @override
  Future<List<InfoEventSubscriptionRule>> eventSubscriptionRules() async =>
      List<InfoEventSubscriptionRule>.from(rules);

  @override
  Future<InfoEventWriteResult> addEventSubscription({
    String? categoryCode,
    String? departmentCode,
    String? keyword,
  }) async {
    addedSubscriptionRules.add((
      categoryCode: categoryCode,
      departmentCode: departmentCode,
      keyword: keyword,
    ));
    rules = <InfoEventSubscriptionRule>[
      ...rules,
      InfoEventSubscriptionRule(
        id: 'rule-new',
        categories: categoryCode == null
            ? const <String>[]
            : <String>[categoryCode],
        departments: departmentCode == null
            ? const <String>[]
            : <String>[departmentCode],
        keyword: keyword,
      ),
    ];
    return const InfoEventWriteResult(accepted: true, message: '订阅规则已保存');
  }

  @override
  Future<void> deleteEventSubscription(String ruleId) async {
    deletedRuleIds.add(ruleId);
    rules = rules.where((r) => r.id != ruleId).toList();
  }

  @override
  Future<List<PortalAppCategoryGroup>> portalAppsAll() async =>
      <PortalAppCategoryGroup>[
        PortalAppCategoryGroup(
          categoryName: '教务教学',
          apps: const <PortalAppEntry>[
            PortalAppEntry(
              yyfwId: 'yyfw-transcript',
              roamingPath: '/f/info/portal_fg/common/roamingToApp?yyfwid=yyfw-transcript',
              name: '电子成绩单',
              categoryName: '教务教学',
              departmentName: '研究生院',
              isFavorited: false,
              mobileFriendly: true,
            ),
            PortalAppEntry(
              yyfwId: 'yyfw-card',
              roamingPath: '/f/info/portal_fg/common/roamingToApp?yyfwid=yyfw-card',
              name: '校园卡服务',
              categoryName: '教务教学',
              departmentName: '信息化技术中心',
              isFavorited: false,
              mobileFriendly: true,
            ),
          ],
        ),
      ];

  @override
  Future<InfoPortalSearchHistory> portalSearchHistory() async =>
      const InfoPortalSearchHistory(
        recentQueries: <String>['成绩单', '校园卡'],
        popularQueries: <String>['选课'],
        entries: <InfoPortalSearchHistoryEntry>[],
      );

  @override
  Future<InfoPortalFilterTree> portalFilterTree() async =>
      const InfoPortalFilterTree(
        categories: <InfoPortalFilterTreeNode>[
          InfoPortalFilterTreeNode(
            code: 'cat-1',
            name: '教务教学',
            children: <InfoPortalFilterTreeNode>[],
          ),
        ],
        departments: <InfoPortalFilterTreeNode>[
          InfoPortalFilterTreeNode(
            code: 'dept-gs',
            name: '研究生院',
            children: <InfoPortalFilterTreeNode>[],
          ),
          InfoPortalFilterTreeNode(
            code: 'dept-its',
            name: '信息化技术中心',
            children: <InfoPortalFilterTreeNode>[],
          ),
        ],
      );

  @override
  Future<InfoPortalAppDescription> portalAppDescription(String yyfwId) async {
    queriedAppDescriptions.add(yyfwId);
    return InfoPortalAppDescription(
      appId: yyfwId,
      name: '电子成绩单',
      description: '提供研究生中英文官方电子成绩单在线查验与下载服务。',
      department: '研究生院',
      contact: '62780000',
    );
  }

  @override
  Future<GraduateProgressOverview> graduateProgressOverview() async =>
      GraduateProgressOverview(sections: const <GraduateProgressSection>[]);

  @override
  Future<List<SelfPrintApplication>> selfPrintApplications(String kind) async {
    if (kind == 'transcript') {
      return const <SelfPrintApplication>[
        SelfPrintApplication(
          id: 'sqid-2026-01',
          kind: 'transcript',
          titleOrType: '中文成绩单（含绩点）',
          status: '已完成',
          createdAt: '2026-12-10 09:30',
          copies: 2,
        ),
      ];
    }
    return const <SelfPrintApplication>[];
  }

  @override
  Future<Uint8List> downloadSelfPrintTranscriptPdf(String sqid) async {
    downloadedPdfSqids.add(sqid);
    return Uint8List.fromList(<int>[0x25, 0x50, 0x44, 0x46]);
  }

  @override
  Future<GraduateEnglishTranscript> graduateEnglishTranscript() async =>
      const GraduateEnglishTranscript(
        stage: 'Master',
        undergraduateReport: 'Verified',
        courses: <GraduateEnglishCourseGrade>[
          GraduateEnglishCourseGrade(
            courseName: 'Advanced Algorithms',
            credit: 3.0,
            grade: 'A',
            gradePoint: 4.0,
            semester: '2025-2026 Autumn',
          ),
        ],
      );

  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError(
    'Unstubbed gateway call: ${invocation.memberName}',
  );
}

Widget _wrapTestApp(Widget child, ThuKitInfoPortalGateway gateway) {
  return ProviderScope(
    overrides: [
      thuKitInfoPortalProvider.overrideWith((ref) async => gateway),
    ],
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
  test(
    'serviceHallDetailUrl fallback uses /f/service/detail/<encoded>',
    () async {
      final gateway = _MinimalLegacyGateway();
      final url = await gateway.serviceHallDetailUrl('sx/123 456');
      expect(
        url,
        'https://info.tsinghua.edu.cn/f/service/detail/sx%2F123%20456',
      );
    },
  );

  test(
    'CampusWebViewRegistry converges high-risk flows and THOS URLs',
    () async {
      CampusWebViewRegistry.resetCanonicalUrlCache();
      addTearDown(() {
        CampusWebViewRegistry.debugCanonicalEntriesLoader = null;
        CampusWebViewRegistry.debugCanonicalUrlLoader = null;
        CampusWebViewRegistry.debugThosServiceUrlLoader = null;
        CampusWebViewRegistry.resetCanonicalUrlCache();
      });

      CampusWebViewRegistry.debugCanonicalUrlLoader = (flowKey) async {
        return switch (flowKey) {
          CampusWebViewRegistry.flowAccountPasswordChange =>
            'https://id.tsinghua.edu.cn/',
          CampusWebViewRegistry.flowElectricityRecharge =>
            'https://myhome.tsinghua.edu.cn/electricity',
          _ => null,
        };
      };
      CampusWebViewRegistry.debugCanonicalEntriesLoader = () async =>
          const <CampusWebViewEntry>[
            CampusWebViewEntry(
              key: CampusWebViewRegistry.flowSportsOnlinePayment,
              displayName: '体育场馆在线支付',
              displayNameKey: 'webview.sports.online_payment',
              category: 'campus',
              url: 'https://50.tsinghua.edu.cn/',
            ),
          ];
      CampusWebViewRegistry.debugThosServiceUrlLoader = (serviceId) async =>
          'https://thos.tsinghua.edu.cn/fp/view?m=fp#from=hall&serveID=$serviceId';

      expect(
        await CampusWebViewRegistry.resolveDestinationUrl(
          'account_password_change',
        ),
        'https://id.tsinghua.edu.cn/',
      );
      expect(
        await CampusWebViewRegistry.resolveDestinationUrl(
          'dorm_electricity_purchase',
        ),
        'https://myhome.tsinghua.edu.cn/electricity',
      );
      await CampusWebViewRegistry.warmCanonicalUrls();
      expect(
        CampusWebViewRegistry.cachedCanonicalUrl(
          CampusWebViewRegistry.flowSportsOnlinePayment,
        ),
        'https://50.tsinghua.edu.cn/',
      );
      expect(
        await CampusWebViewRegistry.resolveThosServiceUrl('svc-001'),
        'https://thos.tsinghua.edu.cn/fp/view?m=fp#from=hall&serveID=svc-001',
      );
    },
  );

  testWidgets(
    'GraduateProgressAndSelfPrintPage supports PDF download and English transcript tab',
    (tester) async {
      final gateway = _FullWiringFakeGateway();
      String? savedFileName;
      int? savedByteLength;
      await tester.pumpWidget(
        _wrapTestApp(
          GraduateProgressAndSelfPrintPage(
            onSavePdf: (suggestedName, bytes) async {
              savedFileName = suggestedName;
              savedByteLength = bytes.length;
              return '/tmp/$suggestedName';
            },
          ),
          gateway,
        ),
      );
      await tester.pumpAndSettle();

      // Tap 下载电子成绩单 PDF
      final downloadBtn = find.byKey(
        const ValueKey('self-print-download-pdf-sqid-2026-01'),
      );
      expect(downloadBtn, findsOneWidget);
      await tester.ensureVisible(downloadBtn);
      await tester.tap(downloadBtn);
      await tester.pumpAndSettle();
      expect(gateway.downloadedPdfSqids, <String>['sqid-2026-01']);
      expect(savedFileName, 'transcript_sqid-2026-01.pdf');
      expect(savedByteLength, 4);

      // Switch to 英文成绩单 tab
      final englishTab = find.byKey(
        const ValueKey('self-print-kind-english-transcript'),
      );
      expect(englishTab, findsOneWidget);
      await tester.ensureVisible(englishTab);
      await tester.tap(englishTab);
      await tester.pumpAndSettle();
      expect(find.text('Advanced Algorithms'), findsOneWidget);
      expect(find.text('培养阶段：Master'), findsOneWidget);
    },
  );

  testWidgets(
    'InfoWorkbenchPage shows userProfile header and reorders favorite apps',
    (tester) async {
      final gateway = _FullWiringFakeGateway();
      await tester.pumpWidget(
        _wrapTestApp(const InfoWorkbenchPage(), gateway),
      );
      await tester.pumpAndSettle();

      expect(
        find.byKey(const Key('info_workbench_user_profile_header')),
        findsOneWidget,
      );
      expect(find.text('清小华'), findsOneWidget);
      expect(find.text('个人基本信息'), findsOneWidget);

      // Switch to 常用应用 tab
      await tester.tap(find.text('常用应用'));
      await tester.pumpAndSettle();

      final moveUpBtn = find.byKey(const Key('info_workbench_fav_up_scid-2'));
      expect(moveUpBtn, findsOneWidget);
      await tester.ensureVisible(moveUpBtn);
      await tester.tap(moveUpBtn);
      await tester.pumpAndSettle();

      expect(gateway.favoriteSortCalls, <List<String>>[
        <String>['scid-2', 'scid-1'],
      ]);
    },
  );

  testWidgets(
    'InfoEventsPage uses eventFilters and manages subscription rules',
    (tester) async {
      final gateway = _FullWiringFakeGateway();
      await tester.pumpWidget(
        _wrapTestApp(const InfoEventsPage(), gateway),
      );
      await tester.pumpAndSettle();

      // Dynamic category & department pills from eventFilters()
      final catPill = find.byKey(const Key('info_events_category_100'));
      expect(catPill, findsOneWidget);
      await tester.tap(catPill);
      await tester.pumpAndSettle();

      final deptPill = find.byKey(const Key('info_events_department_dept-cs'));
      expect(deptPill, findsOneWidget);
      await tester.tap(deptPill);
      await tester.pumpAndSettle();
      expect(
        gateway.eventQueryCalls.last,
        (category: '100', department: 'dept-cs'),
      );

      // Open 订阅规则管理 dialog
      final rulesBtn = find.byKey(
        const Key('info_events_subscription_rules_button'),
      );
      await tester.ensureVisible(rulesBtn);
      await tester.tap(rulesBtn);
      await tester.pumpAndSettle();

      expect(find.text('关键词：大模型'), findsOneWidget);

      // Delete existing rule
      await tester.tap(find.byKey(const Key('info_events_delete_rule_rule-1')));
      await tester.pumpAndSettle();
      expect(gateway.deletedRuleIds, <String>['rule-1']);

      // Add a new rule
      await tester.enterText(
        find.byKey(const Key('info_events_rule_keyword_field')),
        '量子计算',
      );
      await tester.tap(find.byKey(const Key('info_events_add_rule_button')));
      await tester.pumpAndSettle();
      expect(gateway.addedSubscriptionRules.length, 1);
      expect(gateway.addedSubscriptionRules.single.keyword, '量子计算');
    },
  );

  testWidgets(
    'InfoPortalDirectoryPage shows search history, filter tree, and app description dialog',
    (tester) async {
      final gateway = _FullWiringFakeGateway();
      await tester.pumpWidget(
        _wrapTestApp(const InfoPortalDirectoryPage(), gateway),
      );
      await tester.pumpAndSettle();

      // 历史搜索 chips
      expect(find.text('历史搜索'), findsOneWidget);
      expect(
        find.byKey(const Key('info_portal_apps_history_成绩单')),
        findsOneWidget,
      );

      // 部门筛选 from portalFilterTree
      final deptFilter = find.byKey(
        const Key('info_portal_dept_filter_dept-gs'),
      );
      expect(deptFilter, findsOneWidget);
      await tester.tap(deptFilter);
      await tester.pumpAndSettle();
      expect(find.text('电子成绩单'), findsOneWidget);
      expect(find.text('校园卡服务'), findsNothing);

      // 应用详情说明 dialog
      final descBtn = find.byKey(
        const Key('info_portal_app_desc_yyfw-transcript'),
      );
      expect(descBtn, findsOneWidget);
      await tester.tap(descBtn);
      await tester.pumpAndSettle();
      expect(gateway.queriedAppDescriptions, <String>['yyfw-transcript']);
      expect(
        find.text('提供研究生中英文官方电子成绩单在线查验与下载服务。'),
        findsOneWidget,
      );
    },
  );
}
