import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_rust_bridge/flutter_rust_bridge_for_generated.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:thudo/core/design_system/thudo_theme.dart';
import 'package:thudo/data/campus_runtime.dart';
import 'package:thudo/features/finance/finance_page.dart';
import 'package:thudo/features/learn_announcements/learn_announcements_page.dart';
import 'package:thudo/features/services/yuketang_read_page.dart';
import 'package:thudo/src/rust/api/runtime.dart' as runtime_api;
import 'package:thudo/state/thukit_finance_controller.dart';
import 'package:thukit/bank.dart' as bank_sdk;
import 'package:thukit/invoice.dart' as invoice_sdk;
import 'package:thukit/read.dart'
    show CacheFreshness, ReadCoverage, ReadMetadata, ReadResult, ReadSource;

final _liveMetadata = ReadMetadata(
  source: ReadSource.live,
  freshness: CacheFreshness.notApplicable,
  observedAt: DateTime.utc(2026, 12, 13, 12, 0),
  coverage: ReadCoverage.complete,
);

class _FakeInvoiceRef implements InvoiceRef {
  @override
  void dispose() {}

  @override
  bool get isDisposed => false;
}

class _FakeFinanceGateway implements FinanceGateway {
  _FakeFinanceGateway({required this.invoicePage});

  final invoice_sdk.InvoicePage invoicePage;

  @override
  Future<ReadResult<invoice_sdk.InvoicePage>> invoiceList({
    required int page,
  }) async => ReadResult(data: invoicePage, metadata: _liveMetadata);

  @override
  Future<ReadResult<invoice_sdk.InvoiceDocument>> invoiceDocument({
    required String referenceId,
  }) async => ReadResult(
    data: invoice_sdk.InvoiceDocument(bytes: Uint8List.fromList([1, 2, 3, 4])),
    metadata: _liveMetadata,
  );

  @override
  Future<ReadResult<bank_sdk.GraduateIncomePage>> graduateIncome({
    required String begin,
    required String end,
  }) async => ReadResult(
    data: bank_sdk.GraduateIncomePage(total: BigInt.zero, records: const []),
    metadata: _liveMetadata,
  );

  @override
  Future<ReadResult<bank_sdk.BankPaymentLedger>> bankPaymentLedger({
    required bank_sdk.BankLedger ledger,
  }) async => ReadResult(
    data: bank_sdk.BankPaymentLedger(
      receiptCount: BigInt.zero,
      months: const [],
    ),
    metadata: _liveMetadata,
  );
}

class _FakeWave3BP3Gateway implements P3CampusRuntimeGateway {
  bool failUserInfo = false;

  final List<({String courseId, String announcementId, String savePath})>
  attachmentDownloads = [];
  final List<({InvoiceRef reference, String savePath})> invoiceDownloads = [];
  int userInfoCalls = 0;
  final List<({BigInt lessonId, BigInt presentationId})>
  lessonPresentationCalls = [];

  @override
  Future<runtime_api.LearnAttachmentDownloadResultDto>
  downloadLearnAnnouncementAttachmentById({
    required String courseId,
    required String announcementId,
    required String savePath,
  }) async {
    attachmentDownloads.add((
      courseId: courseId,
      announcementId: announcementId,
      savePath: savePath,
    ));
    return runtime_api.LearnAttachmentDownloadResultDto(
      courseId: courseId,
      announcementId: announcementId,
      fileName: 'midterm_syllabus.pdf',
      savePath: savePath,
      bytesWritten: BigInt.from(4096),
      generatedAt: '2026-12-13T12:00:00+08:00',
      source: 'live',
      status: 'ok',
    );
  }

  @override
  Future<runtime_api.InvoiceDocumentDownloadResultDto> downloadInvoiceDocument({
    required InvoiceRef reference,
    required String savePath,
  }) async {
    invoiceDownloads.add((reference: reference, savePath: savePath));
    return runtime_api.InvoiceDocumentDownloadResultDto(
      fileName: 'invoice_20260001.pdf',
      savePath: savePath,
      bytesWritten: BigInt.from(24576),
      generatedAt: '2026-12-13T12:00:00+08:00',
      source: 'live',
      status: 'ok',
    );
  }

