import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:thudo/core/service_data_sync.dart';
import 'package:thudo/data/thukit_failure.dart';
import 'package:thudo/state/thukit_info_portal_controller.dart';
import 'package:thukit/info_portal.dart';

class _FakeSdkInfoPortalClient implements InfoPortalClient {
  _FakeSdkInfoPortalClient(this._pages);

  final Map<int, InfoEventPage> _pages;
  final List<int> requestedPages = <int>[];

  @override
  Future<InfoEventPage> events({
    String? category,
    String? department,
    int page = 1,
  }) async {
    requestedPages.add(page);
    return _pages[page] ??
        InfoEventPage(
          page: page,
          totalPages: _pages.length,
          totalRows: 0,
          hasMore: false,
          groups: const <InfoEventDateGroup>[],
        );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeSdkClient implements ThuKitClient {
  _FakeSdkClient(this.infoPortal);

  @override
  final _FakeSdkInfoPortalClient infoPortal;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeInfoPortalGateway implements ThuKitInfoPortalGateway {
  int workbenchSummaryReads = 0;
  int workbenchAppsReads = 0;
  int loginLogsReads = 0;
  final List<(bool read, int page)> messageQueries = [];
  final List<String> markedReadIds = [];
  final List<(String? category, String? department, int page)> eventQueries = [];
  final List<(String keyword, String scope, int page)> eventSearchQueries = [];
  final List<(String eventId, bool favorited)> eventFavoriteUpdates = [];
  final List<(String yyfwId, bool favorited)> appFavoriteUpdates = [];
  final List<String> phonebookUnitCodes = [];

  Object? Function(String operation)? failureFor;

  void _checkFailure(String operation) {
    final failure = failureFor?.call(operation);
    if (failure != null) throw failure;
  }

  @override
  Future<InfoWorkbenchSummary> workbenchSummary() async {
    workbenchSummaryReads++;
    _checkFailure('workbenchSummary');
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
    messageQueries.add((read, page));
    _checkFailure('portalMessages');
    return InfoPortalMessagePage(
      page: page,
      totalPages: 1,
      totalRows: 1,
      items: [
        InfoPortalMessage(
          id: read ? 'msg-read-1' : 'msg-unread-1',
          title: read ? '已读通知' : '未读通知',
          source: '信息办',
          createdAt: '2026-12-13 10:00',
          isRead: read,
        ),
      ],
    );
  }

  @override
  Future<InfoPortalMessageDetail> portalMessageDetail(String msgId) async {
    _checkFailure('portalMessageDetail');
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
  Future<void> markPortalMessageRead(String msgId) async {
    _checkFailure('markPortalMessageRead');
    markedReadIds.add(msgId);
  }

  @override
  Future<InfoWorkbenchApps> workbenchApps() async {
    workbenchAppsReads++;
    _checkFailure('workbenchApps');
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
          name: '图书馆',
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
    loginLogsReads++;
    _checkFailure('loginLogs');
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
    eventQueries.add((category, department, page));
    _checkFailure('events');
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
              categoryCode: category ?? 'lecture',
              categoryName: '学术讲座',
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
    eventSearchQueries.add((keyword, scope, page));
    _checkFailure('searchEvents');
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
              title: '匹配：$keyword',
              date: '2026-12-16',
            ),
          ],
        ),
      ],
    );
  }

  @override
  Future<InfoEventDetail> eventDetail(String eventId) async {
    _checkFailure('eventDetail');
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
    _checkFailure('favoriteEvents');
    return InfoEventPage(
      page: page,
      totalPages: 1,
      totalRows: 1,
      hasMore: false,
      groups: [
        InfoEventDateGroup(
          dateLabel: past ? '2026-11-01' : '2026-12-20',
          events: [
            InfoEventItem(
              id: past ? 'evt-past-1' : 'evt-fav-1',
              title: past ? '已结束收藏活动' : '即将开始收藏活动',
              date: past ? '2026-11-01' : '2026-12-20',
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
  }) async {
    _checkFailure('setEventFavorite');
    eventFavoriteUpdates.add((eventId, favorited));
  }

  @override
  Future<String> exportEventIcs(InfoEventItem event) async {
    _checkFailure('exportEventIcs');
    return 'BEGIN:VCALENDAR\nSUMMARY:${event.title}\nEND:VCALENDAR';
  }

  @override
  Future<List<PortalAppCategoryGroup>> portalAppsAll() async {
    _checkFailure('portalAppsAll');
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
  }) async {
    _checkFailure('setPortalAppFavorite');
    appFavoriteUpdates.add((yyfwId, favorited));
  }

  @override
  Future<List<DepartmentGuideUnit>> departmentGuideUnits() async {
    _checkFailure('departmentGuideUnits');
    return const [
      DepartmentGuideUnit(code: '010', name: '教务处'),
      DepartmentGuideUnit(code: '020', name: '研究生院'),
    ];
  }

  @override
  Future<List<DepartmentPhoneEntry>> departmentPhonebook(
    String unitCode,
  ) async {
    phonebookUnitCodes.add(unitCode);
    _checkFailure('departmentPhonebook');
    return [
      DepartmentPhoneEntry(
        departmentName: '教务处 ($unitCode)',
        officeName: '注册中心',
        phone: '010-62780000',
        location: '新清华学堂',
        duty: '学籍与成绩服务',
      ),
    ];
  }

  @override
  Future<GraduateProgressOverview> graduateProgressOverview() async {
    _checkFailure('graduateProgressOverview');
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

ProviderContainer _createContainer(_FakeInfoPortalGateway gateway) {
  final container = ProviderContainer(
    overrides: [thuKitInfoPortalProvider.overrideWith((ref) async => gateway)],
  );
  addTearDown(container.dispose);
  return container;
}

void main() {
  group('ThuKitInfoPortal providers', () {
    test('infoWorkbenchSummaryProvider loads snapshot and surfaces failures', () async {
      final gateway = _FakeInfoPortalGateway();
      final container = _createContainer(gateway);

      final sub = container.listen(infoWorkbenchSummaryProvider, (_, _) {});
      addTearDown(sub.close);

      final summary = await container.read(infoWorkbenchSummaryProvider.future);
      expect(summary.calendar?.termCode, '2026-2027-1');
      expect(summary.totalTodoCount, 1);
      expect(summary.todoGroups.single.appName, '教务审批');
      expect(summary.deadlines.single.daysRemaining, 3);
      expect(summary.unreadMessageCount, 2);
      expect(summary.lastLoginTime, '2026-12-13 08:00:00');
      expect(gateway.workbenchSummaryReads, 1);

      gateway.failureFor = (op) => op == 'workbenchSummary'
          ? const ThuKitFailure(service: 'info', code: 'network_unavailable')
          : null;
      container.invalidate(infoWorkbenchSummaryProvider);
      await expectLater(
        container.read(infoWorkbenchSummaryProvider.future),
        throwsA(isA<ThuKitFailure>()),
      );
    });

    test('infoWorkbenchAppsProvider and infoLoginLogsProvider load data', () async {
      final gateway = _FakeInfoPortalGateway();
      final container = _createContainer(gateway);

      final apps = await container.read(infoWorkbenchAppsProvider.future);
      expect(apps.frequent.single.yyfwId, 'yyfw-learn');
      expect(apps.favorite.single.yyfwId, 'yyfw-lib');
      expect(gateway.workbenchAppsReads, 1);

      final logs = await container.read(infoLoginLogsProvider.future);
      expect(logs.single.ipAddress, '166.111.4.100');
      expect(gateway.loginLogsReads, 1);
    });

    test('infoPortalMessagesProvider separates unread and read families', () async {
      final gateway = _FakeInfoPortalGateway();
      final container = _createContainer(gateway);

      final unreadPage = await container.read(
        infoPortalMessagesProvider(false).future,
      );
      final readPage = await container.read(
        infoPortalMessagesProvider(true).future,
      );

      expect(unreadPage.items.single.id, 'msg-unread-1');
      expect(unreadPage.items.single.isRead, isFalse);
      expect(readPage.items.single.id, 'msg-read-1');
      expect(readPage.items.single.isRead, isTrue);
      expect(gateway.messageQueries, [(false, 1), (true, 1)]);

      final resolvedGateway = await container.read(
        thuKitInfoPortalProvider.future,
      );
      final detail = await resolvedGateway.portalMessageDetail('msg-unread-1');
      expect(detail.contentText, '正文内容');
      await resolvedGateway.markPortalMessageRead('msg-unread-1');
      expect(gateway.markedReadIds, ['msg-unread-1']);
    });

    test('thuKitInfoPortalProvider exposes campus event operations', () async {
      final gateway = _FakeInfoPortalGateway();
      final container = _createContainer(gateway);

      final resolvedGateway = await container.read(
        thuKitInfoPortalProvider.future,
      );

      final page = await resolvedGateway.events(
        category: 'lecture',
        department: 'cs',
        page: 2,
      );
      expect(page.page, 2);
      final firstEvent = page.groups.single.events.single;
      expect(firstEvent.title, '人工智能前沿论坛');
      expect(gateway.eventQueries, [('lecture', 'cs', 2)]);

      final searchPage = await resolvedGateway.searchEvents('AI');
      expect(searchPage.groups.single.events.single.title, '匹配：AI');
      expect(gateway.eventSearchQueries, [('AI', 'future', 1)]);

      final detail = await resolvedGateway.eventDetail('evt-1');
      expect(detail.event.id, 'evt-1');

      final favorites = await resolvedGateway.favoriteEvents();
      expect(favorites.groups.single.events.single.isFavorited, isTrue);

      await resolvedGateway.setEventFavorite('evt-1', favorited: true);
      expect(gateway.eventFavoriteUpdates, [('evt-1', true)]);

      final ics = await resolvedGateway.exportEventIcs(firstEvent);
      expect(ics, contains('SUMMARY:人工智能前沿论坛'));
    });

    test('infoPortalAppsCatalogProvider loads grouped apps and supports favorite updates', () async {
      final gateway = _FakeInfoPortalGateway();
      final container = _createContainer(gateway);

      final groups = await container.read(infoPortalAppsCatalogProvider.future);
      expect(groups.single.categoryName, '教学科研');
      expect(groups.single.apps.single.name, '选课系统');

      final resolvedGateway = await container.read(
        thuKitInfoPortalProvider.future,
      );
      await resolvedGateway.setPortalAppFavorite('yyfw-01', favorited: false);
      expect(gateway.appFavoriteUpdates, [('yyfw-01', false)]);
    });

    test('infoDepartmentGuideUnitsProvider and infoDepartmentPhonebookProvider load directory data', () async {
      final gateway = _FakeInfoPortalGateway();
      final container = _createContainer(gateway);

      final units = await container.read(
        infoDepartmentGuideUnitsProvider.future,
      );
      expect(units.map((u) => u.code), ['010', '020']);

      final entries = await container.read(
        infoDepartmentPhonebookProvider('010').future,
      );
      expect(entries.single.officeName, '注册中心');
      expect(entries.single.phone, '010-62780000');
      expect(gateway.phonebookUnitCodes, ['010']);
    });

    test('infoGraduateProgressProvider loads graduate data', () async {
      final gateway = _FakeInfoPortalGateway();
      final container = _createContainer(gateway);
      addTearDown(container.dispose);

      final progress = await container.read(
        infoGraduateProgressProvider.future,
      );
      expect(progress.sections.single.title, '培养环节');
      expect(progress.sections.single.rows.first, ['开题报告', '已完成']);
    });

    test('infoPortalFailureMessage maps ThuKitFailure and unknown errors', () {
      const failure = ThuKitFailure(
        service: 'identity',
        code: 'session_expired',
      );
      expect(infoPortalFailureMessage(failure), thuKitErrorMessage(failure));
      expect(
        infoPortalFailureMessage(Exception('unexpected')),
        '信息门户读取失败，请稍后重试',
      );
    });

    test(
      'ServiceDataSyncBus.reset invalidates mounted account-bound INFO portal providers',
      () async {
        final gateway = _FakeInfoPortalGateway();
        final container = _createContainer(gateway);

        final subSummary = container.listen(
          infoWorkbenchSummaryProvider,
          (_, _) {},
        );
        final subLogs = container.listen(infoLoginLogsProvider, (_, _) {});
        addTearDown(subSummary.close);
        addTearDown(subLogs.close);

        await container.read(infoWorkbenchSummaryProvider.future);
        await container.read(infoLoginLogsProvider.future);
        expect(gateway.workbenchSummaryReads, 1);
        expect(gateway.loginLogsReads, 1);

        ServiceDataSyncBus.instance.reset();
        await container.read(infoWorkbenchSummaryProvider.future);
        await container.read(infoLoginLogsProvider.future);
        expect(gateway.workbenchSummaryReads, 2);
        expect(gateway.loginLogsReads, 2);
      },
    );
  });

  group('ClientInfoPortalGateway.searchEvents', () {
    test('filters by scope and scans across pages with consistent pagination metadata', () async {
      final pages = <int, InfoEventPage>{
        1: InfoEventPage(
          page: 1,
          totalPages: 2,
          totalRows: 3,
          hasMore: true,
          groups: [
            InfoEventDateGroup(
              dateLabel: '2026-12-10',
              events: [
                InfoEventItem(
                  id: 'past-ai',
                  title: 'AI 历史回顾讲座',
                  date: '2026-12-10',
                ),
              ],
            ),
            InfoEventDateGroup(
              dateLabel: '2026-12-20',
              events: [
                InfoEventItem(
                  id: 'future-music',
                  title: '新年音乐会',
                  date: '2026-12-20',
                ),
              ],
            ),
          ],
        ),
        2: InfoEventPage(
          page: 2,
          totalPages: 2,
          totalRows: 3,
          hasMore: false,
          groups: [
            InfoEventDateGroup(
              dateLabel: '2026-12-22',
              events: [
                InfoEventItem(
                  id: 'future-ai',
                  title: 'AI 前沿研讨会',
                  date: '2026-12-22',
                  location: '主楼后厅',
                ),
              ],
            ),
          ],
        ),
      };
      final fakePortal = _FakeSdkInfoPortalClient(pages);
      final gateway = ClientInfoPortalGateway(
        _FakeSdkClient(fakePortal),
        now: () => DateTime(2026, 12, 18),
      );

      // Future scope finds the page-2 match and reports consistent totals.
      final futureRes = await gateway.searchEvents('AI', scope: 'future');
      expect(fakePortal.requestedPages, [1, 2]);
      expect(futureRes.totalRows, 1);
      expect(futureRes.totalPages, 1);
      expect(futureRes.hasMore, isFalse);
      expect(futureRes.groups.single.events.single.id, 'future-ai');

      // Past scope returns only events strictly before today.
      final pastRes = await gateway.searchEvents('AI', scope: 'past');
      expect(pastRes.totalRows, 1);
      expect(pastRes.totalPages, 1);
      expect(pastRes.hasMore, isFalse);
      expect(pastRes.groups.single.events.single.id, 'past-ai');

      // All scope returns both past and future matches.
      final allRes = await gateway.searchEvents('AI', scope: 'all');
      expect(allRes.totalRows, 2);
      expect(allRes.totalPages, 1);
      expect(allRes.hasMore, isFalse);

      // Unmatched keyword reports 0 rows, 0 pages, hasMore == false.
      final emptyRes = await gateway.searchEvents('不存在的关键词', scope: 'all');
      expect(emptyRes.totalRows, 0);
      expect(emptyRes.totalPages, 0);
      expect(emptyRes.hasMore, isFalse);
      expect(emptyRes.groups, isEmpty);
    });

    test('uses campusWallTime (UTC+8) for today scope boundary comparisons', () async {
      final pages = <int, InfoEventPage>{
        1: InfoEventPage(
          page: 1,
          totalPages: 1,
          totalRows: 2,
          hasMore: false,
          groups: [
            InfoEventDateGroup(
              dateLabel: '2026-12-17',
              events: [
                InfoEventItem(
                  id: 'evt-dec-17',
                  title: 'AI 昨日讲座',
                  date: '2026-12-17',
                ),
              ],
            ),
            InfoEventDateGroup(
              dateLabel: '2026-12-18',
              events: [
                InfoEventItem(
                  id: 'evt-dec-18',
                  title: 'AI 今日讲座',
                  date: '2026-12-18',
                ),
              ],
            ),
          ],
        ),
      };
      final fakePortal = _FakeSdkInfoPortalClient(pages);
      // 2026-12-17 17:00 UTC is 2026-12-18 01:00 in Beijing (UTC+8).
      final gateway = ClientInfoPortalGateway(
        _FakeSdkClient(fakePortal),
        now: () => DateTime.utc(2026, 12, 17, 17, 0),
      );

      final futureRes = await gateway.searchEvents('AI', scope: 'future');
      expect(futureRes.groups.single.events.single.id, 'evt-dec-18');

      final pastRes = await gateway.searchEvents('AI', scope: 'past');
      expect(pastRes.groups.single.events.single.id, 'evt-dec-17');
    });
  });
}
