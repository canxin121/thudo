import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'swr_async_value.dart';
import 'package:thukit/bank.dart' as bank_sdk;
import 'package:thukit/core.dart' show ThuKitClient, ThuKitException;
import 'package:thukit/invoice.dart' as invoice_sdk;
import 'package:thukit/read.dart' show ReadMetadata, ReadResult;

import '../core/service_data_sync.dart';
import '../data/campus_clock.dart' show campusWallTime;
import '../data/thukit_failure.dart';
import 'thukit_client_provider.dart';

/// Gateway for graduate income statements, bank payroll ledgers, and issued
/// electronic invoices backed by [thuKitClientProvider] (`thukit` SDK).
abstract class FinanceGateway {
  Future<ReadResult<bank_sdk.GraduateIncomePage>> graduateIncome({
    required String begin,
    required String end,
  });

  Future<ReadResult<bank_sdk.BankPaymentLedger>> bankPaymentLedger({
    required bank_sdk.BankLedger ledger,
  });

  Future<ReadResult<invoice_sdk.InvoicePage>> invoiceList({
    required int page,
  });

  Future<ReadResult<invoice_sdk.InvoiceDocument>> invoiceDocument({
    required String referenceId,
  });
}

/// Live implementation delegating to [ThuKitClient.bank] and
/// [ThuKitClient.invoice] on the app's single authenticated SDK client.
class ClientFinanceGateway implements FinanceGateway {
  const ClientFinanceGateway(this._client);

  final ThuKitClient _client;

  @override
  Future<ReadResult<bank_sdk.GraduateIncomePage>> graduateIncome({
    required String begin,
    required String end,
  }) => ThuKitFailure.guard(
    () => _client.bank.graduateIncome(begin: begin, end: end),
  );

  @override
  Future<ReadResult<bank_sdk.BankPaymentLedger>> bankPaymentLedger({
    required bank_sdk.BankLedger ledger,
  }) => ThuKitFailure.guard(() => _client.bank.ledger(ledger: ledger));

  @override
  Future<ReadResult<invoice_sdk.InvoicePage>> invoiceList({
    required int page,
  }) => ThuKitFailure.guard(() => _client.invoice.list(page: page));

  @override
  Future<ReadResult<invoice_sdk.InvoiceDocument>> invoiceDocument({
    required String referenceId,
  }) => ThuKitFailure.guard(
    () => _client.invoice.document(referenceId: referenceId),
  );
}

/// Formats an integer cent value as exact CNY currency text (e.g. `¥1,234.56`).
String formatFinanceCents(BigInt? cents, {String empty = '—'}) {
  if (cents == null) return empty;
  final isNegative = cents.isNegative;
  final abs = cents.abs();
  final yuan = (abs ~/ BigInt.from(100)).toString();
  final fen = (abs % BigInt.from(100)).toInt().toString().padLeft(2, '0');

  final buffer = StringBuffer();
  for (var i = 0; i < yuan.length; i++) {
    final remaining = yuan.length - i;
    if (i > 0 && remaining % 3 == 0) {
      buffer.write(',');
    }
    buffer.write(yuan[i]);
  }
  final sign = isNegative ? '-' : '';
  return '$sign¥$buffer.$fen';
}

/// Formats a [DateTime] as an 8-digit `YYYYMMDD` query bound required by
/// `BankClient.graduateIncome`.

/// Extracts `(year, month)` from common finance date strings (`YYYY-MM-DD`,
/// `YYYY/MM/DD`, `YYYYMMDD`, `YYYY-MM`, `YYYYMM`, `YYYY年MM月`).
({int year, int month})? parseFinanceYearMonth(String raw) {
  final s = raw.trim();
  if (s.isEmpty) return null;
  final sepMatch = RegExp(r'(20\d{2})[-/.年](\d{1,2})').firstMatch(s);
  if (sepMatch != null) {
    final year = int.tryParse(sepMatch.group(1)!);
    final month = int.tryParse(sepMatch.group(2)!);
    if (year != null && month != null && month >= 1 && month <= 12) {
      return (year: year, month: month);
    }
  }
  final compactMatch = RegExp(r'(20\d{2})(\d{2})').firstMatch(s);
  if (compactMatch != null) {
    final year = int.tryParse(compactMatch.group(1)!);
    final month = int.tryParse(compactMatch.group(2)!);
    if (year != null && month != null && month >= 1 && month <= 12) {
      return (year: year, month: month);
    }
  }
  return null;
}

