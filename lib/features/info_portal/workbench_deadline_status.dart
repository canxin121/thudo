import 'package:thudo/core/widgets/thudo_visual_primitives.dart';
import 'package:thudo/data/campus_clock.dart';
import 'package:thukit/thukit.dart' show InfoWorkbenchDeadline;

/// Lifecycle phase of an Info Portal countdown / deadline item.
enum WorkbenchDeadlinePhase {
  /// Due today (the final day of a range, or a single-day deadline today).
  dueToday,

  /// Currently within an active `[start, end]` window before the final day.
  inProgress,

  /// Single-day deadline in the future (or fallback when timestamps are absent).
  countdown,

  /// Starts today (when only `startAtMs` is known and no end timestamp exists).
  startsToday,

  /// Has not started yet (`today < startDate`).
  upcoming,

  /// Already ended (`today > endDate` or negative fallback `daysRemaining`).
  expired,
}

/// Resolved, Beijing-calendar-aware display status for [InfoWorkbenchDeadline].
class WorkbenchDeadlineStatus {
  const WorkbenchDeadlineStatus({
    required this.phase,
    required this.days,
    required this.pillLabel,
    required this.cardNumber,
    required this.cardUnit,
    required this.tone,
    required this.urgencyFill,
    required this.sortPriority,
    required this.sortDays,
  });

  final WorkbenchDeadlinePhase phase;

  /// Effective day delta for the current phase (negative only when expired).
  final int days;

  /// Compact badge label for list rows (e.g. `进行中 · 剩 4 天`, `3 天后开始`, `今天截止`).
  final String pillLabel;

  /// Big number shown in the Info Workbench countdown card.
  final String cardNumber;

  /// Unit label below [cardNumber] in the Info Workbench countdown card.
  final String cardUnit;

  /// Visual severity tone.
  final ThudoStatusTone tone;

  /// Progress bar fill ratio (`0.10`–`1.0`) for Info Workbench cards.
  final double urgencyFill;

  /// Primary sort bucket (smaller = more urgent / shown first).
  final int sortPriority;

  /// Secondary sort key within the same [sortPriority] bucket.
  final int sortDays;
}

DateTime _campusDateOnly(DateTime instant) {
  final dt = campusWallTime(instant.toUtc());
  return DateTime.utc(dt.year, dt.month, dt.day);
}

DateTime? _campusDateFromMs(int? timestampMs) {
  if (timestampMs == null || timestampMs <= 0) return null;
  return _campusDateOnly(
    DateTime.fromMillisecondsSinceEpoch(timestampMs, isUtc: true),
  );
}

