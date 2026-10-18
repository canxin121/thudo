import 'package:flutter_test/flutter_test.dart';
import 'package:shuimuli/data/money_format.dart';

void main() {
  test('formats positive and negative cents without decimal rounding', () {
    expect(formatCents(BigInt.from(12345)), '¥123.45');
    expect(formatCents(BigInt.from(-5)), '-¥0.05');
  });

  test('preserves cents for values beyond exact double precision', () {
    expect(
      formatCents(BigInt.parse('900719925474099301')),
      '¥9007199254740993.01',
    );
  });

  test('leaves malformed values visibly unformatted', () {
    expect(formatCents('not a balance'), 'not a balance');
  });

  test('formats yuan amounts with a currency symbol and two decimals', () {
    expect(formatYuanAmount(52.6), '¥52.60');
    expect(formatYuanAmount(-1.2), '-¥1.20');
    expect(formatYuanAmount(0), '¥0.00');
  });
}