/// Computes current-month and current-year totals (in cents) for a graduate
/// income page.
({BigInt monthCents, BigInt yearCents, int monthCount, int yearCount})
summarizeGraduateIncomeByPeriod(
  bank_sdk.GraduateIncomePage page, {
  DateTime? now,
}) {
  final refDate = now ?? campusWallTime(DateTime.now());
  var monthCents = BigInt.zero;
  var yearCents = BigInt.zero;
  var monthCount = 0;
  var yearCount = 0;
  for (final record in page.records) {
    final cents = record.afterTaxCents ?? record.beforeTaxCents;
    if (cents == null) continue;
    final ym =
        parseFinanceYearMonth(record.date) ??
        parseFinanceYearMonth(record.yearMonth);
    if (ym == null) continue;
    if (ym.year == refDate.year) {
      yearCents += cents;
      yearCount++;
      if (ym.month == refDate.month) {
        monthCents += cents;
        monthCount++;
      }
    }
  }
  return (
    monthCents: monthCents,
    yearCents: yearCents,
    monthCount: monthCount,
    yearCount: yearCount,
  );
}

String formatFinanceDateParam(DateTime date) {
  final year = date.year.toString().padLeft(4, '0');
  final month = date.month.toString().padLeft(2, '0');
  final day = date.day.toString().padLeft(2, '0');
  return '$year$month$day';
}

/// Maps structured SDK failures from finance reads to user-facing Chinese text.
String financeFailureMessage(Object error) {
  final failure = switch (error) {
    ThuKitFailure() => error,
    ThuKitException() => ThuKitFailure.fromSdk(error),
    _ => null,
  };
  if (failure != null) {
    if (failure.service == 'invoice' && failure.code == 'context_mismatch') {
      return '该票据引用已失效，请刷新列表后重试';
    }
    return thuKitErrorMessage(failure);
  }
  return '财务信息读取失败，请稍后重试';
}

/// App-scoped finance gateway backed by [thuKitClientProvider].
final thuKitFinanceGatewayProvider = FutureProvider<FinanceGateway>((
  ref,
) async {
  final client = await ref.watch(thuKitClientProvider.future);
  return ClientFinanceGateway(client);
});

/// Graduate income statements (研究生补助) for the selected `YYYYMMDD` range.
final graduateIncomeProvider =
    AsyncNotifierProvider.autoDispose<
      GraduateIncomeController,
      ReadResult<bank_sdk.GraduateIncomePage>
    >(GraduateIncomeController.new, retry: (_, _) => null);

