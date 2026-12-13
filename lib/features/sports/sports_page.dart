import 'dart:async';

import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:thukit/sports.dart' as sdk;

import '../../core/core.dart' hide ThudoColors;
import '../../data/campus_runtime.dart';
import '../../src/rust/api/runtime.dart' as runtime_api;
import '../../state/campus_auth_controller.dart';
import '../../state/thukit_sports_controller.dart';
import '../overview/overview_theme.dart';

/// Optional P3 runtime gateway for new-system sports credit and history reads.
/// Returns `null` when the active runtime does not expose P3 sports methods
/// (or in isolated unit tests where only legacy sports providers are wired).
final sportsVenueP3GatewayProvider = FutureProvider<P3CampusRuntimeGateway?>((
  ref,
) async {
  try {
    final runtime = await ref.watch(campusRuntimeProvider.future);
    if (runtime case final P3CampusRuntimeGateway p3) {
      return p3;
    }
    return null;
  } on Object {
    return null;
  }
});

/// Personal sports venue credit score & violation records (read-only).
final sportsVenueCreditProvider =
    FutureProvider.autoDispose<runtime_api.SportsVenueCreditResultDto?>((
      ref,
    ) async {
      final gateway = await ref.watch(sportsVenueP3GatewayProvider.future);
      if (gateway == null) return null;
      return gateway.loadSportsVenueCredit(pageNum: 1, pageSize: 20);
    }, retry: (_, _) => null);

/// Historical reservations from the new sports venue system by year (read-only).
final sportsVenueHistoryProvider = FutureProvider.autoDispose
    .family<runtime_api.SportsVenueHistoryResultDto?, String>((
      ref,
      year,
    ) async {
      final gateway = await ref.watch(sportsVenueP3GatewayProvider.future);
      if (gateway == null) return null;
      return gateway.loadSportsVenueHistory(
        year: year,
        startDate: '$year-01-01',
        endDate: '$year-12-31',
        pageNum: 1,
        pageSize: 20,
      );
    }, retry: (_, _) => null);

class SportsPage extends ConsumerStatefulWidget {
  const SportsPage({
    super.key,
    this.initialDate,
    this.initialTabIndex = 0,
  });

  /// Optional clock anchor for tests; defaults to [DateTime.now].
  final DateTime? initialDate;
  final int initialTabIndex;

  @override
  ConsumerState<SportsPage> createState() => _SportsPageState();
}

class _SportsPageState extends ConsumerState<SportsPage> {
  late int _activeTab;
  late DateTime _selectedDate;
  late String _gymId;
  late String _itemId;
  bool _showCustomIds = false;
  bool _recordsExpanded = true;
  bool _creditExpanded = true;
  bool _historyExpanded = true;
  late String _historyYear;
  late final TextEditingController _gymIdController;
  late final TextEditingController _itemIdController;

  @override
  void initState() {
    super.initState();
    _activeTab = widget.initialTabIndex.clamp(0, 1);
    final now = widget.initialDate ?? DateTime.now();
    _selectedDate = DateTime(now.year, now.month, now.day);
    _historyYear = now.year.toString();
    final initialPreset = defaultSportsVenuePresets.first;
    _gymId = initialPreset.gymId;
    _itemId = initialPreset.itemId;
    _gymIdController = TextEditingController(text: _gymId);
    _itemIdController = TextEditingController(text: _itemId);
  }

  @override
  void dispose() {
    _gymIdController.dispose();
    _itemIdController.dispose();
    super.dispose();
  }

  SportsResourcesQuery get _currentQuery => SportsResourcesQuery(
    gymId: _gymId,
    itemId: _itemId,
    date: formatSportsDate(_selectedDate),
  );

  DateTime get _baseDay {
    final now = widget.initialDate ?? DateTime.now();
    return DateTime(now.year, now.month, now.day);
  }

  List<String> get _historyYearOptions {
    final currentYear = _baseDay.year;
    return [
      currentYear.toString(),
      (currentYear - 1).toString(),
      (currentYear - 2).toString(),
    ];
  }

  void _selectPreset(SportsVenuePreset preset) {
    setState(() {
      _gymId = preset.gymId;
      _itemId = preset.itemId;
      _gymIdController.text = preset.gymId;
      _itemIdController.text = preset.itemId;
    });
  }

  void _applyCustomIds() {
    final nextGym = _gymIdController.text.trim();
    final nextItem = _itemIdController.text.trim();
    if (nextGym.isEmpty || nextItem.isEmpty) {
      showThudoToast(context, '请填写完整的场馆编号和项目编号', isError: true);
      return;
    }
    setState(() {
      _gymId = nextGym;
      _itemId = nextItem;
    });
  }

  Future<void> _pickDate() async {
    final base = _baseDay;
    final picked = await showDatePicker(
      context: context,
      initialDate: _selectedDate,
      firstDate: base.subtract(const Duration(days: 1)),
      lastDate: base.add(const Duration(days: 14)),
    );
    if (picked == null || !mounted) return;
    setState(() {
      _selectedDate = DateTime(picked.year, picked.month, picked.day);
    });
  }

  Future<void> _refreshAll() async {
    final query = _currentQuery;
    ref.invalidate(sportsResourcesProvider(query));
    ref.invalidate(sportsVenueCreditProvider);
    ref.invalidate(sportsVenueHistoryProvider(_historyYear));
    await Future.wait<void>([
      ref.read(sportsRecordsProvider.notifier).refresh(),
      () async {
        try {
          await ref.read(sportsResourcesProvider(query).future);
        } on Object {
          // Error state is rendered by the provider watcher.
        }
      }(),
    ]);
  }

  Future<void> _openPeriodAvailabilityDialog() async {
    await showThudoDialog<void>(
      context: context,
      builder: (_) => _SportsPeriodAvailabilityDialog(
        initialDate: _selectedDate,
        initialSceneUuid: _gymId,
        initialSiteUuid: _itemId,
      ),
    );
  }

