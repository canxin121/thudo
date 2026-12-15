import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:thudo/core/core.dart';
import 'package:thudo/data/thukit_news_read.dart';
import 'package:thudo/features/info_portal/info_department_page.dart';
import 'package:thudo/features/info_portal/info_events_page.dart';
import 'package:thudo/features/info_portal/info_news_page.dart';
import 'package:thudo/features/info_portal/info_portal_directory_page.dart';
import 'package:thudo/features/info_portal/info_service_hall_page.dart';
import 'package:thudo/features/info_portal/info_workbench_page.dart';
import 'package:thudo/state/thukit_info_portal_controller.dart';
import 'package:thudo/state/thukit_news_controller.dart';
import 'package:thukit/info_portal.dart' hide InfoServiceHallPage;
import 'package:thukit/news.dart' as news_sdk;
import 'package:thukit/read.dart' as provenance;

class _LegacyMinimalGateway implements ThuKitInfoPortalGateway {
  @override
  Future<InfoWorkbenchSummary> workbenchSummary() async => InfoWorkbenchSummary(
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
    todoGroups: const [],
    totalTodoCount: 0,
    deadlines: const [],
    unreadMessageCount: 0,
    recentUnreadMessages: const [],
    lastLoginTime: '2026-12-14 08:00:00',
  );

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
        title: 'msg',
        source: 'sys',
        createdAt: '2026-12-14',
        contentText: '',
        contentHtml: '',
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
  }) async => InfoEventPage(
    page: page,
    totalPages: 1,
    totalRows: 0,
    hasMore: false,
    groups: const [],
  );

  @override
  Future<InfoEventPage> searchEvents(
    String keyword, {
    String scope = 'future',
    int page = 1,
  }) async => events(page: page);

  @override
  Future<InfoEventDetail> eventDetail(String eventId) async => InfoEventDetail(
    event: InfoEventItem(id: eventId, title: '活动', date: '2026-12-14'),
    bodyText: '',
    bodyHtml: '',
    externalLinks: const [],
    relatedEvents: const [],
  );

  @override
  Future<InfoEventPage> favoriteEvents({bool past = false, int page = 1}) async =>
      events(page: page);

  @override
  Future<void> setEventFavorite(String eventId, {required bool favorited}) async {}

  @override
  Future<String> exportEventIcs(InfoEventItem event) async => '';

  @override
  Future<List<PortalAppCategoryGroup>> portalAppsAll() async => const [];

  @override
  Future<void> setPortalAppFavorite(
    String yyfwId, {
    required bool favorited,
  }) async {}

  @override
  Future<List<DepartmentGuideUnit>> departmentGuideUnits() async => const [];

  @override
  Future<List<DepartmentPhoneEntry>> departmentPhonebook(
    String unitCode,
  ) async => const [];

  @override
  Future<GraduateProgressOverview> graduateProgressOverview() async =>
      GraduateProgressOverview(sections: const []);

  @override
  Future<List<SelfPrintApplication>> selfPrintApplications(String kind) async =>
      const [];
}

