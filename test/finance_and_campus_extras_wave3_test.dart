import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:thudo/core/core.dart';
import 'package:thudo/features/finance/finance_page.dart';
import 'package:thudo/features/public_campus/campus_webview_hub_page.dart';
import 'package:thudo/features/services/extra_campus_services_page.dart';
import 'package:thudo/state/thukit_finance_controller.dart';
import 'package:thukit/bank.dart' as bank_sdk;
import 'package:thukit/invoice.dart' as invoice_sdk;
import 'package:thukit/read.dart'
    show CacheFreshness, ReadCoverage, ReadMetadata, ReadResult, ReadSource;
import 'package:thukit/webview.dart';

class _StubBaseFinanceGateway implements FinanceGateway {
  static ReadMetadata _meta() => ReadMetadata(
    source: ReadSource.live,
    freshness: CacheFreshness.fresh,
    observedAt: DateTime.utc(2026, 12, 14),
    coverage: ReadCoverage.complete,
  );

  @override
  Future<ReadResult<bank_sdk.BankPaymentLedger>> bankPaymentLedger({
    required bank_sdk.BankLedger ledger,
  }) async => ReadResult(
    data: bank_sdk.BankPaymentLedger(months: const [], receiptCount: BigInt.zero),
    metadata: _meta(),
  );

  @override
  Future<ReadResult<bank_sdk.GraduateIncomePage>> graduateIncome({
    required String begin,
    required String end,
  }) async => ReadResult(
    data: bank_sdk.GraduateIncomePage(records: const [], total: BigInt.zero),
    metadata: _meta(),
  );

  @override
  Future<ReadResult<invoice_sdk.InvoiceDocument>> invoiceDocument({
    required String referenceId,
  }) {
    throw UnimplementedError();
  }

  @override
  Future<ReadResult<invoice_sdk.InvoicePage>> invoiceList({
    required int page,
  }) async => ReadResult(
    data: invoice_sdk.InvoicePage(total: BigInt.zero, records: const []),
    metadata: _meta(),
  );
}

class _FakeBankExtendedGateway implements ThuKitBankExtendedGateway {
  int tuitionCalls = 0;
  int bankAccountCalls = 0;
  int dormFeeCalls = 0;
  int stipendCalls = 0;
  int gradSummaryCalls = 0;
  int medicalCalls = 0;
  int comprehensiveCalls = 0;

  @override
  Future<Map<String, dynamic>> tuitionPaymentInfo() async {
    tuitionCalls++;
    return {
      'title': '交费信息查询',
      'summary_fields': [
        {'key': '当前学年', 'value': '2026-2027'},
      ],
      'records': [
        {
          'academic_year': '2026-2027',
          'item_name': '2026学年学费',
          'payable_cents': 500000,
          'paid_cents': 500000,
          'unpaid_cents': 0,
          'status': '已缴清',
          'payment_date': '2026-09-01',
        },
      ],
    };
  }

  @override
  Future<Map<String, dynamic>> bankAccountInfo() async {
    bankAccountCalls++;
    return {
      'title': '绑定银行账号查询',
      'accounts': [
        {
          'account_type': '奖助学金代发卡',
          'bank_name': '中国工商银行',
          'masked_account_number': '6222020200012345678',
          'account_holder': '清华同学',
          'status': '正常',
        },
      ],
    };
  }

  @override
  Future<Map<String, dynamic>> dormFeeInfo() async {
    dormFeeCalls++;
    return {
      'title': '住宿费账单查询',
      'records': [
        {
          'academic_year': '2026-2027',
          'building_or_room': '紫荆公寓14号楼 402A',
          'item_name': '研究生宿舍住宿费',
          'payable_cents': 120000,
          'paid_cents': 120000,
          'unpaid_cents': 0,
          'status': '已缴费',
          'payment_date': '2026-09-02',
        },
      ],
    };
  }

