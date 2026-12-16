import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:thudo/core/core.dart';
import 'package:thudo/data/campus_runtime.dart' as runtime_gateway;
import 'package:thudo/data/thukit_failure.dart';
import 'package:thudo/features/academic_extra/academic_extra_page.dart';
import 'package:thudo/features/finance/finance_page.dart';
import 'package:thudo/features/finance/invoice_preview_page.dart';
import 'package:thudo/features/services/extra_campus_services_page.dart';
import 'package:thudo/src/rust/api/runtime.dart' as runtime_api;
import 'package:thudo/state/thukit_academic_extra_controller.dart';
import 'package:thudo/state/thukit_finance_controller.dart';
import 'package:thukit/invoice.dart' as invoice_sdk;
import 'package:thukit/program.dart'
    show
        ProgramCompletion,
        ProgramCourse,
        ProgramCourseSet,
        ProgramCourseSetKind,
        ProgramCourseState;
import 'package:thukit/read.dart'
    show CacheFreshness, ReadCoverage, ReadMetadata, ReadResult, ReadSource;

final _liveMeta = ReadMetadata(
  source: ReadSource.live,
  freshness: CacheFreshness.notApplicable,
  observedAt: DateTime.utc(2026, 12, 16, 10, 0),
  coverage: ReadCoverage.complete,
);

class _FakeFinanceGatewayForInvoice extends Fake implements FinanceGateway {
  _FakeFinanceGatewayForInvoice(this.page);

  final invoice_sdk.InvoicePage page;

  @override
  Future<ReadResult<invoice_sdk.InvoicePage>> invoiceList({
    required int page,
  }) async => ReadResult(data: this.page, metadata: _liveMeta);

  @override
  Future<ReadResult<invoice_sdk.InvoiceDocument>> invoiceDocument({
    required String referenceId,
  }) async => ReadResult(
    data: invoice_sdk.InvoiceDocument(
      bytes: Uint8List.fromList(
        '%PDF-1.4\n1 0 obj\n<<>>\nendobj\n%%EOF'.codeUnits,
      ),
    ),
    metadata: _liveMeta,
  );
}

class _EmptyCourseSelectionGateway extends Fake
    implements runtime_gateway.SafeCampusActionsRuntimeGateway, runtime_gateway.P3CampusRuntimeGateway {
  @override
  Future<runtime_api.CourseSelectionSelectedResultDto>
  loadCourseSelectionSelected({String? term}) async {
    return const runtime_api.CourseSelectionSelectedResultDto(
      term: '2026-2027-1',
      stage: 'closed',
      courses: [],
      source: 'live',
      status: 'ready',
      generatedAt: '2026-12-16T10:00:00+08:00',
    );
  }

  @override
  Future<runtime_api.CourseSelectionSelectedResultDto>
  loadCourseSelectionWishList({String? term}) async {
    return const runtime_api.CourseSelectionSelectedResultDto(
      term: '2026-2027-1',
      stage: 'closed',
      courses: [],
      source: 'live',
      status: 'ready',
      generatedAt: '2026-12-16T10:00:00+08:00',
    );
  }

  @override
  Future<runtime_api.CourseCatalogSearchResultDto> searchCourseCatalog({
    required String query,
    String? term,
  }) async {
    return runtime_api.CourseCatalogSearchResultDto(
      query: query,
      term: term ?? '2026-2027-1',
      stage: 'closed',
      entries: const [],
      source: 'live',
      status: 'ready',
      generatedAt: '2026-12-16T10:00:00+08:00',
    );
  }
}

