import 'package:material_ui/material_ui.dart';
import 'package:intl/intl.dart';
import 'package:thudo/core/course_color.dart';
import 'package:thudo/data/campus_clock.dart';
import 'package:thudo/data/overview_repository.dart' show OverviewReader;
import 'package:thudo/features/overview/overview_data.dart' as ui;
import 'package:thukit/core.dart' show ThuKitException;
import 'package:thukit/overview.dart' as sdk;
import 'package:thukit/read.dart' as provenance;

typedef ThuKitOverviewRead =
    Future<sdk.ReadResult<sdk.DailyOverview>> Function({
      required String date,
      required sdk.ReadPolicy policy,
    });

/// Display-only adapter for ThuKit's account-bound Rust overview.
/// It is activated when the App's production route switches to one SDK Client.
class ThuKitOverviewRepository implements OverviewReader {
  const ThuKitOverviewRepository({required this.read, this.clock});

  final ThuKitOverviewRead read;
  final DateTime Function()? clock;

  DateTime get _now => clock?.call() ?? DateTime.now();

  @override
  Future<ui.OverviewData?> loadCached() async {
    final date = campusDate(_now);
    try {
      return _map(
        await read(date: date, policy: sdk.ReadPolicy.cacheOnly),
        date,
      );
    } on ThuKitException catch (error) {
      if (error.service == 'overview' && error.code == 'cache_miss') {
        return null;
      }
      rethrow;
    }
  }

  @override
  Future<ui.OverviewData> load() async {
    final date = campusDate(_now);
    return _map(
      await read(date: date, policy: sdk.ReadPolicy.preferFreshCache),
      date,
    );
  }

  @override
  Future<ui.OverviewData> refresh() async {
    final date = campusDate(_now);
    return _map(await read(date: date, policy: sdk.ReadPolicy.refresh), date);
  }

  ui.OverviewData _map(
    sdk.ReadResult<sdk.DailyOverview> result,
    String requestedDate,
  ) {
    final value = result.data;
    final metadata = result.metadata;
    if (value.date != requestedDate) {
      throw StateError('概览日期与本次请求不一致');
    }
    final source = switch (metadata.source) {
      provenance.ReadSource.live => ui.OverviewSource.live,
      provenance.ReadSource.memoryCache ||
      provenance.ReadSource.clientCache ||
      provenance.ReadSource.persistentCache => ui.OverviewSource.cache,
      provenance.ReadSource.unknown => throw StateError('概览数据来源未确认'),
    };
    final freshness = switch (metadata.freshness) {
      provenance.CacheFreshness.stale => ui.OverviewFreshness.stale,
      provenance.CacheFreshness.fresh ||
      provenance.CacheFreshness.notApplicable => ui.OverviewFreshness.ready,
      provenance.CacheFreshness.unknown => throw StateError('概览数据新鲜度未确认'),
    };
    if (source == ui.OverviewSource.live &&
        metadata.freshness != provenance.CacheFreshness.notApplicable) {
      throw StateError('实时概览数据新鲜度未确认');
    }
    if (source == ui.OverviewSource.cache &&
        metadata.freshness == provenance.CacheFreshness.notApplicable) {
      throw StateError('缓存概览数据新鲜度未确认');
    }
    if (metadata.coverage != provenance.ReadCoverage.complete &&
        !value.sectionFailures.any) {
      throw StateError('概览部分数据的分区状态未确认');
    }
    final failures = value.sectionFailures;
    const sectionUnavailable = '请稍后再试';
    final courses = value.todaySchedule
        .where(
          (event) =>
              event.kind == sdk.OverviewScheduleKind.course ||
              event.kind == sdk.OverviewScheduleKind.exam ||
              event.kind == sdk.OverviewScheduleKind.event,
        )
        .map(_course)
        .toList(growable: false);
    return ui.OverviewData(
      generatedAt: metadata.observedAt,
      date: value.date,
      pendingTodoCount: value.pendingTodoCount,
      greeting: switch (campusWallTime(_now).hour) {
        < 6 => '夜深了，同学',
        < 12 => '早上好，同学',
        < 18 => '下午好，同学',
        _ => '晚上好，同学',
      },
      semesterLabel: value.semester == null ? '校园生活 · 今日' : value.semester!,
      source: source,
      freshness: freshness,
      courses: courses,
      todos: value.upcomingTodos
          .map(
            (item) => ui.TodoItem(
              title: item.title,
              dueLabel: item.dueAtUtc == null
                  ? '未设置截止时间'
                  : campusDeadlineLabel(item.dueAtUtc!, _now),
              dueAtUtc: item.dueAtUtc,
            ),
          )
          .toList(growable: false),
      nextSchedule: _resolveNextSchedule(
        courses,
        value.nextSchedule == null ||
                (value.nextSchedule!.kind != sdk.OverviewScheduleKind.course &&
                    value.nextSchedule!.kind != sdk.OverviewScheduleKind.exam &&
                    value.nextSchedule!.kind != sdk.OverviewScheduleKind.event)
            ? null
            : _course(value.nextSchedule!),
      ),
      sectionErrors: ui.OverviewSectionErrors(
        courses: failures.courses ? sectionUnavailable : null,
        schedule: failures.schedule ? sectionUnavailable : null,
        todos: failures.todos ? sectionUnavailable : null,
        services: failures.services ? sectionUnavailable : null,
        updates: failures.updates ? sectionUnavailable : null,
      ),
    );
  }

  ui.Course? _resolveNextSchedule(
    List<ui.Course> schedule,
    ui.Course? rawNext,
  ) {
    final nowWall = campusWallTime(_now);
    if (rawNext != null &&
        (rawNext.endsAt == null || rawNext.endsAt!.isAfter(nowWall))) {
      return rawNext;
    }
    final upcoming = ui.upcomingCourses(schedule, now: _now);
    return upcoming.isEmpty ? null : upcoming.first;
  }

  ui.Course _course(sdk.OverviewSchedule event) {
    final start = campusWallTime(event.startsAtUtc);
    final end = event.endsAtUtc == null
        ? null
        : campusWallTime(event.endsAtUtc!);
    final now = campusWallTime(_now);
    final isExam =
        event.kind == sdk.OverviewScheduleKind.exam ||
        isExamScheduleEvent(kind: event.kind.name, title: event.title);
    return ui.Course(
      startTime: DateFormat('HH:mm').format(start),
      endTime: end == null
          ? '待确认'
          : '${DateUtils.isSameDay(start, end) ? '' : '${end.month}/${end.day} '}${DateFormat('HH:mm').format(end)}',
      title: event.title,
      location: event.location ?? '待确认地点',
      accent: isExam
          ? const Color(0xFFC62828)
          : _courseAccents[event.title.runes.fold<int>(
                  0,
                  (sum, rune) => sum + rune,
                ) %
                _courseAccents.length],
      isCurrent: end != null && !now.isBefore(start) && now.isBefore(end),
      isExam: isExam,
      endsAt: end,
    );
  }

  static const _courseAccents = [
    Color(0xFF2D8D72),
    Color(0xFF3C6EA8),
    Color(0xFFB77724),
    Color(0xFF7164A6),
  ];
}
