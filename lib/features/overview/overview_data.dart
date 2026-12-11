import 'package:flutter/material.dart';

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
    this.endsAt,
  });

  final String startTime;
  final String endTime;
  final String title;
  final String location;
  final Color accent;
  final bool isCurrent;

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
    this.source = OverviewSource.unknown,
    this.freshness = OverviewFreshness.ready,
    this.courses = const [],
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
  final OverviewSource source;
  final OverviewFreshness freshness;
  final List<Course> courses;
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
        courses: courses,
        todos: todos,
        sectionErrors: sectionErrors,
      );
}
