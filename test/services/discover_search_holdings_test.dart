import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:thudo/core/swr_resource.dart';
import 'package:thudo/data/extra_services_repository.dart';
import 'package:thudo/features/services/extra_campus_services_page.dart';

class _FakeDiscoverRepository extends ThukitExtraServicesRepository {
  _FakeDiscoverRepository() : super(clientLoader: () => throw UnimplementedError());

  final List<String> searchedScopes = <String>[];
  final List<int> searchedPages = <int>[];
  final List<String> almaRequests = <String>[];

  @override
  Future<List<DiscoverScopeDto>> fetchDiscoverLibScopes() async => const [
    DiscoverScopeDto(code: 'default_scope', name: '清华馆藏'),
    DiscoverScopeDto(code: 'print_scope', name: '纸本馆藏'),
    DiscoverScopeDto(code: 'online_scope', name: '电子资源'),
  ];

  @override
  Future<SwrPayload<DiscoverSearchPageDto>?> searchDiscoverLibPageWithPolicy({
    required String query,
    String scope = 'default_scope',
    int page = 1,
    int pageSize = 20,
    ExtraReadPolicy policy = ExtraReadPolicy.preferFreshCache,
  }) async {
    if (policy == ExtraReadPolicy.cacheOnly) return null;
    searchedScopes.add(scope);
    searchedPages.add(page);
    final now = DateTime.now();
    final hits = page == 1
        ? const [
            DiscoverSearchHitDto(
              recordId: '86THU_ALMA_CN21337536430003966',
              mmsId: '21337536430003966',
              getitUrl:
                  'https://tsinghua.alma.exlibrisgroup.com.cn/view/uresolver/86THU_INST/openurl?rft_dat=ie=86THU_INST:21337536430003966',
              onlineAccess: true,
              title: '分布式算法导论',
              author: '泰尔, G.',
              publisher: '机械工业出版社',
              year: '2004',
              materialType: 'book',
              availability: ['available_in_institution'],
              callNumber: 'TP301.6 T082',
              location: '西馆（逸夫馆）二层计算机科学图书借阅区（西227）',
              holdings: [
                DiscoverHoldingDto(
                  libraryCode: '86THU_THUMAIN',
                  libraryName: '主馆',
                  mainLocation: 'THUMAIN',
                  subLocation: 'mn227',
                  subLocationCode: 'mn227',
                  subLocationName: '西馆（逸夫馆）二层计算机科学图书借阅区（西227）',
                  callNumber: 'TP301.6 T082',
                  availabilityStatus: 'available',
                ),
                DiscoverHoldingDto(
                  libraryCode: '86THU_THURMT',
                  libraryName: '昌平远程书库',
                  mainLocation: 'THURMT',
                  subLocation: 'y3b205',
                  subLocationCode: 'y3b205',
                  subLocationName: '昌平远程书库',
                  callNumber: 'TP301.6 T082',
                  availabilityStatus: 'available',
                ),
              ],
            ),
          ]
        : const [
            DiscoverSearchHitDto(
              recordId: '86THU_ALMA_CN211124523890003966',
              mmsId: '211124523890003966',
              title: '随机算法导论',
              author: '张鹏',
              publisher: '山东大学出版社',
              year: '2025',
              materialType: 'book',
              availability: ['unavailable_in_institution'],
              callNumber: 'O221.5 Z152',
              location: '西馆（逸夫馆）一层科技图书借阅区（西119）',
              holdings: [
                DiscoverHoldingDto(
                  libraryCode: '86THU_THUMAIN',
                  libraryName: '主馆',
                  subLocationName: '西馆（逸夫馆）一层科技图书借阅区（西119）',
                  callNumber: 'O221.5 Z152',
                  availabilityStatus: 'unavailable',
                ),
              ],
            ),
          ];
    return SwrPayload<DiscoverSearchPageDto>(
      data: DiscoverSearchPageDto(
        total: 2,
        offset: (page - 1) * pageSize,
        pageSize: pageSize,
        hits: hits,
      ),
      metadata: SwrMetadata(
        source: SwrDataSource.live,
        observedAt: now,
        isStale: false,
      ),
    );
  }