class _FakeRichInfoPortalGateway extends _LegacyMinimalGateway
    with ThuKitInfoPortalRichGatewayMixin {
  final List<String> translatedXxids = [];
  final List<List<String>> newsMediaQueries = [];
  final List<List<String>> eventMediaQueries = [];
  final List<String> weekCalendarDates = [];
  final List<String> favByDayQueries = [];
  final List<String> favByMonthQueries = [];
  final List<String> recordedSearches = [];
  final List<String> searchTipQueries = [];
  final List<(String key, String value)> savedPreferences = [];
  final List<String> savedLanguages = [];
  final Set<String> favoriteDeptCodes = <String>{'jwc'};

  @override
  Future<Map<String, dynamic>> aiTranslateNews(String xxid) async {
    translatedXxids.add(xxid);
    return <String, dynamic>{
      'xxid': xxid,
      'title': 'Translated Notice Title',
      'content_text': 'This is the AI translated body content.',
      'content_html': '<p>This is the AI translated body content.</p>',
      'source_language': 'zh',
      'target_language': 'en',
    };
  }

  @override
  Future<List<Map<String, dynamic>>> newsBanner({String? lmid}) async =>
      const <Map<String, dynamic>>[
        {
          'id': 'banner-1',
          'title': '门户置顶横幅通知',
          'image_url': 'https://info.tsinghua.edu.cn/uploads/banner-1.jpg',
          'link_url': 'https://info.tsinghua.edu.cn/f/info/banner-1',
          'sort_order': 1,
        },
      ];

  @override
  Future<List<Map<String, dynamic>>> newsDepartments(String lmid) async =>
      const <Map<String, dynamic>>[
        {'dwmc': '教务处', 'dwh': '001'},
      ];

  @override
  Future<List<Map<String, dynamic>>> newsSubcategories(String lmid) async =>
      const <Map<String, dynamic>>[
        {'lmmc': '教学通知', 'lmid': 'lm1'},
      ];

  @override
  Future<List<Map<String, dynamic>>> newsMedia(List<String> xxids) async {
    newsMediaQueries.add(List<String>.from(xxids));
    return xxids
        .map(
          (id) => <String, dynamic>{
            'xxid': id,
            'media_type': 'video',
            'url': '',
            'cover_url': null,
            'title': '新闻媒体 $id',
          },
        )
        .toList(growable: false);
  }

  @override
  Future<List<Map<String, dynamic>>> eventMedia(List<String> hdrcIds) async {
    eventMediaQueries.add(List<String>.from(hdrcIds));
    return hdrcIds
        .map(
          (id) => <String, dynamic>{
            'hdrc_id': id,
            'media_type': 'video',
            'url': '',
            'cover_url': null,
            'title': '活动媒体 $id',
          },
        )
        .toList(growable: false);
  }

  @override
  Future<Map<String, dynamic>> recentNews({
    String oType = 'all',
    int page = 1,
    int pageSize = 20,
  }) async => <String, dynamic>{
    'feed': 'recent',
    'items': <Map<String, dynamic>>[
      {
        'id': 'recent-1',
        'title': '最新动态测试通知',
        'link': 'https://info.tsinghua.edu.cn/f/info/recent-1',
        'published_at': '2026-12-14',
        'source': '信息办',
        'topped': false,
        'channel': 'all',
        'favorited': false,
        'category_name': '综合',
      },
    ],
  };

  @override
  Future<List<Map<String, dynamic>>> eventWeekCalendar(String dateStr) async {
    weekCalendarDates.add(dateStr);
    return const <Map<String, dynamic>>[
      {
        'date': '2026-12-14',
        'count': 0,
        'weekday': '周一',
        'events': <Map<String, dynamic>>[],
      },
      {
        'date': '2026-12-15',
        'count': 1,
        'weekday': '周二',
        'events': <Map<String, dynamic>>[
          {
            'id': 'evt-week-1',
            'title': '周视图学术讲座',
            'date': '2026-12-15',
            'start_time': '14:00',
            'end_time': '16:00',
            'location': '主楼后厅',
            'organizer': '计算机系',
            'tags': <String>[],
            'is_favorited': false,
          },
        ],
      },
    ];
  }

  @override
  Future<Map<String, dynamic>> eventAttachmentUrl(String wjid) async =>
      <String, dynamic>{
        'url': 'https://info.tsinghua.edu.cn/attachments/$wjid.pdf',
      };

  @override
  Future<List<InfoEventItem>> favoriteEventsByDay(String day) async {
    favByDayQueries.add(day);
    return <InfoEventItem>[
      InfoEventItem(
        id: 'fav-day-1',
        title: '按日收藏活动',
        date: day,
        isFavorited: true,
      ),
    ];
  }

  @override
  Future<List<InfoEventItem>> favoriteEventsByMonth(String month) async {
    favByMonthQueries.add(month);
    return <InfoEventItem>[
      InfoEventItem(
        id: 'fav-month-1',
        title: '按月收藏活动',
        date: '$month-14',
        isFavorited: true,
      ),
    ];
  }

  @override
  Future<List<PortalAppCategoryGroup>> portalAppsAll() async => [
    PortalAppCategoryGroup(
      categoryName: '教学',
      apps: const [
        PortalAppEntry(
          yyfwId: 'app-liked-1',
          name: '选课系统',
          departmentName: '教务处',
          categoryName: '教学',
          mobileFriendly: true,
          isFavorited: false,
          roamingPath: '/roam/liked-1',
        ),
        PortalAppEntry(
          yyfwId: 'app-other-2',
          name: '图书馆预约',
          departmentName: '图书馆',
          categoryName: '教学',
          mobileFriendly: true,
          isFavorited: false,
          roamingPath: '/roam/other-2',
        ),
      ],
    ),
  ];

  @override
  Future<List<PortalAppEntry>> recommendedApps() async => const [
    PortalAppEntry(
      yyfwId: 'rec-1',
      name: '推荐教务助手',
      departmentName: '教务处',
      categoryName: '教学',
      mobileFriendly: true,
      isFavorited: false,
      roamingPath: '/roam/rec-1',
    ),
  ];

  @override
  Future<List<PortalAppEntry>> hotApps() async => const [
    PortalAppEntry(
      yyfwId: 'hot-1',
      name: '热门成绩查询',
      departmentName: '教务处',
      categoryName: '教学',
      mobileFriendly: true,
      isFavorited: false,
      roamingPath: '/roam/hot-1',
    ),
  ];

  @override
  Future<List<String>> selfLikedApps() async => const ['app-liked-1'];

  @override
  Future<Map<String, dynamic>> recordSearchHistory(String keyword) async {
    recordedSearches.add(keyword);
    return const {'ok': true};
  }

  @override
  Future<List<Map<String, dynamic>>> serviceSearchTips(String query) async {
    searchTipQueries.add(query);
    return const <Map<String, dynamic>>[
      {'name': '在读证明办理'},
    ];
  }

  @override
  Future<List<Map<String, dynamic>>> serviceDepartments() async =>
      const <Map<String, dynamic>>[
        {'code': 'dept_jwc', 'name': '教务处'},
        {'code': 'dept_yjs', 'name': '研究生院'},
      ];

  @override
  Future<List<Map<String, dynamic>>> serviceHallNotices() async =>
      const <Map<String, dynamic>>[
        {'title': '寒假期间服务大厅窗口值班通知', 'time': '2026-12-14'},
      ];

  @override
  Future<void> setProfilePreference({
    required String key,
    required String value,
  }) async {
    savedPreferences.add((key, value));
  }

  @override
  Future<void> setPortalLanguage(String lang) async {
    savedLanguages.add(lang);
  }

  @override
  Future<List<InfoWorkbenchApp>> commonServicesList() async => const [
    InfoWorkbenchApp(
      favoriteId: '',
      yyfwId: 'cs-1',
      name: '一卡通充值服务',
      nameEn: 'Campus Card Top-Up',
      category: '生活服务',
      department: '后勤处',
      url: 'https://card.tsinghua.edu.cn',
      mobileFriendly: true,
    ),
  ];

  @override
  Future<List<DepartmentGuideUnit>> departmentGuideUnits() async => const [
    DepartmentGuideUnit(code: 'jwc', name: '教务处'),
    DepartmentGuideUnit(code: 'cs', name: '计算机系'),
  ];

  @override
  Future<Map<String, dynamic>> departmentInfo(String code) async =>
      <String, dynamic>{
        'code': code,
        'dwh': 'DWH_$code',
        'dwmc': code == 'jwc' ? '教务处子站' : '部门_$code',
        'jj': '负责全校本科教学管理与服务。',
      };

  @override
  Future<List<Map<String, dynamic>>> departmentRotations(String code) async =>
      const <Map<String, dynamic>>[
        {'bt': '春季学期选课轮播公告', 'fbsj': '2026-12-14'},
      ];

  @override
  Future<List<Map<String, dynamic>>> departmentColumns(String dwh) async =>
      const <Map<String, dynamic>>[
        {'lmmc': '教务通知专栏', 'lmid': 'col-1'},
      ];

  @override
  Future<bool> isDepartmentFavorite(String code) async =>
      favoriteDeptCodes.contains(code);

  @override
  Future<Map<String, dynamic>> addDepartmentFavorite(String code) async {
    favoriteDeptCodes.add(code);
    return const {'ok': true};
  }

  @override
  Future<Map<String, dynamic>> removeDepartmentFavorite(String code) async {
    favoriteDeptCodes.remove(code);
    return const {'ok': true};
  }
}