class GraduateIncomeController
    extends AsyncNotifier<ReadResult<bank_sdk.GraduateIncomePage>> {
  Future<void>? _activeRequest;
  int _generation = 0;
  late String _begin;
  late String _end;

  String get begin => _begin;
  String get end => _end;

  @override
  Future<ReadResult<bank_sdk.GraduateIncomePage>> build() async {
    final generation = ++_generation;
    _activeRequest = null;
    var lastResetGen = ServiceDataSyncBus.instance.resetGeneration;
    void handleSync() {
      if (!ref.mounted || generation != _generation) return;
      final nextResetGen = ServiceDataSyncBus.instance.resetGeneration;
      if (nextResetGen == lastResetGen) return;
      lastResetGen = nextResetGen;
      ref.invalidateSelf();
    }

    ServiceDataSyncBus.instance.addListener(handleSync);
    ref.onDispose(() {
      _generation++;
      ServiceDataSyncBus.instance.removeListener(handleSync);
    });

    final now = campusWallTime(DateTime.now());
    _end = formatFinanceDateParam(now);
    _begin = formatFinanceDateParam(now.subtract(const Duration(days: 365)));

    final gateway = await ref.watch(thuKitFinanceGatewayProvider.future);
    final result = await gateway.graduateIncome(begin: _begin, end: _end);
    if (!ref.mounted || generation != _generation) {
      throw StateError('研究生补助读取状态已变化');
    }
    return result;
  }

  Future<void> refresh() {
    if (_activeRequest != null) return _activeRequest!;
    if (state.isLoading) return Future<void>.value();
    return _reload(begin: _begin, end: _end);
  }

  Future<void> setDateRange({required String begin, required String end}) {
    _begin = begin;
    _end = end;
    return _reload(begin: begin, end: end);
  }

  Future<void> _reload({required String begin, required String end}) {
    final generation = ++_generation;
    state = state.toSwrLoading();
    final future = () async {
      try {
        final gateway = await ref.read(thuKitFinanceGatewayProvider.future);
        if (!ref.mounted || generation != _generation) return;
        final result = await gateway.graduateIncome(begin: begin, end: end);
        if (ref.mounted && generation == _generation) {
          state = AsyncData(result);
        }
      } on Object catch (error, stack) {
        if (ref.mounted && generation == _generation) {
          state = state.toSwrError(error, stack);
        }
      } finally {
        if (generation == _generation) {
          _activeRequest = null;
        }
      }
    }();
    _activeRequest = future;
    return future;
  }
}

/// Bank payroll / payment ledger (银行与基金会代发).
final bankPaymentLedgerProvider =
    AsyncNotifierProvider.autoDispose<
      BankPaymentLedgerController,
      ReadResult<bank_sdk.BankPaymentLedger>
    >(BankPaymentLedgerController.new, retry: (_, _) => null);

class BankPaymentLedgerController
    extends AsyncNotifier<ReadResult<bank_sdk.BankPaymentLedger>> {
  Future<void>? _activeRequest;
  int _generation = 0;
  bank_sdk.BankLedger _ledger = bank_sdk.BankLedger.main;

  bank_sdk.BankLedger get selectedLedger => _ledger;

  @override
  Future<ReadResult<bank_sdk.BankPaymentLedger>> build() async {
    final generation = ++_generation;
    _activeRequest = null;
    var lastResetGen = ServiceDataSyncBus.instance.resetGeneration;
    void handleSync() {
      if (!ref.mounted || generation != _generation) return;
      final nextResetGen = ServiceDataSyncBus.instance.resetGeneration;
      if (nextResetGen == lastResetGen) return;
      lastResetGen = nextResetGen;
      ref.invalidateSelf();
    }

    ServiceDataSyncBus.instance.addListener(handleSync);
    ref.onDispose(() {
      _generation++;
      ServiceDataSyncBus.instance.removeListener(handleSync);
    });

    final gateway = await ref.watch(thuKitFinanceGatewayProvider.future);
    final result = await gateway.bankPaymentLedger(ledger: _ledger);
    if (!ref.mounted || generation != _generation) {
      throw StateError('银行流水读取状态已变化');
    }
    return result;
  }

  Future<void> refresh() {
    if (_activeRequest != null) return _activeRequest!;
    if (state.isLoading) return Future<void>.value();
    return _reload(_ledger);
  }

  Future<void> selectLedger(bank_sdk.BankLedger ledger) {
    if (_ledger == ledger && state.hasValue) {
      return Future<void>.value();
    }
    _ledger = ledger;
    return _reload(ledger);
  }

  Future<void> _reload(bank_sdk.BankLedger ledger) {
    final generation = ++_generation;
    state = state.toSwrLoading();
    final future = () async {
      try {
        final gateway = await ref.read(thuKitFinanceGatewayProvider.future);
        if (!ref.mounted || generation != _generation) return;
        final result = await gateway.bankPaymentLedger(ledger: ledger);
        if (ref.mounted && generation == _generation) {
          state = AsyncData(result);
        }
      } on Object catch (error, stack) {
        if (ref.mounted && generation == _generation) {
          state = state.toSwrError(error, stack);
        }
      } finally {
        if (generation == _generation) {
          _activeRequest = null;
        }
      }
    }();
    _activeRequest = future;
    return future;
  }
}

