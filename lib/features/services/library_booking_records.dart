import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:thudo/core/core.dart';
import 'package:thukit/library_room.dart' as library_room;

import '../../core/service_data_sync.dart';
import '../../data/thukit_workspace_models.dart';
import '../../state/campus_auth_controller.dart';
import '../../state/thukit_campus_life_extra_controller.dart';

/// Partitioned booking records split into active/in-progress and ended buckets.
class LibraryBookingPartition<T> {
  const LibraryBookingPartition({
    required this.inProgress,
    required this.ended,
  });

  final List<T> inProgress;
  final List<T> ended;

  bool get isEmpty => inProgress.isEmpty && ended.isEmpty;
  int get totalCount => inProgress.length + ended.length;
}

/// Cancellation eligibility for an in-progress library booking record.
class LibraryCancelState {
  const LibraryCancelState({
    required this.canCancel,
    this.disabledReason,
  });

  final bool canCancel;
  final String? disabledReason;
}

final RegExp _libraryRoomAsciiUuidPattern = RegExp(
  r'^[0-9a-fA-F]{8}-?[0-9a-fA-F]{4}-?[0-9a-fA-F]{4}-?[0-9a-fA-F]{4}-?[0-9a-fA-F]{12}$',
);

final RegExp _datePattern = RegExp(r'(\d{4})[-/](\d{1,2})[-/](\d{1,2})');
final RegExp _timePattern = RegExp(r'(\d{1,2}):(\d{2})');

const List<String> _seatEndedKeywords = <String>[
  '已取消',
  '取消',
  '已结束',
  '结束',
  '已完成',
  '完成',
  '已过期',
  '过期',
  '已失效',
  '失效',
  '已签退',
  '签退',
  '已释放',
  '释放',
  '违约',
  '爽约',
  '未签到',
  '超时',
  '已驳回',
  '驳回',
  '拒绝',
  '失败',
  'cancelled',
  'canceled',
  'ended',
  'completed',
  'finished',
  'expired',
  'checked out',
  'checked_out',
  'released',
  'no-show',
  'noshow',
  'void',
  'rejected',
  'failed',
  'closed',
];

const List<String> _seatInProgressKeywords = <String>[
  '进行中',
  '使用中',
  '已签到',
  '签到',
  '暂离',
  '预约成功',
  '已预约',
  '待签到',
  '待使用',
  '待生效',
  '审核中',
  '待审核',
  '生效',
  '有效',
  'active',
  'upcoming',
  'booked',
  'reserved',
  'checked in',
  'checked_in',
  'in progress',
  'in_progress',
  'pending',
  'away',
  'using',
];

const List<String> _seatCheckedInKeywords = <String>[
  '已签到',
  '使用中',
  '暂离',
  'checked in',
  'checked_in',
  'using',
  'away',
];

DateTime? _parseDateAndTime(String dateText, String timeText) {
  final dateMatch = _datePattern.firstMatch(dateText);
  final timeMatch = _timePattern.firstMatch(timeText);
  if (dateMatch == null || timeMatch == null) return null;
  final year = int.tryParse(dateMatch.group(1)!);
  final month = int.tryParse(dateMatch.group(2)!);
  final day = int.tryParse(dateMatch.group(3)!);
  final hour = int.tryParse(timeMatch.group(1)!);
  final minute = int.tryParse(timeMatch.group(2)!);
  if (year == null ||
      month == null ||
      day == null ||
      hour == null ||
      minute == null) {
    return null;
  }
  return DateTime(year, month, day, hour, minute);
}

({DateTime? start, DateTime? end}) _parseSeatTimeRange(String timeText) {
  final dateMatch = _datePattern.firstMatch(timeText);
  if (dateMatch == null) return (start: null, end: null);
  final year = int.tryParse(dateMatch.group(1)!);
  final month = int.tryParse(dateMatch.group(2)!);
  final day = int.tryParse(dateMatch.group(3)!);
  if (year == null || month == null || day == null) {
    return (start: null, end: null);
  }
  final times = _timePattern.allMatches(timeText).toList(growable: false);
  if (times.isEmpty) return (start: null, end: null);
  DateTime? parseMatch(RegExpMatch match) {
    final hour = int.tryParse(match.group(1)!);
    final minute = int.tryParse(match.group(2)!);
    if (hour == null || minute == null) return null;
    return DateTime(year, month, day, hour, minute);
  }

  final start = parseMatch(times.first);
  final end = times.length >= 2 ? parseMatch(times.last) : start;
  return (start: start, end: end);
}

