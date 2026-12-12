import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:thukit/sports.dart' as sdk;

import '../../core/widgets/thudo_surface.dart';
import '../../state/thukit_sports_controller.dart';
import '../overview/overview_theme.dart';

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
  late DateTime _selectedDate;
  late String _gymId;
  late String _itemId;
  bool _showCustomIds = false;
  bool _recordsExpanded = true;
  late final TextEditingController _gymIdController;
  late final TextEditingController _itemIdController;

  @override
  void initState() {
    super.initState();
    final now = widget.initialDate ?? DateTime.now();
    _selectedDate = DateTime(now.year, now.month, now.day);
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
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('请填写完整的场馆编号和项目编号')),
      );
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

  Future<void> _openBookingDialog(sdk.SportsResource slot) async {
    final handle = slot.bookable;
    if (handle == null) return;
    final booked = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _SportsBookingDialog(
        slot: slot,
        slotReference: handle,
        query: _currentQuery,
      ),
    );
    if (booked == true && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('已提交预约：${slot.fieldName} ${slot.timeSession}')),
      );
    }
  }

  Future<void> _confirmCancel(sdk.SportsReservationRecord record) async {
    final handle = record.withdrawable;
    if (handle == null) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('确认退订'),
        content: Text(
          '确定要退订「${record.name} · ${record.field}」（${record.time}）吗？退订请求提交后不可撤销。',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('暂不退订'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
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
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('已提交退订：${record.name} ${record.field}')),
      );
    } on Object catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(sportsFailureMessage(error))),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = ThudoColors.of(context);
    final query = _currentQuery;
    final resourcesAsync = ref.watch(sportsResourcesProvider(query));
    final recordsAsync = ref.watch(sportsRecordsProvider);
    final theme = Theme.of(context);

    return Scaffold(
      backgroundColor: colors.background,
      appBar: AppBar(
        title: const Text('体育场馆预约'),
        actions: [
          IconButton(
            tooltip: '刷新',
            onPressed: _refreshAll,
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 920),
            child: RefreshIndicator(
              onRefresh: _refreshAll,
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(20, 14, 20, 32),
                children: [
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
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Icon(
                        Icons.sports_tennis_outlined,
                        size: 18,
                        color: colors.primary,
                      ),
                      const SizedBox(width: 7),
                      Text(
                        '场馆余量',
                        style: theme.textTheme.titleMedium?.copyWith(
                          color: colors.ink,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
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
                          const SizedBox(height: 10),
                          for (final slot in resources.data) ...[
                            _SlotCard(
                              slot: slot,
                              onBook: slot.bookable == null
                                  ? null
                                  : () => _openBookingDialog(slot),
                            ),
                            const SizedBox(height: 10),
                          ],
                        ],
                      );
                    },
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
              TextButton.icon(
                onPressed: onToggleCustomIds,
                icon: Icon(
                  showCustomIds
                      ? Icons.keyboard_arrow_up_rounded
                      : Icons.tune_rounded,
                  size: 18,
                ),
                label: Text(showCustomIds ? '收起编号' : '自定义编号'),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final preset in defaultSportsVenuePresets)
                ChoiceChip(
                  label: Text(preset.label),
                  selected:
                      query.gymId == preset.gymId &&
                      query.itemId == preset.itemId,
                  onSelected: (_) => onSelectPreset(preset),
                ),
            ],
          ),
          if (showCustomIds) ...[
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: gymIdController,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: '场馆编号 (gymId)',
                      isDense: true,
                      border: OutlineInputBorder(),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: TextField(
                    controller: itemIdController,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: '项目编号 (itemId)',
                      isDense: true,
                      border: OutlineInputBorder(),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                FilledButton(
                  onPressed: onApplyCustomIds,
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
                ChoiceChip(
                  label: Text(day.label),
                  selected: formatSportsDate(day.date) == query.date,
                  onSelected: (_) => onSelectDate(day.date),
                ),
              OutlinedButton.icon(
                onPressed: onPickDate,
                icon: const Icon(Icons.calendar_today_rounded, size: 16),
                label: const Text('选择日期'),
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
    final colors = ThudoColors.of(context);
    return ThudoSurface(
      tone: ThudoSurfaceTone.subtle,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '可预约 $bookableCount / 共 ${resources.data.length} 个时段',
                  style: theme.textTheme.titleSmall?.copyWith(
                    color: colors.ink,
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
          FilledButton(
            onPressed: onBook,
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
            const SizedBox(
              width: 15,
              height: 15,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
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
            OutlinedButton(onPressed: onRetry, child: const Text('重试')),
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
                TextButton.icon(
                  onPressed: onToggleExpanded,
                  style: TextButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                  ),
                  icon: Icon(
                    expanded
                        ? Icons.keyboard_arrow_up_rounded
                        : Icons.keyboard_arrow_down_rounded,
                    size: 18,
                  ),
                  label: Text(expanded ? '收起' : '展开'),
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
            OutlinedButton.icon(
              onPressed: onCancel,
              style: OutlinedButton.styleFrom(
                visualDensity: VisualDensity.compact,
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 8,
                ),
              ),
              icon: const Icon(Icons.cancel_outlined, size: 16),
              label: const Text('退订'),
            ),
          ],
        ],
      ),
    );
  }
}

class _SportsBookingDialog extends ConsumerStatefulWidget {
  const _SportsBookingDialog({
    required this.slot,
    required this.slotReference,
    required this.query,
  });

  final sdk.SportsResource slot;
  final sdk.SportsSlotReference slotReference;
  final SportsResourcesQuery query;

  @override
  ConsumerState<_SportsBookingDialog> createState() =>
      _SportsBookingDialogState();
}

class _SportsBookingDialogState extends ConsumerState<_SportsBookingDialog> {
  final TextEditingController _captchaController = TextEditingController();
  sdk.SportsCaptcha? _captcha;
  bool _loadingCaptcha = true;
  bool _submitting = false;
  bool _handleSpent = false;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _loadCaptcha();
  }

  @override
  void dispose() {
    _captchaController.dispose();
    super.dispose();
  }

  Future<void> _loadCaptcha() async {
    setState(() {
      _loadingCaptcha = true;
      _errorMessage = null;
    });
    try {
      final image = await ref
          .read(sportsRecordsProvider.notifier)
          .fetchCaptcha();
      if (!mounted) return;
      setState(() {
        _captcha = image;
        _loadingCaptcha = false;
      });
    } on Object catch (error) {
      if (!mounted) return;
      setState(() {
        _loadingCaptcha = false;
        _errorMessage = sportsFailureMessage(error);
      });
    }
  }

  Future<void> _submit() async {
    final code = _captchaController.text.trim();
    if (code.isEmpty) {
      setState(() => _errorMessage = '请输入图片中的验证码');
      return;
    }
    if (_submitting || _handleSpent) return;
    setState(() {
      _submitting = true;
      _handleSpent = true;
      _errorMessage = null;
    });
    try {
      await ref
          .read(sportsRecordsProvider.notifier)
          .makeOrder(
            slot: widget.slotReference,
            captcha: code,
            refreshQuery: widget.query,
          );
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } on Object catch (error) {
      if (!mounted) return;
      setState(() {
        _submitting = false;
        _errorMessage = sportsFailureMessage(error);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = ThudoColors.of(context);
    return AlertDialog(
      title: const Text('预约场地'),
      content: SizedBox(
        width: 340,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                '${widget.slot.fieldName} · ${widget.slot.timeSession}',
                style: theme.textTheme.titleSmall,
              ),
              if (widget.slot.cost != null && widget.slot.cost!.isNotEmpty) ...[
                const SizedBox(height: 4),
                Text(
                  '场地费用：${widget.slot.cost!}',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colors.muted,
                  ),
                ),
              ],
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: Container(
                      height: 56,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: colors.surfaceSubtle,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: colors.border),
                      ),
                      child: _loadingCaptcha
                          ? const SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : _captcha == null
                          ? Text(
                              '验证码未加载',
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: colors.muted,
                              ),
                            )
                          : Image.memory(
                              _captcha!.bytes,
                              height: 48,
                              fit: BoxFit.contain,
                              errorBuilder: (_, _, _) => Text(
                                '验证码图片已加载',
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: colors.muted,
                                ),
                              ),
                            ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  TextButton(
                    onPressed: (_loadingCaptcha || _submitting || _handleSpent)
                        ? null
                        : _loadCaptcha,
                    child: const Text('换一张'),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _captchaController,
                enabled: !_submitting && !_handleSpent,
                decoration: const InputDecoration(
                  labelText: '验证码',
                  hintText: '请输入图片中的验证码',
                  border: OutlineInputBorder(),
                ),
                onSubmitted: (_) => _submit(),
              ),
              if (_errorMessage != null) ...[
                const SizedBox(height: 10),
                Text(
                  _errorMessage!,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colors.danger,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _submitting ? null : () => Navigator.of(context).pop(false),
          child: Text(_handleSpent ? '关闭' : '取消'),
        ),
        FilledButton(
          onPressed: (_loadingCaptcha || _submitting || _handleSpent)
              ? null
              : _submit,
          child: Text(_submitting ? '提交中…' : '确认预约'),
        ),
      ],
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
            const SizedBox(
              width: 28,
              height: 28,
              child: CircularProgressIndicator(strokeWidth: 2.5),
            )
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
            FilledButton(onPressed: onAction, child: Text(actionLabel!)),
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