  @override
  Future<Map<String, dynamic>> stipendAidQuery() async {
    stipendCalls++;
    return {
      'title': '助学金查询',
      'records': [
        {
          'academic_year': '2026-2027',
          'semester': '秋季学期',
          'project_name': '研究生国家助学金',
          'category': '国家助学金',
          'amount_cents': 150000,
          'issue_date': '2026-11-15',
          'status': '已发放',
        },
      ],
    };
  }

  @override
  Future<Map<String, dynamic>> graduateIncomeSummary() async {
    gradSummaryCalls++;
    return {
      'title': '研究生收入明细汇总',
      'student_name': '清华同学',
      'student_id': '2026310001',
      'department': '计算机系',
      'total_before_tax_cents': 480000,
      'total_tax_cents': 10000,
      'total_after_tax_cents': 470000,
      'items': [
        {
          'year_month': '2026-11',
          'category': '助研津贴',
          'department': '计算机系',
          'before_tax_cents': 480000,
          'tax_cents': 10000,
          'after_tax_cents': 470000,
        },
      ],
    };
  }

  @override
  Future<Map<String, dynamic>> medicalInsuranceInfo() async {
    medicalCalls++;
    return {
      'title': '学生医疗保险信息',
      'records': [
        {
          'insurance_year': '2026年度',
          'plan_name': '北京市城乡居民基本医疗保险',
          'status': '已参保',
          'fee_cents': 40000,
          'effective_period': '2026-01-01 至 2026-12-31',
          'hospital_or_clinic': '清华大学医院',
        },
      ],
    };
  }

  @override
  Future<Map<String, dynamic>> financeComprehensiveSummary() async {
    comprehensiveCalls++;
    return {
      'title': '财务信息综合查询',
      'authenticated': true,
      'user_name': '清华同学',
      'user_id': '2026310001',
      'department': '计算机系',
      'message': '当前财务账户状态正常',
      'summary_fields': [
        {'key': '可报销项目数', 'value': '3 项'},
      ],
      'links': [
        {
          'label': '财务综合查询首页',
          'href': 'https://cwcx.tsinghua.edu.cn/',
        },
      ],
    };
  }
}

Widget _wrapApp(Widget child) {
  return ProviderScope(
    child: MaterialApp(
      theme: ThudoTheme.light(),
      builder: (context, appChild) => FTheme(
        data: FTheme.neutral.light.touch,
        child: appChild ?? const SizedBox.shrink(),
      ),
      home: child,
    ),
  );
}

