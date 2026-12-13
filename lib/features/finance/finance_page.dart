import 'dart:io';
import 'dart:math' as math;

import 'package:file_selector/file_selector.dart';
import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:thukit/bank.dart' as bank_sdk;
import 'package:thukit/invoice.dart' as invoice_sdk;
import 'package:thukit/read.dart' show ReadResult;

import '../../core/core.dart' hide ThudoColors;
import '../../data/campus_runtime.dart';
import '../../state/campus_auth_controller.dart';
import '../../state/thukit_finance_controller.dart';
import '../learn_files/learn_course_files_dialog.dart'
    show openSavedLearnFileOnDesktop;
import '../overview/overview_theme.dart';

const _tabularFigures = <FontFeature>[FontFeature.tabularFigures()];

/// Standalone page for graduate income statements (`研究生补助`) with no
/// bundled category wrapper or [TabBar].
class GraduateIncomePage extends ConsumerWidget {
  const GraduateIncomePage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return ThudoPageScaffold(
      title: const Text('研究生补助'),
      actions: [
        ThudoIconButton(
          tooltip: '刷新研究生补助',
          onPressed: () => ref.read(graduateIncomeProvider.notifier).refresh(),
          icon: const Icon(Icons.refresh_rounded),
        ),
      ],
      child: const Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _FinanceQuickActionsBar(),
          Expanded(child: _GraduateIncomeTab()),
        ],
      ),
    );
  }
}

/// Standalone page for bank payroll and payment ledgers (`银行缴费流水`) with no
/// bundled category wrapper or [TabBar].
class BankLedgerPage extends ConsumerWidget {
  const BankLedgerPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return ThudoPageScaffold(
      title: const Text('银行缴费流水'),
      actions: [
        ThudoIconButton(
          tooltip: '刷新银行缴费流水',
          onPressed: () =>
              ref.read(bankPaymentLedgerProvider.notifier).refresh(),
          icon: const Icon(Icons.refresh_rounded),
        ),
      ],
      child: const Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _FinanceQuickActionsBar(),
          Expanded(child: _BankLedgerTab()),
        ],
      ),
    );
  }
}

/// Standalone page for issued electronic invoices (`电子发票`) with no bundled
/// category wrapper or [TabBar].
class InvoicesPage extends ConsumerWidget {
  const InvoicesPage({
    super.key,
    this.p3Gateway,
    this.invoiceRefResolver,
    this.savePathPicker,
    this.fileOpener,
  });

  /// Optional P3 gateway override for native invoice PDF downloads in tests.
  final P3CampusRuntimeGateway? p3Gateway;

  /// Optional [InvoiceRef] resolver override for deterministic widget tests.
  final Future<InvoiceRef?> Function(invoice_sdk.InvoiceRecord record)?
  invoiceRefResolver;

  /// Optional save location picker override for deterministic widget tests.
  final Future<String?> Function(String suggestedName)? savePathPicker;

  /// Optional desktop file opener override for deterministic widget tests.
  final Future<bool> Function(String filePath)? fileOpener;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return ThudoPageScaffold(
      title: const Text('电子发票'),
      actions: [
        ThudoIconButton(
          tooltip: '刷新电子发票',
          onPressed: () => ref.read(invoiceListProvider.notifier).refresh(),
          icon: const Icon(Icons.refresh_rounded),
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const _FinanceQuickActionsBar(),
          Expanded(
            child: _InvoiceListTab(
              p3Gateway: p3Gateway,
              invoiceRefResolver: invoiceRefResolver,
              savePathPicker: savePathPicker,
              fileOpener: fileOpener,
            ),
          ),
        ],
      ),
    );
  }
}

class FinancePage extends ConsumerStatefulWidget {
  const FinancePage({
    super.key,
    this.initialTabIndex = 0,
    this.p3Gateway,
    this.invoiceRefResolver,
    this.savePathPicker,
    this.fileOpener,
  });

  final int initialTabIndex;
  final P3CampusRuntimeGateway? p3Gateway;
  final Future<InvoiceRef?> Function(invoice_sdk.InvoiceRecord record)?
  invoiceRefResolver;
  final Future<String?> Function(String suggestedName)? savePathPicker;
  final Future<bool> Function(String filePath)? fileOpener;

  @override
  ConsumerState<FinancePage> createState() => _FinancePageState();
}

class _FinancePageState extends ConsumerState<FinancePage> {
  late int _tabIndex;

  @override
  void initState() {
    super.initState();
    _tabIndex = widget.initialTabIndex.clamp(0, 2).toInt();
  }

  Future<void> _refreshCurrentTab() {
    return switch (_tabIndex) {
      0 => ref.read(graduateIncomeProvider.notifier).refresh(),
      1 => ref.read(bankPaymentLedgerProvider.notifier).refresh(),
      _ => ref.read(invoiceListProvider.notifier).refresh(),
    };
  }