void main() {
  tearDown(() {
    AppWebViewBridge.instance.reset();
  });

  group('#6 WebView SSO ticket reload, SPA auth redirect & cookie compat', () {
    test('detects one-time SSO tickets and reload reauthentication conditions', () {
      expect(
        AuthenticatedWebViewPage.hasOneTimeSsoTicket(
          Uri.parse('https://93001.tsinghua.edu.cn/?ticket=ST-12345'),
        ),
        isTrue,
      );
      expect(
        AuthenticatedWebViewPage.hasOneTimeSsoTicket(
          Uri.parse('https://93001.tsinghua.edu.cn/#/repair?st=ABC'),
        ),
        isTrue,
      );
      expect(
        AuthenticatedWebViewPage.hasOneTimeSsoTicket(
          Uri.parse('https://93001.tsinghua.edu.cn/#/repair'),
        ),
        isFalse,
      );

      expect(
        AuthenticatedWebViewPage.shouldReauthenticateOnReload(
          Uri.parse('https://93001.tsinghua.edu.cn/?ticket=ST-999'),
        ),
        isTrue,
      );
      expect(
        AuthenticatedWebViewPage.shouldReauthenticateOnReload(
          Uri.parse('https://id.tsinghua.edu.cn/do/off/ui/auth/doubleauth/check'),
        ),
        isTrue,
      );
      expect(
        AuthenticatedWebViewPage.shouldReauthenticateOnReload(
          Uri.parse('https://93001.tsinghua.edu.cn/#/repair'),
        ),
        isFalse,
      );

      expect(
        AuthenticatedWebViewPage.isAuthRedirectFromCampusApp(
          destination: Uri.parse(
            'https://id.tsinghua.edu.cn/do/off/ui/auth/login/form/123',
          ),
          originalTarget: Uri.parse('https://93001.tsinghua.edu.cn/#/repair'),
        ),
        isTrue,
      );
      expect(
        AuthenticatedWebViewPage.isAuthRedirectFromCampusApp(
          destination: Uri.parse(
            'https://id.tsinghua.edu.cn/do/off/ui/auth/login/form/123',
          ),
          originalTarget: Uri.parse('https://id.tsinghua.edu.cn/do/off/ui/auth/login'),
        ),
        isFalse,
      );
    });

    test('builds leading-dot and host-only compatible cookie candidates', () {
      const cookie = CampusWebViewCookie(
        name: 'SESSION',
        value: 'abc',
        domain: '.tsinghua.edu.cn',
        path: '/',
        secure: true,
        httpOnly: true,
      );
      final candidates =
          AuthenticatedWebViewPage.buildCompatibleCookiesForInjection(
            cookie,
            Uri.parse('https://93001.tsinghua.edu.cn/#/repair'),
          );
      expect(
        candidates.map((c) => c.domain).toList(),
        containsAllInOrder([
          '.tsinghua.edu.cn',
          'tsinghua.edu.cn',
          '93001.tsinghua.edu.cn',
        ]),
      );
    });

    testWidgets(
      'reload re-prepares session when current URL contains one-time ticket and cookie injector falls back from leading-dot domain',
      (tester) async {
        var prepareCalls = 0;
        final injectedDomains = <String>[];

        await tester.pumpWidget(
          MaterialApp(
            theme: ThudoTheme.light(),
            home: AuthenticatedWebViewPage(
              title: '网上报修',
              url: CampusWebViewRegistry.logisticsRepairDirectUrl,
              sessionLoader: (targetUrl) async {
                prepareCalls++;
                return CampusWebViewSession(
                  targetUrl: '$targetUrl?ticket=ONE_TIME_$prepareCalls',
                  authenticated: true,
                  cookies: const [
                    CampusWebViewCookie(
                      name: 'JSESSIONID',
                      value: 'sid',
                      domain: '.93001.tsinghua.edu.cn',
                      path: '/',
                      secure: true,
                      httpOnly: true,
                    ),
                  ],
                );
              },
              cookieInjector: (cookie, _) async {
                if (cookie.domain.startsWith('.')) {
                  throw StateError('leading dot rejected');
                }
                injectedDomains.add(cookie.domain);
              },
              webViewBuilder: (_, ctx) => Center(
                child: Text('WEBVIEW:${ctx.currentUrl}'),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(prepareCalls, 1);
        expect(injectedDomains, ['93001.tsinghua.edu.cn']);
        expect(find.textContaining('ONE_TIME_1'), findsOneWidget);

        await tester.tap(find.byKey(const Key('webview_refresh_button')));
        await tester.pumpAndSettle();

        expect(prepareCalls, 2);
        expect(find.textContaining('ONE_TIME_2'), findsOneWidget);
      },
    );
  });

  group('#11 Invoice enhanced metadata & in-app PDF preview', () {
    final sampleRecord = invoice_sdk.InvoiceRecord(
      title: '2026学年住宿费电子发票',
      paymentItem: '学生公寓住宿费',
      issuerDepartment: '清华大学财务处',
      issuedOn: '2026-09-02',
      invoiceNo: 'INV-20260902001',
      businessNo: 'BIZ-2026-8899',
      kind: '财政电子票据',
      invoiceAmountCents: BigInt.from(75000),
      billAmountCents: BigInt.from(75000),
      taxAmountCents: BigInt.zero,
      reimbursable: true,
      redLetter: false,
      note: '紫荆公寓2号楼秋季学期',
      referenceId: 'invoice:1:0',
    );

    testWidgets(
      'InvoicesPage shows enriched fields and 预览 PDF button',
      (tester) async {
        final fakeGateway = _FakeFinanceGatewayForInvoice(
          invoice_sdk.InvoicePage(
            total: BigInt.one,
            records: [sampleRecord],
          ),
        );

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              thuKitFinanceGatewayProvider.overrideWith((_) async => fakeGateway),
            ],
            child: MaterialApp(
              theme: ThudoTheme.light(),
              home: const InvoicesPage(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('2026学年住宿费电子发票'), findsOneWidget);
        expect(find.textContaining('业务号 BIZ-2026-8899'), findsOneWidget);
        expect(find.textContaining('备注：紫荆公寓2号楼秋季学期'), findsOneWidget);
        expect(find.text('预览 PDF'), findsOneWidget);
        expect(find.text('下载 PDF'), findsOneWidget);
      },
    );

    testWidgets(
      'InvoicePreviewPage fetches PDF bytes and renders embedded PDF preview + full metadata',
      (tester) async {
        String? requestedRef;
        await tester.pumpWidget(
          ProviderScope(
            child: MaterialApp(
              theme: ThudoTheme.light(),
              home: InvoicePreviewPage(
                record: sampleRecord,
                documentLoader: (refId) async {
                  requestedRef = refId;
                  return ReadResult(
                    data: invoice_sdk.InvoiceDocument(
                      bytes: Uint8List.fromList(
                        '%PDF-1.4\n1 0 obj\n<<>>\nendobj\n%%EOF'.codeUnits,
                      ),
                    ),
                    metadata: _liveMeta,
                  );
                },
                pdfViewBuilder: (_, uri, bytes) => Center(
                  child: Text('EMBEDDED_PDF:${uri.path}:${bytes.length}'),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(requestedRef, 'invoice:1:0');
        expect(find.text('PDF 已就绪'), findsOneWidget);
        expect(find.textContaining('EMBEDDED_PDF:'), findsOneWidget);
        expect(find.text('INV-20260902001'), findsOneWidget);
        expect(find.text('BIZ-2026-8899'), findsOneWidget);
        expect(find.text('清华大学财务处'), findsOneWidget);
        expect(find.text('紫荆公寓2号楼秋季学期'), findsOneWidget);
      },
    );
  });

  group('#12 ProgramCompletion elected -> 进行中 + filter pills', () {
    testWidgets(
      'displays 进行中 label, count metric, and filters courses by state',
      (tester) async {
        final completion = ProgramCompletion(
          completedCredit: 4.0,
          compulsoryCredit: 4.0,
          restrictedCredit: 0.0,
          electiveCredit: 0.0,
          duplicatedCourses: const [],
          excludedCredit: null,
          courseSets: [
            ProgramCourseSet(
              name: '专业核心必修课',
              kind: ProgramCourseSetKind.compulsory,
              requiredCredit: 12.0,
              completedCredit: 4.0,
              requiredCourseCount: 3,
              completedCourseCount: 1,
              fullCompleted: false,
              courses: const [
                ProgramCourse(
                  courseId: '30240013',
                  name: '数据结构',
                  credit: 4.0,
                  grade: 'A',
                  point: 4.0,
                  state: ProgramCourseState.completed,
                ),
                ProgramCourse(
                  courseId: '30240024',
                  name: '操作系统',
                  credit: 4.0,
                  grade: null,
                  point: null,
                  state: ProgramCourseState.elected,
                ),
                ProgramCourse(
                  courseId: '30240034',
                  name: '编译原理',
                  credit: 4.0,
                  grade: null,
                  point: null,
                  state: ProgramCourseState.notCompleted,
                ),
              ],
            ),
          ],
        );

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              programCompletionProvider.overrideWith((_) async => completion),
            ],
            child: MaterialApp(
              theme: ThudoTheme.light(),
              home: const ProgramCompletionPage(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('program_in_progress_metric')), findsOneWidget);
        expect(find.text('进行中 (1)'), findsOneWidget);
        expect(find.text('已修 (1)'), findsOneWidget);
        expect(find.text('未修 (1)'), findsOneWidget);
        expect(find.text('操作系统'), findsOneWidget);

        await tester.tap(find.byKey(const Key('program_filter_in_progress')));
        await tester.pumpAndSettle();

        expect(find.text('操作系统'), findsOneWidget);
        expect(find.text('数据结构'), findsNothing);
        expect(find.text('编译原理'), findsNothing);
      },
    );
  });

  group('#13 PhysicalExam friendly non-undergraduate / permission notice', () {
    testWidgets(
      'renders friendly notice card instead of harsh error for permission/not_available failure',
      (tester) async {
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              physicalExamProvider.overrideWith(
                (_) async => throw const ThuKitFailure(
                  service: 'physical_exam',
                  code: 'not_available',
                ),
              ),
            ],
            child: MaterialApp(
              theme: ThudoTheme.light(),
              home: const PhysicalExamPage(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(
          find.byKey(const Key('physical_exam_permission_notice')),
          findsOneWidget,
        );
        expect(find.text('当前账号暂无体测成绩查询权限'), findsOneWidget);
        expect(find.textContaining('仅面向本科生开放'), findsOneWidget);
      },
    );
  });

  group('#15 CourseSelection consistent empty states across left and right panes', () {
    testWidgets(
      'wide layout renders non-blank empty/guidance cards on both panes',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 1200);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        await tester.pumpWidget(
          ProviderScope(
            child: MaterialApp(
              theme: ThudoTheme.light(),
              home: Scaffold(
                body: CourseSelectionReadDialog(
                  gateway: _EmptyCourseSelectionGateway(),
                  p3Gateway: _EmptyCourseSelectionGateway(),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(
          find.byKey(const Key('course_selection_catalog_idle')),
          findsOneWidget,
        );
        expect(
          find.byKey(const Key('course_selection_selected_empty')),
          findsOneWidget,
        );
        expect(
          find.byKey(const Key('course_selection_wishlist_empty')),
          findsOneWidget,
        );
        expect(find.textContaining('非选课时间'), findsWidgets);
      },
    );
  });
}
