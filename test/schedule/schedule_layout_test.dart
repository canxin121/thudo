import 'package:flutter_test/flutter_test.dart';
import 'package:shuimuli/features/schedule/schedule_layout.dart';
import 'package:shuimuli/src/rust/api/campus.dart' as campus_api;

void main() {
  test('builds the fourteen period rows with visible breaks', () {
    final layout = buildScheduleBoardLayout();
    final periods = layout.rows
        .where((row) => row.kind == ScheduleTimelineKind.period)
        .toList();

    expect(periods, hasLength(14));
    expect(layout.rows.any((row) => row.label == '午间'), isTrue);
    expect(layout.rows.any((row) => row.label == '晚间'), isTrue);
    expect(layout.height, greaterThan(1000));
    expect(layout.offsetForMinute(480), closeTo(36, 0.001));
    expect(
      layout.offsetForMinute(810),
      greaterThan(layout.offsetForMinute(735)),
    );
  });

  test(
    'positions a course by its wall-clock minutes instead of only its periods',
    () {
      final layout = buildScheduleBoardLayout();
      final event = _event(
        id: 'late-start',
        startsAt: '2026-09-19T08:15:00+08:00',
        endsAt: '2026-09-19T09:35:00+08:00',
      );
      final placed = placeScheduleEvents(layout, [event]);

      expect(placed, hasLength(1));
      expect(placed.single.top, greaterThan(layout.offsetForMinute(480)));
      expect(
        placed.single.height,
        closeTo(layout.offsetForMinute(575) - placed.single.top, 0.001),
      );
    },
  );

  test(
    'puts overlapping courses in separate lanes and reclaims width afterwards',
    () {
      final layout = buildScheduleBoardLayout();
      final first = _event(
        id: 'first',
        startsAt: '2026-09-19T08:00:00+08:00',
        endsAt: '2026-09-19T09:35:00+08:00',
      );
      final conflict = _event(
        id: 'conflict',
        startsAt: '2026-09-19T08:30:00+08:00',
        endsAt: '2026-09-19T09:00:00+08:00',
      );
      final later = _event(
        id: 'later',
        startsAt: '2026-09-19T10:00:00+08:00',
        endsAt: '2026-09-19T10:40:00+08:00',
      );

      final placed = placeScheduleEvents(layout, [first, conflict, later]);
      final firstPlaced = placed.firstWhere((item) => item.event.id == 'first');
      final conflictPlaced = placed.firstWhere(
        (item) => item.event.id == 'conflict',
      );
      final laterPlaced = placed.firstWhere((item) => item.event.id == 'later');

      expect(firstPlaced.laneCount, 2);
      expect(conflictPlaced.laneCount, 2);
      expect(firstPlaced.lane, isNot(conflictPlaced.lane));
      expect(laterPlaced.laneCount, 1);
      expect(laterPlaced.lane, 0);
    },
  );

  test('does not place all-day events in the timed grid', () {
    final layout = buildScheduleBoardLayout();
    final event = _event(
      id: 'holiday',
      startsAt: '2026-09-19T00:00:00+08:00',
      endsAt: '2026-09-20T00:00:00+08:00',
      allDay: true,
    );

    expect(placeScheduleEvents(layout, [event]), isEmpty);
  });
}

campus_api.CampusScheduleDto _event({
  required String id,
  required String startsAt,
  required String endsAt,
  bool allDay = false,
}) {
  return campus_api.CampusScheduleDto(
    id: id,
    title: id,
    kind: 'course',
    startsAt: startsAt,
    endsAt: endsAt,
    allDay: allDay,
  );
}