bool _containsAny(String haystack, List<String> needles) {
  for (final needle in needles) {
    if (haystack.contains(needle)) return true;
  }
  return false;
}

/// Returns true when a personal seat reservation has ended (completed,
/// cancelled, expired, checked out, etc.).
bool isLibrarySeatReservationEnded(
  LibraryReservation item, {
  DateTime? now,
}) {
  final normalized = item.status.trim().toLowerCase();
  if (normalized.isNotEmpty) {
    if (_containsAny(normalized, _seatEndedKeywords)) {
      return true;
    }
    if (_containsAny(normalized, _seatInProgressKeywords)) {
      return false;
    }
  }
  final range = _parseSeatTimeRange(item.time);
  final effectiveNow = now ?? DateTime.now();
  if (range.end != null && range.end!.isBefore(effectiveNow)) {
    return true;
  }
  return false;
}

/// Computes whether an in-progress personal seat reservation can be cancelled.
LibraryCancelState librarySeatCancelState(
  LibraryReservation item, {
  DateTime? now,
}) {
  final normalized = item.status.trim().toLowerCase();
  if (_containsAny(normalized, _seatCheckedInKeywords)) {
    return const LibraryCancelState(
      canCancel: false,
      disabledReason: '已签到或使用中，不可取消',
    );
  }
  final selector = item.selector?.trim();
  if (selector == null || selector.isEmpty) {
    return const LibraryCancelState(
      canCancel: false,
      disabledReason: '当前预约缺少取消凭证，不可取消',
    );
  }
  final range = _parseSeatTimeRange(item.time);
  final effectiveNow = now ?? DateTime.now();
  if (range.end != null && range.end!.isBefore(effectiveNow)) {
    return const LibraryCancelState(
      canCancel: false,
      disabledReason: '已超过可取消时段',
    );
  }
  return const LibraryCancelState(canCancel: true);
}

/// Splits personal seat reservations into [inProgress] and [ended] lists.
LibraryBookingPartition<LibraryReservation> partitionLibrarySeatReservations(
  List<LibraryReservation> items, {
  DateTime? now,
}) {
  final inProgress = <LibraryReservation>[];
  final ended = <LibraryReservation>[];
  for (final item in items) {
    if (isLibrarySeatReservationEnded(item, now: now)) {
      ended.add(item);
    } else {
      inProgress.add(item);
    }
  }
  return LibraryBookingPartition<LibraryReservation>(
    inProgress: List<LibraryReservation>.unmodifiable(inProgress),
    ended: List<LibraryReservation>.unmodifiable(ended),
  );
}

/// Extracts the cancellation UUID from a [library_room.LibraryRoomRecord], if
/// available.
String? resolveLibraryRoomCancelUuid(library_room.LibraryRoomRecord record) {
  final direct = record.uuid?.trim();
  if (direct != null && direct.isNotEmpty) {
    return direct;
  }
  final candidate = record.name.trim();
  if (_libraryRoomAsciiUuidPattern.hasMatch(candidate)) {
    return candidate;
  }
  return null;
}

bool _isLibraryRoomCancelledStatus(int? status) {
  if (status == null) return false;
  return status == 1056 ||
      status == 1057 ||
      status == 1059 ||
      (status & 0x20) != 0;
}

bool _isLibraryRoomEndedStatus(int? status) {
  if (status == null) return false;
  if (_isLibraryRoomCancelledStatus(status)) return true;
  return status == 1089 ||
      status == 1091 ||
      status == 1095 ||
      status == 1217 ||
      status == 1219 ||
      status == 1221 ||
      status == 1223 ||
      status == 2048 ||
      status == 4096 ||
      (status & 0x80) != 0;
}

bool _isLibraryRoomCheckedInStatus(int? status) => status == 1093;