  @override
  Widget build(BuildContext context) {
    return ThudoPageScaffold(
      title: const Text('财务与补助'),
      actions: [
        ThudoIconButton(
          tooltip: '刷新当前页面',
          onPressed: _refreshCurrentTab,
          icon: const Icon(Icons.refresh_rounded),
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const _FinanceQuickActionsBar(),
          Expanded(
            child: ThudoTabs(
              index: _tabIndex,
              onChanged: (index) => setState(() => _tabIndex = index),
              scrollable: true,
              expands: true,
              tabs: [
                const ThudoTabItem(
                  label: '研究生补助',
                  child: _GraduateIncomeTab(),
                ),
                const ThudoTabItem(
                  label: '银行缴费',
                  child: _BankLedgerTab(),
                ),
                ThudoTabItem(
                  label: '电子发票',
                  child: _InvoiceListTab(
                    p3Gateway: widget.p3Gateway,
                    invoiceRefResolver: widget.invoiceRefResolver,
                    savePathPicker: widget.savePathPicker,
                    fileOpener: widget.fileOpener,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _GraduateIncomeTab extends ConsumerWidget {
  const _GraduateIncomeTab();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final asyncResult = ref.watch(graduateIncomeProvider);
    final notifier = ref.read(graduateIncomeProvider.notifier);

    return RefreshIndicator(
      onRefresh: notifier.refresh,
      child: asyncResult.when(
        loading: () => const _FinanceLoadingView(label: '正在读取研究生补助…'),
        error: (error, _) => _FinanceErrorView(
          message: financeFailureMessage(error),
          onRetry: notifier.refresh,
        ),
        data: (result) => _GraduateIncomeBody(
          result: result,
          onRefresh: notifier.refresh,
          onSelectRange: (begin, end) =>
              notifier.setDateRange(begin: begin, end: end),
          currentBegin: notifier.begin,
          currentEnd: notifier.end,
        ),
      ),
    );
  }
}

String _formatFinanceDisplayDate(String raw) {
  final trimmed = raw.trim();
  if (RegExp(r'^\d{8}$').hasMatch(trimmed)) {
    return '${trimmed.substring(0, 4)}-${trimmed.substring(4, 6)}-${trimmed.substring(6, 8)}';
  }
  return trimmed;
}

DateTime? _parseFinanceDateParam(String raw) {
  final trimmed = raw.trim();
  if (RegExp(r'^\d{8}$').hasMatch(trimmed)) {
    final year = int.tryParse(trimmed.substring(0, 4));
    final month = int.tryParse(trimmed.substring(4, 6));
    final day = int.tryParse(trimmed.substring(6, 8));
    if (year != null && month != null && day != null) {
      return DateTime(year, month, day);
    }
  }
  return DateTime.tryParse(trimmed);
}

class _GraduateIncomeBody extends StatelessWidget {
  const _GraduateIncomeBody({
    required this.result,
    required this.onRefresh,
    required this.onSelectRange,
    required this.currentBegin,
    required this.currentEnd,
  });

  final ReadResult<bank_sdk.GraduateIncomePage> result;
  final Future<void> Function() onRefresh;
  final Future<void> Function(String begin, String end) onSelectRange;
  final String currentBegin;
  final String currentEnd;

  Future<void> _pickCustomRange(BuildContext context, DateTime now) async {
    final initialStart =
        _parseFinanceDateParam(currentBegin) ??
        now.subtract(const Duration(days: 90));
    final initialEnd = _parseFinanceDateParam(currentEnd) ?? now;
    final safeEnd = initialEnd.isAfter(now) ? now : initialEnd;
    final safeStart = initialStart.isAfter(safeEnd) ? safeEnd : initialStart;
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(now.year - 6, 1, 1),
      lastDate: now,
      initialDateRange: DateTimeRange(start: safeStart, end: safeEnd),
      helpText: '选择研究生补助查询日期范围',
    );
    if (picked == null) return;
    await onSelectRange(
      formatFinanceDateParam(picked.start),
      formatFinanceDateParam(picked.end),
    );
  }

  @override
  Widget build(BuildContext context) {
    final page = result.data;
    final colors = ThudoColors.of(context);
    final now = DateTime.now();
    final lastYearBegin = formatFinanceDateParam(
      now.subtract(const Duration(days: 365)),
    );
    final todayEnd = formatFinanceDateParam(now);
    final thisYearBegin = '${now.year}0101';
    final lastCalendarBegin = '${now.year - 1}0101';
    final lastCalendarEnd = '${now.year - 1}1231';

    final isLastYear =
        currentBegin == lastYearBegin && currentEnd == todayEnd;
    final isThisYear =
        currentBegin == thisYearBegin && currentEnd == todayEnd;
    final isLastCalendar =
        currentBegin == lastCalendarBegin && currentEnd == lastCalendarEnd;
    final isCustomRange = !isLastYear && !isThisYear && !isLastCalendar;
    final formattedBegin = _formatFinanceDisplayDate(currentBegin);
    final formattedEnd = _formatFinanceDisplayDate(currentEnd);

    final rangeBar = SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          ThudoFilterPill(
            label: '近一年',
            selected: isLastYear,
            onPressed: () => onSelectRange(lastYearBegin, todayEnd),
          ),
          const SizedBox(width: 8),
          ThudoFilterPill(
            label: '${now.year} 年',
            selected: isThisYear,
            onPressed: () => onSelectRange(thisYearBegin, todayEnd),
          ),
          const SizedBox(width: 8),
          ThudoFilterPill(
            label: '${now.year - 1} 年',
            selected: isLastCalendar,
            onPressed: () => onSelectRange(lastCalendarBegin, lastCalendarEnd),
          ),
          const SizedBox(width: 8),
          ThudoFilterPill(
            key: const ValueKey('graduate-income-custom-range'),
            label: isCustomRange
                ? '自定义：$formattedBegin ~ $formattedEnd'
                : '自定义范围',
            selected: isCustomRange,
            onPressed: () => _pickCustomRange(context, now),
          ),
        ],
      ),
    );

    if (page.isEmpty) {
      return _FinanceScrollFrame(
        children: [
          rangeBar,
          const SizedBox(height: 14),
          _FinanceEmptyCard(
            icon: Icons.school_outlined,
            title: '暂无研究生补助记录',
            subtitle: '所选时间段（$formattedBegin 至 $formattedEnd）内没有查询到补助发放记录。',
            onRefresh: onRefresh,
          ),
        ],
      );
    }

    var afterTaxSum = BigInt.zero;
    var hasAfterTax = false;
    var taxSum = BigInt.zero;
    var hasTax = false;
    for (final record in page.records) {
      if (record.afterTaxCents != null) {
        afterTaxSum += record.afterTaxCents!;
        hasAfterTax = true;
      }
      if (record.taxCents != null) {
        taxSum += record.taxCents!;
        hasTax = true;
      }
    }
    final countLabel = (page.total ?? BigInt.from(page.length)).toString();
    final monthlyPoints = _aggregateGraduateIncomeByMonth(page.records);

    return _FinanceScrollFrame(
      children: [
        rangeBar,
        const SizedBox(height: 12),
        ThudoCardGrid(
          minCardWidth: 100,
          maxColumns: 3,
          gap: 10,
          equalHeights: true,
          children: [
            _FinanceMetricTile(
              label: '实发合计',
              value: formatFinanceCents(hasAfterTax ? afterTaxSum : null),
              accent: colors.primary,
            ),
            _FinanceMetricTile(
              label: '扣税合计',
              value: formatFinanceCents(hasTax ? taxSum : null),
              accent: colors.amber,
            ),
            _FinanceMetricTile(
              label: '发放笔数',
              value: countLabel,
              accent: colors.ink,
            ),
          ],
        ),
        if (monthlyPoints.length >= 2) ...[
          const SizedBox(height: 12),
          _MonthlyStackedBarChart(
            title: '月度补助发放趋势',
            points: monthlyPoints,
          ),
        ],
        const SizedBox(height: 16),
        ...page.records.map(
          (record) => Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: _GraduateIncomeCard(record: record),
          ),
        ),
      ],
    );
  }
}

class _GraduateIncomeCard extends StatelessWidget {
  const _GraduateIncomeCard({required this.record});

  final bank_sdk.GraduateIncomeRecord record;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = ThudoColors.of(context);
    final tokens = ThudoThemeExtension.of(context);
    final subtitleParts = <String>[
      if (record.department.isNotEmpty) record.department,
      if (record.date.isNotEmpty)
        _formatFinanceDisplayDate(record.date)
      else if (record.yearMonth.isNotEmpty)
        record.yearMonth,
    ];
    final amountText = formatFinanceCents(
      record.afterTaxCents ?? record.beforeTaxCents,
    );
    final netVal = (record.afterTaxCents ?? record.beforeTaxCents)?.toDouble() ?? 0.0;
    final taxVal = (record.taxCents?.toDouble() ?? 0.0).abs();
    final grossVal = netVal > 0 ? netVal + taxVal : 0.0;
    final takeHomePct = grossVal > 0
        ? ((netVal / grossVal) * 100).round().clamp(0, 100)
        : null;

    return ThudoSurface(
      padding: EdgeInsets.zero,
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              width: 4,
              decoration: BoxDecoration(
                color: colors.primary,
                borderRadius: const BorderRadius.only(
                  topLeft: Radius.circular(14),
                  bottomLeft: Radius.circular(14),
                ),
              ),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        DecoratedBox(
                          decoration: BoxDecoration(
                            color: colors.primarySoft,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: SizedBox.square(
                            dimension: 36,
                            child: Icon(
                              Icons.savings_outlined,
                              size: 18,
                              color: colors.primary,
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                record.name.isEmpty ? '研究生补助' : record.name,
                                style: theme.textTheme.titleSmall?.copyWith(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              if (subtitleParts.isNotEmpty) ...[
                                const SizedBox(height: 3),
                                Text(
                                  subtitleParts.join(' · '),
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: colors.muted,
                                    fontFeatures: _tabularFigures,
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                        const SizedBox(width: 12),
                        Text(
                          amountText,
                          style: theme.textTheme.titleMedium?.copyWith(
                            color: colors.primary,
                            fontWeight: FontWeight.w800,
                            fontFeatures: _tabularFigures,
                          ),
                        ),
                      ],
                    ),
                    if (record.beforeTaxCents != null || record.taxCents != null) ...[
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 12,
                        runSpacing: 4,
                        children: [
                          if (record.beforeTaxCents != null)
                            _InlineStat(
                              label: '应发',
                              value: formatFinanceCents(record.beforeTaxCents),
                            ),
                          if (record.taxCents != null)
                            _InlineStat(
                              label: '扣税',
                              value: formatFinanceCents(record.taxCents),
                            ),
                          if (record.afterTaxCents != null)
                            _InlineStat(
                              label: '实发',
                              value: formatFinanceCents(record.afterTaxCents),
                            ),
                        ],
                      ),
                    ],
                    if (grossVal > 0) ...[
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            child: ThudoSegmentedBar(
                              height: 6,
                              gap: 2,
                              borderRadius: 3,
                              segments: [
                                ThudoSegment(
                                  value: netVal,
                                  color: colors.primary,
                                ),
                                if (taxVal > 0)
                                  ThudoSegment(
                                    value: taxVal,
                                    color: tokens.warning,
                                  ),
                              ],
                            ),
                          ),
                          if (takeHomePct != null) ...[
                            const SizedBox(width: 8),
                            Text(
                              '实发 $takeHomePct%',
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: colors.muted,
                                fontFeatures: _tabularFigures,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _BankLedgerTab extends ConsumerWidget {
  const _BankLedgerTab();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final asyncResult = ref.watch(bankPaymentLedgerProvider);
    final notifier = ref.read(bankPaymentLedgerProvider.notifier);

    return RefreshIndicator(
      onRefresh: notifier.refresh,
      child: asyncResult.when(
        loading: () => const _FinanceLoadingView(label: '正在读取银行缴费流水…'),
        error: (error, _) => _FinanceErrorView(
          message: financeFailureMessage(error),
          onRetry: notifier.refresh,
        ),
        data: (result) => _BankLedgerBody(
          result: result,
          selectedLedger: notifier.selectedLedger,
          onSelectLedger: notifier.selectLedger,
          onRefresh: notifier.refresh,
        ),
      ),
    );
  }
}

class _BankLedgerBody extends StatelessWidget {
  const _BankLedgerBody({
    required this.result,
    required this.selectedLedger,
    required this.onSelectLedger,
    required this.onRefresh,
  });

  final ReadResult<bank_sdk.BankPaymentLedger> result;
  final bank_sdk.BankLedger selectedLedger;
  final Future<void> Function(bank_sdk.BankLedger ledger) onSelectLedger;
  final Future<void> Function() onRefresh;

  @override
  Widget build(BuildContext context) {
    final ledger = result.data;
    final colors = ThudoColors.of(context);
    final theme = Theme.of(context);

    final switcher = SegmentedButton<bank_sdk.BankLedger>(
      segments: const [
        ButtonSegment(
          value: bank_sdk.BankLedger.main,
          label: Text('银行代发'),
          icon: Icon(Icons.account_balance_outlined),
        ),
        ButtonSegment(
          value: bank_sdk.BankLedger.foundation,
          label: Text('基金会代发'),
          icon: Icon(Icons.volunteer_activism_outlined),
        ),
      ],
      selected: {selectedLedger},
      onSelectionChanged: (selection) {
        if (selection.isNotEmpty) {
          onSelectLedger(selection.first);
        }
      },
    );

    if (ledger.isEmpty) {
      return _FinanceScrollFrame(
        children: [
          switcher,
          const SizedBox(height: 14),
          _FinanceEmptyCard(
            icon: Icons.account_balance_wallet_outlined,
            title: '暂无银行缴费流水',
            subtitle: selectedLedger == bank_sdk.BankLedger.main
                ? '当前账户在“银行代发”下暂无记录。'
                : '当前账户在“基金会代发”下暂无记录。',
            onRefresh: onRefresh,
          ),
        ],
      );
    }

    var actualSum = BigInt.zero;
    var hasActual = false;
    for (final month in ledger.months) {
      for (final receipt in month.receipts) {
        final cents = receipt.actualCents ?? receipt.totalCents;
        if (cents != null) {
          actualSum += cents;
          hasActual = true;
        }
      }
    }

    final monthlyPoints = _aggregateBankLedgerByMonth(ledger);

    return _FinanceScrollFrame(
      children: [
        switcher,
        const SizedBox(height: 12),
        ThudoCardGrid(
          minCardWidth: 100,
          maxColumns: 3,
          gap: 10,
          equalHeights: true,
          children: [
            _FinanceMetricTile(
              label: '实发合计',
              value: formatFinanceCents(hasActual ? actualSum : null),
              accent: colors.primary,
            ),
            _FinanceMetricTile(
              label: '流水笔数',
              value: ledger.receiptCount.toString(),
              accent: colors.ink,
            ),
            _FinanceMetricTile(
              label: '涉及月份',
              value: '${ledger.monthCount} 个月',
              accent: colors.violet,
            ),
          ],
        ),
        if (monthlyPoints.length >= 2) ...[
          const SizedBox(height: 12),
          _MonthlyStackedBarChart(
            title: '月度代发流水趋势',
            points: monthlyPoints,
          ),
        ],
        const SizedBox(height: 16),
        for (final section in ledger.months) ...[
          Padding(
            padding: const EdgeInsets.only(bottom: 8, top: 4),
            child: Row(
              children: [
                Text(
                  section.month,
                  style: theme.textTheme.titleSmall?.copyWith(
                    color: colors.muted,
                    fontWeight: FontWeight.w600,
                    fontFeatures: _tabularFigures,
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  '${section.length} 笔',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colors.faint,
                    fontFeatures: _tabularFigures,
                  ),
                ),
              ],
            ),
          ),
          for (final receipt in section.receipts)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: _BankReceiptCard(receipt: receipt),
            ),
        ],
      ],
    );
  }
}

class _BankReceiptCard extends StatelessWidget {
  const _BankReceiptCard({required this.receipt});

  final bank_sdk.BankReceipt receipt;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = ThudoColors.of(context);
    final tokens = ThudoThemeExtension.of(context);
    final title = receipt.usage.isNotEmpty
        ? receipt.usage
        : (receipt.project.isNotEmpty ? receipt.project : '银行代发');
    final metaParts = <String>[
      if (receipt.department.isNotEmpty) receipt.department,
      if (receipt.bank.isNotEmpty) receipt.bank,
      if (receipt.time.isNotEmpty) receipt.time,
    ];
    final amountText = formatFinanceCents(
      receipt.actualCents ?? receipt.totalCents,
    );
    final netVal = (receipt.actualCents ?? receipt.totalCents)?.toDouble() ?? 0.0;
    final taxVal = (receipt.deductionCents?.toDouble() ?? 0.0).abs();
    final grossVal = netVal > 0 ? netVal + taxVal : 0.0;
    final takeHomePct = grossVal > 0
        ? ((netVal / grossVal) * 100).round().clamp(0, 100)
        : null;

    return ThudoSurface(
      padding: EdgeInsets.zero,
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              width: 4,
              decoration: BoxDecoration(
                color: colors.primary,
                borderRadius: const BorderRadius.only(
                  topLeft: Radius.circular(14),
                  bottomLeft: Radius.circular(14),
                ),
              ),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 14,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        DecoratedBox(
                          decoration: BoxDecoration(
                            color: colors.primarySoft,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: SizedBox.square(
                            dimension: 36,
                            child: Icon(
                              Icons.account_balance_outlined,
                              size: 18,
                              color: colors.primary,
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                title,
                                style: theme.textTheme.titleSmall?.copyWith(
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              if (metaParts.isNotEmpty) ...[
                                const SizedBox(height: 3),
                                Text(
                                  metaParts.join(' · '),
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: colors.muted,
                                    fontFeatures: _tabularFigures,
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                        const SizedBox(width: 12),
                        Text(
                          amountText,
                          style: theme.textTheme.titleMedium?.copyWith(
                            color: colors.primary,
                            fontWeight: FontWeight.w700,
                            fontFeatures: _tabularFigures,
                          ),
                        ),
                      ],
                    ),
                    if (receipt.description.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Text(
                        receipt.description,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colors.muted,
                        ),
                      ),
                    ],
                    if (receipt.totalCents != null ||
                        receipt.deductionCents != null ||
                        receipt.depositCents != null ||
                        receipt.cashCents != null) ...[
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 12,
                        runSpacing: 4,
                        children: [
                          if (receipt.totalCents != null)
                            _InlineStat(
                              label: '应发',
                              value: formatFinanceCents(receipt.totalCents),
                            ),
                          if (receipt.deductionCents != null)
                            _InlineStat(
                              label: '扣税',
                              value: formatFinanceCents(receipt.deductionCents),
                            ),
                          if (receipt.depositCents != null)
                            _InlineStat(
                              label: '入卡',
                              value: formatFinanceCents(receipt.depositCents),
                            ),
                          if (receipt.cashCents != null)
                            _InlineStat(
                              label: '现金',
                              value: formatFinanceCents(receipt.cashCents),
                            ),
                        ],
                      ),
                    ],
                    if (grossVal > 0) ...[
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            child: ThudoSegmentedBar(
                              height: 6,
                              gap: 2,
                              borderRadius: 3,
                              segments: [
                                ThudoSegment(
                                  value: netVal,
                                  color: colors.primary,
                                ),
                                if (taxVal > 0)
                                  ThudoSegment(
                                    value: taxVal,
                                    color: tokens.warning,
                                  ),
                              ],
                            ),
                          ),
                          if (takeHomePct != null) ...[
                            const SizedBox(width: 8),
                            Text(
                              '实发 $takeHomePct%',
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: colors.muted,
                                fontFeatures: _tabularFigures,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SavedInvoicePdf {
  const _SavedInvoicePdf({
    required this.savePath,
    required this.fileName,
    required this.bytesWritten,
  });

  final String savePath;
  final String fileName;
  final int bytesWritten;
}

String _invoiceRecordKey(invoice_sdk.InvoiceRecord record) {
  final refId = record.referenceId?.trim() ?? '';
  if (refId.isNotEmpty) return refId;
  if (record.invoiceNo.trim().isNotEmpty) return record.invoiceNo.trim();
  if (record.businessNo.trim().isNotEmpty) return record.businessNo.trim();
  return '${record.title}-${record.issuedOn}-${record.invoiceAmountCents}';
}

String _suggestedInvoiceFilename(invoice_sdk.InvoiceRecord record) {
  final raw = record.invoiceNo.trim().isNotEmpty
      ? 'invoice_${record.invoiceNo.trim()}'
      : (record.businessNo.trim().isNotEmpty
            ? 'invoice_${record.businessNo.trim()}'
            : 'invoice');
  final sanitized = raw.replaceAll(RegExp(r'[^a-zA-Z0-9_\-]'), '_');
  return '$sanitized.pdf';
}

class _InvoiceListTab extends ConsumerStatefulWidget {
  const _InvoiceListTab({
    this.p3Gateway,
    this.invoiceRefResolver,
    this.savePathPicker,
    this.fileOpener,
  });

  final P3CampusRuntimeGateway? p3Gateway;
  final Future<InvoiceRef?> Function(invoice_sdk.InvoiceRecord record)?
  invoiceRefResolver;
  final Future<String?> Function(String suggestedName)? savePathPicker;
  final Future<bool> Function(String filePath)? fileOpener;

  @override
  ConsumerState<_InvoiceListTab> createState() => _InvoiceListTabState();
}

class _InvoiceListTabState extends ConsumerState<_InvoiceListTab> {
  final Set<String> _downloadingKeys = <String>{};
  final Map<String, _SavedInvoicePdf> _savedPdfs = <String, _SavedInvoicePdf>{};
  final Map<String, String> _downloadErrors = <String, String>{};

  Future<P3CampusRuntimeGateway?> _resolveP3Gateway() async {
    if (widget.p3Gateway != null) {
      return widget.p3Gateway;
    }
    try {
      final runtime = await ref.read(campusRuntimeProvider.future);
      return runtime is P3CampusRuntimeGateway
          ? runtime as P3CampusRuntimeGateway
          : null;
    } catch (_) {
      return null;
    }
  }

  Future<InvoiceRef?> _resolveInvoiceRef(
    invoice_sdk.InvoiceRecord record,
    int currentPage,
  ) async {
    if (widget.invoiceRefResolver != null) {
      return widget.invoiceRefResolver!(record);
    }
    try {
      final runtime = await ref.read(campusRuntimeProvider.future);
      if (runtime is! ExtraCampusModulesRuntimeGateway) {
        return null;
      }
      final extraGateway = runtime as ExtraCampusModulesRuntimeGateway;
      final listDto = await extraGateway.loadInvoiceListResult(
        page: currentPage,
      );
      if (listDto.records.isEmpty) {
        return null;
      }
      final refId = record.referenceId ?? '';
      final parts = refId.split(':');
      if (parts.length == 3 && parts[0] == 'invoice') {
        final idx = int.tryParse(parts[2]);
        if (idx != null && idx >= 0 && idx < listDto.records.length) {
          final candidate = listDto.records[idx];
          if ((record.invoiceNo.isEmpty ||
                  candidate.invoiceNo == record.invoiceNo) &&
              (record.businessNo.isEmpty ||
                  candidate.businessNo == record.businessNo)) {
            return candidate.reference;
          }
        }
      }
      for (final item in listDto.records) {
        if (record.invoiceNo.isNotEmpty && item.invoiceNo == record.invoiceNo) {
          return item.reference;
        }
        if (record.businessNo.isNotEmpty &&
            item.businessNo == record.businessNo) {
          return item.reference;
        }
      }
      for (final item in listDto.records) {
        if (item.title == record.title && item.issuedOn == record.issuedOn) {
          return item.reference;
        }
      }
      return null;
    } catch (_) {
      return null;
    }
  }

  Future<void> _downloadInvoicePdf(
    invoice_sdk.InvoiceRecord record,
    int currentPage,
  ) async {
    final key = _invoiceRecordKey(record);
    if (_downloadingKeys.contains(key)) {
      return;
    }
    final suggestedName = _suggestedInvoiceFilename(record);
    var choosingLocation = true;
    setState(() {
      _downloadingKeys.add(key);
      _downloadErrors.remove(key);
    });
    try {
      final savePath = widget.savePathPicker != null
          ? await widget.savePathPicker!(suggestedName)
          : (await getSaveLocation(suggestedName: suggestedName))?.path;
      if (!mounted) return;
      if (savePath == null || savePath.trim().isEmpty) {
        setState(() {
          _downloadingKeys.remove(key);
        });
        return;
      }
      choosingLocation = false;
      _SavedInvoicePdf? saved;

      if (widget.p3Gateway != null) {
        final reference = await _resolveInvoiceRef(record, currentPage);
        if (!mounted) return;
        if (reference != null) {
          final result = await widget.p3Gateway!.downloadInvoiceDocument(
            reference: reference,
            savePath: savePath,
          );
          if (!mounted) return;
          final resolvedPath = result.savePath.trim().isNotEmpty
              ? result.savePath.trim()
              : savePath;
          final resolvedName = result.fileName.trim().isNotEmpty
              ? result.fileName.trim()
              : suggestedName;
          saved = _SavedInvoicePdf(
            savePath: resolvedPath,
            fileName: resolvedName,
            bytesWritten: result.bytesWritten.toInt(),
          );
        }
      }

      final refId = record.referenceId?.trim();
      if (saved == null && refId != null && refId.isNotEmpty) {
        ReadResult<invoice_sdk.InvoiceDocument>? docResult;
        Object? sdkError;
        try {
          docResult = await ref
              .read(invoiceListProvider.notifier)
              .loadDocument(referenceId: refId);
        } on Object catch (error) {
          sdkError = error;
          try {
            final fetcher = await ref.read(
              thuKitInvoiceDocumentFetcherProvider.future,
            );
            docResult = await fetcher.document(
              referenceId: refId,
            );
            sdkError = null;
          } on Object {
            // Fall through to legacy P3 gateway or surface sdkError below.
          }
        }
        if (!mounted) return;
        if (docResult != null && !docResult.data.isEmpty) {
          await File(savePath).writeAsBytes(docResult.data.bytes, flush: true);
          if (!mounted) return;
          saved = _SavedInvoicePdf(
            savePath: savePath,
            fileName: suggestedName,
            bytesWritten: docResult.data.length,
          );
        } else if (sdkError != null) {
          final p3Gateway = await _resolveP3Gateway();
          final reference = await _resolveInvoiceRef(record, currentPage);
          if (!mounted) return;
          if (p3Gateway != null && reference != null) {
            final result = await p3Gateway.downloadInvoiceDocument(
              reference: reference,
              savePath: savePath,
            );
            if (!mounted) return;
            final resolvedPath = result.savePath.trim().isNotEmpty
                ? result.savePath.trim()
                : savePath;
            final resolvedName = result.fileName.trim().isNotEmpty
                ? result.fileName.trim()
                : suggestedName;
            saved = _SavedInvoicePdf(
              savePath: resolvedPath,
              fileName: resolvedName,
              bytesWritten: result.bytesWritten.toInt(),
            );
          } else {
            throw sdkError;
          }
        }
      }

      if (saved == null) {
        final p3Gateway = await _resolveP3Gateway();
        final reference = await _resolveInvoiceRef(record, currentPage);
        if (!mounted) return;
        if (p3Gateway == null || reference == null) {
          setState(() {
            _downloadingKeys.remove(key);
            _downloadErrors[key] = '当前运行时未启用电子发票原生 PDF 下载，请点击「在浏览器中查看」';
          });
          return;
        }
        final result = await p3Gateway.downloadInvoiceDocument(
          reference: reference,
          savePath: savePath,
        );
        if (!mounted) return;
        final resolvedPath = result.savePath.trim().isNotEmpty
            ? result.savePath.trim()
            : savePath;
        final resolvedName = result.fileName.trim().isNotEmpty
            ? result.fileName.trim()
            : suggestedName;
        saved = _SavedInvoicePdf(
          savePath: resolvedPath,
          fileName: resolvedName,
          bytesWritten: result.bytesWritten.toInt(),
        );
      }
      final completed = saved;
      setState(() {
        _downloadingKeys.remove(key);
        _savedPdfs[key] = completed;
        _downloadErrors.remove(key);
      });
      showThudoToast(
        context,
        '已保存电子发票 PDF（${_formatBytes(completed.bytesWritten)}）',
      );
    } on Object catch (error) {
      if (!mounted) return;
      setState(() {
        _downloadingKeys.remove(key);
        _downloadErrors[key] = choosingLocation
            ? '无法选择保存位置，请重试'
            : financeFailureMessage(error);
      });
    }
  }

  Future<void> _openSavedPdf(String key) async {
    final saved = _savedPdfs[key];
    if (saved == null || saved.savePath.isEmpty) return;
    final opener = widget.fileOpener ?? openSavedLearnFileOnDesktop;
    final opened = await opener(saved.savePath);
    if (!mounted) return;
    if (!opened) {
      setState(() {
        _downloadErrors[key] = '无法直接拉起默认应用打开 PDF，请使用「复制路径」手动查看';
      });
    } else {
      setState(() {
        _downloadErrors.remove(key);
      });
    }
  }

  Future<void> _copySavedPdfPath(String key) async {
    final saved = _savedPdfs[key];
    if (saved == null || saved.savePath.isEmpty) return;
    await Clipboard.setData(ClipboardData(text: saved.savePath));
    if (!mounted) return;
    showThudoToast(context, '已复制保存路径');
  }

  void _openInvoiceWebView(BuildContext context) {
    openAuthenticatedWebView(
      context,
      title: '电子发票 · 财务平台',
      url: CampusWebViewRegistry.financePlatformUrl,
      subtitle: '财务服务 · 免登录直达',
    );
  }

  @override
  Widget build(BuildContext context) {
    final asyncResult = ref.watch(invoiceListProvider);
    final notifier = ref.read(invoiceListProvider.notifier);

    return RefreshIndicator(
      onRefresh: notifier.refresh,
      child: asyncResult.when(
        loading: () => const _FinanceLoadingView(label: '正在读取电子发票…'),
        error: (error, _) => _FinanceErrorView(
          message: financeFailureMessage(error),
          onRetry: notifier.refresh,
        ),
        data: (result) => _InvoiceListBody(
          result: result,
          currentPage: notifier.currentPage,
          onLoadPage: notifier.loadPage,
          onRefresh: notifier.refresh,
          downloadingKeys: _downloadingKeys,
          savedPdfs: _savedPdfs,
          downloadErrors: _downloadErrors,
          onDownloadPdf: (record) =>
              _downloadInvoicePdf(record, notifier.currentPage),
          onOpenSavedPdf: _openSavedPdf,
          onCopySavedPdfPath: _copySavedPdfPath,
          onOpenWebView: () => _openInvoiceWebView(context),
          onOpenInvoice: (record) => showThudoDialog<void>(
            context: context,
            builder: (_) => _InvoiceDetailDialog(record: record),
          ),
        ),
      ),
    );
  }
}

class _InvoiceListBody extends StatelessWidget {
  const _InvoiceListBody({
    required this.result,
    required this.currentPage,
    required this.onLoadPage,
    required this.onRefresh,
    required this.downloadingKeys,
    required this.savedPdfs,
    required this.downloadErrors,
    required this.onDownloadPdf,
    required this.onOpenSavedPdf,
    required this.onCopySavedPdfPath,
    required this.onOpenWebView,
    required this.onOpenInvoice,
  });

  final ReadResult<invoice_sdk.InvoicePage> result;
  final int currentPage;
  final Future<void> Function(int page) onLoadPage;
  final Future<void> Function() onRefresh;
  final Set<String> downloadingKeys;
  final Map<String, _SavedInvoicePdf> savedPdfs;
  final Map<String, String> downloadErrors;
  final ValueChanged<invoice_sdk.InvoiceRecord> onDownloadPdf;
  final ValueChanged<String> onOpenSavedPdf;
  final ValueChanged<String> onCopySavedPdfPath;
  final VoidCallback onOpenWebView;
  final ValueChanged<invoice_sdk.InvoiceRecord> onOpenInvoice;

  @override
  Widget build(BuildContext context) {
    final page = result.data;
    final colors = ThudoColors.of(context);

    if (page.isEmpty) {
      return _FinanceScrollFrame(
        children: [
          _FinanceEmptyCard(
            icon: Icons.receipt_long_outlined,
            title: '暂无电子发票',
            subtitle: '当前账户尚未查询到已开具的电子发票记录。',
            onRefresh: onRefresh,
          ),
        ],
      );
    }

    var pageAmountSum = BigInt.zero;
    for (final record in page.records) {
      pageAmountSum += record.invoiceAmountCents;
    }
    final totalPages =
        ((page.total.toInt() + invoice_sdk.InvoiceClient.pageSize - 1) ~/
                invoice_sdk.InvoiceClient.pageSize)
            .clamp(1, invoice_sdk.InvoiceClient.maxPage);

    return _FinanceScrollFrame(
      children: [
        ThudoCardGrid(
          minCardWidth: 100,
          maxColumns: 3,
          gap: 10,
          children: [
            _FinanceMetricTile(
              label: '本页金额',
              value: formatFinanceCents(pageAmountSum),
              accent: colors.primary,
            ),
            _FinanceMetricTile(
              label: '总票据数',
              value: page.total.toString(),
              accent: colors.ink,
            ),
            _FinanceMetricTile(
              label: '当前页码',
              value: '$currentPage / $totalPages',
              accent: colors.violet,
            ),
          ],
        ),
        const SizedBox(height: 16),
        ...page.records.map((record) {
          final key = _invoiceRecordKey(record);
          return Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: _InvoiceRecordCard(
              record: record,
              recordKey: key,
              downloading: downloadingKeys.contains(key),
              savedPdf: savedPdfs[key],
              downloadError: downloadErrors[key],
              onDownloadPdf: () => onDownloadPdf(record),
              onOpenSavedPdf: () => onOpenSavedPdf(key),
              onCopySavedPdfPath: () => onCopySavedPdfPath(key),
              onOpenWebView: onOpenWebView,
              onTap: () => onOpenInvoice(record),
            ),
          );
        }),
        if (totalPages > 1) ...[
          const SizedBox(height: 6),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              _foruiButton(
                context,
                variant: FButtonVariant.outline,
                onPress: currentPage > 1
                    ? () => onLoadPage(currentPage - 1)
                    : null,
                prefix: const Icon(Icons.chevron_left_rounded, size: 16),
                child: const Text('上一页'),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Text(
                  '第 $currentPage / $totalPages 页',
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    fontFeatures: _tabularFigures,
                  ),
                ),
              ),
              _foruiButton(
                context,
                variant: FButtonVariant.outline,
                onPress: currentPage < totalPages
                    ? () => onLoadPage(currentPage + 1)
                    : null,
                prefix: const Icon(Icons.chevron_right_rounded, size: 16),
                child: const Text('下一页'),
              ),
            ],
          ),
        ],
      ],
    );
  }
}

class _InvoiceRecordCard extends StatelessWidget {
  const _InvoiceRecordCard({
    required this.record,
    required this.recordKey,
    required this.downloading,
    required this.savedPdf,
    required this.downloadError,
    required this.onDownloadPdf,
    required this.onOpenSavedPdf,
    required this.onCopySavedPdfPath,
    required this.onOpenWebView,
    required this.onTap,
  });

  final invoice_sdk.InvoiceRecord record;
  final String recordKey;
  final bool downloading;
  final _SavedInvoicePdf? savedPdf;
  final String? downloadError;
  final VoidCallback onDownloadPdf;
  final VoidCallback onOpenSavedPdf;
  final VoidCallback onCopySavedPdfPath;
  final VoidCallback onOpenWebView;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = ThudoColors.of(context);
    final title = record.title.isNotEmpty
        ? record.title
        : (record.paymentItem.isNotEmpty ? record.paymentItem : '电子发票');
    final metaParts = <String>[
      if (record.issuerDepartment.isNotEmpty) record.issuerDepartment,
      if (record.issuedOn.isNotEmpty) record.issuedOn,
    ];
    final hasReference =
        record.referenceId != null && record.referenceId!.isNotEmpty;

    return ThudoSurface(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    if (metaParts.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        metaParts.join(' · '),
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colors.muted,
                          fontFeatures: _tabularFigures,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    formatFinanceCents(record.invoiceAmountCents),
                    style: theme.textTheme.titleMedium?.copyWith(
                      color: record.redLetter ? colors.danger : colors.primary,
                      fontWeight: FontWeight.w800,
                      fontFeatures: _tabularFigures,
                    ),
                  ),
                  const SizedBox(height: 4),
                  ThudoStatusPill(
                    label: record.redLetter
                        ? '红字票据'
                        : (record.reimbursable ? '可报销' : '已开具'),
                    tone: record.redLetter
                        ? ThudoStatusTone.danger
                        : (record.reimbursable
                              ? ThudoStatusTone.success
                              : ThudoStatusTone.primary),
                    variant: ThudoPillVariant.outlined,
                    compact: true,
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 11),
          _DashedReceiptDivider(color: colors.border),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              if (record.kind.isNotEmpty)
                ThudoStatusPill(
                  label: record.kind,
                  tone: ThudoStatusTone.neutral,
                  compact: true,
                ),
              if (record.reimbursable && !record.redLetter)
                const ThudoStatusPill(
                  label: '可报销',
                  tone: ThudoStatusTone.primary,
                  compact: true,
                ),
              if (record.redLetter)
                const ThudoStatusPill(
                  label: '红字票据',
                  tone: ThudoStatusTone.danger,
                  compact: true,
                ),
              if (record.invoiceNo.isNotEmpty)
                Text(
                  '票号 ${record.invoiceNo}',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colors.faint,
                    fontFeatures: _tabularFigures,
                  ),
                ),
            ],
          ),
          if (hasReference) ...[
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                _foruiButton(
                  context,
                  key: ValueKey<String>('invoice-download-pdf-$recordKey'),
                  variant: FButtonVariant.secondary,
                  onPress: downloading ? null : onDownloadPdf,
                  prefix: downloading
                      ? const ThudoActivityIndicator(size: 14)
                      : const Icon(Icons.download_rounded, size: 16),
                  child: Text(downloading ? '下载中…' : '下载 PDF'),
                ),
                _foruiButton(
                  context,
                  key: ValueKey<String>('invoice-open-webview-$recordKey'),
                  variant: FButtonVariant.outline,
                  onPress: onOpenWebView,
                  prefix: const Icon(Icons.open_in_browser_outlined, size: 16),
                  child: const Text('在浏览器中查看'),
                ),
              ],
            ),
          ],
          if (savedPdf != null) ...[
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  '已保存 PDF（${_formatBytes(savedPdf!.bytesWritten)}）',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colors.primary,
                    fontFeatures: _tabularFigures,
                  ),
                ),
                _foruiButton(
                  context,
                  key: ValueKey<String>('invoice-open-pdf-$recordKey'),
                  variant: FButtonVariant.secondary,
                  onPress: onOpenSavedPdf,
                  prefix: const Icon(Icons.open_in_new_rounded, size: 16),
                  child: const Text('打开 PDF'),
                ),
                _foruiButton(
                  context,
                  key: ValueKey<String>('invoice-copy-path-$recordKey'),
                  variant: FButtonVariant.outline,
                  onPress: onCopySavedPdfPath,
                  prefix: const Icon(Icons.copy_rounded, size: 16),
                  child: const Text('复制路径'),
                ),
              ],
            ),
          ],
          if (downloadError != null) ...[
            const SizedBox(height: 8),
            Text(
              downloadError!,
              style: theme.textTheme.bodySmall?.copyWith(color: colors.danger),
            ),
          ],
        ],
      ),
    );
  }
}

class _InvoiceDetailDialog extends ConsumerStatefulWidget {
  const _InvoiceDetailDialog({required this.record});

