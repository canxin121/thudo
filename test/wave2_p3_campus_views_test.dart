import 'package:material_ui/material_ui.dart';
import 'package:file_selector/file_selector.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:thudo/core/core.dart';
import 'package:thudo/data/campus_runtime.dart';
import 'package:thudo/features/services/extra_campus_services_page.dart';
import 'package:thudo/features/services/p2_campus_read_views.dart';
import 'package:thudo/src/rust/api/runtime.dart' as runtime_api;
import 'package:thudo/state/campus_auth_controller.dart';

class _FakeWave2RuntimeGateway
    implements
        CampusRuntimeGateway,
        SafeCampusActionsRuntimeGateway,
        P2ReadOnlyCampusRuntimeGateway,
        P3CampusRuntimeGateway {
  _FakeWave2RuntimeGateway({this.wishListUnsupported = false});

  final bool wishListUnsupported;

  // Cloud tracking
  final List<String> cloudSearchQueries = [];
  final List<(String repoId, String path)> downloadLinkRequests = [];
  final List<(String repoId, String path, String outputPath)>
  downloadFileRequests = [];
  final List<
    (String repoId, String parentDir, String localPath, String? fileName, bool replace)
  >
  uploadFileRequests = [];
  int listCloudDirCount = 0;
  int loadShareLinksCalls = 0;

  // Mail tracking
  int loadMailProfileCalls = 0;
  final List<(String mids, bool read)> markReadCalls = [];
  final List<(String mids, bool flagged)> markFlaggedCalls = [];

  // Career tracking
  final List<int> careerLoadPages = [];
  final List<(String? keyword, int page)> careerSearchCalls = [];

  // Discover Library tracking
  int loadCountersCalls = 0;
  int loadLoansCalls = 0;
  final List<List<String>> renewLoanCalls = [];
  final List<(int offset, int bulk)> loanHistoryCalls = [];
  int loadHoldsCalls = 0;
  final List<String> cancelHoldCalls = [];
  int loadFinesCalls = 0;
  final List<String> catalogSearchKeywords = [];

  // Course selection tracking
  int loadWishListCalls = 0;

  List<runtime_api.DiscoverHoldRecordDto> holds = [
    const runtime_api.DiscoverHoldRecordDto(
      requestId: 'hold-001',
      title: '编译原理（龙书）',
      author: 'Alfred V. Aho',
      requestDate: '2026-12-10',
      holdStatus: '排队中',
      pickupLocation: '人文社科图书馆总服务台',
      institutionName: '清华大学图书馆',
    ),
  ];

  List<runtime_api.DiscoverLibLoanRecordDto> loans = [
    const runtime_api.DiscoverLibLoanRecordDto(
      loanId: 'loan-1',
      title: '深入理解计算机系统',
      author: 'Randal E. Bryant',
      loanDate: '2026-11-20',
      dueDate: '2026-12-20',
      location: '西馆科技图书区',
      callNumber: 'TP31/B915',
      renewable: true,
      renewed: false,
      loanStatus: '在借',
    ),
  ];

  @override
  Future<runtime_api.CloudLibrariesResultDto> loadCloudLibraries() async {
    return runtime_api.CloudLibrariesResultDto(
      libraries: [
        runtime_api.CloudLibraryDto(
          id: 'repo-1',
          name: '课程资料库',
          owner: 'stu@mails.tsinghua.edu.cn',
          ownerName: '张三',
          repoType: 'repo',
          permission: 'rw',
          encrypted: false,
          size: BigInt.from(1024 * 1024),
          mtime: 0,
        ),
      ],
      generatedAt: '2026-12-13T10:00:00+08:00',
      source: 'test',
      status: 'ok',
    );
  }

  @override
  Future<runtime_api.CloudDirEntriesResultDto> listCloudDir({
    required String repoId,
    required String path,
  }) async {
    listCloudDirCount += 1;
    return runtime_api.CloudDirEntriesResultDto(
      repoId: repoId,
      path: path,
      entries: [
        runtime_api.CloudDirEntryDto(
          id: 'file-1',
          name: 'lecture01.pdf',
          entryType: 'file',
          size: BigInt.from(204800),
          mtime: 0,
          modifierName: '张三',
        ),
      ],
      generatedAt: '2026-12-13T10:00:00+08:00',
      source: 'test',
      status: 'ok',
    );
  }

  @override
  Future<runtime_api.CloudSearchFilesResultDto> searchCloudFiles({
    required String query,
    String? repoId,
    int? page,
    int? perPage,
  }) async {
    cloudSearchQueries.add(query);
    return runtime_api.CloudSearchFilesResultDto(
      query: query,
      total: BigInt.one,
      hasMore: false,
      results: [
        runtime_api.CloudSearchHitDto(
          repoId: 'repo-1',
          repoName: '课程资料库',
          fullpath: '/notes/os_review.pdf',
          name: 'os_review.pdf',
          isDir: false,
          size: BigInt.from(512000),
        ),
      ],
      generatedAt: '2026-12-13T10:00:00+08:00',
      source: 'test',
      status: 'ok',
    );
  }

  @override
  Future<runtime_api.CloudFileDownloadLinkResultDto> getCloudFileDownloadLink({
    required String repoId,
    required String path,
    required bool reuse,
  }) async {
    downloadLinkRequests.add((repoId, path));
    return runtime_api.CloudFileDownloadLinkResultDto(
      repoId: repoId,
      path: path,
      downloadUrl: 'https://cloud.tsinghua.edu.cn/seafhttp/files/token123$path',
      generatedAt: '2026-12-13T10:00:00+08:00',
      source: 'test',
      status: 'ok',
    );
  }

  @override
  Future<runtime_api.CloudFileDownloadResultDto> downloadCloudFile({
    required String repoId,
    required String path,
    required String outputPath,
  }) async {
    downloadFileRequests.add((repoId, path, outputPath));
    final fileName = path.split('/').where((s) => s.isNotEmpty).last;
    return runtime_api.CloudFileDownloadResultDto(
      repoId: repoId,
      path: path,
      fileName: fileName,
      outputPath: outputPath,
      bytesWritten: BigInt.from(204800),
      generatedAt: '2026-12-13T10:00:00+08:00',
      source: 'test',
      status: 'ready',
    );
  }

  @override
  Future<runtime_api.CloudFileUploadResultDto> uploadCloudFile({
    required String repoId,
    required String parentDir,
    required String localPath,
    String? fileName,
    required bool replace,
  }) async {
    uploadFileRequests.add((repoId, parentDir, localPath, fileName, replace));
    final resolvedName = (fileName != null && fileName.isNotEmpty)
        ? fileName
        : localPath.split('/').last;
    return runtime_api.CloudFileUploadResultDto(
      repoId: repoId,
      parentDir: parentDir,
      fileName: resolvedName,
      fileId: 'uploaded-file-id-1',
      bytesUploaded: BigInt.from(4096),
      replaced: replace,
      generatedAt: '2026-12-13T10:00:00+08:00',
      source: 'test',
      status: 'ready',
    );
  }

  @override
  Future<runtime_api.CloudShareLinksResultDto> loadCloudShareLinks({
    String? repoId,
    String? path,
  }) async {
    loadShareLinksCalls++;
    return runtime_api.CloudShareLinksResultDto(
      links: [
        runtime_api.CloudShareLinkDto(
          token: 'abc123',
          link: 'https://cloud.tsinghua.edu.cn/f/abc123/',
          repoId: 'repo-1',
          repoName: '课程资料库',
          path: '/slides/week1.pdf',
          objName: 'week1.pdf',
          isDir: false,
          isExpired: false,
          expireDate: '2027-01-01',
          viewCnt: BigInt.from(12),
          permissions: const runtime_api.CloudSharePermissionsDto(
            canEdit: false,
            canDownload: true,
            canUpload: false,
          ),
        ),
      ],
      generatedAt: '2026-12-13T10:00:00+08:00',
      source: 'test',
      status: 'ok',
    );
  }

  @override
  Future<runtime_api.MailUserProfileResultDto> loadMailUserProfile() async {
    loadMailProfileCalls++;
    return const runtime_api.MailUserProfileResultDto(
      email: 'zhangsan@mails.tsinghua.edu.cn',
      displayName: '张三',
      generatedAt: '2026-12-13T10:00:00+08:00',
      source: 'test',
      status: 'ok',
    );
  }

  @override
  Future<runtime_api.MailFoldersResultDto> loadMailFolders() async {
    return runtime_api.MailFoldersResultDto(
      folders: [
        runtime_api.MailFolderDto(
          id: 1,
          name: '收件箱',
          messageCount: BigInt.from(10),
          unreadCount: BigInt.one,
          sizeBytes: BigInt.from(2 * 1024 * 1024),
        ),
      ],
      generatedAt: '2026-12-13T10:00:00+08:00',
      source: 'test',
      status: 'ok',
    );
  }

  @override
  Future<runtime_api.MailMessagesResultDto> loadMailMessages({
    required int fid,
    required int limit,
  }) async {
    return runtime_api.MailMessagesResultDto(
      folderId: fid,
      total: BigInt.one,
      limit: limit,
      messages: [
        runtime_api.MailMessageSummaryDto(
          id: 'mid-1',
          folderId: 1,
          subject: '期末考试安排通知',
          from: 'jwc@tsinghua.edu.cn',
          to: const ['zhangsan@mails.tsinghua.edu.cn'],
          receivedAt: '2026-12-13 09:00',
          sizeBytes: BigInt.from(12000),
          unread: true,
          flagged: false,
          hasAttachments: false,
        ),
      ],
      generatedAt: '2026-12-13T10:00:00+08:00',
      source: 'test',
      status: 'ok',
    );
  }

  @override
  Future<runtime_api.MailDetailResultDto> loadMailDetail({
    required String mid,
  }) async {
    return const runtime_api.MailDetailResultDto(
      message: runtime_api.MailMessageDetailDto(
        id: 'mid-1',
        folderId: 1,
        subject: '期末考试安排通知',
        from: 'jwc@tsinghua.edu.cn',
        to: ['zhangsan@mails.tsinghua.edu.cn'],
        cc: [],
        receivedAt: '2026-12-13 09:00',
        textBody: '请各位同学按时参加期末考试。',
        attachments: [],
      ),
      generatedAt: '2026-12-13T10:00:00+08:00',
      source: 'test',
      status: 'ok',
    );
  }

  @override
  Future<runtime_api.MailMutationResultDto> markMailRead({
    required List<String> mids,
    required bool read,
  }) async {
    markReadCalls.add((mids.join(','), read));
    return runtime_api.MailMutationResultDto(
      operation: read ? 'mark_read' : 'mark_unread',
      affectedIds: mids,
      generatedAt: '2026-12-13T10:00:00+08:00',
      source: 'test',
      status: 'ok',
    );
  }

  @override
  Future<runtime_api.MailMutationResultDto> markMailFlagged({
    required List<String> mids,
    required bool flagged,
  }) async {
    markFlaggedCalls.add((mids.join(','), flagged));
    return runtime_api.MailMutationResultDto(
      operation: flagged ? 'flag' : 'unflag',
      affectedIds: mids,
      generatedAt: '2026-12-13T10:00:00+08:00',
      source: 'test',
      status: 'ok',
    );
  }

  @override
  Future<runtime_api.CareerJobsResultDto> loadCareerJobs({
    required int page,
  }) async {
    careerLoadPages.add(page);
    return runtime_api.CareerJobsResultDto(
      page: page,
      jobs: const [
        runtime_api.CareerJobDto(
          id: 'job-1',
          title: '系统研发工程师',
          employer: '清华研究院',
          publishDate: '2026-12-12',
          scope: '校招',
          detailUrl: 'https://career.tsinghua.edu.cn/job/1',
        ),
      ],
      generatedAt: '2026-12-13T10:00:00+08:00',
      source: 'test',
      status: 'ok',
    );
  }

  @override
  Future<runtime_api.CareerJobsResultDto> searchCareerJobs({
    String? keyword,
    String? employer,
    String? location,
    String? jobType,
    String? degree,
    required int page,
  }) async {
    careerSearchCalls.add((keyword, page));
    return runtime_api.CareerJobsResultDto(
      page: page,
      jobs: const [
        runtime_api.CareerJobDto(
          id: 'job-ai-1',
          title: '大模型算法工程师',
          employer: '智谱AI',
          publishDate: '2026-12-13',
          scope: '全职',
          detailUrl: 'https://career.tsinghua.edu.cn/job/ai1',
        ),
      ],
      generatedAt: '2026-12-13T10:00:00+08:00',
      source: 'test',
      status: 'ok',
    );
  }

  @override
  Future<runtime_api.DiscoverAccountCountersResultDto>
  loadDiscoverAccountCounters() async {
    loadCountersCalls++;
    return runtime_api.DiscoverAccountCountersResultDto(
      loans: BigInt.from(loans.length),
      requests: BigInt.from(holds.length),
      fines: BigInt.one,
      generatedAt: '2026-12-13T10:00:00+08:00',
      source: 'test',
      status: 'ok',
    );
  }

  @override
  Future<runtime_api.DiscoverLibLoansResultDto> loadDiscoverLibMyLoans() async {
    loadLoansCalls++;
    return runtime_api.DiscoverLibLoansResultDto(
      loans: loans,
      hasMore: false,
      offset: 0,
      bulk: 20,
      generatedAt: '2026-12-13T10:00:00+08:00',
      source: 'test',
      status: 'ok',
    );
  }

  @override
  Future<runtime_api.DiscoverLibRenewResultDto> renewDiscoverLibLoans({
    required List<String> loanIds,
  }) async {
    renewLoanCalls.add(loanIds);
    loans = [
      for (final loan in loans)
        if (loanIds.contains(loan.loanId))
          runtime_api.DiscoverLibLoanRecordDto(
            loanId: loan.loanId,
            title: loan.title,
            author: loan.author,
            loanDate: loan.loanDate,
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
      generatedAt: '2026-12-13T10:00:00+08:00',
      source: 'test',
      status: 'ok',
    );
  }

  @override
  Future<runtime_api.DiscoverLibLoansResultDto> loadDiscoverLoanHistory({
    required int offset,
    required int bulk,
  }) async {
    loanHistoryCalls.add((offset, bulk));
    return const runtime_api.DiscoverLibLoansResultDto(
      loans: [
        runtime_api.DiscoverLibLoanRecordDto(
          loanId: 'hist-1',
          title: '计算机网络：自顶向下方法',
          author: 'James F. Kurose',
          loanDate: '2026-09-01',
          returnTime: '2026-10-01',
          location: '北馆',
          renewable: false,
          loanStatus: '已归还',
        ),
      ],
      hasMore: false,
      offset: 0,
      bulk: 20,
      generatedAt: '2026-12-13T10:00:00+08:00',
      source: 'test',
      status: 'ok',
    );
  }

  @override
  Future<runtime_api.DiscoverHoldsResultDto> loadDiscoverHolds() async {
    loadHoldsCalls++;
    return runtime_api.DiscoverHoldsResultDto(
      holds: holds,
      generatedAt: '2026-12-13T10:00:00+08:00',
      source: 'test',
      status: 'ok',
    );
  }

  @override
  Future<runtime_api.DiscoverCancelHoldResultDto> cancelDiscoverHold({
    required String requestId,
  }) async {
    cancelHoldCalls.add(requestId);
    holds = holds.where((h) => h.requestId != requestId).toList();
    return runtime_api.DiscoverCancelHoldResultDto(
      requestId: requestId,
      cancelled: true,
      generatedAt: '2026-12-13T10:00:00+08:00',
      source: 'test',
      status: 'ok',
    );
  }

  @override
  Future<runtime_api.DiscoverFinesResultDto> loadDiscoverFines() async {
    loadFinesCalls++;
    return const runtime_api.DiscoverFinesResultDto(
      fines: [
        runtime_api.DiscoverFineRecordDto(
          fineId: 'fine-1',
          title: '机器学习实战',
          description: '图书超期滞纳金',
          fineDate: '2026-11-10',
          fineStatus: '未缴纳',
          amount: '¥2.50',
          institutionName: '清华大学图书馆',
        ),
      ],
      generatedAt: '2026-12-13T10:00:00+08:00',
      source: 'test',
      status: 'ok',
    );
  }

  @override
  Future<runtime_api.DiscoverCatalogSearchResultDto> searchDiscoverCatalog({
    required String keyword,
    String? scope,
    String? sort,
    required int offset,
    required int pageSize,
  }) async {
    catalogSearchKeywords.add(keyword);
    return runtime_api.DiscoverCatalogSearchResultDto(
      query: keyword,
      scope: scope ?? 'all',
      offset: offset,
      pageSize: pageSize,
      total: BigInt.one,
      hits: const [
        runtime_api.DiscoverBookHitDto(
          recordId: 'rec-1',
          title: 'Rust 程序设计语言',
          creators: ['Steve Klabnik', 'Carol Nichols'],
          contributors: [],
          publisher: '电子工业出版社',
          creationDate: '2025',
          isbns: ['9787121000000'],
          issns: [],
          availability: ['在架可借'],
          callNumber: 'TP312.8/K63',
          location: '北馆二层',
          holdings: [
            runtime_api.DiscoverHoldingDto(
              libraryCode: 'MAIN',
              mainLocation: '北馆',
              subLocation: '二层科技区',
              subLocationCode: 'N2',
              callNumber: 'TP312.8/K63',
              availabilityStatus: '在架',
            ),
          ],
        ),
      ],
      generatedAt: '2026-12-13T10:00:00+08:00',
      source: 'test',
      status: 'ok',
    );
  }

  @override
  Future<runtime_api.CourseSelectionSelectedResultDto>
  loadCourseSelectionSelected({String? term}) async {
    return const runtime_api.CourseSelectionSelectedResultDto(
      term: '2026-2027-1',
      stage: 'undergrad',
      courses: [
        runtime_api.SelectedCourseRecordDto(
          stage: 'undergrad',
          courseCode: '30240243',
          courseSequence: '0',
          courseName: '操作系统',
          credits: 4.0,
          instructor: '向勇',
          scheduleText: '周二第3节',
          status: '已选',
        ),
      ],
      generatedAt: '2026-12-13T10:00:00+08:00',
      source: 'test',
      status: 'ok',
    );
  }

  @override
  Future<runtime_api.CourseCatalogSearchResultDto> searchCourseCatalog({
    required String query,
    String? term,
    int? page,
  }) async {
    return runtime_api.CourseCatalogSearchResultDto(
      term: term ?? '2026-2027-1',
      stage: 'undergrad',
      query: query,
      entries: const [],
      generatedAt: '2026-12-13T10:00:00+08:00',
      source: 'test',
      status: 'ok',
    );
  }

  @override
  Future<runtime_api.CourseSelectionSelectedResultDto>
  loadCourseSelectionWishList({String? term}) async {
    loadWishListCalls++;
    if (wishListUnsupported) {
      return const runtime_api.CourseSelectionSelectedResultDto(
        term: '2026-2027-1',
        stage: 'grad',
        courses: [],
        generatedAt: '2026-12-13T10:00:00+08:00',
        source: 'test',
        status: 'unsupported',
        error: '研究生选课系统不支持志愿单查询',
      );
    }
    return const runtime_api.CourseSelectionSelectedResultDto(
      term: '2026-2027-1',
      stage: 'undergrad',
      courses: [
        runtime_api.SelectedCourseRecordDto(
          stage: 'undergrad',
          courseCode: '30240533',
          courseSequence: '0',
          courseName: '人工智能导论',
          credits: 3.0,
          instructor: '马少平',
          scheduleText: '周四第3节',
          priorityTier: '第一志愿',
          status: '待抽签',
        ),
      ],
      generatedAt: '2026-12-13T10:00:00+08:00',
      source: 'test',
      status: 'ok',
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final clipboardTexts = <String>[];

  setUp(() {
    clipboardTexts.clear();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
          if (call.method == 'Clipboard.setData') {
            final args = call.arguments as Map<dynamic, dynamic>?;
            final text = args?['text'] as String?;
            if (text != null) clipboardTexts.add(text);
          }
          return null;
        });
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, null);
    AppWebViewBridge.instance.reset();
  });

  testWidgets(
    'CloudLibrariesBrowserCard supports cross-library search, download link fetch, and share links dialog',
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
        webViewBuilder: (context, buildCtx) =>
            Center(child: Text('MOCK_WEBVIEW:${buildCtx.session.targetUrl}')),
      );

      final gw = _FakeWave2RuntimeGateway();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [campusRuntimeProvider.overrideWith((ref) async => gw)],
          child: const MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(child: CloudLibrariesBrowserCard()),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Open directory and request download link from directory file row.
      expect(find.text('课程资料库'), findsOneWidget);
      await tester.tap(find.text('课程资料库'));
      await tester.pumpAndSettle();
      expect(find.text('lecture01.pdf'), findsOneWidget);

      await tester.tap(
        find.byKey(const ValueKey('cloud-link-repo-1::/lecture01.pdf')),
      );
      await tester.pumpAndSettle();
      expect(gw.downloadLinkRequests, [('repo-1', '/lecture01.pdf')]);
      expect(find.textContaining('seafhttp/files/token123'), findsOneWidget);

      await tester.tap(find.text('复制链接'));
      await tester.pumpAndSettle();
      expect(
        clipboardTexts.last,
        'https://cloud.tsinghua.edu.cn/seafhttp/files/token123/lecture01.pdf',
      );
      await tester.tap(find.text('关闭'));
      await tester.pumpAndSettle();

      // Cross-library search & download link from search hit.
      await tester.enterText(find.byType(ThudoTextField), 'os_review');
      await tester.tap(find.text('搜索'));
      await tester.pumpAndSettle();
      expect(gw.cloudSearchQueries, ['os_review']);
      expect(find.text('os_review.pdf'), findsOneWidget);

      await tester.tap(
        find.byKey(const ValueKey('cloud-link-repo-1::/notes/os_review.pdf')),
      );
      await tester.pumpAndSettle();
      expect(gw.downloadLinkRequests.last, ('repo-1', '/notes/os_review.pdf'));
      await tester.tap(find.text('关闭'));
      await tester.pumpAndSettle();

      // Clear search returns to browse view.
      await tester.tap(find.text('清除'));
      await tester.pumpAndSettle();
      expect(find.text('os_review.pdf'), findsNothing);

      // Open "我的外链" centered AlertDialog & copy link.
      await tester.tap(find.text('我的外链'));
      await tester.pumpAndSettle();
      expect(gw.loadShareLinksCalls, 1);
      expect(find.byType(CloudShareLinksDialog), findsOneWidget);
      expect(find.text('week1.pdf'), findsOneWidget);

      await tester.tap(find.text('复制链接'));
      await tester.pumpAndSettle();
      expect(clipboardTexts.last, 'https://cloud.tsinghua.edu.cn/f/abc123/');

      // WebView handoff for managing share links.
      await tester.tap(find.text('网页管理外链'));
      await tester.pumpAndSettle();
      expect(loadedUrls, [CampusWebViewRegistry.campusCloudDriveUrl]);
    },
  );

  testWidgets(
    'CloudLibrariesBrowserCard supports direct file download, open saved file, and file upload',
    (tester) async {
      final gw = _FakeWave2RuntimeGateway();
      final openedPaths = <String>[];
      await tester.pumpWidget(
        ProviderScope(
          overrides: [campusRuntimeProvider.overrideWith((ref) async => gw)],
          child: MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(
                child: CloudLibrariesBrowserCard(
                  savePathPicker: (suggested) async =>
                      '/tmp/downloads/$suggested',
                  uploadFilePicker: () async => XFile(
                    '/tmp/uploads/homework02.pdf',
                    name: 'homework02.pdf',
                  ),
                  fileOpener: (filePath) async {
                    openedPaths.add(filePath);
                    return true;
                  },
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Enter library.
      await tester.tap(find.text('课程资料库'));
      await tester.pumpAndSettle();
      final dirLoadsBefore = gw.listCloudDirCount;

      // Direct download.
      await tester.tap(
        find.byKey(const ValueKey('cloud-download-repo-1::/lecture01.pdf')),
      );
      await tester.pumpAndSettle();
      expect(gw.downloadFileRequests, [
        ('repo-1', '/lecture01.pdf', '/tmp/downloads/lecture01.pdf'),
      ]);
      expect(find.textContaining('已保存 lecture01.pdf'), findsWidgets);

      // Open saved file from status banner.
      await tester.tap(
        find.byKey(const ValueKey('cloud-open-downloaded-file')),
      );
      await tester.pumpAndSettle();
      expect(openedPaths, ['/tmp/downloads/lecture01.pdf']);

      // Direct upload to current directory.
      await tester.tap(find.byKey(const ValueKey('cloud-upload-file-button')));
      await tester.pumpAndSettle();
      expect(gw.uploadFileRequests, [
        ('repo-1', '/', '/tmp/uploads/homework02.pdf', 'homework02.pdf', false),
      ]);
      expect(gw.listCloudDirCount, greaterThan(dirLoadsBefore));
    },
  );

  testWidgets(
    'CampusMailReadDialog displays profile/quota summary and supports mark read & flag in list and detail',
    (tester) async {
      final gw = _FakeWave2RuntimeGateway();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [campusRuntimeProvider.overrideWith((ref) async => gw)],
          child: const MaterialApp(
            home: Scaffold(body: CampusMailReadDialog()),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(gw.loadMailProfileCalls, 1);
      expect(
        find.text('张三 <zhangsan@mails.tsinghua.edu.cn>'),
        findsOneWidget,
      );
      expect(find.textContaining('共 10 封'), findsOneWidget);
      expect(find.text('期末考试安排通知'), findsOneWidget);

      // Toggle read & star from list row.
      await tester.tap(find.byTooltip('标为已读'));
      await tester.pumpAndSettle();
      expect(gw.markReadCalls, [('mid-1', true)]);
      expect(find.byTooltip('标为未读'), findsOneWidget);

      await tester.tap(find.byTooltip('标星'));
      await tester.pumpAndSettle();
      expect(gw.markFlaggedCalls, [('mid-1', true)]);
      expect(find.byTooltip('取消标星'), findsOneWidget);

      // Open message detail and toggle back to unread & unflagged.
      await tester.tap(find.text('期末考试安排通知'));
      await tester.pumpAndSettle();
      expect(find.text('请各位同学按时参加期末考试。'), findsOneWidget);

      await tester.tap(find.text('标为未读'));
      await tester.pumpAndSettle();
      expect(gw.markReadCalls.last, ('mid-1', false));

      await tester.tap(find.text('取消标星'));
      await tester.pumpAndSettle();
      expect(gw.markFlaggedCalls.last, ('mid-1', false));
    },
  );

  testWidgets(
    'CareerJobsReadSection searches by keyword and clears back to default job list',
    (tester) async {
      final gw = _FakeWave2RuntimeGateway();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [campusRuntimeProvider.overrideWith((ref) async => gw)],
          child: const MaterialApp(
            home: Scaffold(body: CareerJobsReadSection()),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(gw.careerLoadPages, [1]);
      expect(find.text('系统研发工程师'), findsOneWidget);

      await tester.enterText(find.byType(ThudoTextField), '算法');
      await tester.tap(find.text('搜索'));
      await tester.pumpAndSettle();

      expect(gw.careerSearchCalls, [('算法', 1)]);
      expect(find.text('大模型算法工程师'), findsOneWidget);

      await tester.tap(find.text('清除'));
      await tester.pumpAndSettle();

      expect(gw.careerLoadPages, [1, 1]);
      expect(find.text('系统研发工程师'), findsOneWidget);
    },
  );

  testWidgets(
    'DiscoverLibraryAccountDialog renders counters and all 5 tabs including hold cancel confirmation and catalog search',
    (tester) async {
      final gw = _FakeWave2RuntimeGateway();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [campusRuntimeProvider.overrideWith((ref) async => gw)],
          child: MaterialApp(
            home: Scaffold(
              body: DiscoverLibraryAccountDialog(
                safeGateway: gw,
                p3Gateway: gw,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Counters strip & Tab 1 (Current loans + renew)
      expect(gw.loadCountersCalls, 1);
      expect(gw.loadLoansCalls, 1);
      expect(find.text('在借 1 本'), findsOneWidget);
      expect(find.text('预约 1 本'), findsOneWidget);
      expect(find.text('欠费 1 条'), findsOneWidget);
      expect(find.text('深入理解计算机系统'), findsOneWidget);

      await tester.tap(find.text('续借'));
      await tester.pumpAndSettle();
      expect(gw.renewLoanCalls, [['loan-1']]);
      expect(find.textContaining('2027-01-20'), findsOneWidget);

      // Tab 2: Loan History
      await tester.tap(find.text('借阅历史'));
      await tester.pumpAndSettle();
      expect(gw.loanHistoryCalls, [(0, 20)]);
      expect(find.text('计算机网络：自顶向下方法'), findsOneWidget);

      // Tab 3: Holds + AlertDialog confirm cancel
      await tester.tap(find.text('我的预约'));
      await tester.pumpAndSettle();
      expect(gw.loadHoldsCalls, 1);
      expect(find.text('编译原理（龙书）'), findsOneWidget);

      await tester.tap(find.text('取消预约'));
      await tester.pumpAndSettle();
      expect(find.text('确认取消预约'), findsOneWidget);

      await tester.tap(find.text('确认取消'));
      await tester.pumpAndSettle();
      expect(gw.cancelHoldCalls, ['hold-001']);
      expect(find.text('当前没有预约中的图书'), findsOneWidget);

      // Tab 4: Fines
      await tester.tap(find.text('欠费记录'));
      await tester.pumpAndSettle();
      expect(gw.loadFinesCalls, 1);
      expect(find.text('机器学习实战'), findsOneWidget);
      expect(find.text('¥2.50'), findsOneWidget);

      // Tab 5: Catalog Search
      await tester.tap(find.text('馆藏检索'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(ThudoTextField), 'Rust');
      await tester.tap(find.text('检索'));
      await tester.pumpAndSettle();
      expect(gw.catalogSearchKeywords, ['Rust']);
      expect(find.text('Rust 程序设计语言'), findsOneWidget);
      expect(find.textContaining('TP312.8/K63'), findsWidgets);
    },
  );

  testWidgets(
    'CourseSelectionReadDialog wish list tab shows undergraduate wish list courses',
    (tester) async {
      final gw = _FakeWave2RuntimeGateway(wishListUnsupported: false);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [campusRuntimeProvider.overrideWith((ref) async => gw)],
          child: MaterialApp(
            home: Scaffold(
              body: CourseSelectionReadDialog(gateway: gw, p3Gateway: gw),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('志愿单'));
      await tester.pumpAndSettle();

      expect(gw.loadWishListCalls, 1);
      expect(find.text('人工智能导论'), findsOneWidget);
      expect(find.text('第一志愿'), findsOneWidget);
      expect(find.text('待抽签'), findsOneWidget);
    },
  );

  testWidgets(
    'CourseSelectionReadDialog wish list tab gracefully explains graduate unsupported status',
    (tester) async {
      final gw = _FakeWave2RuntimeGateway(wishListUnsupported: true);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [campusRuntimeProvider.overrideWith((ref) async => gw)],
          child: MaterialApp(
            home: Scaffold(
              body: CourseSelectionReadDialog(gateway: gw, p3Gateway: gw),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('志愿单'));
      await tester.pumpAndSettle();

      expect(gw.loadWishListCalls, 1);
      expect(find.text('志愿单仅支持本科生选课系统'), findsOneWidget);
      expect(find.text('研究生选课系统不支持志愿单查询'), findsOneWidget);
    },
  );
}
