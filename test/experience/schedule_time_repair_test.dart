import 'package:flutter_test/flutter_test.dart';
import 'package:shuimuli/data/semester_schedule_repository.dart';
import 'package:shuimuli/features/schedule/schedule_layout.dart';
import 'package:shuimuli/src/rust/api/campus.dart';

CampusScheduleDto event(String start, String end) => CampusScheduleDto(
  id: 'fixture-time',
  title: '合成课程',
  kind: 'course',
  startsAt: start,
  endsAt: end,
  allDay: false,
);

void main() {
  test(
    'experience time repair UTC and campus offset place the same course identically',
    () {
      final board = buildScheduleBoardLayout();
      final utc = placeScheduleEvents(board, [
        event('2026-09-21T00:00:00Z', '2026-09-21T01:35:00Z'),
      ]);
      final campus = placeScheduleEvents(board, [
        event('2026-09-21T08:00:00+08:00', '2026-09-21T09:35:00+08:00'),
      ]);
      expect(utc, hasLength(1));
      expect(utc.single.startMinute, 480);
      expect(utc.single.endMinute, 575);
      expect(utc.single.top, campus.single.top);
    },
  );

  test(
    'experience time repair UTC previous day is grouped into the campus next day',
    () {
      final value = campusWallDate('2026-09-20T23:30:00+00:00')!;
      expect((value.year, value.month, value.day), (2026, 9, 21));
      final time = campusWallDateTime('2026-09-20T23:30:00+00:00')!;
      expect((time.hour, time.minute), (7, 30));
    },
  );

  test(
    'experience time repair calendar arithmetic is not tied to device DST',
    () {
      final date = campusWallDate('2026-11-01')!;
      expect(date.isUtc, isTrue);
      expect(date.add(const Duration(days: 7)).day, 8);
    },
  );

  test(
    'experience time repair invalid dates and offsetless instants are rejected',
    () {
      expect(campusWallDate('2026-02-30'), isNull);
      expect(campusWallDateTime('2026-09-21T25:00:00+08:00'), isNull);
      expect(campusWallDateTime('2026-09-21T08:00:00'), isNull);
      expect(campusWallDateTime('2026-09-21T08:00:00garbage'), isNull);
    },
  );

  test(
    'experience time repair semester validation uses campus dates instead of UTC date prefixes',
    () {
      final result = CampusSemesterScheduleDto(
        semester: '2026-2027-1',
        stage: 'undergraduate',
        firstDay: '2026-09-21',
        lastDay: '2026-09-27',
        weekCount: 1,
        currentWeek: 1,
        generatedAt: '2026-09-21T00:00:00Z',
        source: 'live',
        status: 'ready',
        events: [event('2026-09-20T23:30:00Z', '2026-09-21T01:00:00Z')],
      );
      expect(() => validateSemesterSchedule(result), returnsNormally);
    },
  );
}