  final invoice_sdk.InvoiceRecord record;

  @override
  ConsumerState<_InvoiceDetailDialog> createState() =>
      _InvoiceDetailDialogState();
}

class _InvoiceDetailDialogState extends ConsumerState<_InvoiceDetailDialog> {
  bool _loading = false;
  invoice_sdk.InvoiceDocument? _document;
  String? _savedPath;
  String? _errorMessage;

  Future<void> _saveDocumentToDisk(invoice_sdk.InvoiceDocument doc) async {
    final suggestedName = _suggestedInvoiceFilename(widget.record);
    try {
      final location = await getSaveLocation(suggestedName: suggestedName);
      if (!mounted || location == null || location.path.trim().isEmpty) {
        return;
      }
      final path = location.path.trim();
      await File(path).writeAsBytes(doc.bytes, flush: true);
      if (!mounted) return;
      setState(() => _savedPath = path);
      showThudoToast(
        context,
        '已保存票据文件（${_formatBytes(doc.length)}）',
      );
    } on Object {
      // Headless/unsupported platform save picker: keep fetched bytes & status.
    }
  }

  Future<void> _openSavedDocument() async {
    final path = _savedPath;
    if (path == null || path.isEmpty) return;
    final opened = await openSavedLearnFileOnDesktop(path);
    if (!mounted) return;
    if (!opened) {
      showThudoToast(context, '无法直接打开 PDF，可复制路径手动查看', isError: true);
    }
  }

