import 'dart:async';

import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:thukit/sports.dart' as sdk;

import '../../core/core.dart' hide ThudoColors;
import '../../state/thukit_sports_controller.dart';
import '../overview/overview_theme.dart';

/// Personal sports venue credit score & violation records via `package:thukit/sports.dart`.
final sportsVenueCreditProvider =
    FutureProvider.autoDispose<List<sdk.VenueCreditRecord>?>((ref) async {
      final gateway = await ref.watch(thuKitSportsV2GatewayProvider.future);
      if (gateway == null) return null;
      return gateway.readVenueUserCredit(pageNum: 1, pageSize: 20);
    }, retry: (_, _) => null);

/// Historical reservations query key (year + 1-based page number).
typedef SportsVenueHistoryQuery = ({String year, int pageNum});

/// Historical reservations from the new sports venue system by year & page.
final sportsVenueHistoryProvider = FutureProvider.autoDispose
    .family<List<sdk.VenueHistoryRecord>?, SportsVenueHistoryQuery>((
      ref,
      query,
    ) async {
      final gateway = await ref.watch(thuKitSportsV2GatewayProvider.future);
      if (gateway == null) return null;
      return gateway.readVenueHistoryRecords(
        year: query.year,
        startDate: '${query.year}-01-01',
        endDate: '${query.year}-12-31',
        pageNum: query.pageNum,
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
  late bool _mobileSummaryExpanded;
  late DateTime _selectedDate;
  late String _gymId;
  late String _itemId;
  final Set<String> _favoriteVenueKeys = <String>{};
  bool _showCustomIds = false;
  bool _matrixView = false;
  bool _onlyBookable = false;
  bool _recordsExpanded = true;
  bool _creditExpanded = true;
  bool _historyExpanded = true;
  late String _historyYear;
  int _historyPageNum = 1;
  late final TextEditingController _gymIdController;
  late final TextEditingController _itemIdController;

  @override
  void initState() {
    super.initState();
    _mobileSummaryExpanded = widget.initialTabIndex == 1;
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

  static String _venueKey(String gymId, String itemId) => '$gymId:$itemId';

  void _toggleFavoriteCurrentVenue() {
    final key = _venueKey(_gymId, _itemId);
    setState(() {
      if (!_favoriteVenueKeys.add(key)) {
        _favoriteVenueKeys.remove(key);
      }
    });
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

  SportsVenueHistoryQuery get _historyQuery =>
      (year: _historyYear, pageNum: _historyPageNum);

  Future<void> _refreshAll() async {
    final query = _currentQuery;
    ref.invalidate(sportsResourcesProvider(query));
    ref.invalidate(sportsVenueCreditProvider);
    ref.invalidate(sportsVenueHistoryProvider(_historyQuery));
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
    SportsVenuePreset? matchedPreset;
    for (final preset in defaultSportsVenuePresets) {
      if (preset.gymId == _gymId && preset.itemId == _itemId) {
        matchedPreset = preset;
        break;
      }
    }
    await showThudoDialog<void>(
      context: context,
      builder: (_) => _SportsPeriodAvailabilityDialog(
        initialDate: _selectedDate,
        initialVenueName: matchedPreset?.venueName,
        initialItemName: matchedPreset?.itemName,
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

  Future<void> _openUpdatePhoneDialog(String? currentPhone) async {
    final controller = TextEditingController(text: currentPhone ?? '');
    String? errorText;
    bool submitting = false;
    try {
      final updated = await showThudoDialog<bool>(
        context: context,
        builder: (dialogContext) => StatefulBuilder(
          builder: (context, setDialogState) => ThudoDialog(
            key: const ValueKey('sports-update-phone-dialog'),
            title: const Text('更新体育场馆联系电话'),
            body: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  '将同步更新 50.tsinghua.edu.cn 体育场馆账户的联系电话。',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: ThudoColors.of(context).muted,
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  key: const ValueKey('sports-update-phone-input'),
                  controller: controller,
                  keyboardType: TextInputType.phone,
                  decoration: const InputDecoration(
                    labelText: '联系电话',
                    hintText: '请输入 11 位手机号',
                    isDense: true,
                    border: OutlineInputBorder(),
                  ),
                ),
                if (errorText != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    errorText!,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: ThudoColors.of(context).danger,
                    ),
                  ),
                ],
              ],
            ),
            actions: [
              _foruiButton(
                context,
                variant: FButtonVariant.ghost,
                onPress: submitting
                    ? null
                    : () => Navigator.of(dialogContext).pop(false),
                child: const Text('取消'),
              ),
              _foruiButton(
                context,
                key: const ValueKey('sports-update-phone-confirm'),
                variant: FButtonVariant.primary,
                onPress: submitting
                    ? null
                    : () async {
                        final phone = controller.text.trim();
                        if (phone.isEmpty) {
                          setDialogState(() => errorText = '请输入联系电话');
                          return;
                        }
                        setDialogState(() {
                          submitting = true;
                          errorText = null;
                        });
                        try {
                          await ref
                              .read(sportsV2ActionsProvider)
                              .updatePhone(phone, refreshQuery: _currentQuery);
                          if (dialogContext.mounted) {
                            Navigator.of(dialogContext).pop(true);
                          }
                        } on Object catch (error) {
                          setDialogState(() {
                            submitting = false;
                            errorText = sportsFailureMessage(error);
                          });
                        }
                      },
                child: Text(submitting ? '保存中…' : '确认更新'),
              ),
            ],
          ),
        ),
      );
      if (updated == true && mounted) {
        showThudoToast(context, '体育场馆联系电话已更新');
      }
    } finally {
      controller.dispose();
    }
  }

  Future<void> _cancelVenueHistoryRecord(sdk.VenueHistoryRecord record) async {
    final confirmed = await showThudoDialog<bool>(
      context: context,
      builder: (dialogContext) => ThudoDialog(
        key: const ValueKey('sports-venue-cancel-dialog'),
        title: const Text('取消新系统场馆预约'),
        body: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '确认取消以下场馆预约吗？取消后将释放该时段。',
              style: Theme.of(dialogContext).textTheme.bodySmall?.copyWith(
                color: ThudoColors.of(dialogContext).muted,
              ),
            ),
            const SizedBox(height: 10),
            Text(
              record.title.isNotEmpty ? record.title : record.sceneName,
              style: Theme.of(dialogContext).textTheme.titleSmall,
            ),
            if (record.resvTime.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(
                record.resvTime,
                style: Theme.of(dialogContext).textTheme.bodySmall,
              ),
            ],
          ],
        ),
        actions: [
          _foruiButton(
            dialogContext,
            variant: FButtonVariant.ghost,
            onPress: () => Navigator.of(dialogContext).pop(false),
            child: const Text('暂不取消'),
          ),
          _foruiButton(
            dialogContext,
            key: const ValueKey('sports-venue-cancel-confirm'),
            variant: FButtonVariant.destructive,
            onPress: () => Navigator.of(dialogContext).pop(true),
            child: const Text('确认取消'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    try {
      await ref
          .read(sportsV2ActionsProvider)
          .venueCancelReserve(record.resvUuid);
      if (!mounted) return;
      ref.invalidate(sportsVenueHistoryProvider(_historyQuery));
      showThudoToast(context, '已提交场馆预约取消请求');
    } on Object catch (error) {
      if (!mounted) return;
      showThudoToast(context, sportsFailureMessage(error), isError: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final query = _currentQuery;
    final resourcesAsync = ref.watch(sportsResourcesProvider(query));
    final recordsAsync = ref.watch(sportsRecordsProvider);
    final creditAsync = ref.watch(sportsVenueCreditProvider);
    final historyAsync = ref.watch(sportsVenueHistoryProvider(_historyQuery));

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
            constraints: const BoxConstraints(maxWidth: 1440),
            child: RefreshIndicator(
              onRefresh: _refreshAll,
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final isWide = constraints.maxWidth >= 960;
                  final venueMain = _buildVenueMainSection(
                    context,
                    query: query,
                    resourcesAsync: resourcesAsync,
                  );
                  if (isWide) {
                    return ListView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      padding: const EdgeInsets.fromLTRB(16, 10, 16, 28),
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(flex: 3, child: venueMain),
                            const SizedBox(width: 16),
                            Expanded(
                              flex: 2,
                              child: _buildSidebarSections(
                                recordsAsync: recordsAsync,
                                creditAsync: creditAsync,
                                historyAsync: historyAsync,
                              ),
                            ),
                          ],
                        ),
                      ],
                    );
                  }
                  return ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(16, 10, 16, 28),
                    children: [
                      _buildMobileSummaryCard(
                        context,
                        recordsAsync: recordsAsync,
                        creditAsync: creditAsync,
                        historyAsync: historyAsync,
                      ),
                      const SizedBox(height: 10),
                      venueMain,
                    ],
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildVenueMainSection(
    BuildContext context, {
    required SportsResourcesQuery query,
    required AsyncValue<sdk.ReadResult<sdk.SportsResources>> resourcesAsync,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          width: double.infinity,
          child: _foruiButton(
            context,
            key: const ValueKey('sports-period-availability-button'),
            variant: FButtonVariant.outline,
            expand: true,
            onPress: _openPeriodAvailabilityDialog,
            prefix: const Icon(Icons.schedule_outlined, size: 15),
            child: const Text('分时段精细查询'),
          ),
        ),
        const SizedBox(height: 8),
        _QueryControlsCard(
          query: query,
          baseDay: _baseDay,
          selectedDate: _selectedDate,
          showCustomIds: _showCustomIds,
          favoriteVenueKeys: _favoriteVenueKeys,
          gymIdController: _gymIdController,
          itemIdController: _itemIdController,
          onSelectPreset: _selectPreset,
          onToggleFavoriteVenue: _toggleFavoriteCurrentVenue,
          onToggleCustomIds: () =>
              setState(() => _showCustomIds = !_showCustomIds),
          onApplyCustomIds: _applyCustomIds,
          onSelectDate: (date) => setState(() => _selectedDate = date),
          onPickDate: _pickDate,
        ),
        const SizedBox(height: 8),
        ThudoFixedProgressSlot(
          active: resourcesAsync.isLoading && resourcesAsync.hasValue,
        ),
        const SizedBox(height: 4),
        resourcesAsync.when(
          skipLoadingOnRefresh: true,
          skipLoadingOnReload: true,
          loading: () => const ThudoClassroomMatrixSkeleton(),
          error: (error, _) => _StatusCard(
            icon: Icons.error_outline_rounded,
            title: '场馆余量读取失败',
            subtitle: sportsFailureMessage(error),
            actionLabel: '重试',
            onAction: () => ref.invalidate(sportsResourcesProvider(query)),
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
            final visibleSlots = _onlyBookable
                ? resources.data
                      .where((slot) => slot.bookable != null)
                      .toList(growable: false)
                : resources.data;
            return ThudoStaleOverlay(
              stale: resourcesAsync.isLoading,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _VenueSummaryCard(
                    resources: resources,
                    bookableCount: bookableCount,
                    onlyBookable: _onlyBookable,
                    onToggleOnlyBookable: () =>
                        setState(() => _onlyBookable = !_onlyBookable),
                    matrixView: _matrixView,
                    onToggleView: (isMatrix) =>
                        setState(() => _matrixView = isMatrix),
                    onUpdatePhone: _openUpdatePhoneDialog,
                  ),
                  const SizedBox(height: 8),
                  if (visibleSlots.isEmpty)
                    _StatusCard(
                      icon: Icons.filter_alt_off_outlined,
                      title: '当前筛选下暂无可预约时段',
                      subtitle: '当日暂无剩余可约场地，可关闭筛选查看全部时段或切换日期。',
                      actionLabel: '显示全部时段',
                      onAction: () => setState(() => _onlyBookable = false),
                    )
                  else
                    ThudoAnimatedSwitcher(
                      child: _matrixView
                          ? KeyedSubtree(
                              key: const ValueKey('sports-view-mode-matrix'),
                              child: _VenueHeatmapMatrix(
                                slots: visibleSlots,
                                onBook: _openBookingDialog,
                              ),
                            )
                          : KeyedSubtree(
                              key: const ValueKey('sports-view-mode-list'),
                              child: ThudoCardGrid(
                                minCardWidth: 272,
                                maxColumns: 3,
                                gap: 8,
                                equalHeights: true,
                                children: [
                                  for (final slot in visibleSlots)
                                    _SlotCard(
                                      slot: slot,
                                      onBook: slot.bookable == null
                                          ? null
                                          : () => _openBookingDialog(slot),
                                    ),
                                ],
                              ),
                            ),
                    ),
                ],
              ),
            );
          },
        ),
      ],
    );
  }

  Widget _buildSidebarSections({
    required AsyncValue<sdk.ReadResult<List<sdk.SportsReservationRecord>>>
    recordsAsync,
    required AsyncValue<List<sdk.VenueCreditRecord>?> creditAsync,
    required AsyncValue<List<sdk.VenueHistoryRecord>?> historyAsync,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _RecordsSection(
          recordsAsync: recordsAsync,
          expanded: _recordsExpanded,
          onToggleExpanded: () =>
              setState(() => _recordsExpanded = !_recordsExpanded),
          onRetry: () => ref.read(sportsRecordsProvider.notifier).refresh(),
          onCancelRecord: _confirmCancel,
        ),
        _SportsCreditSection(
          creditAsync: creditAsync,
          expanded: _creditExpanded,
          onToggleExpanded: () =>
              setState(() => _creditExpanded = !_creditExpanded),
          onRefresh: () => ref.invalidate(sportsVenueCreditProvider),
        ),
        _SportsHistorySection(
          selectedYear: _historyYear,
          pageNum: _historyPageNum,
          yearOptions: _historyYearOptions,
          historyAsync: historyAsync,
          expanded: _historyExpanded,
          onToggleExpanded: () =>
              setState(() => _historyExpanded = !_historyExpanded),
          onSelectYear: (year) => setState(() {
            _historyYear = year;
            _historyPageNum = 1;
          }),
          onChangePage: (page) => setState(() {
            _historyPageNum = page;
          }),
          onRefresh: () =>
              ref.invalidate(sportsVenueHistoryProvider(_historyQuery)),
          onCancelVenueReserve: _cancelVenueHistoryRecord,
        ),
      ],
    );
  }

  Widget _buildMobileSummaryCard(
    BuildContext context, {
    required AsyncValue<sdk.ReadResult<List<sdk.SportsReservationRecord>>>
    recordsAsync,
    required AsyncValue<List<sdk.VenueCreditRecord>?> creditAsync,
    required AsyncValue<List<sdk.VenueHistoryRecord>?> historyAsync,
  }) {
    final theme = Theme.of(context);
    final colors = ThudoColors.of(context);
    final tokens = ThudoThemeExtension.of(context);

    final String recordsBadgeText;
    if (recordsAsync.isLoading && !recordsAsync.hasValue) {
      recordsBadgeText = '预约读取中';
    } else if (recordsAsync.hasError && !recordsAsync.hasValue) {
      recordsBadgeText = '预约读取失败';
    } else {
      final count = recordsAsync.value?.data.length ?? 0;
      recordsBadgeText = '$count 条预约';
    }

    int? creditScore;
    if (creditAsync.value case final creditRecords?) {
      final activeDelta = creditRecords
          .where((record) => record.active)
          .fold<int>(0, (sum, record) {
            final pts = record.score;
            return sum + (pts < 0 ? pts : -pts);
          });
      creditScore = (100 + activeDelta).clamp(0, 100);
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ThudoSurface(
          key: const ValueKey('sports-mobile-summary-card'),
          tone: ThudoSurfaceTone.subtle,
          padding: EdgeInsets.zero,
          child: InkWell(
            key: const ValueKey('sports-mobile-summary-toggle'),
            borderRadius: BorderRadius.circular(14),
            onTap: () => setState(
              () => _mobileSummaryExpanded = !_mobileSummaryExpanded,
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
              child: Row(
                children: [
                  Icon(
                    Icons.event_note_outlined,
                    size: 18,
                    color: colors.primary,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          '我的预约与信用',
                          style: theme.textTheme.titleSmall?.copyWith(
                            color: colors.ink,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        _StatusBadge(
                          label: recordsBadgeText,
                          foreground: colors.primary,
                          background: colors.primarySoft,
                        ),
                        if (creditScore != null) ...[
                          Builder(
                            builder: (_) {
                              final scoreColor = creditScore! >= 90
                                  ? tokens.success
                                  : creditScore >= 70
                                  ? tokens.warning
                                  : tokens.danger;
                              return _StatusBadge(
                                label: '信用分 $creditScore/100',
                                foreground: scoreColor,
                                background: scoreColor.withValues(alpha: 0.12),
                              );
                            },
                          ),
                        ],
                      ],
                    ),
                  ),
                  ThudoExpandChevron(
                    expanded: _mobileSummaryExpanded,
                    size: 20,
                    color: colors.muted,
                  ),
                ],
              ),
            ),
          ),
        ),
        ThudoCollapsibleSection(
          expanded: _mobileSummaryExpanded,
          child: Padding(
            padding: const EdgeInsets.only(top: 8),
            child: _buildSidebarSections(
              recordsAsync: recordsAsync,
              creditAsync: creditAsync,
              historyAsync: historyAsync,
            ),
          ),
        ),
      ],
    );
  }
}