provenance.ReadMetadata _testReadMetadata() => provenance.ReadMetadata(
  source: provenance.ReadSource.live,
  freshness: provenance.CacheFreshness.notApplicable,
  observedAt: DateTime.utc(2026, 12, 14, 8),
  coverage: provenance.ReadCoverage.complete,
);

class _FakeNewsRead implements ThuKitNewsRead {
  @override
  Future<provenance.ReadResult<news_sdk.NewsCatalog>> catalog() async =>
      provenance.ReadResult(
        data: news_sdk.NewsCatalog(
          sources: const [],
          channels: const [],
          channelCoverage: news_sdk.NewsCatalogCoverage.complete,
        ),
        metadata: _testReadMetadata(),
      );

  @override
  Future<provenance.ReadResult<news_sdk.NewsPage>> articles({
    required int page,
    int pageSize = 20,
    news_sdk.NewsSourceReference? source,
    news_sdk.NewsChannelReference? channel,
    required provenance.ReadPolicy policy,
  }) async => provenance.ReadResult(
    data: news_sdk.NewsPage(page: page, articles: const []),
    metadata: _testReadMetadata(),
  );

  @override
  Future<provenance.ReadResult<news_sdk.NewsPage>> search({
    required int page,
    required String keyword,
    news_sdk.NewsChannelReference? channel,
    bool exactMatch = false,
    required provenance.ReadPolicy policy,
  }) async => provenance.ReadResult(
    data: news_sdk.NewsPage(page: page, articles: const []),
    metadata: _testReadMetadata(),
  );