  Future<void> _copySavedPath() async {
    final path = _savedPath;
    if (path == null || path.isEmpty) return;
    await Clipboard.setData(ClipboardData(text: path));
    if (!mounted) return;
    showThudoToast(context, '已复制票据保存路径');
  }

  Future<void> _downloadDocument() async {
    final referenceId = widget.record.referenceId;
    if (referenceId == null || referenceId.isEmpty || _loading) return;
    setState(() {
      _loading = true;
      _errorMessage = null;
    });
    try {
      final result = await ref
          .read(invoiceListProvider.notifier)
          .loadDocument(referenceId: referenceId);
      if (!mounted) return;
      setState(() {
        _document = result.data;
        _loading = false;
      });
      await _saveDocumentToDisk(result.data);
    } on Object catch (error) {
      if (!mounted) return;
      setState(() {
        _errorMessage = financeFailureMessage(error);
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final record = widget.record;
    final colors = ThudoColors.of(context);
    final theme = Theme.of(context);
    final hasReference =
        record.referenceId != null && record.referenceId!.isNotEmpty;
    final heroAmount = formatFinanceCents(record.invoiceAmountCents);

    return ThudoDialog(
      title: Text(record.title.isNotEmpty ? record.title : '电子发票详情'),
      body: SingleChildScrollView(
        child: SizedBox(
          width: 420,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ThudoSurface(
                tone: ThudoSurfaceTone.subtle,
                padding: const EdgeInsets.all(16),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    DecoratedBox(
                      decoration: BoxDecoration(
                        color: colors.primarySoft,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: SizedBox.square(
                        dimension: 42,
                        child: Icon(
                          Icons.receipt_long_outlined,
                          size: 20,
                          color: colors.primary,
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '开票金额',
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: colors.muted,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            heroAmount,
                            style: theme.textTheme.headlineSmall?.copyWith(
                              color: colors.primary,
                              fontWeight: FontWeight.w800,
                              fontFeatures: _tabularFigures,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        _StatusBadge(
                          label: record.reimbursable ? '可报销' : '不可报销',
                          foreground: record.reimbursable
                              ? colors.primary
                              : colors.muted,
                          background: record.reimbursable
                              ? colors.primarySoft
                              : colors.surface,
                        ),
                        if (record.redLetter) ...[
                          const SizedBox(height: 4),
                          _StatusBadge(
                            label: '红字冲销',
                            foreground: colors.danger,
                            background: colors.danger.withValues(alpha: 0.12),
                          ),
                        ],
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              _DetailRow(label: '开票金额', value: formatFinanceCents(record.invoiceAmountCents)),
              _DetailRow(label: '账单金额', value: formatFinanceCents(record.billAmountCents)),
              _DetailRow(label: '税额', value: formatFinanceCents(record.taxAmountCents)),
              if (record.invoiceNo.isNotEmpty)
                _DetailRow(label: '发票号码', value: record.invoiceNo),
              if (record.businessNo.isNotEmpty)
                _DetailRow(label: '业务编号', value: record.businessNo),
              if (record.issuerDepartment.isNotEmpty)
                _DetailRow(label: '开票单位', value: record.issuerDepartment),
              if (record.paymentItem.isNotEmpty)
                _DetailRow(label: '收费项目', value: record.paymentItem),
              if (record.issuedOn.isNotEmpty)
                _DetailRow(label: '开票日期', value: record.issuedOn),
              if (record.kind.isNotEmpty)
                _DetailRow(label: '票据类型', value: record.kind),
              _DetailRow(
                label: '报销状态',
                value: record.reimbursable ? '可报销' : '不可报销',
              ),
              if (record.redLetter) const _DetailRow(label: '红字标记', value: '红字冲销票据'),
              if (record.note.isNotEmpty)
                _DetailRow(label: '备注', value: record.note),
              const SizedBox(height: 12),
              ThudoSurface(
                tone: ThudoSurfaceTone.subtle,
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '票据文件状态',
                      style: theme.textTheme.labelLarge?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 6),
                    if (!hasReference)
                      Text(
                        '当前票据暂无可下载的电子文件。',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colors.muted,
                        ),
                      )
                    else if (_loading)
                      const Row(
                        children: [
                          ThudoActivityIndicator(size: 16),
                          SizedBox(width: 10),
                          Text('正在获取电子发票 PDF…'),
                        ],
                      )
                    else if (_document != null)
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Icon(
                                Icons.check_circle_outline_rounded,
                                size: 18,
                                color: colors.primary,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  _savedPath != null
                                      ? '已保存 PDF（${_formatBytes(_document!.length)}）'
                                      : '已获取 PDF 文件（${_formatBytes(_document!.length)}）',
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: colors.primary,
                                    fontFeatures: _tabularFigures,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          if (_savedPath != null) ...[
                            const SizedBox(height: 6),
                            Text(
                              _savedPath!,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: colors.muted,
                              ),
                            ),
                            const SizedBox(height: 8),
                            Wrap(
                              spacing: 8,
                              runSpacing: 6,
                              children: [
                                _foruiButton(
                                  context,
                                  variant: FButtonVariant.secondary,
                                  onPress: _openSavedDocument,
                                  prefix: const Icon(
                                    Icons.open_in_new_rounded,
                                    size: 14,
                                  ),
                                  child: const Text('打开 PDF'),
                                ),
                                _foruiButton(
                                  context,
                                  variant: FButtonVariant.ghost,
                                  onPress: _copySavedPath,
                                  prefix: const Icon(
                                    Icons.copy_rounded,
                                    size: 14,
                                  ),
                                  child: const Text('复制路径'),
                                ),
                              ],
                            ),
                          ] else ...[
                            const SizedBox(height: 8),
                            _foruiButton(
                              context,
                              variant: FButtonVariant.secondary,
                              onPress: () => _saveDocumentToDisk(_document!),
                              prefix: const Icon(
                                Icons.save_alt_rounded,
                                size: 14,
                              ),
                              child: const Text('保存到本地'),
                            ),
                          ],
                        ],
                      )
                    else if (_errorMessage != null)
                      Text(
                        _errorMessage!,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colors.danger,
                        ),
                      )
                    else
                      Text(
                        '点击下方「获取票据文件」后将下载并提示保存原始电子发票 PDF。',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colors.muted,
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
      actions: [
        _foruiButton(
          context,
          variant: FButtonVariant.outline,
          onPress: () => openAuthenticatedWebView(
            context,
            title: '电子发票 · 财务平台',
            url: CampusWebViewRegistry.financePlatformUrl,
            subtitle: '财务服务 · 免登录直达',
          ),
          prefix: const Icon(Icons.open_in_browser_outlined, size: 16),
          child: const Text('在浏览器中查看'),
        ),
        if (hasReference)
          _foruiButton(
            context,
            variant: FButtonVariant.primary,
            onPress: _loading ? null : _downloadDocument,
            prefix: const Icon(Icons.download_rounded, size: 16),
            child: Text(_document == null ? '获取票据文件' : '重新获取并保存'),
          ),
        _foruiButton(
          context,
          variant: FButtonVariant.ghost,
          onPress: () => Navigator.of(context).pop(),
          child: const Text('关闭'),
        ),
      ],
    );
  }
}

class _MonthlyFinancePoint {
  const _MonthlyFinancePoint({
    required this.sortKey,
    required this.label,
    required this.netYuan,
    required this.taxYuan,
  });

  final String sortKey;
  final String label;
  final double netYuan;
  final double taxYuan;

  double get totalYuan => netYuan + taxYuan;
}

String? _normalizeMonthKey(String raw) {
  final trimmed = raw.trim();
  if (trimmed.isEmpty) return null;
  final dashMatch = RegExp(r'^(\d{4})[-/.](\d{1,2})').firstMatch(trimmed);
  if (dashMatch != null) {
    final y = dashMatch.group(1)!;
    final m = dashMatch.group(2)!.padLeft(2, '0');
    return '$y-$m';
  }
  final compactMatch = RegExp(r'^(\d{4})(\d{2})').firstMatch(trimmed);
  if (compactMatch != null) {
    return '${compactMatch.group(1)!}-${compactMatch.group(2)!}';
  }
  return null;
}

String _shortMonthLabel(String yyyyMm) {
  final parts = yyyyMm.split('-');
  if (parts.length == 2) {
    final m = int.tryParse(parts[1]);
    if (m != null) return '$m月';
  }
  return yyyyMm;
}

List<_MonthlyFinancePoint> _aggregateGraduateIncomeByMonth(
  List<bank_sdk.GraduateIncomeRecord> records,
) {
  final buckets = <String, ({double net, double tax})>{};
  for (final record in records) {
    final key =
        _normalizeMonthKey(record.yearMonth) ?? _normalizeMonthKey(record.date);
    if (key == null) continue;
    final net =
        ((record.afterTaxCents ?? record.beforeTaxCents)?.toDouble() ?? 0.0) /
        100.0;
    final tax = ((record.taxCents?.toDouble() ?? 0.0).abs()) / 100.0;
    final prev = buckets[key] ?? (net: 0.0, tax: 0.0);
    buckets[key] = (
      net: prev.net + math.max(0.0, net),
      tax: prev.tax + tax,
    );
  }
  final sortedKeys = buckets.keys.toList()..sort();
  final tailKeys = sortedKeys.length > 10
      ? sortedKeys.sublist(sortedKeys.length - 10)
      : sortedKeys;
  return [
    for (final k in tailKeys)
      _MonthlyFinancePoint(
        sortKey: k,
        label: _shortMonthLabel(k),
        netYuan: buckets[k]!.net,
        taxYuan: buckets[k]!.tax,
      ),
  ];
}

List<_MonthlyFinancePoint> _aggregateBankLedgerByMonth(
  bank_sdk.BankPaymentLedger ledger,
) {
  final buckets = <String, ({double net, double tax})>{};
  for (final section in ledger.months) {
    final key = _normalizeMonthKey(section.month) ?? section.month.trim();
    if (key.isEmpty) continue;
    var netSum = 0.0;
    var taxSum = 0.0;
    for (final receipt in section.receipts) {
      final net =
          ((receipt.actualCents ?? receipt.totalCents)?.toDouble() ?? 0.0) /
          100.0;
      final tax = ((receipt.deductionCents?.toDouble() ?? 0.0).abs()) / 100.0;
      netSum += math.max(0.0, net);
      taxSum += tax;
    }
    final prev = buckets[key] ?? (net: 0.0, tax: 0.0);
    buckets[key] = (net: prev.net + netSum, tax: prev.tax + taxSum);
  }
  final sortedKeys = buckets.keys.toList()..sort();
  final tailKeys = sortedKeys.length > 10
      ? sortedKeys.sublist(sortedKeys.length - 10)
      : sortedKeys;
  return [
    for (final k in tailKeys)
      _MonthlyFinancePoint(
        sortKey: k,
        label: _shortMonthLabel(k),
        netYuan: buckets[k]!.net,
        taxYuan: buckets[k]!.tax,
      ),
  ];
}

class _MonthlyStackedBarChart extends StatelessWidget {
  const _MonthlyStackedBarChart({
    required this.title,
    required this.points,
  });

  final String title;
  final List<_MonthlyFinancePoint> points;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = ThudoColors.of(context);
    final tokens = ThudoThemeExtension.of(context);
    final hasTax = points.any((p) => p.taxYuan > 0);

    return ThudoSurface(
      padding: const EdgeInsets.fromLTRB(16, 13, 16, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  title,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: colors.ink,
                  ),
                ),
              ),
              _ChartLegendDot(color: colors.primary, label: '实发'),
              if (hasTax) ...[
                const SizedBox(width: 10),
                _ChartLegendDot(color: tokens.warning, label: '扣税/扣除'),
              ],
            ],
          ),
          const SizedBox(height: 12),
          SizedBox(
            height: 148,
            child: CustomPaint(
              painter: _MonthlyStackedBarPainter(
                points: points,
                netColor: colors.primary,
                taxColor: tokens.warning,
                gridColor: colors.border.withValues(alpha: 0.65),
                labelColor: colors.muted,
                valueColor: colors.ink,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ChartLegendDot extends StatelessWidget {
  const _ChartLegendDot({required this.color, required this.label});

  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) {
    final colors = ThudoColors.of(context);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(2.5),
          ),
        ),
        const SizedBox(width: 4),
        Text(
          label,
          style: Theme.of(
            context,
          ).textTheme.labelSmall?.copyWith(color: colors.muted),
        ),
      ],
    );
  }
}

class _MonthlyStackedBarPainter extends CustomPainter {
  const _MonthlyStackedBarPainter({
    required this.points,
    required this.netColor,
    required this.taxColor,
    required this.gridColor,
    required this.labelColor,
    required this.valueColor,
  });

  final List<_MonthlyFinancePoint> points;
  final Color netColor;
  final Color taxColor;
  final Color gridColor;
  final Color labelColor;
  final Color valueColor;

  String _compactYuan(double v) {
    if (v >= 10000) {
      return '${(v / 10000).toStringAsFixed(1)}w';
    }
    if (v >= 1000) {
      return '${(v / 1000).toStringAsFixed(1)}k';
    }
    return v.round().toString();
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (points.isEmpty || size.width <= 0 || size.height <= 0) return;

    const topPad = 20.0;
    const bottomPad = 22.0;
    const horizontalPad = 8.0;
    final chartHeight = math.max(1.0, size.height - topPad - bottomPad);
    final chartWidth = math.max(1.0, size.width - horizontalPad * 2);
    final baselineY = topPad + chartHeight;

    var maxTotal = 0.0;
    for (final p in points) {
      if (p.totalYuan > maxTotal) maxTotal = p.totalYuan;
    }
    if (maxTotal <= 0) maxTotal = 1.0;

    final gridPaint = Paint()
      ..color = gridColor
      ..strokeWidth = 0.75;
    for (var i = 0; i <= 2; i++) {
      final y = topPad + chartHeight * (i / 2);
      canvas.drawLine(
        Offset(horizontalPad, y),
        Offset(size.width - horizontalPad, y),
        gridPaint,
      );
    }

    final slotWidth = chartWidth / points.length;
    final barWidth = math.min(30.0, slotWidth * 0.56);
    final netPaint = Paint()..color = netColor;
    final taxPaint = Paint()..color = taxColor;

    for (var i = 0; i < points.length; i++) {
      final p = points[i];
      final cx = horizontalPad + slotWidth * (i + 0.5);
      final left = cx - barWidth / 2;

      final totalH = (p.totalYuan / maxTotal).clamp(0.0, 1.0) * chartHeight;
      final netH = (p.netYuan / maxTotal).clamp(0.0, 1.0) * chartHeight;
      final taxH = math.max(0.0, totalH - netH);

      if (netH > 0) {
        final netTop = baselineY - netH;
        final hasTopTax = taxH > 1.0;
        final netRect = RRect.fromRectAndCorners(
          Rect.fromLTWH(left, netTop, barWidth, netH),
          topLeft: hasTopTax ? Radius.zero : const Radius.circular(4),
          topRight: hasTopTax ? Radius.zero : const Radius.circular(4),
          bottomLeft: const Radius.circular(3),
          bottomRight: const Radius.circular(3),
        );
        canvas.drawRRect(netRect, netPaint);
      }

      if (taxH > 0.5) {
        final taxTop = baselineY - totalH;
        final taxRect = RRect.fromRectAndCorners(
          Rect.fromLTWH(left, taxTop, barWidth, math.max(2.0, taxH)),
          topLeft: const Radius.circular(4),
          topRight: const Radius.circular(4),
          bottomLeft: netH > 0 ? Radius.zero : const Radius.circular(3),
          bottomRight: netH > 0 ? Radius.zero : const Radius.circular(3),
        );
        canvas.drawRRect(taxRect, taxPaint);
      }

      if (p.totalYuan > 0) {
        final valTp = TextPainter(
          text: TextSpan(
            text: _compactYuan(p.totalYuan),
            style: TextStyle(
              color: valueColor.withValues(alpha: 0.78),
              fontSize: 9.5,
              fontWeight: FontWeight.w600,
              fontFeatures: _tabularFigures,
            ),
          ),
          textDirection: TextDirection.ltr,
          maxLines: 1,
        )..layout(maxWidth: slotWidth + 6);
        valTp.paint(
          canvas,
          Offset(cx - valTp.width / 2, math.max(0, baselineY - totalH - 14)),
        );
      }

      final lblTp = TextPainter(
        text: TextSpan(
          text: p.label,
          style: TextStyle(
            color: labelColor,
            fontSize: 10,
            fontWeight: FontWeight.w500,
            fontFeatures: _tabularFigures,
          ),
        ),
        textDirection: TextDirection.ltr,
        maxLines: 1,
      )..layout(maxWidth: slotWidth + 4);
      lblTp.paint(canvas, Offset(cx - lblTp.width / 2, baselineY + 5));
    }
  }

  @override
  bool shouldRepaint(covariant _MonthlyStackedBarPainter oldDelegate) {
    return oldDelegate.points != points ||
        oldDelegate.netColor != netColor ||
        oldDelegate.taxColor != taxColor ||
        oldDelegate.gridColor != gridColor ||
        oldDelegate.labelColor != labelColor ||
        oldDelegate.valueColor != valueColor;
  }
}

class _DashedReceiptDivider extends StatelessWidget {
  const _DashedReceiptDivider({required this.color});

  final Color color;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 1,
      width: double.infinity,
      child: CustomPaint(painter: _DashedLinePainter(color: color)),
    );
  }
}

class _DashedLinePainter extends CustomPainter {
  const _DashedLinePainter({required this.color});

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 1.0
      ..strokeCap = StrokeCap.round;
    const dashWidth = 4.5;
    const dashGap = 4.0;
    var x = 0.0;
    final y = size.height / 2;
    while (x < size.width) {
      final endX = math.min(x + dashWidth, size.width);
      canvas.drawLine(Offset(x, y), Offset(endX, y), paint);
      x += dashWidth + dashGap;
    }
  }

  @override
  bool shouldRepaint(covariant _DashedLinePainter oldDelegate) {
    return oldDelegate.color != color;
  }
}

class _FinanceScrollFrame extends StatelessWidget {
  const _FinanceScrollFrame({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
      children: [
        Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1120),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: children,
            ),
          ),
        ),
      ],
    );
  }
}

