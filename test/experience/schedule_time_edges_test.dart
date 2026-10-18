import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shuimuli/core/core.dart';
import 'package:shuimuli/data/campus_runtime.dart';
import 'package:shuimuli/features/schedule/schedule_layout.dart';
import 'package:shuimuli/features/schedule/semester_schedule_page.dart';
import 'package:shuimuli/src/rust/api/campus.dart';

CampusScheduleDto value(String start, String end) => CampusScheduleDto(
  id: 'utc-fixture-event',
  title: 'UTC 合成课程',
  kind: 'course',
  startsAt: start,
  endsAt: end,
  location: '合成教室',
  allDay: false,
);

class Gateway implements SemesterScheduleRuntimeGateway {
  @override
  Future<CampusSemesterSchedule> loadSemesterSchedule() async =>
      CampusSemesterScheduleDto(
        semester: '2026-2027-1',
        stage: 'undergraduate',
        firstDay: '2026-09-21',
        lastDay: '2026-09-27',
        weekCount: 1,
        currentWeek: 1,
        generatedAt: '2026-09-21T00:00:00Z',
        source: 'cache',
        status: 'ready',
        events: [value('2026-09-21T00:00:00Z', '2026-09-21T01:35:00Z')],
      );
}

void main() {
  test(
    'experience time edge crossing midnight is split on both campus days without extending backwards',
    () {
      final event = value('2026-09-21T15:00:00Z', '2026-09-21T17:00:00Z');
      final board = buildScheduleBoardLayout(firstMinute: 0);
      final first = DateTime.utc(2026, 9, 21);
      final second = first.add(const Duration(days: 1));
      expect(scheduleEventOverlapsDay(event, first), isTrue);
      expect(scheduleEventOverlapsDay(event, second), isTrue);
      final dayOne = placeScheduleEvents(board, [event], day: first).single;
      final dayTwo = placeScheduleEvents(board, [event], day: second).single;
      expect((dayOne.startMinute, dayOne.endMinute), (1380, 1440));
      expect((dayTwo.startMinute, dayTwo.endMinute), (0, 60));
      expect(
        placeScheduleEvents(board, [
          event,
        ], day: second.add(const Duration(days: 1))),
        isEmpty,
      );
    },
  );

  test(
    'experience time edge reversed end is rejected instead of stretched to midnight',
    () {
      final board = buildScheduleBoardLayout(firstMinute: 0);
      final event = value(
        '2026-09-21T10:00:00+08:00',
        '2026-09-21T09:00:00+08:00',
      );
      expect(placeScheduleEvents(board, [event]), isEmpty);
      expect(
        scheduleEventOverlapsDay(event, DateTime.utc(2026, 9, 21)),
        isFalse,
      );
    },
  );

  test(
    'experience time edge western offsets and fractions preserve the same instant',
    () {
      final pacific = campusWallDateTime('2026-09-20T17:15:20.125-07:00');
      final campus = campusWallDateTime('2026-09-21T08:15:20.125+08:00');
      expect(pacific, campus);
      expect(pacific!.millisecond, 125);
      expect(campusWallDateTime('2026-09-21T08:15:20+99:99'), isNull);
    },
  );

  testWidgets(
    'experience time edge actual schedule page shows the corrected UTC course and detail time',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(1280, 1000));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(
        MaterialApp(
          theme: ShuimuliTheme.light(),
          home: Scaffold(body: SemesterSchedulePage(gateway: Gateway())),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('UTC 合成课程'), findsOneWidget);
      expect(find.textContaining('08:00'), findsWidgets);
      await tester.tap(find.text('UTC 合成课程'));
      await tester.pumpAndSettle();
      expect(find.textContaining('08:00–09:35'), findsWidgets);
      expect(tester.takeException(), isNull);
    },
  );
}
