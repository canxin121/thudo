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
import '../../state/student_capabilities_controller.dart';
import 'invoice_preview_page.dart';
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
    final canViewGraduateIncome = ref
        .watch(featureAvailabilityProvider('graduate_income_result'))
        .available;
    return ThudoPageScaffold(
      title: const Text('研究生补助'),
      actions: [
        const _FinanceQuickActionsMenuButton(),
        if (canViewGraduateIncome)
          ThudoIconButton(
            tooltip: '刷新研究生补助',
            onPressed: () =>
                ref.read(graduateIncomeProvider.notifier).refresh(),
            icon: const Icon(Icons.refresh_rounded),
          ),
      ],
      child: const ThudoCapabilityGate(
        apiId: 'graduate_income_result',
        featureName: '研究生补助',
        child: _GraduateIncomeTab(),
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
        const _FinanceQuickActionsMenuButton(),
        ThudoIconButton(
          tooltip: '刷新银行缴费流水',
          onPressed: () =>
              ref.read(bankPaymentLedgerProvider.notifier).refresh(),
          icon: const Icon(Icons.refresh_rounded),
        ),
      ],
      child: const _BankLedgerTab(),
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
        const _FinanceQuickActionsMenuButton(),
        ThudoIconButton(
          tooltip: '刷新电子发票',
          onPressed: () => ref.read(invoiceListProvider.notifier).refresh(),
          icon: const Icon(Icons.refresh_rounded),
        ),
      ],
      child: _InvoiceListTab(
        p3Gateway: p3Gateway,
        invoiceRefResolver: invoiceRefResolver,
        savePathPicker: savePathPicker,
        fileOpener: fileOpener,
      ),
    );
  }
}

typedef FinancePaymentWebViewOpener =
    Future<void> Function(
      BuildContext context, {
      required String title,
      required String url,
      String? subtitle,
    });

class FinancePage extends ConsumerStatefulWidget {
  const FinancePage({
    super.key,
    this.initialTabIndex = 0,
    this.p3Gateway,
    this.invoiceRefResolver,
    this.savePathPicker,
    this.fileOpener,
    this.onOpenPaymentWebView,
  });

  final int initialTabIndex;
  final P3CampusRuntimeGateway? p3Gateway;
  final Future<InvoiceRef?> Function(invoice_sdk.InvoiceRecord record)?
  invoiceRefResolver;
  final Future<String?> Function(String suggestedName)? savePathPicker;
  final Future<bool> Function(String filePath)? fileOpener;
  final FinancePaymentWebViewOpener? onOpenPaymentWebView;

  @override
  ConsumerState<FinancePage> createState() => _FinancePageState();
}

class _FinancePageState extends ConsumerState<FinancePage> {
  late int _tabIndex;

  @override
  void initState() {
    super.initState();
    _tabIndex = widget.initialTabIndex.clamp(0, 3).toInt();
  }

  Future<void> _refreshCurrentTab(bool showGraduateIncome) {
    final effectiveIndex = showGraduateIncome
        ? _tabIndex.clamp(0, 3).toInt()
        : (_tabIndex.clamp(0, 2).toInt() + 1);
    final includeGradSummary =
        showGraduateIncome &&
        ref
            .read(featureAvailabilityProvider('bank_graduate_income_summary'))
            .available;
    return switch (effectiveIndex) {
      0 => ref.read(graduateIncomeProvider.notifier).refresh(),
      1 => ref.read(bankPaymentLedgerProvider.notifier).refresh(),
      2 => ref.read(invoiceListProvider.notifier).refresh(),
      _ => Future.wait<void>([
        ref.read(tuitionPaymentInfoProvider.notifier).refresh(),
        ref.read(bankAccountInfoProvider.notifier).refresh(),
        ref.read(dormFeeInfoProvider.notifier).refresh(),
        ref.read(stipendAidQueryProvider.notifier).refresh(),
        if (includeGradSummary)
          ref.read(graduateIncomeSummaryProvider.notifier).refresh(),
        ref.read(medicalInsuranceInfoProvider.notifier).refresh(),
        ref.read(financeComprehensiveSummaryProvider.notifier).refresh(),
      ]),
    };
  }

