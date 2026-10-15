/// Formats an integer number of cents without converting it through `double`.
///
/// Rust bridge `i64` values can be larger than the integer range that a
/// floating-point display preserves exactly, so monetary labels should keep
/// the cents representation through formatting.
String formatCents(Object value) {
  final cents = value is BigInt ? value : BigInt.tryParse(value.toString());
  if (cents == null) return value.toString();

  final negative = cents.isNegative;
  final absolute = cents.abs();
  final yuan = absolute ~/ BigInt.from(100);
  final remainder = (absolute % BigInt.from(100)).toString().padLeft(2, '0');
  return '${negative ? '-' : ''}¥$yuan.$remainder';
}

/// Formats a yuan-denominated amount supplied by a floating-point source.
///
/// Electricity balances and payment rows arrive as decimal amounts instead of
/// integer cents, so keep their displayed precision consistent with campus
/// card balances without inventing precision beyond two decimal places.
String formatYuanAmount(double value) {
  if (!value.isFinite) return value.toString();
  final amount = value.abs().toStringAsFixed(2);
  return value.isNegative ? '-¥$amount' : '¥$amount';
}