  Future<void> _openBookingDialog(sdk.SportsResource slot) async {
    if (slot.bookable == null) return;
    await openAuthenticatedWebView(
      context,
      title: '体育场馆预约',
      url: CampusWebViewRegistry.sportsVenueBookingUrl,
      subtitle: '${slot.fieldName} · ${slot.timeSession}',
      onClosed: () {
        if (!mounted) return;
        ref.invalidate(sportsResourcesProvider(_currentQuery));
        ref.invalidate(sportsRecordsProvider);
      },
    );
  }

  Future<void> _confirmCancel(sdk.SportsReservationRecord record) async {
    final handle = record.withdrawable;
    if (handle == null) return;
    final confirmed = await showThudoDialog<bool>(
      context: context,
      builder: (dialogContext) => ThudoDialog(
        title: const Text('确认退订'),
        body: Text(
          '确定要退订「${record.name} · ${record.field}」（${record.time}）吗？退订请求提交后不可撤销。',
        ),
        actions: [
          _foruiButton(
            dialogContext,
            variant: FButtonVariant.ghost,
            onPress: () => Navigator.of(dialogContext).pop(false),
            child: const Text('暂不退订'),
          ),
          _foruiButton(
            dialogContext,
            variant: FButtonVariant.destructive,
            onPress: () => Navigator.of(dialogContext).pop(true),
            child: const Text('确认退订'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    try {
      await ref
          .read(sportsRecordsProvider.notifier)
          .cancelReservation(handle, refreshQuery: _currentQuery);
      if (!mounted) return;
      showThudoToast(context, '已提交退订：${record.name} ${record.field}');
    } on Object catch (error) {
      if (!mounted) return;
      showThudoToast(context, sportsFailureMessage(error), isError: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = ThudoColors.of(context);
    final query = _currentQuery;
    final resourcesAsync = ref.watch(sportsResourcesProvider(query));
    final recordsAsync = ref.watch(sportsRecordsProvider);
    final creditAsync = ref.watch(sportsVenueCreditProvider);
    final historyAsync = ref.watch(sportsVenueHistoryProvider(_historyYear));
    final theme = Theme.of(context);

    return ThudoPageScaffold(
      title: const Text('体育场馆预约'),
      actions: [
        ThudoIconButton(
          tooltip: '刷新',
          onPressed: _refreshAll,
          icon: const Icon(Icons.refresh_rounded),
        ),
      ],
      child: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1120),
            child: RefreshIndicator(
              onRefresh: _refreshAll,
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(20, 14, 20, 32),
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      ThudoFilterPill(
                        label: '场馆余量',
                        selected: _activeTab == 0,
                        onPressed: () => setState(() => _activeTab = 0),
                      ),
                      const SizedBox(width: 8),
                      ThudoFilterPill(
                        label: '预约记录与信用',
                        selected: _activeTab == 1,
                        onPressed: () => setState(() => _activeTab = 1),
                      ),
                      const Spacer(),
                      if (_activeTab == 0)
                        _foruiButton(
                          context,
                          key: const ValueKey(
                            'sports-period-availability-button',
                          ),
                          variant: FButtonVariant.outline,
                          onPress: _openPeriodAvailabilityDialog,
                          prefix: const Icon(
                            Icons.schedule_outlined,
                            size: 16,
                          ),
                          child: const Text('分时段精细查询'),
                        ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  if (_activeTab == 0) ...[
                    _QueryControlsCard(
                      query: query,
                      baseDay: _baseDay,
                      selectedDate: _selectedDate,
                      showCustomIds: _showCustomIds,
                      gymIdController: _gymIdController,
                      itemIdController: _itemIdController,
                      onSelectPreset: _selectPreset,
                      onToggleCustomIds: () =>
                          setState(() => _showCustomIds = !_showCustomIds),
                      onApplyCustomIds: _applyCustomIds,
                      onSelectDate: (date) =>
                          setState(() => _selectedDate = date),
                      onPickDate: _pickDate,
                    ),
                    const SizedBox(height: 12),
                    resourcesAsync.when(
                      loading: () => const _StatusCard(
                        loading: true,
                        title: '正在查询场馆余量…',
                        subtitle: '正在从体育场馆预约系统读取实时场地时段。',
                      ),
                      error: (error, _) => _StatusCard(
                        icon: Icons.error_outline_rounded,
                        title: '场馆余量读取失败',
                        subtitle: sportsFailureMessage(error),
                        actionLabel: '重试',
                        onAction: () =>
                            ref.invalidate(sportsResourcesProvider(query)),
                      ),
                      data: (result) {
                        final resources = result.data;
                        if (resources.data.isEmpty) {
                          return const _StatusCard(
                            icon: Icons.event_busy_outlined,
                            title: '当日暂无可显示的场地时段',
                            subtitle: '可以切换日期或选择其他场馆项目后再试。',
                          );
                        }
                        final bookableCount = resources.data
                            .where((slot) => slot.bookable != null)
                            .length;
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            _VenueSummaryCard(
                              resources: resources,
                              bookableCount: bookableCount,
                            ),
                            const SizedBox(height: 12),
                            ThudoCardGrid(
                              minCardWidth: 280,
                              maxColumns: 3,
                              gap: 10,
                              equalHeights: true,
                              children: [
                                for (final slot in resources.data)
                                  _SlotCard(
                                    slot: slot,
                                    onBook: slot.bookable == null
                                        ? null
                                        : () => _openBookingDialog(slot),
                                  ),
                              ],
                            ),
                          ],
                        );
                      },
                    ),
                    const SizedBox(height: 24),
                    Row(
                      children: [
                        Icon(
                          Icons.history_rounded,
                          size: 17,
                          color: colors.muted,
                        ),
                        const SizedBox(width: 6),
                        Text(
                          '我的预约与体育信用',
                          style: theme.textTheme.titleSmall?.copyWith(
                            color: colors.muted,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                  ],
                  _RecordsSection(
                    recordsAsync: recordsAsync,
                    expanded: _recordsExpanded,
                    onToggleExpanded: () => setState(
                      () => _recordsExpanded = !_recordsExpanded,
                    ),
                    onRetry: () =>
                        ref.read(sportsRecordsProvider.notifier).refresh(),
                    onCancelRecord: _confirmCancel,
                  ),
                  _SportsCreditSection(
                    creditAsync: creditAsync,
                    expanded: _creditExpanded,
                    onToggleExpanded: () => setState(
                      () => _creditExpanded = !_creditExpanded,
                    ),
                    onRefresh: () => ref.invalidate(sportsVenueCreditProvider),
                  ),
                  _SportsHistorySection(
                    selectedYear: _historyYear,
                    yearOptions: _historyYearOptions,
                    historyAsync: historyAsync,
                    expanded: _historyExpanded,
                    onToggleExpanded: () => setState(
                      () => _historyExpanded = !_historyExpanded,
                    ),
                    onSelectYear: (year) => setState(() => _historyYear = year),
                    onRefresh: () => ref.invalidate(
                      sportsVenueHistoryProvider(_historyYear),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _QueryControlsCard extends StatelessWidget {
  const _QueryControlsCard({
    required this.query,
    required this.baseDay,
    required this.selectedDate,
    required this.showCustomIds,
    required this.gymIdController,
    required this.itemIdController,
    required this.onSelectPreset,
    required this.onToggleCustomIds,
    required this.onApplyCustomIds,
    required this.onSelectDate,
    required this.onPickDate,
  });

  final SportsResourcesQuery query;
  final DateTime baseDay;
  final DateTime selectedDate;
  final bool showCustomIds;
  final TextEditingController gymIdController;
  final TextEditingController itemIdController;
  final ValueChanged<SportsVenuePreset> onSelectPreset;
  final VoidCallback onToggleCustomIds;
  final VoidCallback onApplyCustomIds;
  final ValueChanged<DateTime> onSelectDate;
  final VoidCallback onPickDate;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = ThudoColors.of(context);
    final quickDays = [
      (label: '今天', date: baseDay),
      (label: '明天', date: baseDay.add(const Duration(days: 1))),
      (label: '后天', date: baseDay.add(const Duration(days: 2))),
    ];

    return ThudoSurface(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text('场馆与项目', style: theme.textTheme.titleSmall),
              const Spacer(),
              _foruiButton(
                context,
                variant: FButtonVariant.ghost,
                onPress: onToggleCustomIds,
                prefix: Icon(
                  showCustomIds
                      ? Icons.keyboard_arrow_up_rounded
                      : Icons.tune_rounded,
                  size: 18,
                ),
                child: Text(showCustomIds ? '收起编号' : '自定义编号'),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              for (final preset in defaultSportsVenuePresets)
                ThudoFilterPill(
                  label: preset.label,
                  selected:
                      query.gymId == preset.gymId &&
                      query.itemId == preset.itemId,
                  onPressed: () => onSelectPreset(preset),
                ),
            ],
          ),
          if (showCustomIds) ...[
            const SizedBox(height: 12),
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(
                  child: ThudoTextField(
                    controller: gymIdController,
                    keyboardType: TextInputType.number,
                    label: const Text('场馆编号 (gymId)'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: ThudoTextField(
                    controller: itemIdController,
                    keyboardType: TextInputType.number,
                    label: const Text('项目编号 (itemId)'),
                  ),
                ),
                const SizedBox(width: 10),
                _foruiButton(
                  context,
                  variant: FButtonVariant.primary,
                  onPress: onApplyCustomIds,
                  child: const Text('查询'),
                ),
              ],
            ),
          ],
          const SizedBox(height: 14),
          Row(
            children: [
              Text('预约日期', style: theme.textTheme.titleSmall),
              const SizedBox(width: 8),
              Text(
                query.date,
                style: theme.textTheme.bodySmall?.copyWith(color: colors.muted),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              for (final day in quickDays)
                ThudoFilterPill(
                  label: day.label,
                  selected: formatSportsDate(day.date) == query.date,
                  onPressed: () => onSelectDate(day.date),
                ),
              _foruiButton(
                context,
                variant: FButtonVariant.outline,
                onPress: onPickDate,
                prefix: const Icon(Icons.calendar_today_rounded, size: 16),
                child: const Text('选择日期'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _VenueSummaryCard extends StatelessWidget {
  const _VenueSummaryCard({
    required this.resources,
    required this.bookableCount,
  });

  final sdk.SportsResources resources;
  final int bookableCount;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final tokens = ThudoThemeExtension.of(context);
    final colors = ThudoColors.of(context);
    final total = resources.data.length;
    final ratio = total == 0 ? 0.0 : (bookableCount / total).clamp(0.0, 1.0);
    final barColor = bookableCount == 0
        ? tokens.danger
        : ratio < 0.3
        ? tokens.warning
        : tokens.success;
    return ThudoSurface(
      tone: ThudoSurfaceTone.subtle,
      padding: const EdgeInsets.fromLTRB(16, 13, 16, 13),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '可预约 $bookableCount / 共 $total 个时段',
                      style: theme.textTheme.titleSmall?.copyWith(
                        color: colors.ink,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '场馆限额 ${resources.count}（初始 ${resources.init}）',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colors.muted,
                      ),
                    ),
                  ],
                ),
              ),
              if (resources.phone != null && resources.phone!.isNotEmpty)
                _StatusBadge(
                  label: '已绑定联系电话',
                  foreground: colors.primary,
                  background: colors.primarySoft,
                ),
            ],
          ),
          const SizedBox(height: 10),
          ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: SizedBox(
              height: 6,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  ColoredBox(color: scheme.surfaceContainerHighest),
                  FractionallySizedBox(
                    alignment: Alignment.centerLeft,
                    widthFactor: ratio,
                    child: ColoredBox(color: barColor),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SlotCard extends StatelessWidget {
  const _SlotCard({required this.slot, required this.onBook});

  final sdk.SportsResource slot;
  final VoidCallback? onBook;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = ThudoColors.of(context);
    final status = _slotStatus(context, slot);

    return ThudoSurface(
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        slot.fieldName,
                        style: theme.textTheme.titleSmall?.copyWith(
                          color: colors.ink,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    _StatusBadge(
                      label: status.label,
                      foreground: status.foreground,
                      background: status.background,
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 12,
                  runSpacing: 4,
                  children: [
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.schedule_rounded,
                          size: 15,
                          color: colors.muted,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          slot.timeSession,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: colors.muted,
                          ),
                        ),
                      ],
                    ),
                    if (slot.cost != null && slot.cost!.isNotEmpty)
                      Text(
                        '费用 ${slot.cost!}',
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: colors.ink,
                        ),
                      ),
                    if (slot.userType != null && slot.userType!.isNotEmpty)
                      Text(
                        slot.userType!,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colors.muted,
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          ThudoButton(
            variant: FButtonVariant.primary,
            size: FButtonSizeVariant.sm,
            mainAxisSize: MainAxisSize.min,
            onPress: onBook,
            child: Text(onBook != null ? '预约' : '不可约'),
          ),
        ],
      ),
    );
  }
}

class _RecordsSection extends StatelessWidget {
  const _RecordsSection({
    required this.recordsAsync,
    required this.expanded,
    required this.onToggleExpanded,
    required this.onRetry,
    required this.onCancelRecord,
  });

  final AsyncValue<sdk.ReadResult<List<sdk.SportsReservationRecord>>>
  recordsAsync;
  final bool expanded;
  final VoidCallback onToggleExpanded;
  final VoidCallback onRetry;
  final ValueChanged<sdk.SportsReservationRecord> onCancelRecord;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = ThudoColors.of(context);
    return recordsAsync.when(
      loading: () => ThudoSurface(
        tone: ThudoSurfaceTone.subtle,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
        child: Row(
          children: [
            const ThudoActivityIndicator(size: 16),
            const SizedBox(width: 10),
            Text(
              '正在读取我的预约…',
              style: theme.textTheme.bodySmall?.copyWith(color: colors.muted),
            ),
          ],
        ),
      ),
      error: (error, _) => ThudoSurface(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Row(
          children: [
            Icon(Icons.error_outline_rounded, size: 20, color: colors.danger),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '预约记录读取失败',
                    style: theme.textTheme.titleSmall?.copyWith(
                      color: colors.ink,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    sportsFailureMessage(error),
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colors.muted,
                    ),
                  ),
                ],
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
      ),
      data: (result) {
        final records = result.data;
        if (records.isEmpty) {
          return ThudoSurface(
            tone: ThudoSurfaceTone.subtle,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
            child: Row(
              children: [
                Icon(
                  Icons.event_available_outlined,
                  size: 18,
                  color: colors.primary,
                ),
                const SizedBox(width: 8),
                Text(
                  '我的预约',
                  style: theme.textTheme.titleSmall?.copyWith(
                    color: colors.ink,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const Spacer(),
                Text(
                  '暂无场馆预约记录',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colors.muted,
                  ),
                ),
              ],
            ),
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(
                  Icons.event_available_outlined,
                  size: 18,
                  color: colors.primary,
                ),
                const SizedBox(width: 7),
                Text(
                  '我的预约',
                  style: theme.textTheme.titleMedium?.copyWith(
                    color: colors.ink,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(width: 8),
                _StatusBadge(
                  label: '${records.length} 条',
                  foreground: colors.primary,
                  background: colors.primarySoft,
                ),
                const Spacer(),
                _foruiButton(
                  context,
                  variant: FButtonVariant.ghost,
                  onPress: onToggleExpanded,
                  prefix: Icon(
                    expanded
                        ? Icons.keyboard_arrow_up_rounded
                        : Icons.keyboard_arrow_down_rounded,
                    size: 18,
                  ),
                  child: Text(expanded ? '收起' : '展开'),
                ),
              ],
            ),
            if (expanded) ...[
              const SizedBox(height: 8),
              for (var i = 0; i < records.length; i++) ...[
                if (i > 0) const SizedBox(height: 8),
                _ReservationRecordCard(
                  record: records[i],
                  onCancel: records[i].withdrawable == null
                      ? null
                      : () => onCancelRecord(records[i]),
                ),
              ],
            ],
          ],
        );
      },
    );
  }
}

class _ReservationRecordCard extends StatelessWidget {
  const _ReservationRecordCard({required this.record, required this.onCancel});

  final sdk.SportsReservationRecord record;
  final VoidCallback? onCancel;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = ThudoColors.of(context);
    final badge = _recordBadge(context, record.method);

    return ThudoSurface(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        '${record.name} · ${record.field}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleSmall?.copyWith(
                          color: colors.ink,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    _StatusBadge(
                      label: badge.label,
                      foreground: badge.foreground,
                      background: badge.background,
                    ),
                  ],
                ),
                const SizedBox(height: 5),
                Wrap(
                  spacing: 10,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.schedule_rounded,
                          size: 14,
                          color: colors.muted,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          record.time,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: colors.muted,
                          ),
                        ),
                      ],
                    ),
                    if (record.price.isNotEmpty)
                      Text(
                        '费用 ${record.price}',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colors.ink,
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
          if (onCancel != null) ...[
            const SizedBox(width: 10),
            _foruiButton(
              context,
              variant: FButtonVariant.outline,
              onPress: onCancel,
              prefix: const Icon(Icons.cancel_outlined, size: 16),
              child: const Text('退订'),
            ),
          ],
        ],
      ),
    );
  }
}

class _StatusCard extends StatelessWidget {
  const _StatusCard({
    this.loading = false,
    this.icon,
    required this.title,
    required this.subtitle,
    this.actionLabel,
    this.onAction,
  });

  final bool loading;
  final IconData? icon;
  final String title;
  final String subtitle;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = ThudoColors.of(context);
    return ThudoSurface(
      padding: const EdgeInsets.fromLTRB(24, 28, 24, 26),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (loading)
            const ThudoActivityIndicator(size: 28)
          else if (icon != null)
            Icon(icon, size: 34, color: colors.muted),
          const SizedBox(height: 12),
          Text(title, style: theme.textTheme.titleMedium),
          const SizedBox(height: 6),
          Text(
            subtitle,
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyMedium?.copyWith(color: colors.muted),
          ),
          if (actionLabel != null && onAction != null) ...[
            const SizedBox(height: 14),
            _foruiButton(
              context,
              variant: FButtonVariant.primary,
              onPress: onAction,
              child: Text(actionLabel!),
            ),
          ],
        ],
      ),
    );
  }
}

class _StatusBadge extends StatelessWidget {
  const _StatusBadge({
    required this.label,
    required this.foreground,
    required this.background,
  });

  final String label;
  final Color foreground;
  final Color background;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        label,
        style: theme.textTheme.labelSmall?.copyWith(
          color: foreground,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

({String label, Color foreground, Color background}) _slotStatus(
  BuildContext context,
  sdk.SportsResource slot,
) {
  final colors = ThudoColors.of(context);
  if (slot.bookable != null) {
    return (
      label: '可预约',
      foreground: colors.primary,
      background: colors.primarySoft,
    );
  }
  if (slot.locked == true) {
    return (
      label: '已锁定',
      foreground: colors.amber,
      background: colors.amberSoft,
    );
  }
  if (slot.bookId != null && slot.bookId!.isNotEmpty) {
    return (
      label: '已预约',
      foreground: colors.muted,
      background: colors.surfaceSubtle,
    );
  }
  return (
    label: '不可网约',
    foreground: colors.muted,
    background: colors.surfaceSubtle,
  );
}

({String label, Color foreground, Color background}) _recordBadge(
  BuildContext context,
  String method,
) {
  final colors = ThudoColors.of(context);
  final trimmed = method.trim();
  if (trimmed.contains('已支付')) {
    return (
      label: trimmed,
      foreground: colors.primary,
      background: colors.primarySoft,
    );
  }
  if (trimmed.contains('网上支付') || trimmed.contains('待支付')) {
    return (
      label: trimmed,
      foreground: colors.amber,
      background: colors.amberSoft,
    );
  }
  return (
    label: trimmed.isEmpty ? '已记录' : trimmed,
    foreground: colors.muted,
    background: colors.surfaceSubtle,
  );
}


class _SportsCreditSection extends StatelessWidget {
  const _SportsCreditSection({
    required this.creditAsync,
    required this.expanded,
    required this.onToggleExpanded,
    required this.onRefresh,
  });

  final AsyncValue<runtime_api.SportsVenueCreditResultDto?> creditAsync;
  final bool expanded;
  final VoidCallback onToggleExpanded;
  final VoidCallback onRefresh;

  int _computeCreditScore(List<runtime_api.SportsVenueCreditRecordDto> records) {
    final activeDelta = records
        .where((record) => record.active)
        .fold<int>(0, (sum, record) {
          final pts = record.score.toInt();
          return sum + (pts < 0 ? pts : -pts);
        });
    return (100 + activeDelta).clamp(0, 100);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = ThudoColors.of(context);

    return creditAsync.when(
      loading: () => Padding(
        padding: const EdgeInsets.only(top: 12),
        child: ThudoSurface(
          tone: ThudoSurfaceTone.subtle,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
          child: Row(
            children: [
              const ThudoActivityIndicator(size: 16),
              const SizedBox(width: 10),
              Text(
                '正在读取体育信用分与违约记录…',
                style: theme.textTheme.bodySmall?.copyWith(color: colors.muted),
              ),
            ],
          ),
        ),
      ),
      error: (error, _) => Padding(
        padding: const EdgeInsets.only(top: 12),
        child: ThudoSurface(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(
            children: [
              Icon(Icons.error_outline_rounded, size: 20, color: colors.danger),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '体育信用分读取失败',
                      style: theme.textTheme.titleSmall?.copyWith(
                        color: colors.ink,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      sportsFailureMessage(error),
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colors.muted,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              _foruiButton(
                context,
                key: const ValueKey('sports-credit-retry'),
                variant: FButtonVariant.outline,
                onPress: onRefresh,
                child: const Text('重试'),
              ),
            ],
          ),
        ),
      ),
      data: (result) {
        if (result == null) return const SizedBox.shrink();
        final records = result.records;
        final currentScore = _computeCreditScore(records);
        final activeCount = records.where((r) => r.active).length;
        final scoreColor = currentScore >= 90
            ? colors.primary
            : currentScore >= 70
            ? colors.amber
            : colors.danger;
        final scoreBg = currentScore >= 90
            ? colors.primarySoft
            : currentScore >= 70
            ? colors.amberSoft
            : colors.danger.withValues(alpha: 0.12);

        return Padding(
          padding: const EdgeInsets.only(top: 14),
          child: Column(
            key: const ValueKey('sports-credit-section'),
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Icon(
                    Icons.verified_user_outlined,
                    size: 18,
                    color: colors.primary,
                  ),
                  const SizedBox(width: 7),
                  Text(
                    '体育信用分与违约记录',
                    style: theme.textTheme.titleMedium?.copyWith(
                      color: colors.ink,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(width: 8),
                  _StatusBadge(
                    label: '$currentScore 分',
                    foreground: scoreColor,
                    background: scoreBg,
                  ),
                  const Spacer(),
                  ThudoIconButton(
                    key: const ValueKey('sports-credit-refresh'),
                    tooltip: '刷新信用分',
                    onPressed: onRefresh,
                    icon: const Icon(Icons.refresh_rounded, size: 18),
                  ),
                  _foruiButton(
                    context,
                    variant: FButtonVariant.ghost,
                    onPress: onToggleExpanded,
                    prefix: Icon(
                      expanded
                          ? Icons.keyboard_arrow_up_rounded
                          : Icons.keyboard_arrow_down_rounded,
                      size: 18,
                    ),
                    child: Text(expanded ? '收起' : '展开'),
                  ),
                ],
              ),
              if (expanded) ...[
                const SizedBox(height: 8),
                ThudoSurface(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 12,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        spacing: 12,
                        runSpacing: 6,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            '当前信用分 $currentScore 分',
                            style: theme.textTheme.titleSmall?.copyWith(
                              color: colors.ink,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          Text(
                            '生效违约 $activeCount 条 · 共 ${records.length} 条记录',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: colors.muted,
                            ),
                          ),
                        ],
                      ),
                      if (result.error != null &&
                          result.error!.trim().isNotEmpty) ...[
                        const SizedBox(height: 6),
                        Text(
                          result.error!.trim(),
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: colors.amber,
                          ),
                        ),
                      ],
                      if (records.isEmpty) ...[
                        const SizedBox(height: 8),
                        Text(
                          '信用良好，暂无违约记录',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: colors.muted,
                          ),
                        ),
                      ] else ...[
                        const SizedBox(height: 10),
                        for (var i = 0; i < records.length; i++) ...[
                          if (i > 0)
                            const Padding(
                              padding: EdgeInsets.symmetric(vertical: 7),
                              child: ThudoDivider(),
                            ),
                          _SportsCreditRecordRow(record: records[i]),
                        ],
                      ],
                    ],
                  ),
                ),
              ],
            ],
          ),
        );
      },
    );
  }
}

class _SportsCreditRecordRow extends StatelessWidget {
  const _SportsCreditRecordRow({required this.record});

