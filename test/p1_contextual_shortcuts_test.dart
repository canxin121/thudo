import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:forui/forui.dart';
import 'package:thudo/core/core.dart';
import 'package:thudo/data/campus_runtime.dart';
import 'package:thudo/data/registrar_repository.dart';
import 'package:thudo/features/auth/account_management_panel.dart';
import 'package:thudo/features/finance/finance_page.dart';
import 'package:thudo/features/learn_files/learn_course_files_dialog.dart';
import 'package:thudo/features/registrar/registrar_read_pages.dart';
import 'package:thudo/features/services/peer_service_registry.dart';
import 'package:thudo/state/campus_account_sessions.dart';
import 'package:thudo/state/thukit_finance_controller.dart';
import 'package:thukit/bank.dart' as bank_sdk;
import 'package:thukit/invoice.dart' as invoice_sdk;
import 'package:thukit/read.dart' show ReadResult;

class _FakeLearnFilesGateway implements LearnFilesRuntimeGateway {
  @override
  Future<LearnFileList> loadLearnFiles({required String courseId}) async {
    return LearnFileList(
      courseId: courseId,
      complete: true,
      files: const <LearnFile>[],
      generatedAt: '2026-04-01T00:00:00Z',
      source: 'live',
      status: 'ok',
    );
  }

  @override
  Future<LearnFileCategoryList> loadLearnFileCategories({
    required String courseId,
  }) async {
    return LearnFileCategoryList(
      courseId: courseId,
      categories: const <LearnFileCategory>[],
      generatedAt: '2026-04-01T00:00:00Z',
      source: 'live',
      status: 'ok',
    );
  }

  @override
  Future<LearnFileDownload> downloadLearnFile({
    required String courseId,
    required String fileId,
    required String outputPath,
  }) {
    throw UnimplementedError();
  }
}

class _FakeFinanceGateway implements FinanceGateway {
  @override
  Future<ReadResult<bank_sdk.GraduateIncomePage>> graduateIncome({
    required String begin,
    required String end,
  }) {
    return Future<ReadResult<bank_sdk.GraduateIncomePage>>.error(
      StateError('not loaded in test'),
    );
  }

  @override
  Future<ReadResult<bank_sdk.BankPaymentLedger>> bankPaymentLedger({
    required bank_sdk.BankLedger ledger,
  }) {
    return Future<ReadResult<bank_sdk.BankPaymentLedger>>.error(
      StateError('not loaded in test'),
    );
  }

  @override
  Future<ReadResult<invoice_sdk.InvoicePage>> invoiceList({
    required int page,
  }) {
    return Future<ReadResult<invoice_sdk.InvoicePage>>.error(
      StateError('not loaded in test'),
    );
  }

  @override
  Future<ReadResult<invoice_sdk.InvoiceDocument>> invoiceDocument({
    required String referenceId,
  }) {
    return Future<ReadResult<invoice_sdk.InvoiceDocument>>.error(
      StateError('not loaded in test'),
    );
  }
}

void _configureWebViewCapture(void Function(String url) onCapture) {
  AppWebViewBridge.instance.registerSessionLoader(
    (targetUrl) async => CampusWebViewSession(
      targetUrl: targetUrl,
      authenticated: true,
    ),
  );
  AppWebViewBridge.instance.configureTestingOverrides(
    webViewBuilder: (context, webViewCtx) {
      onCapture(webViewCtx.currentUrl);
      return Center(child: Text('WEBVIEW:${webViewCtx.currentUrl}'));
    },
  );
}

