import 'package:material_ui/material_ui.dart';

import '../../data/campus_clock.dart';

/// The only sources that may be rendered as data are live Rust responses and
/// Rust-owned stale cache responses.  `unknown` is reserved for an unavailable
/// shell state and must never be treated as an empty successful overview.
enum OverviewSource { live, cache, unknown }

enum OverviewFreshness { ready, stale }

class OverviewSectionErrors {
  const OverviewSectionErrors({
    this.courses,
    this.schedule,
    this.todos,
    this.services,
    this.updates,
  });

  final String? courses;
  final String? schedule;
  final String? todos;
  final String? services;
  final String? updates;
}

class Course {
  const Course({
    required this.startTime,
    required this.endTime,
    required this.title,
    required this.location,
    required this.accent,
    this.isCurrent = false,
    this.isExam = false,
    this.courseId,
    this.description,
    this.endsAt,
  });

  final String startTime;
  final String endTime;
  final String title;
  final String location;
  final Color accent;
  final bool isCurrent;
  final bool isExam;
  final String? courseId;
  final String? description;

  /// Campus wall-clock end taken from the same payload that produced
  /// [endTime].  It stays `null` when the runtime did not confirm the end, so
  /// the UI never guesses that a course is over.
  final DateTime? endsAt;
}

/// The courses a "today" card may still show: the one running now and the ones
/// that have not started yet.  A course whose end the payload never confirmed
/// stays visible instead of being silently dropped, and the payload order is
/// preserved.
List<Course> upcomingCourses(List<Course> courses, {DateTime? now}) {
  final reference = campusWallTime(now ?? DateTime.now());
  return [
    for (final course in courses)
      if (course.endsAt == null || course.endsAt!.isAfter(reference)) course,
  ];
}

int? _parseCourseStartMinutes(String raw) {
  final match = RegExp(r'^(\d{1,2}):(\d{2})$').firstMatch(raw.trim());
  if (match == null) return null;
  final h = int.tryParse(match.group(1)!);
  final m = int.tryParse(match.group(2)!);
  if (h == null || m == null || h < 0 || h > 23 || m < 0 || m > 59) {
    return null;
  }
  return h * 60 + m;
}

/// Whether [course] is currently in progress at [referenceWallTime] (campus
/// UTC+8 wall clock).
///
/// Honors a confirmed [Course.isCurrent] flag when the course has not already
/// ended, and dynamically upgrades to `true` when wall-clock time advances into
/// `[startTime, endsAt)` on the same campus day (for example, when cached
/// overview data was loaded before the class began).
bool isCourseOngoingAt(Course course, DateTime referenceWallTime) {
  final endsAt = course.endsAt;
  if (endsAt != null && !endsAt.isAfter(referenceWallTime)) {
    return false;
  }
  if (course.isCurrent) {
    return true;
  }
  if (endsAt == null) {
    return false;
  }
  if (endsAt.year != referenceWallTime.year ||
      endsAt.month != referenceWallTime.month ||
      endsAt.day != referenceWallTime.day) {
    return false;
  }
  final startMin = _parseCourseStartMinutes(course.startTime);
  if (startMin == null) return false;
  final startAt = DateTime.utc(
    endsAt.year,
    endsAt.month,
    endsAt.day,
    startMin ~/ 60,
    startMin % 60,
  );
  return !referenceWallTime.isBefore(startAt) &&
      referenceWallTime.isBefore(endsAt);
}

class TodoItem {
  const TodoItem({
    required this.title,
    required this.dueLabel,
    this.dueAtUtc,
    this.description,
    this.isCompleted = false,
  });

  final String title;
  final String dueLabel;
  final DateTime? dueAtUtc;
  final String? description;
  final bool isCompleted;
}

/// Whether an incomplete [TodoItem] has a confirmed UTC deadline strictly before
/// [now].  Completed items and items without a confirmed deadline are never
/// considered overdue.
bool isTodoOverdue(TodoItem item, {DateTime? now}) {
  if (item.isCompleted || item.dueAtUtc == null) {
    return false;
  }
  final referenceUtc = (now ?? DateTime.now()).toUtc();
  return item.dueAtUtc!.isBefore(referenceUtc);
}