  final runtime_api.SportsVenueCreditRecordDto record;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = ThudoColors.of(context);
    final rawScore = record.score.toInt();
    final scoreLabel = rawScore == 0
        ? '0 分'
        : rawScore < 0
        ? '$rawScore 分'
        : '-$rawScore 分';
    final scene = record.sceneName.trim().isEmpty
        ? '体育场馆'
        : record.sceneName.trim();
    final kind = record.kindType.trim().isEmpty
        ? '违约记录'
        : record.kindType.trim();

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: 6,
                runSpacing: 4,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    scene,
                    style: theme.textTheme.titleSmall?.copyWith(
                      color: colors.ink,
                    ),
                  ),
                  _StatusBadge(
                    label: kind,
                    foreground: colors.amber,
                    background: colors.amberSoft,
                  ),
                  _StatusBadge(
                    label: record.active ? '生效中' : '已失效',
                    foreground: record.active ? colors.danger : colors.muted,
                    background: record.active
                        ? colors.danger.withValues(alpha: 0.12)
                        : colors.surfaceSubtle,
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                record.memo.trim().isEmpty
                    ? record.occurDate
                    : '${record.occurDate} · ${record.memo.trim()}',
                style: theme.textTheme.bodySmall?.copyWith(color: colors.muted),
              ),
            ],
          ),
        ),
        const SizedBox(width: 8),
        Text(
          scoreLabel,
          style: theme.textTheme.titleSmall?.copyWith(
            color: record.active ? colors.danger : colors.muted,
            fontWeight: FontWeight.w700,
          ),
        ),
      ],
    );
  }
}

