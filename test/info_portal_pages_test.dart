import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:thudo/core/core.dart';
import 'package:thudo/features/academic_extra/academic_extra_page.dart';
import 'package:thudo/features/info_portal/info_events_page.dart';
import 'package:thudo/features/info_portal/info_portal_directory_page.dart';
import 'package:thudo/features/info_portal/info_workbench_page.dart';
import 'package:thudo/features/services/service_catalog_page.dart';
import 'package:thudo/features/services/service_models.dart';
import 'package:thudo/state/thukit_info_portal_controller.dart';
import 'package:thukit/info_portal.dart';

class _FakeInfoPortalGateway implements ThuKitInfoPortalGateway {
  @override
  Future<InfoWorkbenchSummary> workbenchSummary() async {
    return InfoWorkbenchSummary(
      calendar: const InfoAcademicCalendarState(
        termCode: '2026-2027-1',
        termName: '2026-2027学年秋季学期',
        termNameEn: '2026-2027 Autumn',
        weekLabel: '第14周',
        weekdayLabel: '星期日',
        date: '2026-12-13',
        dateLabel: '12月13日',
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
          updatedAt: '2026-12-13 09:00',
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
      deadlines: const [
        InfoWorkbenchDeadline(
          title: '退课截止',
          url: 'https://info.tsinghua.edu.cn/deadline/1',
          contentText: '距离退课截止还有 3 天',
          daysRemaining: 3,
          datePrefix: '剩余',
          dateSuffix: '天',
        ),
      ],
      unreadMessageCount: 2,
      recentUnreadMessages: const [
        InfoPortalMessage(
          id: 'msg-1',
          title: '期末考试安排通知',
          source: '教务处',
          createdAt: '2026-12-13 08:30',
          isRead: false,
        ),
      ],
      lastLoginTime: '2026-12-13 08:00:00',
    );
  }

  @override
  Future<InfoPortalMessagePage> portalMessages({
    required bool read,
    int page = 1,
  }) async {
    return InfoPortalMessagePage(
      page: page,
      totalPages: 1,
      totalRows: 1,
      items: [
        InfoPortalMessage(
          id: read ? 'msg-read-1' : 'msg-unread-1',
          title: read ? '已读校园通知' : '未读校园通知',
          source: '信息办',
          createdAt: '2026-12-13 10:00',
          isRead: read,
        ),
      ],
    );
  }

  @override
  Future<InfoPortalMessageDetail> portalMessageDetail(String msgId) async {
    return InfoPortalMessageDetail(
      id: msgId,
      title: '消息详情 $msgId',
      source: '信息办',
      createdAt: '2026-12-13 10:00',
      contentText: '正文内容',
      contentHtml: '<p>正文内容</p>',
    );
  }

  @override
  Future<void> markPortalMessageRead(String msgId) async {}

  @override
  Future<InfoWorkbenchApps> workbenchApps() async {
    return InfoWorkbenchApps(
      frequent: const [
        InfoWorkbenchApp(
          favoriteId: 'fav-1',
          yyfwId: 'yyfw-learn',
          name: '网络学堂',
          nameEn: 'Web Learning',
          category: '教学',
          department: '信息办',
          url: 'https://learn.tsinghua.edu.cn',
          mobileFriendly: true,
        ),
      ],
      favorite: const [
        InfoWorkbenchApp(
          favoriteId: 'fav-2',
          yyfwId: 'yyfw-lib',
          name: '清华图书馆',
          nameEn: 'Library',
          category: '资源',
          department: '图书馆',
          url: 'https://lib.tsinghua.edu.cn',
          mobileFriendly: true,
        ),
      ],
    );
  }

  @override
  Future<List<InfoLoginLogEntry>> loginLogs() async {
    return const [
      InfoLoginLogEntry(
        loginTime: '2026-12-13 08:00:00',
        ipAddress: '166.111.4.100',
        locationOrNote: '校园网',
      ),
    ];
  }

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
              title: '人工智能前沿论坛',
              categoryCode: category ?? '100',
              categoryName: '学术活动',
              date: '2026-12-15',
              startTime: '14:00',
              endTime: '16:00',
              location: '主楼后厅',
              publisherCode: department ?? 'cs',
              publisherName: '计算机系',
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
  }) async {
    return InfoEventPage(
      page: page,
      totalPages: 1,
      totalRows: 1,
      hasMore: false,
      groups: [
        InfoEventDateGroup(
          dateLabel: '2026-12-16',
          events: [
            InfoEventItem(
              id: 'evt-search-1',
              title: '搜索命中：$keyword',
              date: '2026-12-16',
              location: '蒙民伟楼',
            ),
          ],
        ),
      ],
    );
  }

  @override
  Future<InfoEventDetail> eventDetail(String eventId) async {
    return InfoEventDetail(
      event: InfoEventItem(
        id: eventId,
        title: '活动详情 $eventId',
        date: '2026-12-15',
      ),
      bodyText: '活动介绍正文',
      bodyHtml: '<p>活动介绍正文</p>',
      externalLinks: const ['https://www.tsinghua.edu.cn'],
      relatedEvents: const [],
    );
  }

  @override
  Future<InfoEventPage> favoriteEvents({bool past = false, int page = 1}) async {
    return InfoEventPage(
      page: page,
      totalPages: 1,
      totalRows: 1,
      hasMore: false,
      groups: [
        InfoEventDateGroup(
          dateLabel: '2026-12-20',
          events: [
            InfoEventItem(
              id: 'evt-fav-1',
              title: '已收藏校园讲座',
              date: '2026-12-20',
              isFavorited: true,
            ),
          ],
        ),
      ],
    );
  }

  @override
  Future<void> setEventFavorite(
    String eventId, {
    required bool favorited,
  }) async {}

  @override
  Future<String> exportEventIcs(InfoEventItem event) async =>
      'BEGIN:VCALENDAR\nSUMMARY:${event.title}\nEND:VCALENDAR';

  @override
  Future<List<PortalAppCategoryGroup>> portalAppsAll() async {
    return [
      PortalAppCategoryGroup(
        categoryName: '教学科研',
        apps: const [
          PortalAppEntry(
            yyfwId: 'yyfw-01',
            name: '选课系统',
            nameEn: 'Course Registration',
            categoryName: '教学科研',
            departmentName: '教务处',
            targetUrl: 'https://zhjwxk.cic.tsinghua.edu.cn',
            mobileFriendly: true,
            isFavorited: true,
            roamingPath: '/roam/01',
          ),
        ],
      ),
    ];
  }

  @override
  Future<void> setPortalAppFavorite(
    String yyfwId, {
    required bool favorited,
  }) async {}

  @override
  Future<List<DepartmentGuideUnit>> departmentGuideUnits() async {
    return const [
      DepartmentGuideUnit(code: '010', name: '教务处'),
      DepartmentGuideUnit(code: '020', name: '研究生院'),
    ];
  }

  @override
  Future<List<DepartmentPhoneEntry>> departmentPhonebook(
    String unitCode,
  ) async {
    return [
      DepartmentPhoneEntry(
        departmentName: '教务处',
        officeName: '注册中心',
        phone: '010-62780000',
        location: '新清华学堂',
        duty: '学籍与成绩服务',
      ),
    ];
  }

  @override
  Future<GraduateProgressOverview> graduateProgressOverview() async {
    return GraduateProgressOverview(
      sections: [
        GraduateProgressSection(
          title: '培养环节',
          rows: const [
            ['开题报告', '已完成'],
            ['中期检查', '进行中'],
          ],
        ),
      ],
    );
  }

}

