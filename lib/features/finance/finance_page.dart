import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:thukit/bank.dart' as bank_sdk;
import 'package:thukit/invoice.dart' as invoice_sdk;
import 'package:thukit/read.dart' show ReadResult;

import '../../core/widgets/thudo_responsive.dart';
import '../../core/widgets/thudo_surface.dart';
import '../../state/thukit_finance_controller.dart';
import '../overview/overview_theme.dart';

const _tabularFigures = <FontFeature>[FontFeature.tabularFigures()];

/// Standalone page for graduate income statements (`研究生补助`) with no
/// bundled category wrapper or [TabBar].
class GraduateIncomePage extends ConsumerWidget {
  const GraduateIncomePage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = ThudoColors.of(context);
    return Scaffold(
      backgroundColor: colors.background,
      appBar: AppBar(
        title: const Text('研究生补助'),
        actions: [
          IconButton(
            tooltip: '刷新研究生补助',
            onPressed: () => ref.read(graduateIncomeProvider.notifier).refresh(),
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: const _GraduateIncomeTab(),
    );
  }
}

/// Standalone page for bank payroll and payment ledgers (`银行缴费流水`) with no
/// bundled category wrapper or [TabBar].
class BankLedgerPage extends ConsumerWidget {
  const BankLedgerPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = ThudoColors.of(context);
    return Scaffold(
      backgroundColor: colors.background,
      appBar: AppBar(
        title: const Text('银行缴费流水'),
        actions: [
          IconButton(
            tooltip: '刷新银行缴费流水',
            onPressed: () =>
                ref.read(bankPaymentLedgerProvider.notifier).refresh(),
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: const _BankLedgerTab(),
    );
  }
}

/// Standalone page for issued electronic invoices (`电子发票`) with no bundled
/// category wrapper or [TabBar].
class InvoicesPage extends ConsumerWidget {
  const InvoicesPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = ThudoColors.of(context);
    return Scaffold(
      backgroundColor: colors.background,
      appBar: AppBar(
        title: const Text('电子发票'),
        actions: [
          IconButton(
            tooltip: '刷新电子发票',
            onPressed: () => ref.read(invoiceListProvider.notifier).refresh(),
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: const _InvoiceListTab(),
    );
  }
}

class FinancePage extends ConsumerStatefulWidget {
  const FinancePage({super.key, this.initialTabIndex = 0});

  final int initialTabIndex;

  @override
  ConsumerState<FinancePage> createState() => _FinancePageState();
}

class _FinancePageState extends ConsumerState<FinancePage>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(
      length: 3,
      initialIndex: widget.initialTabIndex.clamp(0, 2).toInt(),
      vsync: this,
    );
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _refreshCurrentTab() {
    return switch (_tabController.index) {
      0 => ref.read(graduateIncomeProvider.notifier).refresh(),
      1 => ref.read(bankPaymentLedgerProvider.notifier).refresh(),
      _ => ref.read(invoiceListProvider.notifier).refresh(),
    };
  }

  @override
  Widget build(BuildContext context) {
    final colors = ThudoColors.of(context);
    return Scaffold(
      backgroundColor: colors.background,
      appBar: AppBar(
        title: const Text('财务与补助'),
        actions: [
          IconButton(
            tooltip: '刷新当前页面',
            onPressed: _refreshCurrentTab,
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
        bottom: TabBar(
          controller: _tabController,
          isScrollable: true,
          tabAlignment: TabAlignment.start,
          dividerColor: Colors.transparent,
          labelPadding: const EdgeInsets.symmetric(horizontal: 16),
          tabs: const [
            Tab(text: '研究生补助'),
            Tab(text: '银行缴费'),
            Tab(text: '电子发票'),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabController,
        children: const [
          _GraduateIncomeTab(),
          _BankLedgerTab(),
          _InvoiceListTab(),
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

    final rangeBar = Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        ChoiceChip(
          label: const Text('近一年'),
          selected: currentBegin == lastYearBegin && currentEnd == todayEnd,
          onSelected: (_) => onSelectRange(lastYearBegin, todayEnd),
        ),
        ChoiceChip(
          label: Text('${now.year} 年'),
          selected: currentBegin == thisYearBegin && currentEnd == todayEnd,
          onSelected: (_) => onSelectRange(thisYearBegin, todayEnd),
        ),
        ChoiceChip(
          label: Text('${now.year - 1} 年'),
          selected:
              currentBegin == lastCalendarBegin &&
              currentEnd == lastCalendarEnd,
          onSelected: (_) => onSelectRange(lastCalendarBegin, lastCalendarEnd),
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
            subtitle: '所选时间段（$currentBegin - $currentEnd）内没有查询到补助发放记录。',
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

    return _FinanceScrollFrame(
      children: [
        rangeBar,
        const SizedBox(height: 12),
        ThudoCardGrid(
          minCardWidth: 100,
          maxColumns: 3,
          gap: 10,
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
    final subtitleParts = <String>[
      if (record.department.isNotEmpty) record.department,
      if (record.date.isNotEmpty)
        record.date
      else if (record.yearMonth.isNotEmpty)
        record.yearMonth,
    ];
    final amountText = formatFinanceCents(
      record.afterTaxCents ?? record.beforeTaxCents,
    );

    return ThudoSurface(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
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
                      record.name.isEmpty ? '研究生补助' : record.name,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    if (subtitleParts.isNotEmpty) ...[
                      const SizedBox(height: 4),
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
                  fontWeight: FontWeight.w700,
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
        ],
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

    return _FinanceScrollFrame(
      children: [
        switcher,
        const SizedBox(height: 12),
        ThudoCardGrid(
          minCardWidth: 100,
          maxColumns: 3,
          gap: 10,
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

    return ThudoSurface(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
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
                        fontWeight: FontWeight.w600,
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
            const SizedBox(height: 6),
            Text(
              receipt.description,
              style: theme.textTheme.bodySmall?.copyWith(color: colors.muted),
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
        ],
      ),
    );
  }
}

class _InvoiceListTab extends ConsumerWidget {
  const _InvoiceListTab();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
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
          onOpenInvoice: (record) => showDialog<void>(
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
    required this.onOpenInvoice,
  });

  final ReadResult<invoice_sdk.InvoicePage> result;
  final int currentPage;
  final Future<void> Function(int page) onLoadPage;
  final Future<void> Function() onRefresh;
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
        ...page.records.map(
          (record) => Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: _InvoiceRecordCard(
              record: record,
              onTap: () => onOpenInvoice(record),
            ),
          ),
        ),
        if (totalPages > 1) ...[
          const SizedBox(height: 6),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              OutlinedButton.icon(
                onPressed: currentPage > 1
                    ? () => onLoadPage(currentPage - 1)
                    : null,
                icon: const Icon(Icons.chevron_left_rounded),
                label: const Text('上一页'),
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
              OutlinedButton.icon(
                onPressed: currentPage < totalPages
                    ? () => onLoadPage(currentPage + 1)
                    : null,
                icon: const Icon(Icons.chevron_right_rounded),
                label: const Text('下一页'),
              ),
            ],
          ),
        ],
      ],
    );
  }
}

class _InvoiceRecordCard extends StatelessWidget {
  const _InvoiceRecordCard({required this.record, required this.onTap});

  final invoice_sdk.InvoiceRecord record;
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
                        fontWeight: FontWeight.w600,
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
              Text(
                formatFinanceCents(record.invoiceAmountCents),
                style: theme.textTheme.titleMedium?.copyWith(
                  color: record.redLetter ? colors.danger : colors.primary,
                  fontWeight: FontWeight.w700,
                  fontFeatures: _tabularFigures,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              if (record.kind.isNotEmpty)
                _StatusBadge(
                  label: record.kind,
                  background: colors.surfaceSubtle,
                  foreground: colors.ink,
                ),
              if (record.reimbursable)
                _StatusBadge(
                  label: '可报销',
                  background: colors.primarySoft,
                  foreground: colors.primary,
                ),
              if (record.redLetter)
                _StatusBadge(
                  label: '红字票据',
                  background: colors.danger.withValues(alpha: 0.12),
                  foreground: colors.danger,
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
  String? _errorMessage;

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

    return AlertDialog(
      title: Text(record.title.isNotEmpty ? record.title : '电子发票详情'),
      content: SingleChildScrollView(
        child: SizedBox(
          width: 420,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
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
                          SizedBox.square(
                            dimension: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          ),
                          SizedBox(width: 10),
                          Text('正在获取电子发票 PDF…'),
                        ],
                      )
                    else if (_document != null)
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
                              '已获取 PDF 文件（${_formatBytes(_document!.length)}）',
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: colors.primary,
                                fontFeatures: _tabularFigures,
                              ),
                            ),
                          ),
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
                        '可获取原始电子发票 PDF 文件并校验完整性。',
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
          FilledButton.icon(
            onPressed: _loading ? null : _downloadDocument,
            icon: const Icon(Icons.download_rounded),
            label: Text(_document == null ? '获取票据文件' : '重新获取'),
          ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('关闭'),
        ),
      ],
    );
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
            constraints: const BoxConstraints(maxWidth: 860),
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
              const CircularProgressIndicator(),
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
          OutlinedButton.icon(
            onPressed: onRefresh,
            icon: const Icon(Icons.refresh_rounded),
            label: const Text('刷新'),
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
              FilledButton.icon(
                onPressed: onRetry,
                icon: const Icon(Icons.refresh_rounded),
                label: const Text('重试'),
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
