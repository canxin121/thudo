/// Formats a cache or payload timestamp as a compact relative age string
/// (`ndnhnm 前`), avoiding absolute clock/date strings for freshness badges.
///
/// - `< 1 min` (or timestamps slightly in the future): `'刚刚'`
/// - `< 1 hour`: `'${m}m 前'`
/// - `< 24 hours`: `m == 0 ? '${h}h 前' : '${h}h${m}m 前'`
/// - `>= 24 hours`: `'${d}d${h}h${m}m 前'` with zero units omitted cleanly
///   (e.g. `'2d 前'`, `'2d3h 前'`, `'2d3h15m 前'`).
String formatRelativeCacheAge(DateTime timestamp, {DateTime? now}) {
  final reference = now ?? DateTime.now();
  final diff = reference.difference(timestamp);
  if (diff.isNegative || diff.inMinutes < 1) {
    return '刚刚';
  }
  final totalMinutes = diff.inMinutes;
  if (totalMinutes < 60) {
    return '${totalMinutes}m 前';
  }
  final totalHours = diff.inHours;
  final minutes = totalMinutes % 60;
  if (totalHours < 24) {
    return minutes == 0 ? '${totalHours}h 前' : '${totalHours}h${minutes}m 前';
  }
  final days = diff.inDays;
  final hours = totalHours % 24;
  final buffer = StringBuffer('${days}d');
  if (hours > 0) buffer.write('${hours}h');
  if (minutes > 0) buffer.write('${minutes}m');
  buffer.write(' 前');
  return buffer.toString();
}
