import 'package:flutter_test/flutter_test.dart';
import 'package:thudo/features/schedule/schedule_layout.dart';
import 'package:thudo/data/semester_schedule_repository.dart';

void main() {
  test(
    'week preview includes weekends and clips overnight events by campus date',
    () {
      final preview = scheduleWeekOccupancy(const [
        ScheduleEventModel(
          id: 'weekend',
          title: '周末课程',
          kind: 'course',
          startsAt: '2026-09-19T23:00:00+08:00',
          endsAt: '2026-09-20T01:00:00+08:00',
          allDay: false,
        ),
        ScheduleEventModel(
          id: 'next-week',
          title: '下一周',
          kind: 'course',
          startsAt: '2026-09-21T08:00:00+08:00',
          endsAt: '2026-09-21T09:00:00+08:00',
          allDay: false,
        ),
      ], DateTime.utc(2026, 9, 14));
      expect(preview.length, 35);
      expect(preview[4 * 7 + 5], isTrue);
      expect(preview[6], isTrue);
      expect(preview.where((occupied) => occupied).length, 2);
    },
  );
}