/// Returns true when a study room reservation record has ended or been
/// cancelled.
bool isLibraryRoomRecordEnded(
  library_room.LibraryRoomRecord record, {
  DateTime? now,
}) {
  if (_isLibraryRoomEndedStatus(record.status)) {
    return true;
  }
  final endTime = _parseDateAndTime(record.date, record.endTime);
  final effectiveNow = now ?? DateTime.now();
  if (endTime != null && endTime.isBefore(effectiveNow)) {
    return true;
  }
  return false;
}

/// Human-readable status label for a [library_room.LibraryRoomRecord].
String libraryRoomRecordStatusLabel(
  library_room.LibraryRoomRecord record, {
  DateTime? now,
}) {
  if (_isLibraryRoomCancelledStatus(record.status)) {
    return '已取消';
  }
  if (isLibraryRoomRecordEnded(record, now: now)) {
    return '已结束';
  }
  if (_isLibraryRoomCheckedInStatus(record.status)) {
    return '使用中';
  }
  final startTime = _parseDateAndTime(record.date, record.beginTime);
  final effectiveNow = now ?? DateTime.now();
  if (startTime != null && !effectiveNow.isBefore(startTime)) {
    return '使用中';
  }
  return '已预约';
}

/// Computes whether an in-progress study room reservation can be cancelled.
LibraryCancelState libraryRoomCancelState(
  library_room.LibraryRoomRecord record, {
  DateTime? now,
}) {
  if (_isLibraryRoomCheckedInStatus(record.status)) {
    return const LibraryCancelState(
      canCancel: false,
      disabledReason: '已签到或使用中，不可取消',
    );
  }
  final startTime = _parseDateAndTime(record.date, record.beginTime);
  final effectiveNow = now ?? DateTime.now();
  if (startTime != null && !effectiveNow.isBefore(startTime)) {
    return const LibraryCancelState(
      canCancel: false,
      disabledReason: '预约已开始，不可取消',
    );
  }
  if (resolveLibraryRoomCancelUuid(record) == null) {
    return const LibraryCancelState(
      canCancel: false,
      disabledReason: '当前记录缺少取消凭证，不可取消',
    );
  }
  return const LibraryCancelState(canCancel: true);
}

/// Splits study room records into [inProgress] and [ended] lists.
LibraryBookingPartition<library_room.LibraryRoomRecord>
partitionLibraryRoomRecords(
  List<library_room.LibraryRoomRecord> records, {
  DateTime? now,
}) {
  final inProgress = <library_room.LibraryRoomRecord>[];
  final ended = <library_room.LibraryRoomRecord>[];
  for (final record in records) {
    if (isLibraryRoomRecordEnded(record, now: now)) {
      ended.add(record);
    } else {
      inProgress.add(record);
    }
  }
  return LibraryBookingPartition<library_room.LibraryRoomRecord>(
    inProgress: List<library_room.LibraryRoomRecord>.unmodifiable(inProgress),
    ended: List<library_room.LibraryRoomRecord>.unmodifiable(ended),
  );
}

/// Section header for **进行中** vs **已结束** booking buckets with a count
/// badge.
class LibraryBookingSectionHeader extends StatelessWidget {
  const LibraryBookingSectionHeader({
    super.key,
    required this.title,
    required this.count,
    required this.active,
  });

  final String title;
  final int count;
  final bool active;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Row(
      children: [
        Icon(
          active ? Icons.schedule_rounded : Icons.history_rounded,
          size: 16,
          color: active
              ? Theme.of(context).colorScheme.primary
              : Theme.of(context).colorScheme.onSurfaceVariant,
        ),
        const SizedBox(width: 6),
        Text(
          title,
          style: textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
        ),
        const SizedBox(width: 8),
        ThudoStatusPill(
          label: '$count',
          tone: active ? ThudoStatusTone.primary : ThudoStatusTone.neutral,
          compact: true,
        ),
      ],
    );
  }
}

/// Action button rendered for every **进行中** booking record.
///
/// When [cancelState.canCancel] is true, renders an enabled `'取消预约'` button
/// (with a spinner while [isCancelling] is true). When false, renders a visibly
/// greyed-out disabled button (`onPressed: null`) labelled `'不可取消'` with an
/// explanatory [Tooltip].
class LibraryBookingCancelButton extends StatelessWidget {
  const LibraryBookingCancelButton({
    super.key,
    required this.cancelState,
    required this.onCancel,
    this.isCancelling = false,
    this.busyDisabled = false,
    this.buttonKey,
  });