class _QueryControlsCard extends StatelessWidget {
  const _QueryControlsCard({
    required this.query,
    required this.baseDay,
    required this.selectedDate,
    required this.showCustomIds,
    required this.favoriteVenueKeys,
    required this.gymIdController,
    required this.itemIdController,
    required this.onSelectPreset,
    required this.onToggleFavoriteVenue,
    required this.onToggleCustomIds,
    required this.onApplyCustomIds,
    required this.onSelectDate,
    required this.onPickDate,
  });

  final SportsResourcesQuery query;
  final DateTime baseDay;
  final DateTime selectedDate;
  final bool showCustomIds;
  final Set<String> favoriteVenueKeys;
  final TextEditingController gymIdController;
  final TextEditingController itemIdController;
  final ValueChanged<SportsVenuePreset> onSelectPreset;
  final VoidCallback onToggleFavoriteVenue;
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

    final currentVenueKey = '${query.gymId}:${query.itemId}';
    final isCurrentVenueFavorite = favoriteVenueKeys.contains(currentVenueKey);
    final orderedPresets = [
      for (final preset in defaultSportsVenuePresets)
        if (favoriteVenueKeys.contains('${preset.gymId}:${preset.itemId}'))
          preset,
      for (final preset in defaultSportsVenuePresets)
        if (!favoriteVenueKeys.contains('${preset.gymId}:${preset.itemId}'))
          preset,
    ];