  @override
  Future<runtime_api.YuketangUserInfoResultDto> loadYuketangUserInfo() async {
    userInfoCalls++;
    if (failUserInfo) {
      throw StateError('network unavailable');
    }
    return runtime_api.YuketangUserInfoResultDto(
      user: runtime_api.YuketangUserInfoDto(
        userId: BigInt.from(42),
        name: '张清华',
        schoolNumber: '2024010001',
        schoolName: '清华大学',
      ),
      generatedAt: '2026-12-13T12:00:00+08:00',
      source: 'live',
      status: 'ok',
    );
  }

  @override
  Future<runtime_api.YuketangCoursesResultDto> loadYuketangCourses() async {
    return runtime_api.YuketangCoursesResultDto(
      courses: [
        runtime_api.YuketangCourseDto(
          classroomId: BigInt.from(2001),
          courseId: BigInt.from(601),
          classroomName: '2026秋-编译原理01班',
          courseName: '编译原理',
          teacherName: '张悠慧',
          term: '2026-2027秋',
        ),
      ],
      generatedAt: '2026-12-13T12:00:00+08:00',
      source: 'live',
      status: 'ok',
    );
  }

  @override
  Future<runtime_api.YuketangActivitiesResultDto> loadYuketangActivities({
    required BigInt classroomId,
    required int page,
    required int offset,
  }) async {
    return runtime_api.YuketangActivitiesResultDto(
      classroomId: classroomId,
      page: page,
      offset: offset,
      total: BigInt.from(2),
      hasMore: false,
      activities: [
        runtime_api.YuketangActivityDto(
          id: BigInt.from(8001),
          classroomId: classroomId,
          coursewareId: '7001',
          kind: 'replay',
          rawType: PlatformInt64Util.from(14),
          title: '第 3 讲：词法分析回放',
          createdAt: '2026-09-20 08:00',
          status: '可回看',
        ),
        runtime_api.YuketangActivityDto(
          id: BigInt.from(7002),
          classroomId: classroomId,
          coursewareId: '8002',
          kind: 'presentation',
          rawType: PlatformInt64Util.from(2),
          title: '第 4 讲：语法分析课件',
          createdAt: '2026-09-22 09:50',
        ),
      ],
      generatedAt: '2026-12-13T12:01:00+08:00',
      source: 'live',
      status: 'ok',
    );
  }

  @override
  Future<runtime_api.YuketangReplayInfoResultDto> loadYuketangReplayInfo({
    required BigInt lessonId,
  }) async {
    return runtime_api.YuketangReplayInfoResultDto(
      replay: runtime_api.YuketangReplayInfoDto(
        lessonId: lessonId,
        title: '第 3 讲：词法分析回放',
        durationSeconds: BigInt.from(3600),
        videoUrl: 'https://pro.yuketang.cn/v2/web/replay/8001',
        createdAt: '2026-09-20 08:00',
      ),
      generatedAt: '2026-12-13T12:02:00+08:00',
      source: 'live',
      status: 'ok',
    );
  }