  final LibraryCancelState cancelState;
  final VoidCallback? onCancel;
  final bool isCancelling;
  final bool busyDisabled;
  final Key? buttonKey;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    if (!cancelState.canCancel) {
      final reason = cancelState.disabledReason ?? '当前预约不可取消';
      return Tooltip(
        message: reason,
        child: OutlinedButton.icon(
          key: buttonKey,
          onPressed: null,
          style: OutlinedButton.styleFrom(
            visualDensity: VisualDensity.compact,
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            disabledForegroundColor: scheme.onSurface.withValues(alpha: 0.38),
            side: BorderSide(color: scheme.outline.withValues(alpha: 0.28)),
          ),
          icon: const Icon(Icons.block_outlined, size: 15),
          label: const Text('不可取消'),
        ),
      );
    }

    return Tooltip(
      message: isCancelling ? '正在取消预约…' : '取消预约',
      child: OutlinedButton.icon(
        key: buttonKey,
        onPressed: (isCancelling || busyDisabled) ? null : onCancel,
        style: OutlinedButton.styleFrom(
          visualDensity: VisualDensity.compact,
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          foregroundColor: scheme.error,
          side: BorderSide(color: scheme.error.withValues(alpha: 0.45)),
        ),
        icon: isCancelling
            ? SizedBox(
                width: 14,
                height: 14,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: scheme.error,
                ),
              )
            : const Icon(Icons.cancel_outlined, size: 15),
        label: Text(isCancelling ? '取消中…' : '取消预约'),
      ),
    );
  }
}

/// Renders a personal seat reservation card.
class LibrarySeatReservationCard extends StatelessWidget {
  const LibrarySeatReservationCard({
    super.key,
    required this.item,
    required this.ended,
    this.cancelState,
    this.isCancelling = false,
    this.busyDisabled = false,
    this.onCancel,
    this.showTypeBadge = false,
  });

  final LibraryReservation item;
  final bool ended;
  final LibraryCancelState? cancelState;
  final bool isCancelling;
  final bool busyDisabled;
  final VoidCallback? onCancel;
  final bool showTypeBadge;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    final selector = item.selector?.trim();
    final keySuffix = (selector != null && selector.isNotEmpty)
        ? selector
        : '${item.position}-${item.time}';
    final statusLabel = item.status.trim().isEmpty
        ? (ended ? '已结束' : '进行中')
        : item.status.trim();