List<CampusWebViewEntry> _all26CanonicalEntries() => const [
  CampusWebViewEntry(
    key: CampusWebViewRegistry.flowElectricityRecharge,
    displayName: '宿舍电费充值',
    displayNameKey: 'webview.electricity.recharge',
    category: 'campus',
    url: 'https://usereg.tsinghua.edu.cn/electricity',
  ),
  CampusWebViewEntry(
    key: CampusWebViewRegistry.flowCampusCardQrTopUp,
    displayName: '校园卡扫码充值',
    displayNameKey: 'webview.campus_card.qr_topup',
    category: 'campus_card',
    url: 'https://card.tsinghua.edu.cn/qr',
  ),
  CampusWebViewEntry(
    key: CampusWebViewRegistry.flowSportsOnlinePayment,
    displayName: '体育场馆在线支付',
    displayNameKey: 'webview.sports.online_payment',
    category: 'campus',
    url: 'https://50.tsinghua.edu.cn/',
  ),
  CampusWebViewEntry(
    key: CampusWebViewRegistry.flowHospitalRegistration,
    displayName: '校医院挂号',
    displayNameKey: 'webview.hospital.registration',
    category: 'campus',
    url: 'https://hospital.tsinghua.edu.cn/',
  ),
  CampusWebViewEntry(
    key: CampusWebViewRegistry.flowHospitalReimbursement,
    displayName: '校医院公费医疗报销',
    displayNameKey: 'webview.hospital.reimbursement',
    category: 'campus',
    url: 'https://hospital.tsinghua.edu.cn/',
  ),
  CampusWebViewEntry(
    key: CampusWebViewRegistry.flowLogisticsRepair,
    displayName: '后勤93001报修',
    displayNameKey: 'webview.logistics_93001.repair',
    category: 'campus',
    url: 'https://93001.tsinghua.edu.cn/',
  ),
  CampusWebViewEntry(
    key: CampusWebViewRegistry.flowLogisticsDining,
    displayName: '后勤93001餐饮服务',
    displayNameKey: 'webview.logistics_93001.dining',
    category: 'campus',
    url: 'https://93001.tsinghua.edu.cn/',
  ),
  CampusWebViewEntry(
    key: CampusWebViewRegistry.flowLogisticsHotelBooking,
    displayName: '后勤93001接待住宿预订',
    displayNameKey: 'webview.logistics_93001.hotel_booking',
    category: 'campus',
    url: 'https://93001.tsinghua.edu.cn/',
  ),
  CampusWebViewEntry(
    key: CampusWebViewRegistry.flowTuitionAndDormPayment,
    displayName: '学费与住宿费缴纳',
    displayNameKey: 'webview.finance.tuition_and_dorm_payment',
    category: 'campus',
    url: 'https://xfzsf.tsinghua.edu.cn/',
  ),
  CampusWebViewEntry(
    key: CampusWebViewRegistry.flowAccountPasswordChange,
    displayName: '统一身份认证密码修改',
    displayNameKey: 'webview.identity.password_change',
    category: 'identity',
    url: 'https://id.tsinghua.edu.cn/',
  ),
  CampusWebViewEntry(
    key: CampusWebViewRegistry.flowElectronicFeeHall,
    displayName: '电子收费大厅',
    displayNameKey: 'webview.finance.electronic_fee_hall',
    category: 'campus',
    url: 'https://sfdt.tsinghua.edu.cn/roam.jsp',
  ),
  CampusWebViewEntry(
    key: CampusWebViewRegistry.flowTuitionInvoicePortal,
    displayName: '学费与住宿费电子发票',
    displayNameKey: 'webview.finance.tuition_invoice_portal',
    category: 'campus',
    url: 'https://xfzsf.tsinghua.edu.cn/',
  ),
  CampusWebViewEntry(
    key: CampusWebViewRegistry.flowVisitorTemporaryReport,
    displayName: '临时来访报备',
    displayNameKey: 'webview.campus.visitor_temporary_report',
    category: 'campus',
    url: 'https://visit.tsinghua.edu.cn/visitor/pc/sso',
  ),
  CampusWebViewEntry(
    key: CampusWebViewRegistry.flowVisitorRelativesReport,
    displayName: '亲友来访人员报备',
    displayNameKey: 'webview.campus.visitor_relatives_report',
    category: 'campus',
    url: 'https://thos.tsinghua.edu.cn/fp/visitService?service_id=27277790547968',
  ),
  CampusWebViewEntry(
    key: CampusWebViewRegistry.flowHukouService,
    displayName: '集体户口服务',
    displayNameKey: 'webview.campus.hukou_service',
    category: 'campus',
    url: 'https://hkglfw.tsinghua.edu.cn/web/login',
  ),
  CampusWebViewEntry(
    key: CampusWebViewRegistry.flowCampusComplaintPortal,
    displayName: '校园接诉即办',
    displayNameKey: 'webview.campus.complaint_portal',
    category: 'campus',
    url: 'https://thos.tsinghua.edu.cn/fp/view?m=fp#act=fp/jsjb',
  ),
  CampusWebViewEntry(
    key: CampusWebViewRegistry.flowLearningConsultBooking,
    displayName: '学习发展中心咨询预约',
    displayNameKey: 'webview.learning.consult_booking',
    category: 'learning',
    url: 'https://consult.learning.tsinghua.edu.cn/appointment',
  ),
  CampusWebViewEntry(
    key: CampusWebViewRegistry.flowLearningWorkshopBooking,
    displayName: '学习发展中心工作坊预约',
    displayNameKey: 'webview.learning.workshop_booking',
    category: 'learning',
    url: 'https://workshop.learning.tsinghua.edu.cn/web/index.php/introduction/index',
  ),
  CampusWebViewEntry(
    key: CampusWebViewRegistry.flowTeachingBuildingStudyRoom,
    displayName: '教学楼研讨间预约',
    displayNameKey: 'webview.learning.teaching_building_study_room',
    category: 'learning',
    url: 'https://jxlytj.tsinghua.edu.cn/',
  ),
  CampusWebViewEntry(
    key: CampusWebViewRegistry.flowHealthCheckupReport,
    displayName: '校医院健康体检查询',
    displayNameKey: 'webview.hospital.health_checkup_report',
    category: 'campus',
    url: 'http://166.111.5.254:8080/pdfReport/login',
  ),
  CampusWebViewEntry(
    key: CampusWebViewRegistry.flowCampusRegulationsSearch,
    displayName: '清华大学规章制度检索',
    displayNameKey: 'webview.information.campus_regulations_search',
    category: 'information',
    url: 'https://gzzdjs.tsinghua.edu.cn/index.html',
  ),
  CampusWebViewEntry(
    key: CampusWebViewRegistry.flowPersonalDataArchive,
    displayName: '师生个人数据档案系统',
    displayNameKey: 'webview.information.personal_data_archive',
    category: 'information',
    url: 'https://idata.tsinghua.edu.cn/',
  ),
  CampusWebViewEntry(
    key: CampusWebViewRegistry.flowItsUserService,
    displayName: '信息化用户服务与软件资源',
    displayNameKey: 'webview.network.its_user_service',
    category: 'network',
    url: 'https://its.tsinghua.edu.cn/',
  ),
  CampusWebViewEntry(
    key: CampusWebViewRegistry.flowArchiveDestinationQuery,
    displayName: '人事档案去向查询',
    displayNameKey: 'webview.campus.archive_destination_query',
    category: 'campus',
    url: 'http://dagdzkf.tsinghua.edu.cn/',
  ),
  CampusWebViewEntry(
    key: CampusWebViewRegistry.flowCareerProcedures,
    displayName: '个人就业手续办理',
    displayNameKey: 'webview.campus.career_procedures',
    category: 'campus',
    url: 'https://career.cic.tsinghua.edu.cn/xsglxt/f/jyxt/dwtz/studentIndex',
  ),
  CampusWebViewEntry(
    key: CampusWebViewRegistry.flowDegreeApplication,
    displayName: '研究生学位申报',
    displayNameKey: 'webview.academic.degree_application',
    category: 'academic',
    url: 'https://zhjw.cic.tsinghua.edu.cn/cicmain.do?m=zyss_index',
  ),
];