/// Partitions incomplete [todos] into `upcoming` (unexpired or undated) and
/// `overdue` buckets.
///
/// - `upcoming`: incomplete items whose deadline is null or at/after [now],
///   sorted with dated items first (`dueAtUtc` ascending, soonest deadline
///   first), followed by undated items preserving relative order.
/// - `overdue`: incomplete items whose deadline is strictly before [now],
///   sorted by `dueAtUtc` descending (most recently expired first).
({List<TodoItem> upcoming, List<TodoItem> overdue}) partitionTodos(
  List<TodoItem> todos, {
  DateTime? now,
}) {
  final referenceUtc = (now ?? DateTime.now()).toUtc();
  final datedUpcoming = <({int index, TodoItem item})>[];
  final undatedUpcoming = <TodoItem>[];
  final overdueIndexed = <({int index, TodoItem item})>[];

  for (var i = 0; i < todos.length; i++) {
    final item = todos[i];
    if (item.isCompleted) {
      continue;
    }
    final due = item.dueAtUtc;
    if (due == null) {
      undatedUpcoming.add(item);
    } else if (due.isBefore(referenceUtc)) {
      overdueIndexed.add((index: i, item: item));
    } else {
      datedUpcoming.add((index: i, item: item));
    }
  }

  datedUpcoming.sort((a, b) {
    final cmp = a.item.dueAtUtc!.compareTo(b.item.dueAtUtc!);
    return cmp != 0 ? cmp : a.index.compareTo(b.index);
  });
  overdueIndexed.sort((a, b) {
    final cmp = b.item.dueAtUtc!.compareTo(a.item.dueAtUtc!);
    return cmp != 0 ? cmp : a.index.compareTo(b.index);
  });

  return (
    upcoming: [
      for (final entry in datedUpcoming) entry.item,
      ...undatedUpcoming,
    ],
    overdue: [for (final entry in overdueIndexed) entry.item],
  );
}

class OverviewData {
  const OverviewData({
    this.isLoading = false,
    this.isRefreshing = false,
    this.refreshError,
    this.generatedAt,
    this.date,
    this.pendingTodoCount,
    this.nextSchedule,
    this.greeting = '早上好，同学',
    this.semesterLabel = '校园生活 · 今日',
    this.currentWeek,
    this.weekCount,
    this.source = OverviewSource.unknown,
    this.freshness = OverviewFreshness.ready,
    this.courses = const [],
    this.tomorrowCourses = const [],
    this.todos = const [],
    this.sectionErrors = const OverviewSectionErrors(),
  });

  const OverviewData.loading() : this(isLoading: true);

  final bool isLoading;
  final bool isRefreshing;
  final String? refreshError;
  final DateTime? generatedAt;
  final String? date;
  final int? pendingTodoCount;
  final Course? nextSchedule;
  final String greeting;
  final String semesterLabel;
  final int? currentWeek;
  final int? weekCount;
  final OverviewSource source;
  final OverviewFreshness freshness;
  final List<Course> courses;
  final List<Course> tomorrowCourses;
  final List<TodoItem> todos;
  final OverviewSectionErrors sectionErrors;

  OverviewData withRefresh({required bool refreshing, String? error}) =>
      OverviewData(
        isLoading: isLoading,
        isRefreshing: refreshing,
        refreshError: error,
        generatedAt: generatedAt,
        date: date,
        pendingTodoCount: pendingTodoCount,
        nextSchedule: nextSchedule,
        greeting: greeting,
        semesterLabel: semesterLabel,
        source: source,
        freshness: freshness,
        currentWeek: currentWeek,
        weekCount: weekCount,
        courses: courses,
        tomorrowCourses: tomorrowCourses,
        todos: todos,
        sectionErrors: sectionErrors,
      );

  OverviewData withTomorrowCourses(List<Course> tomorrowCourses) =>
      withCachedScheduleOverlay(tomorrowCourses: tomorrowCourses);

  OverviewData withCachedScheduleOverlay({
    List<Course>? courses,
    List<Course>? tomorrowCourses,
    Course? nextSchedule,
    bool replaceNextSchedule = false,
    int? currentWeek,
    int? weekCount,
  }) => OverviewData(
    isLoading: isLoading,
    isRefreshing: isRefreshing,
    refreshError: refreshError,
    generatedAt: generatedAt,
    date: date,
    pendingTodoCount: pendingTodoCount,
    nextSchedule: replaceNextSchedule ? nextSchedule : this.nextSchedule,
    greeting: greeting,
    semesterLabel: semesterLabel,
    source: source,
    freshness: freshness,
    currentWeek: currentWeek ?? this.currentWeek,
    weekCount: weekCount ?? this.weekCount,
    courses: courses == null
        ? this.courses
        : List<Course>.unmodifiable(courses),
    tomorrowCourses: tomorrowCourses == null
        ? this.tomorrowCourses
        : List<Course>.unmodifiable(tomorrowCourses),
    todos: todos,
    sectionErrors: sectionErrors,
  );
}
