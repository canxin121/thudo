import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_rust_bridge/flutter_rust_bridge_for_generated.dart'
    show PlatformInt64, PlatformInt64Util;
import 'package:flutter_test/flutter_test.dart';
import 'package:thudo/core/design_system/thudo_theme.dart';
import 'package:thudo/data/campus_runtime.dart';
import 'package:thudo/data/thukit_failure.dart';
import 'package:thudo/features/finance/finance_page.dart';
import 'package:thudo/src/rust/api/runtime.dart' as runtime_api;
import 'package:thudo/state/campus_auth_controller.dart';
import 'package:thudo/state/thukit_client_provider.dart';
import 'package:thudo/state/thukit_finance_controller.dart';
import 'package:thukit/bank.dart' as bank_sdk;
import 'package:thukit/invoice.dart' as invoice_sdk;
import 'package:thukit/read.dart'
    show CacheFreshness, ReadCoverage, ReadMetadata, ReadResult, ReadSource;

final _liveMetadata = ReadMetadata(
  source: ReadSource.live,
  freshness: CacheFreshness.notApplicable,
  observedAt: DateTime.utc(2026, 12, 12, 10, 0),
  coverage: ReadCoverage.complete,
);

bank_sdk.GraduateIncomePage _populatedGraduateIncome() =>
    bank_sdk.GraduateIncomePage(
      total: BigInt.from(2),
      records: const [
        bank_sdk.GraduateIncomeRecord(
          id: 'gi-1',
          year: '2026',
          month: '11',
          date: '2026-11-15',
          yearMonth: '2026年11月',
          name: '博士生助研津贴',
          department: '计算机系',
          beforeTaxCents: null,
          afterTaxCents: null,
          taxCents: null,
        ),
        bank_sdk.GraduateIncomeRecord(
          id: 'gi-2',
          year: '2026',
          month: '12',
          date: '2026-12-10',
          yearMonth: '2026年12月',
          name: '国家助学金',
          department: '研究生院',
          beforeTaxCents: null,
          afterTaxCents: null,
          taxCents: null,
        ),
      ],
    );

bank_sdk.GraduateIncomePage _populatedGraduateIncomeWithAmounts() =>
    bank_sdk.GraduateIncomePage(
      total: BigInt.from(2),
      records: [
        bank_sdk.GraduateIncomeRecord(
          id: 'gi-1',
          year: '2026',
          month: '11',
          date: '2026-11-15',
          yearMonth: '2026年11月',
          name: '博士生助研津贴',
          department: '计算机系',
          beforeTaxCents: BigInt.from(350000),
          afterTaxCents: BigInt.from(340000),
          taxCents: BigInt.from(10000),
        ),
        bank_sdk.GraduateIncomeRecord(
          id: 'gi-2',
          year: '2026',
          month: '12',
          date: '2026-12-10',
          yearMonth: '2026年12月',
          name: '国家助学金',
          department: '研究生院',
          beforeTaxCents: BigInt.from(125050),
          afterTaxCents: BigInt.from(125050),
          taxCents: BigInt.zero,
        ),
      ],
    );

bank_sdk.BankPaymentLedger _populatedMainLedger() => bank_sdk.BankPaymentLedger(
  receiptCount: BigInt.from(2),
  months: [
    bank_sdk.BankReceiptMonth(
      month: '2026年12月',
      receipts: [
        bank_sdk.BankReceipt(
          department: '财务处',
          project: '助研项目A',
          usage: '科研劳务费',
          description: '12 月科研津贴发放',
          bank: '中国工商银行',
          time: '2026-12-08',
          totalCents: BigInt.from(200000),
          deductionCents: BigInt.from(5000),
          actualCents: BigInt.from(195000),
          depositCents: BigInt.from(195000),
          cashCents: null,
        ),
        bank_sdk.BankReceipt(
          department: '学生处',
          project: '奖学金项目',
          usage: '学业优秀奖学金',
          description: '',
          bank: '中国银行',
          time: '2026-12-01',
          totalCents: BigInt.from(500000),
          deductionCents: BigInt.zero,
          actualCents: BigInt.from(500000),
          depositCents: BigInt.from(500000),
          cashCents: null,
        ),
      ],
    ),
  ],
);

