import 'package:flutter_test/flutter_test.dart';
import 'package:thudo/features/campus_life_extra/campus_life_extra_page.dart';
import 'package:thukit/library_room.dart' as library_room;

library_room.LibraryRoom _room({
  int deviceId = 2071874,
  String name = '北馆3F-01',
  int minReserveMinutes = 30,
}) => library_room.LibraryRoom(
  deviceId: BigInt.from(deviceId),
  name: name,
  minReserveMinutes: BigInt.from(minReserveMinutes),
);

library_room.LibraryRoomAvailability _availability({
  int deviceId = 2071874,
  String deviceName = '北馆3F-01',
  int kindId = 2071759,
  String? openStart = '08:00',
  String? openEnd = '22:00',
  int? minReserveMinutes = 30,
  int? maxReserveMinutes = 240,
  List<library_room.LibraryRoomSlot> reservations = const [],
}) => library_room.LibraryRoomAvailability(
  deviceId: BigInt.from(deviceId),
  deviceName: deviceName,
  kindId: BigInt.from(kindId),
  kindName: '北馆单人研读间（三层）',
  minUsers: 1,
  maxUsers: 1,
  openStart: openStart,
  openEnd: openEnd,
  minReserveMinutes:
      minReserveMinutes != null ? BigInt.from(minReserveMinutes) : null,
  maxReserveMinutes:
      maxReserveMinutes != null ? BigInt.from(maxReserveMinutes) : null,
  reservations: reservations,
);

library_room.LibraryRoomSlot _slot(
  String beginTime,
  String endTime, {
  int? status = 1027,
  String? title,
}) => library_room.LibraryRoomSlot(
  beginTime: beginTime,
  endTime: endTime,
  status: status,
  title: title,
);

