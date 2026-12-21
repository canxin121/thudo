import 'dart:math' as math;

import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:thudo/core/core.dart';

import '../../data/thukit_failure.dart';

export '../campus_life_extra/campus_life_extra_page.dart'
    show LibraryRoomBookingView, showLibraryRoomCancelDialog;
export 'library_booking_records.dart';

enum _SeatSocketState { available, unavailable, unknown }

_SeatSocketState _parseSeatSocketState(Object? value) {
  if (value == null) return _SeatSocketState.unknown;
  final name = value is Enum ? value.name : value.toString();
  return switch (name.toLowerCase()) {
    'available' => _SeatSocketState.available,
    'unavailable' => _SeatSocketState.unavailable,
    _ => _SeatSocketState.unknown,
  };
}

BigInt _toSeatId(Object? value) =>
    value is BigInt ? value : BigInt.from(value as int);

/// The filters and seats share one viewport, so a short window never traps
/// the results below a fixed form. Only human-facing seat names are shown.
class LibrarySeatBrowser extends StatefulWidget {
  const LibrarySeatBrowser({
    super.key,
    required this.summary,
    required this.filters,
    required this.availability,
    required this.loading,
    this.result,
    this.message,
    this.onRetry,
    this.onRefresh,
    this.onBookSeat,
    this.onReportSocket,
    this.onOpenMyReservations,
  });
  final String summary;
  final List<Widget> filters;
  final Object? availability;
  final Object? result;
  final bool loading;
  final String? message;
  final VoidCallback? onRetry;
  final Future<void> Function()? onRefresh;
  final Future<void> Function(BigInt seatId, String seatName)? onBookSeat;
  final Future<void> Function(
    BigInt seatId,
    String seatName,
    bool isAvailable,
  )?
  onReportSocket;
  final VoidCallback? onOpenMyReservations;

  @override
  State<LibrarySeatBrowser> createState() => _LibrarySeatBrowserState();
}

class _LibrarySeatBrowserState extends State<LibrarySeatBrowser> {
  final TextEditingController _queryController = TextEditingController();
  bool? _filtersOpen;
  bool _onlyAvailable = false;
  bool _onlyWithSocket = false;
  bool _smartSort = false;
  String _query = '';

  @override
  void dispose() {
    _queryController.dispose();
    super.dispose();
  }

  void _resetFilters() {
    _queryController.clear();
    setState(() {
      _onlyAvailable = false;
      _onlyWithSocket = false;
      _smartSort = false;
      _query = '';
    });
  }