  @override
  Future<SwrPayload<AlmaHoldingsReportDto>?>
  fetchDiscoverLibAlmaHoldingsWithPolicy(
    String mmsIdOrUrl, {
    ExtraReadPolicy policy = ExtraReadPolicy.preferFreshCache,
  }) async {
    almaRequests.add(mmsIdOrUrl);
    return SwrPayload<AlmaHoldingsReportDto>(
      data: const AlmaHoldingsReportDto(
        mmsId: '21337536430003966',
        getitUrl:
            'https://tsinghua.alma.exlibrisgroup.com.cn/view/uresolver/86THU_INST/openurl',
        totalCopies: 3,
        availableCopies: 2,
        requestsCount: 1,
        items: [
          AlmaHoldingCopyDto(
            libraryName: '主馆',
            locationName: '西馆（逸夫馆）二层计算机科学图书借阅区（西227）',
            callNumber: 'TP301.6 T082',
            availabilityText: '(2 本, 1 本在架, 1个请求)',
            totalCopies: 2,
            availableCopies: 1,
            requestsCount: 1,
            mapUrl: 'https://lib.tsinghua.edu.cn/resource/mapkj/mn227.jpg',
          ),
          AlmaHoldingCopyDto(
            libraryName: '昌平远程书库',
            locationName: '昌平远程书库',
            callNumber: 'TP301.6 T082',
            availabilityText: '(1 本, 1 本在架, 0个请求)',
            totalCopies: 1,
            availableCopies: 1,
            requestsCount: 0,
          ),
        ],
      ),
      metadata: SwrMetadata(
        source: SwrDataSource.live,
        observedAt: DateTime.now(),
        isStale: false,
      ),
    );
  }
}

