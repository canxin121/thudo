import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:thudo/core/core.dart';
import '../../data/campus_runtime.dart';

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
  final LibrarySeatAvailability? availability;
  final LibrarySeatBrowseResult? result;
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
  bool? _filtersOpen;
  bool _onlyAvailable = false;
  bool _onlyWithSocket = false;
  String _query = '';

  Future<void> _openSeatActionDialog({
    required BigInt seatId,
    required String seatName,
    required bool isValid,
    required LibrarySocketState socket,
  }) async {
    final canBook = isValid && widget.onBookSeat != null;
    final canReportSocket = widget.onReportSocket != null;
    if (!canBook && !canReportSocket) {
      return;
    }
    final socketText = switch (socket) {
      LibrarySocketState.available => '当前插座状态：可用',
      LibrarySocketState.unavailable => '当前插座状态：不可用',
      LibrarySocketState.unknown => '当前插座状态：未知',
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
                  actionError = error is StateError ? error.message : error.toString();
                });
              }
            }

            return ThudoDialog(
              title: Text('座位 $seatName'),
              body: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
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
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        ThudoButton(
                          key: const ValueKey('library-socket-available'),
                          variant: FButtonVariant.outline,
                          size: FButtonSizeVariant.sm,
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
                  if (submitting) ...[
                    const SizedBox(height: 12),
                    const LinearProgressIndicator(minHeight: 2),
                  ],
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
    final all = [
      if (widget.result case final result?)
        for (final seat in result.seats)
          (
            id: seat.id,
            name: seat.name,
            isValid: seat.isValid,
            socket: seat.socketStatus,
          )
      else
        for (final seat in widget.availability?.seats ?? const [])
          (
            id: seat.id,
            name: seat.name,
            isValid: seat.isValid,
            socket: LibrarySocketState.unknown,
          ),
    ];
    final hasResult = widget.result != null || widget.availability != null;
    final hasSocketReports = all.any(
      (seat) => seat.socket != LibrarySocketState.unknown,
    );
    final filtersOpen = _filtersOpen ?? (!hasResult && !widget.loading);
    final seats = all
        .where(
          (seat) =>
              (!_onlyAvailable || seat.isValid) &&
              (!_onlyWithSocket ||
                  !hasSocketReports ||
                  seat.socket == LibrarySocketState.available) &&
              seat.name.toLowerCase().contains(_query.toLowerCase()),
        )
        .toList();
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
                    child: ThudoTappable(
                      key: const ValueKey('library-filter-toggle'),
                      onTap: () => setState(() => _filtersOpen = !filtersOpen),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          vertical: 10,
                          horizontal: 4,
                        ),
                        child: Row(
                          children: [
                            Icon(Icons.tune, color: scheme.primary, size: 20),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                widget.summary.isEmpty
                                    ? '选择场馆与时间'
                                    : widget.summary,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            Icon(
                              filtersOpen
                                  ? Icons.expand_less
                                  : Icons.expand_more,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  if (widget.onOpenMyReservations != null)
                    ThudoButton(
                      key: const ValueKey('library-my-reservations'),
                      variant: FButtonVariant.ghost,
                      size: FButtonSizeVariant.sm,
                      onPress: widget.loading
                          ? null
                          : widget.onOpenMyReservations,
                      prefix: const Icon(
                        Icons.bookmark_border_rounded,
                        size: 16,
                      ),
                      child: const Text('我的预约'),
                    ),
                  if (refreshAction != null)
                    ThudoIconButton(
                      key: const ValueKey('library-seat-refresh'),
                      tooltip: '刷新座位',
                      onPressed: widget.loading
                          ? null
                          : () => refreshAction(),
                      icon: const Icon(Icons.refresh, size: 20),
                    ),
                ],
              ),
              if (filtersOpen)
                Padding(
                  padding: const EdgeInsets.only(top: 6, bottom: 12),
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      final columns = constraints.maxWidth >= 800 ? 3 : 2;
                      return Wrap(
                        spacing: 10,
                        runSpacing: 12,
                        children: [
                          for (final filter in widget.filters)
                            SizedBox(
                              width:
                                  (constraints.maxWidth - 10 * (columns - 1)) /
                                  columns,
                              child: filter,
                            ),
                        ],
                      );
                    },
                  ),
                ),
              if (widget.loading) const LinearProgressIndicator(minHeight: 2),
              if (widget.message != null)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 12),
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
              if (hasResult) ...[
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Wrap(
                    spacing: 12,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        '${all.where((seat) => seat.isValid).length} / ${all.length} 座可用',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      ThudoFilterPill(
                        label: '只看可用',
                        selected: _onlyAvailable,
                        onPressed: () =>
                            setState(() => _onlyAvailable = !_onlyAvailable),
                      ),
                      if (hasSocketReports)
                        ThudoFilterPill(
                          icon: Icons.power_outlined,
                          label: '插座可用',
                          selected: _onlyWithSocket,
                          onPressed: () => setState(
                            () => _onlyWithSocket = !_onlyWithSocket,
                          ),
                        ),
                      if (widget.result?.socketError != null)
                        Tooltip(
                          message: '插座信息暂未加载，可刷新重试',
                          child: Icon(
                            Icons.power_off_outlined,
                            size: 18,
                            color: scheme.onSurfaceVariant,
                            semanticLabel: '插座信息暂未加载，可刷新重试',
                          ),
                        ),
                    ],
                  ),
                ),
                ThudoTextField(
                  hint: '搜索座位号',
                  prefixIcon: const Icon(Icons.search),
                  onChanged: (value) => setState(() => _query = value.trim()),
                ),
                const SizedBox(height: 12),
                if (seats.isEmpty)
                  Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text(
                      all.isEmpty ? '该时段没有座位' : '没有符合筛选条件的座位',
                      textAlign: TextAlign.center,
                    ),
                  ),
              ],
            ],
          ),
        ),
        SliverGrid.builder(
          gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
            maxCrossAxisExtent: 160,
            mainAxisExtent: hasSocketReports ? 92 : 72,
            crossAxisSpacing: 8,
            mainAxisSpacing: 8,
          ),
          itemCount: seats.length,
          itemBuilder: (context, index) {
            final seat = seats[index];
            final color = seat.isValid
                ? scheme.primary
                : scheme.onSurfaceVariant;
            final socketLabel = switch (seat.socket) {
              LibrarySocketState.available => '插座可用',
              LibrarySocketState.unavailable => '插座不可用',
              LibrarySocketState.unknown => null,
            };
            final canInteract =
                (seat.isValid && widget.onBookSeat != null) ||
                widget.onReportSocket != null;
            final tileContent = Padding(
              padding: const EdgeInsets.all(8),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    seat.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: color,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    seat.isValid ? '座位可用' : '座位不可用',
                    style: Theme.of(
                      context,
                    ).textTheme.labelSmall?.copyWith(color: color),
                  ),
                  if (socketLabel != null) ...[
                    const SizedBox(height: 4),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          seat.socket == LibrarySocketState.available
                              ? Icons.power_outlined
                              : Icons.power_off_outlined,
                          size: 13,
                          color: scheme.onSurfaceVariant,
                        ),
                        const SizedBox(width: 3),
                        Flexible(
                          child: Text(
                            socketLabel,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.labelSmall
                                ?.copyWith(color: scheme.onSurfaceVariant),
                          ),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            );
            return Semantics(
              label:
                  '${seat.name}，座位${seat.isValid ? '可用' : '不可用'}'
                  '${socketLabel == null ? '' : '，$socketLabel'}',
              button: canInteract,
              child: Material(
                color: seat.isValid
                    ? scheme.primaryContainer.withValues(alpha: .35)
                    : scheme.surfaceContainer,
                borderRadius: BorderRadius.circular(10),
                clipBehavior: Clip.antiAlias,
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
