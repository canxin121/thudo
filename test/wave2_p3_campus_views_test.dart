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
import 'package:thudo/state/thukit_client_provider.dart';
import 'package:thukit/extra_services.dart' show CareerClient, HallClient;
import 'package:thukit/thukit.dart' show CloudClient, MailClient, ThuKitClient;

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

class _FakeWave2CloudClient implements CloudClient {
  final List<String> cloudSearchQueries = [];
  final List<(String repoId, String path)> downloadLinkRequests = [];
  final List<(String repoId, String parentDir, String filename, int bytesLen, bool replace)>
  uploadFileRequests = [];
  int listCloudDirCount = 0;
  int loadShareLinksCalls = 0;

  @override
  Future<List<Map<String, dynamic>>> repos() async => const [
    {
      'id': 'repo-1',
      'name': '课程资料库',
      'owner': 'student@tsinghua.edu.cn',
      'owner_name': '张三',
      'size': 204800,
      'mtime': 1765584000,
      'permission': 'rw',
      'encrypted': false,
      'repo_type': 'mine',
    },
  ];

  @override
  Future<List<Map<String, dynamic>>> listDir({
    required String repoId,
    String path = '/',
  }) async {
    listCloudDirCount++;
    return const [
      {
        'id': 'file-1',
        'name': 'lecture01.pdf',
        'entry_type': 'file',
        'size': 102400,
        'mtime': 1765584000,
        'permission': 'rw',
      },
    ];
  }

  @override
  Future<Map<String, dynamic>> searchFiles({
    required String query,
    String? repoId,
    int? page,
    int? perPage,
  }) async {
    cloudSearchQueries.add(query);
    return {
      'query': query,
      'total': 1,
      'has_more': false,
      'results': const [
        {
          'repo_id': 'repo-1',
          'repo_name': '课程资料库',
          'fullpath': '/notes/os_review.pdf',
          'name': 'os_review.pdf',
          'is_dir': false,
          'size': 51200,
        },
      ],
    };
  }

  @override
  Future<String> downloadLink({
    required String repoId,
    required String path,
    bool reuse = false,
  }) async {
    downloadLinkRequests.add((repoId, path));
    final fileName = path.split('/').last;
    return 'https://cloud.tsinghua.edu.cn/seafhttp/files/token123/$fileName';
  }

  @override
  Future<List<Map<String, dynamic>>> shareLinks({
    String? repoId,
    String? path,
  }) async {
    loadShareLinksCalls++;
    return const [
      {
        'token': 'abc123',
        'link': 'https://cloud.tsinghua.edu.cn/f/abc123/',
        'repo_id': 'repo-1',
        'repo_name': '课程资料库',
        'path': '/week1.pdf',
        'obj_name': 'week1.pdf',
        'is_dir': false,
        'is_expired': false,
        'expire_date': '2027-01-01',
        'view_cnt': 12,
        'permissions': {
          'can_edit': false,
          'can_download': true,
          'can_upload': false,
        },
      },
    ];
  }

  @override
  Future<String> getUploadLink({
    required String repoId,
    String parentDir = '/',
  }) async => 'https://cloud.tsinghua.edu.cn/seafhttp/upload-api/upload-token';