class _SportsHistorySection extends StatelessWidget {
  const _SportsHistorySection({
    required this.selectedYear,
    required this.yearOptions,
    required this.historyAsync,
    required this.expanded,
    required this.onToggleExpanded,
    required this.onSelectYear,
    required this.onRefresh,
  });

  final String selectedYear;
  final List<String> yearOptions;
  final AsyncValue<runtime_api.SportsVenueHistoryResultDto?> historyAsync;
  final bool expanded;
  final VoidCallback onToggleExpanded;
  final ValueChanged<String> onSelectYear;
  final VoidCallback onRefresh;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = ThudoColors.of(context);

    // Hide cleanly when the runtime does not expose P3 sports endpoints.
    if (historyAsync.hasValue && historyAsync.value == null) {
      return const SizedBox.shrink();
    }

    return Padding(
      padding: const EdgeInsets.only(top: 14),
      child: Column(
        key: const ValueKey('sports-history-section'),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(Icons.history_rounded, size: 18, color: colors.primary),
              const SizedBox(width: 7),
              Text(
                '新系统场馆历史预约',
                style: theme.textTheme.titleMedium?.copyWith(
                  color: colors.ink,
                  fontWeight: FontWeight.w700,
                ),
              ),
              if (historyAsync.value case final data?) ...[
                const SizedBox(width: 8),
                _StatusBadge(
                  label: '${data.records.length} 条',
                  foreground: colors.primary,
                  background: colors.primarySoft,
                ),
              ],
              const Spacer(),
              ThudoIconButton(
                key: const ValueKey('sports-history-refresh'),
                tooltip: '刷新历史预约',
                onPressed: onRefresh,
                icon: const Icon(Icons.refresh_rounded, size: 18),
              ),
              _foruiButton(
                context,
                variant: FButtonVariant.ghost,
                onPress: onToggleExpanded,
                prefix: Icon(
                  expanded
                      ? Icons.keyboard_arrow_up_rounded
                      : Icons.keyboard_arrow_down_rounded,
                  size: 18,
                ),
                child: Text(expanded ? '收起' : '展开'),
              ),
            ],
          ),
          if (expanded) ...[
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                for (final year in yearOptions)
                  ThudoFilterPill(
                    key: ValueKey<String>('sports-history-year-$year'),
                    label: '$year 年',
                    selected: year == selectedYear,
                    onPressed: () => onSelectYear(year),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            historyAsync.when(
              loading: () => ThudoSurface(
                tone: ThudoSurfaceTone.subtle,
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 11,
                ),
                child: Row(
                  children: [
                    const ThudoActivityIndicator(size: 16),
                    const SizedBox(width: 10),
                    Text(
                      '正在读取 $selectedYear 年历史预约…',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colors.muted,
                      ),
                    ),
                  ],
                ),
              ),
              error: (error, _) => ThudoSurface(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 12,
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.error_outline_rounded,
                      size: 20,
                      color: colors.danger,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '历史预约读取失败',
                            style: theme.textTheme.titleSmall?.copyWith(
                              color: colors.ink,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            sportsFailureMessage(error),
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: colors.muted,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    _foruiButton(
                      context,
                      key: const ValueKey('sports-history-retry'),
                      variant: FButtonVariant.outline,
                      onPress: onRefresh,
                      child: const Text('重试'),
                    ),
                  ],
                ),
              ),
              data: (result) {
                if (result == null) return const SizedBox.shrink();
                if (result.records.isEmpty) {
                  return ThudoSurface(
                    tone: ThudoSurfaceTone.subtle,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 12,
                    ),
                    child: Text(
                      '$selectedYear 年暂无新系统场馆历史预约记录',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colors.muted,
                      ),
                    ),
                  );
                }
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (var i = 0; i < result.records.length; i++) ...[
                      if (i > 0) const SizedBox(height: 8),
                      _SportsHistoryRecordCard(record: result.records[i]),
                    ],
                  ],
                );
              },
            ),
          ],
        ],
      ),
    );
  }
}