    return ThudoSurface(
      tone: ThudoSurfaceTone.subtle,
      padding: const EdgeInsets.all(12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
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
                    if (showTypeBadge)
                      const ThudoStatusPill(
                        icon: Icons.event_seat_outlined,
                        label: '个人座位',
                        tone: ThudoStatusTone.primary,
                        compact: true,
                      ),
                    Text(
                      item.position,
                      style: textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    ThudoStatusPill(
                      label: statusLabel,
                      tone: ended
                          ? ThudoStatusTone.neutral
                          : ThudoStatusTone.success,
                      compact: true,
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    Icon(Icons.schedule_rounded, size: 14, color: scheme.onSurfaceVariant),
                    const SizedBox(width: 5),
                    Expanded(
                      child: Text(
                        item.time,
                        style: textTheme.bodySmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          if (!ended) ...[
            const SizedBox(width: 10),
            LibraryBookingCancelButton(
              buttonKey: ValueKey('library-reservation-cancel-$keySuffix'),
              cancelState: cancelState ?? librarySeatCancelState(item),
              isCancelling: isCancelling,
              busyDisabled: busyDisabled,
              onCancel: onCancel,
            ),
          ],
        ],
      ),
    );
  }
}

/// Renders a study room reservation card.
class LibraryRoomReservationCard extends StatelessWidget {
  const LibraryRoomReservationCard({
    super.key,
    required this.record,
    required this.ended,
    required this.statusLabel,
    this.cancelState,
    this.isCancelling = false,
    this.busyDisabled = false,
    this.onCancel,
    this.showTypeBadge = false,
  });

  final library_room.LibraryRoomRecord record;
  final bool ended;
  final String statusLabel;
  final LibraryCancelState? cancelState;
  final bool isCancelling;
  final bool busyDisabled;
  final VoidCallback? onCancel;
  final bool showTypeBadge;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
        final memberNames = record.members
        .map((m) => m.name.trim())
        .where((name) => name.isNotEmpty)
        .join('、');
    final keySuffix = '${record.deviceName}-${record.date}-${record.beginTime}';

    return ThudoSurface(
      tone: ThudoSurfaceTone.subtle,
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.meeting_room_rounded,
                color: ended ? scheme.onSurfaceVariant : scheme.primary,
                size: 20,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  record.deviceName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              ThudoStatusPill(
                icon: ended
                    ? Icons.history_rounded
                    : Icons.check_circle_outline_rounded,
                label: statusLabel,
                tone: ended
                    ? ThudoStatusTone.neutral
                    : ThudoStatusTone.success,
                compact: true,
              ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 6,
            runSpacing: 6,
            children: [
              if (showTypeBadge)
                const ThudoStatusPill(
                  icon: Icons.meeting_room_outlined,
                  label: '研讨室',
                  tone: ThudoStatusTone.primary,
                  compact: true,
                ),
              if (record.kindName.isNotEmpty)
                ThudoStatusPill(
                  icon: Icons.layers_outlined,
                  label: record.kindName,
                  tone: ThudoStatusTone.primary,
                  compact: true,
                ),
              if (record.members.isNotEmpty)
                ThudoStatusPill(
                  icon: Icons.group_outlined,
                  label: '${record.members.length} 人',
                  tone: ThudoStatusTone.neutral,
                  compact: true,
                ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Icon(Icons.schedule_rounded, size: 15, color: scheme.onSurfaceVariant),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  '${record.date}  ${record.beginTime} - ${record.endTime}',
                  style: textTheme.bodyMedium?.copyWith(
                    color: scheme.onSurface,
                    fontWeight: FontWeight.w600,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
            ],
          ),
          if (record.name.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              '预约主题：${record.name}',
              style: textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
            ),
          ],
          if (memberNames.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              '参与成员：$memberNames',
              style: textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
            ),
          ],
          if (!ended) ...[
            const SizedBox(height: 10),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                LibraryBookingCancelButton(
                  buttonKey: ValueKey('library-room-cancel-$keySuffix'),
                  cancelState: cancelState ?? libraryRoomCancelState(record),
                  isCancelling: isCancelling,
                  busyDisabled: busyDisabled,
                  onCancel: onCancel,
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

/// Renders personal seat reservations partitioned into **进行中** vs **已结束**.
class LibrarySeatReservationRecordsList extends StatelessWidget {
  const LibrarySeatReservationRecordsList({
    super.key,
    required this.items,
    required this.onCancel,
    this.cancellingSelector,
    this.now,
    this.shrinkWrap = false,
    this.physics,
  });

  final List<LibraryReservation> items;
  final void Function(LibraryReservation item) onCancel;
  final String? cancellingSelector;
  final DateTime? now;
  final bool shrinkWrap;
  final ScrollPhysics? physics;

  @override
  Widget build(BuildContext context) {
    final partition = partitionLibrarySeatReservations(items, now: now);
    if (partition.isEmpty) {
      return const Center(child: Text('当前没有图书馆座位预约记录'));
    }

    final children = <Widget>[
      LibraryBookingSectionHeader(
        key: const ValueKey('library-seat-section-in-progress'),
        title: '进行中',
        count: partition.inProgress.length,
        active: true,
      ),
      const SizedBox(height: 8),
      if (partition.inProgress.isEmpty)
        Padding(
          padding: const EdgeInsets.only(bottom: 14),
          child: Text(
            '暂无进行中的座位预约',
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
        )
      else ...[
        for (final item in partition.inProgress) ...[
          LibrarySeatReservationCard(
            item: item,
            ended: false,
            cancelState: librarySeatCancelState(item, now: now),
            isCancelling:
                cancellingSelector != null &&
                cancellingSelector == item.selector?.trim(),
            busyDisabled: cancellingSelector != null,
            onCancel: () => onCancel(item),
          ),
          const SizedBox(height: 8),
        ],
        const SizedBox(height: 6),
      ],
      LibraryBookingSectionHeader(
        key: const ValueKey('library-seat-section-ended'),
        title: '已结束',
        count: partition.ended.length,
        active: false,
      ),
      const SizedBox(height: 8),
      if (partition.ended.isEmpty)
        Text(
          '暂无已结束的座位预约',
          style: Theme.of(context).textTheme.bodySmall?.copyWith(
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        )
      else
        for (final item in partition.ended) ...[
          LibrarySeatReservationCard(item: item, ended: true),
          const SizedBox(height: 8),
        ],
    ];

    return ListView(
      shrinkWrap: shrinkWrap,
      physics: physics,
      children: children,
    );
  }
}

/// Renders study room reservations partitioned into **进行中** vs **已结束**.
class LibraryRoomReservationRecordsList extends StatelessWidget {
  const LibraryRoomReservationRecordsList({
    super.key,
    required this.records,
    required this.onCancel,
    this.now,
  });

  final List<library_room.LibraryRoomRecord> records;
  final void Function(library_room.LibraryRoomRecord record) onCancel;
  final DateTime? now;

  @override
  Widget build(BuildContext context) {
    final partition = partitionLibraryRoomRecords(records, now: now);
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;
    final bodySmall = Theme.of(context).textTheme.bodySmall;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LibraryBookingSectionHeader(
          key: const ValueKey('library-room-section-in-progress'),
          title: '进行中',
          count: partition.inProgress.length,
          active: true,
        ),
        const SizedBox(height: 8),
        if (partition.inProgress.isEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: 14),
            child: Text(
              '暂无进行中的研讨室预约',
              style: bodySmall?.copyWith(color: muted),
            ),
          )
        else ...[
          for (final record in partition.inProgress) ...[
            LibraryRoomReservationCard(
              record: record,
              ended: false,
              statusLabel: libraryRoomRecordStatusLabel(record, now: now),
              cancelState: libraryRoomCancelState(record, now: now),
              onCancel: () => onCancel(record),
            ),
            const SizedBox(height: 10),
          ],
          const SizedBox(height: 4),
        ],
        LibraryBookingSectionHeader(
          key: const ValueKey('library-room-section-ended'),
          title: '已结束',
          count: partition.ended.length,
          active: false,
        ),
        const SizedBox(height: 8),
        if (partition.ended.isEmpty)
          Text(
            '暂无已结束的研讨室预约',
            style: bodySmall?.copyWith(color: muted),
          )
        else
          for (final record in partition.ended) ...[
            LibraryRoomReservationCard(
              record: record,
              ended: true,
              statusLabel: libraryRoomRecordStatusLabel(record, now: now),
            ),
            const SizedBox(height: 10),
          ],
      ],
    );
  }
}

/// Unified booking records view combining both Personal Seat bookings and
/// Study Room bookings, clearly split into **进行中** vs **已结束** with section
/// headers, counts, and enabled/disabled cancel buttons.
class LibraryUnifiedBookingRecordsView extends ConsumerStatefulWidget {
  const LibraryUnifiedBookingRecordsView({
    super.key,
    this.loadSeatReservations,
    this.cancelSeatReservation,
    this.onCancelRoom,
    this.onChanged,
    this.now,
  });

  final Future<LibraryReservations> Function()? loadSeatReservations;
  final Future<void> Function(LibraryReservation item)? cancelSeatReservation;
  final Future<bool?> Function(
    BuildContext context,
    library_room.LibraryRoomRecord record,
  )?
  onCancelRoom;
  final VoidCallback? onChanged;
  final DateTime? now;

  @override
  ConsumerState<LibraryUnifiedBookingRecordsView> createState() =>
      _LibraryUnifiedBookingRecordsViewState();
}

class _LibraryUnifiedBookingRecordsViewState
    extends ConsumerState<LibraryUnifiedBookingRecordsView> {
  LibraryReservations? _seatReservations;
  String? _seatError;
  bool _seatLoading = false;
  String? _cancellingSeatSelector;
  String? _cancellingRoomKey;

  @override
  void initState() {
    super.initState();
    if (widget.loadSeatReservations != null) {
      Future<void>.microtask(_loadSeats);
    }
  }

  Future<void> _loadSeats() async {
    final loader = widget.loadSeatReservations;
    if (loader == null || !mounted) return;
    setState(() {
      _seatLoading = true;
      _seatError = null;
    });
    try {
      final result = await loader();
      if (!mounted) return;
      setState(() {
        _seatReservations = result;
        _seatLoading = false;
      });
    } on Object catch (error) {
      if (!mounted) return;
      setState(() {
        _seatError = runtimeErrorMessage(error);
        _seatLoading = false;
      });
    }
  }

  Future<void> _refreshAll() async {
    ref.invalidate(libraryRoomRecordsProvider);
    await Future.wait<Object?>(<Future<Object?>>[
      _loadSeats(),
      ref
          .read(libraryRoomRecordsProvider.future)
          .catchError((_) => const <library_room.LibraryRoomRecord>[]),
    ]);
  }

  Future<void> _confirmCancelSeat(LibraryReservation item) async {
    final selector = item.selector?.trim();
    if (selector == null ||
        selector.isEmpty ||
        _cancellingSeatSelector != null ||
        widget.cancelSeatReservation == null) {
      return;
    }
    final confirmed = await showThudoDialog<bool>(
      context: context,
      builder: (dialogContext) => ThudoDialog(
        title: const Text('确认取消预约'),
        body: Text(
          '确定要取消「${item.position}」（${item.time}）的座位预约吗？取消后该时段座位将立即释放。',
        ),
        actions: [
          ThudoButton(
            variant: FButtonVariant.ghost,
            size: FButtonSizeVariant.sm,
            onPress: () => Navigator.of(dialogContext).pop(false),
            child: const Text('保留预约'),
          ),
          ThudoButton(
            key: const ValueKey('library-reservation-cancel-confirm'),
            variant: FButtonVariant.destructive,
            size: FButtonSizeVariant.sm,
            onPress: () => Navigator.of(dialogContext).pop(true),
            child: const Text('确认取消'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() {
      _cancellingSeatSelector = selector;
      _seatError = null;
    });
    try {
      await widget.cancelSeatReservation!(item);
      if (!mounted) return;
      setState(() => _cancellingSeatSelector = null);
      ServiceDataSyncBus.instance.notifyUpdated('library');
      widget.onChanged?.call();
      showThudoToast(context, '已取消 ${item.position} 预约');
      await _loadSeats();
    } on Object catch (error) {
      if (!mounted) return;
      setState(() {
        _cancellingSeatSelector = null;
        _seatError = runtimeErrorMessage(error);
      });
    }
  }

  Future<void> _handleCancelRoom(library_room.LibraryRoomRecord record) async {
    final handler = widget.onCancelRoom;
    if (handler == null || _cancellingRoomKey != null) return;
    final key = '${record.deviceName}-${record.date}-${record.beginTime}';
    setState(() => _cancellingRoomKey = key);
    try {
      final cancelled = await handler(context, record);
      if (!mounted) return;
      if (cancelled == true) {
        ref.invalidate(libraryRoomRecordsProvider);
        ServiceDataSyncBus.instance.notifyMany(
          const ['library', 'campus_library_rooms'],
        );
        widget.onChanged?.call();
        showThudoToast(context, '已取消 ${record.deviceName} 预约');
      }
    } finally {
      if (mounted) {
        setState(() => _cancellingRoomKey = null);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final roomRecordsAsync = ref.watch(libraryRoomRecordsProvider);
    final seatItems = _seatReservations?.reservations ?? const [];
    final roomItems = roomRecordsAsync.value ?? const [];
    final seatPartition = partitionLibrarySeatReservations(
      seatItems,
      now: widget.now,
    );
    final roomPartition = partitionLibraryRoomRecords(
      roomItems,
      now: widget.now,
    );

    final inProgressCount =
        seatPartition.inProgress.length + roomPartition.inProgress.length;
    final endedCount = seatPartition.ended.length + roomPartition.ended.length;
    final isInitialLoading =
        (_seatLoading && _seatReservations == null) &&
        (roomRecordsAsync.isLoading && !roomRecordsAsync.hasValue);
    final isRefreshing = _seatLoading || roomRecordsAsync.isLoading;
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;

    if (isInitialLoading) {
      return const Padding(
        padding: EdgeInsets.all(12),
        child: ThudoListSkeleton(itemCount: 3, dense: true),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ThudoFixedProgressSlot(active: isRefreshing, height: 2),
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  '统一展示个人座位与研讨室预约记录',
                  style: textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
                ),
              ),
              ThudoButton(
                key: const ValueKey('library-records-refresh'),
                variant: FButtonVariant.ghost,
                size: FButtonSizeVariant.sm,
                onPress: isRefreshing ? null : () => unawaited(_refreshAll()),
                prefix: const Icon(Icons.refresh_rounded, size: 15),
                child: const Text('刷新记录'),
              ),
            ],
          ),
        ),
        if (_seatError != null) ...[
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text(
              '个人座位预约读取失败：$_seatError',
              style: textTheme.bodySmall?.copyWith(
                color: Theme.of(context).colorScheme.error,
              ),
            ),
          ),
        ],
        if (roomRecordsAsync.hasError) ...[
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text(
              '研讨室预约读取失败：${campusLifeExtraErrorMessage(roomRecordsAsync.error!)}',
              style: textTheme.bodySmall?.copyWith(
                color: Theme.of(context).colorScheme.error,
              ),
            ),
          ),
        ],
        Expanded(
          child: RefreshIndicator(
            onRefresh: _refreshAll,
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.only(bottom: 16),
              children: [
                LibraryBookingSectionHeader(
                  key: const ValueKey('library-unified-section-in-progress'),
                  title: '进行中',
                  count: inProgressCount,
                  active: true,
                ),
                const SizedBox(height: 8),
                if (inProgressCount == 0)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 16),
                    child: ThudoSurface(
                      tone: ThudoSurfaceTone.subtle,
                      padding: const EdgeInsets.all(14),
                      child: Text(
                        '暂无进行中的个人座位或研讨室预约',
                        style: textTheme.bodySmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  )
                else ...[
                  for (final item in seatPartition.inProgress) ...[
                    LibrarySeatReservationCard(
                      item: item,
                      ended: false,
                      showTypeBadge: true,
                      cancelState: librarySeatCancelState(
                        item,
                        now: widget.now,
                      ),
                      isCancelling:
                          _cancellingSeatSelector != null &&
                          _cancellingSeatSelector == item.selector?.trim(),
                      busyDisabled: _cancellingSeatSelector != null,
                      onCancel: () => unawaited(_confirmCancelSeat(item)),
                    ),
                    const SizedBox(height: 8),
                  ],
                  for (final record in roomPartition.inProgress) ...[
                    LibraryRoomReservationCard(
                      record: record,
                      ended: false,
                      showTypeBadge: true,
                      statusLabel: libraryRoomRecordStatusLabel(
                        record,
                        now: widget.now,
                      ),
                      cancelState: libraryRoomCancelState(
                        record,
                        now: widget.now,
                      ),
                      isCancelling:
                          _cancellingRoomKey ==
                          '${record.deviceName}-${record.date}-${record.beginTime}',
                      busyDisabled: _cancellingRoomKey != null,
                      onCancel: () => unawaited(_handleCancelRoom(record)),
                    ),
                    const SizedBox(height: 8),
                  ],
                  const SizedBox(height: 8),
                ],
                LibraryBookingSectionHeader(
                  key: const ValueKey('library-unified-section-ended'),
                  title: '已结束',
                  count: endedCount,
                  active: false,
                ),
                const SizedBox(height: 8),
                if (endedCount == 0)
                  ThudoSurface(
                    tone: ThudoSurfaceTone.subtle,
                    padding: const EdgeInsets.all(14),
                    child: Text(
                      '暂无已结束的预约记录',
                      style: textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
                    ),
                  )
                else ...[
                  for (final item in seatPartition.ended) ...[
                    LibrarySeatReservationCard(
                      item: item,
                      ended: true,
                      showTypeBadge: true,
                    ),
                    const SizedBox(height: 8),
                  ],
                  for (final record in roomPartition.ended) ...[
                    LibraryRoomReservationCard(
                      record: record,
                      ended: true,
                      showTypeBadge: true,
                      statusLabel: libraryRoomRecordStatusLabel(
                        record,
                        now: widget.now,
                      ),
                    ),
                    const SizedBox(height: 8),
                  ],
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }
}