/// Combined snapshot across both `银行代发` (`BankLedger.main`) and
/// `基金会代发` (`BankLedger.foundation`) so the glance card and detail view
/// reflect the complete disbursement dataset.
class BankCombinedLedgerSnapshot {
  const BankCombinedLedgerSnapshot({
    this.main,
    this.foundation,
  });

  final ReadResult<bank_sdk.BankPaymentLedger>? main;
  final ReadResult<bank_sdk.BankPaymentLedger>? foundation;

  int get mainCount => main?.data.receiptCount.toInt() ?? 0;

  int get foundationCount => foundation?.data.receiptCount.toInt() ?? 0;

  int get totalReceiptCount => mainCount + foundationCount;

  int get totalMonthCount {
    final months = <String>{
      if (main != null) ...main!.data.months.map((m) => m.month),
      if (foundation != null) ...foundation!.data.months.map((m) => m.month),
    };
    return months.length;
  }

  BigInt? get totalActualCents {
    var sum = BigInt.zero;
    var hasAmount = false;
    for (final result in [?main, ?foundation]) {
      for (final month in result.data.months) {
        for (final receipt in month.receipts) {
          final cents = receipt.actualCents ?? receipt.totalCents;
          if (cents != null) {
            sum += cents;
            hasAmount = true;
          }
        }
      }
    }
    return hasAmount ? sum : null;
  }

  ({String ledgerLabel, String month, bank_sdk.BankReceipt receipt})?
  get latestDisbursement {
    ({String ledgerLabel, String month, bank_sdk.BankReceipt receipt})? best;
    String bestSortKey = '';

    void scan(
      ReadResult<bank_sdk.BankPaymentLedger>? result,
      String ledgerLabel,
    ) {
      if (result == null) return;
      for (final section in result.data.months) {
        for (final receipt in section.receipts) {
          final timeKey = receipt.time.trim();
          final monthKey = section.month.trim();
          final sortKey = timeKey.isNotEmpty ? timeKey : monthKey;
          if (best == null || sortKey.compareTo(bestSortKey) > 0) {
            best = (
              ledgerLabel: ledgerLabel,
              month: monthKey,
              receipt: receipt,
            );
            bestSortKey = sortKey;
          }
        }
      }
    }

    scan(main, '银行代发');
    scan(foundation, '基金会代发');
    return best;
  }

  ({BigInt monthCents, BigInt yearCents, int monthCount, int yearCount})
  summarizeByPeriod({DateTime? now}) {
    final refDate = now ?? campusWallTime(DateTime.now());
    var monthCents = BigInt.zero;
    var yearCents = BigInt.zero;
    var monthCount = 0;
    var yearCount = 0;
    for (final result in [?main, ?foundation]) {
      for (final section in result.data.months) {
        for (final receipt in section.receipts) {
          final cents = receipt.actualCents ?? receipt.totalCents;
          if (cents == null) continue;
          final ym =
              parseFinanceYearMonth(receipt.time) ??
              parseFinanceYearMonth(section.month);
          if (ym == null) continue;
          if (ym.year == refDate.year) {
            yearCents += cents;
            yearCount++;
            if (ym.month == refDate.month) {
              monthCents += cents;
              monthCount++;
            }
          }
        }
      }
    }
    return (
      monthCents: monthCents,
      yearCents: yearCents,
      monthCount: monthCount,
      yearCount: yearCount,
    );
  }

  ReadMetadata? get metadata => main?.metadata ?? foundation?.metadata;
}