void main() {
  testWidgets(
    'Discover search displays Chinese locations, call numbers, scope switching, pagination, and Alma copy counts',
    (tester) async {
      final repo = _FakeDiscoverRepository();
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            theme: ThemeData.dark(),
            home: PublicCampusServicePage(
              kind: PublicCampusServiceKind.discover,
              repository: repo,
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      // Chinese scope chips are shown
      expect(find.text('清华馆藏'), findsOneWidget);
      expect(find.text('纸本馆藏'), findsOneWidget);
      expect(find.text('电子资源'), findsOneWidget);

      // Run a search
      await tester.enterText(find.byType(TextField).first, '算法导论');
      await tester.tap(find.text('检索'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      // Search hit shows status, Chinese location, call number, and extra holdings count
      expect(find.text('分布式算法导论'), findsOneWidget);
      expect(find.text('在架'), findsOneWidget);
      expect(find.text('在线访问'), findsOneWidget);
      expect(find.text('图书'), findsOneWidget);
      expect(
        find.text('西馆（逸夫馆）二层计算机科学图书借阅区（西227）'),
        findsOneWidget,
      );
      expect(find.text('TP301.6 T082'), findsOneWidget);
      expect(find.text('等 2 处馆藏'), findsOneWidget);

      // Pagination button loads page 2
      expect(find.textContaining('加载更多'), findsOneWidget);
      await tester.tap(find.textContaining('加载更多'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('随机算法导论'), findsOneWidget);
      expect(find.text('不可获取'), findsOneWidget);
      expect(repo.searchedPages, [1, 2]);

      // Tap book card to view Alma exact copy counts & shelf map button
      await tester.tap(find.text('分布式算法导论'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(repo.almaRequests, isNotEmpty);
      expect(find.text('共 3 本'), findsOneWidget);
      expect(find.text('2 本在架'), findsOneWidget);
      expect(find.text('1 个预约'), findsOneWidget);
      expect(find.text('布局图'), findsOneWidget);

      // Tap shelf map button: opens full-screen zoomable viewer with zoom controls
      await tester.tap(find.text('布局图'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('100%'), findsOneWidget);
      expect(find.byTooltip('放大'), findsOneWidget);
      expect(find.byTooltip('缩小'), findsOneWidget);
      expect(find.byTooltip('在 WebView 中打开'), findsOneWidget);

      // Tap zoom in button -> updates zoom scale display
      await tester.tap(find.byTooltip('放大'));
      await tester.pump();
      expect(find.text('150%'), findsOneWidget);
    },
  );

  testWidgets(
    'Discover holdings sheet shows fallback holdings on Alma failure and recovers on retry',
    (tester) async {
      final repo = _FlakyAlmaDiscoverRepository();
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            theme: ThemeData.dark(),
            home: PublicCampusServicePage(
              kind: PublicCampusServiceKind.discover,
              repository: repo,
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      await tester.enterText(find.byType(TextField).first, '白夜行');
      await tester.tap(find.text('检索'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.text('白夜行 == びゃくやこう'), findsOneWidget);

      await tester.tap(find.text('白夜行 == びゃくやこう'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      // First call fails: sheet shows error message and preserves Primo holding fallback.
      expect(find.textContaining('实时复本查询失败'), findsOneWidget);
      expect(
        find.textContaining('文科馆（四层）图书借阅区 · I313.45 D675A2C4'),
        findsOneWidget,
      );

      // Tap retry: second call succeeds with real-time single-holding Alma counts.
      await tester.tap(find.text('重试'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.textContaining('实时复本查询失败'), findsNothing);
      expect(find.text('共 2 本'), findsOneWidget);
      expect(find.text('0 本在架'), findsOneWidget);
      expect(find.text('文科馆 · 文科馆（四层）图书借阅区'), findsOneWidget);
      expect(repo.almaAttempts, 2);
    },
  );

  test(
    'DiscoverSearchHitDto.almaLookupTarget skips bare dedupmrg and CDI record IDs',
    () {
      const dedupOnly = DiscoverSearchHitDto(
        recordId: 'dedupmrg1104412866',
        title: '一说《三体》',
        author: '',
        publisher: '',
        year: '',
        materialType: 'book',
        availability: <String>[],
        callNumber: '',
        location: '',
      );
      expect(dedupOnly.almaLookupTarget, isEmpty);
      expect(dedupOnly.hasPhysicalHoldingsLookup, isFalse);

      const cdiArticle = DiscoverSearchHitDto(
        recordId: 'TN_cdi_cass_nssd_SMXZYJSXYXB2023004016',
        title: '小说《白夜行》中唐泽雪穗的交往伦理行为探究',
        author: '王晋茶',
        publisher: '三门峡职业技术学院',
        year: '2023',
        materialType: 'article',
        onlineAccess: true,
        availability: <String>['fulltext_linktorsrc'],
        callNumber: '',
        location: '',
      );
      expect(cdiArticle.almaLookupTarget, isEmpty);
      expect(cdiArticle.hasPhysicalHoldingsLookup, isFalse);

      const withMms = DiscoverSearchHitDto(
        recordId: 'dedupmrg1104412866',
        mmsId: '21729479710003966',
        title: '一说《三体》',
        author: '',
        publisher: '',
        year: '',
        materialType: 'book',
        availability: <String>[],
        callNumber: '',
        location: '',
      );
      expect(withMms.almaLookupTarget, '21729479710003966');
      expect(withMms.hasPhysicalHoldingsLookup, isTrue);
    },
  );

  testWidgets(
    'Online-only CDI article skips Alma lookup, shows no error, and renders WebView links',
    (WidgetTester tester) async {
      final repo = _OnlineArticleDiscoverRepository();
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            theme: ThemeData.dark(),
            home: PublicCampusServicePage(
              kind: PublicCampusServiceKind.discover,
              repository: repo,
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));

      await tester.enterText(find.byType(TextField).first, '白夜行');
      await tester.tap(find.text('检索'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(
        find.text('小说《白夜行》中唐泽雪穗的交往伦理行为探究'),
        findsOneWidget,
      );
      expect(find.text('在线访问与详情'), findsOneWidget);
      expect(find.text('查看馆藏与复本'), findsNothing);

      // Tap online-only article to open detail sheet.
      await tester.tap(find.text('小说《白夜行》中唐泽雪穗的交往伦理行为探究'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(repo.almaAttempts, 0);
      expect(find.textContaining('实时复本查询失败'), findsNothing);
      expect(find.text('国家哲学社会科学文献中心'), findsOneWidget);
      expect(find.text('水木在线获取（Alma）'), findsOneWidget);
      expect(find.text('打开'), findsNWidgets(2));
      expect(find.text('在水木搜索中查看完整详情'), findsOneWidget);
    },
  );
}

class _OnlineArticleDiscoverRepository extends ThukitExtraServicesRepository {
  _OnlineArticleDiscoverRepository()
    : super(clientLoader: () => throw UnimplementedError());

  int almaAttempts = 0;

  @override
  Future<List<DiscoverScopeDto>> fetchDiscoverLibScopes() async => const [
    DiscoverScopeDto(code: 'default_scope', name: '清华馆藏'),
  ];

  @override
  Future<SwrPayload<DiscoverSearchPageDto>?> searchDiscoverLibPageWithPolicy({
    required String query,
    String scope = 'default_scope',
    int page = 1,
    int pageSize = 20,
    ExtraReadPolicy policy = ExtraReadPolicy.preferFreshCache,
  }) async {
    if (policy == ExtraReadPolicy.cacheOnly) return null;
    return SwrPayload<DiscoverSearchPageDto>(
      data: const DiscoverSearchPageDto(
        total: 1,
        offset: 0,
        pageSize: 20,
        hits: [
          DiscoverSearchHitDto(
            recordId: 'TN_cdi_cass_nssd_SMXZYJSXYXB2023004016',
            title: '小说《白夜行》中唐泽雪穗的交往伦理行为探究',
            author: '王晋茶',
            publisher: '三门峡职业技术学院',
            year: '2023',
            materialType: 'article',
            onlineAccess: true,
            onlineUrl:
                'https://www.ncpssd.cn/Literature/articleinfo?id=SMXZYJSXYXB2023004016',
            onlineLinks: [
              DiscoverOnlineLinkDto(
                label: '国家哲学社会科学文献中心',
                url:
                    'https://www.ncpssd.cn/Literature/articleinfo?id=SMXZYJSXYXB2023004016',
              ),
              DiscoverOnlineLinkDto(
                label: '水木在线获取（Alma）',
                url:
                    'https://tsinghua.alma.exlibrisgroup.com.cn/view/uresolver/86THU_INST/openurl?svc_dat=viewit&isCDI=true',
              ),
            ],
            detailUrl:
                'https://discover.lib.tsinghua.edu.cn/primo-explore/fulldisplay?docid=TN_cdi_cass_nssd_SMXZYJSXYXB2023004016&context=PC&vid=86THU&lang=zh_CN',
            availability: ['fulltext_linktorsrc'],
          ),
        ],
      ),
      metadata: SwrMetadata(
        source: SwrDataSource.live,
        observedAt: DateTime.now(),
        isStale: false,
      ),
    );
  }

  @override
  Future<SwrPayload<AlmaHoldingsReportDto>?>
  fetchDiscoverLibAlmaHoldingsWithPolicy(
    String mmsIdOrUrl, {
    ExtraReadPolicy policy = ExtraReadPolicy.preferFreshCache,
  }) async {
    almaAttempts += 1;
    throw StateError('Online-only CDI article must not call Alma holdings');
  }
}

class _FlakyAlmaDiscoverRepository extends ThukitExtraServicesRepository {
  _FlakyAlmaDiscoverRepository()
    : super(clientLoader: () => throw UnimplementedError());

  int almaAttempts = 0;

  @override
  Future<List<DiscoverScopeDto>> fetchDiscoverLibScopes() async => const [
    DiscoverScopeDto(code: 'default_scope', name: '清华馆藏'),
  ];

  @override
  Future<SwrPayload<DiscoverSearchPageDto>?> searchDiscoverLibPageWithPolicy({
    required String query,
    String scope = 'default_scope',
    int page = 1,
    int pageSize = 20,
    ExtraReadPolicy policy = ExtraReadPolicy.preferFreshCache,
  }) async {
    if (policy == ExtraReadPolicy.cacheOnly) return null;
    return SwrPayload<DiscoverSearchPageDto>(
      data: const DiscoverSearchPageDto(
        total: 1,
        offset: 0,
        pageSize: 20,
        hits: [
          DiscoverSearchHitDto(
            recordId: '86THU_ALMA_CN211120859080003966',
            mmsId: '211120859080003966',
            title: '白夜行 == びゃくやこう',
            author: '东野圭吾',
            publisher: '南海出版公司',
            year: '2017',
            materialType: 'book',
            callNumber: 'I313.45 D675A2C4',
            location: '文科馆（四层）图书借阅区',
            availability: ['unavailable_in_institution'],
            holdings: [
              DiscoverHoldingDto(
                libraryCode: '86THU_THUHUM',
                libraryName: '文科馆',
                subLocationName: '文科馆（四层）图书借阅区',
                callNumber: 'I313.45 D675A2C4',
                availabilityStatus: 'unavailable',
              ),
            ],
          ),
        ],
      ),
      metadata: SwrMetadata(
        source: SwrDataSource.live,
        observedAt: DateTime.now(),
        isStale: false,
      ),
    );
  }

  @override
  Future<SwrPayload<AlmaHoldingsReportDto>?>
  fetchDiscoverLibAlmaHoldingsWithPolicy(
    String mmsIdOrUrl, {
    ExtraReadPolicy policy = ExtraReadPolicy.preferFreshCache,
  }) async {
    almaAttempts += 1;
    if (almaAttempts == 1) {
      throw StateError('网络暂时不可用');
    }
    return SwrPayload<AlmaHoldingsReportDto>(
      data: const AlmaHoldingsReportDto(
        mmsId: '211120859080003966',
        getitUrl:
            'https://tsinghua.alma.exlibrisgroup.com.cn/view/uresolver/86THU_INST/openurl',
        totalCopies: 2,
        availableCopies: 0,
        requestsCount: 0,
        items: [
          AlmaHoldingCopyDto(
            libraryName: '文科馆',
            locationName: '文科馆（四层）图书借阅区',
            callNumber: 'I313.45 D675A2C4',
            availabilityText: '(2 本, 0 本在架, 0个请求)',
            totalCopies: 2,
            availableCopies: 0,
            requestsCount: 0,
          ),
        ],
      ),
      metadata: SwrMetadata(
        source: SwrDataSource.live,
        observedAt: DateTime.now(),
        isStale: false,
      ),
    );
  }
}
