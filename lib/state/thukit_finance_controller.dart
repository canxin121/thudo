import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'swr_async_value.dart';
import 'package:thukit/bank.dart' as bank_sdk;
import 'package:thukit/core.dart' show ThuKitException;
import 'package:thukit/invoice.dart' as invoice_sdk;
import 'package:thukit/read.dart'
    show CacheFreshness, ReadCoverage, ReadMetadata, ReadResult, ReadSource;

import '../data/campus_native_bridge.dart';
import '../data/campus_runtime.dart';
import '../data/thukit_failure.dart';
import 'campus_auth_controller.dart';
import 'thukit_client_provider.dart';

/// Gateway for graduate income statements, bank payroll ledgers, and issued
/// electronic invoices backed by the single authenticated `CampusRuntime`.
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

/// Live implementation delegating to [ExtraCampusModulesRuntimeGateway] on the
/// app's single authenticated `CampusRuntime` session.
class RuntimeFinanceGateway implements FinanceGateway {
  RuntimeFinanceGateway(this._runtime);

  final ExtraCampusModulesRuntimeGateway _runtime;
  int _invoiceGeneration = 0;
  final Map<String, InvoiceRef> _invoiceRefs = {};

  @override
  Future<ReadResult<bank_sdk.GraduateIncomePage>> graduateIncome({
    required String begin,
    required String end,
  }) => _guardFinanceRuntime('bank', () async {
    final dto = await _runtime.loadGraduateIncomeResult(begin: begin, end: end);
    return ReadResult(
      data: bank_sdk.GraduateIncomePage(
        total: dto.total,
        records: dto.records
            .map(
              (record) => bank_sdk.GraduateIncomeRecord(
                id: record.id,
                year: record.year,
                month: record.month,
                date: record.date,
                yearMonth: record.yearMonth,
                name: record.name,
                department: record.department,
                beforeTaxCents: _optionalPlatformInt64ToBigInt(
                  record.beforeTaxCents,
                ),
                afterTaxCents: _optionalPlatformInt64ToBigInt(
                  record.afterTaxCents,
                ),
                taxCents: _optionalPlatformInt64ToBigInt(record.taxCents),
              ),
            )
            .toList(growable: false),
      ),
      metadata: _financeReadMetadata(
        generatedAt: dto.generatedAt,
        source: dto.source,
        status: dto.status,
      ),
    );
  });

  @override
  Future<ReadResult<bank_sdk.BankPaymentLedger>> bankPaymentLedger({
    required bank_sdk.BankLedger ledger,
  }) => _guardFinanceRuntime('bank', () async {
    final runtimeLedger = ledger == bank_sdk.BankLedger.main
        ? BankLedger.main
        : BankLedger.foundation;
    final dto = await _runtime.loadBankPaymentLedgerResult(
      ledger: runtimeLedger,
    );
    return ReadResult(
      data: bank_sdk.BankPaymentLedger(
        receiptCount: BigInt.from(dto.receiptCount),
        months: dto.months
            .map(
              (month) => bank_sdk.BankReceiptMonth(
                month: month.month,
                receipts: month.receipts
                    .map(
                      (receipt) => bank_sdk.BankReceipt(
                        department: receipt.department,
                        project: receipt.project,
                        usage: receipt.usage,
                        description: receipt.description,
                        bank: receipt.bank,
                        time: receipt.time,
                        totalCents: _optionalPlatformInt64ToBigInt(
                          receipt.totalCents,
                        ),
                        deductionCents: _optionalPlatformInt64ToBigInt(
                          receipt.deductionCents,
                        ),
                        actualCents: _optionalPlatformInt64ToBigInt(
                          receipt.actualCents,
                        ),
                        depositCents: _optionalPlatformInt64ToBigInt(
                          receipt.depositCents,
                        ),
                        cashCents: _optionalPlatformInt64ToBigInt(
                          receipt.cashCents,
                        ),
                      ),
                    )
                    .toList(growable: false),
              ),
            )
            .toList(growable: false),
      ),
      metadata: _financeReadMetadata(
        generatedAt: dto.generatedAt,
        source: dto.source,
        status: dto.status,
      ),
    );
  });