  @override
  Future<Map<String, dynamic>> uploadFileBytes({
    required String uploadLink,
    String parentDir = '/',
    required String filename,
    required List<int> bytes,
    bool replace = true,
  }) async {
    uploadFileRequests.add((
      'repo-1',
      parentDir,
      filename,
      bytes.length,
      replace,
    ));
    return {
      'id': 'uploaded-1',
      'name': filename,
      'size': bytes.length,
      'raw_response': 'ok',
    };
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeWave2MailClient implements MailClient {
  int loadMailProfileCalls = 0;
  final List<(String mids, bool read)> markReadCalls = [];
  final List<(String mids, bool flagged)> markFlaggedCalls = [];

  @override
  Future<Map<String, dynamic>> userAttrs({String? sid}) async {
    loadMailProfileCalls++;
    return const {
      'email': 'zhangsan@mails.tsinghua.edu.cn',
      'display_name': '张三',
    };
  }

  @override
  Future<List<Map<String, dynamic>>> folders({String? sid}) async => const [
    {
      'id': 1,
      'name': '收件箱',
      'message_count': 10,
      'unread_count': 2,
      'size_bytes': 1048576,
    },
  ];

  @override
  Future<Map<String, dynamic>> messages({
    required int folderId,
    int start = 0,
    int limit = 20,
    String? sid,
  }) async => {
    'folder_id': folderId,
    'start': start,
    'limit': limit,
    'total': 1,
    'messages': const [
      {
        'id': 'mid-1',
        'folder_id': 1,
        'subject': '期末考试安排通知',
        'from': 'jwc@tsinghua.edu.cn',
        'to': ['zhangsan@mails.tsinghua.edu.cn'],
        'received_at': '2026-12-13T08:30:00Z',
        'size_bytes': 4096,
        'unread': true,
        'flagged': false,
        'has_attachments': false,
        'snippet': '请各位同学按时参加期末考试。',
      },
    ],
  };

  @override
  Future<Map<String, dynamic>> readMessage({
    required String messageId,
    bool markRead = false,
    String? sid,
  }) async => {
    'id': messageId,
    'folder_id': 1,
    'subject': '期末考试安排通知',
    'from': 'jwc@tsinghua.edu.cn',
    'to': const ['zhangsan@mails.tsinghua.edu.cn'],
    'cc': const <String>[],
    'received_at': '2026-12-13T08:30:00Z',
    'text_body': '请各位同学按时参加期末考试。',
    'attachments': const <Map<String, dynamic>>[],
  };

  @override
  Future<Map<String, dynamic>> markRead({
    required List<String> mids,
    required bool read,
    String? sid,
  }) async {
    markReadCalls.add((mids.join(','), read));
    return {'operation': 'mark_read', 'affected_ids': mids};
  }

  @override
  Future<Map<String, dynamic>> markFlagged({
    required List<String> mids,
    required bool flagged,
    String? sid,
  }) async {
    markFlaggedCalls.add((mids.join(','), flagged));
    return {'operation': 'mark_flagged', 'affected_ids': mids};
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeWave2CareerClient implements CareerClient {
  final List<(String? keyword, int page)> jobPostsCalls = [];

  @override
  Future<List<Map<String, dynamic>>> jobPosts({
    String? keyword,
    String? employer,
    String? location,
    String? jobType,
    String? degree,
    int page = 1,
  }) async {
    jobPostsCalls.add((keyword, page));
    if (keyword != null && keyword.isNotEmpty) {
      return const [
        {
          'id': 'job-search-1',
          'title': '大模型算法工程师',
          'employer': '清华系AI实验室',
          'publish_date': '2026-12-13',
          'scope': '北京',
          'detail_url': 'https://career.tsinghua.edu.cn/job/search-1',
        },
      ];
    }
    return const [
      {
        'id': 'job-1',
        'title': '系统研发工程师',
        'employer': '某科技公司',
        'publish_date': '2026-12-12',
        'scope': '北京',
        'detail_url': 'https://career.tsinghua.edu.cn/job/1',
      },
    ];
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeWave2HallClient implements HallClient {
  final List<BigInt> detailCalls = [];

  @override
  Future<Map<String, dynamic>> eventDetail(BigInt eventId) async {
    detailCalls.add(eventId);
    return {
      'id': eventId.toString(),
      'title': '清华大学新年音乐会',
      'show_time': '2026-12-31 19:30',
      'venue': '新清华学堂',
      'ticket_price': '¥80-380',
      'status': '售票中',
      'description': '清华大学交响乐团年度专场演出。',
      'detail_url': 'https://www.hall.tsinghua.edu.cn/info/$eventId',
    };
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeWave2ThuKitClient implements ThuKitClient {
  _FakeWave2ThuKitClient({
    required this.cloud,
    required this.mail,
    required this.career,
    required this.hall,
  });

  @override
  final _FakeWave2CloudClient cloud;

  @override
  final _FakeWave2MailClient mail;

  @override
  final _FakeWave2CareerClient career;

  @override
  final _FakeWave2HallClient hall;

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

      final cloud = _FakeWave2CloudClient();
      final sdk = _FakeWave2ThuKitClient(
        cloud: cloud,
        mail: _FakeWave2MailClient(),
        career: _FakeWave2CareerClient(),
        hall: _FakeWave2HallClient(),
      );
      await tester.pumpWidget(
        ProviderScope(
          overrides: [thuKitClientProvider.overrideWith((ref) async => sdk)],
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
      expect(cloud.downloadLinkRequests, [('repo-1', '/lecture01.pdf')]);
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
      expect(cloud.cloudSearchQueries, ['os_review']);
      expect(find.text('os_review.pdf'), findsOneWidget);

      await tester.tap(
        find.byKey(const ValueKey('cloud-link-repo-1::/notes/os_review.pdf')),
      );
      await tester.pumpAndSettle();
      expect(cloud.downloadLinkRequests.last, ('repo-1', '/notes/os_review.pdf'));
      await tester.tap(find.text('关闭'));
      await tester.pumpAndSettle();

      // Clear search returns to browse view.
      await tester.tap(find.text('清除'));
      await tester.pumpAndSettle();
      expect(find.text('os_review.pdf'), findsNothing);

      // Open "我的外链" centered AlertDialog & copy link.
      await tester.tap(find.text('我的外链'));
      await tester.pumpAndSettle();
      expect(cloud.loadShareLinksCalls, 1);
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
      final cloud = _FakeWave2CloudClient();
      final sdk = _FakeWave2ThuKitClient(
        cloud: cloud,
        mail: _FakeWave2MailClient(),
        career: _FakeWave2CareerClient(),
        hall: _FakeWave2HallClient(),
      );
      final openedPaths = <String>[];
      final downloadedFiles = <(String url, String outputPath)>[];
      await tester.pumpWidget(
        ProviderScope(
          overrides: [thuKitClientProvider.overrideWith((ref) async => sdk)],
          child: MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(
                child: CloudLibrariesBrowserCard(
                  savePathPicker: (suggested) async =>
                      '/tmp/downloads/$suggested',
                  uploadFilePicker: () async => XFile.fromData(
                    Uint8List.fromList([1, 2, 3, 4]),
                    path: '/tmp/uploads/homework02.pdf',
                    name: 'homework02.pdf',
                  ),
                  fileOpener: (filePath) async {
                    openedPaths.add(filePath);
                    return true;
                  },
                  fileDownloader: (url, outputPath) async {
                    downloadedFiles.add((url, outputPath));
                    return 102400;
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
      final dirLoadsBefore = cloud.listCloudDirCount;

      // Direct download.
      await tester.tap(
        find.byKey(const ValueKey('cloud-download-repo-1::/lecture01.pdf')),
      );
      await tester.pumpAndSettle();
      expect(cloud.downloadLinkRequests, [('repo-1', '/lecture01.pdf')]);
      expect(downloadedFiles, [
        (
          'https://cloud.tsinghua.edu.cn/seafhttp/files/token123/lecture01.pdf',
          '/tmp/downloads/lecture01.pdf',
        ),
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
      expect(cloud.uploadFileRequests, [
        ('repo-1', '/', 'homework02.pdf', 4, false),
      ]);
      expect(cloud.listCloudDirCount, greaterThan(dirLoadsBefore));
    },
  );

  testWidgets(
    'CampusMailReadDialog displays profile/quota summary and supports mark read & flag in list and detail',
    (tester) async {
      final mail = _FakeWave2MailClient();
      final sdk = _FakeWave2ThuKitClient(
        cloud: _FakeWave2CloudClient(),
        mail: mail,
        career: _FakeWave2CareerClient(),
        hall: _FakeWave2HallClient(),
      );
      await tester.pumpWidget(
        ProviderScope(
          overrides: [thuKitClientProvider.overrideWith((ref) async => sdk)],
          child: const MaterialApp(
            home: Scaffold(body: CampusMailReadDialog()),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(mail.loadMailProfileCalls, 1);
      expect(
        find.text('张三 <zhangsan@mails.tsinghua.edu.cn>'),
        findsOneWidget,
      );
      expect(find.textContaining('共 10 封'), findsOneWidget);
      expect(find.text('期末考试安排通知'), findsOneWidget);

      // Toggle read & star from list row.
      await tester.tap(find.byTooltip('标为已读'));
      await tester.pumpAndSettle();
      expect(mail.markReadCalls, [('mid-1', true)]);
      expect(find.byTooltip('标为未读'), findsOneWidget);

      await tester.tap(find.byTooltip('标星'));
      await tester.pumpAndSettle();
      expect(mail.markFlaggedCalls, [('mid-1', true)]);
      expect(find.byTooltip('取消标星'), findsOneWidget);

      // Open message detail and toggle back to unread & unflagged.
      await tester.tap(find.text('期末考试安排通知'));
      await tester.pumpAndSettle();
      expect(find.text('请各位同学按时参加期末考试。'), findsOneWidget);

      await tester.tap(find.text('标为未读'));
      await tester.pumpAndSettle();
      expect(mail.markReadCalls.last, ('mid-1', false));

      await tester.tap(find.text('取消标星'));
      await tester.pumpAndSettle();
      expect(mail.markFlaggedCalls.last, ('mid-1', false));
    },
  );

  testWidgets(
    'CareerJobsReadSection searches by keyword and clears back to default job list',
    (tester) async {
      final career = _FakeWave2CareerClient();
      final sdk = _FakeWave2ThuKitClient(
        cloud: _FakeWave2CloudClient(),
        mail: _FakeWave2MailClient(),
        career: career,
        hall: _FakeWave2HallClient(),
      );
      await tester.pumpWidget(
        ProviderScope(
          overrides: [thuKitClientProvider.overrideWith((ref) async => sdk)],
          child: const MaterialApp(
            home: Scaffold(body: CareerJobsReadSection()),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(career.jobPostsCalls, [(null, 1)]);
      expect(find.text('系统研发工程师'), findsOneWidget);

      await tester.enterText(find.byType(ThudoTextField), '算法');
      await tester.tap(find.text('搜索'));
      await tester.pumpAndSettle();

      expect(career.jobPostsCalls.last, ('算法', 1));
      expect(find.text('大模型算法工程师'), findsOneWidget);

      await tester.tap(find.text('清除'));
      await tester.pumpAndSettle();

      expect(career.jobPostsCalls, [(null, 1), ('算法', 1), (null, 1)]);
      expect(find.text('系统研发工程师'), findsOneWidget);
    },
  );

  testWidgets(
    'showHallEventDetailDialog loads event detail directly from thuKitClientProvider',
    (tester) async {
      final hall = _FakeWave2HallClient();
      final sdk = _FakeWave2ThuKitClient(
        cloud: _FakeWave2CloudClient(),
        mail: _FakeWave2MailClient(),
        career: _FakeWave2CareerClient(),
        hall: hall,
      );
      await tester.pumpWidget(
        ProviderScope(
          overrides: [thuKitClientProvider.overrideWith((ref) async => sdk)],
          child: MaterialApp(
            home: Scaffold(
              body: Builder(
                builder: (context) => ElevatedButton(
                  onPressed: () => showHallEventDetailDialog(
                    context,
                    eventId: '20261231',
                    title: '新年音乐会',
                  ),
                  child: const Text('查看演出详情'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('查看演出详情'));
      await tester.pumpAndSettle();

      expect(hall.detailCalls, [BigInt.from(20261231)]);
      expect(find.text('清华大学新年音乐会'), findsWidgets);
      expect(find.text('新清华学堂'), findsWidgets);
      expect(find.text('售票中'), findsWidgets);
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

      // Unified single-page layout loads counters, loans, history, holds, and fines together
      expect(gw.loadCountersCalls, 1);
      expect(gw.loadLoansCalls, 1);
      expect(gw.loanHistoryCalls, [(0, 20)]);
      expect(gw.loadHoldsCalls, 1);
      expect(gw.loadFinesCalls, 1);
      expect(find.text('当前借阅'), findsWidgets);
      expect(find.text('我的预约'), findsWidgets);
      expect(find.text('深入理解计算机系统'), findsOneWidget);
      expect(find.text('馆藏检索'), findsOneWidget);

      await tester.tap(find.text('续借'));
      await tester.pumpAndSettle();
      expect(gw.renewLoanCalls, [['loan-1']]);
      expect(find.textContaining('2027-01-20'), findsOneWidget);

      // Loan History rendered directly on the same page
      final historyTitle = find.text('计算机网络：自顶向下方法');
      await tester.scrollUntilVisible(historyTitle, 200);
      await tester.pumpAndSettle();
      expect(historyTitle, findsOneWidget);

      // Holds + AlertDialog confirm cancel rendered directly on the same page
      final holdTitle = find.text('编译原理（龙书）');
      await tester.scrollUntilVisible(holdTitle, 200);
      await tester.pumpAndSettle();
      expect(holdTitle, findsOneWidget);

      final cancelHoldBtn = find.text('取消预约');
      await tester.scrollUntilVisible(cancelHoldBtn, 200);
      await tester.pumpAndSettle();
      await tester.tap(cancelHoldBtn);
      await tester.pumpAndSettle();
      expect(find.text('确认取消预约'), findsOneWidget);

      await tester.tap(find.text('确认取消'));
      await tester.pumpAndSettle();
      expect(gw.cancelHoldCalls, ['hold-001']);
      expect(find.text('编译原理（龙书）'), findsNothing);

      // Fines rendered directly on the same page
      final fineTitle = find.text('机器学习实战');
      await tester.scrollUntilVisible(fineTitle, 200);
      await tester.pumpAndSettle();
      expect(fineTitle, findsOneWidget);
      expect(find.text('¥2.50'), findsWidgets);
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