void main() {
  tearDown(() {
    CampusWebViewRegistry.debugCanonicalUrlLoader = null;
    CampusWebViewRegistry.debugCanonicalEntriesLoader = null;
    CampusWebViewRegistry.resetCanonicalUrlCache();
  });

  group('Wave-3 BankClient Riverpod providers', () {
    test('all 7 providers load from ThuKitBankExtendedGateway and support refresh', () async {
      final fake = _FakeBankExtendedGateway();
      final container = ProviderContainer(
        overrides: [
          thuKitBankExtendedGatewayProvider.overrideWith((ref) async => fake),
        ],
      );
      addTearDown(container.dispose);

      final tuition = await container.read(tuitionPaymentInfoProvider.future);
      final bank = await container.read(bankAccountInfoProvider.future);
      final dorm = await container.read(dormFeeInfoProvider.future);
      final stipend = await container.read(stipendAidQueryProvider.future);
      final summary = await container.read(graduateIncomeSummaryProvider.future);
      final medical = await container.read(medicalInsuranceInfoProvider.future);
      final comprehensive = await container.read(
        financeComprehensiveSummaryProvider.future,
      );

      expect(tuition['title'], '交费信息查询');
      expect((bank['accounts'] as List).length, 1);
      expect((dorm['records'] as List).length, 1);
      expect((stipend['records'] as List).length, 1);
      expect(summary['total_after_tax_cents'], 470000);
      expect((medical['records'] as List).length, 1);
      expect(comprehensive['authenticated'], isTrue);

      await container.read(tuitionPaymentInfoProvider.notifier).refresh();
      expect(fake.tuitionCalls, 2);
    });

    test('maskSensitiveBankAccount masks raw card numbers and preserves masked ones', () {
      expect(
        maskSensitiveBankAccount('6222020200012345678'),
        '6222***********5678',
      );
      expect(maskSensitiveBankAccount('6222****5678'), '6222****5678');
      expect(maskSensitiveBankAccount(''), '');
    });
  });

  group('FinancePage extended read-only tab', () {
    testWidgets('renders all 7 read-only cards and routes payment buttons to CampusWebViewCatalog', (
      tester,
    ) async {
      final fakeExtended = _FakeBankExtendedGateway();
      final openedFlows = <(String, String)>[];

      CampusWebViewRegistry.debugCanonicalUrlLoader = (flowKey) async {
        return switch (flowKey) {
          CampusWebViewRegistry.flowTuitionAndDormPayment =>
            'https://xfzsf.tsinghua.edu.cn/',
          CampusWebViewRegistry.flowElectronicFeeHall =>
            'https://sfdt.tsinghua.edu.cn/roam.jsp',
          _ => null,
        };
      };

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            thuKitFinanceGatewayProvider.overrideWith(
              (ref) async => _StubBaseFinanceGateway(),
            ),
            thuKitBankExtendedGatewayProvider.overrideWith(
              (ref) async => fakeExtended,
            ),
          ],
          child: MaterialApp(
            theme: ThudoTheme.light(),
            builder: (context, appChild) => FTheme(
              data: FTheme.neutral.light.touch,
              child: appChild ?? const SizedBox.shrink(),
            ),
            home: FinancePage(
              initialTabIndex: 3,
              onOpenPaymentWebView:
                  (context, {required title, required url, subtitle}) async {
                    openedFlows.add((title, url));
                  },
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('综合财务'), findsOneWidget);
      expect(find.text('交费信息查询'), findsOneWidget);
      expect(find.text('2026学年学费'), findsOneWidget);
      expect(find.text('绑定银行账号（脱敏展示）'), findsOneWidget);
      expect(find.textContaining('6222***********5678'), findsOneWidget);
      expect(find.textContaining('6222020200012345678'), findsNothing);

      // Tap tuition/dorm payment WebView button.
      await tester.tap(
        find.byKey(const ValueKey<String>('finance-extended-pay-tuition-dorm')),
      );
      await tester.pumpAndSettle();
      expect(openedFlows, contains(('学费与住宿费缴纳', 'https://xfzsf.tsinghua.edu.cn/')));

      // Tap electronic fee hall WebView button.
      await tester.tap(
        find.byKey(const ValueKey<String>('finance-extended-pay-fee-hall')),
      );
      await tester.pumpAndSettle();
      expect(
        openedFlows,
        contains(('电子收费大厅', 'https://sfdt.tsinghua.edu.cn/roam.jsp')),
      );

      // Scroll through remaining cards to verify all 7 sections render cleanly.
      final scrollable = find.byType(Scrollable).last;
      for (final expectedText in const [
        '住宿费账单',
        '紫荆公寓14号楼 402A',
        '助学金查询',
        '研究生国家助学金',
        '研究生收入明细汇总',
        '学生医疗保险',
        '北京市城乡居民基本医疗保险',
        '财务信息综合查询',
        '当前财务账户状态正常',
      ]) {
        await tester.scrollUntilVisible(
          find.textContaining(expectedText),
          250,
          scrollable: scrollable,
        );
        expect(find.textContaining(expectedText), findsWidgets);
      }
    });
  });

  group('CareerJobPostTabsSection & CampusExtrasOverviewSection', () {
    testWidgets('loads career job tabs and opens detail dialog on tap', (
      tester,
    ) async {
      String? requestedZpxxid;
      await tester.pumpWidget(
        _wrapApp(
          Scaffold(
            body: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: CareerJobPostTabsSection(
                jobPostTabsLoader: () async => const [
                  {
                    'zpxxid': 'zp-101',
                    'title': 'AI 基础设施研发工程师',
                    'date': '2026-12-14',
                    'category': '全职',
                    'detail_url': 'https://career.cic.tsinghua.edu.cn/job/101',
                  },
                  {
                    'zpxxid': 'zp-202',
                    'title': '量子计算暑期实习生',
                    'date': '2026-12-13',
                    'category': '实习',
                    'detail_url': 'https://career.cic.tsinghua.edu.cn/job/202',
                  },
                ],
                jobPostDetailLoader: (zpxxid) async {
                  requestedZpxxid = zpxxid;
                  return {
                    'zpxxid': zpxxid,
                    'title': 'AI 基础设施研发工程师',
                    'company': '清华智算研究院',
                    'location': '北京市海淀区',
                    'degree': '硕士及以上',
                    'content_text': '负责大规模分布式训练框架研发与性能优化。',
                    'detail_url': 'https://career.cic.tsinghua.edu.cn/job/101',
                  };
                },
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('AI 基础设施研发工程师'), findsOneWidget);
      expect(find.text('量子计算暑期实习生'), findsOneWidget);

      await tester.tap(find.byKey(const Key('career_job_post_zp-101')));
      await tester.pumpAndSettle();

      expect(requestedZpxxid, 'zp-101');
      expect(find.textContaining('清华智算研究院'), findsWidgets);
      expect(find.textContaining('北京市海淀区'), findsWidgets);
      expect(find.textContaining('负责大规模分布式训练框架研发与性能优化。'), findsOneWidget);
    });

    testWidgets('renders all 4 CampusExtrasClient cards and handles tap URLs', (
      tester,
    ) async {
      String? openedUrl;
      await tester.pumpWidget(
        _wrapApp(
          Scaffold(
            body: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: CampusExtrasOverviewSection(
                offCampusEresourcesLoader: () async => const {
                  'page_title': '校外电子资源导航',
                  'source_url': 'http://tlink.lib.tsinghua.edu.cn/dbs-navigation',
                  'categories': ['外文期刊', '专利标准'],
                  'items': [
                    {
                      'name': 'IEEE Xplore',
                      'category': '外文期刊',
                      'access_type': 'CARSI',
                      'url': 'https://ieeexplore.ieee.org/',
                      'description': '电气电子与计算机文献数据库',
                    },
                  ],
                },
                regulationsIndexLoader: () async => const {
                  'page_title': '清华大学规章制度检索',
                  'source_url': 'https://gzzdjs.tsinghua.edu.cn/index.html',
                  'requires_sso': true,
                  'categories': [
                    {'name': '教学科研', 'count': 86},
                  ],
                  'notices': [
                    {
                      'title': '清华大学研究生学籍管理规定（2026修订）',
                      'publish_date': '2026-09-01',
                      'category': '教学科研',
                    },
                  ],
                },
                teachingBuildingRoomsLoader: () async => const {
                  'page_title': '教学楼研讨间',
                  'source_url': 'https://jxlytj.tsinghua.edu.cn/',
                  'notices': ['请提前 24 小时预约研讨间'],
                  'buildings': [
                    {
                      'building_name': '第六教学楼',
                      'room_count': 24,
                      'available_count': 8,
                      'open_hours': '08:00-22:00',
                      'booking_url': 'https://jxlytj.tsinghua.edu.cn/b/6',
                    },
                  ],
                },
                archiveDestinationLoader: () async => const {
                  'page_title': '档案去向查询',
                  'heading': '清华大学毕业生人事档案转递去向查询',
                  'subtitle': '支持按学号与姓名核验档案邮寄单号',
                  'source_url': 'http://dagdzkf.tsinghua.edu.cn/',
                  'query_fields': [
                    {'name': '学号', 'required': true, 'input_type': 'text'},
                    {'name': '姓名', 'required': true, 'input_type': 'text'},
                  ],
                  'notices': ['仅支持近五年毕业校友查询'],
                },
                onOpenUrl:
                    (context, {required title, required url, subtitle}) async {
                      openedUrl = url;
                    },
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('校外电子资源导航'), findsOneWidget);
      expect(find.text('IEEE Xplore'), findsOneWidget);
      expect(find.text('清华大学规章制度检索'), findsOneWidget);
      expect(find.text('清华大学研究生学籍管理规定（2026修订）'), findsOneWidget);
      expect(find.text('教学楼研讨间概览'), findsOneWidget);
      expect(find.text('第六教学楼'), findsOneWidget);
      expect(find.text('人事档案去向查询'), findsOneWidget);
      expect(find.text('清华大学毕业生人事档案转递去向查询'), findsOneWidget);

      await tester.tap(find.text('IEEE Xplore'));
      await tester.pumpAndSettle();
      expect(openedUrl, 'https://ieeexplore.ieee.org/');
    });
  });

  group('CampusWebViewRegistry & CampusWebViewHubPage (26 canonical flows)', () {
    test('defines all 26 unique canonical flow key constants', () {
      expect(
        CampusWebViewRegistry.allCanonicalFlowKeys.length,
        greaterThanOrEqualTo(26),
      );
      expect(
        CampusWebViewRegistry.allCanonicalFlowKeys.toSet().length,
        CampusWebViewRegistry.allCanonicalFlowKeys.length,
      );
      for (final expected in const [
        'electronic_fee_hall',
        'tuition_invoice_portal',
        'visitor_temporary_report',
        'visitor_relatives_report',
        'hukou_service',
        'campus_complaint_portal',
        'learning_consult_booking',
        'learning_workshop_booking',
        'teaching_building_study_room',
        'health_checkup_report',
        'campus_regulations_search',
        'personal_data_archive',
        'its_user_service',
        'archive_destination_query',
        'career_procedures',
        'degree_application',
      ]) {
        expect(CampusWebViewRegistry.allCanonicalFlowKeys, contains(expected));
      }
    });

    testWidgets('displays all 26 entries grouped by category and filters by search query', (
      tester,
    ) async {
      final entries = _all26CanonicalEntries();
      expect(entries.length, 26);

      await tester.pumpWidget(
        _wrapApp(
          CampusWebViewHubPage(
            webviewEntriesLoader: () async => entries,
            logisticsNoticesLoader: () async => const [],
            logisticsPortalUrlsLoader: () async => const [],
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('共 26 项官方入口'), findsOneWidget);
      expect(find.text('电子收费大厅'), findsOneWidget);

      // Search for a specific wave-3 entry.
      await tester.enterText(
        find.byKey(const Key('webview_hub_search_field')),
        '研究生学位申报',
      );
      await tester.pumpAndSettle();

      expect(find.text('匹配 1 / 26 项官方入口'), findsOneWidget);
      expect(find.byKey(const Key('webview_entry_degree_application')), findsOneWidget);
      expect(find.text('宿舍电费充值'), findsNothing);

      // Clear search restores all 26 entries.
      await tester.tap(find.byKey(const Key('webview_hub_search_clear')));
      await tester.pumpAndSettle();
      expect(find.text('共 26 项官方入口'), findsOneWidget);
    });
  });
}
