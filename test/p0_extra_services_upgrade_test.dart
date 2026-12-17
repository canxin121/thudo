import 'package:thudo/state/student_capabilities_controller.dart';
import 'package:thukit/thukit.dart' show StudentIdentitySnapshot, StudentKind;
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:forui/forui.dart';
import 'package:thudo/core/core.dart';
import 'package:thudo/data/campus_runtime.dart';
import 'package:thudo/data/thukit_extra_services.dart';
import 'package:thudo/features/services/extra_campus_services_page.dart';
import 'package:thudo/src/rust/api/runtime.dart' as runtime_api;
import 'package:thudo/state/campus_auth_controller.dart';

class _FakeExtraServicesRepository extends ThukitExtraServicesRepository {
  const _FakeExtraServicesRepository({this.cloudInfo, this.busInfo});

  final CloudServerInfoDto? cloudInfo;
  final CampusBusInfoDto? busInfo;

  @override
  Future<SwrPayload<CampusBusInfoDto>?> fetchCampusBusInfoWithPolicy({
    ExtraReadPolicy policy = ExtraReadPolicy.preferFreshCache,
  }) async {
    final info = busInfo;
    if (info == null) return null;
    return SwrPayload(
      data: info,
      metadata: SwrMetadata(
        source: policy == ExtraReadPolicy.cacheOnly
            ? SwrDataSource.memoryCache
            : SwrDataSource.live,
        observedAt: DateTime(2026, 12, 15, 16, 0),
        isStale: false,
      ),
    );
  }

  @override
  Future<SwrPayload<CloudServerInfoDto>?> fetchCloudServerInfoWithPolicy({
    ExtraReadPolicy policy = ExtraReadPolicy.preferFreshCache,
  }) async {
    final info = cloudInfo;
    if (info == null) return null;
    return SwrPayload(
      data: info,
      metadata: SwrMetadata(
        source: policy == ExtraReadPolicy.cacheOnly
            ? SwrDataSource.memoryCache
            : SwrDataSource.live,
        observedAt: DateTime(2026, 12, 13, 11, 0),
        isStale: false,
      ),
    );
  }

  @override
  Future<SwrPayload<List<DiscoverSearchHitDto>>?> searchDiscoverLibWithPolicy({
    required String query,
    String scope = 'default_scope',
    int page = 1,
    int pageSize = 20,
    ExtraReadPolicy policy = ExtraReadPolicy.preferFreshCache,
  }) async {
    return SwrPayload(
      data: const <DiscoverSearchHitDto>[],
      metadata: SwrMetadata(
        source: SwrDataSource.live,
        observedAt: DateTime(2026, 12, 13, 11, 0),
        isStale: false,
      ),
    );
  }

  @override
  Future<SwrPayload<LibraryTrafficDto>?> fetchLibraryTrafficWithPolicy({
    ExtraReadPolicy policy = ExtraReadPolicy.preferFreshCache,
  }) async {
    return SwrPayload(
      data: const LibraryTrafficDto(
        inLibraryCount: 120,
        totalSeats: 1000,
        usedSeats: 300,
        availableSeats: 700,
      ),
      metadata: SwrMetadata(
        source: SwrDataSource.live,
        observedAt: DateTime(2026, 12, 13, 11, 0),
        isStale: false,
      ),
    );
  }
}

