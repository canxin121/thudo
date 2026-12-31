import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:thudo/core/core.dart';
import 'package:thudo/features/overview/overview_data.dart';
import 'package:thudo/features/overview/widgets/campus_todos.dart';
import 'package:thudo/features/overview/widgets/overview_cards.dart';
import 'package:thudo/data/experience_preferences.dart';
import 'package:thudo/features/overview/widgets/service_glance_preview.dart';
import 'package:thudo/features/services/service_models.dart';
import 'package:thudo/features/services/peer_service_registry.dart';
import 'package:thudo/state/overview_controller.dart';
import 'package:thudo/state/thos_controller.dart';
import 'package:thudo/state/thukit_finance_controller.dart';
import 'package:thudo/state/thukit_info_portal_controller.dart';
import 'package:thudo/state/thukit_mail_controller.dart';
import 'package:thudo/state/thukit_registrar_controller.dart';
import 'package:thukit/bank.dart' as bank_sdk;
import 'package:thukit/info_portal.dart' as info_sdk;
import 'package:thukit/invoice.dart' as invoice_sdk;
import 'package:thukit/read.dart'
    show CacheFreshness, ReadCoverage, ReadMetadata, ReadResult, ReadSource;
import 'package:thukit/registrar_calendar.dart' as registrar_sdk;

final _liveMeta = ReadMetadata(
  source: ReadSource.live,
  freshness: CacheFreshness.notApplicable,
  observedAt: DateTime.utc(2026, 4, 10, 8),
  coverage: ReadCoverage.complete,
);

Widget _host(Widget child, {List<dynamic> overrides = const []}) {
  return ProviderScope(
    overrides: overrides.cast(),
    child: MaterialApp(
      theme: ThudoTheme.light(),
      home: FTheme(
        data: FTheme.neutral.light.desktop,
        platform: FPlatformVariant.macOS,
        child: Scaffold(body: SingleChildScrollView(child: child)),
      ),
    ),
  );
}

class _FakeFinanceGateway implements FinanceGateway {
  _FakeFinanceGateway({
    this.incomePage,
    this.mainLedger,
    this.foundationLedger,
  });

  final bank_sdk.GraduateIncomePage? incomePage;
  final bank_sdk.BankPaymentLedger? mainLedger;
  final bank_sdk.BankPaymentLedger? foundationLedger;

  @override
  Future<ReadResult<bank_sdk.GraduateIncomePage>> graduateIncome({
    required String begin,
    required String end,
  }) async => ReadResult(
    data:
        incomePage ??
        bank_sdk.GraduateIncomePage(records: const [], total: BigInt.zero),
    metadata: _liveMeta,
  );

  @override
  Future<ReadResult<bank_sdk.BankPaymentLedger>> bankPaymentLedger({
    required bank_sdk.BankLedger ledger,
  }) async {
    final data = ledger == bank_sdk.BankLedger.main
        ? (mainLedger ??
              bank_sdk.BankPaymentLedger(
                months: const [],
                receiptCount: BigInt.zero,
              ))
        : (foundationLedger ??
              bank_sdk.BankPaymentLedger(
                months: const [],
                receiptCount: BigInt.zero,
              ));
    return ReadResult(data: data, metadata: _liveMeta);
  }

  @override
  Future<ReadResult<invoice_sdk.InvoicePage>> invoiceList({
    required int page,
  }) async => ReadResult(
    data: invoice_sdk.InvoicePage(records: const [], total: BigInt.zero),
    metadata: _liveMeta,
  );

  @override
  Future<ReadResult<invoice_sdk.InvoiceDocument>> invoiceDocument({
    required String referenceId,
  }) => throw UnimplementedError();
}

class _FakeMailGateway implements ThuKitMailGateway {
  _FakeMailGateway({required this.folderList, required this.messagePage});

  final List<Map<String, dynamic>> folderList;
  final Map<String, dynamic> messagePage;

  @override
  Future<List<Map<String, dynamic>>> folders() async => folderList;