/// Shared Riverpod provider loading both `银行代发` and `基金会代发` ledgers
/// through [thuKitFinanceGatewayProvider].
final bankCombinedLedgerProvider =
    AsyncNotifierProvider.autoDispose<
      BankCombinedLedgerController,
      BankCombinedLedgerSnapshot
    >(BankCombinedLedgerController.new, retry: (_, _) => null);

class BankCombinedLedgerController
    extends AsyncNotifier<BankCombinedLedgerSnapshot> {
  Future<void>? _activeRequest;
  int _generation = 0;

  @override
  Future<BankCombinedLedgerSnapshot> build() async {
    final generation = ++_generation;
    _activeRequest = null;
    var lastResetGen = ServiceDataSyncBus.instance.resetGeneration;
    void handleSync() {
      if (!ref.mounted || generation != _generation) return;
      final nextResetGen = ServiceDataSyncBus.instance.resetGeneration;
      if (nextResetGen == lastResetGen) return;
      lastResetGen = nextResetGen;
      ref.invalidateSelf();
    }

    ServiceDataSyncBus.instance.addListener(handleSync);
    ref.onDispose(() {
      _generation++;
      ServiceDataSyncBus.instance.removeListener(handleSync);
    });

    final gateway = await ref.watch(thuKitFinanceGatewayProvider.future);
    final snapshot = await _fetchBoth(gateway);
    if (!ref.mounted || generation != _generation) {
      throw StateError('银行与基金会代发读取状态已变化');
    }
    return snapshot;
  }

  Future<void> refresh() {
    if (_activeRequest != null) return _activeRequest!;
    if (state.isLoading) return Future<void>.value();
    final generation = ++_generation;
    state = state.toSwrLoading();
    final future = () async {
      try {
        final gateway = await ref.read(thuKitFinanceGatewayProvider.future);
        if (!ref.mounted || generation != _generation) return;
        final snapshot = await _fetchBoth(gateway);
        if (ref.mounted && generation == _generation) {
          state = AsyncData(snapshot);
        }
      } on Object catch (error, stack) {
        if (ref.mounted && generation == _generation) {
          state = state.toSwrError(error, stack);
        }
      } finally {
        if (generation == _generation) {
          _activeRequest = null;
        }
      }
    }();
    _activeRequest = future;
    return future;
  }

  Future<BankCombinedLedgerSnapshot> _fetchBoth(FinanceGateway gateway) async {
    Object? mainError;
    Object? foundationError;
    final results = await Future.wait<ReadResult<bank_sdk.BankPaymentLedger>?>([
      gateway
          .bankPaymentLedger(ledger: bank_sdk.BankLedger.main)
          .then<ReadResult<bank_sdk.BankPaymentLedger>?>(
            (value) => value,
            onError: (Object error) {
              mainError = error;
              return null;
            },
          ),
      gateway
          .bankPaymentLedger(ledger: bank_sdk.BankLedger.foundation)
          .then<ReadResult<bank_sdk.BankPaymentLedger>?>(
            (value) => value,
            onError: (Object error) {
              foundationError = error;
              return null;
            },
          ),
    ]);
    final main = results[0];
    final foundation = results[1];
    if (main == null && foundation == null) {
      throw mainError ?? foundationError ?? StateError('无法加载代发记录');
    }
    return BankCombinedLedgerSnapshot(main: main, foundation: foundation);
  }
}

/// Issued electronic invoices list (电子发票列表) and document detail loader.
final invoiceListProvider =
    AsyncNotifierProvider.autoDispose<
      InvoiceListController,
      ReadResult<invoice_sdk.InvoicePage>
    >(InvoiceListController.new, retry: (_, _) => null);