class _FakeSafeActionsGateway extends Fake
    implements CampusRuntimeGateway, SafeCampusActionsRuntimeGateway {
  int loadLoansCalls = 0;
  final List<List<String>> renewLoanBatches = <List<String>>[];
  int loadSelectedCoursesCalls = 0;
  final List<String> catalogSearchQueries = <String>[];

  List<runtime_api.DiscoverLibLoanRecordDto> loans = const [
    runtime_api.DiscoverLibLoanRecordDto(
      loanId: 'loan-1',
      title: '深入理解计算机系统',
      author: 'Randal E. Bryant',
      dueDate: '2026-12-20',
      location: '西馆中文图书区',
      callNumber: 'TP301/B91',
      renewable: true,
      renewed: false,
      loanStatus: '可续借',
    ),
    runtime_api.DiscoverLibLoanRecordDto(
      loanId: 'loan-2',
      title: '算法导论',
      author: 'Thomas H. Cormen',
      dueDate: '2026-12-25',
      location: '北馆科技图书区',
      callNumber: 'TP301.6/C81',
      renewable: true,
      renewed: false,
      loanStatus: '可续借',
    ),
    runtime_api.DiscoverLibLoanRecordDto(
      loanId: 'loan-3',
      title: '计算机网络（已达上限）',
      dueDate: '2026-12-18',
      renewable: false,
      renewed: true,
      loanStatus: '不可续借',
    ),
  ];

  @override
  Future<runtime_api.DiscoverLibLoansResultDto> loadDiscoverLibMyLoans() async {
    loadLoansCalls += 1;
    return runtime_api.DiscoverLibLoansResultDto(
      loans: loans,
      hasMore: false,
      offset: 0,
      bulk: 20,
      generatedAt: '2026-12-13T11:00:00+08:00',
      source: 'live',
      status: 'ok',
    );
  }

  @override
  Future<runtime_api.DiscoverLibRenewResultDto> renewDiscoverLibLoans({
    required List<String> loanIds,
  }) async {
    renewLoanBatches.add(List<String>.from(loanIds));
    final renewedSet = loanIds.toSet();
    loans = [
      for (final loan in loans)
        if (renewedSet.contains(loan.loanId))
          runtime_api.DiscoverLibLoanRecordDto(
            loanId: loan.loanId,
            title: loan.title,
            author: loan.author,
            dueDate: '2027-01-20',
            location: loan.location,
            callNumber: loan.callNumber,
            renewable: false,
            renewed: true,
            loanStatus: '已续借',
          )
        else
          loan,
    ];
    return runtime_api.DiscoverLibRenewResultDto(
      items: [
        for (final id in loanIds)
          runtime_api.DiscoverLibRenewItemDto(
            loanId: id,
            renewed: true,
            loanStatus: '已续借',
            newDueDate: '2027-01-20',
          ),
      ],
      renewedCount: BigInt.from(loanIds.length),
      failedCount: BigInt.zero,
      generatedAt: '2026-12-13T11:01:00+08:00',
      source: 'live',
      status: 'ok',
    );
  }

  @override
  Future<runtime_api.CourseSelectionSelectedResultDto>
  loadCourseSelectionSelected({String? term}) async {
    loadSelectedCoursesCalls += 1;
    return const runtime_api.CourseSelectionSelectedResultDto(
      term: '2026-2027-1',
      stage: 'grad',
      courses: [
        runtime_api.SelectedCourseRecordDto(
          stage: 'grad',
          courseCode: '80240013',
          courseSequence: '0',
          courseName: '高等计算机体系结构',
          credits: 3.0,
          instructor: '张老师',
          scheduleText: '周二 3-4节',
          location: '六教6A201',
          status: '已选',
        ),
      ],
      generatedAt: '2026-12-13T11:00:00+08:00',
      source: 'live',
      status: 'ok',
    );
  }

  @override
  Future<runtime_api.CourseCatalogSearchResultDto> searchCourseCatalog({
    required String query,
    String? term,
  }) async {
    catalogSearchQueries.add(query);
    return runtime_api.CourseCatalogSearchResultDto(
      term: term ?? '2026-2027-1',
      stage: 'grad',
      query: query,
      entries: const [
        runtime_api.CourseCatalogEntryDto(
          stage: 'grad',
          courseCode: '80240883',
          courseSequence: '0',
          courseName: '分布式系统原理',
          credits: 3.0,
          department: '计算机系',
          instructor: '李老师',
          capacity: 60,
          enrolledCount: 52,
          remainingSeats: 8,
          scheduleText: '周四 6-8节',
        ),
      ],
      generatedAt: '2026-12-13T11:02:00+08:00',
      source: 'live',
      status: 'ok',
    );
  }
}

