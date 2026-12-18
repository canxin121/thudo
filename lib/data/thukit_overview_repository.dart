import 'package:material_ui/material_ui.dart';
import 'package:intl/intl.dart';
import 'package:thudo/core/course_color.dart';
import 'package:thudo/data/campus_clock.dart';
import 'package:thudo/data/overview_repository.dart'
    show
        OverviewReadMeta,
        OverviewReader,
        attachOverviewReadMeta,
        overviewSectionFailureMessage;
import 'package:thudo/data/thukit_failure.dart';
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
        await ThuKitFailure.guard(
          () => read(date: date, policy: sdk.ReadPolicy.cacheOnly),
          notifyAuthObserver: false,
        ),
        date,
      );
    } on ThuKitFailure catch (error) {
      if (error.service == 'overview' && error.isCacheMiss) {
        return null;
      }
      rethrow;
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
      await ThuKitFailure.guard(
        () => read(date: date, policy: sdk.ReadPolicy.preferFreshCache),
      ),
      date,
    );
  }

  @override
  Future<ui.OverviewData> refresh() async {
    final date = campusDate(_now);
    return _map(
      await ThuKitFailure.guard(
        () => read(date: date, policy: sdk.ReadPolicy.refresh),
      ),
      date,
    );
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
    if (metadata.coverage == provenance.ReadCoverage.unknown ||
        (metadata.coverage != provenance.ReadCoverage.complete &&
            !value.sectionFailures.any)) {
      throw StateError('概览部分数据的分区状态未确认');
    }
    if (value.courseCount < 0 || value.completedTodoCount < 0) {
      throw StateError('概览统计数据无效');
    }
    final failures = value.sectionFailures;
    final refreshFailureCode = metadata.refreshFailureCode?.trim();
    final refreshError =
        refreshFailureCode != null && refreshFailureCode.isNotEmpty
            ? thuKitErrorMessage(
                ThuKitFailure(service: 'overview', code: refreshFailureCode),
              )
            : null;
    final courses = value.todaySchedule
        .where(
          (event) =>
              event.kind == sdk.OverviewScheduleKind.course ||
              event.kind == sdk.OverviewScheduleKind.exam ||
              event.kind == sdk.OverviewScheduleKind.event,
        )
        .map(_course)
        .toList(growable: false);
    final data = ui.OverviewData(
      generatedAt: metadata.observedAt,
      date: value.date,
      refreshError: refreshError,
      pendingTodoCount: value.pendingTodoCount,
      greeting: switch (campusWallTime(_now).hour) {
        < 6 => '夜深了，同学',
        < 12 => '早上好，同学',
        < 18 => '下午好，同学',
        _ => '晚上好，同学',
      },
      semesterLabel: value.semester == null
          ? '校园生活 · 今日'
          : _semesterLabel(value.semester!),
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
        courses: failures.courses
            ? overviewSectionFailureMessage(
                service: 'learn',
                code: refreshFailureCode,
                coverage: metadata.coverage,
              )
            : null,
        schedule: failures.schedule
            ? overviewSectionFailureMessage(
                service: 'registrar',
                code: refreshFailureCode,
                coverage: metadata.coverage,
              )
            : null,
        todos: failures.todos
            ? overviewSectionFailureMessage(
                service: 'learn',
                code: refreshFailureCode,
                coverage: metadata.coverage,
              )
            : null,
        services: failures.services
            ? overviewSectionFailureMessage(
                service: 'service_hall',
                code: refreshFailureCode,
                coverage: metadata.coverage,
              )
            : null,
        updates: failures.updates
            ? overviewSectionFailureMessage(
                service: 'news',
                code: refreshFailureCode,
                coverage: metadata.coverage,
              )
            : null,
      ),
    );
    attachOverviewReadMeta(
      data,
      OverviewReadMeta(
        courseCount: value.courseCount,
        completedTodoCount: value.completedTodoCount,
        coverage: metadata.coverage,
        refreshFailureCode:
            refreshFailureCode != null && refreshFailureCode.isNotEmpty
                ? refreshFailureCode
                : null,
      ),
    );
    return data;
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
          : courseAccentColor(title: event.title),
      isCurrent: end != null && !now.isBefore(start) && now.isBefore(end),
      isExam: isExam,
      endsAt: end,
    );
  }

  String _semesterLabel(String semester) {
    final parts = semester.split('-');
    if (parts.length != 2) {
      return semester;
    }
    final season = switch (parts[1]) {
      'spring' => '春季学期',
      'fall' => '秋季学期',
      _ => parts[1],
    };
    return '${parts[0]} · $season';
  }
}