class InvoiceListController
    extends AsyncNotifier<ReadResult<invoice_sdk.InvoicePage>> {
  Future<void>? _activeRequest;
  int _generation = 0;
  int _page = 1;

  int get currentPage => _page;

  @override
  Future<ReadResult<invoice_sdk.InvoicePage>> build() async {
    final generation = ++_generation;
    _activeRequest = null;
    var lastResetGen = ServiceDataSyncBus.instance.resetGeneration;
    void handleSync() {
      if (!ref.mounted || generation != _generation) return;
      final nextResetGen = ServiceDataSyncBus.instance.resetGeneration;
      if (nextResetGen == lastResetGen) return;
      lastResetGen = nextResetGen;
      ref.invalidateSelf();
    }

    ServiceDataSyncBus.instance.addListener(handleSync);
    ref.onDispose(() {
      _generation++;
      ServiceDataSyncBus.instance.removeListener(handleSync);
    });

    final gateway = await ref.watch(thuKitFinanceGatewayProvider.future);
    final result = await gateway.invoiceList(page: _page);
    if (!ref.mounted || generation != _generation) {
      throw StateError('电子发票读取状态已变化');
    }
    return result;
  }

  Future<void> refresh() {
    if (_activeRequest != null) return _activeRequest!;
    if (state.isLoading) return Future<void>.value();
    return _reload(_page);
  }

  Future<void> loadPage(int page) {
    final bounded = page.clamp(1, invoice_sdk.InvoiceClient.maxPage);
    _page = bounded;
    return _reload(bounded);
  }

  Future<ReadResult<invoice_sdk.InvoiceDocument>> loadDocument({
    required String referenceId,
  }) async {
    final gateway = await ref.read(thuKitFinanceGatewayProvider.future);
    return gateway.invoiceDocument(referenceId: referenceId);
  }

  Future<void> _reload(int page) {
    final generation = ++_generation;
    state = state.toSwrLoading();
    final future = () async {
      try {
        final gateway = await ref.read(thuKitFinanceGatewayProvider.future);
        if (!ref.mounted || generation != _generation) return;
        final result = await gateway.invoiceList(page: page);
        if (ref.mounted && generation == _generation) {
          state = AsyncData(result);
        }
      } on Object catch (error, stack) {
        if (ref.mounted && generation == _generation) {
          state = state.toSwrError(error, stack);
        }
      } finally {
        if (generation == _generation) {
          _activeRequest = null;
        }
      }
    }();
    _activeRequest = future;
    return future;
  }
}

/// Direct electronic-invoice PDF document fetcher backed by
/// `package:thukit/invoice.dart` ([invoice_sdk.InvoiceClient.document]).
abstract interface class ThuKitInvoiceDocumentFetcher {
  Future<ReadResult<invoice_sdk.InvoiceDocument>> document({
    required String referenceId,
  });

  Future<invoice_sdk.InvoiceDocumentDownload> downloadDocument({
    required String referenceId,
    required String savePath,
  });
}

/// Adapts [invoice_sdk.InvoiceClient] to [ThuKitInvoiceDocumentFetcher].
final class ClientInvoiceDocumentFetcher
    implements ThuKitInvoiceDocumentFetcher {
  const ClientInvoiceDocumentFetcher(this._invoice);

  final invoice_sdk.InvoiceClient _invoice;

  @override
  Future<ReadResult<invoice_sdk.InvoiceDocument>> document({
    required String referenceId,
  }) => ThuKitFailure.guard(
    () => _invoice.document(referenceId: referenceId),
  );

  @override
  Future<invoice_sdk.InvoiceDocumentDownload> downloadDocument({
    required String referenceId,
    required String savePath,
  }) => ThuKitFailure.guard(
    () => _invoice.downloadDocument(
      referenceId: referenceId,
      savePath: savePath,
    ),
  );
}

/// App-scope electronic-invoice PDF document fetcher backed by
/// [thuKitClientProvider].
final thuKitInvoiceDocumentFetcherProvider =
    FutureProvider<ThuKitInvoiceDocumentFetcher>((ref) async {
      final client = await ref.watch(thuKitClientProvider.future);
      return ClientInvoiceDocumentFetcher(client.invoice);
    });

// ---------------------------------------------------------------------------
// Extended Read-Only Bank / Finance Queries (thukit BankClient wave-3 APIs)
// ---------------------------------------------------------------------------