Widget _wrapWithPortalGateway(Widget child, _FakeInfoPortalGateway gateway) {
  return ProviderScope(
    overrides: [thuKitInfoPortalProvider.overrideWith((ref) async => gateway)],
    child: MaterialApp(
      theme: ThudoTheme.light(),
      home: FTheme(
        data: FTheme.neutral.light.desktop,
        platform: FPlatformVariant.macOS,
        child: child,
      ),
    ),
  );
}

void main() {
  group('Native Info Portal pages', () {
    testWidgets('InfoWorkbenchPage renders overview, messages, and apps cleanly', (
      tester,
    ) async {
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.binding.setSurfaceSize(const Size(1200, 900));

      final gateway = _FakeInfoPortalGateway();
      await tester.pumpWidget(
        _wrapWithPortalGateway(const InfoWorkbenchPage(), gateway),
      );
      await tester.pumpAndSettle();

      expect(find.text('信息门户工作台'), findsOneWidget);
      expect(find.textContaining('2026-2027学年秋季学期'), findsOneWidget);
      expect(find.text('教务审批'), findsOneWidget);
      expect(find.text('退课截止'), findsOneWidget);

      await tester.tap(find.text('站内消息'));
      await tester.pumpAndSettle();
      expect(find.text('未读校园通知'), findsOneWidget);

      await tester.tap(find.text('常用应用'));
      await tester.pumpAndSettle();
      expect(find.text('网络学堂'), findsOneWidget);
      expect(find.text('清华图书馆'), findsOneWidget);
    });

    testWidgets('InfoEventsPage renders event list cleanly', (tester) async {
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.binding.setSurfaceSize(const Size(1200, 900));

      final gateway = _FakeInfoPortalGateway();
      await tester.pumpWidget(
        _wrapWithPortalGateway(const InfoEventsPage(), gateway),
      );
      await tester.pumpAndSettle();

      expect(find.text('人工智能前沿论坛'), findsOneWidget);
      expect(find.textContaining('主楼后厅'), findsOneWidget);
      expect(find.textContaining('2026-12-15'), findsWidgets);
    });

    testWidgets(
      'InfoPortalDirectoryPage renders apps catalog and department phonebook cleanly',
      (tester) async {
        addTearDown(() => tester.binding.setSurfaceSize(null));
        await tester.binding.setSurfaceSize(const Size(1200, 900));

        final gateway = _FakeInfoPortalGateway();
        await tester.pumpWidget(
          _wrapWithPortalGateway(const InfoPortalDirectoryPage(), gateway),
        );
        await tester.pumpAndSettle();

        expect(find.text('信息门户导航与黄页'), findsOneWidget);
        expect(find.text('选课系统'), findsOneWidget);
        expect(find.text('教学科研'), findsWidgets);

        await tester.tap(find.text('院系服务与电话'));
        await tester.pumpAndSettle();

        expect(find.text('教务处'), findsOneWidget);
        expect(find.text('研究生院'), findsOneWidget);

        await tester.tap(find.text('教务处'));
        await tester.pumpAndSettle();

        expect(find.text('注册中心'), findsOneWidget);
        expect(find.textContaining('010-62780000'), findsOneWidget);
      },
    );

    testWidgets(
      'GraduateProgressAndSelfPrintPage renders progress overview and self-print records cleanly',
      (tester) async {
        addTearDown(() => tester.binding.setSurfaceSize(null));
        await tester.binding.setSurfaceSize(const Size(1200, 900));

        final gateway = _FakeInfoPortalGateway();
        await tester.pumpWidget(
          _wrapWithPortalGateway(
            const GraduateProgressAndSelfPrintPage(),
            gateway,
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('培养环节与自助打印'), findsOneWidget);
        expect(find.text('培养环节'), findsOneWidget);
        expect(find.text('开题报告'), findsOneWidget);
        expect(find.text('已完成'), findsOneWidget);
        expect(
          find.byKey(const ValueKey('self-print-webview-apply-btn')),
          findsOneWidget,
        );
        expect(find.text('前往自助打印'), findsOneWidget);
      },
    );

    testWidgets(
      'ServiceCatalogPage exposes 信息门户增强服务 quick entries and navigates to InfoWorkbenchPage',
      (tester) async {
        addTearDown(() => tester.binding.setSurfaceSize(null));
        await tester.binding.setSurfaceSize(const Size(1280, 1200));

        final gateway = _FakeInfoPortalGateway();
        await tester.pumpWidget(
          _wrapWithPortalGateway(
            ServiceCatalogPage(
              state: ServiceCatalogState.ready(const [
                ServiceItem(
                  id: 'learn',
                  title: '网络学堂',
                  summary: '课程、公告与作业',
                  category: ServiceCategory.academics,
                  icon: ServiceIcon.grade,
                  status: ServiceStatus.available,
                  capabilities: ['read_courses'],
                ),
              ]),
            ),
            gateway,
          ),
        );
        await tester.pumpAndSettle();

        // Flattened aggregator cards replaced by direct entries.
        expect(
          find.byKey(const ValueKey<String>('info-portal-enhanced-workbench')),
          findsNothing,
        );
        expect(
          find.byKey(const ValueKey<String>('info-portal-enhanced-directory')),
          findsNothing,
        );
        expect(
          find.byKey(
            const ValueKey<String>('public-campus-campus-webview-hub'),
          ),
          findsNothing,
        );
        expect(
          find.byKey(
            const ValueKey<String>('info-portal-enhanced-portal-messages'),
          ),
          findsNothing,
        );
        expect(
          find.byKey(const ValueKey<String>('info-portal-enhanced-events')),
          findsOneWidget,
        );
        expect(
          find.byKey(
            const ValueKey<String>('info-portal-enhanced-department-guide'),
          ),
          findsOneWidget,
        );
        expect(
          find.byKey(
            const ValueKey<String>('info-portal-enhanced-portal-search'),
          ),
          findsNothing,
        );

        await tester.ensureVisible(
          find.byKey(
            const ValueKey<String>('info-portal-enhanced-department-guide'),
          ),
        );
        await tester.tap(
          find.byKey(
            const ValueKey<String>('info-portal-enhanced-department-guide'),
          ),
        );
        await tester.pumpAndSettle();

        // Opens standalone atomic InfoDepartmentGuidePage (no bundled workbench shell).
        expect(find.text('信息门户工作台'), findsNothing);
        expect(find.text('院系服务与电话'), findsWidgets);
      },
    );
  });
}