void main() {
  setUp(() {
    AppWebViewBridge.instance.reset();
  });

  tearDown(() {
    AppWebViewBridge.instance.reset();
  });

  testWidgets(
    'Tsinghua Cloud shows server info alongside WebView handoff button to campusCloudDriveUrl',
    (tester) async {
      final loadedUrls = <String>[];
      AppWebViewBridge.instance.registerSessionLoader((url) async {
        loadedUrls.add(url);
        return CampusWebViewSession(
          targetUrl: url,
          authenticated: true,
          cookies: const [],
        );
      });
      AppWebViewBridge.instance.configureTestingOverrides(
        cookieInjector: (_, _) async {},
        webViewBuilder: (context, buildCtx) => Center(
          child: Text('MOCK_WEBVIEW:${buildCtx.session.targetUrl}'),
        ),
      );

      const repo = _FakeExtraServicesRepository(
        cloudInfo: CloudServerInfoDto(
          version: '11.0.9',
          features: ['seafile-pro', 'onlyoffice'],
        ),
      );

      await tester.pumpWidget(
        const ProviderScope(
          child: MaterialApp(
            home: PublicCampusServicePage(
              kind: PublicCampusServiceKind.cloud,
              repository: repo,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('清华云盘'), findsWidgets);
      expect(find.byKey(const ValueKey<String>('cloud-open-web-action')), findsOneWidget);
      expect(find.text('打开网页'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey<String>('cloud-open-web-action')));
      await tester.pumpAndSettle();

      expect(loadedUrls, [CampusWebViewRegistry.campusCloudDriveUrl]);
      expect(
        find.text('MOCK_WEBVIEW:${CampusWebViewRegistry.campusCloudDriveUrl}'),
        findsOneWidget,
      );
      expect(
        find.text('cloud.tsinghua.edu.cn · 免登录文件管理'),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'Waterwood Discover displays My Library loans, supports individual & batch renew with snackbar and auto-refresh',
    (tester) async {
      final gateway = _FakeSafeActionsGateway();
      const repo = _FakeExtraServicesRepository();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            campusRuntimeProvider.overrideWith((ref) async => gateway),
          ],
          child: MaterialApp(
            builder: (context, child) => FTheme(
              data: FTheme.neutral.light.desktop,
              child: FToaster(child: child!),
            ),
            home: const PublicCampusServicePage(
              kind: PublicCampusServiceKind.discover,
              repository: repo,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(gateway.loadLoansCalls, 1);
      expect(find.text('我的借阅与续借'), findsOneWidget);
      expect(find.text('深入理解计算机系统'), findsOneWidget);
      expect(find.text('算法导论'), findsOneWidget);
      expect(find.text('一键全部续借'), findsOneWidget);
      expect(find.text('续借'), findsNWidgets(3));

      // Tap individual renew on the first loan.
      await tester.tap(find.text('续借').first);
      await tester.pumpAndSettle();

      expect(gateway.renewLoanBatches, [
        ['loan-1'],
      ]);
      expect(gateway.loadLoansCalls, 2);
      expect(find.textContaining('续借成功'), findsOneWidget);
      expect(find.textContaining('2027-01-20'), findsWidgets);

      // Tap batch renew for the remaining renewable loan (loan-2).
      await tester.tap(find.text('一键全部续借'));
      await tester.pumpAndSettle();

      expect(gateway.renewLoanBatches, [
        ['loan-1'],
        ['loan-2'],
      ]);
      expect(gateway.loadLoansCalls, 3);
      expect(find.textContaining('续借成功'), findsWidgets);
    },
  );

  testWidgets(
    'CourseSelectionReadDialog shows selected courses, searches catalog, and hands off grad & undergrad add/drop to WebView',
    (tester) async {
      final loadedUrls = <String>[];
      AppWebViewBridge.instance.registerSessionLoader((url) async {
        loadedUrls.add(url);
        return CampusWebViewSession(
          targetUrl: url,
          authenticated: true,
          cookies: const [],
        );
      });
      AppWebViewBridge.instance.configureTestingOverrides(
        cookieInjector: (_, _) async {},
        webViewBuilder: (context, buildCtx) => Center(
          child: Text('MOCK_WEBVIEW:${buildCtx.session.targetUrl}'),
        ),
      );

      final gateway = _FakeSafeActionsGateway();
      const repo = _FakeExtraServicesRepository();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            campusRuntimeProvider.overrideWith((ref) async => gateway),
            studentIdentityProvider.overrideWith(
              (_) async => const StudentIdentitySnapshot(
                kind: StudentKind.unknown,
                source: 'test',
              ),
            ),
          ],
          child: const MaterialApp(
            home: ExtraCampusServicesPage(
              repository: repo,
              initialTabIndex: 0,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Open CourseSelectionReadDialog from ExtraCampusServicesPage AppBar action.
      expect(find.text('选课查询'), findsOneWidget);
      await tester.tap(find.text('选课查询'));
      await tester.pumpAndSettle();

      expect(find.byType(CourseSelectionReadDialog), findsOneWidget);
      expect(gateway.loadSelectedCoursesCalls, 1);
      expect(find.text('高等计算机体系结构'), findsOneWidget);
      expect(find.text('已选'), findsOneWidget);

      // Search course catalog by keyword.
      await tester.enterText(
        find.byType(TextField),
        '分布式',
      );
      await tester.tap(find.text('检索'));
      await tester.pumpAndSettle();

      expect(gateway.catalogSearchQueries, ['分布式']);
      expect(find.text('分布式系统原理'), findsOneWidget);
      expect(find.text('余量 8/60'), findsOneWidget);

      // Handoff to graduate course selection WebView.
      await tester.tap(find.text('前往研究生选课系统'));
      await tester.pumpAndSettle();

      expect(loadedUrls, [CampusWebViewRegistry.gradCourseSelectionUrl]);
      expect(
        find.text(
          'MOCK_WEBVIEW:${CampusWebViewRegistry.gradCourseSelectionUrl}',
        ),
        findsOneWidget,
      );

      // Navigate back to dialog and test undergraduate course selection handoff.
      tester.state<NavigatorState>(find.byType(Navigator)).pop();
      await tester.pumpAndSettle();

      await tester.tap(find.text('本科生选课'));
      await tester.pumpAndSettle();

      expect(loadedUrls, [
        CampusWebViewRegistry.gradCourseSelectionUrl,
        CampusWebViewRegistry.undergradCourseSelectionUrl,
      ]);
      expect(
        find.text(
          'MOCK_WEBVIEW:${CampusWebViewRegistry.undergradCourseSelectionUrl}',
        ),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'Campus Bus route stop bar spaces stops cleanly without overlapping labels on desktop and mobile',
    (tester) async {
      const stops = [
        '世纪林',
        '清华大学西门',
        '校医院',
        '荷塘/近春园',
        '大礼堂/二校门',
        '主楼/第六教学楼',
        '图书馆',
        '紫荆公寓',
      ];
      final repo = _FakeExtraServicesRepository(
        busInfo: const CampusBusInfoDto(
          weekdayHours: '07:20-18:00',
          weekendHours: '08:30-17:40',
          routes: [
            CampusBusRouteDto(
              name: '内环线',
              departure: '世纪林',
              scheduleSummary: '工作日 07:20-18:00 / 非工作日及节假日 08:30-17:40',
              stops: stops,
            ),
          ],
          notices: [],
        ),
      );

      for (final size in const [Size(1200, 800), Size(390, 844)]) {
        await tester.binding.setSurfaceSize(size);
        await tester.pumpWidget(
          ProviderScope(
            child: MaterialApp(
              theme: ThudoTheme.dark(),
              home: FTheme(
                data: FTheme.neutral.dark.desktop,
                platform: .macOS,
                child: PublicCampusServicePage(
                  kind: PublicCampusServiceKind.bus,
                  repository: repo,
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('内环线'), findsOneWidget);
        expect(find.text('8 站'), findsOneWidget);

        // Adjacent stop labels must never touch or overlap horizontally.
        for (var i = 0; i < stops.length - 1; i++) {
          final currentRect = tester.getRect(find.text(stops[i]));
          final nextRect = tester.getRect(find.text(stops[i + 1]));
          expect(
            nextRect.left - currentRect.right,
            greaterThanOrEqualTo(8.0),
            reason:
                '${stops[i]} and ${stops[i + 1]} overlapped at width ${size.width}',
          );
        }
        expect(tester.takeException(), isNull);
      }
      addTearDown(() => tester.binding.setSurfaceSize(null));
    },
  );
}
