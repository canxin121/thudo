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
    },
  );
}