  Future<void> _openSeatActionDialog({
    required BigInt seatId,
    required String seatName,
    required bool isValid,
    required _SeatSocketState socket,
  }) async {
    final canBook = isValid && widget.onBookSeat != null;
    final canReportSocket = widget.onReportSocket != null;
    if (!canBook && !canReportSocket) {
      return;
    }
    final socketText = switch (socket) {
      _SeatSocketState.available => '当前插座状态：可用',
      _SeatSocketState.unavailable => '当前插座状态：不可用',
      _SeatSocketState.unknown => '当前插座状态：未知',
    };
    await showThudoDialog<void>(
      context: context,
      builder: (dialogContext) {
        var submitting = false;
        String? actionError;
        return StatefulBuilder(
          builder: (context, setDialogState) {
            Future<void> runAction(
              Future<void> Function() action,
              String successText,
            ) async {
              if (submitting) return;
              setDialogState(() {
                submitting = true;
                actionError = null;
              });
              try {
                await action();
                if (!dialogContext.mounted) return;
                Navigator.of(dialogContext).pop();
                if (mounted) {
                  showThudoToast(this.context, successText);
                }
              } on Object catch (error) {
                if (!dialogContext.mounted) return;
                setDialogState(() {
                  submitting = false;
                  actionError = error is StateError
                      ? error.message
                      : thuKitErrorMessage(error);
                });
              }
            }

            return ThudoDialog(
              title: Text('座位 $seatName'),
              body: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (widget.summary.trim().isNotEmpty) ...[
                    ThudoSurface(
                      tone: ThudoSurfaceTone.subtle,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 8,
                      ),
                      child: Row(
                        children: [
                          Icon(
                            Icons.local_library_outlined,
                            size: 16,
                            color: Theme.of(context).colorScheme.primary,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              widget.summary.trim(),
                              style: Theme.of(context).textTheme.bodySmall
                                  ?.copyWith(fontWeight: FontWeight.w600),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 10),
                  ],
                  Text('座位状态：${isValid ? '可用' : '不可用'}'),
                  const SizedBox(height: 6),
                  Text(socketText),
                  if (canReportSocket) ...[
                    const SizedBox(height: 14),
                    Text(
                      '反馈插座状态',
                      style: Theme.of(context).textTheme.labelLarge,
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        ThudoButton(
                          key: const ValueKey('library-socket-available'),
                          variant: FButtonVariant.outline,
                          size: FButtonSizeVariant.sm,
                          mainAxisSize: MainAxisSize.min,
                          onPress: submitting
                              ? null
                              : () => runAction(
                                  () => widget.onReportSocket!(
                                    seatId,
                                    seatName,
                                    true,
                                  ),
                                  '已反馈座位 $seatName 插座可用',
                                ),
                          prefix: const Icon(Icons.power_outlined, size: 16),
                          child: const Text('插座可用'),
                        ),
                        ThudoButton(
                          key: const ValueKey('library-socket-unavailable'),
                          variant: FButtonVariant.outline,
                          size: FButtonSizeVariant.sm,
                          mainAxisSize: MainAxisSize.min,
                          onPress: submitting
                              ? null
                              : () => runAction(
                                  () => widget.onReportSocket!(
                                    seatId,
                                    seatName,
                                    false,
                                  ),
                                  '已反馈座位 $seatName 插座不可用',
                                ),
                          prefix: const Icon(Icons.power_off_outlined, size: 16),
                          child: const Text('插座不可用'),
                        ),
                      ],
                    ),
                  ],
                  const SizedBox(height: 8),
                  ThudoFixedProgressSlot(active: submitting, height: 2),
                  if (actionError != null) ...[
                    const SizedBox(height: 10),
                    Text(
                      actionError!,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                  ],
                ],
              ),
              actions: [
                ThudoButton(
                  variant: FButtonVariant.ghost,
                  size: FButtonSizeVariant.sm,
                  onPress: submitting
                      ? null
                      : () => Navigator.of(dialogContext).pop(),
                  child: const Text('关闭'),
                ),
                if (canBook)
                  ThudoButton(
                    key: const ValueKey('library-seat-book-confirm'),
                    variant: FButtonVariant.primary,
                    size: FButtonSizeVariant.sm,
                    onPress: submitting
                        ? null
                        : () => runAction(
                            () => widget.onBookSeat!(seatId, seatName),
                            '已预约座位 $seatName',
                          ),
                    child: const Text('确认预约'),
                  ),
              ],
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    // Rust has already joined the socket annotations to the actual seats.
    // The legacy shape remains usable by smaller display-only gateways.
    final all =
        <({BigInt id, String name, bool isValid, _SeatSocketState socket})>[
          if (widget.result case final dynamic result?)
            for (final dynamic seat in result.seats as Iterable)
              (
                id: _toSeatId(seat.id),
                name: seat.name as String,
                isValid: seat.isValid as bool,
                socket: _parseSeatSocketState(seat.socketStatus),
              )
          else if (widget.availability case final dynamic availability?)
            for (final dynamic seat in availability.seats as Iterable)
              (
                id: _toSeatId(seat.id),
                name: seat.name as String,
                isValid: seat.isValid as bool,
                socket: _SeatSocketState.unknown,
              ),
        ];
    final hasResult = widget.result != null || widget.availability != null;
    final hasSocketReports = all.any(
      (seat) => seat.socket != _SeatSocketState.unknown,
    );
    final filtersOpen = _filtersOpen ?? (!hasResult && !widget.loading);
    final filteredSeats = all
        .where(
          (seat) =>
              (!_onlyAvailable || seat.isValid) &&
              (!_onlyWithSocket ||
                  seat.socket == _SeatSocketState.available) &&
              seat.name.toLowerCase().contains(_query.toLowerCase()),
        )
        .toList();
    final seats = _smartSort
        ? [
            for (final seat in filteredSeats)
              if (seat.isValid && seat.socket == _SeatSocketState.available)
                seat,
            for (final seat in filteredSeats)
              if (seat.isValid && seat.socket != _SeatSocketState.available)
                seat,
            for (final seat in filteredSeats)
              if (!seat.isValid) seat,
          ]
        : filteredSeats;
    final hasActiveQuickFilter =
        _onlyAvailable || _onlyWithSocket || _smartSort || _query.isNotEmpty;
    final refreshAction =
        widget.onRefresh ??
        (widget.onRetry != null
            ? () async {
                widget.onRetry?.call();
              }
            : null);
    final scrollView = CustomScrollView(
      key: const PageStorageKey('library-seat-scroll'),
      physics: const AlwaysScrollableScrollPhysics(),
      slivers: [
        SliverToBoxAdapter(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: scheme.surfaceContainerLow,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: filtersOpen
                              ? scheme.primary.withValues(alpha: 0.45)
                              : scheme.outlineVariant.withValues(alpha: 0.55),
                        ),
                      ),
                      child: ThudoTappable(
                        key: const ValueKey('library-filter-toggle'),
                        onTap: () =>
                            setState(() => _filtersOpen = !filtersOpen),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            vertical: 7,
                            horizontal: 10,
                          ),
                          child: Row(
                            children: [
                              Icon(Icons.tune, color: scheme.primary, size: 17),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  widget.summary.isEmpty
                                      ? '选择场馆与时间'
                                      : widget.summary,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: Theme.of(context).textTheme.bodyMedium
                                      ?.copyWith(fontWeight: FontWeight.w600),
                                ),
                              ),
                              const SizedBox(width: 4),
                              ThudoExpandChevron(
                                expanded: filtersOpen,
                                size: 18,
                                color: scheme.onSurfaceVariant,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                  if (widget.onOpenMyReservations != null) ...[
                    const SizedBox(width: 4),
                    ThudoButton(
                      key: const ValueKey('library-my-reservations'),
                      variant: FButtonVariant.ghost,
                      size: FButtonSizeVariant.sm,
                      onPress: widget.loading
                          ? null
                          : widget.onOpenMyReservations,
                      prefix: const Icon(
                        Icons.bookmark_border_rounded,
                        size: 15,
                      ),
                      child: const Text('我的预约'),
                    ),
                  ],
                  if (refreshAction != null)
                    ThudoIconButton(
                      key: const ValueKey('library-seat-refresh'),
                      tooltip: '刷新座位',
                      onPressed: widget.loading
                          ? null
                          : () => refreshAction(),
                      icon: const Icon(Icons.refresh, size: 19),
                    ),
                ],
              ),
              ThudoCollapsibleSection(
                expanded: filtersOpen,
                child: Padding(
                  padding: const EdgeInsets.only(top: 6, bottom: 8),
                  child: ThudoEqualRow(
                    spacing: 8,
                    runSpacing: 8,
                    minItemWidth: 180,
                    maxColumns: 3,
                    children: widget.filters,
                  ),
                ),
              ),
              ThudoFixedProgressSlot(active: widget.loading, height: 2),
              if (widget.message != null)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Row(
                    children: [
                      Expanded(child: Text(widget.message!)),
                      if (widget.onRetry != null)
                        ThudoButton(
                          variant: FButtonVariant.ghost,
                          size: FButtonSizeVariant.sm,
                          onPress: widget.loading ? null : widget.onRetry,
                          child: const Text('重试'),
                        ),
                    ],
                  ),
                ),
              if (widget.loading && !hasResult) ...[
                const SizedBox(height: 8),
                const ThudoGaugeWorkspaceSkeleton(listCount: 3),
              ],
              if (hasResult) ...[
                const SizedBox(height: 6),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _LibraryOccupancyGaugeCard(
                      totalCount: all.length,
                      availableCount: all.where((seat) => seat.isValid).length,
                      socketAvailableCount: all
                          .where(
                            (seat) =>
                                seat.socket == _SeatSocketState.available,
                          )
                          .length,
                      hasSocketReports: hasSocketReports,
                      hasSocketError: ((widget.result as dynamic)?.socketError as String?) != null,
                    ),
                    const SizedBox(height: 8),
                    LayoutBuilder(
                      builder: (context, constraints) {
                        final searchField = ThudoTextField(
                          controller: _queryController,
                          hint: '搜索座位号',
                          prefixIcon: const Icon(Icons.search, size: 18),
                          onChanged: (value) =>
                              setState(() => _query = value.trim()),
                        );
                        final quickFilterBar = _LibraryQuickFilterBar(
                          onlyAvailable: _onlyAvailable,
                          onlyWithSocket: _onlyWithSocket,
                          smartSort: _smartSort,
                          matchedCount: seats.length,
                          totalCount: all.length,
                          socketAvailableCount: all
                              .where(
                                (seat) =>
                                    seat.socket == _SeatSocketState.available,
                              )
                              .length,
                          hasSocketReports: hasSocketReports,
                          hasActiveFilter: hasActiveQuickFilter,
                          onToggleAvailable: () =>
                              setState(() => _onlyAvailable = !_onlyAvailable),
                          onToggleSocket: () => setState(
                            () => _onlyWithSocket = !_onlyWithSocket,
                          ),
                          onToggleSmartSort: () =>
                              setState(() => _smartSort = !_smartSort),
                          onReset: _resetFilters,
                        );
                        if (constraints.maxWidth >= 720) {
                          return Row(
                            crossAxisAlignment: CrossAxisAlignment.center,
                            children: [
                              ConstrainedBox(
                                constraints: const BoxConstraints(
                                  maxWidth: 260,
                                ),
                                child: searchField,
                              ),
                              const SizedBox(width: 12),
                              Expanded(child: quickFilterBar),
                            ],
                          );
                        }
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            searchField,
                            const SizedBox(height: 8),
                            quickFilterBar,
                          ],
                        );
                      },
                    ),
                    const SizedBox(height: 8),
                    if (seats.isEmpty)
                      Padding(
                        padding: const EdgeInsets.all(24),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              all.isEmpty ? '该时段没有座位' : '没有符合筛选条件的座位',
                              textAlign: TextAlign.center,
                            ),
                            if (all.isNotEmpty &&
                                (_onlyAvailable ||
                                    _onlyWithSocket ||
                                    _query.isNotEmpty)) ...[
                              const SizedBox(height: 12),
                              Center(
                                child: ConstrainedBox(
                                  constraints: const BoxConstraints(
                                    minWidth: 112,
                                  ),
                                  child: ThudoButton(
                                    key: const ValueKey(
                                      'library-seat-reset-filters',
                                    ),
                                    variant: FButtonVariant.secondary,
                                    size: FButtonSizeVariant.sm,
                                    mainAxisSize: MainAxisSize.min,
                                    onPress: _resetFilters,
                                    prefix: const Icon(
                                      Icons.filter_alt_off_outlined,
                                      size: 16,
                                    ),
                                    child: const Text('重置筛选'),
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                  ],
                ),
              ],
            ],
          ),
        ),
        SliverGrid.builder(
          gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
            maxCrossAxisExtent: 164,
            mainAxisExtent: hasSocketReports ? 96 : 78,
            crossAxisSpacing: 8,
            mainAxisSpacing: 8,
          ),
          itemCount: seats.length,
          itemBuilder: (context, index) {
            final seat = seats[index];
            final tokens = ThudoThemeExtension.of(context);
            final isDark = Theme.of(context).brightness == Brightness.dark;
            final color = seat.isValid
                ? tokens.success
                : scheme.onSurfaceVariant;
            final socketLabel = switch (seat.socket) {
              _SeatSocketState.available => '插座可用',
              _SeatSocketState.unavailable => '插座不可用',
              _SeatSocketState.unknown => null,
            };
            final canInteract =
                (seat.isValid && widget.onBookSeat != null) ||
                widget.onReportSocket != null;
            final tileContent = Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Desk top bevel indicator bar
                Container(
                  height: 5,
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: seat.isValid
                          ? [color, color.withValues(alpha: 0.55)]
                          : [
                              scheme.outlineVariant,
                              scheme.outlineVariant.withValues(alpha: 0.5),
                            ],
                    ),
                  ),
                ),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(9, 7, 9, 8),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              width: 7,
                              height: 7,
                              decoration: BoxDecoration(
                                color: seat.isValid
                                    ? color
                                    : scheme.outline.withValues(alpha: 0.5),
                                shape: BoxShape.circle,
                              ),
                            ),
                            const SizedBox(width: 5),
                            Flexible(
                              child: Text(
                                seat.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: Theme.of(context).textTheme.titleSmall
                                    ?.copyWith(
                                      color: seat.isValid
                                          ? scheme.onSurface
                                          : scheme.onSurfaceVariant,
                                      fontWeight: FontWeight.w700,
                                    ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 7,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: seat.isValid
                                ? color.withValues(alpha: 0.13)
                                : scheme.surfaceContainerHighest.withValues(
                                    alpha: 0.65,
                                  ),
                            borderRadius: BorderRadius.circular(99),
                          ),
                          child: Text(
                            seat.isValid ? '座位可用' : '座位不可用',
                            style: Theme.of(context).textTheme.labelSmall
                                ?.copyWith(
                                  color: color,
                                  fontWeight: FontWeight.w600,
                                ),
                          ),
                        ),
                        if (socketLabel != null) ...[
                          const SizedBox(height: 5),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(
                                seat.socket == _SeatSocketState.available
                                    ? Icons.power_outlined
                                    : Icons.power_off_outlined,
                                size: 13,
                                color:
                                    seat.socket == _SeatSocketState.available
                                    ? tokens.warning
                                    : scheme.onSurfaceVariant,
                              ),
                              const SizedBox(width: 3),
                              Flexible(
                                child: Text(
                                  socketLabel,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: Theme.of(context).textTheme.labelSmall
                                      ?.copyWith(
                                        color:
                                            seat.socket ==
                                                _SeatSocketState.available
                                            ? tokens.warning
                                            : scheme.onSurfaceVariant,
                                      ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ],
            );
            return Semantics(
              label:
                  '${seat.name}，座位${seat.isValid ? '可用' : '不可用'}'
                  '${socketLabel == null ? '' : '，$socketLabel'}',
              button: canInteract,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: seat.isValid
                      ? (isDark
                            ? scheme.surfaceContainerHigh
                            : scheme.surfaceContainerLowest)
                      : scheme.surfaceContainer,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: seat.isValid
                        ? color.withValues(alpha: 0.35)
                        : scheme.outlineVariant.withValues(alpha: 0.65),
                  ),
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(11),
                  child: canInteract
                      ? ThudoTappable(
                          onTap: () => _openSeatActionDialog(
                            seatId: seat.id,
                            seatName: seat.name,
                            isValid: seat.isValid,
                            socket: seat.socket,
                          ),
                          child: tileContent,
                        )
                      : tileContent,
                ),
              ),
            );
          },
        ),
        const SliverToBoxAdapter(child: SizedBox(height: 16)),
      ],
    );
    if (refreshAction == null) {
      return scrollView;
    }
    return RefreshIndicator(
      onRefresh: refreshAction,
      child: scrollView,
    );
  }
}

