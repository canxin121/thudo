import 'package:material_ui/material_ui.dart';
import 'package:intl/intl.dart';
import 'package:thudo/core/course_color.dart';
import 'package:thudo/features/overview/overview_data.dart';
import 'package:thudo/src/rust/api/campus.dart' as campus_api;
import 'package:thudo/src/rust/api/schedule.dart' as schedule_api;
import 'campus_clock.dart';

typedef CampusOverviewLoader =
    Future<campus_api.CampusOverviewFacadeDto> Function({required String date});

class OverviewRepositoryException implements Exception {
  const OverviewRepositoryException(this.reason);

  final OverviewRepositoryFailure reason;

  @override
  String toString() => 'OverviewRepositoryException($reason)';
}

enum OverviewRepositoryFailure {
  loaderNotConfigured,
  sourceError,
  missingOverview,
  invalidSource,
  invalidStatus,
  invalidPayload,
  dateMismatch,
}

/// Whether a schedule record [kind] represents a timetabled class, exam, or
/// calendar event that should appear in the homepage course card.
///
/// Tsinghua's registrar calendar emits regular classes as `'event'` in raw
/// disk caches (`overview-v1` / `registrar-semester-schedule-v1`) before
/// `schedule_editor::overlay_overview` links them to Learn courses, and
/// unlinked classes or custom timetable entries also keep `'event'`.
/// Deadlines and reminders belong in Todos instead.
bool isOverviewScheduleCourseKind(String kind) =>
    kind == 'course' || kind == 'exam' || kind == 'event';

abstract interface class OverviewReader {
  Future<OverviewData?> loadCached();
  Future<OverviewData> load();
  Future<OverviewData> refresh();
}

abstract interface class OverviewTomorrowCacheReader {
  Future<List<Course>> loadCachedTomorrowCourses();
}

/// Locally cached semester schedule / workspace overlay used to enrich a fast
/// cached `overview-v1` snapshot with user schedule edits, Learn `courseId`
/// links, tomorrow's preview, and current teaching week metadata.
class OverviewCachedScheduleSnapshot {
  const OverviewCachedScheduleSnapshot({
    this.todayCourses = const <Course>[],
    this.replaceTodayCourses = false,
    this.tomorrowCourses = const <Course>[],
    this.nextSchedule,
    this.currentWeek,
    this.weekCount,
  });

  final List<Course> todayCourses;
  final bool replaceTodayCourses;
  final List<Course> tomorrowCourses;
  final Course? nextSchedule;
  final int? currentWeek;
  final int? weekCount;

  bool get hasAnyOverlay =>
      replaceTodayCourses ||
      tomorrowCourses.isNotEmpty ||
      (currentWeek != null && currentWeek! > 0);
}

abstract interface class OverviewCachedScheduleReader {
  Future<OverviewCachedScheduleSnapshot?> loadCachedScheduleSnapshot({
    String? overviewDate,
    bool overlayToday = false,
  });
}