/// Masks a bank card or account number so only a short prefix and suffix remain
/// visible. Already-masked strings containing `*` are preserved verbatim.
String maskSensitiveBankAccount(String raw) {
  final trimmed = raw.trim();
  if (trimmed.isEmpty) return '';
  if (trimmed.contains('*')) return trimmed;
  final compact = trimmed.replaceAll(RegExp(r'[\s\-]'), '');
  if (compact.length <= 4) {
    return '*' * compact.length;
  }
  if (compact.length <= 8) {
    return '${compact.substring(0, 2)}${'*' * (compact.length - 4)}${compact.substring(compact.length - 2)}';
  }
  return '${compact.substring(0, 4)}${'*' * (compact.length - 8)}${compact.substring(compact.length - 4)}';
}

/// Read-only gateway for the 5 extended `ThuKitClient.bank` finance queries.
///
/// Strictly read-only: never exposes any payment, transfer, or bank-binding
/// write operations.
abstract interface class ThuKitBankExtendedGateway {
  /// 交费信息查询 (`BankClient.tuitionPaymentInfo`).
  Future<Map<String, dynamic>> tuitionPaymentInfo();

  /// 绑定银行账号查询，脱敏展示 (`BankClient.bankAccountInfo`).
  Future<Map<String, dynamic>> bankAccountInfo();

  /// 住宿费账单查询 (`BankClient.dormFeeInfo`).
  Future<Map<String, dynamic>> dormFeeInfo();

  /// 研究生收入明细汇总 (`BankClient.graduateIncomeSummary`).
  Future<Map<String, dynamic>> graduateIncomeSummary();

  /// 财务信息综合查询 (`BankClient.financeComprehensiveSummary`).
  Future<Map<String, dynamic>> financeComprehensiveSummary();
}

/// Live adapter delegating all 5 extended read-only finance queries to
/// [bank_sdk.BankClient].
final class ClientBankExtendedGateway implements ThuKitBankExtendedGateway {
  const ClientBankExtendedGateway(this._bank);

  final bank_sdk.BankClient _bank;

  @override
  Future<Map<String, dynamic>> tuitionPaymentInfo() =>
      ThuKitFailure.guard(_bank.tuitionPaymentInfo);

  @override
  Future<Map<String, dynamic>> bankAccountInfo() =>
      ThuKitFailure.guard(_bank.bankAccountInfo);

  @override
  Future<Map<String, dynamic>> dormFeeInfo() =>
      ThuKitFailure.guard(_bank.dormFeeInfo);

  @override
  Future<Map<String, dynamic>> graduateIncomeSummary() =>
      ThuKitFailure.guard(_bank.graduateIncomeSummary);

  @override
  Future<Map<String, dynamic>> financeComprehensiveSummary() =>
      ThuKitFailure.guard(_bank.financeComprehensiveSummary);
}

/// App-scope read-only extended bank finance gateway backed by
/// [thuKitClientProvider].
final thuKitBankExtendedGatewayProvider =
    FutureProvider<ThuKitBankExtendedGateway>((ref) async {
      final client = await ref.watch(thuKitClientProvider.future);
      return ClientBankExtendedGateway(client.bank);
    });