  @override
  Widget build(BuildContext context) {
    final showGraduateIncome = ref
        .watch(featureAvailabilityProvider('graduate_income_result'))
        .available;
    final tabs = <ThudoTabItem>[
      if (showGraduateIncome)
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
      ThudoTabItem(
        label: '综合财务',
        child: _BankExtendedQueriesTab(
          onOpenPaymentWebView: widget.onOpenPaymentWebView,
        ),
      ),
    ];
    final clampedIndex = _tabIndex.clamp(0, tabs.length - 1).toInt();

    return ThudoPageScaffold(
      title: const Text('财务与补助'),
      actions: [
        const _FinanceQuickActionsMenuButton(),
        ThudoIconButton(
          tooltip: '刷新当前页面',
          onPressed: () => _refreshCurrentTab(showGraduateIncome),
          icon: const Icon(Icons.refresh_rounded),
        ),
      ],
      child: ThudoTabs(
        index: clampedIndex,
        onChanged: (index) => setState(() => _tabIndex = index),
        scrollable: true,
        expands: true,
        tabs: tabs,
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
      child: Column(
        children: [
          ThudoFixedProgressSlot(
            active: asyncResult.isLoading && asyncResult.hasValue,
          ),
          Expanded(
            child: asyncResult.when(
              skipLoadingOnRefresh: true,
              skipLoadingOnReload: true,
              loading: () => const SingleChildScrollView(
                physics: AlwaysScrollableScrollPhysics(),
                padding: EdgeInsets.fromLTRB(16, 12, 16, 24),
                child: ThudoFinanceTabSkeleton(),
              ),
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
          ),
        ],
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

    final rangeBar = Wrap(
      spacing: 6,
      runSpacing: 6,
      children: [
        ThudoFilterPill(
          label: '近一年',
          selected: isLastYear,
          expand: false,
          onPressed: () => onSelectRange(lastYearBegin, todayEnd),
        ),
        ThudoFilterPill(
          label: '${now.year} 年',
          selected: isThisYear,
          expand: false,
          onPressed: () => onSelectRange(thisYearBegin, todayEnd),
        ),
        ThudoFilterPill(
          label: '${now.year - 1} 年',
          selected: isLastCalendar,
          expand: false,
          onPressed: () => onSelectRange(lastCalendarBegin, lastCalendarEnd),
        ),
        ThudoFilterPill(
          key: const ValueKey('graduate-income-custom-range'),
          label: isCustomRange
              ? '自定义：$formattedBegin ~ $formattedEnd'
              : '自定义范围',
          selected: isCustomRange,
          expand: false,
          onPressed: () => _pickCustomRange(context, now),
        ),
      ],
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
        const SizedBox(height: 8),
        ThudoCardGrid(
          minCardWidth: 100,
          maxColumns: 3,
          gap: 8,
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
          const SizedBox(height: 8),
          _MonthlyStackedBarChart(
            title: '月度补助发放趋势',
            points: monthlyPoints,
          ),
        ],
        const SizedBox(height: 10),
        ThudoCardGrid(
          minCardWidth: 380,
          maxColumns: 2,
          gap: 10,
          equalHeights: false,
          children: [
            for (final record in page.records)
              _GraduateIncomeCard(record: record),
          ],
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
    final netVal =
        (record.afterTaxCents ?? record.beforeTaxCents)?.toDouble() ?? 0.0;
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
              width: 3.5,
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
                  horizontal: 13,
                  vertical: 10,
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
                            borderRadius: BorderRadius.circular(9),
                          ),
                          child: SizedBox.square(
                            dimension: 32,
                            child: Icon(
                              Icons.savings_outlined,
                              size: 16,
                              color: colors.primary,
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                record.name.isEmpty ? '研究生补助' : record.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.titleSmall?.copyWith(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              if (subtitleParts.isNotEmpty) ...[
                                const SizedBox(height: 2),
                                Text(
                                  subtitleParts.join(' · '),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.labelSmall?.copyWith(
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
                          textAlign: TextAlign.right,
                          style: theme.textTheme.titleLarge?.copyWith(
                            fontSize: 18,
                            color: colors.primary,
                            fontWeight: FontWeight.w800,
                            letterSpacing: -0.3,
                            fontFeatures: _tabularFigures,
                          ),
                        ),
                      ],
                    ),
                    if (record.beforeTaxCents != null ||
                        record.taxCents != null) ...[
                      const SizedBox(height: 7),
                      Wrap(
                        spacing: 12,
                        runSpacing: 3,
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
                      const SizedBox(height: 6),
                      Row(
                        children: [
                          Expanded(
                            child: ThudoSegmentedBar(
                              height: 4,
                              gap: 2,
                              borderRadius: 2,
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
      child: Column(
        children: [
          ThudoFixedProgressSlot(
            active: asyncResult.isLoading && asyncResult.hasValue,
          ),
          Expanded(
            child: asyncResult.when(
              skipLoadingOnRefresh: true,
              skipLoadingOnReload: true,
              loading: () => const SingleChildScrollView(
                physics: AlwaysScrollableScrollPhysics(),
                padding: EdgeInsets.fromLTRB(16, 12, 16, 24),
                child: ThudoFinanceTabSkeleton(),
              ),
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
          ),
        ],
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

    final switcher = Align(
      alignment: Alignment.centerLeft,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 360),
        child: SegmentedButton<bank_sdk.BankLedger>(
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
        ),
      ),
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
        const SizedBox(height: 8),
        ThudoCardGrid(
          minCardWidth: 100,
          maxColumns: 3,
          gap: 8,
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
          const SizedBox(height: 8),
          _MonthlyStackedBarChart(
            title: '月度代发流水趋势',
            points: monthlyPoints,
          ),
        ],
        const SizedBox(height: 10),
        for (final section in ledger.months) ...[
          Padding(
            padding: const EdgeInsets.only(bottom: 6, top: 2),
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
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: ThudoCardGrid(
              minCardWidth: 380,
              maxColumns: 2,
              gap: 10,
              equalHeights: false,
              children: [
                for (final receipt in section.receipts)
                  _BankReceiptCard(receipt: receipt),
              ],
            ),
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
    final netVal =
        (receipt.actualCents ?? receipt.totalCents)?.toDouble() ?? 0.0;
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
              width: 3.5,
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
                  horizontal: 13,
                  vertical: 10,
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
                            borderRadius: BorderRadius.circular(9),
                          ),
                          child: SizedBox.square(
                            dimension: 32,
                            child: Icon(
                              Icons.account_balance_outlined,
                              size: 16,
                              color: colors.primary,
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.titleSmall?.copyWith(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              if (metaParts.isNotEmpty) ...[
                                const SizedBox(height: 2),
                                Text(
                                  metaParts.join(' · '),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.labelSmall?.copyWith(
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
                          textAlign: TextAlign.right,
                          style: theme.textTheme.titleLarge?.copyWith(
                            fontSize: 18,
                            color: colors.primary,
                            fontWeight: FontWeight.w800,
                            letterSpacing: -0.3,
                            fontFeatures: _tabularFigures,
                          ),
                        ),
                      ],
                    ),
                    if (receipt.description.isNotEmpty) ...[
                      const SizedBox(height: 5),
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
                      const SizedBox(height: 7),
                      Wrap(
                        spacing: 12,
                        runSpacing: 3,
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
                      const SizedBox(height: 6),
                      Row(
                        children: [
                          Expanded(
                            child: ThudoSegmentedBar(
                              height: 4,
                              gap: 2,
                              borderRadius: 2,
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

  void _openInvoicePreview(
    BuildContext context,
    invoice_sdk.InvoiceRecord record,
  ) {
    Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => InvoicePreviewPage(
          record: record,
          fileOpener: widget.fileOpener,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final asyncResult = ref.watch(invoiceListProvider);
    final notifier = ref.read(invoiceListProvider.notifier);

    return RefreshIndicator(
      onRefresh: notifier.refresh,
      child: Column(
        children: [
          ThudoFixedProgressSlot(
            active: asyncResult.isLoading && asyncResult.hasValue,
          ),
          Expanded(
            child: asyncResult.when(
              skipLoadingOnRefresh: true,
              skipLoadingOnReload: true,
              loading: () => const SingleChildScrollView(
                physics: AlwaysScrollableScrollPhysics(),
                padding: EdgeInsets.fromLTRB(16, 12, 16, 24),
                child: ThudoListSkeleton(itemCount: 5, showLeadingAccent: true),
              ),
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
                onPreviewPdf: (record) => _openInvoicePreview(context, record),
                onOpenInvoice: (record) => showThudoDialog<void>(
                  context: context,
                  builder: (_) => _InvoiceDetailDialog(record: record),
                ),
              ),
            ),
          ),
        ],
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
    required this.onPreviewPdf,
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
  final ValueChanged<invoice_sdk.InvoiceRecord> onPreviewPdf;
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
          gap: 8,
          equalHeights: true,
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
        const SizedBox(height: 10),
        ThudoCardGrid(
          minCardWidth: 380,
          maxColumns: 2,
          gap: 10,
          equalHeights: false,
          children: [
            for (final record in page.records)
              Builder(
                builder: (context) {
                  final key = _invoiceRecordKey(record);
                  return _InvoiceRecordCard(
                    record: record,
                    recordKey: key,
                    downloading: downloadingKeys.contains(key),
                    savedPdf: savedPdfs[key],
                    downloadError: downloadErrors[key],
                    onDownloadPdf: () => onDownloadPdf(record),
                    onOpenSavedPdf: () => onOpenSavedPdf(key),
                    onCopySavedPdfPath: () => onCopySavedPdfPath(key),
                    onOpenWebView: onOpenWebView,
                    onPreviewPdf: () => onPreviewPdf(record),
                    onTap: () => onOpenInvoice(record),
                  );
                },
              ),
          ],
        ),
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
                padding: const EdgeInsets.symmetric(horizontal: 12),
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
    required this.onPreviewPdf,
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
  final VoidCallback onPreviewPdf;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = ThudoColors.of(context);
    final title = record.title.isNotEmpty
        ? record.title
        : (record.paymentItem.isNotEmpty ? record.paymentItem : '电子发票');
    final metaParts = <String>[
      if (record.paymentItem.isNotEmpty && record.paymentItem != title)
        record.paymentItem,
      if (record.issuerDepartment.isNotEmpty) record.issuerDepartment,
      if (record.issuedOn.isNotEmpty) record.issuedOn,
    ];
    final extraDetails = <String>[
      if (record.businessNo.isNotEmpty) '业务号 ${record.businessNo}',
      if (record.billAmountCents != record.invoiceAmountCents &&
          record.billAmountCents > BigInt.zero)
        '账单 ${formatFinanceCents(record.billAmountCents)}',
      if (record.taxAmountCents > BigInt.zero)
        '税额 ${formatFinanceCents(record.taxAmountCents)}',
    ];
    final hasReference =
        record.referenceId != null && record.referenceId!.isNotEmpty;

    return ThudoSurface(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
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
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    if (metaParts.isNotEmpty) ...[
                      const SizedBox(height: 3),
                      Text(
                        metaParts.join(' · '),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.labelSmall?.copyWith(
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
                    textAlign: TextAlign.right,
                    style: theme.textTheme.titleLarge?.copyWith(
                      fontSize: 18,
                      color: record.redLetter ? colors.danger : colors.primary,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.3,
                      fontFeatures: _tabularFigures,
                    ),
                  ),
                  const SizedBox(height: 3),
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
          const SizedBox(height: 7),
          _DashedReceiptDivider(color: colors.border),
          const SizedBox(height: 7),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              if (record.kind.isNotEmpty)
                ThudoStatusPill(
                  label: record.kind,
                  tone: ThudoStatusTone.neutral,
                  compact: true,
                ),
              if (record.invoiceNo.isNotEmpty)
                Text(
                  '票号 ${record.invoiceNo}',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: colors.faint,
                    fontFeatures: _tabularFigures,
                  ),
                ),
              for (final detail in extraDetails)
                Text(
                  detail,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: colors.muted,
                    fontFeatures: _tabularFigures,
                  ),
                ),
            ],
          ),
          if (record.note.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              '备注：${record.note}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.labelSmall?.copyWith(
                color: colors.muted,
              ),
            ),
          ],
          if (hasReference) ...[
            const SizedBox(height: 7),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                _foruiButton(
                  context,
                  key: ValueKey<String>('invoice-preview-pdf-$recordKey'),
                  variant: FButtonVariant.primary,
                  onPress: onPreviewPdf,
                  prefix: const Icon(Icons.picture_as_pdf_outlined, size: 16),
                  child: const Text('预览 PDF'),
                ),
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
          ThudoAnimatedReveal(
            visible: savedPdf != null || downloadError != null,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (savedPdf != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    '已保存 PDF（${_formatBytes(savedPdf!.bytesWritten)}）',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colors.primary,
                      fontFeatures: _tabularFigures,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: [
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
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colors.danger,
                    ),
                  ),
                ],
              ],
            ),
          ),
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
          width: (MediaQuery.sizeOf(context).width - 48).clamp(260.0, 460.0),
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
                            Align(
                              alignment: Alignment.centerLeft,
                              child: _foruiButton(
                                context,
                                variant: FButtonVariant.secondary,
                                onPress: () => _saveDocumentToDisk(_document!),
                                prefix: const Icon(
                                  Icons.save_alt_rounded,
                                  size: 14,
                                ),
                                child: const Text('保存到本地'),
                              ),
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
        if (hasReference)
          _foruiButton(
            context,
            key: const Key('invoice_detail_preview_button'),
            variant: FButtonVariant.secondary,
            onPress: () {
              final navigator = Navigator.of(context);
              final loadedDoc = _document;
              navigator.pop();
              navigator.push<void>(
                MaterialPageRoute<void>(
                  builder: (_) => InvoicePreviewPage(
                    record: record,
                    initialDocument: loadedDoc,
                  ),
                ),
              );
            },
            prefix: const Icon(Icons.picture_as_pdf_outlined, size: 16),
            child: const Text('App 内预览'),
          ),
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
      padding: const EdgeInsets.fromLTRB(13, 9, 13, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  title,
                  style: theme.textTheme.labelLarge?.copyWith(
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
          const SizedBox(height: 6),
          SizedBox(
            height: 108,
            child: TweenAnimationBuilder<double>(
              tween: Tween<double>(begin: 0.0, end: 1.0),
              duration: ThudoMotion.durationOf(context, ThudoMotion.slow),
              curve: ThudoMotion.standard,
              builder: (context, progress, _) => CustomPaint(
                painter: _MonthlyStackedBarPainter(
                  points: points,
                  netColor: colors.primary,
                  taxColor: tokens.warning,
                  gridColor: colors.border.withValues(alpha: 0.65),
                  labelColor: colors.muted,
                  valueColor: colors.ink,
                  progress: progress,
                ),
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
    this.progress = 1.0,
  });

  final List<_MonthlyFinancePoint> points;
  final Color netColor;
  final Color taxColor;
  final Color gridColor;
  final Color labelColor;
  final Color valueColor;
  final double progress;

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

    const topPad = 15.0;
    const bottomPad = 18.0;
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

      final totalH =
          (p.totalYuan / maxTotal).clamp(0.0, 1.0) * chartHeight * progress;
      final netH =
          (p.netYuan / maxTotal).clamp(0.0, 1.0) * chartHeight * progress;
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
        oldDelegate.valueColor != valueColor ||
        oldDelegate.progress != progress;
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
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 24),
      children: [
        Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1440),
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
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Row(
            children: [
              Container(
                width: 6,
                height: 6,
                decoration: BoxDecoration(
                  color: accent,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 5),
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: colors.muted,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 3),
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.titleMedium?.copyWith(
              color: accent,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.2,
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


enum _FinanceQuickAction {
  onlinePayment,
  selfServiceReimbursement,
  travelPlatform,
  bankAccount,
}

class _FinanceQuickActionsMenuButton extends StatelessWidget {
  const _FinanceQuickActionsMenuButton();

  @override
  Widget build(BuildContext context) {
    final colors = ThudoColors.of(context);
    final textTheme = Theme.of(context).textTheme;
    return Material(
      type: MaterialType.transparency,
      child: PopupMenuButton<_FinanceQuickAction>(
        key: const ValueKey<String>('finance-quick-actions-menu-btn'),
        tooltip: '财务直达',
        onSelected: (action) {
          switch (action) {
            case _FinanceQuickAction.onlinePayment:
              openAuthenticatedWebView(
                context,
                title: '网上交费',
                url: CampusWebViewRegistry.onlinePaymentUrl,
                subtitle: '财务服务 · 免登录直达',
              );
            case _FinanceQuickAction.selfServiceReimbursement:
              openAuthenticatedWebView(
                context,
                title: '自助报账',
                url: CampusWebViewRegistry.selfServiceReimbursementUrl,
                subtitle: '财务服务 · 免登录直达',
              );
            case _FinanceQuickAction.travelPlatform:
              openAuthenticatedWebView(
                context,
                title: '差旅平台',
                url: CampusWebViewRegistry.travelPlatformUrl,
                subtitle: '财务服务 · 免登录直达',
              );
            case _FinanceQuickAction.bankAccount:
              openAuthenticatedWebView(
                context,
                title: '银行账号',
                url: CampusWebViewRegistry.bankAccountUrl,
                subtitle: '财务服务 · 免登录直达',
              );
          }
        },
        itemBuilder: (context) => const [
          PopupMenuItem(
            key: ValueKey<String>('finance-shortcut-online-payment'),
            value: _FinanceQuickAction.onlinePayment,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.payment_outlined, size: 18),
                SizedBox(width: 8),
                Text('网上交费'),
              ],
            ),
          ),
          PopupMenuItem(
            key: ValueKey<String>('finance-shortcut-self-service-reimbursement'),
            value: _FinanceQuickAction.selfServiceReimbursement,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.receipt_long_outlined, size: 18),
                SizedBox(width: 8),
                Text('自助报账'),
              ],
            ),
          ),
          PopupMenuItem(
            key: ValueKey<String>('finance-shortcut-travel-platform'),
            value: _FinanceQuickAction.travelPlatform,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.flight_outlined, size: 18),
                SizedBox(width: 8),
                Text('差旅平台'),
              ],
            ),
          ),
          PopupMenuItem(
            key: ValueKey<String>('finance-shortcut-bank-account'),
            value: _FinanceQuickAction.bankAccount,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.account_balance_outlined, size: 18),
                SizedBox(width: 8),
                Text('银行账号'),
              ],
            ),
          ),
        ],
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            color: colors.surfaceSubtle,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: colors.border),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.open_in_new_rounded, size: 15, color: colors.ink),
              const SizedBox(width: 5),
              Text(
                '财务直达',
                style: textTheme.labelMedium?.copyWith(
                  color: colors.ink,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(width: 2),
              Icon(Icons.arrow_drop_down_rounded, size: 16, color: colors.muted),
            ],
          ),
        ),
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

// ---------------------------------------------------------------------------
// Extended Read-Only Finance Tab (7 BankClient wave-3 queries)
// ---------------------------------------------------------------------------

enum _ExtendedFinanceFilter {
  all('全部'),
  tuition('交费信息'),
  bankAccount('银行账号'),
  dormFee('住宿费'),
  stipend('助学金'),
  gradSummary('收入汇总'),
  medical('医疗保险'),
  comprehensive('财务综合');

  const _ExtendedFinanceFilter(this.label);
  final String label;
}

class _BankExtendedQueriesTab extends ConsumerStatefulWidget {
  const _BankExtendedQueriesTab({this.onOpenPaymentWebView});

  final FinancePaymentWebViewOpener? onOpenPaymentWebView;

  @override
  ConsumerState<_BankExtendedQueriesTab> createState() =>
      _BankExtendedQueriesTabState();
}

class _BankExtendedQueriesTabState
    extends ConsumerState<_BankExtendedQueriesTab> {
  _ExtendedFinanceFilter _filter = _ExtendedFinanceFilter.all;

  Future<void> _openCanonicalPaymentPortal({
    required String flowKey,
    required String title,
    required String fallbackUrl,
  }) async {
    final resolvedUrl = await CampusWebViewRegistry.resolveHighRiskUrl(
      flowKey,
      fallbackUrl: fallbackUrl,
    );
    if (!mounted) return;
    final opener = widget.onOpenPaymentWebView;
    if (opener != null) {
      await opener(
        context,
        title: title,
        url: resolvedUrl,
        subtitle: '官方缴费门户 · WebView 安全跳转',
      );
      return;
    }
    await openAuthenticatedWebView(
      context,
      title: title,
      url: resolvedUrl,
      subtitle: '官方缴费门户 · WebView 安全跳转',
    );
  }

  Future<void> _openDirectPortal({
    required String title,
    required String url,
  }) async {
    final trimmed = url.trim();
    if (trimmed.isEmpty) return;
    final opener = widget.onOpenPaymentWebView;
    if (opener != null) {
      await opener(
        context,
        title: title,
        url: trimmed,
        subtitle: '财务综合服务 · WebView',
      );
      return;
    }
    await openAuthenticatedWebView(
      context,
      title: title,
      url: trimmed,
      subtitle: '财务综合服务 · WebView',
    );
  }

  bool _canViewGradSummary(WidgetRef ref) =>
      ref
          .read(featureAvailabilityProvider('graduate_income_result'))
          .available &&
      ref
          .read(featureAvailabilityProvider('bank_graduate_income_summary'))
          .available;

  Future<void> _refreshAll() => Future.wait<void>([
    ref.read(tuitionPaymentInfoProvider.notifier).refresh(),
    ref.read(bankAccountInfoProvider.notifier).refresh(),
    ref.read(dormFeeInfoProvider.notifier).refresh(),
    ref.read(stipendAidQueryProvider.notifier).refresh(),
    if (_canViewGradSummary(ref))
      ref.read(graduateIncomeSummaryProvider.notifier).refresh(),
    ref.read(medicalInsuranceInfoProvider.notifier).refresh(),
    ref.read(financeComprehensiveSummaryProvider.notifier).refresh(),
  ]);

  bool _show(_ExtendedFinanceFilter section) =>
      _filter == _ExtendedFinanceFilter.all || _filter == section;

  @override
  Widget build(BuildContext context) {
    final tuitionAsync = ref.watch(tuitionPaymentInfoProvider);
    final bankAccountAsync = ref.watch(bankAccountInfoProvider);
    final dormFeeAsync = ref.watch(dormFeeInfoProvider);
    final showGradSummary =
        ref
            .watch(featureAvailabilityProvider('graduate_income_result'))
            .available &&
        ref
            .watch(featureAvailabilityProvider('bank_graduate_income_summary'))
            .available;
    final stipendAsync = ref.watch(stipendAidQueryProvider);
    final gradSummaryAsync = showGradSummary
        ? ref.watch(graduateIncomeSummaryProvider)
        : null;
    final medicalAsync = ref.watch(medicalInsuranceInfoProvider);
    final comprehensiveAsync = ref.watch(financeComprehensiveSummaryProvider);

    return RefreshIndicator(
      onRefresh: _refreshAll,
      child: _FinanceScrollFrame(
        children: [
          ThudoSurface(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      Icons.verified_user_outlined,
                      size: 18,
                      color: Theme.of(context).colorScheme.primary,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        '只读财务查询 · 缴费请跳转官方安全页面',
                        style: Theme.of(context).textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  '本页仅提供账单、银行账号（脱敏）、助学金、收入汇总及医保等只读查询，不包含任何原生转账或扣款操作。',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    _foruiButton(
                      context,
                      key: const ValueKey<String>(
                        'finance-extended-pay-tuition-dorm',
                      ),
                      variant: FButtonVariant.primary,
                      onPress: () => _openCanonicalPaymentPortal(
                        flowKey: CampusWebViewRegistry.flowTuitionAndDormPayment,
                        title: '学费与住宿费缴纳',
                        fallbackUrl:
                            CampusWebViewRegistry.tuitionAndDormPaymentUrl,
                      ),
                      prefix: const Icon(Icons.open_in_new_rounded, size: 15),
                      child: const Text('前往学费与住宿费缴纳'),
                    ),
                    _foruiButton(
                      context,
                      key: const ValueKey<String>(
                        'finance-extended-pay-fee-hall',
                      ),
                      variant: FButtonVariant.outline,
                      onPress: () => _openCanonicalPaymentPortal(
                        flowKey: CampusWebViewRegistry.flowElectronicFeeHall,
                        title: '电子收费大厅',
                        fallbackUrl: CampusWebViewRegistry.electronicFeeHallUrl,
                      ),
                      prefix: const Icon(Icons.account_balance_rounded, size: 15),
                      child: const Text('电子收费大厅'),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final item in _ExtendedFinanceFilter.values)
                if (showGradSummary ||
                    item != _ExtendedFinanceFilter.gradSummary)
                  ThudoFilterPill(
                    label: item.label,
                    selected: _filter == item,
                    expand: false,
                    onPressed: () => setState(() => _filter = item),
                  ),
            ],
          ),
          const SizedBox(height: 12),
          if (_show(_ExtendedFinanceFilter.tuition)) ...[
            _ExtendedFinanceSectionCard(
              cardKey: const ValueKey<String>('finance-card-tuition'),
              title: '交费信息查询',
              icon: Icons.school_outlined,
              asyncValue: tuitionAsync,
              onRetry: () =>
                  ref.read(tuitionPaymentInfoProvider.notifier).refresh(),
              trailingAction: _foruiButton(
                context,
                variant: FButtonVariant.outline,
                onPress: () => _openCanonicalPaymentPortal(
                  flowKey: CampusWebViewRegistry.flowTuitionAndDormPayment,
                  title: '学费与住宿费缴纳',
                  fallbackUrl: CampusWebViewRegistry.tuitionAndDormPaymentUrl,
                ),
                prefix: const Icon(Icons.payment_outlined, size: 14),
                child: const Text('去缴费'),
              ),
              builder: (context, data) => _buildTuitionBody(context, data),
            ),
            const SizedBox(height: 12),
          ],
          if (_show(_ExtendedFinanceFilter.bankAccount)) ...[
            _ExtendedFinanceSectionCard(
              cardKey: const ValueKey<String>('finance-card-bank-account'),
              title: '绑定银行账号（脱敏展示）',
              icon: Icons.credit_card_outlined,
              asyncValue: bankAccountAsync,
              onRetry: () =>
                  ref.read(bankAccountInfoProvider.notifier).refresh(),
              builder: (context, data) => _buildBankAccountBody(context, data),
            ),
            const SizedBox(height: 12),
          ],
          if (_show(_ExtendedFinanceFilter.dormFee)) ...[
            _ExtendedFinanceSectionCard(
              cardKey: const ValueKey<String>('finance-card-dorm-fee'),
              title: '住宿费账单',
              icon: Icons.apartment_outlined,
              asyncValue: dormFeeAsync,
              onRetry: () => ref.read(dormFeeInfoProvider.notifier).refresh(),
              trailingAction: _foruiButton(
                context,
                variant: FButtonVariant.outline,
                onPress: () => _openCanonicalPaymentPortal(
                  flowKey: CampusWebViewRegistry.flowTuitionAndDormPayment,
                  title: '学费与住宿费缴纳',
                  fallbackUrl: CampusWebViewRegistry.tuitionAndDormPaymentUrl,
                ),
                prefix: const Icon(Icons.open_in_new_rounded, size: 14),
                child: const Text('去缴费'),
              ),
              builder: (context, data) => _buildDormFeeBody(context, data),
            ),
            const SizedBox(height: 12),
          ],
          if (_show(_ExtendedFinanceFilter.stipend)) ...[
            _ExtendedFinanceSectionCard(
              cardKey: const ValueKey<String>('finance-card-stipend'),
              title: '助学金查询',
              icon: Icons.volunteer_activism_outlined,
              asyncValue: stipendAsync,
              onRetry: () =>
                  ref.read(stipendAidQueryProvider.notifier).refresh(),
              builder: (context, data) => _buildStipendBody(context, data),
            ),
            const SizedBox(height: 12),
          ],
          if (showGradSummary &&
              gradSummaryAsync != null &&
              _show(_ExtendedFinanceFilter.gradSummary)) ...[
            _ExtendedFinanceSectionCard(
              cardKey: const ValueKey<String>('finance-card-grad-summary'),
              title: '研究生收入明细汇总',
              icon: Icons.summarize_outlined,
              asyncValue: gradSummaryAsync,
              onRetry: () =>
                  ref.read(graduateIncomeSummaryProvider.notifier).refresh(),
              builder: (context, data) => _buildGradSummaryBody(context, data),
            ),
            const SizedBox(height: 12),
          ],
          if (_show(_ExtendedFinanceFilter.medical)) ...[
            _ExtendedFinanceSectionCard(
              cardKey: const ValueKey<String>('finance-card-medical'),
              title: '学生医疗保险',
              icon: Icons.health_and_safety_outlined,
              asyncValue: medicalAsync,
              onRetry: () =>
                  ref.read(medicalInsuranceInfoProvider.notifier).refresh(),
              builder: (context, data) =>
                  _buildMedicalInsuranceBody(context, data),
            ),
            const SizedBox(height: 12),
          ],
          if (_show(_ExtendedFinanceFilter.comprehensive)) ...[
            _ExtendedFinanceSectionCard(
              cardKey: const ValueKey<String>('finance-card-comprehensive'),
              title: '财务信息综合查询',
              icon: Icons.account_balance_outlined,
              asyncValue: comprehensiveAsync,
              onRetry: () => ref
                  .read(financeComprehensiveSummaryProvider.notifier)
                  .refresh(),
              trailingAction: _foruiButton(
                context,
                variant: FButtonVariant.outline,
                onPress: () => _openCanonicalPaymentPortal(
                  flowKey: CampusWebViewRegistry.flowElectronicFeeHall,
                  title: '电子收费大厅',
                  fallbackUrl: CampusWebViewRegistry.electronicFeeHallUrl,
                ),
                prefix: const Icon(Icons.open_in_new_rounded, size: 14),
                child: const Text('收费大厅'),
              ),
              builder: (context, data) =>
                  _buildComprehensiveBody(context, data),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildTuitionBody(BuildContext context, Map<String, dynamic> data) {
    final records = _asMapList(data['records']);
    final summary = _asKeyValueList(data['summary_fields']);
    if (records.isEmpty && summary.isEmpty) {
      return _emptyReadOnlyHint(context, '暂无交费信息记录');
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (summary.isNotEmpty) ...[
          _buildSummaryFieldChips(context, summary),
          const SizedBox(height: 8),
        ],
        for (final r in records) ...[
          _ExtendedRecordTile(
            title: _firstNonEmpty([r['item_name'], r['academic_year']]) ?? '交费项目',
            subtitle: _joinNonEmpty([
              _asString(r['academic_year']),
              _asString(r['payment_date']),
            ]),
            status: _asString(r['status']),
            metrics: [
              if (r['payable_cents'] != null)
                '应交 ${_formatOptionalCentsValue(r['payable_cents'])}',
              if (r['paid_cents'] != null)
                '已交 ${_formatOptionalCentsValue(r['paid_cents'])}',
              if (r['unpaid_cents'] != null)
                '欠费 ${_formatOptionalCentsValue(r['unpaid_cents'])}',
            ],
          ),
        ],
      ],
    );
  }

  Widget _buildBankAccountBody(
    BuildContext context,
    Map<String, dynamic> data,
  ) {
    final accounts = _asMapList(data['accounts']);
    final summary = _asKeyValueList(data['summary_fields']);
    if (accounts.isEmpty && summary.isEmpty) {
      return _emptyReadOnlyHint(context, '暂无已绑定银行账号记录');
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (summary.isNotEmpty) ...[
          _buildSummaryFieldChips(context, summary),
          const SizedBox(height: 8),
        ],
        for (final acc in accounts) ...[
          _ExtendedRecordTile(
            title:
                _firstNonEmpty([acc['bank_name'], acc['account_type']]) ??
                '绑定银行卡',
            subtitle: _joinNonEmpty([
              _asString(acc['account_type']),
              _asString(acc['account_holder']),
            ]),
            status: _asString(acc['status']) ?? '脱敏只读',
            metrics: [
              if (_asString(acc['masked_account_number']) != null)
                '账号 ${maskSensitiveBankAccount(_asString(acc['masked_account_number'])!)}',
            ],
          ),
        ],
      ],
    );
  }

  Widget _buildDormFeeBody(BuildContext context, Map<String, dynamic> data) {
    final records = _asMapList(data['records']);
    final summary = _asKeyValueList(data['summary_fields']);
    if (records.isEmpty && summary.isEmpty) {
      return _emptyReadOnlyHint(context, '暂无住宿费账单记录');
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (summary.isNotEmpty) ...[
          _buildSummaryFieldChips(context, summary),
          const SizedBox(height: 8),
        ],
        for (final r in records) ...[
          _ExtendedRecordTile(
            title:
                _firstNonEmpty([r['item_name'], r['building_or_room']]) ?? '住宿费',
            subtitle: _joinNonEmpty([
              _asString(r['academic_year']),
              _asString(r['building_or_room']),
              _asString(r['payment_date']),
            ]),
            status: _asString(r['status']),
            metrics: [
              if (r['payable_cents'] != null)
                '应交 ${_formatOptionalCentsValue(r['payable_cents'])}',
              if (r['paid_cents'] != null)
                '已交 ${_formatOptionalCentsValue(r['paid_cents'])}',
              if (r['unpaid_cents'] != null)
                '未交 ${_formatOptionalCentsValue(r['unpaid_cents'])}',
            ],
          ),
        ],
      ],
    );
  }

  Widget _buildStipendBody(BuildContext context, Map<String, dynamic> data) {
    final records = _asMapList(data['records']);
    final summary = _asKeyValueList(data['summary_fields']);
    if (records.isEmpty && summary.isEmpty) {
      return _emptyReadOnlyHint(context, '暂无助学金发放记录');
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (summary.isNotEmpty) ...[
          _buildSummaryFieldChips(context, summary),
          const SizedBox(height: 8),
        ],
        for (final r in records) ...[
          _ExtendedRecordTile(
            title:
                _firstNonEmpty([r['project_name'], r['category']]) ?? '助学金项目',
            subtitle: _joinNonEmpty([
              _asString(r['academic_year']),
              _asString(r['semester']),
              _asString(r['category']),
              _asString(r['issue_date']),
            ]),
            status: _asString(r['status']),
            metrics: [
              if (r['amount_cents'] != null)
                '金额 ${_formatOptionalCentsValue(r['amount_cents'])}',
            ],
          ),
        ],
      ],
    );
  }

  Widget _buildGradSummaryBody(
    BuildContext context,
    Map<String, dynamic> data,
  ) {
    final items = _asMapList(data['items']);
    final summary = _asKeyValueList(data['summary_fields']);
    final studentMeta = _joinNonEmpty([
      _asString(data['student_name']),
      _asString(data['student_id']),
      _asString(data['department']),
    ]);
    final hasTotals =
        data['total_before_tax_cents'] != null ||
        data['total_tax_cents'] != null ||
        data['total_after_tax_cents'] != null;
    if (items.isEmpty && summary.isEmpty && !hasTotals && studentMeta.isEmpty) {
      return _emptyReadOnlyHint(context, '暂无研究生收入明细汇总');
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (studentMeta.isNotEmpty) ...[
          Text(
            studentMeta,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 8),
        ],
        if (hasTotals) ...[
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              if (data['total_after_tax_cents'] != null)
                _InlineStat(
                  label: '税后合计',
                  value: _formatOptionalCentsValue(
                    data['total_after_tax_cents'],
                  ),
                ),
              if (data['total_before_tax_cents'] != null)
                _InlineStat(
                  label: '税前合计',
                  value: _formatOptionalCentsValue(
                    data['total_before_tax_cents'],
                  ),
                ),
              if (data['total_tax_cents'] != null)
                _InlineStat(
                  label: '代扣税额',
                  value: _formatOptionalCentsValue(data['total_tax_cents']),
                ),
            ],
          ),
          const SizedBox(height: 8),
        ],
        if (summary.isNotEmpty) ...[
          _buildSummaryFieldChips(context, summary),
          const SizedBox(height: 8),
        ],
        for (final item in items) ...[
          _ExtendedRecordTile(
            title:
                _firstNonEmpty([item['category'], item['department']]) ??
                '收入明细',
            subtitle: _joinNonEmpty([
              _asString(item['year_month']),
              _asString(item['department']),
            ]),
            metrics: [
              if (item['before_tax_cents'] != null)
                '税前 ${_formatOptionalCentsValue(item['before_tax_cents'])}',
              if (item['tax_cents'] != null)
                '扣税 ${_formatOptionalCentsValue(item['tax_cents'])}',
              if (item['after_tax_cents'] != null)
                '实发 ${_formatOptionalCentsValue(item['after_tax_cents'])}',
            ],
          ),
        ],
      ],
    );
  }

  Widget _buildMedicalInsuranceBody(
    BuildContext context,
    Map<String, dynamic> data,
  ) {
    final records = _asMapList(data['records']);
    final summary = _asKeyValueList(data['summary_fields']);
    if (records.isEmpty && summary.isEmpty) {
      return _emptyReadOnlyHint(context, '暂无学生医疗保险记录');
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (summary.isNotEmpty) ...[
          _buildSummaryFieldChips(context, summary),
          const SizedBox(height: 8),
        ],
        for (final r in records) ...[
          _ExtendedRecordTile(
            title:
                _firstNonEmpty([r['plan_name'], r['insurance_year']]) ??
                '学生医疗保险',
            subtitle: _joinNonEmpty([
              _asString(r['insurance_year']),
              _asString(r['effective_period']),
              _asString(r['hospital_or_clinic']),
            ]),
            status: _asString(r['status']),
            metrics: [
              if (r['fee_cents'] != null)
                '费用 ${_formatOptionalCentsValue(r['fee_cents'])}',
            ],
          ),
        ],
      ],
    );
  }

  Widget _buildComprehensiveBody(
    BuildContext context,
    Map<String, dynamic> data,
  ) {
    final summary = _asKeyValueList(data['summary_fields']);
    final links = _asMapList(data['links']);
    final userLine = _joinNonEmpty([
      _asString(data['user_name']),
      _asString(data['user_id']),
      _asString(data['department']),
    ]);
    final message = _asString(data['message']);
    if (userLine.isEmpty &&
        message == null &&
        summary.isEmpty &&
        links.isEmpty) {
      return _emptyReadOnlyHint(context, '暂无财务综合查询信息');
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (userLine.isNotEmpty) ...[
          Text(
            userLine,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 4),
        ],
        if (message != null) ...[
          Text(
            message,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 8),
        ],
        if (summary.isNotEmpty) ...[
          _buildSummaryFieldChips(context, summary),
          const SizedBox(height: 8),
        ],
        if (links.isNotEmpty)
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final link in links)
                if (_asString(link['label']) != null &&
                    _asString(link['href']) != null)
                  _foruiButton(
                    context,
                    variant: FButtonVariant.outline,
                    onPress: () => _openDirectPortal(
                      title: _asString(link['label'])!,
                      url: _asString(link['href'])!,
                    ),
                    prefix: const Icon(Icons.open_in_new_rounded, size: 14),
                    child: Text(
                      _asString(link['label'])!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
            ],
          ),
      ],
    );
  }

  Widget _buildSummaryFieldChips(
    BuildContext context,
    List<Map<String, String>> fields,
  ) {
    return Wrap(
      spacing: 8,
      runSpacing: 6,
      children: [
        for (final entry in fields)
          _InlineStat(
            label: entry['key'] ?? '',
            value: entry['value'] ?? '',
          ),
      ],
    );
  }

  Widget _emptyReadOnlyHint(BuildContext context, String text) {
    return Text(
      text,
      style: Theme.of(context).textTheme.bodySmall?.copyWith(
        color: Theme.of(context).colorScheme.onSurfaceVariant,
      ),
    );
  }
}

class _ExtendedFinanceSectionCard extends StatelessWidget {
  const _ExtendedFinanceSectionCard({
    required this.cardKey,
    required this.title,
    required this.icon,
    required this.asyncValue,
    required this.onRetry,
    required this.builder,
    this.trailingAction,
  });

  final Key cardKey;
  final String title;
  final IconData icon;
  final AsyncValue<Map<String, dynamic>> asyncValue;
  final VoidCallback onRetry;
  final Widget Function(BuildContext context, Map<String, dynamic> data)
  builder;
  final Widget? trailingAction;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return ThudoSurface(
      key: cardKey,
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 18, color: scheme.primary),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  title,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              ?trailingAction,
            ],
          ),
          const SizedBox(height: 6),
          ThudoFixedProgressSlot(
            active: asyncValue.isLoading && asyncValue.hasValue,
          ),
          const SizedBox(height: 4),
          asyncValue.when(
            skipLoadingOnRefresh: true,
            skipLoadingOnReload: true,
            loading: () => const ThudoListSkeleton(itemCount: 3, dense: true),
            error: (error, _) => Row(
              children: [
                Expanded(
                  child: Text(
                    financeFailureMessage(error),
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: scheme.error,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                _foruiButton(
                  context,
                  variant: FButtonVariant.outline,
                  onPress: onRetry,
                  child: const Text('重试'),
                ),
              ],
            ),
            data: (data) => builder(context, data),
          ),
        ],
      ),
    );
  }
}

class _ExtendedRecordTile extends StatelessWidget {
  const _ExtendedRecordTile({
    required this.title,
    this.subtitle = '',
    this.status,
    this.metrics = const <String>[],
  });

  final String title;
  final String subtitle;
  final String? status;
  final List<String> metrics;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest.withValues(alpha: 0.35),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: scheme.outlineVariant.withValues(alpha: 0.5)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  title,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              if (status != null && status!.trim().isNotEmpty)
                _StatusBadge(
                  label: status!.trim(),
                  background: scheme.primary.withValues(alpha: 0.12),
                  foreground: scheme.primary,
                ),
            ],
          ),
          if (subtitle.isNotEmpty) ...[
            const SizedBox(height: 3),
            Text(
              subtitle,
              style: theme.textTheme.bodySmall?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
          ],
          if (metrics.isNotEmpty) ...[
            const SizedBox(height: 6),
            Wrap(
              spacing: 12,
              runSpacing: 4,
              children: [
                for (final m in metrics)
                  Text(
                    m,
                    style: theme.textTheme.bodySmall?.copyWith(
                      fontWeight: FontWeight.w600,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

List<Map<String, dynamic>> _asMapList(Object? raw) {
  if (raw is! List) return const [];
  return raw
      .whereType<Map>()
      .map((item) => item.map((k, v) => MapEntry(k.toString(), v)))
      .toList(growable: false);
}

List<Map<String, String>> _asKeyValueList(Object? raw) {
  if (raw is! List) return const [];
  final out = <Map<String, String>>[];
  for (final item in raw) {
    if (item is Map) {
      final key = item['key']?.toString().trim() ?? '';
      final value = item['value']?.toString().trim() ?? '';
      if (key.isNotEmpty || value.isNotEmpty) {
        out.add({'key': key, 'value': value});
      }
    }
  }
  return out;
}

String? _asString(Object? raw) {
  if (raw == null) return null;
  final s = raw.toString().trim();
  return s.isEmpty ? null : s;
}

String? _firstNonEmpty(List<Object?> values) {
  for (final v in values) {
    final s = _asString(v);
    if (s != null) return s;
  }
  return null;
}

String _joinNonEmpty(List<String?> parts) {
  return parts
      .where((p) => p != null && p.trim().isNotEmpty)
      .map((p) => p!.trim())
      .join(' · ');
}

String _formatOptionalCentsValue(Object? raw) {
  if (raw == null) return '--';
  int? cents;
  if (raw is int) {
    cents = raw;
  } else if (raw is BigInt) {
    cents = raw.toInt();
  } else if (raw is num) {
    cents = raw.round();
  } else {
    cents = int.tryParse(raw.toString());
  }
  if (cents == null) return raw.toString();
  final sign = cents < 0 ? '-' : '';
  final abs = cents.abs();
  final yuan = abs ~/ 100;
  final fen = (abs % 100).toString().padLeft(2, '0');
  return '$sign¥$yuan.$fen';
}