  @override
  Future<ReadResult<invoice_sdk.InvoicePage>> invoiceList({
    required int page,
  }) => _guardFinanceRuntime('invoice', () async {
    final dto = await _runtime.loadInvoiceListResult(page: page);
    final generation = ++_invoiceGeneration;
    _invoiceRefs.clear();
    final records = <invoice_sdk.InvoiceRecord>[];
    for (var i = 0; i < dto.records.length; i++) {
      final item = dto.records[i];
      final refId = 'invoice:$generation:$i';
      _invoiceRefs[refId] = item.reference;
      records.add(
        invoice_sdk.InvoiceRecord(
          businessNo: item.businessNo,
          title: item.title,
          issuerDepartment: item.issuerDepartment,
          paymentItem: item.paymentItem,
          invoiceNo: item.invoiceNo,
          issuedOn: item.issuedOn,
          note: item.note,
          kind: item.kind,
          reimbursable: item.reimbursable,
          redLetter: item.redLetter,
          billAmountCents: _platformInt64ToBigInt(item.billAmountCents),
          invoiceAmountCents: _platformInt64ToBigInt(item.invoiceAmountCents),
          taxAmountCents: _platformInt64ToBigInt(item.taxAmountCents),
          referenceId: refId,
        ),
      );
    }
    return ReadResult(
      data: invoice_sdk.InvoicePage(total: dto.total, records: records),
      metadata: _financeReadMetadata(
        generatedAt: dto.generatedAt,
        source: dto.source,
        status: dto.status,
      ),
    );
  });