class _SportsHistoryRecordCard extends StatelessWidget {
  const _SportsHistoryRecordCard({required this.record});

  final runtime_api.SportsVenueHistoryRecordDto record;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = ThudoColors.of(context);
    final title = record.title.trim().isNotEmpty
        ? record.title.trim()
        : record.sceneName.trim().isNotEmpty
        ? record.sceneName.trim()
        : '体育场馆预约';
    final siteText = record.siteNames
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty)
        .join('、');
    final locationParts = <String>[
      if (record.sceneName.trim().isNotEmpty &&
          record.sceneName.trim() != title)
        record.sceneName.trim(),
      if (siteText.isNotEmpty) siteText,
    ];
    final statusText = record.status.trim().isEmpty
        ? '已记录'
        : record.status.trim();
    final isPositive =
        statusText.contains('完成') ||
        statusText.contains('成功') ||
        statusText.contains('已预约') ||
        statusText.contains('已支付');
    final isPending = statusText.contains('待');

    return ThudoSurface(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleSmall?.copyWith(
                          color: colors.ink,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    _StatusBadge(
                      label: statusText,
                      foreground: isPositive
                          ? colors.primary
                          : isPending
                          ? colors.amber
                          : colors.muted,
                      background: isPositive
                          ? colors.primarySoft
                          : isPending
                          ? colors.amberSoft
                          : colors.surfaceSubtle,
                    ),
                  ],
                ),
                const SizedBox(height: 5),
                Text(
                  [
                    if (locationParts.isNotEmpty) locationParts.join(' · '),
                    if (record.resvTime.trim().isNotEmpty)
                      record.resvTime.trim(),
                  ].join(' · '),
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colors.muted,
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


class _SportsPeriodAvailabilityDialog extends ConsumerStatefulWidget {
  const _SportsPeriodAvailabilityDialog({
    required this.initialDate,
    required this.initialSceneUuid,
    required this.initialSiteUuid,
  });

  final DateTime initialDate;
  final String initialSceneUuid;
  final String initialSiteUuid;

  @override
  ConsumerState<_SportsPeriodAvailabilityDialog> createState() =>
      _SportsPeriodAvailabilityDialogState();
}

class _SportsPeriodAvailabilityDialogState
    extends ConsumerState<_SportsPeriodAvailabilityDialog> {
  late final TextEditingController _sceneUuidController;
  late final TextEditingController _siteUuidController;
  late final TextEditingController _siteTypeController;
  late final TextEditingController _startDateController;
  late final TextEditingController _endDateController;
  late final TextEditingController _startTimeController;
  late final TextEditingController _endTimeController;

  bool _loading = false;
  String? _errorMessage;
  runtime_api.SportsVenuePeriodAvailabilityResultDto? _result;

  @override
  void initState() {
    super.initState();
    final dateText = formatSportsDate(widget.initialDate);
    _sceneUuidController = TextEditingController(text: widget.initialSceneUuid);
    _siteUuidController = TextEditingController(text: widget.initialSiteUuid);
    _siteTypeController = TextEditingController(text: '1');
    _startDateController = TextEditingController(text: dateText);
    _endDateController = TextEditingController(text: dateText);
    _startTimeController = TextEditingController(text: '08:00');
    _endTimeController = TextEditingController(text: '22:00');
  }

  @override
  void dispose() {
    _sceneUuidController.dispose();
    _siteUuidController.dispose();
    _siteTypeController.dispose();
    _startDateController.dispose();
    _endDateController.dispose();
    _startTimeController.dispose();
    _endTimeController.dispose();
    super.dispose();
  }

  Future<void> _runQuery() async {
    if (_loading) return;
    final sceneUuid = _sceneUuidController.text.trim();
    final siteUuid = _siteUuidController.text.trim();
    final siteType = _siteTypeController.text.trim();
    final startDate = _startDateController.text.trim();
    final endDate = _endDateController.text.trim();
    final startTime = _startTimeController.text.trim();
    final endTime = _endTimeController.text.trim();

    if (sceneUuid.isEmpty ||
        siteUuid.isEmpty ||
        startDate.isEmpty ||
        endDate.isEmpty ||
        startTime.isEmpty ||
        endTime.isEmpty) {
      setState(() {
        _errorMessage = '请填写完整的场馆编号、场地编号、日期与起止时间';
      });
      return;
    }

    setState(() {
      _loading = true;
      _errorMessage = null;
    });

    try {
      final gateway = await ref.read(sportsVenueP3GatewayProvider.future);
      if (!mounted) return;
      if (gateway == null) {
        setState(() {
          _loading = false;
          _errorMessage = '当前运行时暂不支持新体育场馆分时段精细查询';
        });
        return;
      }
      final result = await gateway.loadSportsVenuePeriodAvailability(
        sceneUuid: sceneUuid,
        siteUuid: siteUuid,
        siteType: siteType.isEmpty ? '1' : siteType,
        startDate: startDate,
        endDate: endDate,
        startTime: startTime,
        endTime: endTime,
      );
      if (!mounted) return;
      setState(() {
        _loading = false;
        _result = result;
        final resultError = result.error?.trim();
        _errorMessage = (resultError == null || resultError.isEmpty)
            ? null
            : resultError;
      });
    } on Object catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _errorMessage = sportsFailureMessage(error);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = ThudoColors.of(context);
    final result = _result;
    final availableDays =
        result?.slots.where((slot) => slot.available).length ?? 0;

    return ThudoDialog(
      title: const Text('分时段精细查询'),
      body: SizedBox(
        width: 560,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                '按新体育场馆系统接口查询指定日期与时间区间内的开放时段详情。',
                style: theme.textTheme.bodySmall?.copyWith(color: colors.muted),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: ThudoTextField(
                      key: const ValueKey('sports-period-scene-field'),
                      controller: _sceneUuidController,
                      enabled: !_loading,
                      label: const Text('场馆编号 (sceneUuid)'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: ThudoTextField(
                      key: const ValueKey('sports-period-site-field'),
                      controller: _siteUuidController,
                      enabled: !_loading,
                      label: const Text('场地编号 (siteUuid)'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  SizedBox(
                    width: 88,
                    child: ThudoTextField(
                      key: const ValueKey('sports-period-type-field'),
                      controller: _siteTypeController,
                      enabled: !_loading,
                      label: const Text('场地类型'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: ThudoTextField(
                      key: const ValueKey('sports-period-start-date-field'),
                      controller: _startDateController,
                      enabled: !_loading,
                      label: const Text('开始日期'),
                      hint: 'YYYY-MM-DD',
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: ThudoTextField(
                      key: const ValueKey('sports-period-end-date-field'),
                      controller: _endDateController,
                      enabled: !_loading,
                      label: const Text('结束日期'),
                      hint: 'YYYY-MM-DD',
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: ThudoTextField(
                      key: const ValueKey('sports-period-start-time-field'),
                      controller: _startTimeController,
                      enabled: !_loading,
                      label: const Text('开始时间'),
                      hint: '08:00',
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: ThudoTextField(
                      key: const ValueKey('sports-period-end-time-field'),
                      controller: _endTimeController,
                      enabled: !_loading,
                      label: const Text('结束时间'),
                      hint: '22:00',
                    ),
                  ),
                  const SizedBox(width: 10),
                  _foruiButton(
                    context,
                    key: const ValueKey('sports-period-submit-button'),
                    variant: FButtonVariant.primary,
                    onPress: _loading ? null : () => unawaited(_runQuery()),
                    prefix: _loading
                        ? const ThudoActivityIndicator(size: 14)
                        : const Icon(Icons.search_rounded, size: 16),
                    child: Text(_loading ? '查询中…' : '查询时段'),
                  ),
                ],
              ),
              if (_errorMessage != null) ...[
                const SizedBox(height: 12),
                ThudoSurface(
                  tone: ThudoSurfaceTone.subtle,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.error_outline_rounded,
                        size: 16,
                        color: theme.colorScheme.error,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          _errorMessage!,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.error,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              if (result != null) ...[
                const SizedBox(height: 14),
                ThudoSurface(
                  tone: ThudoSurfaceTone.subtle,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          '场馆 ${result.sceneUuid} · 场地 ${result.siteUuid} · 可预约 $availableDays / 共 ${result.slots.length} 天',
                          style: theme.textTheme.labelLarge?.copyWith(
                            color: colors.ink,
                          ),
                        ),
                      ),
                      if (result.status.trim().isNotEmpty)
                        _StatusBadge(
                          label: result.status.trim(),
                          foreground: colors.primary,
                          background: colors.primarySoft,
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                if (result.slots.isEmpty)
                  Text(
                    '所选日期与时间段暂无开放数据',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colors.muted,
                    ),
                  )
                else
                  for (final slot in result.slots) ...[
                    ThudoSurface(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 10,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Text(
                                slot.currentDate,
                                style: theme.textTheme.titleSmall?.copyWith(
                                  color: colors.ink,
                                ),
                              ),
                              const SizedBox(width: 8),
                              _StatusBadge(
                                label: slot.available ? '可预约' : '暂无余量',
                                foreground: slot.available
                                    ? colors.primary
                                    : colors.muted,
                                background: slot.available
                                    ? colors.primarySoft
                                    : colors.surfaceSubtle,
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          if (slot.openRanges.isEmpty)
                            Text(
                              '当日暂无可预约开放时段',
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: colors.muted,
                              ),
                            )
                          else
                            Wrap(
                              spacing: 6,
                              runSpacing: 6,
                              children: [
                                for (final range in slot.openRanges)
                                  thudoEnsureForuiTheme(
                                    context,
                                    FBadge(
                                      variant: FBadgeVariant.outline,
                                      child: Text(
                                        '${range.startTime}-${range.endTime}',
                                        style: theme.textTheme.labelSmall,
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 8),
                  ],
              ],
            ],
          ),
        ),
      ),
      actions: [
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
