import 'dart:math' as math;

import 'package:flutter/widgets.dart' show TextScaler;
import 'package:thudo/src/rust/api/campus.dart' as campus_api;
import '../../data/campus_clock.dart';

/// The Registrar period boundaries used by the reference schedule view.
///
/// A course is positioned by its wall-clock time inside these rows.  The row
/// heights are intentionally independent from the real duration: short
/// breaks remain visible, while the minute interpolation keeps a course that
/// starts late or ends early in the right place.
class SchedulePeriodDefinition {
  const SchedulePeriodDefinition({
    required this.number,
    required this.beginMinute,
    required this.endMinute,
  });

  final int number;
  final int beginMinute;
  final int endMinute;
}

const schedulePeriods = <SchedulePeriodDefinition>[
  SchedulePeriodDefinition(number: 1, beginMinute: 480, endMinute: 525),
  SchedulePeriodDefinition(number: 2, beginMinute: 530, endMinute: 575),
  SchedulePeriodDefinition(number: 3, beginMinute: 590, endMinute: 635),
  SchedulePeriodDefinition(number: 4, beginMinute: 640, endMinute: 685),
  SchedulePeriodDefinition(number: 5, beginMinute: 690, endMinute: 735),
  SchedulePeriodDefinition(number: 6, beginMinute: 810, endMinute: 855),
  SchedulePeriodDefinition(number: 7, beginMinute: 860, endMinute: 905),
  SchedulePeriodDefinition(number: 8, beginMinute: 920, endMinute: 965),
  SchedulePeriodDefinition(number: 9, beginMinute: 970, endMinute: 1015),
  SchedulePeriodDefinition(number: 10, beginMinute: 1025, endMinute: 1070),
  SchedulePeriodDefinition(number: 11, beginMinute: 1075, endMinute: 1120),
  SchedulePeriodDefinition(number: 12, beginMinute: 1160, endMinute: 1205),
  SchedulePeriodDefinition(number: 13, beginMinute: 1210, endMinute: 1255),
  SchedulePeriodDefinition(number: 14, beginMinute: 1260, endMinute: 1305),
];

enum ScheduleTimelineKind { early, period, gap, late }

/// Natural height of one period row, used when the viewport can fit the whole
/// day. A shorter viewport scales every row down together instead of showing
/// the same oversized rows behind a vertical scroll.
const schedulePeriodHeight = 64.0;

/// A fitted board never shrinks a period row below this fraction of its
/// natural height, so the day still reads as a timetable rather than a
/// compressed list of numbers. A shorter viewport keeps the vertical scroll.
const scheduleMinimumPeriodRatio = 0.42;

/// The type of the time axis, derived from the fitted period-row height so a
/// shortened row keeps its labels inside it. Sizes are unscaled font sizes;
/// the ambient text scale applies on top through [Text], so line heights are
/// measured with the same [TextScaler].
class ScheduleAxisType {
  const ScheduleAxisType({
    required this.numberSize,
    required this.timeSize,
    required this.padding,
  });

  factory ScheduleAxisType.forPeriodHeight(
    double periodHeight, {
    required double maxNumberSize,
    required double maxTimeSize,
  }) => ScheduleAxisType(
    numberSize: (periodHeight * 0.22).clamp(9.0, maxNumberSize),
    timeSize: (periodHeight * 0.17).clamp(7.0, maxTimeSize),
    padding: (periodHeight * 0.1).clamp(3.0, 7.0),
  );

  /// The period number.
  final double numberSize;

  /// A time in the axis; the end time reuses it at a lower opacity.
  final double timeSize;

  /// Space above the period number inside its row.
  final double padding;

  /// Whether a period row of [rowHeight] still has room for the start time.
  bool showsStart(double rowHeight, TextScaler scaler) =>
      rowHeight >= scheduleAxisRowHeight(this, scaler, timeLines: 1);

  /// Whether it still has room for the end time as well.
  bool showsEnd(double rowHeight, TextScaler scaler) =>
      rowHeight >= scheduleAxisRowHeight(this, scaler, timeLines: 2);
}