class _LibraryQuickFilterBar extends StatelessWidget {
  const _LibraryQuickFilterBar({
    required this.onlyAvailable,
    required this.onlyWithSocket,
    required this.smartSort,
    required this.matchedCount,
    required this.totalCount,
    required this.socketAvailableCount,
    required this.hasSocketReports,
    required this.hasActiveFilter,
    required this.onToggleAvailable,
    required this.onToggleSocket,
    required this.onToggleSmartSort,
    required this.onReset,
  });

  final bool onlyAvailable;
  final bool onlyWithSocket;
  final bool smartSort;
  final int matchedCount;
  final int totalCount;
  final int socketAvailableCount;
  final bool hasSocketReports;
  final bool hasActiveFilter;
  final VoidCallback onToggleAvailable;
  final VoidCallback onToggleSocket;
  final VoidCallback onToggleSmartSort;
  final VoidCallback onReset;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Row(
      children: [
        Expanded(
          child: Wrap(
            spacing: 6,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              ThudoFilterPill(
                key: const ValueKey('library-filter-only-available'),
                icon: Icons.event_seat_outlined,
                label: '仅看可用',
                selected: onlyAvailable,
                expand: false,
                onPressed: onToggleAvailable,
              ),
              ThudoFilterPill(
                key: const ValueKey('library-filter-with-socket'),
                icon: Icons.power_outlined,
                label: hasSocketReports
                    ? '有插座 ($socketAvailableCount)'
                    : '有插座',
                selected: onlyWithSocket,
                expand: false,
                onPressed: onToggleSocket,
              ),
              ThudoFilterPill(
                key: const ValueKey('library-sort-smart-toggle'),
                icon: Icons.auto_awesome_outlined,
                label: '空闲+插座优先',
                selected: smartSort,
                expand: false,
                onPressed: onToggleSmartSort,
              ),
              if (hasActiveFilter)
                ThudoButton(
                  variant: FButtonVariant.ghost,
                  size: FButtonSizeVariant.sm,
                  mainAxisSize: MainAxisSize.min,
                  onPress: onReset,
                  child: const Text('重置'),
                ),
            ],
          ),
        ),
        const SizedBox(width: 8),
        Text(
          '匹配 $matchedCount / $totalCount 座',
          style: theme.textTheme.labelSmall?.copyWith(
            color: scheme.onSurfaceVariant,
            fontWeight: FontWeight.w600,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ],
    );
  }
}

