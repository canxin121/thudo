/// Formats a positive decimal value with at most one fractional digit,
/// omitting a trailing `.0` (e.g. `2.0` -> `'2'`, `1.5` -> `'1.5'`).
String _formatCompactDecimal(double value) {
  final rounded = (value * 10).round() / 10.0;
  if (rounded == rounded.truncateToDouble()) {
    return rounded.toInt().toString();
  }
  return rounded.toStringAsFixed(1);
}

/// Formats a duration into a single compact unit (`nm`, `nh`, or `nd`) using
/// sensible decimal rounding instead of multi-unit strings like `2d3h15m`.
///
/// - `< 1 min`: `'0m'`
/// - `< 60 min`: `'${m}m'` (e.g. `'15m'`)
/// - `< 24 hours`: `'${h}h'` with up to 1 decimal place (e.g. `'1.5h'`, `'2h'`),
///   rolling `24.0h` cleanly to `'1d'`
/// - `>= 24 hours`: `'${d}d'` with up to 1 decimal place below 10 days
///   (e.g. `'1d'`, `'1.5d'`, `'3.2d'`) and rounded integer days from 10 days up.
String formatCompactDuration(Duration duration) {
  if (duration.isNegative || duration.inMinutes < 1) {
    return '0m';
  }
  final totalMinutes = duration.inMinutes;
  if (totalMinutes < 60) {
    return '${totalMinutes}m';
  }
  final hours = totalMinutes / 60.0;
  if ((hours * 10).round() < 240) {
    return '${_formatCompactDecimal(hours)}h';
  }
  final days = totalMinutes / 1440.0;
  if (days >= 10.0) {
    return '${days.round()}d';
  }
  return '${_formatCompactDecimal(days)}d';
}

/// Formats a cache or payload timestamp as a single-unit compact relative age
/// string (`刚刚`, `15m 前`, `1.5h 前`, `2.3d 前`), avoiding long `ndnhnm`
/// strings and absolute clock/date strings for freshness badges.
String formatRelativeCacheAge(DateTime timestamp, {DateTime? now}) {
  final reference = now ?? DateTime.now();
  final diff = reference.difference(timestamp);
  if (diff.isNegative || diff.inMinutes < 1) {
    return '刚刚';
  }
  return '${formatCompactDuration(diff)} 前';
}