    return ThudoSurface(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ThudoEqualRow(
            spacing: 6,
            runSpacing: 6,
            minItemWidth: 108,
            maxColumns: 4,
            children: [
              for (final preset in orderedPresets)
                ThudoFilterPill(
                  icon: favoriteVenueKeys.contains(
                    '${preset.gymId}:${preset.itemId}',
                  )
                      ? Icons.star_rounded
                      : null,
                  label: preset.label,
                  selected:
                      query.gymId == preset.gymId &&
                      query.itemId == preset.itemId,
                  expand: true,
                  onPressed: () => onSelectPreset(preset),
                ),
            ],
          ),
          const SizedBox(height: 6),
          ThudoEqualRow(
            spacing: 6,
            runSpacing: 6,
            minItemWidth: 110,
            children: [
              _foruiButton(
                context,
                key: const ValueKey('sports-favorite-venue-toggle'),
                variant: isCurrentVenueFavorite
                    ? FButtonVariant.secondary
                    : FButtonVariant.ghost,
                size: FButtonSizeVariant.sm,
                expand: true,
                onPress: onToggleFavoriteVenue,
                prefix: Icon(
                  isCurrentVenueFavorite
                      ? Icons.star_rounded
                      : Icons.star_outline_rounded,
                  size: 15,
                ),
                child: Text(isCurrentVenueFavorite ? '已收藏' : '收藏'),
              ),
              _foruiButton(
                context,
                variant: FButtonVariant.ghost,
                size: FButtonSizeVariant.sm,
                expand: true,
                onPress: onToggleCustomIds,
                prefix: ThudoExpandChevron(expanded: showCustomIds, size: 15),
                child: Text(showCustomIds ? '收起编号' : '自定义编号'),
              ),
            ],
          ),
          ThudoCollapsibleSection(
            expanded: showCustomIds,
            child: Padding(
              padding: const EdgeInsets.only(top: 8),
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final gymField = ThudoTextField(
                    controller: gymIdController,
                    keyboardType: TextInputType.number,
                    label: const Text('场馆编号 (gymId)'),
                  );
                  final itemField = ThudoTextField(
                    controller: itemIdController,
                    keyboardType: TextInputType.number,
                    label: const Text('项目编号 (itemId)'),
                  );
                  final applyButton = _foruiButton(
                    context,
                    variant: FButtonVariant.primary,
                    expand: true,
                    onPress: onApplyCustomIds,
                    child: const Text('查询'),
                  );
                  if (constraints.maxWidth < 420) {
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            Expanded(child: gymField),
                            const SizedBox(width: 8),
                            Expanded(child: itemField),
                          ],
                        ),
                        const SizedBox(height: 8),
                        SizedBox(width: double.infinity, child: applyButton),
                      ],
                    );
                  }
                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Expanded(child: gymField),
                      const SizedBox(width: 8),
                      Expanded(child: itemField),
                      const SizedBox(width: 8),
                      applyButton,
                    ],
                  );
                },
              ),
            ),
          ),
          const SizedBox(height: 7),
          Row(
            children: [
              Expanded(
                child: ThudoEqualRow(
                  spacing: 6,
                  runSpacing: 6,
                  minItemWidth: 92,
                  maxColumns: 5,
                  children: [
                    for (final day in quickDays)
                      ThudoFilterPill(
                        label: day.label,
                        selected: formatSportsDate(day.date) == query.date,
                        expand: true,
                        onPressed: () => onSelectDate(day.date),
                      ),
                    _foruiButton(
                      context,
                      variant: FButtonVariant.outline,
                      size: FButtonSizeVariant.sm,
                      expand: true,
                      onPress: onPickDate,
                      prefix: const Icon(
                        Icons.calendar_today_rounded,
                        size: 14,
                      ),
                      child: const Text('选择日期'),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: colors.surfaceSubtle,
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(
                    color: colors.border.withValues(alpha: 0.7),
                  ),
                ),
                child: Text(
                  query.date,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: colors.muted,
                    fontWeight: FontWeight.w600,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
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
    required this.onlyBookable,
    required this.onToggleOnlyBookable,
    required this.matrixView,
    required this.onToggleView,
    this.onUpdatePhone,
  });

  final sdk.SportsResources resources;
  final int bookableCount;
  final bool onlyBookable;
  final VoidCallback onToggleOnlyBookable;
  final bool matrixView;
  final ValueChanged<bool> onToggleView;
  final ValueChanged<String?>? onUpdatePhone;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = ThudoThemeExtension.of(context);
    final colors = ThudoColors.of(context);
    final total = resources.data.length;
    final ratio = total == 0 ? 0.0 : (bookableCount / total).clamp(0.0, 1.0);
    final barColor = bookableCount == 0
        ? tokens.danger
        : (ratio >= 0.4 ? tokens.success : tokens.warning);
    final pct = (ratio * 100).round();

    return ThudoSurface(
      tone: ThudoSurfaceTone.subtle,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
      child: Wrap(
        spacing: 10,
        runSpacing: 6,
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(
                  color: barColor,
                  shape: BoxShape.circle,
                ),
              ),
              Text(
                '可预约 $bookableCount / 共 $total 个时段',
                style: theme.textTheme.labelLarge?.copyWith(
                  color: colors.ink,
                  fontWeight: FontWeight.w700,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: barColor.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  '余量 $pct%',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: barColor,
                    fontWeight: FontWeight.w700,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
              Text(
                '场馆限额 ${resources.count}（初始 ${resources.init}）',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: colors.muted,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
              if (resources.phone != null && resources.phone!.isNotEmpty)
                const ThudoStatusPill(
                  label: '已绑定联系电话',
                  tone: ThudoStatusTone.primary,
                  compact: true,
                ),
              if (onUpdatePhone != null)
                _foruiButton(
                  context,
                  key: const ValueKey('sports-update-phone-button'),
                  variant: FButtonVariant.ghost,
                  size: FButtonSizeVariant.sm,
                  onPress: () => onUpdatePhone!(resources.phone),
                  prefix: const Icon(Icons.phone_outlined, size: 13),
                  child: Text(
                    resources.phone != null && resources.phone!.isNotEmpty
                        ? '修改电话'
                        : '绑定电话',
                  ),
                ),
            ],
          ),
          ThudoEqualRow(
            spacing: 8,
            runSpacing: 8,
            minItemWidth: 96,
            children: [
              ThudoFilterPill(
                key: const ValueKey('sports-only-bookable-toggle'),
                label: '仅看可预约',
                selected: onlyBookable,
                expand: true,
                onPressed: onToggleOnlyBookable,
              ),
              _ViewModeChip(
                key: const ValueKey('sports-view-matrix'),
                icon: Icons.grid_view_rounded,
                label: '矩阵',
                selected: matrixView,
                onTap: () => onToggleView(true),
              ),
              _ViewModeChip(
                key: const ValueKey('sports-view-list'),
                icon: Icons.view_list_rounded,
                label: '列表',
                selected: !matrixView,
                onTap: () => onToggleView(false),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ViewModeChip extends StatelessWidget {
  const _ViewModeChip({
    super.key,
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = ThudoColors.of(context);
    final theme = Theme.of(context);
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(999),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: selected ? colors.primary : colors.surface,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(
            color: selected ? colors.primary : colors.border,
          ),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          mainAxisSize: MainAxisSize.max,
          children: [
            Icon(
              icon,
              size: 14,
              color: selected ? Colors.white : colors.muted,
            ),
            const SizedBox(width: 4),
            Text(
              label,
              style: theme.textTheme.labelSmall?.copyWith(
                color: selected ? Colors.white : colors.muted,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _VenueHeatmapMatrix extends StatelessWidget {
  const _VenueHeatmapMatrix({
    required this.slots,
    required this.onBook,
  });

  final List<sdk.SportsResource> slots;
  final ValueChanged<sdk.SportsResource> onBook;

  String _compactPrice(String? raw) {
    final trimmed = raw?.trim() ?? '';
    if (trimmed.isEmpty) return '可约';
    final numMatch = RegExp(r'\d+(?:\.\d+)?').firstMatch(trimmed);
    if (numMatch != null) {
      final n = numMatch.group(0)!;
      final clean = n.endsWith('.00')
          ? n.substring(0, n.length - 3)
          : (n.endsWith('.0') ? n.substring(0, n.length - 2) : n);
      return '¥$clean';
    }
    return trimmed;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = ThudoColors.of(context);
    final tokens = ThudoThemeExtension.of(context);

    final fields = <String>[];
    final fieldSet = <String>{};
    final timeSlots = <String>[];
    final timeSet = <String>{};
    final grid = <String, Map<String, sdk.SportsResource>>{};

    for (final slot in slots) {
      final f = slot.fieldName.trim().isEmpty ? '场地' : slot.fieldName.trim();
      final t = slot.timeSession.trim().isEmpty ? '时段' : slot.timeSession.trim();
      if (fieldSet.add(f)) fields.add(f);
      if (timeSet.add(t)) timeSlots.add(t);
      grid.putIfAbsent(f, () => <String, sdk.SportsResource>{})[t] = slot;
    }

    const fieldColWidth = 88.0;
    const cellWidth = 74.0;
    const cellHeight = 36.0;
    const cellGap = 5.0;

    return ThudoSurface(
      key: const ValueKey('sports-heatmap-matrix'),
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: 12,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                '场地 × 时段余量矩阵',
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: colors.ink,
                ),
              ),
              _MatrixLegendItem(color: tokens.success, label: '可预约（点击预约）'),
              _MatrixLegendItem(color: tokens.info, label: '已预约'),
              _MatrixLegendItem(
                color: colors.muted.withValues(alpha: 0.35),
                label: '已满/不可约',
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: fieldColWidth,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SizedBox(
                      height: 30,
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: Text(
                          '场地',
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: colors.muted,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                    for (final field in fields) ...[
                      const SizedBox(height: cellGap),
                      SizedBox(
                        height: cellHeight,
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: Padding(
                            padding: const EdgeInsets.only(right: 8),
                            child: Text(
                              field,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.labelMedium?.copyWith(
                                color: colors.ink,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              Expanded(
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          for (var c = 0; c < timeSlots.length; c++) ...[
                            if (c > 0) const SizedBox(width: cellGap),
                            SizedBox(
                              width: cellWidth,
                              height: 30,
                              child: Center(
                                child: Text(
                                  timeSlots[c],
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    color: colors.muted,
                                    fontWeight: FontWeight.w600,
                                    fontFeatures: const [
                                      FontFeature.tabularFigures(),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                      for (final field in fields) ...[
                        const SizedBox(height: cellGap),
                        Row(
                          children: [
                            for (var c = 0; c < timeSlots.length; c++) ...[
                              if (c > 0) const SizedBox(width: cellGap),
                              _buildMatrixCell(
                                context,
                                slot: grid[field]?[timeSlots[c]],
                                width: cellWidth,
                                height: cellHeight,
                                colors: colors,
                                tokens: tokens,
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
        ],
      ),
    );
  }

  Widget _buildMatrixCell(
    BuildContext context, {
    required sdk.SportsResource? slot,
    required double width,
    required double height,
    required OverviewColors colors,
    required ThudoThemeExtension tokens,
  }) {
    final theme = Theme.of(context);
    if (slot == null) {
      return Container(
        width: width,
        height: height,
        decoration: BoxDecoration(
          color: colors.surfaceSubtle.withValues(alpha: 0.55),
          borderRadius: BorderRadius.circular(8),
        ),
        alignment: Alignment.center,
        child: Text(
          '—',
          style: theme.textTheme.labelSmall?.copyWith(color: colors.faint),
        ),
      );
    }

    final isBookable = slot.bookable != null;
    final isBooked = !isBookable && slot.bookId != null && slot.bookId!.isNotEmpty;
    final isLocked = !isBookable && !isBooked && slot.locked == true;

    final Color bg;
    final Color border;
    final Color fg;
    final String label;

    if (isBookable) {
      bg = tokens.success.withValues(alpha: 0.16);
      border = tokens.success.withValues(alpha: 0.55);
      fg = tokens.success;
      label = _compactPrice(slot.cost);
    } else if (isBooked) {
      bg = tokens.info.withValues(alpha: 0.14);
      border = tokens.info.withValues(alpha: 0.45);
      fg = tokens.info;
      label = '已约';
    } else if (isLocked) {
      bg = colors.amberSoft;
      border = colors.amber.withValues(alpha: 0.38);
      fg = colors.amber;
      label = '锁定';
    } else {
      bg = colors.surfaceSubtle.withValues(alpha: 0.72);
      border = colors.border.withValues(alpha: 0.5);
      fg = colors.muted.withValues(alpha: 0.62);
      label = '已满';
    }

    final radius = BorderRadius.circular(8);
    final box = Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: bg,
        borderRadius: radius,
        border: Border.all(color: border, width: 0.9),
      ),
      alignment: Alignment.center,
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: Text(
        label,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: theme.textTheme.labelSmall?.copyWith(
          color: fg,
          fontWeight: isBookable ? FontWeight.w700 : FontWeight.w600,
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
      ),
    );

    if (!isBookable) return box;

    return Tooltip(
      message: '${slot.fieldName} · ${slot.timeSession} · 点击预约',
      child: Material(
        color: Colors.transparent,
        borderRadius: radius,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => onBook(slot),
          borderRadius: radius,
          child: box,
        ),
      ),
    );
  }
}

class _MatrixLegendItem extends StatelessWidget {
  const _MatrixLegendItem({required this.color, required this.label});

  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) {
    final colors = ThudoColors.of(context);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.25),
            borderRadius: BorderRadius.circular(3),
            border: Border.all(color: color, width: 1),
          ),
        ),
        const SizedBox(width: 5),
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

class _SlotCard extends StatelessWidget {
  const _SlotCard({required this.slot, required this.onBook});

  final sdk.SportsResource slot;
  final VoidCallback? onBook;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = ThudoColors.of(context);
    final status = _slotStatus(context, slot);
    final isBookable = slot.bookable != null;

    return ThudoSurface(
      tone: isBookable ? ThudoSurfaceTone.raised : ThudoSurfaceTone.subtle,
      padding: EdgeInsets.zero,
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              width: 3.5,
              decoration: BoxDecoration(
                color: status.accent,
                borderRadius: const BorderRadius.only(
                  topLeft: Radius.circular(14),
                  bottomLeft: Radius.circular(14),
                ),
              ),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Row(
                            children: [
                              Flexible(
                                child: Text(
                                  slot.fieldName,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.titleSmall?.copyWith(
                                    color: isBookable
                                        ? colors.ink
                                        : colors.muted,
                                    fontWeight: isBookable
                                        ? FontWeight.w700
                                        : FontWeight.w600,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 6),
                              _StatusBadge(
                                label: status.label,
                                foreground: status.foreground,
                                background: status.background,
                              ),
                            ],
                          ),
                          const SizedBox(height: 5),
                          Wrap(
                            spacing: 10,
                            runSpacing: 3,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.schedule_rounded,
                                    size: 14,
                                    color: isBookable
                                        ? status.accent
                                        : colors.faint,
                                  ),
                                  const SizedBox(width: 4),
                                  Text(
                                    slot.timeSession,
                                    style: theme.textTheme.bodySmall?.copyWith(
                                      color: isBookable
                                          ? colors.ink
                                          : colors.muted,
                                      fontWeight: FontWeight.w600,
                                      letterSpacing: 0.2,
                                      fontFeatures: const [
                                        FontFeature.tabularFigures(),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                              if (slot.cost != null && slot.cost!.isNotEmpty)
                                Text(
                                  '费用 ${slot.cost!}',
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: isBookable
                                        ? colors.ink
                                        : colors.muted,
                                    fontWeight: isBookable
                                        ? FontWeight.w700
                                        : FontWeight.w500,
                                    fontFeatures: const [
                                      FontFeature.tabularFigures(),
                                    ],
                                  ),
                                ),
                              if (slot.userType != null &&
                                  slot.userType!.isNotEmpty)
                                Text(
                                  slot.userType!,
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    color: colors.muted,
                                  ),
                                ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 10),
                    ThudoButton(
                      variant: isBookable
                          ? FButtonVariant.primary
                          : FButtonVariant.outline,
                      size: FButtonSizeVariant.sm,
                      mainAxisSize: MainAxisSize.min,
                      onPress: onBook,
                      child: Text(onBook != null ? '预约' : '不可约'),
                    ),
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
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ThudoFixedProgressSlot(
          active: recordsAsync.isLoading && recordsAsync.hasValue,
        ),
        recordsAsync.when(
          skipLoadingOnRefresh: true,
          skipLoadingOnReload: true,
          loading: () => const ThudoListSkeleton(itemCount: 3, dense: true),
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
            return ThudoStaleOverlay(
              stale: recordsAsync.isLoading,
              child: Column(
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
                        prefix: ThudoExpandChevron(expanded: expanded, size: 18),
                        child: Text(expanded ? '收起' : '展开'),
                      ),
                    ],
                  ),
                  ThudoCollapsibleSection(
                    expanded: expanded,
                    child: Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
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
                      ),
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      ],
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
    this.icon,
    required this.title,
    required this.subtitle,
    this.actionLabel,
    this.onAction,
  });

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
          if (icon != null) Icon(icon, size: 34, color: colors.muted),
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

({String label, Color foreground, Color background, Color accent}) _slotStatus(
  BuildContext context,
  sdk.SportsResource slot,
) {
  final colors = ThudoColors.of(context);
  final tokens = ThudoThemeExtension.of(context);
  if (slot.bookable != null) {
    return (
      label: '可预约',
      foreground: tokens.success,
      background: tokens.success.withValues(alpha: 0.14),
      accent: tokens.success,
    );
  }
  if (slot.locked == true) {
    return (
      label: '已锁定',
      foreground: colors.amber,
      background: colors.amberSoft,
      accent: colors.amber,
    );
  }
  if (slot.bookId != null && slot.bookId!.isNotEmpty) {
    return (
      label: '已预约',
      foreground: tokens.info,
      background: tokens.info.withValues(alpha: 0.13),
      accent: tokens.info,
    );
  }
  return (
    label: '不可网约',
    foreground: colors.muted.withValues(alpha: 0.78),
    background: colors.surfaceSubtle,
    accent: colors.border,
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

  final AsyncValue<List<sdk.VenueCreditRecord>?> creditAsync;
  final bool expanded;
  final VoidCallback onToggleExpanded;
  final VoidCallback onRefresh;

  int _computeCreditScore(List<sdk.VenueCreditRecord> records) {
    final activeDelta = records
        .where((record) => record.active)
        .fold<int>(0, (sum, record) {
          final pts = record.score;
          return sum + (pts < 0 ? pts : -pts);
        });
    return (100 + activeDelta).clamp(0, 100);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = ThudoColors.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ThudoFixedProgressSlot(
          active: creditAsync.isLoading && creditAsync.hasValue,
        ),
        creditAsync.when(
          skipLoadingOnRefresh: true,
          skipLoadingOnReload: true,
          loading: () => const Padding(
            padding: EdgeInsets.only(top: 12),
            child: ThudoMetricGridSkeleton(metricCount: 3, listItemCount: 2),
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
          data: (records) {
            if (records == null) return const SizedBox.shrink();
            final tokens = ThudoThemeExtension.of(context);
            final currentScore = _computeCreditScore(records);
            final activeCount = records.where((r) => r.active).length;
            final scoreColor = currentScore >= 90
                ? tokens.success
                : currentScore >= 70
                ? tokens.warning
                : tokens.danger;
            final scoreBg = scoreColor.withValues(alpha: 0.12);

            return ThudoStaleOverlay(
              stale: creditAsync.isLoading,
              child: Padding(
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
                        Flexible(
                          child: Text(
                            '体育信用分与违约记录',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.titleMedium?.copyWith(
                              color: colors.ink,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        _StatusBadge(
                          label: '$currentScore 分',
                          foreground: scoreColor,
                          background: scoreBg,
                        ),
                        const SizedBox(width: 4),
                        ThudoIconButton(
                          key: const ValueKey('sports-credit-refresh'),
                          tooltip: '刷新信用分',
                          onPressed: onRefresh,
                          icon: const Icon(Icons.refresh_rounded, size: 18),
                        ),
                        _foruiButton(
                          context,
                          variant: FButtonVariant.ghost,
                          size: FButtonSizeVariant.sm,
                          onPress: onToggleExpanded,
                          prefix: ThudoExpandChevron(expanded: expanded, size: 16),
                          child: Text(expanded ? '收起' : '展开'),
                        ),
                      ],
                    ),
                    ThudoCollapsibleSection(
                      expanded: expanded,
                      child: Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: ThudoSurface(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 12,
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                crossAxisAlignment: CrossAxisAlignment.center,
                                children: [
                                  ThudoProgressRing(
                                    value: (currentScore / 100).clamp(0.0, 1.0),
                                    size: 64,
                                    strokeWidth: 6,
                                    activeColor: scoreColor,
                                    center: Column(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Text(
                                          '$currentScore',
                                          style: theme.textTheme.titleMedium?.copyWith(
                                    color: scoreColor,
                                    fontWeight: FontWeight.w800,
                                    height: 1.0,
                                    fontFeatures: const [
                                      FontFeature.tabularFigures(),
                                    ],
                                  ),
                                ),
                                Text(
                                  '/100',
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    color: colors.muted,
                                    fontSize: 10,
                                    fontFeatures: const [
                                      FontFeature.tabularFigures(),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Wrap(
                                  spacing: 8,
                                  runSpacing: 4,
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  children: [
                                    Text(
                                      '当前信用分 $currentScore 分',
                                      style: theme.textTheme.titleSmall
                                          ?.copyWith(
                                            color: colors.ink,
                                            fontWeight: FontWeight.w700,
                                          ),
                                    ),
                                    ThudoStatusPill(
                                      label: currentScore >= 90
                                          ? '信用极好'
                                          : currentScore >= 70
                                          ? '信用良好'
                                          : '需注意履约',
                                      tone: currentScore >= 90
                                          ? ThudoStatusTone.success
                                          : currentScore >= 70
                                          ? ThudoStatusTone.warning
                                          : ThudoStatusTone.danger,
                                      compact: true,
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  '生效违约 $activeCount 条 · 共 ${records.length} 条记录',
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: colors.muted,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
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
              ),
            ),
                ],
              ),
            ),
          );
          },
        ),
      ],
    );
  }
}

class _SportsCreditRecordRow extends StatelessWidget {
  const _SportsCreditRecordRow({required this.record});

  final sdk.VenueCreditRecord record;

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
    required this.pageNum,
    required this.yearOptions,
    required this.historyAsync,
    required this.expanded,
    required this.onToggleExpanded,
    required this.onSelectYear,
    required this.onChangePage,
    required this.onRefresh,
    this.onCancelVenueReserve,
  });

  final String selectedYear;
  final int pageNum;
  final List<String> yearOptions;
  final AsyncValue<List<sdk.VenueHistoryRecord>?> historyAsync;
  final ValueChanged<sdk.VenueHistoryRecord>? onCancelVenueReserve;
  final bool expanded;
  final VoidCallback onToggleExpanded;
  final ValueChanged<String> onSelectYear;
  final ValueChanged<int> onChangePage;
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
              Flexible(
                child: Text(
                  '新系统场馆历史预约',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleMedium?.copyWith(
                    color: colors.ink,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              if (historyAsync.value case final data?) ...[
                const SizedBox(width: 8),
                _StatusBadge(
                  label: '${data.length} 条',
                  foreground: colors.primary,
                  background: colors.primarySoft,
                ),
              ],
              const SizedBox(width: 4),
              ThudoIconButton(
                key: const ValueKey('sports-history-refresh'),
                tooltip: '刷新历史预约',
                onPressed: onRefresh,
                icon: const Icon(Icons.refresh_rounded, size: 18),
              ),
              _foruiButton(
                context,
                variant: FButtonVariant.ghost,
                size: FButtonSizeVariant.sm,
                onPress: onToggleExpanded,
                prefix: ThudoExpandChevron(expanded: expanded, size: 16),
                child: Text(expanded ? '收起' : '展开'),
              ),
            ],
          ),
          ThudoCollapsibleSection(
            expanded: expanded,
            child: Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  ThudoEqualRow(
                    spacing: 8,
                    runSpacing: 6,
                    minItemWidth: 84,
                    maxColumns: 4,
                    children: [
                      for (final year in yearOptions)
                        ThudoFilterPill(
                          key: ValueKey<String>('sports-history-year-$year'),
                          label: '$year 年',
                          selected: year == selectedYear,
                          expand: true,
                          onPressed: () => onSelectYear(year),
                        ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  ThudoFixedProgressSlot(
                    active: historyAsync.isLoading && historyAsync.hasValue,
                  ),
                  const SizedBox(height: 4),
                  historyAsync.when(
                    skipLoadingOnRefresh: true,
                    skipLoadingOnReload: true,
                    loading: () =>
                        const ThudoListSkeleton(itemCount: 3, dense: true),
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
                    data: (records) {
                      if (records == null) return const SizedBox.shrink();
                      if (records.isEmpty) {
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
                      const pageSize = 20;
                      final hasNextPage = records.length >= pageSize;
                      return ThudoStaleOverlay(
                        stale: historyAsync.isLoading,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            for (var i = 0; i < records.length; i++) ...[
                              if (i > 0) const SizedBox(height: 8),
                              _SportsHistoryRecordCard(
                                record: records[i],
                                onCancel: onCancelVenueReserve,
                              ),
                            ],
                            if (pageNum > 1 || hasNextPage) ...[
                              const SizedBox(height: 10),
                              Row(
                                children: [
                                  Expanded(
                                    child: _foruiButton(
                                      context,
                                      key: const ValueKey(
                                        'sports-history-prev-page',
                                      ),
                                      variant: FButtonVariant.outline,
                                      expand: true,
                                      onPress: pageNum > 1
                                          ? () => onChangePage(pageNum - 1)
                                          : null,
                                      prefix: const Icon(
                                        Icons.chevron_left_rounded,
                                        size: 16,
                                      ),
                                      child: const Text('上一页'),
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Text(
                                    '第 $pageNum 页',
                                    style: theme.textTheme.bodySmall?.copyWith(
                                      color: colors.muted,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: _foruiButton(
                                      context,
                                      key: const ValueKey(
                                        'sports-history-next-page',
                                      ),
                                      variant: FButtonVariant.outline,
                                      expand: true,
                                      onPress: hasNextPage
                                          ? () => onChangePage(pageNum + 1)
                                          : null,
                                      child: const Text('下一页'),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ],
                        ),
                      );
                    },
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

class _SportsHistoryRecordCard extends StatelessWidget {
  const _SportsHistoryRecordCard({required this.record, this.onCancel});

  final sdk.VenueHistoryRecord record;
  final ValueChanged<sdk.VenueHistoryRecord>? onCancel;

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
                    if (isPending &&
                        record.resvUuid.trim().isNotEmpty &&
                        onCancel != null) ...[
                      const SizedBox(width: 6),
                      _foruiButton(
                        context,
                        variant: FButtonVariant.ghost,
                        size: FButtonSizeVariant.sm,
                        onPress: () => onCancel!(record),
                        child: const Text('取消预约'),
                      ),
                    ],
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


class _SportsPeriodCatalogEntry {
  const _SportsPeriodCatalogEntry({
    required this.venueName,
    required this.itemName,
    required this.sceneUuid,
    required this.siteUuid,
  });

  final String venueName;
  final String itemName;
  final String sceneUuid;
  final String siteUuid;
}

const List<_SportsPeriodCatalogEntry> _kSportsPeriodCatalog = [
  _SportsPeriodCatalogEntry(
    venueName: '气膜馆',
    itemName: '羽毛球',
    sceneUuid: 'qimo-hall',
    siteUuid: 'qimo-badminton',
  ),
  _SportsPeriodCatalogEntry(
    venueName: '综合体育馆',
    itemName: '羽毛球',
    sceneUuid: 'zongti-hall',
    siteUuid: 'zongti-badminton',
  ),
  _SportsPeriodCatalogEntry(
    venueName: '综合体育馆',
    itemName: '乒乓球',
    sceneUuid: 'zongti-hall',
    siteUuid: 'zongti-tabletennis',
  ),
  _SportsPeriodCatalogEntry(
    venueName: '西体育馆',
    itemName: '羽毛球',
    sceneUuid: 'xiti-hall',
    siteUuid: 'xiti-badminton',
  ),
  _SportsPeriodCatalogEntry(
    venueName: '西体育馆',
    itemName: '篮球',
    sceneUuid: 'xiti-hall',
    siteUuid: 'xiti-basketball',
  ),
  _SportsPeriodCatalogEntry(
    venueName: '北体育馆',
    itemName: '羽毛球',
    sceneUuid: 'beiti-hall',
    siteUuid: 'beiti-badminton',
  ),
];

const List<({String code, String label})> _kSportsSiteTypeOptions = [
  (code: '1', label: '个人散客'),
  (code: '2', label: '团体包场'),
  (code: '3', label: '教学/活动'),
];

List<String> _buildHalfHourTimeOptions() {
  final options = <String>[];
  for (var hour = 6; hour <= 22; hour++) {
    final hh = hour.toString().padLeft(2, '0');
    options.add('$hh:00');
    if (hour < 22) {
      options.add('$hh:30');
    }
  }
  return options;
}

final List<String> _kHalfHourTimeOptions = _buildHalfHourTimeOptions();

class _SportsPeriodAvailabilityDialog extends ConsumerStatefulWidget {
  const _SportsPeriodAvailabilityDialog({
    required this.initialDate,
    this.initialVenueName,
    this.initialItemName,
  });

  final DateTime initialDate;
  final String? initialVenueName;
  final String? initialItemName;

  @override
  ConsumerState<_SportsPeriodAvailabilityDialog> createState() =>
      _SportsPeriodAvailabilityDialogState();
}

class _SportsPeriodAvailabilityDialogState
    extends ConsumerState<_SportsPeriodAvailabilityDialog> {
  late String _selectedVenueName;
  late String _selectedItemName;
  String _siteType = '1';
  late DateTime _startDate;
  late DateTime _endDate;
  String _startTime = '08:00';
  String _endTime = '22:00';

  bool _showAdvancedUuid = false;
  late final TextEditingController _customSceneUuidController;
  late final TextEditingController _customSiteUuidController;

  bool _loading = false;
  String? _errorMessage;
  List<sdk.VenuePeriodSlot>? _result;

  List<String> get _venueNames {
    final seen = <String>{};
    return [
      for (final entry in _kSportsPeriodCatalog)
        if (seen.add(entry.venueName)) entry.venueName,
    ];
  }

  List<_SportsPeriodCatalogEntry> _itemsForVenue(String venueName) {
    return _kSportsPeriodCatalog
        .where((e) => e.venueName == venueName)
        .toList(growable: false);
  }

  _SportsPeriodCatalogEntry get _selectedEntry {
    return _kSportsPeriodCatalog.firstWhere(
      (e) =>
          e.venueName == _selectedVenueName && e.itemName == _selectedItemName,
      orElse: () => _kSportsPeriodCatalog.first,
    );
  }

  DateTime get _anchorDay => DateTime(
    widget.initialDate.year,
    widget.initialDate.month,
    widget.initialDate.day,
  );

  @override
  void initState() {
    super.initState();
    final initialEntry = _kSportsPeriodCatalog.firstWhere(
      (e) =>
          e.venueName == widget.initialVenueName &&
          (widget.initialItemName == null ||
              e.itemName == widget.initialItemName),
      orElse: () => _kSportsPeriodCatalog.firstWhere(
        (e) => e.venueName == widget.initialVenueName,
        orElse: () => _kSportsPeriodCatalog.first,
      ),
    );
    _selectedVenueName = initialEntry.venueName;
    _selectedItemName = initialEntry.itemName;
    _startDate = _anchorDay;
    _endDate = _anchorDay;
    _customSceneUuidController = TextEditingController();
    _customSiteUuidController = TextEditingController();
  }

  @override
  void dispose() {
    _customSceneUuidController.dispose();
    _customSiteUuidController.dispose();
    super.dispose();
  }

  void _selectVenue(String venueName) {
    final items = _itemsForVenue(venueName);
    setState(() {
      _selectedVenueName = venueName;
      if (items.isNotEmpty &&
          !items.any((e) => e.itemName == _selectedItemName)) {
        _selectedItemName = items.first.itemName;
      }
    });
  }

  void _applyQuickDate(int offsetDays, {int spanDays = 1}) {
    final start = _anchorDay.add(Duration(days: offsetDays));
    final end = start.add(Duration(days: spanDays - 1));
    setState(() {
      _startDate = start;
      _endDate = end;
    });
  }

  Future<void> _pickStartDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _startDate,
      firstDate: _anchorDay.subtract(const Duration(days: 7)),
      lastDate: _anchorDay.add(const Duration(days: 30)),
    );
    if (picked == null || !mounted) return;
    setState(() {
      _startDate = DateTime(picked.year, picked.month, picked.day);
      if (_endDate.isBefore(_startDate)) {
        _endDate = _startDate;
      }
    });
  }

  Future<void> _pickEndDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _endDate.isBefore(_startDate) ? _startDate : _endDate,
      firstDate: _startDate,
      lastDate: _anchorDay.add(const Duration(days: 30)),
    );
    if (picked == null || !mounted) return;
    setState(() {
      _endDate = DateTime(picked.year, picked.month, picked.day);
    });
  }

  Future<void> _runQuery() async {
    if (_loading) return;
    final entry = _selectedEntry;
    final customScene = _customSceneUuidController.text.trim();
    final customSite = _customSiteUuidController.text.trim();
    final sceneUuid =
        (_showAdvancedUuid && customScene.isNotEmpty)
        ? customScene
        : entry.sceneUuid;
    final siteUuid =
        (_showAdvancedUuid && customSite.isNotEmpty)
        ? customSite
        : entry.siteUuid;

    if (_startTime.compareTo(_endTime) >= 0) {
      setState(() {
        _errorMessage = '结束时间必须晚于开始时间';
      });
      return;
    }

    setState(() {
      _loading = true;
      _errorMessage = null;
    });

    try {
      final gateway = await ref.read(thuKitSportsV2GatewayProvider.future);
      if (!mounted) return;
      if (gateway == null) {
        setState(() {
          _loading = false;
          _errorMessage = '当前运行时暂不支持新体育场馆分时段精细查询';
        });
        return;
      }
      final slots = await gateway.readVenuePeriodAvailability(
        sceneUuid: sceneUuid,
        siteUuid: siteUuid,
        siteType: _siteType,
        startDate: formatSportsDate(_startDate),
        endDate: formatSportsDate(_endDate),
        startTime: _startTime,
        endTime: _endTime,
      );
      if (!mounted) return;
      setState(() {
        _loading = false;
        _result = slots;
        _errorMessage = null;
      });
    } on Object catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _errorMessage = sportsFailureMessage(error);
      });
    }
  }

  Future<void> _confirmVenueAddReserve({
    required String date,
    required String startTime,
    required String endTime,
  }) async {
    final entry = _selectedEntry;
    final customScene = _customSceneUuidController.text.trim();
    final customSite = _customSiteUuidController.text.trim();
    final sceneUuid = (_showAdvancedUuid && customScene.isNotEmpty)
        ? customScene
        : entry.sceneUuid;
    final siteUuid = (_showAdvancedUuid && customSite.isNotEmpty)
        ? customSite
        : entry.siteUuid;
    final confirmed = await showThudoDialog<bool>(
      context: context,
      builder: (dialogContext) => ThudoDialog(
        key: const ValueKey('sports-venue-add-reserve-dialog'),
        title: const Text('确认提交新系统场馆预约'),
        body: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${entry.venueName} · ${entry.itemName}',
              style: Theme.of(dialogContext).textTheme.titleSmall,
            ),
            const SizedBox(height: 6),
            Text('日期：$date'),
            Text('时段：$startTime-$endTime'),
          ],
        ),
        actions: [
          _foruiButton(
            dialogContext,
            variant: FButtonVariant.ghost,
            onPress: () => Navigator.of(dialogContext).pop(false),
            child: const Text('取消'),
          ),
          _foruiButton(
            dialogContext,
            key: const ValueKey('sports-venue-add-reserve-confirm'),
            variant: FButtonVariant.primary,
            onPress: () => Navigator.of(dialogContext).pop(true),
            child: const Text('确认预约'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    try {
      final receipt = await ref.read(sportsV2ActionsProvider).venueAddReserve(
        sceneUuid: sceneUuid,
        siteUuid: siteUuid,
        siteType: _siteType,
        resvKind: '1',
        resvMember: const [],
        reserveTime: [
          sdk.VenueReserveTimeRange(
            startTime: '$date $startTime',
            endTime: '$date $endTime',
          ),
        ],
      );
      if (!mounted) return;
      showThudoToast(
        context,
        receipt.hasPeriodConflict
            ? '预约存在时段冲突：${receipt.outcome}'
            : '场馆预约已提交：${receipt.outcome}',
        isError: receipt.hasPeriodConflict,
      );
    } on Object catch (error) {
      if (!mounted) return;
      showThudoToast(context, sportsFailureMessage(error), isError: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = ThudoColors.of(context);
    final result = _result;
    final availableDays =
        result?.where((slot) => slot.available).length ?? 0;
    final venueItems = _itemsForVenue(_selectedVenueName);
    final startDateText = formatSportsDate(_startDate);
    final endDateText = formatSportsDate(_endDate);
    final todayText = formatSportsDate(_anchorDay);
    final tomorrowText = formatSportsDate(
      _anchorDay.add(const Duration(days: 1)),
    );
    final dayAfterText = formatSportsDate(
      _anchorDay.add(const Duration(days: 2)),
    );

    final useCustomLabel =
        _showAdvancedUuid &&
        (_customSceneUuidController.text.trim().isNotEmpty ||
            _customSiteUuidController.text.trim().isNotEmpty);
    final resultHeaderLabel = useCustomLabel
        ? '自定义场地 · 可预约 $availableDays / 共 ${result?.length ?? 0} 天'
        : '$_selectedVenueName · $_selectedItemName · 可预约 $availableDays / 共 ${result?.length ?? 0} 天';

    final dialogWidth = (MediaQuery.sizeOf(context).width - 64).clamp(
      280.0,
      560.0,
    );

    return ThudoDialog(
      title: const Text('分时段精细查询'),
      body: SizedBox(
        width: dialogWidth,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                '选择场馆、项目及日期时段，快速查询新体育场馆系统的开放余量。',
                style: theme.textTheme.bodySmall?.copyWith(color: colors.muted),
              ),
              const SizedBox(height: 12),
              LayoutBuilder(
                builder: (context, constraints) {
                  final venueDropdown = DropdownButtonFormField<String>(
                    key: const ValueKey('sports-period-venue-dropdown'),
                    initialValue: _selectedVenueName,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: '场馆',
                      isDense: true,
                    ),
                    items: [
                      for (final name in _venueNames)
                        DropdownMenuItem(
                          value: name,
                          child: Text(name, overflow: TextOverflow.ellipsis),
                        ),
                    ],
                    onChanged: _loading
                        ? null
                        : (value) {
                            if (value != null) _selectVenue(value);
                          },
                  );
                  final itemDropdown = DropdownButtonFormField<String>(
                    key: const ValueKey('sports-period-item-dropdown'),
                    initialValue: _selectedItemName,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: '运动项目',
                      isDense: true,
                    ),
                    items: [
                      for (final item in venueItems)
                        DropdownMenuItem(
                          value: item.itemName,
                          child: Text(
                            item.itemName,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                    ],
                    onChanged: _loading
                        ? null
                        : (value) {
                            if (value != null) {
                              setState(() => _selectedItemName = value);
                            }
                          },
                  );
                  if (constraints.maxWidth < 360) {
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        venueDropdown,
                        const SizedBox(height: 10),
                        itemDropdown,
                      ],
                    );
                  }
                  return Row(
                    children: [
                      Expanded(child: venueDropdown),
                      const SizedBox(width: 10),
                      Expanded(child: itemDropdown),
                    ],
                  );
                },
              ),
              const SizedBox(height: 12),
              Text(
                '场地类型',
                style: theme.textTheme.labelMedium?.copyWith(
                  color: colors.muted,
                ),
              ),
              const SizedBox(height: 6),
              ThudoEqualRow(
                spacing: 8,
                runSpacing: 6,
                minItemWidth: 88,
                maxColumns: 4,
                children: [
                  for (final option in _kSportsSiteTypeOptions)
                    ThudoFilterPill(
                      key: ValueKey('sports-period-site-type-${option.code}'),
                      label: option.label,
                      selected: _siteType == option.code,
                      expand: true,
                      onPressed: _loading
                          ? null
                          : () => setState(() => _siteType = option.code),
                    ),
                ],
              ),
              const SizedBox(height: 12),
              Text(
                '日期范围',
                style: theme.textTheme.labelMedium?.copyWith(
                  color: colors.muted,
                ),
              ),
              const SizedBox(height: 6),
              ThudoEqualRow(
                spacing: 6,
                runSpacing: 6,
                minItemWidth: 72,
                maxColumns: 4,
                children: [
                  ThudoFilterPill(
                    label: '今天',
                    selected:
                        startDateText == todayText &&
                        endDateText == todayText,
                    expand: true,
                    onPressed: _loading ? null : () => _applyQuickDate(0),
                  ),
                  ThudoFilterPill(
                    label: '明天',
                    selected:
                        startDateText == tomorrowText &&
                        endDateText == tomorrowText,
                    expand: true,
                    onPressed: _loading ? null : () => _applyQuickDate(1),
                  ),
                  ThudoFilterPill(
                    label: '后天',
                    selected:
                        startDateText == dayAfterText &&
                        endDateText == dayAfterText,
                    expand: true,
                    onPressed: _loading ? null : () => _applyQuickDate(2),
                  ),
                  ThudoFilterPill(
                    label: '近 3 天',
                    selected:
                        startDateText == todayText &&
                        endDateText == dayAfterText,
                    expand: true,
                    onPressed: _loading
                        ? null
                        : () => _applyQuickDate(0, spanDays: 3),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: _foruiButton(
                      context,
                      key: const ValueKey('sports-period-start-date-picker'),
                      variant: FButtonVariant.outline,
                      onPress: _loading ? null : _pickStartDate,
                      prefix: const Icon(Icons.calendar_today_outlined, size: 14),
                      child: Text('起 $startDateText'),
                    ),
                  ),
                  const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 6),
                    child: Text('至'),
                  ),
                  Expanded(
                    child: _foruiButton(
                      context,
                      key: const ValueKey('sports-period-end-date-picker'),
                      variant: FButtonVariant.outline,
                      onPress: _loading ? null : _pickEndDate,
                      prefix: const Icon(Icons.event_outlined, size: 14),
                      child: Text('止 $endDateText'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              LayoutBuilder(
                builder: (context, constraints) {
                  final startDropdown = DropdownButtonFormField<String>(
                    key: const ValueKey('sports-period-start-time-dropdown'),
                    initialValue: _startTime,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: '开始时间',
                      isDense: true,
                    ),
                    items: [
                      for (final t in _kHalfHourTimeOptions)
                        DropdownMenuItem(
                          value: t,
                          child: Text(t, overflow: TextOverflow.ellipsis),
                        ),
                    ],
                    onChanged: _loading
                        ? null
                        : (value) {
                            if (value != null) {
                              setState(() => _startTime = value);
                            }
                          },
                  );
                  final endDropdown = DropdownButtonFormField<String>(
                    key: const ValueKey('sports-period-end-time-dropdown'),
                    initialValue: _endTime,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: '结束时间',
                      isDense: true,
                    ),
                    items: [
                      for (final t in _kHalfHourTimeOptions)
                        DropdownMenuItem(
                          value: t,
                          child: Text(t, overflow: TextOverflow.ellipsis),
                        ),
                    ],
                    onChanged: _loading
                        ? null
                        : (value) {
                            if (value != null) {
                              setState(() => _endTime = value);
                            }
                          },
                  );
                  final submitButton = _foruiButton(
                    context,
                    key: const ValueKey('sports-period-submit-button'),
                    variant: FButtonVariant.primary,
                    expand: true,
                    onPress: _loading ? null : () => unawaited(_runQuery()),
                    prefix: _loading
                        ? const ThudoActivityIndicator(size: 14)
                        : const Icon(Icons.search_rounded, size: 16),
                    child: Text(_loading ? '查询中…' : '查询时段'),
                  );
                  if (constraints.maxWidth < 420) {
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            Expanded(child: startDropdown),
                            const SizedBox(width: 10),
                            Expanded(child: endDropdown),
                          ],
                        ),
                        const SizedBox(height: 10),
                        SizedBox(width: double.infinity, child: submitButton),
                      ],
                    );
                  }
                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Expanded(child: startDropdown),
                      const SizedBox(width: 10),
                      Expanded(child: endDropdown),
                      const SizedBox(width: 10),
                      Expanded(child: submitButton),
                    ],
                  );
                },
              ),
              const SizedBox(height: 8),
              SizedBox(
                width: double.infinity,
                child: _foruiButton(
                  context,
                  key: const ValueKey('sports-period-advanced-toggle'),
                  variant: FButtonVariant.ghost,
                  expand: true,
                  onPress: () =>
                      setState(() => _showAdvancedUuid = !_showAdvancedUuid),
                  prefix: ThudoExpandChevron(
                    expanded: _showAdvancedUuid,
                    size: 16,
                  ),
                  child: Text(
                    _showAdvancedUuid ? '收起高级 UUID 设置' : '高级：手动指定场馆/场地 UUID',
                  ),
                ),
              ),
              ThudoCollapsibleSection(
                expanded: _showAdvancedUuid,
                child: Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      final sceneField = ThudoTextField(
                        key: const ValueKey('sports-period-scene-field'),
                        controller: _customSceneUuidController,
                        enabled: !_loading,
                        label: const Text('自定义 sceneUuid（留空使用目录）'),
                      );
                      final siteField = ThudoTextField(
                        key: const ValueKey('sports-period-site-field'),
                        controller: _customSiteUuidController,
                        enabled: !_loading,
                        label: const Text('自定义 siteUuid（留空使用目录）'),
                      );
                      if (constraints.maxWidth < 400) {
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            sceneField,
                            const SizedBox(height: 10),
                            siteField,
                          ],
                        );
                      }
                      return Row(
                        children: [
                          Expanded(child: sceneField),
                          const SizedBox(width: 10),
                          Expanded(child: siteField),
                        ],
                      );
                    },
                  ),
                ),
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
                          resultHeaderLabel,
                          style: theme.textTheme.labelLarge?.copyWith(
                            color: colors.ink,
                          ),
                        ),
                      ),
                      _StatusBadge(
                        label: '实时余量',
                        foreground: colors.primary,
                        background: colors.primarySoft,
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                if (result.isEmpty)
                  Text(
                    '所选日期与时间段暂无开放数据',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colors.muted,
                    ),
                  )
                else
                  for (final slot in result) ...[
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
                            ThudoEqualRow(
                              spacing: 6,
                              runSpacing: 6,
                              minItemWidth: 96,
                              maxColumns: 3,
                              children: [
                                for (final range in slot.openRanges)
                                  InkWell(
                                    borderRadius: BorderRadius.circular(999),
                                    onTap: () => unawaited(
                                      _confirmVenueAddReserve(
                                        date: slot.currentDate,
                                        startTime: range.$1,
                                        endTime: range.$2,
                                      ),
                                    ),
                                    child: thudoEnsureForuiTheme(
                                      context,
                                      FBadge(
                                        variant: FBadgeVariant.outline,
                                        child: Text(
                                          '${range.$1}-${range.$2}',
                                          style: theme.textTheme.labelSmall,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                        ),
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
          expand: true,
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
  bool expand = false,
  required VoidCallback? onPress,
  Widget? prefix,
  required Widget child,
}) {
  final content = expand
      ? Flexible(
          child: DefaultTextStyle.merge(
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            child: child,
          ),
        )
      : child;
  final button = FButton(
    key: key,
    variant: variant,
    size: size,
    mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
    onPress: onPress,
    prefix: prefix,
    child: content,
  );
  if (hasForuiTheme(context)) return button;
  final isDark = Theme.of(context).brightness == Brightness.dark;
  return FTheme(
    data: isDark ? FTheme.neutral.dark.touch : FTheme.neutral.light.touch,
    child: button,
  );
}