/// The height a period row needs for its number plus [timeLines] time lines.
/// This is the same sum the axis layout uses, so a fitted row that passes it
/// keeps its labels inside the row.
double scheduleAxisRowHeight(
  ScheduleAxisType axis,
  TextScaler scaler, {
  int timeLines = 0,
}) =>
    axis.padding +
    scaler.scale(axis.numberSize) * 1.2 +
    (timeLines == 0 ? 0 : 2 + scaler.scale(axis.timeSize) * 1.2 * timeLines);

/// The shortest period row a fitted board may use: the taller of
/// [scheduleMinimumPeriodRatio] of the natural row and the height the period
/// number needs at the smallest type. Start and end times are not part of the
/// floor, because [ScheduleAxisType.showsStart] already drops them from a row
/// that cannot hold them.
double scheduleMinimumPeriodHeight(
  TextScaler scaler, {
  required double naturalPeriodHeight,
}) {
  final smallestAxis = ScheduleAxisType.forPeriodHeight(
    naturalPeriodHeight,
    maxNumberSize: 9,
    maxTimeSize: 7,
  );
  return math.max(
    naturalPeriodHeight * scheduleMinimumPeriodRatio,
    scheduleAxisRowHeight(smallestAxis, scaler),
  );
}

class ScheduleTimelineRow {
  const ScheduleTimelineRow({
    required this.kind,
    required this.beginMinute,
    required this.endMinute,
    required this.top,
    required this.height,
    this.period,
    this.label,
  });

  final ScheduleTimelineKind kind;
  final int beginMinute;
  final int endMinute;
  final double top;
  final double height;
  final int? period;
  final String? label;
}

class ScheduleBoardLayout {
  const ScheduleBoardLayout({required this.rows, required this.height});

  final List<ScheduleTimelineRow> rows;
  final double height;

  /// The height of one period row, after any fitting. Zero when the board has
  /// no period rows, which only an empty or malformed layout produces.
  double get periodRowHeight {
    for (final row in rows) {
      if (row.kind == ScheduleTimelineKind.period) return row.height;
    }
    return 0;
  }

  /// Converts a campus wall-clock minute into the vertical coordinate used by
  /// both the time axis and course cards.
  double offsetForMinute(int minute) {
    if (rows.isEmpty) return 0;
    if (minute <= rows.first.beginMinute) return rows.first.top;
    for (final row in rows) {
      if (minute <= row.endMinute) {
        final duration = row.endMinute - row.beginMinute;
        if (duration <= 0 || row.height <= 0) return row.top;
        final fraction = ((minute - row.beginMinute) / duration).clamp(
          0.0,
          1.0,
        );
        return row.top + row.height * fraction;
      }
    }
    final last = rows.last;
    return last.top + last.height;
  }

  /// The same rows and minute mapping at a different vertical scale. Every row
  /// shrinks by the same factor, so positions stay proportional and the fitted
  /// board height is exactly [height] times the factor.
  ScheduleBoardLayout scaled(double factor) {
    if (factor == 1) return this;
    final scaledRows = <ScheduleTimelineRow>[];
    var top = 0.0;
    for (final row in rows) {
      final height = row.height * factor;
      scaledRows.add(
        ScheduleTimelineRow(
          kind: row.kind,
          beginMinute: row.beginMinute,
          endMinute: row.endMinute,
          top: top,
          height: height,
          period: row.period,
          label: row.label,
        ),
      );
      top += height;
    }
    return ScheduleBoardLayout(
      rows: List.unmodifiable(scaledRows),
      height: top,
    );
  }
}

/// Chooses how far a board must shrink to fit [availableHeight].
///
/// A board that already fits keeps its natural size. A shorter viewport scales
/// every row equally but never below [minimumPeriodHeight], so the time axis
/// still labels every period; past that point the caller keeps the vertical
/// scroll instead of collapsing the timeline.
double fitScheduleBoardScale(
  ScheduleBoardLayout layout,
  double availableHeight, {
  required double periodHeight,
  required double minimumPeriodHeight,
}) {
  if (layout.height <= 0 || !availableHeight.isFinite) return 1;
  if (layout.height <= availableHeight) return 1;
  final minimumScale = periodHeight <= 0
      ? 1.0
      : (minimumPeriodHeight / periodHeight).clamp(0.0, 1.0);
  if (availableHeight <= 0) return minimumScale;
  return math.max(minimumScale, availableHeight / layout.height);
}

class PlacedScheduleEvent {
  const PlacedScheduleEvent({
    required this.event,
    required this.top,
    required this.height,
    required this.startMinute,
    required this.endMinute,
    required this.lane,
    required this.laneCount,
  });