bank_sdk.BankPaymentLedger _populatedFoundationLedger() =>
    bank_sdk.BankPaymentLedger(
      receiptCount: BigInt.from(1),
      months: [
        bank_sdk.BankReceiptMonth(
          month: '2026年11月',
          receipts: [
            bank_sdk.BankReceipt(
              department: '教育基金会',
              project: '校友基金',
              usage: '校友励学金',
              description: '基金会专项补助',
              bank: '中国工商银行',
              time: '2026-11-20',
              totalCents: BigInt.from(300000),
              deductionCents: BigInt.zero,
              actualCents: BigInt.from(300000),
              depositCents: BigInt.from(300000),
              cashCents: null,
            ),
          ],
        ),
      ],
    );

invoice_sdk.InvoicePage _populatedInvoicePage({
  BigInt? total,
  List<invoice_sdk.InvoiceRecord>? records,
}) => invoice_sdk.InvoicePage(
  total: total ?? BigInt.from(2),
  records:
      records ??
      [
        invoice_sdk.InvoiceRecord(
          businessNo: 'BIZ-2026-001',
          title: '2026学年住宿费',
          issuerDepartment: '财务处收费科',
          paymentItem: '学生住宿费',
          invoiceNo: 'INV-88001122',
          issuedOn: '2026-09-05',
          note: '紫荆公寓标准间',
          kind: '中央非税收入统一票据',
          reimbursable: true,
          redLetter: false,
          billAmountCents: BigInt.from(90000),
          invoiceAmountCents: BigInt.from(90000),
          taxAmountCents: BigInt.zero,
          referenceId: 'ref-invoice-1',
        ),
        invoice_sdk.InvoiceRecord(
          businessNo: 'BIZ-2026-002',
          title: '教材退费冲红',
          issuerDepartment: '教务处',
          paymentItem: '教材费',
          invoiceNo: 'INV-88001199',
          issuedOn: '2026-10-12',
          note: '',
          kind: '电子普通发票',
          reimbursable: false,
          redLetter: true,
          billAmountCents: BigInt.from(-12500),
          invoiceAmountCents: BigInt.from(-12500),
          taxAmountCents: BigInt.zero,
          referenceId: null,
        ),
      ],
);

class _FakeFinanceGateway implements FinanceGateway {
  int graduateIncomeCalls = 0;
  final List<({String begin, String end})> graduateIncomeRanges = [];
  int ledgerCalls = 0;
  final List<bank_sdk.BankLedger> requestedLedgers = [];
  int invoiceListCalls = 0;
  final List<int> requestedInvoicePages = [];
  final List<String> requestedDocumentRefs = [];

  bank_sdk.GraduateIncomePage graduateIncomePage =
      _populatedGraduateIncomeWithAmounts();
  bank_sdk.BankPaymentLedger mainLedger = _populatedMainLedger();
  bank_sdk.BankPaymentLedger foundationLedger = _populatedFoundationLedger();
  invoice_sdk.InvoicePage invoicePage = _populatedInvoicePage();
  invoice_sdk.InvoiceDocument invoiceDoc = invoice_sdk.InvoiceDocument(
    bytes: Uint8List.fromList(const [0x25, 0x50, 0x44, 0x46, 0x2D, 0x31, 0x2E]),
  );

  Object? Function()? graduateIncomeError;
  Object? Function(bank_sdk.BankLedger ledger)? ledgerError;
  Object? Function(int page)? invoiceListError;
  Object? Function(String referenceId)? invoiceDocumentError;

  @override
  Future<ReadResult<bank_sdk.GraduateIncomePage>> graduateIncome({
    required String begin,
    required String end,
  }) async {
    graduateIncomeCalls++;
    graduateIncomeRanges.add((begin: begin, end: end));
    final error = graduateIncomeError?.call();
    if (error != null) throw error;
    return ReadResult(data: graduateIncomePage, metadata: _liveMetadata);
  }