  @override
  Future<provenance.ReadResult<news_sdk.NewsArticleDetail>> article({
    required news_sdk.NewsArticleReference reference,
    required provenance.ReadPolicy policy,
  }) async => provenance.ReadResult(
    data: news_sdk.NewsArticleDetail(
      title: '关于开展期末考试安排的通知',
      summary: '期末考试将于第16周开始。',
      contentHtml: '<p>期末考试将于第16周开始。xxid=NEWS_42</p>',
      attachments: const [],
    ),
    metadata: _testReadMetadata(),
  );

  @override
  Future<provenance.ReadResult<news_sdk.NewsFavorites>> favorites() async =>
      provenance.ReadResult(
        data: news_sdk.NewsFavorites(articles: const []),
        metadata: _testReadMetadata(),
      );

  @override
  Future<provenance.ReadResult<news_sdk.NewsSubscriptions>>
  subscriptions() async => provenance.ReadResult(
    data: news_sdk.NewsSubscriptions(rules: const []),
    metadata: _testReadMetadata(),
  );

  @override
  Future<provenance.ReadResult<news_sdk.NewsPage>> subscriptionArticles({
    required news_sdk.NewsSubscriptionReference reference,
    required int page,
  }) async => provenance.ReadResult(
    data: news_sdk.NewsPage(page: page, articles: const []),
    metadata: _testReadMetadata(),
  );
}

