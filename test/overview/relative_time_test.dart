import 'package:flutter_test/flutter_test.dart';
import 'package:thudo/core/utils/relative_time.dart';

void main() {
  group('formatRelativeCacheAge', () {
    final now = DateTime.utc(2026, 12, 18, 12, 0, 0);

    test('returns 刚刚 for under 1 minute or future timestamps', () {
      expect(formatRelativeCacheAge(now, now: now), '刚刚');
      expect(
        formatRelativeCacheAge(
          now.subtract(const Duration(seconds: 59)),
          now: now,
        ),
        '刚刚',
      );
      expect(
        formatRelativeCacheAge(
          now.add(const Duration(minutes: 5)),
          now: now,
        ),
        '刚刚',
      );
    });

    test('returns Xm 前 for 1 to 59 minutes', () {
      expect(
        formatRelativeCacheAge(
          now.subtract(const Duration(minutes: 1)),
          now: now,
        ),
        '1m 前',
      );
      expect(
        formatRelativeCacheAge(
          now.subtract(const Duration(minutes: 45, seconds: 30)),
          now: now,
        ),
        '45m 前',
      );
      expect(
        formatRelativeCacheAge(
          now.subtract(const Duration(minutes: 59)),
          now: now,
        ),
        '59m 前',
      );
    });

    test('returns compact single-unit Xh 前 for 1 to <24 hours', () {
      expect(
        formatRelativeCacheAge(
          now.subtract(const Duration(hours: 1)),
          now: now,
        ),
        '1h 前',
      );
      expect(
        formatRelativeCacheAge(
          now.subtract(const Duration(hours: 3, minutes: 15)),
          now: now,
        ),
        '3.3h 前',
      );
      expect(
        formatRelativeCacheAge(
          now.subtract(const Duration(hours: 23, minutes: 59)),
          now: now,
        ),
        '1d 前',
      );
    });

    test('returns compact single-unit Xd 前 for >= 24 hours', () {
      expect(
        formatRelativeCacheAge(
          now.subtract(const Duration(days: 1)),
          now: now,
        ),
        '1d 前',
      );
      expect(
        formatRelativeCacheAge(
          now.subtract(const Duration(days: 1, hours: 12)),
          now: now,
        ),
        '1.5d 前',
      );
      expect(
        formatRelativeCacheAge(
          now.subtract(const Duration(days: 2, hours: 3, minutes: 15)),
          now: now,
        ),
        '2.1d 前',
      );
      expect(
        formatRelativeCacheAge(
          now.subtract(const Duration(days: 12, hours: 5)),
          now: now,
        ),
        '12d 前',
      );
    });

    test('formatCompactDuration uses single unit with sensible decimals', () {
      expect(formatCompactDuration(const Duration(seconds: 30)), '0m');
      expect(formatCompactDuration(const Duration(minutes: 45)), '45m');
      expect(formatCompactDuration(const Duration(hours: 1, minutes: 30)), '1.5h');
      expect(formatCompactDuration(const Duration(hours: 2)), '2h');
      expect(formatCompactDuration(const Duration(days: 2, hours: 6)), '2.3d');
      expect(formatCompactDuration(const Duration(days: 10, hours: 12)), '11d');
    });

    test('never outputs absolute HH:mm or YYYY-MM-DD timestamps', () {
      final samples = <Duration>[
        Duration.zero,
        const Duration(minutes: 14),
        const Duration(hours: 5, minutes: 30),
        const Duration(days: 3, hours: 4, minutes: 20),
      ];
      for (final delta in samples) {
        final formatted = formatRelativeCacheAge(now.subtract(delta), now: now);
        expect(formatted, isNot(contains(':')));
        expect(formatted, isNot(contains('2026')));
      }
    });
  });
}