  final campus_api.CampusScheduleDto event;
  final double top;
  final double height;
  final int startMinute;
  final int endMinute;
  final int lane;
  final int laneCount;
}

ScheduleBoardLayout buildScheduleBoardLayout({
  int firstMinute = 420,
  double periodHeight = 64,
  double minGapHeight = 8,
  double lunchGapHeight = 28,
  double eveningGapHeight = 20,
  double earlyHeight = 36,
  double lateHeight = 48,
}) {
  final rows = <ScheduleTimelineRow>[];
  var top = 0.0;

  void addRow({
    required ScheduleTimelineKind kind,
    required int beginMinute,
    required int endMinute,
    required double height,
    int? period,
    String? label,
  }) {
    rows.add(
      ScheduleTimelineRow(
        kind: kind,
        beginMinute: beginMinute,
        endMinute: endMinute,
        top: top,
        height: height,
        period: period,
        label: label,
      ),
    );
    top += height;
  }

  addRow(
    kind: ScheduleTimelineKind.early,
    beginMinute: firstMinute.clamp(0, 479),
    endMinute: schedulePeriods.first.beginMinute,
    height: earlyHeight,
  );

  for (var index = 0; index < schedulePeriods.length; index++) {
    final period = schedulePeriods[index];
    addRow(
      kind: ScheduleTimelineKind.period,
      beginMinute: period.beginMinute,
      endMinute: period.endMinute,
      height: periodHeight,
      period: period.number,
    );

    final nextBegin = index + 1 < schedulePeriods.length
        ? schedulePeriods[index + 1].beginMinute
        : 1440;
    if (period.endMinute >= nextBegin) continue;

    final height =
        (period.endMinute == 735
                ? lunchGapHeight
                : period.endMinute == 1120
                ? eveningGapHeight
                : math.max(
                    minGapHeight,
                    math.min(16, (nextBegin - period.endMinute) / 2),
                  ))
            .toDouble();
    final label = period.endMinute == 735
        ? '午间'
        : period.endMinute == 1120
        ? '晚间'
        : null;
    addRow(
      kind: index + 1 == schedulePeriods.length
          ? ScheduleTimelineKind.late
          : ScheduleTimelineKind.gap,
      beginMinute: period.endMinute,
      endMinute: nextBegin,
      height: height,
      label: label,
    );
  }

  // The last iteration above creates the 14th-period-to-midnight row.  Keep
  // its visual role explicit so the axis can distinguish it from a normal
  // inter-period break.
  final lastIndex = rows.lastIndexWhere(
    (row) =>
        row.beginMinute == schedulePeriods.last.endMinute &&
        row.endMinute == 1440,
  );
  if (lastIndex >= 0) {
    final previous = rows[lastIndex];
    rows[lastIndex] = ScheduleTimelineRow(
      kind: ScheduleTimelineKind.late,
      beginMinute: previous.beginMinute,
      endMinute: previous.endMinute,
      top: previous.top,
      height: lateHeight,
      label: '晚间',
    );
    top += lateHeight - previous.height;
  }

  return ScheduleBoardLayout(rows: List.unmodifiable(rows), height: top);
}