Widget _wrapPage(Widget child, List<dynamic> overrides) {
  return ProviderScope(
    overrides: overrides.cast(),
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
  test('legacy ThuKitInfoPortalGateway keeps 100% backward-compatible defaults',
      () async {
    final ThuKitInfoPortalGateway legacy = _LegacyMinimalGateway();
    expect(await legacy.aiTranslateNews('x1'), isEmpty);
    expect(await legacy.newsDepartments('all'), isEmpty);
    expect(await legacy.newsSubcategories('all'), isEmpty);
    expect(await legacy.newsBanner(lmid: 'all'), isEmpty);
    expect(await legacy.recentNews(), isEmpty);
    expect(await legacy.newsMedia(const ['x1']), isEmpty);
    expect(await legacy.eventWeekCalendar('2026-12-14'), isEmpty);
    expect(await legacy.eventAttachmentUrl('w1'), isEmpty);
    expect(await legacy.eventMedia(const ['e1']), isEmpty);
    expect(await legacy.favoriteEventsByDay('2026-12-14'), isEmpty);
    expect(await legacy.favoriteEventsByMonth('2026-12'), isEmpty);
    expect(await legacy.recommendedApps(), isEmpty);
    expect(await legacy.hotApps(), isEmpty);
    expect(await legacy.deptHotApps('001'), isEmpty);
    expect(await legacy.selfLikedApps(), isEmpty);
    expect(await legacy.recordSearchHistory('课表'), isEmpty);
    expect(await legacy.serviceSearchTips('证明'), isEmpty);
    expect(await legacy.serviceDepartments(), isEmpty);
    expect(await legacy.serviceHallNotices(), isEmpty);
    await legacy.setProfilePreference(key: 'k', value: 'v');
    await legacy.setPortalLanguage('en');
    expect(await legacy.commonServicesList(), isEmpty);
    expect(await legacy.departmentInfo('jwc'), isEmpty);
    expect(await legacy.departmentRotations('jwc'), isEmpty);
    expect(await legacy.departmentColumns('001'), isEmpty);
    expect(await legacy.isDepartmentFavorite('jwc'), isFalse);
    expect(await legacy.addDepartmentFavorite('jwc'), isEmpty);
    expect(await legacy.removeDepartmentFavorite('jwc'), isEmpty);
  });

  testWidgets('ThuKitNewsPage renders banner, filters, and recent news tab',
      (tester) async {
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.binding.setSurfaceSize(const Size(1200, 900));
    final gateway = _FakeRichInfoPortalGateway();
    await tester.pumpWidget(
      _wrapPage(
        const ThuKitNewsPage(),
        [
          thuKitInfoPortalProvider.overrideWith((_) async => gateway),
          thuKitNewsReadProvider.overrideWith((_) async => _FakeNewsRead()),
        ],
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('news-banner-strip')), findsOneWidget);
    expect(find.text('门户置顶横幅通知'), findsOneWidget);
    expect(find.byKey(const ValueKey('news-dept-filters')), findsOneWidget);
    expect(find.byKey(const ValueKey('news-subcat-filters')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('news-tab-recent')));
    await tester.pumpAndSettle();
    expect(find.text('最新动态测试通知'), findsOneWidget);

    // Verify AI translate gateway endpoint directly via provider
    final translated = await gateway.aiTranslateNews('NEWS_42');
    final extracted = extractNewsTranslationFields(translated);
    expect(extracted.title, 'Translated Notice Title');
    expect(extracted.body, 'This is the AI translated body content.');
    expect(gateway.translatedXxids, ['NEWS_42']);
  });

  testWidgets(
      'InfoEventsPage supports week view sheet, attachment URL helper, and favorite day/month lookup',
      (tester) async {
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.binding.setSurfaceSize(const Size(1200, 900));
    final gateway = _FakeRichInfoPortalGateway();
    final attUrl = await resolveEventAttachmentUrl(gateway, 'WJ_99');
    expect(attUrl, 'https://info.tsinghua.edu.cn/attachments/WJ_99.pdf');

    await tester.pumpWidget(
      _wrapPage(
        const InfoEventsPage(),
        [thuKitInfoPortalProvider.overrideWith((_) async => gateway)],
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('info_events_week_view_pill')));
    await tester.pumpAndSettle();
    expect(gateway.weekCalendarDates, isNotEmpty);
    expect(find.text('2026-12-15 · 周二'), findsOneWidget);
    expect(find.text('周视图学术讲座'), findsOneWidget);
    expect(find.text('校园活动 1'), findsNothing);
    await tester.tap(find.byTooltip('关闭'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('我的收藏'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('info_events_fav_by_day_pill')));
    await tester.pumpAndSettle();
    expect(gateway.favByDayQueries, isNotEmpty);
    expect(find.text('按日收藏活动'), findsOneWidget);

    await tester.tap(find.byKey(const Key('info_events_fav_by_month_pill')));
    await tester.pumpAndSettle();
    expect(gateway.favByMonthQueries, isNotEmpty);
    expect(find.text('按月收藏活动'), findsOneWidget);
  });

  testWidgets(
      'InfoPortalDirectoryPage renders recommended/hot/liked apps and records search history',
      (tester) async {
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.binding.setSurfaceSize(const Size(1200, 900));
    final gateway = _FakeRichInfoPortalGateway();
    await tester.pumpWidget(
      _wrapPage(
        const InfoPortalDirectoryPage(),
        [thuKitInfoPortalProvider.overrideWith((_) async => gateway)],
      ),
    );
    await tester.pumpAndSettle();

    expect(
      find.byKey(const Key('info_portal_recommended_section')),
      findsOneWidget,
    );
    expect(find.text('推荐教务助手'), findsOneWidget);
    expect(
      find.byKey(const Key('info_portal_hot_apps_section')),
      findsOneWidget,
    );
    expect(find.text('热门成绩查询'), findsOneWidget);

    await tester.tap(find.byKey(const Key('info_portal_liked_only_pill')));
    await tester.pumpAndSettle();
    expect(find.text('选课系统'), findsOneWidget);
    expect(find.text('图书馆预约'), findsNothing);

    await tester.enterText(
      find.byKey(const Key('info_portal_apps_search_field')),
      '选课',
    );
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pumpAndSettle();
    expect(gateway.recordedSearches, contains('选课'));
  });

  testWidgets(
      'InfoServiceHallPage renders search tips, department filter chips, and notices',
      (tester) async {
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.binding.setSurfaceSize(const Size(1200, 900));
    final gateway = _FakeRichInfoPortalGateway();
    await tester.pumpWidget(
      _wrapPage(
        const InfoServiceHallPage(),
        [thuKitInfoPortalProvider.overrideWith((_) async => gateway)],
      ),
    );
    await tester.pumpAndSettle();

    expect(
      find.byKey(const Key('info_service_hall_dept_filters')),
      findsOneWidget,
    );
    expect(
      find.byKey(const Key('info_service_hall_notices_section')),
      findsOneWidget,
    );
    expect(find.text('寒假期间服务大厅窗口值班通知'), findsOneWidget);

    await tester.enterText(
      find.byKey(const Key('info_service_hall_search_field')),
      '证明',
    );
    await tester.pumpAndSettle();
    expect(gateway.searchTipQueries, contains('证明'));
    expect(find.text('在读证明办理'), findsOneWidget);
  });

  testWidgets(
      'InfoWorkbenchPage supports preferences dialog and common services section',
      (tester) async {
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.binding.setSurfaceSize(const Size(1200, 900));
    final gateway = _FakeRichInfoPortalGateway();
    await tester.pumpWidget(
      _wrapPage(
        const InfoWorkbenchPage(initialTabIndex: 2),
        [thuKitInfoPortalProvider.overrideWith((_) async => gateway)],
      ),
    );
    await tester.pumpAndSettle();

    expect(
      find.byKey(const Key('info_workbench_common_services_section')),
      findsOneWidget,
    );
    expect(find.text('一卡通充值服务'), findsOneWidget);

    await tester.tap(find.byKey(const Key('info_workbench_preferences_button')));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const Key('info_workbench_preferences_dialog')),
      findsOneWidget,
    );

    await tester.tap(find.byKey(const Key('info_workbench_lang_en_pill')));
    await tester.pumpAndSettle();
    expect(gateway.savedLanguages, ['en']);

    await tester.enterText(
      find.byKey(const Key('info_workbench_pref_key_field')),
      'theme',
    );
    await tester.enterText(
      find.byKey(const Key('info_workbench_pref_value_field')),
      'compact',
    );
    await tester.tap(find.byKey(const Key('info_workbench_save_pref_button')));
    await tester.pumpAndSettle();
    expect(gateway.savedPreferences, [('theme', 'compact')]);
  });

  testWidgets(
      'InfoDepartmentPage loads info, rotations, columns, and toggles favorite',
      (tester) async {
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.binding.setSurfaceSize(const Size(1200, 900));
    final gateway = _FakeRichInfoPortalGateway();
    await tester.pumpWidget(
      _wrapPage(
        const InfoDepartmentPage(initialCode: 'jwc'),
        [thuKitInfoPortalProvider.overrideWith((_) async => gateway)],
      ),
    );
    await tester.pumpAndSettle();

    expect(
      find.byKey(const Key('info_department_info_header')),
      findsOneWidget,
    );
    expect(find.text('教务处子站'), findsOneWidget);
    expect(
      find.byKey(const Key('info_department_rotations_section')),
      findsOneWidget,
    );
    expect(find.text('春季学期选课轮播公告'), findsOneWidget);
    expect(
      find.byKey(const Key('info_department_columns_section')),
      findsOneWidget,
    );
    expect(find.text('教务通知专栏'), findsOneWidget);

    expect(find.text('已收藏'), findsOneWidget);
    await tester.tap(find.byKey(const Key('info_department_favorite_button')));
    await tester.pumpAndSettle();
    expect(gateway.favoriteDeptCodes.contains('jwc'), isFalse);
    expect(find.text('收藏部门'), findsOneWidget);

    await tester.tap(find.byKey(const Key('info_department_favorite_button')));
    await tester.pumpAndSettle();
    expect(gateway.favoriteDeptCodes.contains('jwc'), isTrue);
  });

  testWidgets(
    'ThuKitNewsPage recent tab & detail dialog call newsMedia and render media pills',
    (tester) async {
      final gateway = _FakeRichInfoPortalGateway();
      await tester.pumpWidget(
        _wrapPage(const ThuKitNewsPage(), [
          thuKitInfoPortalProvider.overrideWith((_) async => gateway),
          thuKitNewsReadProvider.overrideWith((_) async => _FakeNewsRead()),
        ]),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('最新动态'));
      await tester.pumpAndSettle();

      expect(gateway.newsMediaQueries, isNotEmpty);
      expect(find.text('含视频'), findsAtLeastNWidgets(1));
    },
  );

  testWidgets(
    'InfoEventsPage prefetches eventMedia and renders media pills on event cards',
    (tester) async {
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.binding.setSurfaceSize(const Size(1200, 900));
      final gateway = _FakeRichInfoPortalGateway();
      await tester.pumpWidget(
        _wrapPage(const InfoEventsPage(), [
          thuKitInfoPortalProvider.overrideWith((_) async => gateway),
        ]),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('我的收藏'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('info_events_fav_by_day_pill')));
      await tester.pumpAndSettle();

      expect(gateway.eventMediaQueries, isNotEmpty);
      expect(gateway.eventMediaQueries.last, contains('fav-day-1'));
      expect(find.text('含视频'), findsAtLeastNWidgets(1));
    },
  );
}