  @override
  Future<ReadResult<bank_sdk.BankPaymentLedger>> bankPaymentLedger({
    required bank_sdk.BankLedger ledger,
  }) async {
    ledgerCalls++;
    requestedLedgers.add(ledger);
    final error = ledgerError?.call(ledger);
    if (error != null) throw error;
    return ReadResult(
      data: ledger == bank_sdk.BankLedger.main ? mainLedger : foundationLedger,
      metadata: _liveMetadata,
    );
  }

  @override
  Future<ReadResult<invoice_sdk.InvoicePage>> invoiceList({
    required int page,
  }) async {
    invoiceListCalls++;
    requestedInvoicePages.add(page);
    final error = invoiceListError?.call(page);
    if (error != null) throw error;
    return ReadResult(data: invoicePage, metadata: _liveMetadata);
  }

  @override
  Future<ReadResult<invoice_sdk.InvoiceDocument>> invoiceDocument({
    required String referenceId,
  }) async {
    requestedDocumentRefs.add(referenceId);
    final error = invoiceDocumentError?.call(referenceId);
    if (error != null) throw error;
    return ReadResult(data: invoiceDoc, metadata: _liveMetadata);
  }
}

ProviderContainer _containerFor(FinanceGateway gateway) {
  final container = ProviderContainer(
    overrides: [thuKitFinanceGatewayProvider.overrideWith((ref) async => gateway)],
  );
  addTearDown(container.dispose);
  return container;
}

Widget _buildHost(FinanceGateway gateway) => ProviderScope(
  overrides: [
    thuKitFinanceGatewayProvider.overrideWith((ref) async => gateway),
  ],
  child: MaterialApp(
    theme: ThudoTheme.light(),
    home: const FinancePage(),
  ),
);