class OverviewRepository
    implements
        OverviewReader,
        OverviewTomorrowCacheReader,
        OverviewCachedScheduleReader {
  const OverviewRepository({
    this.loader,
    this.peekLoader,
    this.refreshLoader,
    this.cachedWorkspaceLoader,
    this.cachedScheduleLoader,
    this.clock,
  });

  final CampusOverviewLoader? loader;
  final Future<campus_api.CampusOverviewFacadeDto?> Function({
    required String date,
  })?
  peekLoader;
  final CampusOverviewLoader? refreshLoader;
  final Future<schedule_api.ScheduleWorkspaceDto?> Function()?
  cachedWorkspaceLoader;
  final Future<campus_api.CampusSemesterScheduleDto?> Function()?
  cachedScheduleLoader;
  final DateTime Function()? clock;

  DateTime get _now => clock?.call() ?? DateTime.now();

  @override
  Future<List<Course>> loadCachedTomorrowCourses() async {
    final snapshot = await loadCachedScheduleSnapshot(overlayToday: false);
    return snapshot?.tomorrowCourses ?? const <Course>[];
  }

  @override
  Future<OverviewCachedScheduleSnapshot?> loadCachedScheduleSnapshot({
    String? overviewDate,
    bool overlayToday = false,
  }) async {
    schedule_api.ScheduleWorkspaceDto? workspace;
    campus_api.CampusSemesterScheduleDto? schedule;

    final peekWorkspace = cachedWorkspaceLoader;
    if (peekWorkspace != null) {
      try {
        workspace = await peekWorkspace();
        schedule = workspace?.schedule;
      } on Object {
        workspace = null;
      }
    }
    if (schedule == null) {
      final peekSchedule = cachedScheduleLoader;
      if (peekSchedule != null) {
        try {
          schedule = await peekSchedule();
        } on Object {
          schedule = null;
        }
      }
    }
    if (schedule == null) return null;

    final tomorrowCourses = extractTomorrowCourses(schedule);
    final currentWeek = schedule.currentWeek > 0 ? schedule.currentWeek : null;
    final weekCount = schedule.weekCount > 0 ? schedule.weekCount : null;

    var todayCourses = const <Course>[];
    var replaceToday = false;
    Course? nextSchedule;
    final targetDate = overviewDate?.trim();
    if (overlayToday &&
        targetDate != null &&
        targetDate.isNotEmpty &&
        _scheduleCoversDate(schedule, targetDate)) {
      todayCourses = extractCoursesForDate(schedule, targetDate);
      final hasLocalEdits =
          workspace != null &&
          (workspace.removedEvents.isNotEmpty ||
              workspace.links.any((link) => link.locallyEdited));
      if (todayCourses.isNotEmpty || hasLocalEdits) {
        replaceToday = true;
        nextSchedule = _resolveNextSchedule(todayCourses, null);
      }
    }

    final snapshot = OverviewCachedScheduleSnapshot(
      todayCourses: todayCourses,
      replaceTodayCourses: replaceToday,
      tomorrowCourses: tomorrowCourses,
      nextSchedule: nextSchedule,
      currentWeek: currentWeek,
      weekCount: weekCount,
    );
    return snapshot.hasAnyOverlay ? snapshot : null;
  }

  bool _scheduleCoversDate(
    campus_api.CampusSemesterScheduleDto schedule,
    String targetDate,
  ) {
    final target = parseCampusCalendarDate(targetDate);
    final first = parseCampusCalendarDate(schedule.firstDay);
    final last = parseCampusCalendarDate(schedule.lastDay);
    if (target == null || first == null || last == null) return false;
    return !target.isBefore(first) && !target.isAfter(last);
  }

  /// Extracts timetabled classes/exams/events for [targetDate] (`YYYY-MM-DD`)
  /// from a Rust semester schedule snapshot in campus wall-clock order.
  List<Course> extractCoursesForDate(
    campus_api.CampusSemesterScheduleDto schedule,
    String targetDate, {
    bool isTomorrow = false,
  }) {
    final matching = <({DateTime startUtc, campus_api.CampusScheduleDto item})>[];
    for (final item in schedule.events) {
      if (!isOverviewScheduleCourseKind(item.kind)) continue;
      final start = _parseTimestamp(item.startsAt);
      if (start == null) continue;
      if (campusDate(start) != targetDate) continue;
      matching.add((startUtc: start.toUtc(), item: item));
    }
    matching.sort((a, b) => a.startUtc.compareTo(b.startUtc));
    return matching
        .map((entry) => _courseFromSchedule(entry.item, isTomorrow: isTomorrow))
        .toList(growable: false);
  }

  /// Extracts tomorrow's timetabled classes/exams/events from a Rust semester
  /// schedule snapshot in campus wall-clock order.
  List<Course> extractTomorrowCourses(
    campus_api.CampusSemesterScheduleDto schedule,
  ) {
    final tomorrowDate = campusDate(_now.add(const Duration(days: 1)));
    return extractCoursesForDate(schedule, tomorrowDate, isTomorrow: true);
  }

  @override
  Future<OverviewData?> loadCached() async {
    final peek = peekLoader;
    if (peek == null) return null;
    final date = campusDate(_now);
    final payload = await peek(date: date);
    return payload == null ? null : _mapPayload(payload, date);
  }

  @override
  Future<OverviewData> refresh() async {
    final refresh = refreshLoader;
    if (refresh == null) return load();
    final date = campusDate(_now);
    return _mapPayload(await refresh(date: date), date);
  }

  @override
  Future<OverviewData> load() async {
    final loadPayload = loader;
    if (loadPayload == null) {
      throw const OverviewRepositoryException(
        OverviewRepositoryFailure.loaderNotConfigured,
      );
    }
    final requestedDate = campusDate(_now);
    final payload = await loadPayload(date: requestedDate);
    return _mapPayload(payload, requestedDate);
  }

  OverviewData _mapPayload(
    campus_api.CampusOverviewFacadeDto payload,
    String requestedDate,
  ) {
    try {
      return _fromFacade(payload, requestedDate: requestedDate);
    } on OverviewRepositoryException {
      rethrow;
    } on Object {
      // A malformed timestamp or record must remain an explicit repository
      // failure. Letting a FormatException escape would make the controller's
      // generic error path indistinguishable from a transport failure.
      throw const OverviewRepositoryException(
        OverviewRepositoryFailure.invalidPayload,
      );
    }
  }

  OverviewData _fromFacade(
    campus_api.CampusOverviewFacadeDto payload, {
    required String requestedDate,
  }) {
    final source = switch (payload.source) {
      'live' => OverviewSource.live,
      'cache' => OverviewSource.cache,
      // The legacy bridge exposes a deterministic demo endpoint.  It is not
      // a source-backed application response and must never reach the real
      // overview flow.
      'demo' => throw const OverviewRepositoryException(
        OverviewRepositoryFailure.invalidSource,
      ),
      _ => throw const OverviewRepositoryException(
        OverviewRepositoryFailure.invalidSource,
      ),
    };
    final freshness = switch (payload.status) {
      'ready' => OverviewFreshness.ready,
      'stale' => OverviewFreshness.stale,
      'error' => throw const OverviewRepositoryException(
        OverviewRepositoryFailure.sourceError,
      ),
      _ => throw const OverviewRepositoryException(
        OverviewRepositoryFailure.invalidStatus,
      ),
    };
    if (source == OverviewSource.live && freshness != OverviewFreshness.ready) {
      throw const OverviewRepositoryException(
        OverviewRepositoryFailure.invalidStatus,
      );
    }
    if (payload.error != null) {
      throw const OverviewRepositoryException(
        OverviewRepositoryFailure.sourceError,
      );
    }
    final overview = payload.overview;
    if (overview == null) {
      throw const OverviewRepositoryException(
        OverviewRepositoryFailure.missingOverview,
      );
    }
    if (payload.requestedDate != requestedDate ||
        payload.requestedDate != overview.date) {
      throw const OverviewRepositoryException(
        OverviewRepositoryFailure.dateMismatch,
      );
    }

    _validateOverview(overview);

    return _fromRust(
      overview,
      source: source,
      freshness: freshness,
      sectionErrors: _sectionErrors(payload.sectionErrors),
    );
  }

  void _validateOverview(campus_api.CampusOverviewDto payload) {
    if (!_isIsoDate(payload.date) || payload.generatedAt.trim().isEmpty) {
      throw const OverviewRepositoryException(
        OverviewRepositoryFailure.invalidPayload,
      );
    }
    if (!_isTimestamp(payload.generatedAt)) {
      throw const OverviewRepositoryException(
        OverviewRepositoryFailure.invalidPayload,
      );
    }
    if (payload.semester != null &&
        !_isSafeText(payload.semester!.trim(), allowEmpty: false)) {
      throw const OverviewRepositoryException(
        OverviewRepositoryFailure.invalidPayload,
      );
    }

    final scheduleIds = <String>{};
    var courseScheduleCount = 0;
    for (final item in payload.todaySchedule) {
      _validateSchedule(item);
      if (!scheduleIds.add(item.id.trim())) {
        throw const OverviewRepositoryException(
          OverviewRepositoryFailure.invalidPayload,
        );
      }
      if (item.kind == 'course') {
        courseScheduleCount++;
      }
    }
    if (payload.courseCount < courseScheduleCount) {
      throw const OverviewRepositoryException(
        OverviewRepositoryFailure.invalidPayload,
      );
    }

    final todoIds = <String>{};
    var openTodoCount = 0;
    for (final item in payload.upcomingTodos) {
      _validateTodo(item);
      if (!todoIds.add(item.id.trim())) {
        throw const OverviewRepositoryException(
          OverviewRepositoryFailure.invalidPayload,
        );
      }
      if (item.status == 'pending' || item.status == 'in_progress') {
        openTodoCount++;
      }
    }
    if (payload.pendingTodoCount < openTodoCount ||
        payload.pendingTodoCount + payload.completedTodoCount <
            payload.upcomingTodos.length) {
      throw const OverviewRepositoryException(
        OverviewRepositoryFailure.invalidPayload,
      );
    }

    final nextSchedule = payload.nextSchedule;
    if (nextSchedule != null) {
      _validateSchedule(nextSchedule);
    }
  }

  void _validateSchedule(campus_api.CampusScheduleDto item) {
    const kinds = {'course', 'exam', 'event', 'deadline', 'reminder'};
    if (!_isSafeText(item.id) ||
        !_isSafeText(item.title) ||
        !kinds.contains(item.kind) ||
        !_isTimestamp(item.startsAt)) {
      throw const OverviewRepositoryException(
        OverviewRepositoryFailure.invalidPayload,
      );
    }
    final endsAt = item.endsAt;
    if (endsAt != null) {
      final start = _parseTimestamp(item.startsAt);
      final end = _parseTimestamp(endsAt);
      if (start == null || end == null || end.isBefore(start)) {
        throw const OverviewRepositoryException(
          OverviewRepositoryFailure.invalidPayload,
        );
      }
    }
    if (item.location != null && !_isSafeText(item.location!)) {
      throw const OverviewRepositoryException(
        OverviewRepositoryFailure.invalidPayload,
      );
    }
    if (item.courseId != null && !_isSafeText(item.courseId!)) {
      throw const OverviewRepositoryException(
        OverviewRepositoryFailure.invalidPayload,
      );
    }
    if (item.description != null &&
        !_isSafeText(item.description!.trim(), allowEmpty: true)) {
      throw const OverviewRepositoryException(
        OverviewRepositoryFailure.invalidPayload,
      );
    }
  }

  void _validateTodo(campus_api.CampusTodoDto item) {
    const statuses = {'pending', 'in_progress'};
    const priorities = {'low', 'normal', 'high', 'urgent'};
    if (!_isSafeText(item.id) ||
        !_isSafeText(item.title) ||
        !statuses.contains(item.status) ||
        !priorities.contains(item.priority) ||
        !_isTimestamp(item.createdAt) ||
        !_isTimestamp(item.updatedAt)) {
      throw const OverviewRepositoryException(
        OverviewRepositoryFailure.invalidPayload,
      );
    }
    final dueAt = item.dueAt;
    if (dueAt != null && !_isTimestamp(dueAt)) {
      throw const OverviewRepositoryException(
        OverviewRepositoryFailure.invalidPayload,
      );
    }
    if (item.courseId != null && !_isSafeText(item.courseId!)) {
      throw const OverviewRepositoryException(
        OverviewRepositoryFailure.invalidPayload,
      );
    }
    if (item.description != null &&
        !_isSafeText(item.description!.trim(), allowEmpty: true)) {
      throw const OverviewRepositoryException(
        OverviewRepositoryFailure.invalidPayload,
      );
    }
  }

  bool _isIsoDate(String value) {
    final trimmed = value.trim();
    if (!RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(trimmed)) {
      return false;
    }
    final parsed = DateTime.tryParse(trimmed);
    return parsed != null && DateFormat('yyyy-MM-dd').format(parsed) == trimmed;
  }

  bool _isSafeText(String value, {bool allowEmpty = false}) {
    final trimmed = value.trim();
    return (allowEmpty || trimmed.isNotEmpty) &&
        !value.contains(RegExp(r'[\u0000-\u001F\u007F]'));
  }

  bool _isTimestamp(String value) => _parseTimestamp(value) != null;

  DateTime? _parseTimestamp(String value) => parseCampusInstant(value);

  OverviewData _fromRust(
    campus_api.CampusOverviewDto payload, {
    required OverviewSource source,
    required OverviewFreshness freshness,
    OverviewSectionErrors sectionErrors = const OverviewSectionErrors(),
  }) {
    final schedule = payload.todaySchedule
        .where((item) => isOverviewScheduleCourseKind(item.kind))
        .map(_courseFromSchedule)
        .toList(growable: false);
    final todos = payload.upcomingTodos
        .map(_todoFromRust)
        .toList(growable: false);
    final semester = payload.semester;
    return OverviewData(
      greeting: switch (campusWallTime(_now).hour) {
        < 6 => '夜深了，同学',
        < 12 => '早上好，同学',
        < 18 => '下午好，同学',
        _ => '晚上好，同学',
      },
      generatedAt: DateTime.parse(payload.generatedAt),
      date: payload.date,
      pendingTodoCount: payload.pendingTodoCount,
      nextSchedule: _resolveNextSchedule(
        schedule,
        payload.nextSchedule == null ||
                !isOverviewScheduleCourseKind(payload.nextSchedule!.kind)
            ? null
            : _courseFromSchedule(payload.nextSchedule!),
      ),
      semesterLabel: semester == null ? '校园生活 · 今日' : _semesterLabel(semester),
      source: source,
      freshness: freshness,
      courses: schedule,
      todos: todos,
      sectionErrors: sectionErrors,
    );
  }

  Course? _resolveNextSchedule(List<Course> schedule, Course? rawNext) {
    final nowWall = campusWallTime(_now);
    if (rawNext != null &&
        (rawNext.endsAt == null || rawNext.endsAt!.isAfter(nowWall))) {
      return rawNext;
    }
    final upcoming = upcomingCourses(schedule, now: _now);
    return upcoming.isEmpty ? null : upcoming.first;
  }

  OverviewSectionErrors _sectionErrors(
    campus_api.CampusOverviewSectionErrorsDto? payload,
  ) {
    if (payload == null) {
      return const OverviewSectionErrors();
    }
    return OverviewSectionErrors(
      courses: _sectionError(payload.courses),
      schedule: _sectionError(payload.schedule),
      todos: _sectionError(payload.todos),
      services: _sectionError(payload.services),
      updates: _sectionError(payload.updates),
    );
  }

  String? _sectionError(String? code) {
    return code == null ? null : '请稍后再试';
  }

  Course _courseFromSchedule(
    campus_api.CampusScheduleDto item, {
    bool isTomorrow = false,
  }) {
    final start = campusWallTime(DateTime.parse(item.startsAt));
    final end = item.endsAt == null
        ? null
        : campusWallTime(DateTime.parse(item.endsAt!));
    final isExam = isExamScheduleEvent(kind: item.kind, title: item.title);
    return Course(
      startTime: DateFormat('HH:mm').format(start),
      endTime: end == null
          ? '待确认'
          : '${DateUtils.isSameDay(start, end) ? '' : '${end.month}/${end.day} '}${DateFormat('HH:mm').format(end)}',
      title: item.title,
      location: item.location ?? '待确认地点',
      accent: isExam
          ? const Color(0xFFC62828)
          : courseAccentColor(title: item.title, courseId: item.courseId),
      isCurrent: !isTomorrow && end != null && _isCurrent(start, end),
      isExam: isExam,
      courseId: item.courseId,
      description: item.description,
      endsAt: end,
    );
  }

  TodoItem _todoFromRust(campus_api.CampusTodoDto item) {
    final dueAt = item.dueAt;
    return TodoItem(
      title: item.title,
      dueLabel: dueAt == null
          ? '未设置截止时间'
          : campusDeadlineLabel(DateTime.parse(dueAt), _now),
      dueAtUtc: dueAt == null ? null : DateTime.parse(dueAt).toUtc(),
      description: item.description,
      isCompleted: item.status == 'completed' || item.status == 'archived',
    );
  }

  bool _isCurrent(DateTime start, DateTime end) {
    final now = campusWallTime(_now);
    return !now.isBefore(start) && now.isBefore(end);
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