  @override
  Future<runtime_api.YuketangPresentationDetailResultDto>
  loadYuketangLessonPresentationDetail({
    required BigInt lessonId,
    required BigInt presentationId,
  }) async {
    lessonPresentationCalls.add((
      lessonId: lessonId,
      presentationId: presentationId,
    ));
    return runtime_api.YuketangPresentationDetailResultDto(
      presentation: runtime_api.YuketangPresentationDetailDto(
        presentationId: presentationId,
        title: '单节课件-$lessonId-$presentationId',
        slides: const [
          runtime_api.YuketangSlideDto(index: 0, hasProblem: false),
          runtime_api.YuketangSlideDto(index: 1, hasProblem: true),
        ],
      ),
      generatedAt: '2026-12-13T12:03:00+08:00',
      source: 'live',
      status: 'ok',
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  group('Wave 3B Learn announcement attachment download & open', () {
    testWidgets(
      'downloads via P3 gateway, shows open/copy buttons, and invokes opener & clipboard',
      (tester) async {
        String? copiedText;
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(SystemChannels.platform, (call) async {
              if (call.method == 'Clipboard.setData') {
                final args = call.arguments as Map<dynamic, dynamic>;
                copiedText = args['text'] as String?;
              }
              return null;
            });
        addTearDown(() {
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
              .setMockMethodCallHandler(SystemChannels.platform, null);
        });

        final p3Gateway = _FakeWave3BP3Gateway();
        final openedPaths = <String>[];
        const announcement = LearnAnnouncement(
          announcementId: 'ann-3b-1',
          courseId: 'course-cs-101',
          title: '期中考试大纲发布',
          content: '请下载附件查看期中考试范围。',
          publisher: '助教',
          publishedAt: '2026-10-10 10:00',
          expired: false,
          attachmentName: 'midterm_syllabus.pdf',
        );

        await tester.pumpWidget(
          MaterialApp(
            theme: ThudoTheme.light(),
            home: Scaffold(
              body: LearnAnnouncementDetailDialog(
                announcement: announcement,
                p3Gateway: p3Gateway,
                savePathPicker: (_) async => '/tmp/midterm_syllabus.pdf',
                fileOpener: (path) async {
                  openedPaths.add(path);
                  return true;
                },
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final downloadBtn = find.byKey(
          const ValueKey<String>('learn-announcement-attachment-download'),
        );
        expect(downloadBtn, findsOneWidget);

        await tester.tap(downloadBtn);
        await tester.pumpAndSettle();

        expect(p3Gateway.attachmentDownloads, hasLength(1));
        expect(p3Gateway.attachmentDownloads.first.courseId, 'course-cs-101');
        expect(p3Gateway.attachmentDownloads.first.announcementId, 'ann-3b-1');
        expect(
          p3Gateway.attachmentDownloads.first.savePath,
          '/tmp/midterm_syllabus.pdf',
        );
        final card = find.byKey(
          const ValueKey<String>('learn-announcement-attachment-card'),
        );
        expect(
          find.descendant(of: card, matching: find.textContaining('已保存附件')),
          findsOneWidget,
        );
        expect(
          find.descendant(of: card, matching: find.textContaining('4.0 KB')),
          findsOneWidget,
        );

        final openBtn = find.byKey(
          const ValueKey<String>('learn-announcement-attachment-open'),
        );
        final copyBtn = find.byKey(
          const ValueKey<String>('learn-announcement-attachment-copy-path'),
        );
        expect(openBtn, findsOneWidget);
        expect(copyBtn, findsOneWidget);

        await tester.tap(openBtn);
        await tester.pumpAndSettle();
        expect(openedPaths, ['/tmp/midterm_syllabus.pdf']);

        await tester.tap(copyBtn);
        await tester.pumpAndSettle();
        expect(copiedText, '/tmp/midterm_syllabus.pdf');
      },
    );
  });

  group('Wave 3B Finance invoice PDF native download & open', () {
    testWidgets(
      'downloads invoice PDF via P3 gateway, displays bytes, opens PDF, and copies path',
      (tester) async {
        String? copiedText;
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(SystemChannels.platform, (call) async {
              if (call.method == 'Clipboard.setData') {
                final args = call.arguments as Map<dynamic, dynamic>;
                copiedText = args['text'] as String?;
              }
              return null;
            });
        addTearDown(() {
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
              .setMockMethodCallHandler(SystemChannels.platform, null);
        });

        final p3Gateway = _FakeWave3BP3Gateway();
        final fakeRef = _FakeInvoiceRef();
        final openedPaths = <String>[];
        final financeGateway = _FakeFinanceGateway(
          invoicePage: invoice_sdk.InvoicePage(
            total: BigInt.from(1),
            records: [
              invoice_sdk.InvoiceRecord(
                businessNo: 'BIZ-2026-001',
                title: '2026秋季学费电子发票',
                issuerDepartment: '清华大学财务处',
                paymentItem: '学费',
                invoiceNo: '20260001',
                issuedOn: '2026-09-05',
                note: '',
                kind: '中央非税收入统一票据',
                reimbursable: true,
                redLetter: false,
                billAmountCents: BigInt.from(500000),
                invoiceAmountCents: BigInt.from(500000),
                taxAmountCents: BigInt.zero,
                referenceId: 'invoice:1:0',
              ),
            ],
          ),
        );

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              thuKitFinanceGatewayProvider.overrideWith(
                (ref) async => financeGateway,
              ),
            ],
            child: MaterialApp(
              theme: ThudoTheme.light(),
              home: InvoicesPage(
                p3Gateway: p3Gateway,
                invoiceRefResolver: (_) async => fakeRef,
                savePathPicker: (_) async => '/tmp/invoice_20260001.pdf',
                fileOpener: (path) async {
                  openedPaths.add(path);
                  return true;
                },
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('2026秋季学费电子发票'), findsOneWidget);
        expect(find.text('下载 PDF'), findsOneWidget);
        expect(find.text('在浏览器中查看'), findsOneWidget);

        await tester.tap(
          find.byKey(const ValueKey<String>('invoice-download-pdf-invoice:1:0')),
        );
        await tester.pumpAndSettle();

        expect(p3Gateway.invoiceDownloads, hasLength(1));
        expect(p3Gateway.invoiceDownloads.first.reference, same(fakeRef));
        expect(
          p3Gateway.invoiceDownloads.first.savePath,
          '/tmp/invoice_20260001.pdf',
        );
        expect(find.text('已保存 PDF（24.0 KB）'), findsOneWidget);

        await tester.tap(
          find.byKey(const ValueKey<String>('invoice-open-pdf-invoice:1:0')),
        );
        await tester.pumpAndSettle();
        expect(openedPaths, ['/tmp/invoice_20260001.pdf']);

        await tester.tap(
          find.byKey(const ValueKey<String>('invoice-copy-path-invoice:1:0')),
        );
        await tester.pumpAndSettle();
        expect(copiedText, '/tmp/invoice_20260001.pdf');
      },
    );
  });

  group('Wave 3B Yuketang user info & lesson presentation detail', () {
    testWidgets(
      'displays user info banner and loads lesson presentation detail for replay & presentation',
      (tester) async {
        addTearDown(() => tester.binding.setSurfaceSize(null));
        await tester.binding.setSurfaceSize(const Size(1200, 900));

        final gateway = _FakeWave3BP3Gateway();
        await tester.pumpWidget(
          ProviderScope(
            child: MaterialApp(
              theme: ThudoTheme.light(),
              home: YuketangReadPage(gateway: gateway),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(gateway.userInfoCalls, 1);
        expect(
          find.byKey(const ValueKey<String>('yuketang-user-info-banner')),
          findsOneWidget,
        );
        expect(find.text('张清华'), findsOneWidget);
        expect(find.text('清华大学'), findsOneWidget);
        expect(find.text('学号：2024010001'), findsOneWidget);

        // Select course
        await tester.tap(find.text('编译原理'));
        await tester.pumpAndSettle();

        // Open replay with linked presentationId (coursewareId: '7001')
        await tester.tap(find.text('第 3 讲：词法分析回放'));
        await tester.pumpAndSettle();

        expect(find.byType(AlertDialog), findsOneWidget);
        expect(
          find.byKey(
            const ValueKey<String>('yuketang-lesson-presentation-section'),
          ),
          findsOneWidget,
        );
        expect(gateway.lessonPresentationCalls, [
          (lessonId: BigInt.from(8001), presentationId: BigInt.from(7001)),
        ]);
        expect(find.text('单节课件-8001-7001'), findsOneWidget);
        expect(find.text('共 2 页课件'), findsOneWidget);

        await tester.tap(find.text('关闭'));
        await tester.pumpAndSettle();

        // Open presentation with linked lessonId (coursewareId: '8002')
        await tester.tap(find.text('第 4 讲：语法分析课件'));
        await tester.pumpAndSettle();

        expect(find.byType(AlertDialog), findsOneWidget);
        expect(gateway.lessonPresentationCalls, [
          (lessonId: BigInt.from(8001), presentationId: BigInt.from(7001)),
          (lessonId: BigInt.from(8002), presentationId: BigInt.from(7002)),
        ]);
        expect(find.text('单节课件-8002-7002'), findsOneWidget);
      },
    );

    testWidgets(
      'degrades silently when loadYuketangUserInfo fails without blocking courses',
      (tester) async {
        addTearDown(() => tester.binding.setSurfaceSize(null));
        await tester.binding.setSurfaceSize(const Size(1200, 900));

        final gateway = _FakeWave3BP3Gateway()..failUserInfo = true;
        await tester.pumpWidget(
          ProviderScope(
            child: MaterialApp(
              theme: ThudoTheme.light(),
              home: YuketangReadPage(gateway: gateway),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(gateway.userInfoCalls, 1);
        expect(
          find.byKey(const ValueKey<String>('yuketang-user-info-banner')),
          findsNothing,
        );
        expect(find.text('编译原理'), findsOneWidget);
      },
    );
  });
}
