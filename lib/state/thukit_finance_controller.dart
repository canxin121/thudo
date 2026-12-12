import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:thukit/bank.dart' as bank_sdk;
import 'package:thukit/core.dart' show ThuKitClient;
import 'package:thukit/invoice.dart' as invoice_sdk;
import 'package:thukit/read.dart' show ReadResult;

import '../data/thukit_failure.dart';
import 'thukit_client_provider.dart';

/// Gateway for graduate income statements, bank payroll ledgers, and issued
/// electronic invoices backed by the shared [ThuKitClient].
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
/// [ThuKitClient.invoice], guarding SDK exceptions into [ThuKitFailure].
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
String formatFinanceDateParam(DateTime date) {
  final year = date.year.toString().padLeft(4, '0');
  final month = date.month.toString().padLeft(2, '0');
  final day = date.day.toString().padLeft(2, '0');
  return '$year$month$day';
}

/// Maps structured SDK failures from finance reads to user-facing Chinese text.
String financeFailureMessage(Object error) => switch (error) {
  ThuKitFailure failure => thuKitErrorMessage(failure),
  _ => '财务信息读取失败，请稍后重试',
};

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
    state = const AsyncLoading();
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
    state = const AsyncLoading();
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
    state = const AsyncLoading();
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