abstract class _BankExtendedMapController
    extends AsyncNotifier<Map<String, dynamic>> {
  Future<void>? _activeRequest;
  int _generation = 0;

  Future<Map<String, dynamic>> fetchFrom(ThuKitBankExtendedGateway gateway);

  @override
  Future<Map<String, dynamic>> build() async {
    final generation = ++_generation;
    _activeRequest = null;
    var lastResetGen = ServiceDataSyncBus.instance.resetGeneration;
    void handleSync() {
      if (!ref.mounted || generation != _generation) return;
      final nextResetGen = ServiceDataSyncBus.instance.resetGeneration;
      if (nextResetGen == lastResetGen) return;
      lastResetGen = nextResetGen;
      ref.invalidateSelf();
    }

    ServiceDataSyncBus.instance.addListener(handleSync);
    ref.onDispose(() {
      _generation++;
      ServiceDataSyncBus.instance.removeListener(handleSync);
    });
    final gateway = await ref.watch(thuKitBankExtendedGatewayProvider.future);
    final result = await fetchFrom(gateway);
    if (!ref.mounted || generation != _generation) {
      throw StateError('财务信息读取状态已变化');
    }
    return result;
  }

  Future<void> refresh() {
    if (_activeRequest != null) return _activeRequest!;
    if (state.isLoading) return Future<void>.value();
    final generation = _generation;
    state = state.toSwrLoading();
    final future = () async {
      try {
        final gateway = await ref.read(
          thuKitBankExtendedGatewayProvider.future,
        );
        if (!ref.mounted || generation != _generation) return;
        final result = await fetchFrom(gateway);
        if (ref.mounted && generation == _generation) {
          state = AsyncData(result);
        }
      } on Object catch (error, stack) {
        if (ref.mounted && generation == _generation) {
          state = state.toSwrError(error, stack);
        }
      } finally {
        if (generation == _generation) {
          _activeRequest = null;
        }
      }
    }();
    _activeRequest = future;
    return future;
  }
}

/// Riverpod provider for `交费信息查询` (`BankClient.tuitionPaymentInfo`).
final tuitionPaymentInfoProvider =
    AsyncNotifierProvider.autoDispose<
      TuitionPaymentInfoController,
      Map<String, dynamic>
    >(TuitionPaymentInfoController.new, retry: (_, _) => null);

class TuitionPaymentInfoController extends _BankExtendedMapController {
  @override
  Future<Map<String, dynamic>> fetchFrom(ThuKitBankExtendedGateway gateway) =>
      gateway.tuitionPaymentInfo();
}

/// Riverpod provider for `绑定银行账号` (`BankClient.bankAccountInfo`).
final bankAccountInfoProvider =
    AsyncNotifierProvider.autoDispose<
      BankAccountInfoController,
      Map<String, dynamic>
    >(BankAccountInfoController.new, retry: (_, _) => null);

class BankAccountInfoController extends _BankExtendedMapController {
  @override
  Future<Map<String, dynamic>> fetchFrom(ThuKitBankExtendedGateway gateway) =>
      gateway.bankAccountInfo();
}

/// Riverpod provider for `住宿费账单` (`BankClient.dormFeeInfo`).
final dormFeeInfoProvider =
    AsyncNotifierProvider.autoDispose<
      DormFeeInfoController,
      Map<String, dynamic>
    >(DormFeeInfoController.new, retry: (_, _) => null);

class DormFeeInfoController extends _BankExtendedMapController {
  @override
  Future<Map<String, dynamic>> fetchFrom(ThuKitBankExtendedGateway gateway) =>
      gateway.dormFeeInfo();
}

/// Riverpod provider for `研究生收入明细汇总` (`BankClient.graduateIncomeSummary`).
final graduateIncomeSummaryProvider =
    AsyncNotifierProvider.autoDispose<
      GraduateIncomeSummaryController,
      Map<String, dynamic>
    >(GraduateIncomeSummaryController.new, retry: (_, _) => null);

class GraduateIncomeSummaryController extends _BankExtendedMapController {
  @override
  Future<Map<String, dynamic>> fetchFrom(ThuKitBankExtendedGateway gateway) =>
      gateway.graduateIncomeSummary();
}

/// Riverpod provider for `财务信息综合查询` (`BankClient.financeComprehensiveSummary`).
final financeComprehensiveSummaryProvider =
    AsyncNotifierProvider.autoDispose<
      FinanceComprehensiveSummaryController,
      Map<String, dynamic>
    >(FinanceComprehensiveSummaryController.new, retry: (_, _) => null);

class FinanceComprehensiveSummaryController extends _BankExtendedMapController {
  @override
  Future<Map<String, dynamic>> fetchFrom(ThuKitBankExtendedGateway gateway) =>
      gateway.financeComprehensiveSummary();
}