  @override
  Future<Map<String, dynamic>> messages({
    required int folderId,
    int start = 0,
    int limit = 10,
  }) async => messagePage;
}

class _StaticOverviewController extends OverviewController {
  _StaticOverviewController(this._data);
  final OverviewData _data;
  @override
  Future<OverviewData> build() async => _data;
}

class _StaticThosPendingController extends ThosPendingController {
  @override
  Future<ThosPendingData> build() async => const ThosPendingData(
    items: [],
    reportedTodoCount: 0,
    source: 'live',
    status: 'ready',
    generatedAt: '2026-04-10T08:00:00Z',
    complete: true,
  );
}

class _StaticExamsController extends ThuKitExamsController {
  @override
  Future<ReadResult<registrar_sdk.ExamReport>> build() async => ReadResult(
    data: registrar_sdk.ExamReport(
      stage: registrar_sdk.AcademicStage.graduate,
      exams: const [],
    ),
    metadata: _liveMeta,
  );
}

void main() {
  testWidgets(
    '#8 finance_graduate_income glance shows real count, total amount, and latest record even when page.total is 1',
    (tester) async {
      final gateway = _FakeFinanceGateway(
        incomePage: bank_sdk.GraduateIncomePage(
          total: BigInt.from(1), // Backend page count = 1, actual records = 3
          records: [
            bank_sdk.GraduateIncomeRecord(
              id: '1',
              year: '2026',
              month: '04',
              date: '2026-04-05',
              yearMonth: '2026年4月',
              name: '助研津贴',
              department: '计算机系',
              beforeTaxCents: BigInt.from(200000),
              afterTaxCents: BigInt.from(200000),
              taxCents: BigInt.zero,
            ),
            bank_sdk.GraduateIncomeRecord(
              id: '2',
              year: '2026',
              month: '03',
              date: '2026-03-05',
              yearMonth: '2026年3月',
              name: '国家助学金',
              department: '研工部',
              beforeTaxCents: BigInt.from(150000),
              afterTaxCents: BigInt.from(150000),
              taxCents: BigInt.zero,
            ),
            bank_sdk.GraduateIncomeRecord(
              id: '3',
              year: '2026',
              month: '02',
              date: '2026-02-05',
              yearMonth: '2026年2月',
              name: '助教津贴',
              department: '教务处',
              beforeTaxCents: BigInt.from(100000),
              afterTaxCents: BigInt.from(100000),
              taxCents: BigInt.zero,
            ),
          ],
        ),
      );

      final container = ProviderContainer(
        overrides: [
          thuKitFinanceGatewayProvider.overrideWith((ref) async => gateway),
        ],
      );
      addTearDown(container.dispose);

      await container.read(graduateIncomeProvider.future);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            theme: ThudoTheme.light(),
            home: FTheme(
              data: FTheme.neutral.light.desktop,
              platform: FPlatformVariant.macOS,
              child: const Scaffold(
                body: ServiceGlancePreview(
                  serviceId: 'finance_graduate_income',
                  enabled: true,
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.textContaining('本月'), findsOneWidget);
      expect(find.textContaining('今年 ¥4,500.00'), findsOneWidget);
      expect(find.textContaining('共 3 笔'), findsOneWidget);
    },
  );

  testWidgets(
    '#9 finance_bank_ledger glance combines main + foundation ledgers and uses renamed title',
    (tester) async {
      expect(
        peerServiceById['finance_bank_ledger']?.title,
        '财务与奖助',
      );

      final gateway = _FakeFinanceGateway(
        mainLedger: bank_sdk.BankPaymentLedger(
          months: const [],
          receiptCount: BigInt.zero,
        ),
        foundationLedger: bank_sdk.BankPaymentLedger(
          receiptCount: BigInt.from(2),
          months: [
            bank_sdk.BankReceiptMonth(
              month: '2026-04',
              receipts: [
                bank_sdk.BankReceipt(
                  department: '基金会',
                  project: '卓越奖学金',
                  usage: '奖学金发放',
                  description: '2026春季',
                  bank: '中国银行',
                  time: '2026-04-08',
                  totalCents: BigInt.from(500000),
                  deductionCents: BigInt.zero,
                  actualCents: BigInt.from(500000),
                  depositCents: BigInt.from(500000),
                  cashCents: BigInt.zero,
                ),
                bank_sdk.BankReceipt(
                  department: '基金会',
                  project: '科研补助',
                  usage: '津贴',
                  description: '2026春季',
                  bank: '中国银行',
                  time: '2026-04-01',
                  totalCents: BigInt.from(120000),
                  deductionCents: BigInt.zero,
                  actualCents: BigInt.from(120000),
                  depositCents: BigInt.from(120000),
                  cashCents: BigInt.zero,
                ),
              ],
            ),
          ],
        ),
      );

      final container = ProviderContainer(
        overrides: [
          thuKitFinanceGatewayProvider.overrideWith((ref) async => gateway),
        ],
      );
      addTearDown(container.dispose);

      await container.read(bankCombinedLedgerProvider.future);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            theme: ThudoTheme.light(),
            home: FTheme(
              data: FTheme.neutral.light.desktop,
              platform: FPlatformVariant.macOS,
              child: const Scaffold(
                body: ServiceGlancePreview(
                  serviceId: 'finance_bank_ledger',
                  enabled: true,
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.textContaining('本月'), findsOneWidget);
      expect(find.textContaining('今年 ¥6,200.00'), findsOneWidget);
      expect(find.textContaining('共 2 笔'), findsOneWidget);
    },
  );

  testWidgets(
    '#13 campus_mail glance binds to thuKitMailInboxProvider and displays unread count + latest email',
    (tester) async {
      final mailGateway = _FakeMailGateway(
        folderList: [
          {
            'id': 1,
            'name': '收件箱',
            'message_count': 42,
            'unread_count': 3,
          },
        ],
        messagePage: {
          'messages': [
            {
              'id': 'm1',
              'folder_id': 1,
              'subject': '关于2026年春季学期选课通知',
              'from': '教务处 <jwc@tsinghua.edu.cn>',
              'received_at': '2026-04-10 09:30',
              'unread': true,
            },
          ],
        },
      );

      final container = ProviderContainer(
        overrides: [
          thuKitMailGatewayProvider.overrideWith((ref) async => mailGateway),
        ],
      );
      addTearDown(container.dispose);

      await container.read(thuKitMailInboxProvider.future);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            theme: ThudoTheme.light(),
            home: FTheme(
              data: FTheme.neutral.light.desktop,
              platform: FPlatformVariant.macOS,
              child: const Scaffold(
                body: ServiceGlancePreview(
                  serviceId: 'campus_mail',
                  enabled: true,
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.textContaining('3 封未读'), findsOneWidget);
      expect(find.textContaining('关于2026年春季学期选课通知'), findsOneWidget);
      expect(find.text('已就绪'), findsNothing);
    },
  );

  test('#15 campus_library_rooms standalone card is removed from peer registry', () {
    expect(peerServiceById.containsKey('campus_library_rooms'), isFalse);
    expect(
      buildPeerServiceItems().any((item) => item.id == 'campus_library_rooms'),
      isFalse,
    );
  });

  testWidgets(
    '#1 workbench important countdowns surface directly in CampusTodoCard and filter via 倒计时',
    (tester) async {
      final deadline = info_sdk.InfoWorkbenchDeadline(
        id: 'dl-1',
        title: '春季学期毕业论文提交截止',
        contentText: '距离提交截止还有 5 天',
        datePrefix: '距离截止',
        dateSuffix: '2026-05-01',
        daysRemaining: 5,
        url: '/f/info/test',
        startAtMs: null,
        deadlineMs: DateTime.utc(2026, 5, 1).millisecondsSinceEpoch,
      );

      final summary = info_sdk.InfoWorkbenchSummary(
        calendar: const info_sdk.InfoAcademicCalendarState(
          termCode: '2025-2026-2',
          termName: '2025-2026学年春季学期',
          termNameEn: '2025-2026 Spring',
          weekLabel: '第8周',
          weekdayLabel: '星期五',
          date: '2026-04-10',
          dateLabel: '4月10日',
          termStartDate: '2026-02-23',
        ),
        totalTodoCount: 0,
        todoGroups: const [],
        unreadMessageCount: 0,
        recentUnreadMessages: const [],
        deadlines: [deadline],
        lastLoginTime: '',
      );

      final glance = buildAggregatedTodosGlance(deadlines: [deadline]);
      expect(glance.headline, '1 项待办');
      expect(glance.detail, contains('倒计时 1'));

      await tester.pumpWidget(
        _host(
          CampusTodoCard(title: '待办事项', preview: false, now: DateTime.utc(2026, 4, 26, 4)),
          overrides: [
            overviewProvider.overrideWith(
              () => _StaticOverviewController(
                OverviewData(
                  source: OverviewSource.live,
                  freshness: OverviewFreshness.ready,
                  generatedAt: DateTime.utc(2026, 4, 10),
                  todos: const [],
                ),
              ),
            ),
            thosPendingProvider.overrideWith(_StaticThosPendingController.new),
            thuKitExamsProvider.overrideWith(_StaticExamsController.new),
            infoWorkbenchSummaryProvider.overrideWith((ref) async => summary),
          ],
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('春季学期毕业论文提交截止'), findsOneWidget);
      expect(find.text('剩余 5 天'), findsOneWidget);
      expect(find.text('倒计时'), findsWidgets);
    },
  );

  testWidgets(
    'PinnedServicesSection renders 2-column Bento grid on 390px phone width without overflow',
    (tester) async {
      const services = <ServiceItem>[
        ServiceItem(
          id: 'learn',
          title: '网络学堂',
          category: ServiceCategory.academics,
          icon: ServiceIcon.calendar,
          status: ServiceStatus.available,
          availability: 'available',
          capabilities: ['read_courses'],
        ),
        ServiceItem(
          id: 'electricity',
          title: '宿舍电费',
          category: ServiceCategory.life,
          icon: ServiceIcon.generic,
          status: ServiceStatus.available,
          availability: 'available',
          capabilities: ['read_electricity'],
        ),
        ServiceItem(
          id: 'campus_card',
          title: '校园卡',
          category: ServiceCategory.campus,
          icon: ServiceIcon.campusCard,
          status: ServiceStatus.available,
          availability: 'available',
          capabilities: ['read_campus_card'],
        ),
        ServiceItem(
          id: 'info_news',
          title: '信息门户通知',
          category: ServiceCategory.campus,
          icon: ServiceIcon.news,
          status: ServiceStatus.available,
          availability: 'available',
          capabilities: ['read_info_news'],
        ),
      ];

      await tester.pumpWidget(
        _host(
          SingleChildScrollView(
            child: SizedBox(
              width: 358,
              child: CampusServicesSection(
                catalogServices: services,
                pinnedServiceIds: const [
                  'learn',
                  'electricity',
                  'campus_card',
                  'info_news',
                ],
                isLoading: false,
                previewsEnabled: true,
                previewsAutoRefresh: false,
                previewLoader: (serviceId) async => ServiceGlanceData(
                  headline: serviceId == 'campus_card' ? '¥83.20' : '9 门本学期课程',
                  detail: '工程硕士数学 · 中国式现代化的理论与实践',
                  source: 'cache',
                  status: 'ok',
                  generatedAt: DateTime.now()
                      .subtract(const Duration(minutes: 2))
                      .toUtc()
                      .toIso8601String(),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final learnRect = tester.getRect(find.byKey(const ValueKey('learn')));
      final elecRect = tester.getRect(find.byKey(const ValueKey('electricity')));
      final cardRect = tester.getRect(find.byKey(const ValueKey('campus_card')));

      expect(learnRect.top, closeTo(elecRect.top, 0.5));
      expect(elecRect.left, greaterThan(learnRect.right));
      expect(cardRect.top, greaterThan(learnRect.bottom));
      expect(tester.takeException(), isNull);
    },
  );
}