class _LibraryOccupancyGaugeCard extends StatelessWidget {
  const _LibraryOccupancyGaugeCard({
    required this.totalCount,
    required this.availableCount,
    required this.socketAvailableCount,
    required this.hasSocketReports,
    required this.hasSocketError,
  });

  final int totalCount;
  final int availableCount;
  final int socketAvailableCount;
  final bool hasSocketReports;
  final bool hasSocketError;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final tokens = ThudoThemeExtension.of(context);
    final occupiedCount = (totalCount - availableCount).clamp(0, totalCount);
    final occupancyRate = totalCount == 0
        ? 0.0
        : (occupiedCount / totalCount).clamp(0.0, 1.0);

    final (statusText, statusColor) = occupancyRate >= 0.80
        ? ('繁忙', tokens.danger)
        : occupancyRate >= 0.55
        ? ('适中', tokens.warning)
        : ('畅通', tokens.success);

    return ThudoSurface(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      child: TweenAnimationBuilder<double>(
        tween: Tween<double>(begin: 0.0, end: occupancyRate),
        duration: ThudoMotion.isTestBinding
            ? Duration.zero
            : ThudoMotion.durationOf(context, ThudoMotion.slow),
        curve: ThudoMotion.standard,
        builder: (context, animatedRate, _) {
          final animatedPercent = (animatedRate * 100).round();
          return Row(
            children: [
              SizedBox(
                width: 58,
                height: 38,
                child: CustomPaint(
                  painter: _LibrarySemiGaugePainter(
                    progress: animatedRate,
                    color: statusColor,
                    trackColor: scheme.outlineVariant.withValues(alpha: 0.45),
                  ),
                  child: Align(
                    alignment: const Alignment(0, 0.85),
                    child: Text(
                      '$animatedPercent%',
                      style: theme.textTheme.labelSmall?.copyWith(
                        fontWeight: FontWeight.w800,
                        color: statusColor,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            '$availableCount / $totalCount 座可用',
                            style: theme.textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w700,
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                            ),
                          ),
                        ),
                        if (hasSocketReports) ...[
                          Icon(
                            Icons.power_outlined,
                            size: 13,
                            color: tokens.warning,
                          ),
                          const SizedBox(width: 2),
                          Text(
                            '$socketAvailableCount',
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: tokens.warning,
                              fontWeight: FontWeight.w700,
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                        ],
                        if (hasSocketError) ...[
                          Tooltip(
                            message: '插座信息暂未加载，可刷新重试',
                            child: Icon(
                              Icons.power_off_outlined,
                              size: 16,
                              color: scheme.onSurfaceVariant,
                              semanticLabel: '插座信息暂未加载，可刷新重试',
                            ),
                          ),
                          const SizedBox(width: 6),
                        ],
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 7,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: statusColor.withValues(alpha: 0.13),
                            borderRadius: BorderRadius.circular(99),
                            border: Border.all(
                              color: statusColor.withValues(alpha: 0.28),
                            ),
                          ),
                          child: Text(
                            '拥挤度 · $statusText',
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: statusColor,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(99),
                      child: SizedBox(
                        height: 6,
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            ColoredBox(color: scheme.surfaceContainerHighest),
                            FractionallySizedBox(
                              alignment: Alignment.centerLeft,
                              widthFactor: animatedRate.clamp(0.0, 1.0),
                              child: DecoratedBox(
                                decoration: BoxDecoration(
                                  gradient: LinearGradient(
                                    colors: [
                                      tokens.success,
                                      occupancyRate >= 0.55
                                          ? tokens.warning
                                          : tokens.success.withValues(
                                              alpha: 0.72,
                                            ),
                                      if (occupancyRate >= 0.80) tokens.danger,
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _LibrarySemiGaugePainter extends CustomPainter {
  const _LibrarySemiGaugePainter({
    required this.progress,
    required this.color,
    required this.trackColor,
  });

  final double progress;
  final Color color;
  final Color trackColor;

  @override
  void paint(Canvas canvas, Size size) {
    final radius = math.min(size.width / 2 - 5, size.height - 6);
    final center = Offset(size.width / 2, size.height - 4);
    final rect = Rect.fromCircle(center: center, radius: radius);

    canvas.drawArc(
      rect,
      math.pi,
      math.pi,
      false,
      Paint()
        ..color = trackColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = 6
        ..strokeCap = StrokeCap.round,
    );

    if (progress > 0) {
      canvas.drawArc(
        rect,
        math.pi,
        math.pi * progress.clamp(0.0, 1.0),
        false,
        Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeWidth = 6
          ..strokeCap = StrokeCap.round,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _LibrarySemiGaugePainter oldDelegate) =>
      oldDelegate.progress != progress ||
      oldDelegate.color != color ||
      oldDelegate.trackColor != trackColor;
}