void main() {
  group('parseCabTimeToMinutes', () {
    test('parses HH:MM, HH:MM:SS, and full CAB datetime strings', () {
      expect(parseCabTimeToMinutes('08:30'), 8 * 60 + 30);
      expect(parseCabTimeToMinutes('22:00:00'), 22 * 60);
      expect(parseCabTimeToMinutes('2026-12-19 10:30:00'), 10 * 60 + 30);
      expect(parseCabTimeToMinutes('2026/12/19 14:30'), 14 * 60 + 30);
      expect(parseCabTimeToMinutes('2026-12-19T19:30:00'), 19 * 60 + 30);
      expect(parseCabTimeToMinutes('24:00'), 24 * 60);
    });

    test('rejects invalid or out-of-range strings', () {
      expect(parseCabTimeToMinutes(''), isNull);
      expect(parseCabTimeToMinutes('invalid'), isNull);
      expect(parseCabTimeToMinutes('25:00'), isNull);
      expect(parseCabTimeToMinutes('12:60'), isNull);
      expect(parseCabTimeToMinutes('24:30'), isNull);
    });
  });

  group('evaluateLibraryRoomAvailability', () {
    // 2026-12-19 09:00 Beijing time (UTC+8) == 2026-12-19 01:00 UTC.
    final nineAmBeijing = DateTime.utc(2026, 12, 19, 1, 0);
    final selectedToday = DateTime(2026, 12, 19);

    test('never marks slots available while loading, errored, or missing', () {
      final room = _room();

      final loading = evaluateLibraryRoomAvailability(
        room: room,
        liveAvailability: null,
        isLoading: true,
        hasError: false,
        selectedDate: selectedToday,
        now: nineAmBeijing,
      );
      expect(loading.state, LibraryRoomSlotState.loading);
      expect(loading.hasAvailable, isFalse);
      expect(loading.segments.every((ok) => !ok), isTrue);

      final errored = evaluateLibraryRoomAvailability(
        room: room,
        liveAvailability: null,
        isLoading: false,
        hasError: true,
        selectedDate: selectedToday,
        now: nineAmBeijing,
      );
      expect(errored.state, LibraryRoomSlotState.error);
      expect(errored.hasAvailable, isFalse);
      expect(errored.segments.every((ok) => !ok), isTrue);

      final missing = evaluateLibraryRoomAvailability(
        room: room,
        liveAvailability: null,
        isLoading: false,
        hasError: false,
        selectedDate: selectedToday,
        now: nineAmBeijing,
      );
      expect(missing.state, LibraryRoomSlotState.closed);
      expect(missing.hasAvailable, isFalse);
      expect(missing.segments.every((ok) => !ok), isTrue);
    });

    test('treats rooms with null or equal openStart/openEnd as closed', () {
      final room = _room();
      final closedNull = evaluateLibraryRoomAvailability(
        room: room,
        liveAvailability: _availability(openStart: null, openEnd: null),
        isLoading: false,
        hasError: false,
        selectedDate: selectedToday,
        now: nineAmBeijing,
      );
      expect(closedNull.state, LibraryRoomSlotState.closed);
      expect(closedNull.hasAvailable, isFalse);

      final closedEqual = evaluateLibraryRoomAvailability(
        room: room,
        liveAvailability: _availability(openStart: '08:00', openEnd: '08:00'),
        isLoading: false,
        hasError: false,
        selectedDate: selectedToday,
        now: nineAmBeijing,
      );
      expect(closedEqual.state, LibraryRoomSlotState.closed);
      expect(closedEqual.hasAvailable, isFalse);
    });

    test('accurately parses full YYYY-MM-DD HH:MM:SS CAB reservations and past times', () {
      final room = _room();
      final live = _availability(
        openStart: '08:00',
        openEnd: '22:00',
        minReserveMinutes: 30,
        maxReserveMinutes: 240,
        reservations: [
          _slot('2026-12-19 10:30:00', '2026-12-19 14:30:00', status: 1027),
          _slot('2026-12-19 15:30:00', '2026-12-19 19:30:00', status: 1027),
          // Cancelled/finished slot (bit 128 set) must be ignored.
          _slot('2026-12-19 19:30:00', '2026-12-19 21:00:00', status: 1155),
        ],
      );

      final summary = evaluateLibraryRoomAvailability(
        room: room,
        liveAvailability: live,
        isLoading: false,
        hasError: false,
        selectedDate: selectedToday,
        now: nineAmBeijing,
      );

      expect(summary.state, LibraryRoomSlotState.available);
      expect(summary.hasAvailable, isTrue);
      expect(summary.openStartLabel, '08:00');
      expect(summary.openEndLabel, '22:00');
      expect(summary.occupiedRanges, const [
        LibraryRoomTimeRange(10 * 60 + 30, 14 * 60 + 30),
        LibraryRoomTimeRange(15 * 60 + 30, 19 * 60 + 30),
      ]);
      expect(summary.freeRanges, const [
        LibraryRoomTimeRange(9 * 60, 10 * 60 + 30),
        LibraryRoomTimeRange(14 * 60 + 30, 15 * 60 + 30),
        LibraryRoomTimeRange(19 * 60 + 30, 22 * 60),
      ]);
      // 08:00-22:00 has 28 thirty-minute segments.
      expect(summary.segments.length, 28);
      // 08:00-09:00 (indices 0, 1) are in the past -> false.
      expect(summary.segments[0], isFalse);
      expect(summary.segments[1], isFalse);
      // 09:00-10:30 (indices 2, 3, 4) are free -> true.
      expect(summary.segments[2], isTrue);
      expect(summary.segments[3], isTrue);
      expect(summary.segments[4], isTrue);
      // 10:30-14:30 (indices 5..12) are reserved -> false.
      for (var i = 5; i <= 12; i++) {
        expect(summary.segments[i], isFalse, reason: 'segment $i is reserved');
      }
      // 14:30-15:30 (indices 13, 14) are free -> true.
      expect(summary.segments[13], isTrue);
      expect(summary.segments[14], isTrue);
      // 15:30-19:30 (indices 15..22) are reserved -> false.
      for (var i = 15; i <= 22; i++) {
        expect(summary.segments[i], isFalse, reason: 'segment $i is reserved');
      }
      // 19:30-22:00 (indices 23..27) are free -> true.
      for (var i = 23; i <= 27; i++) {
        expect(summary.segments[i], isTrue, reason: 'segment $i is free');
      }

      // Booking validation checks
      expect(summary.isRangeBookable(8 * 60, 9 * 60), isFalse); // past
      expect(summary.isRangeBookable(9 * 60, 10 * 60), isTrue); // free
      expect(summary.isRangeBookable(10 * 60, 11 * 60), isFalse); // overlaps
      expect(summary.isRangeBookable(14 * 60 + 30, 14 * 60 + 45), isFalse); // < minReserveMinutes
      expect(summary.isRangeBookable(19 * 60 + 30, 22 * 60), isTrue); // 150m <= 240m
    });

    test('respects non-standard openStart/openEnd and marks endedToday after closing', () {
      final musicRoom = _room(
        deviceId: 11825730,
        name: '西馆高山音乐研讨间（中208）',
        minReserveMinutes: 30,
      );
      final live = _availability(
        deviceId: 11825730,
        deviceName: '西馆高山音乐研讨间（中208）',
        openStart: '08:30',
        openEnd: '12:30',
        minReserveMinutes: 30,
        reservations: [
          _slot('2026-12-19 09:30:00', '2026-12-19 12:30:00', status: 1027),
        ],
      );

      // At 08:30 Beijing time: 08:30-09:30 (60m >= 30m) is available.
      final atOpen = evaluateLibraryRoomAvailability(
        room: musicRoom,
        liveAvailability: live,
        isLoading: false,
        hasError: false,
        selectedDate: selectedToday,
        now: DateTime.utc(2026, 12, 19, 0, 30),
      );
      expect(atOpen.state, LibraryRoomSlotState.available);
      expect(atOpen.openStartLabel, '08:30');
      expect(atOpen.openEndLabel, '12:30');
      expect(atOpen.segments.length, 8);
      expect(atOpen.segments, [true, true, false, false, false, false, false, false]);

      // At 09:10 Beijing time: only 20m remains before 09:30 (< 30m min) -> full!
      final tooShortLeft = evaluateLibraryRoomAvailability(
        room: musicRoom,
        liveAvailability: live,
        isLoading: false,
        hasError: false,
        selectedDate: selectedToday,
        now: DateTime.utc(2026, 12, 19, 1, 10),
      );
      expect(tooShortLeft.state, LibraryRoomSlotState.full);
      expect(tooShortLeft.hasAvailable, isFalse);
      expect(tooShortLeft.segments.every((ok) => !ok), isTrue);

      // At 13:00 Beijing time: after 12:30 closing -> endedToday!
      final afterClose = evaluateLibraryRoomAvailability(
        room: musicRoom,
        liveAvailability: live,
        isLoading: false,
        hasError: false,
        selectedDate: selectedToday,
        now: DateTime.utc(2026, 12, 19, 5, 0),
      );
      expect(afterClose.state, LibraryRoomSlotState.endedToday);
      expect(afterClose.hasAvailable, isFalse);
    });

    test('blocks synthetic closed-gap slots (status: -1) and treats future dates as full day', () {
      final room = _room();
      final live = _availability(
        openStart: '08:30',
        openEnd: '17:00',
        minReserveMinutes: 30,
        reservations: [
          _slot('12:00', '14:00', status: -1, title: '闭馆时段'),
        ],
      );
      final tomorrow = DateTime(2026, 12, 20);
      final summary = evaluateLibraryRoomAvailability(
        room: room,
        liveAvailability: live,
        isLoading: false,
        hasError: false,
        selectedDate: tomorrow,
        now: DateTime.utc(2026, 12, 19, 15, 0), // 23:00 Beijing today
      );
      expect(summary.state, LibraryRoomSlotState.available);
      expect(summary.freeRanges, const [
        LibraryRoomTimeRange(8 * 60 + 30, 12 * 60),
        LibraryRoomTimeRange(14 * 60, 17 * 60),
      ]);
      expect(summary.isRangeBookable(12 * 60, 13 * 60), isFalse);
      expect(summary.isRangeBookable(14 * 60, 15 * 60), isTrue);
    });
  });
}