class _FinanceMetricTile extends StatelessWidget {
  const _FinanceMetricTile({
    required this.label,
    required this.value,
    required this.accent,
  });

  final String label;
  final String value;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = ThudoColors.of(context);
    return ThudoSurface(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: theme.textTheme.bodySmall?.copyWith(color: colors.muted),
          ),
          const SizedBox(height: 6),
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.titleMedium?.copyWith(
              color: accent,
              fontWeight: FontWeight.w700,
              fontFeatures: _tabularFigures,
            ),
          ),
        ],
      ),
    );
  }
}

class _InlineStat extends StatelessWidget {
  const _InlineStat({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = ThudoColors.of(context);
    return Text(
      '$label $value',
      style: theme.textTheme.bodySmall?.copyWith(
        color: colors.muted,
        fontFeatures: _tabularFigures,
      ),
    );
  }
}

class _StatusBadge extends StatelessWidget {
  const _StatusBadge({
    required this.label,
    required this.background,
    required this.foreground,
  });

  final String label;
  final Color background;
  final Color foreground;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        child: Text(
          label,
          style: Theme.of(context).textTheme.labelSmall?.copyWith(
            color: foreground,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
  }
}

class _DetailRow extends StatelessWidget {
  const _DetailRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = ThudoColors.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 76,
            child: Text(
              label,
              style: theme.textTheme.bodySmall?.copyWith(color: colors.muted),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: theme.textTheme.bodySmall?.copyWith(
                color: colors.ink,
                fontFeatures: _tabularFigures,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _FinanceLoadingView extends StatelessWidget {
  const _FinanceLoadingView({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return _FinanceScrollFrame(
      children: [
        const SizedBox(height: 64),
        Center(
          child: Column(
            children: [
              const ThudoActivityIndicator(),
              const SizedBox(height: 14),
              Text(
                label,
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: ThudoColors.of(context).muted,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _FinanceEmptyCard extends StatelessWidget {
  const _FinanceEmptyCard({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onRefresh,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final Future<void> Function() onRefresh;

  @override
  Widget build(BuildContext context) {
    final colors = ThudoColors.of(context);
    return ThudoSurface(
      padding: const EdgeInsets.fromLTRB(24, 28, 24, 26),
      child: Column(
        children: [
          Icon(icon, size: 34, color: colors.muted),
          const SizedBox(height: 10),
          Text(title, style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 6),
          Text(
            subtitle,
            textAlign: TextAlign.center,
            style: Theme.of(
              context,
            ).textTheme.bodySmall?.copyWith(color: colors.muted),
          ),
          const SizedBox(height: 14),
          _foruiButton(
            context,
            variant: FButtonVariant.outline,
            onPress: onRefresh,
            prefix: const Icon(Icons.refresh_rounded, size: 16),
            child: const Text('刷新'),
          ),
        ],
      ),
    );
  }
}

class _FinanceErrorView extends StatelessWidget {
  const _FinanceErrorView({required this.message, required this.onRetry});

  final String message;
  final Future<void> Function() onRetry;

  @override
  Widget build(BuildContext context) {
    return _FinanceScrollFrame(
      children: [
        ThudoSurface(
          padding: const EdgeInsets.all(22),
          child: Column(
            children: [
              const Icon(Icons.cloud_off_outlined, size: 30),
              const SizedBox(height: 8),
              Text(message, textAlign: TextAlign.center),
              const SizedBox(height: 12),
              _foruiButton(
                context,
                variant: FButtonVariant.primary,
                onPress: onRetry,
                prefix: const Icon(Icons.refresh_rounded, size: 16),
                child: const Text('重试'),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

String _formatBytes(int bytes) {
  if (bytes < 1024) return '$bytes B';
  final kb = bytes / 1024;
  if (kb < 1024) return '${kb.toStringAsFixed(1)} KB';
  final mb = kb / 1024;
  return '${mb.toStringAsFixed(2)} MB';
}


class _FinanceQuickActionsBar extends StatelessWidget {
  const _FinanceQuickActionsBar();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: Theme.of(context).dividerColor)),
      ),
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          _foruiButton(
            context,
            key: const ValueKey<String>('finance-shortcut-online-payment'),
            variant: FButtonVariant.outline,
            onPress: () => openAuthenticatedWebView(
              context,
              title: '网上交费',
              url: CampusWebViewRegistry.onlinePaymentUrl,
              subtitle: '财务服务 · 免登录直达',
            ),
            prefix: const Icon(Icons.payment_outlined, size: 16),
            child: const Text('网上交费'),
          ),
          _foruiButton(
            context,
            key: const ValueKey<String>(
              'finance-shortcut-self-service-reimbursement',
            ),
            variant: FButtonVariant.outline,
            onPress: () => openAuthenticatedWebView(
              context,
              title: '自助报账',
              url: CampusWebViewRegistry.selfServiceReimbursementUrl,
              subtitle: '财务服务 · 免登录直达',
            ),
            prefix: const Icon(Icons.receipt_long_outlined, size: 16),
            child: const Text('自助报账'),
          ),
          _foruiButton(
            context,
            key: const ValueKey<String>('finance-shortcut-travel-platform'),
            variant: FButtonVariant.outline,
            onPress: () => openAuthenticatedWebView(
              context,
              title: '差旅平台',
              url: CampusWebViewRegistry.travelPlatformUrl,
              subtitle: '财务服务 · 免登录直达',
            ),
            prefix: const Icon(Icons.flight_outlined, size: 16),
            child: const Text('差旅平台'),
          ),
          _foruiButton(
            context,
            key: const ValueKey<String>('finance-shortcut-bank-account'),
            variant: FButtonVariant.outline,
            onPress: () => openAuthenticatedWebView(
              context,
              title: '银行账号',
              url: CampusWebViewRegistry.bankAccountUrl,
              subtitle: '财务服务 · 免登录直达',
            ),
            prefix: const Icon(Icons.account_balance_outlined, size: 16),
            child: const Text('银行账号'),
          ),
        ],
      ),
    );
  }
}


Widget _foruiButton(
  BuildContext context, {
  Key? key,
  required FButtonVariant variant,
  FButtonSizeVariant size = FButtonSizeVariant.sm,
  required VoidCallback? onPress,
  Widget? prefix,
  required Widget child,
}) {
  final button = FButton(
    key: key,
    variant: variant,
    size: size,
    mainAxisSize: MainAxisSize.min,
    onPress: onPress,
    prefix: prefix,
    child: child,
  );
  if (hasForuiTheme(context)) return button;
  final isDark = Theme.of(context).brightness == Brightness.dark;
  return FTheme(
    data: isDark ? FTheme.neutral.dark.touch : FTheme.neutral.light.touch,
    child: button,
  );
}