/// Resolves accurate countdown phase, labels, tone, and sort keys for [deadline]
/// against Beijing calendar day of [now] (defaults to `DateTime.now()`).
///
/// Tsinghua Info Portal's backend `days` field for interval events often tracks
/// days until `startAtMs` (yielding `0` on the opening day of a multi-day range)
/// and can also go stale across midnight when served from cache. Computing from
/// `[startAtMs, deadlineMs]` eliminates both issues.
WorkbenchDeadlineStatus resolveWorkbenchDeadlineStatus(
  InfoWorkbenchDeadline deadline, {
  DateTime? now,
}) {
  final today = _campusDateOnly(now ?? DateTime.now());
  final startDate = _campusDateFromMs(deadline.startAtMs);
  final endDate =
      _campusDateFromMs(deadline.deadlineMs) ??
      _campusDateFromMs(deadline.inProgressDeadlineMs);
  final isRange =
      startDate != null && endDate != null && endDate.isAfter(startDate);

  if (isRange) {
    if (today.isBefore(startDate)) {
      final daysToStart = startDate.difference(today).inDays;
      return WorkbenchDeadlineStatus(
        phase: WorkbenchDeadlinePhase.upcoming,
        days: daysToStart,
        pillLabel: daysToStart == 1 ? '明天开始' : '$daysToStart 天后开始',
        cardNumber: '$daysToStart',
        cardUnit: '天后开始',
        tone: daysToStart <= 1 ? ThudoStatusTone.warning : ThudoStatusTone.info,
        urgencyFill: (1.0 - (daysToStart / 30.0).clamp(0.0, 0.90)).clamp(
          0.10,
          0.65,
        ),
        sortPriority: 3,
        sortDays: daysToStart,
      );
    }
    if (today.isAfter(endDate)) {
      final daysPast = today.difference(endDate).inDays;
      return WorkbenchDeadlineStatus(
        phase: WorkbenchDeadlinePhase.expired,
        days: -daysPast,
        pillLabel: '已结束 $daysPast 天',
        cardNumber: '$daysPast',
        cardUnit: '天前结束',
        tone: ThudoStatusTone.neutral,
        urgencyFill: 1.0,
        sortPriority: 4,
        sortDays: daysPast,
      );
    }
    final daysToEnd = endDate.difference(today).inDays;
    if (daysToEnd == 0) {
      return const WorkbenchDeadlineStatus(
        phase: WorkbenchDeadlinePhase.dueToday,
        days: 0,
        pillLabel: '今天截止',
        cardNumber: '0',
        cardUnit: '今天截止',
        tone: ThudoStatusTone.danger,
        urgencyFill: 1.0,
        sortPriority: 0,
        sortDays: 0,
      );
    }
    return WorkbenchDeadlineStatus(
      phase: WorkbenchDeadlinePhase.inProgress,
      days: daysToEnd,
      pillLabel: '进行中 · 剩 $daysToEnd 天',
      cardNumber: '$daysToEnd',
      cardUnit: '天后截止',
      tone: daysToEnd <= 2
          ? ThudoStatusTone.danger
          : daysToEnd <= 7
          ? ThudoStatusTone.warning
          : ThudoStatusTone.info,
      urgencyFill: (1.0 - (daysToEnd / 30.0).clamp(0.0, 0.90)).clamp(
        0.15,
        1.0,
      ),
      sortPriority: 1,
      sortDays: daysToEnd,
    );
  }

  if (endDate != null) {
    final daysToEnd = endDate.difference(today).inDays;
    return _singleDeadlineStatus(daysToEnd);
  }

  if (startDate != null) {
    final daysToStart = startDate.difference(today).inDays;
    if (daysToStart > 0) {
      return WorkbenchDeadlineStatus(
        phase: WorkbenchDeadlinePhase.upcoming,
        days: daysToStart,
        pillLabel: daysToStart == 1 ? '明天开始' : '$daysToStart 天后开始',
        cardNumber: '$daysToStart',
        cardUnit: '天后开始',
        tone: daysToStart <= 1 ? ThudoStatusTone.warning : ThudoStatusTone.info,
        urgencyFill: (1.0 - (daysToStart / 30.0).clamp(0.0, 0.90)).clamp(
          0.10,
          0.65,
        ),
        sortPriority: 3,
        sortDays: daysToStart,
      );
    }
    if (daysToStart == 0) {
      return const WorkbenchDeadlineStatus(
        phase: WorkbenchDeadlinePhase.startsToday,
        days: 0,
        pillLabel: '今天开始',
        cardNumber: '0',
        cardUnit: '今天开始',
        tone: ThudoStatusTone.info,
        urgencyFill: 0.5,
        sortPriority: 2,
        sortDays: 0,
      );
    }
    final daysSinceStart = daysToStart.abs();
    return WorkbenchDeadlineStatus(
      phase: WorkbenchDeadlinePhase.inProgress,
      days: daysSinceStart,
      pillLabel: '已开始 $daysSinceStart 天',
      cardNumber: '$daysSinceStart',
      cardUnit: '天前开始',
      tone: ThudoStatusTone.info,
      urgencyFill: 0.5,
      sortPriority: 3,
      sortDays: daysSinceStart,
    );
  }

  return _singleDeadlineStatus(deadline.daysRemaining);
}

WorkbenchDeadlineStatus _singleDeadlineStatus(int days) {
  if (days < 0) {
    final absDays = days.abs();
    return WorkbenchDeadlineStatus(
      phase: WorkbenchDeadlinePhase.expired,
      days: days,
      pillLabel: '已过 $absDays 天',
      cardNumber: '$absDays',
      cardUnit: '天前',
      tone: ThudoStatusTone.danger,
      urgencyFill: 1.0,
      sortPriority: 4,
      sortDays: absDays,
    );
  }
  if (days == 0) {
    return const WorkbenchDeadlineStatus(
      phase: WorkbenchDeadlinePhase.dueToday,
      days: 0,
      pillLabel: '今天截止',
      cardNumber: '0',
      cardUnit: '今天截止',
      tone: ThudoStatusTone.danger,
      urgencyFill: 1.0,
      sortPriority: 0,
      sortDays: 0,
    );
  }
  return WorkbenchDeadlineStatus(
    phase: WorkbenchDeadlinePhase.countdown,
    days: days,
    pillLabel: '剩余 $days 天',
    cardNumber: '$days',
    cardUnit: '天后',
    tone: days <= 3
        ? ThudoStatusTone.danger
        : days <= 10
        ? ThudoStatusTone.warning
        : ThudoStatusTone.info,
    urgencyFill: (1.0 - (days / 30.0).clamp(0.0, 0.90)).clamp(0.10, 1.0),
    sortPriority: 2,
    sortDays: days,
  );
}

/// Sorts deadlines by urgency: due today -> in-progress (soonest end first) ->
/// single-date countdowns -> upcoming starts -> expired.
int compareWorkbenchDeadlines(
  InfoWorkbenchDeadline a,
  InfoWorkbenchDeadline b, {
  DateTime? now,
}) {
  final sa = resolveWorkbenchDeadlineStatus(a, now: now);
  final sb = resolveWorkbenchDeadlineStatus(b, now: now);
  final byPriority = sa.sortPriority.compareTo(sb.sortPriority);
  if (byPriority != 0) return byPriority;
  return sa.sortDays.compareTo(sb.sortDays);
}
