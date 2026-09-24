import 'package:intl/intl.dart';

/// Calendar values deliberately use UTC storage for DST-free day arithmetic;
/// their fields represent campus wall time, not another conversion to UTC.
DateTime? parseCampusCalendarDate(String value) {
  final match = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$').firstMatch(value.trim());
  if (match == null) return null;
  final year = int.parse(match[1]!);
  final month = int.parse(match[2]!);
  final day = int.parse(match[3]!);
  final result = DateTime.utc(year, month, day);
  return result.year == year && result.month == month && result.day == day
      ? result
      : null;
}

/// Rust bridge timestamps are offset-bearing instants. Reject missing offsets
/// and overflow instead of letting DateTime.parse normalize invalid dates.
DateTime? parseCampusInstant(String value) {
  final text = value.trim();
  final match = RegExp(
    r'^(\d{4}-\d{2}-\d{2})[Tt](\d{2}):(\d{2})(?::(\d{2})(?:\.(\d{1,9}))?)?([Zz]|[+-](\d{2}):?(\d{2}))$',
  ).firstMatch(text);
  if (match == null ||
      parseCampusCalendarDate(match[1]!) == null ||
      int.parse(match[2]!) > 23 ||
      int.parse(match[3]!) > 59 ||
      int.parse(match[4] ?? '0') > 59 ||
      (match[7] != null && int.parse(match[7]!) > 23) ||
      (match[8] != null && int.parse(match[8]!) > 59)) {
    return null;
  }
  return DateTime.tryParse(text)?.toUtc();
}

DateTime? parseCampusWallTimestamp(String value) {
  final instant = parseCampusInstant(value);
  return instant == null ? null : campusWallTime(instant);
}

/// Campus wall-clock display, independent of the device's travel timezone.
DateTime campusWallTime(DateTime instant) =>
    instant.toUtc().add(const Duration(hours: 8));

String campusDate(DateTime instant) =>
    DateFormat('yyyy-MM-dd').format(campusWallTime(instant));

String campusDeadlineLabel(DateTime due, DateTime now) {
  final localDue = campusWallTime(due);
  final localNow = campusWallTime(now);
  final dueDay = DateTime.utc(localDue.year, localDue.month, localDue.day);
  final today = DateTime.utc(localNow.year, localNow.month, localNow.day);
  final days = dueDay.difference(today).inDays;
  final date = switch (days) {
    0 => '今天',
    1 => '明天',
    -1 => '昨天',
    _ => DateFormat(
      localDue.year == localNow.year ? 'M月d日' : 'yyyy年M月d日',
    ).format(localDue),
  };
  return '$date ${DateFormat('HH:mm').format(localDue)}';
}