void main() {
  tearDown(() {
    AppWebViewBridge.instance.reset();
  });

  group('Registry & portal additions', () {
    test('learnCourseFilesUrl builds exact encoded Learn files URL', () {
      expect(
        CampusWebViewRegistry.learnCourseFilesUrl('2026-CS 101'),
        'https://learn.tsinghua.edu.cn/f/wlxt/kj/wlkc_kjxxb/student/beforePageList?wlkcid=2026-CS+101&sfgk=0',
      );
      expect(
        CampusWebViewRegistry.learnCourseFilesUrl('2026-CS101'),
        'https://learn.tsinghua.edu.cn/f/wlxt/kj/wlkc_kjxxb/student/beforePageList?wlkcid=2026-CS101&sfgk=0',
      );
    });

    test('new high-frequency portals are registered in both registries', () {
      const expectedIds = <String>[
        'rain_classroom',
        'campus_webvpn',
        'counseling_center',
        'work_study',
        'international_exchange',
        'campus_lost_and_found',
      ];
      for (final id in expectedIds) {
        final destination = CampusWebViewRegistry.findById(id);
        expect(destination, isNotNull, reason: 'missing destination $id');
        final spec = infoPortalServiceById[id];
        expect(spec, isNotNull, reason: 'missing portal spec $id');
        expect(spec!.url, destination!.url);
      }

      // Existing native peer contracts remain untouched.
      expect(allPeerServices, hasLength(24));
      expect(allDashboardServiceLabels, hasLength(33));
    });
  });

  group('Registrar contextual shortcuts', () {
    testWidgets('RegistrarGradeReportView opens transcript & certificate shortcuts', (
      tester,
    ) async {
      String? capturedUrl;
      _configureWebViewCapture((url) => capturedUrl = url);

      const report = RegistrarGradeReport(
        stage: 'undergraduate',
        courses: <RegistrarGrade>[],
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: ThudoTheme.light(),
          home: const Scaffold(
            body: RegistrarGradeReportView(report: report),
          ),
        ),
      );

      expect(find.text('中文成绩单'), findsOneWidget);
      expect(find.text('英文成绩单'), findsOneWidget);
      expect(find.text('在读证明'), findsOneWidget);

      await tester.tap(
        find.byKey(const ValueKey<String>('registrar-shortcut-chinese-transcript')),
      );
      await tester.pumpAndSettle();

      expect(find.byType(AuthenticatedWebViewPage), findsOneWidget);
      expect(capturedUrl, CampusWebViewRegistry.chineseTranscriptUrl);
    });

    testWidgets('RegistrarExamReportView opens deferment & CET shortcuts', (
      tester,
    ) async {
      String? capturedUrl;
      _configureWebViewCapture((url) => capturedUrl = url);

      const report = RegistrarExamReport(
        stage: 'undergraduate',
        examCount: 0,
        exams: <RegistrarExam>[],
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: ThudoTheme.light(),
          home: const Scaffold(
            body: RegistrarExamReportView(report: report),
          ),
        ),
      );

      expect(find.text('缓考申请'), findsOneWidget);
      expect(find.text('四六级准考证'), findsOneWidget);

      await tester.tap(
        find.byKey(const ValueKey<String>('registrar-shortcut-exam-deferment')),
      );
      await tester.pumpAndSettle();

      expect(find.byType(AuthenticatedWebViewPage), findsOneWidget);
      expect(capturedUrl, CampusWebViewRegistry.examDefermentUrl);
    });
  });

  group('FinancePage contextual shortcuts', () {
    testWidgets('renders all 4 finance shortcuts and opens AuthenticatedWebViewPage', (
      tester,
    ) async {
      String? capturedUrl;
      _configureWebViewCapture((url) => capturedUrl = url);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            thuKitFinanceGatewayProvider.overrideWith(
              (ref) async => _FakeFinanceGateway(),
            ),
          ],
          child: MaterialApp(
            theme: ThudoTheme.light(),
            home: const FinancePage(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('财务直达'), findsOneWidget);
      await tester.tap(find.text('财务直达'));
      await tester.pumpAndSettle();

      expect(find.text('网上交费'), findsOneWidget);
      expect(find.text('自助报账'), findsOneWidget);
      expect(find.text('差旅平台'), findsOneWidget);
      expect(find.text('银行账号'), findsOneWidget);

      await tester.tap(
        find.byKey(const ValueKey<String>('finance-shortcut-online-payment')),
      );
      await tester.pumpAndSettle();

      expect(find.byType(AuthenticatedWebViewPage), findsOneWidget);
      expect(capturedUrl, CampusWebViewRegistry.onlinePaymentUrl);
    });
  });

  group('AccountManagementPanel contextual shortcuts', () {
    testWidgets('renders 账号安全与信息维护 card and opens password WebView', (
      tester,
    ) async {
      String? capturedUrl;
      _configureWebViewCapture((url) => capturedUrl = url);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            campusAccountSessionsProvider.overrideWith(
              (ref) async => const CampusAccountSessions(
                identity: CampusRuntimeStatus(
                  state: 'authenticated',
                  username: '2026000001',
                  secondFactorMethods: <String>[],
                  maskedPhone: null,
                  overviewAvailable: true,
                  automaticRecoveryEnabled: false,
                  error: null,
                ),
                selfService: CampusAccountSession(
                  state: 'signed_out',
                  username: null,
                  requiresIdentity: false,
                ),
              ),
            ),
          ],
          child: MaterialApp(
            theme: ThudoTheme.light(),
            home: Scaffold(
              body: SingleChildScrollView(
                child: AccountManagementPanel(
                  onIdentityLogin: () {},
                  onSelfServiceLogin: () async {},
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('账号安全与信息维护'), findsOneWidget);
      expect(find.text('修改统一身份密码'), findsOneWidget);
      expect(find.text('个人信息维护'), findsOneWidget);
      expect(find.text('校园卡门禁授权'), findsOneWidget);

      final button = find.byKey(
        const ValueKey<String>('account-shortcut-password-change'),
      );
      await tester.ensureVisible(button);
      await tester.tap(button);
      await tester.pumpAndSettle();

      expect(find.byType(AuthenticatedWebViewPage), findsOneWidget);
      expect(capturedUrl, CampusWebViewRegistry.accountPasswordChangeUrl);
    });
  });

  group('LearnCourseFilesDialog contextual shortcut', () {
    testWidgets('学堂文件页 header button opens AuthenticatedWebViewPage with courseId URL', (
      tester,
    ) async {
      String? capturedUrl;
      _configureWebViewCapture((url) => capturedUrl = url);

      const course = LearnCourse(
        courseId: '2026-CS101',
        title: '高等微积分',
        instructor: null,
        semester: null,
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: ThudoTheme.light(),
          home: FTheme(
            data: FTheme.neutral.light.desktop,
            platform: FPlatformVariant.macOS,
            child: Scaffold(
              body: LearnCourseFilesDialog(
                course: course,
                gateway: _FakeLearnFilesGateway(),
                onSessionExpired: () {},
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('学堂文件页'), findsOneWidget);

      await tester.tap(
        find.byKey(const ValueKey<String>('learn-files-open-webview')),
      );
      await tester.pumpAndSettle();

      expect(find.byType(AuthenticatedWebViewPage), findsOneWidget);
      expect(find.text('高等微积分 · 课程文件'), findsOneWidget);
      expect(
        capturedUrl,
        CampusWebViewRegistry.learnCourseFilesUrl('2026-CS101'),
      );
    });
  });
}