List<PlacedScheduleEvent> placeScheduleEvents(
  ScheduleBoardLayout layout,
  List<campus_api.CampusScheduleDto> events, {
  double minimumEventHeight = 30,
  DateTime? day,
}) {
  final intervals = <_ScheduleInterval>[];
  for (var index = 0; index < events.length; index++) {
    final event = events[index];
    if (event.allDay) continue;
    final start = campusWallDateTime(event.startsAt);
    final end = event.endsAt == null ? null : campusWallDateTime(event.endsAt!);
    if (start == null || end == null || !end.isAfter(start)) continue;
    final viewedDay = day ?? start;
    final midnight = DateTime.utc(
      viewedDay.year,
      viewedDay.month,
      viewedDay.day,
    );
    final nextDay = midnight.add(const Duration(days: 1));
    if (!start.isBefore(nextDay) || !end.isAfter(midnight)) continue;
    var startMinute = start.difference(midnight).inMinutes.clamp(0, 1440);
    var endMinute = end.difference(midnight).inMinutes.clamp(0, 1440);
    startMinute = startMinute.clamp(
      layout.rows.first.beginMinute,
      layout.rows.last.endMinute,
    );
    endMinute = endMinute.clamp(
      layout.rows.first.beginMinute,
      layout.rows.last.endMinute,
    );
    if (endMinute <= startMinute) continue;
    intervals.add(
      _ScheduleInterval(
        event: event,
        startMinute: startMinute,
        endMinute: endMinute,
        index: index,
      ),
    );
  }

  intervals.sort((left, right) {
    final start = left.startMinute.compareTo(right.startMinute);
    if (start != 0) return start;
    final end = left.endMinute.compareTo(right.endMinute);
    return end != 0 ? end : left.index.compareTo(right.index);
  });

  final placed = <PlacedScheduleEvent>[];
  var groupStart = 0;
  while (groupStart < intervals.length) {
    var groupEnd = groupStart + 1;
    var latestEnd = intervals[groupStart].endMinute;
    while (groupEnd < intervals.length &&
        intervals[groupEnd].startMinute < latestEnd) {
      latestEnd = math.max(latestEnd, intervals[groupEnd].endMinute);
      groupEnd++;
    }

    final laneEnds = <int>[];
    final lanes = <_ScheduleInterval, int>{};
    for (var index = groupStart; index < groupEnd; index++) {
      final interval = intervals[index];
      var lane = 0;
      while (lane < laneEnds.length && laneEnds[lane] > interval.startMinute) {
        lane++;
      }
      if (lane == laneEnds.length) laneEnds.add(interval.endMinute);
      laneEnds[lane] = interval.endMinute;
      lanes[interval] = lane;
    }

    final laneCount = math.max(1, laneEnds.length);
    for (var index = groupStart; index < groupEnd; index++) {
      final interval = intervals[index];
      final top = layout.offsetForMinute(interval.startMinute);
      final bottom = layout.offsetForMinute(interval.endMinute);
      placed.add(
        PlacedScheduleEvent(
          event: interval.event,
          top: top,
          height: math.max(minimumEventHeight, bottom - top),
          startMinute: interval.startMinute,
          endMinute: interval.endMinute,
          lane: lanes[interval]!,
          laneCount: laneCount,
        ),
      );
    }
    groupStart = groupEnd;
  }

  placed.sort((left, right) => left.top.compareTo(right.top));
  return List.unmodifiable(placed);
}

DateTime? campusWallDate(String value) {
  final date =
      parseCampusCalendarDate(value) ?? parseCampusWallTimestamp(value);
  return date == null ? null : DateTime.utc(date.year, date.month, date.day);
}

DateTime? campusWallDateTime(String value) => parseCampusWallTimestamp(value);

bool scheduleEventOverlapsDay(
  campus_api.CampusScheduleDto event,
  DateTime day,
) {
  final start = campusWallDateTime(event.startsAt);
  final end = event.endsAt == null ? null : campusWallDateTime(event.endsAt!);
  if (start == null || end == null || !end.isAfter(start)) return false;
  final midnight = DateTime.utc(day.year, day.month, day.day);
  return start.isBefore(midnight.add(const Duration(days: 1))) &&
      end.isAfter(midnight);
}

/// Row-major miniature: five time bands by all seven days. Date overlap uses
/// the same campus wall clock as the main board, including multi-day events.
List<bool> scheduleWeekOccupancy(
  List<campus_api.CampusScheduleDto> events,
  DateTime weekStart,
) {
  const bands = [0, 590, 810, 920, 1160, 1440];
  return [
    for (var row = 0; row < 5; row++)
      for (var day = 0; day < 7; day++)
        events.any((event) {
          final start = campusWallDateTime(event.startsAt);
          final end = event.endsAt == null
              ? null
              : campusWallDateTime(event.endsAt!);
          final midnight = weekStart.add(Duration(days: day));
          return start != null &&
              end != null &&
              end.isAfter(start) &&
              start.isBefore(midnight.add(Duration(minutes: bands[row + 1]))) &&
              end.isAfter(midnight.add(Duration(minutes: bands[row])));
        }),
  ];
}

class _ScheduleInterval {
  const _ScheduleInterval({
    required this.event,
    required this.startMinute,
    required this.endMinute,
    required this.index,
  });

  final campus_api.CampusScheduleDto event;
  final int startMinute;
  final int endMinute;
  final int index;
}