void main() {
  group('finance helpers', () {
    test('formatFinanceCents formats exact integer cents', () {
      expect(formatFinanceCents(null), '—');
      expect(formatFinanceCents(BigInt.zero), '¥0.00');
      expect(formatFinanceCents(BigInt.from(5)), '¥0.05');
      expect(formatFinanceCents(BigInt.from(123456)), '¥1,234.56');
      expect(formatFinanceCents(BigInt.from(-9876543)), '-¥98,765.43');
    });

    test('financeFailureMessage maps ThuKitFailure and unknown errors', () {
      expect(
        financeFailureMessage(
          const ThuKitFailure(service: 'bank', code: 'session_expired'),
        ),
        '登录会话已过期，请重新登录',
      );
      expect(
        financeFailureMessage(StateError('raw internal')),
        '财务信息读取失败，请稍后重试',
      );
    });
  });

  group('finance controllers', () {
    test('graduateIncomeProvider loads, refreshes, and updates range', () async {
      final gateway = _FakeFinanceGateway();
      final container = _containerFor(gateway);

      final loaded = await container.read(graduateIncomeProvider.future);
      expect(loaded.data.length, 2);
      expect(gateway.graduateIncomeCalls, 1);

      final notifier = container.read(graduateIncomeProvider.notifier);
      await notifier.refresh();
      expect(gateway.graduateIncomeCalls, 2);

      await notifier.setDateRange(begin: '20250101', end: '20251231');
      expect(gateway.graduateIncomeCalls, 3);
      expect(gateway.graduateIncomeRanges.last, (
        begin: '20250101',
        end: '20251231',
      ));
      expect(notifier.begin, '20250101');
      expect(notifier.end, '20251231');
    });

    test('bankPaymentLedgerProvider switches ledgers and refreshes', () async {
      final gateway = _FakeFinanceGateway();
      final container = _containerFor(gateway);

      final loaded = await container.read(bankPaymentLedgerProvider.future);
      expect(loaded.data.receiptCount, BigInt.from(2));
      expect(gateway.requestedLedgers, [bank_sdk.BankLedger.main]);

      final notifier = container.read(bankPaymentLedgerProvider.notifier);
      await notifier.selectLedger(bank_sdk.BankLedger.foundation);
      expect(notifier.selectedLedger, bank_sdk.BankLedger.foundation);
      expect(
        container.read(bankPaymentLedgerProvider).requireValue.data.receiptCount,
        BigInt.from(1),
      );

      await notifier.refresh();
      expect(gateway.requestedLedgers, [
        bank_sdk.BankLedger.main,
        bank_sdk.BankLedger.foundation,
        bank_sdk.BankLedger.foundation,
      ]);
    });

    test('invoiceListProvider paginates, refreshes, and loads documents', () async {
      final gateway = _FakeFinanceGateway();
      final container = _containerFor(gateway);

      final loaded = await container.read(invoiceListProvider.future);
      expect(loaded.data.length, 2);
      expect(gateway.requestedInvoicePages, [1]);

      final notifier = container.read(invoiceListProvider.notifier);
      await notifier.loadPage(2);
      expect(notifier.currentPage, 2);
      expect(gateway.requestedInvoicePages, [1, 2]);

      await notifier.refresh();
      expect(gateway.requestedInvoicePages, [1, 2, 2]);

      final doc = await notifier.loadDocument(referenceId: 'ref-invoice-1');
      expect(doc.data.length, 7);
      expect(gateway.requestedDocumentRefs, ['ref-invoice-1']);
    });

    test('controllers propagate structured ThuKitFailure errors', () async {
      final gateway = _FakeFinanceGateway();
      gateway.graduateIncomeError = () => const ThuKitFailure(
        service: 'bank',
        code: 'network_unavailable',
      );
      gateway.ledgerError = (_) => const ThuKitFailure(
        service: 'bank',
        code: 'session_required',
      );
      gateway.invoiceListError = (_) => const ThuKitFailure(
        service: 'invoice',
        code: 'service_unavailable',
      );
      final container = _containerFor(gateway);

      await expectLater(
        container.read(graduateIncomeProvider.future),
        throwsA(isA<ThuKitFailure>()),
      );
      await expectLater(
        container.read(bankPaymentLedgerProvider.future),
        throwsA(isA<ThuKitFailure>()),
      );
      await expectLater(
        container.read(invoiceListProvider.future),
        throwsA(isA<ThuKitFailure>()),
      );
    });
  });

  group('FinancePage widget tests', () {
    testWidgets('renders populated data across all 3 tabs and invoice detail dialog', (
      tester,
    ) async {
      final gateway = _FakeFinanceGateway();
      await tester.pumpWidget(_buildHost(gateway));
      await tester.pumpAndSettle();

      // AppBar and 3 tabs.
      expect(find.text('财务与补助'), findsOneWidget);
      expect(find.text('研究生补助'), findsOneWidget);
      expect(find.text('银行缴费'), findsOneWidget);
      expect(find.text('电子发票'), findsOneWidget);

      // Tab 1: 研究生补助 populated.
      expect(find.text('博士生助研津贴'), findsOneWidget);
      expect(find.text('国家助学金'), findsOneWidget);
      expect(find.text('¥4,650.50'), findsOneWidget);
      expect(find.text('¥100.00'), findsOneWidget);

      // Switch to Tab 2: 银行缴费.
      await tester.tap(find.text('银行缴费'));
      await tester.pumpAndSettle();
      expect(find.text('2026年12月'), findsOneWidget);
      expect(find.text('科研劳务费'), findsOneWidget);
      expect(find.text('学业优秀奖学金'), findsOneWidget);
      expect(find.text('¥6,950.00'), findsOneWidget);

      // Switch to foundation ledger.
      await tester.tap(find.text('基金会代发'));
      await tester.pumpAndSettle();
      expect(find.text('校友励学金'), findsOneWidget);
      expect(find.text('基金会专项补助'), findsOneWidget);

      // Switch to Tab 3: 电子发票.
      await tester.tap(find.text('电子发票'));
      await tester.pumpAndSettle();
      expect(find.text('2026学年住宿费'), findsOneWidget);
      expect(find.text('教材退费冲红'), findsOneWidget);
      expect(find.text('可报销'), findsOneWidget);
      expect(find.text('红字票据'), findsOneWidget);

      // Open invoice detail dialog and load PDF document.
      await tester.tap(find.text('2026学年住宿费'));
      await tester.pumpAndSettle();
      expect(find.text('INV-88001122'), findsOneWidget);
      expect(find.text('BIZ-2026-001'), findsOneWidget);
      expect(find.text('获取票据文件'), findsOneWidget);

      await tester.tap(find.text('获取票据文件'));
      await tester.pumpAndSettle();
      expect(find.textContaining('已获取 PDF 文件'), findsOneWidget);
      expect(gateway.requestedDocumentRefs, ['ref-invoice-1']);

      await tester.tap(find.text('关闭'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });

    testWidgets('renders empty states across all 3 tabs', (tester) async {
      final gateway = _FakeFinanceGateway()
        ..graduateIncomePage = bank_sdk.GraduateIncomePage(
          records: const [],
          total: BigInt.zero,
        )
        ..mainLedger = bank_sdk.BankPaymentLedger(
          months: const [],
          receiptCount: BigInt.zero,
        )
        ..invoicePage = invoice_sdk.InvoicePage(
          total: BigInt.zero,
          records: const [],
        );

      await tester.pumpWidget(_buildHost(gateway));
      await tester.pumpAndSettle();

      // Tab 1 empty.
      expect(find.text('暂无研究生补助记录'), findsOneWidget);

      // Tab 2 empty.
      await tester.tap(find.text('银行缴费'));
      await tester.pumpAndSettle();
      expect(find.text('暂无银行缴费流水'), findsOneWidget);

      // Tab 3 empty.
      await tester.tap(find.text('电子发票'));
      await tester.pumpAndSettle();
      expect(find.text('暂无电子发票'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('renders error states across all 3 tabs and supports retry', (
      tester,
    ) async {
      var failGraduate = true;
      var failLedger = true;
      var failInvoices = true;

      final gateway = _FakeFinanceGateway();
      gateway.graduateIncomePage = _populatedGraduateIncome();
      gateway.graduateIncomeError = () => failGraduate
          ? const ThuKitFailure(service: 'bank', code: 'network_unavailable')
          : null;
      gateway.ledgerError = (_) => failLedger
          ? const ThuKitFailure(service: 'bank', code: 'session_expired')
          : null;
      gateway.invoiceListError = (_) => failInvoices
          ? const ThuKitFailure(service: 'invoice', code: 'service_unavailable')
          : null;

      await tester.pumpWidget(_buildHost(gateway));
      await tester.pumpAndSettle();

      // Tab 1 error -> retry -> recovers.
      expect(find.text('网络连接失败，请稍后重试'), findsOneWidget);
      failGraduate = false;
      await tester.tap(find.text('重试'));
      await tester.pumpAndSettle();
      expect(find.text('博士生助研津贴'), findsOneWidget);

      // Tab 2 error -> retry -> recovers.
      await tester.tap(find.text('银行缴费'));
      await tester.pumpAndSettle();
      expect(find.text('登录会话已过期，请重新登录'), findsOneWidget);
      failLedger = false;
      await tester.tap(find.text('重试'));
      await tester.pumpAndSettle();
      expect(find.text('科研劳务费'), findsOneWidget);

      // Tab 3 error -> retry -> recovers.
      await tester.tap(find.text('电子发票'));
      await tester.pumpAndSettle();
      expect(find.text('服务暂时不可用，请稍后重试'), findsOneWidget);
      failInvoices = false;
      await tester.tap(find.text('重试'));
      await tester.pumpAndSettle();
      expect(find.text('2026学年住宿费'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('RuntimeFinanceGateway single-runtime binding', () {
    test(
      'uses campusRuntimeProvider without touching thuKitClientProvider and adapts finance DTOs',
      () async {
        final fakeRuntime = _FakeFinanceCampusRuntime();
        var clientProviderRead = false;
        final container = ProviderContainer(
          overrides: [
            campusRuntimeProvider.overrideWith((ref) async => fakeRuntime),
            thuKitClientProvider.overrideWith((ref) async {
              clientProviderRead = true;
              throw StateError('thuKitClientProvider must not be read');
            }),
          ],
        );
        addTearDown(container.dispose);

        final gateway = await container.read(
          thuKitFinanceGatewayProvider.future,
        );
        expect(gateway, isA<RuntimeFinanceGateway>());
        expect(clientProviderRead, isFalse);

        final income = await gateway.graduateIncome(
          begin: '20260101',
          end: '20261231',
        );
        expect(income.data.total, BigInt.one);
        expect(income.data.records.single.afterTaxCents, BigInt.from(320000));

        final mainLedger = await gateway.bankPaymentLedger(
          ledger: bank_sdk.BankLedger.main,
        );
        expect(mainLedger.data.receiptCount, BigInt.one);
        expect(fakeRuntime.lastLedger, BankLedger.main);

        await gateway.bankPaymentLedger(
          ledger: bank_sdk.BankLedger.foundation,
        );
        expect(fakeRuntime.lastLedger, BankLedger.foundation);

        final invoices = await gateway.invoiceList(page: 1);
        expect(invoices.data.records, hasLength(1));
        final refId = invoices.data.records.single.referenceId!;
        expect(invoices.data.records.single.invoiceAmountCents, BigInt.from(90000));

        final doc = await gateway.invoiceDocument(referenceId: refId);
        expect(doc.data.length, 4);
        expect(fakeRuntime.lastInvoiceRef, same(fakeRuntime.invoiceRef));

        await expectLater(
          gateway.invoiceDocument(referenceId: 'stale-invoice'),
          throwsA(
            isA<ThuKitFailure>()
                .having((e) => e.service, 'service', 'invoice')
                .having((e) => e.code, 'code', 'context_mismatch'),
          ),
        );
        expect(clientProviderRead, isFalse);
      },
    );

    test('maps CampusRuntime errors into structured ThuKitFailure messages', () async {
      final fakeRuntime = _FakeFinanceCampusRuntime();
      final container = ProviderContainer(
        overrides: [
          campusRuntimeProvider.overrideWith((ref) async => fakeRuntime),
          thuKitClientProvider.overrideWith(
            (ref) async => throw StateError('must not be read'),
          ),
        ],
      );
      addTearDown(container.dispose);

      final gateway = await container.read(thuKitFinanceGatewayProvider.future);

      fakeRuntime.errorToThrow = StateError('请先完成统一认证');
      await expectLater(
        gateway.graduateIncome(begin: '20260101', end: '20261231'),
        throwsA(
          isA<ThuKitFailure>()
              .having((e) => e.service, 'service', 'bank')
              .having((e) => e.code, 'code', 'session_required')
              .having(financeFailureMessage, 'message', '请先完成统一认证'),
        ),
      );

      fakeRuntime.errorToThrow = StateError(
        '服务读取未确认（bank_auth_required），详情见脱敏日志',
      );
      await expectLater(
        gateway.bankPaymentLedger(ledger: bank_sdk.BankLedger.main),
        throwsA(
          isA<ThuKitFailure>()
              .having((e) => e.service, 'service', 'bank')
              .having((e) => e.code, 'code', 'session_expired')
              .having(financeFailureMessage, 'message', '登录会话已过期，请重新登录'),
        ),
      );

      fakeRuntime.errorToThrow = StateError(
        '服务读取未确认（invoice_network），详情见脱敏日志',
      );
      await expectLater(
        gateway.invoiceList(page: 1),
        throwsA(
          isA<ThuKitFailure>()
              .having((e) => e.service, 'service', 'invoice')
              .having((e) => e.code, 'code', 'network_unavailable'),
        ),
      );
    });
  });
}

class _FakeInvoiceRef implements InvoiceRef {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeInvoiceListItemDto implements runtime_api.InvoiceListItemDto {
  _FakeInvoiceListItemDto({
    required this.businessNo,
    required this.title,
    required this.issuerDepartment,
    required this.paymentItem,
    required this.invoiceNo,
    required this.issuedOn,
    required this.note,
    required this.kind,
    required this.reimbursable,
    required this.redLetter,
    required this.billAmountCents,
    required this.invoiceAmountCents,
    required this.taxAmountCents,
    required this.reference,
  });

  @override
  String businessNo;
  @override
  String title;
  @override
  String issuerDepartment;
  @override
  String paymentItem;
  @override
  String invoiceNo;
  @override
  String issuedOn;
  @override
  String note;
  @override
  String kind;
  @override
  bool reimbursable;
  @override
  bool redLetter;
  @override
  PlatformInt64 billAmountCents;
  @override
  PlatformInt64 invoiceAmountCents;
  @override
  PlatformInt64 taxAmountCents;
  @override
  InvoiceRef reference;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeFinanceCampusRuntime
    implements CampusRuntimeGateway, ExtraCampusModulesRuntimeGateway {
  final InvoiceRef invoiceRef = _FakeInvoiceRef();
  BankLedger? lastLedger;
  InvoiceRef? lastInvoiceRef;
  Object? errorToThrow;

  void _checkError() {
    if (errorToThrow != null) throw errorToThrow!;
  }

  @override
  Future<GraduateIncomeResultDto> loadGraduateIncomeResult({
    required String begin,
    required String end,
  }) async {
    _checkError();
    return GraduateIncomeResultDto(
      total: BigInt.one,
      records: [
        runtime_api.GraduateIncomeRecordDto(
          id: 'gi-rt-1',
          year: '2026',
          month: '12',
          date: '2026-12-10',
          yearMonth: '2026年12月',
          name: '助研津贴',
          department: '计算机系',
          beforeTaxCents: PlatformInt64Util.from(330000),
          afterTaxCents: PlatformInt64Util.from(320000),
          taxCents: PlatformInt64Util.from(10000),
        ),
      ],
      generatedAt: '2026-12-12T08:00:00Z',
      source: 'live',
      status: 'ready',
    );
  }

  @override
  Future<BankPaymentLedgerResultDto> loadBankPaymentLedgerResult({
    required BankLedger ledger,
  }) async {
    _checkError();
    lastLedger = ledger;
    return BankPaymentLedgerResultDto(
      receiptCount: 1,
      months: [
        runtime_api.BankReceiptMonthDto(
          month: '2026年12月',
          receipts: [
            runtime_api.BankReceiptDto(
              department: '财务处',
              project: '助研项目',
              usage: '科研津贴',
              description: '月度津贴',
              bank: '中国工商银行',
              time: '2026-12-05',
              totalCents: PlatformInt64Util.from(200000),
              deductionCents: PlatformInt64Util.from(0),
              actualCents: PlatformInt64Util.from(200000),
              depositCents: PlatformInt64Util.from(200000),
              cashCents: null,
            ),
          ],
        ),
      ],
      generatedAt: '2026-12-12T08:00:00Z',
      source: 'live',
      status: 'ready',
    );
  }

  @override
  Future<InvoiceListResultDto> loadInvoiceListResult({required int page}) async {
    _checkError();
    return InvoiceListResultDto(
      total: BigInt.one,
      page: page,
      records: [
        _FakeInvoiceListItemDto(
          businessNo: 'BIZ-1',
          title: '住宿费',
          issuerDepartment: '财务处',
          paymentItem: '住宿费',
          invoiceNo: 'INV-1',
          issuedOn: '2026-09-01',
          note: '',
          kind: '电子票据',
          reimbursable: true,
          redLetter: false,
          billAmountCents: PlatformInt64Util.from(90000),
          invoiceAmountCents: PlatformInt64Util.from(90000),
          taxAmountCents: PlatformInt64Util.from(0),
          reference: invoiceRef,
        ),
      ],
      generatedAt: '2026-12-12T08:00:00Z',
      source: 'live',
      status: 'ready',
    );
  }

  @override
  Future<InvoiceDocumentResultDto> loadInvoiceDocumentResult({
    required InvoiceRef reference,
  }) async {
    _checkError();
    lastInvoiceRef = reference;
    return InvoiceDocumentResultDto(
      bytes: Uint8List.fromList(const [0x25, 0x50, 0x44, 0x46]),
      generatedAt: '2026-12-12T08:00:00Z',
      source: 'live',
      status: 'ready',
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