  @override
  Future<ReadResult<invoice_sdk.InvoiceDocument>> invoiceDocument({
    required String referenceId,
  }) => _guardFinanceRuntime('invoice', () async {
    final reference = _invoiceRefs[referenceId];
    if (reference == null) {
      throw const ThuKitFailure(service: 'invoice', code: 'context_mismatch');
    }
    final dto = await _runtime.loadInvoiceDocumentResult(reference: reference);
    return ReadResult(
      data: invoice_sdk.InvoiceDocument(bytes: dto.bytes),
      metadata: _financeReadMetadata(
        generatedAt: dto.generatedAt,
        source: dto.source,
        status: dto.status,
      ),
    );
  });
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
String formatFinanceDateParam(DateTime date) {
  final year = date.year.toString().padLeft(4, '0');
  final month = date.month.toString().padLeft(2, '0');
  final day = date.day.toString().padLeft(2, '0');
  return '$year$month$day';
}

/// Maps structured SDK failures from finance reads to user-facing Chinese text.
String financeFailureMessage(Object error) {
  if (error is CampusNativeBridgeException) {
    return CampusNativeBridgeException.message;
  }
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
  final runtimeMsg = runtimeErrorMessage(error);
  if (runtimeMsg != '请求未完成，原因尚未确认，请重试') {
    return runtimeMsg;
  }
  return '财务信息读取失败，请稍后重试';
}

/// App-scoped finance gateway backed by the single authenticated
/// [campusRuntimeProvider].
final thuKitFinanceGatewayProvider = FutureProvider<FinanceGateway>((
  ref,
) async {
  final runtime = await ref.watch(campusRuntimeProvider.future);
  if (runtime case final ExtraCampusModulesRuntimeGateway extra) {
    return RuntimeFinanceGateway(extra);
  }
  throw const ThuKitFailure(service: 'bank', code: 'unsupported');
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
    ref.onDispose(() => _generation++);

    final now = DateTime.now();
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
          state = AsyncError(error, stack);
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

/// Bank payroll / payment ledger (银行缴费流水 / 银行代发).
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
    ref.onDispose(() => _generation++);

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
          state = AsyncError(error, stack);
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
    ref.onDispose(() => _generation++);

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
          state = AsyncError(error, stack);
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

BigInt _platformInt64ToBigInt(Object value) =>
    value is BigInt ? value : BigInt.from(value as int);

BigInt? _optionalPlatformInt64ToBigInt(Object? value) =>
    value == null ? null : _platformInt64ToBigInt(value);

ReadMetadata _financeReadMetadata({
  required String generatedAt,
  required String source,
  required String status,
}) {
  return ReadMetadata(
    source: switch (source) {
      'live' => ReadSource.live,
      'cache' => ReadSource.persistentCache,
      _ => ReadSource.unknown,
    },
    freshness: switch ((source, status)) {
      ('live', _) => CacheFreshness.notApplicable,
      ('cache', 'ready') => CacheFreshness.fresh,
      ('cache', 'stale') => CacheFreshness.stale,
      _ => CacheFreshness.unknown,
    },
    observedAt:
        DateTime.tryParse(generatedAt)?.toUtc() ?? DateTime.now().toUtc(),
    coverage: switch (status) {
      'ready' || 'stale' => ReadCoverage.complete,
      'partial' => ReadCoverage.partialCompletionUnconfirmed,
      _ => ReadCoverage.unknown,
    },
  );
}

Future<T> _guardFinanceRuntime<T>(
  String service,
  Future<T> Function() operation,
) async {
  try {
    return await operation();
  } on ThuKitFailure {
    rethrow;
  } on ThuKitException catch (error) {
    throw ThuKitFailure.fromSdk(error);
  } on CampusNativeBridgeException {
    rethrow;
  } on Object catch (error) {
    throw _mapFinanceRuntimeError(service, error);
  }
}

ThuKitFailure _mapFinanceRuntimeError(String service, Object error) {
  final message = error.toString();
  final diagnostic = RegExp(r'（([a-z0-9_]+)）').firstMatch(message)?.group(1);
  if (diagnostic != null) {
    final mapped = switch (diagnostic) {
      'graduate_income_auth_required' ||
      'bank_auth_required' ||
      'invoice_auth_required' => 'session_expired',
      'graduate_income_config' ||
      'graduate_income_range' ||
      'bank_config' ||
      'invoice_config' => 'invalid_input',
      'graduate_income_network' ||
      'bank_network' ||
      'invoice_network' => 'network_unavailable',
      'graduate_income_origin' ||
      'graduate_income_path' ||
      'bank_origin' ||
      'bank_path' ||
      'invoice_origin' ||
      'invoice_path' => 'redirect_refused',
      'graduate_income_http' ||
      'bank_http' ||
      'invoice_http' => 'service_unavailable',
      'graduate_income_size' || 'bank_size' => 'incomplete_result',
      'bank_years_empty' ||
      'bank_months_empty' ||
      'invoice_reference' ||
      'invoice_size' => 'not_available',
      _ => 'invalid_response',
    };
    return ThuKitFailure(service: service, code: mapped);
  }
  if (message.contains('请先完成统一认证') ||
      message.contains('服务会话未建立') ||
      message.contains('服务会话尚未建立')) {
    return ThuKitFailure(service: service, code: 'session_required');
  }
  if (message.contains('需要交互认证') || message.contains('需要二次认证')) {
    return ThuKitFailure(service: service, code: 'interaction_required');
  }
  if (message.contains('会话已过期') ||
      message.contains('会话已失效') ||
      message.contains('凭证已失效') ||
      message.contains('需要重新完成统一认证') ||
      message.contains('已过期')) {
    return ThuKitFailure(service: service, code: 'session_expired');
  }
  if (message.contains('请求过于频繁') || message.contains('429')) {
    return ThuKitFailure(service: service, code: 'rate_limited');
  }
  if (message.contains('网络连接失败') || message.contains('连接暂时不可用')) {
    return ThuKitFailure(service: service, code: 'network_unavailable');
  }
  return ThuKitFailure(service: service, code: 'service_unavailable');
}

/// Direct electronic-invoice PDF document fetcher backed by
/// `package:thukit/invoice.dart` ([invoice_sdk.InvoiceClient.document]).
abstract interface class ThuKitInvoiceDocumentFetcher {
  Future<ReadResult<invoice_sdk.InvoiceDocument>> document({
    required String referenceId,
  });
}

/// Adapts [invoice_sdk.InvoiceClient.document] to [ThuKitInvoiceDocumentFetcher].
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

/// Read-only gateway for the 7 extended `ThuKitClient.bank` finance queries.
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

  /// 助学金查询 (`BankClient.stipendAidQuery`).
  Future<Map<String, dynamic>> stipendAidQuery();

  /// 研究生收入明细汇总 (`BankClient.graduateIncomeSummary`).
  Future<Map<String, dynamic>> graduateIncomeSummary();

  /// 学生医疗保险信息 (`BankClient.medicalInsuranceInfo`).
  Future<Map<String, dynamic>> medicalInsuranceInfo();

  /// 财务信息综合查询 (`BankClient.financeComprehensiveSummary`).
  Future<Map<String, dynamic>> financeComprehensiveSummary();
}

/// Live adapter delegating all 7 extended read-only finance queries to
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
  Future<Map<String, dynamic>> stipendAidQuery() =>
      ThuKitFailure.guard(_bank.stipendAidQuery);

  @override
  Future<Map<String, dynamic>> graduateIncomeSummary() =>
      ThuKitFailure.guard(_bank.graduateIncomeSummary);

  @override
  Future<Map<String, dynamic>> medicalInsuranceInfo() =>
      ThuKitFailure.guard(_bank.medicalInsuranceInfo);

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

  Future<Map<String, dynamic>> fetchFrom(ThuKitBankExtendedGateway gateway);

  @override
  Future<Map<String, dynamic>> build() async {
    final gateway = await ref.watch(thuKitBankExtendedGatewayProvider.future);
    return fetchFrom(gateway);
  }

  Future<void> refresh() {
    if (_activeRequest != null) return _activeRequest!;
    if (state.isLoading) return Future<void>.value();
    final future = () async {
      state = state.toSwrLoading();
      state = await AsyncValue.guard(() async {
        final gateway = await ref.read(
          thuKitBankExtendedGatewayProvider.future,
        );
        return fetchFrom(gateway);
      });
    }();
    _activeRequest = future;
    return future.whenComplete(() {
      if (identical(_activeRequest, future)) {
        _activeRequest = null;
      }
    });
  }
}

/// Riverpod provider for `交费信息查询` (`BankClient.tuitionPaymentInfo`).
final tuitionPaymentInfoProvider =
    AsyncNotifierProvider<TuitionPaymentInfoController, Map<String, dynamic>>(
      TuitionPaymentInfoController.new,
    );

class TuitionPaymentInfoController extends _BankExtendedMapController {
  @override
  Future<Map<String, dynamic>> fetchFrom(ThuKitBankExtendedGateway gateway) =>
      gateway.tuitionPaymentInfo();
}

/// Riverpod provider for `绑定银行账号` (`BankClient.bankAccountInfo`).
final bankAccountInfoProvider =
    AsyncNotifierProvider<BankAccountInfoController, Map<String, dynamic>>(
      BankAccountInfoController.new,
    );

class BankAccountInfoController extends _BankExtendedMapController {
  @override
  Future<Map<String, dynamic>> fetchFrom(ThuKitBankExtendedGateway gateway) =>
      gateway.bankAccountInfo();
}

/// Riverpod provider for `住宿费账单` (`BankClient.dormFeeInfo`).
final dormFeeInfoProvider =
    AsyncNotifierProvider<DormFeeInfoController, Map<String, dynamic>>(
      DormFeeInfoController.new,
    );

class DormFeeInfoController extends _BankExtendedMapController {
  @override
  Future<Map<String, dynamic>> fetchFrom(ThuKitBankExtendedGateway gateway) =>
      gateway.dormFeeInfo();
}

/// Riverpod provider for `助学金查询` (`BankClient.stipendAidQuery`).
final stipendAidQueryProvider =
    AsyncNotifierProvider<StipendAidQueryController, Map<String, dynamic>>(
      StipendAidQueryController.new,
    );

class StipendAidQueryController extends _BankExtendedMapController {
  @override
  Future<Map<String, dynamic>> fetchFrom(ThuKitBankExtendedGateway gateway) =>
      gateway.stipendAidQuery();
}

/// Riverpod provider for `研究生收入明细汇总` (`BankClient.graduateIncomeSummary`).
final graduateIncomeSummaryProvider =
    AsyncNotifierProvider<GraduateIncomeSummaryController, Map<String, dynamic>>(
      GraduateIncomeSummaryController.new,
    );

class GraduateIncomeSummaryController extends _BankExtendedMapController {
  @override
  Future<Map<String, dynamic>> fetchFrom(ThuKitBankExtendedGateway gateway) =>
      gateway.graduateIncomeSummary();
}

/// Riverpod provider for `学生医疗保险` (`BankClient.medicalInsuranceInfo`).
final medicalInsuranceInfoProvider =
    AsyncNotifierProvider<MedicalInsuranceInfoController, Map<String, dynamic>>(
      MedicalInsuranceInfoController.new,
    );

class MedicalInsuranceInfoController extends _BankExtendedMapController {
  @override
  Future<Map<String, dynamic>> fetchFrom(ThuKitBankExtendedGateway gateway) =>
      gateway.medicalInsuranceInfo();
}

/// Riverpod provider for `财务信息综合查询` (`BankClient.financeComprehensiveSummary`).
final financeComprehensiveSummaryProvider =
    AsyncNotifierProvider<
      FinanceComprehensiveSummaryController,
      Map<String, dynamic>
    >(FinanceComprehensiveSummaryController.new);

class FinanceComprehensiveSummaryController extends _BankExtendedMapController {
  @override
  Future<Map<String, dynamic>> fetchFrom(ThuKitBankExtendedGateway gateway) =>
      gateway.financeComprehensiveSummary();
}
