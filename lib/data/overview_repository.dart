import 'package:material_ui/material_ui.dart';
import 'package:intl/intl.dart';
import 'package:thudo/core/course_color.dart';
import 'package:thudo/data/semester_schedule_repository.dart';
import 'package:thudo/features/overview/overview_data.dart';
import 'package:thukit/core.dart' show ThuKitException;
import 'package:thukit/overview.dart' as sdk_overview;
import 'package:thukit/read.dart' as provenance;
import 'package:thukit/thukit.dart' as sdk;
import 'campus_clock.dart';

/// Pure-Dart overview todo item matching `CampusTodoDto` fields.
class OverviewTodoModel {
  const OverviewTodoModel({
    required this.id,
    required this.title,
    this.description,
    required this.status,
    required this.priority,
    this.dueAt,
    this.courseId,
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;
  final String title;
  final String? description;
  final String status;
  final String priority;
  final String? dueAt;
  final String? courseId;
  final String createdAt;
  final String updatedAt;
}

/// Pure-Dart overview section errors matching `CampusOverviewSectionErrorsDto`.
class OverviewSectionErrorsModel {
  const OverviewSectionErrorsModel({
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

/// Pure-Dart overview payload matching `CampusOverviewDto`.
class OverviewPayloadModel {
  const OverviewPayloadModel({
    required this.date,
    required this.generatedAt,
    this.semester,
    required this.courseCount,
    required this.pendingTodoCount,
    required this.completedTodoCount,
    required this.todaySchedule,
    required this.upcomingTodos,
    this.nextSchedule,
  });

  final String date;
  final String generatedAt;
  final String? semester;
  final int courseCount;
  final int pendingTodoCount;
  final int completedTodoCount;
  final List<ScheduleEventModel> todaySchedule;
  final List<OverviewTodoModel> upcomingTodos;
  final ScheduleEventModel? nextSchedule;
}

/// Pure-Dart overview facade matching `CampusOverviewFacadeDto`.
class OverviewFacadeModel {
  const OverviewFacadeModel({
    required this.requestedDate,
    required this.source,
    required this.status,
    this.overview,
    this.error,
    this.sectionErrors,
  });

  final String requestedDate;
  final String source;
  final String status;
  final OverviewPayloadModel? overview;
  final String? error;
  final OverviewSectionErrorsModel? sectionErrors;
}

typedef CampusOverviewLoader = Future<dynamic> Function({required String date});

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
  final Future<dynamic> Function({
    required String date,
  })?
  peekLoader;
  final CampusOverviewLoader? refreshLoader;
  final Future<dynamic> Function()?
  cachedWorkspaceLoader;
  final Future<dynamic> Function()?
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
    dynamic workspace;
    dynamic schedule;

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
              (workspace.links as Iterable<dynamic>).any((dynamic link) => link.locallyEdited == true));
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
    SemesterScheduleReport schedule,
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
    SemesterScheduleReport schedule,
    String targetDate, {
    bool isTomorrow = false,
  }) {
    final matching = <({DateTime startUtc, dynamic item})>[];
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
    SemesterScheduleReport schedule,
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
    dynamic payload,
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
    dynamic payload, {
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

  void _validateOverview(dynamic payload) {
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

  void _validateSchedule(dynamic item) {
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

  void _validateTodo(dynamic item) {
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
    dynamic payload, {
    required OverviewSource source,
    required OverviewFreshness freshness,
    OverviewSectionErrors sectionErrors = const OverviewSectionErrors(),
  }) {
    final schedule = <Course>[
      for (final item in (payload.todaySchedule as Iterable<dynamic>))
        if (isOverviewScheduleCourseKind(item.kind as String))
          _courseFromSchedule(item),
    ];
    final todos = <TodoItem>[
      for (final item in (payload.upcomingTodos as Iterable<dynamic>))
        _todoFromRust(item),
    ];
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
    dynamic payload,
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
    dynamic item, {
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

  TodoItem _todoFromRust(dynamic item) {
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


/// `thukit` SDK-backed overview repository implementing [OverviewReader],
/// [OverviewTomorrowCacheReader], and [OverviewCachedScheduleReader] directly
/// via [sdk.ThuKitClient] (`client.overview.day` + `client.registrar`).
class ThuKitCompositeOverviewRepository
    implements
        OverviewReader,
        OverviewTomorrowCacheReader,
        OverviewCachedScheduleReader {
  const ThuKitCompositeOverviewRepository({
    required this.clientFuture,
    this.clock,
  });

  final Future<sdk.ThuKitClient> clientFuture;
  final DateTime Function()? clock;

  DateTime get _now => clock?.call() ?? DateTime.now();

  @override
  Future<OverviewData?> loadCached() async {
    final client = await clientFuture;
    final date = campusDate(_now);
    try {
      return _mapDailyOverview(
        await client.overview.day(
          date,
          policy: sdk_overview.ReadPolicy.cacheOnly,
        ),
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
  Future<OverviewData> load() async {
    final client = await clientFuture;
    final date = campusDate(_now);
    return _mapDailyOverview(
      await client.overview.day(
        date,
        policy: sdk_overview.ReadPolicy.preferFreshCache,
      ),
      date,
    );
  }

  @override
  Future<OverviewData> refresh() async {
    final client = await clientFuture;
    final date = campusDate(_now);
    return _mapDailyOverview(
      await client.overview.day(date, policy: sdk_overview.ReadPolicy.refresh),
      date,
    );
  }

  @override
  Future<List<Course>> loadCachedTomorrowCourses() async {
    final snapshot = await loadCachedScheduleSnapshot();
    return snapshot?.tomorrowCourses ?? const <Course>[];
  }

  @override
  Future<OverviewCachedScheduleSnapshot?> loadCachedScheduleSnapshot({
    String? overviewDate,
    bool overlayToday = false,
  }) async {
    final helper = OverviewRepository(
      clock: clock,
      cachedWorkspaceLoader: () async {
        final client = await clientFuture;
        final gateway = ThuKitScheduleWorkspaceGateway(client);
        return gateway.loadScheduleWorkspace();
      },
      cachedScheduleLoader: () async {
        final client = await clientFuture;
        final gateway = ThuKitScheduleWorkspaceGateway(client);
        return gateway.loadSemesterSchedule();
      },
    );
    return helper.loadCachedScheduleSnapshot(
      overviewDate: overviewDate,
      overlayToday: overlayToday,
    );
  }

  OverviewData _mapDailyOverview(
    sdk_overview.ReadResult<sdk_overview.DailyOverview> result,
    String requestedDate,
  ) {
    final value = result.data;
    final metadata = result.metadata;
    if (value.date != requestedDate) {
      throw const OverviewRepositoryException(
        OverviewRepositoryFailure.dateMismatch,
      );
    }
    final source = switch (metadata.source) {
      provenance.ReadSource.live => OverviewSource.live,
      provenance.ReadSource.memoryCache ||
      provenance.ReadSource.clientCache ||
      provenance.ReadSource.persistentCache => OverviewSource.cache,
      provenance.ReadSource.unknown => throw const OverviewRepositoryException(
        OverviewRepositoryFailure.invalidSource,
      ),
    };
    final freshness = switch (metadata.freshness) {
      provenance.CacheFreshness.stale => OverviewFreshness.stale,
      provenance.CacheFreshness.fresh ||
      provenance.CacheFreshness.notApplicable => OverviewFreshness.ready,
      provenance.CacheFreshness.unknown =>
        throw const OverviewRepositoryException(
          OverviewRepositoryFailure.invalidStatus,
        ),
    };
    final failures = value.sectionFailures;
    const sectionUnavailable = '请稍后再试';
    final courses = value.todaySchedule
        .where(
          (event) =>
              event.kind == sdk_overview.OverviewScheduleKind.course ||
              event.kind == sdk_overview.OverviewScheduleKind.exam ||
              event.kind == sdk_overview.OverviewScheduleKind.event,
        )
        .map(_courseFromSdk)
        .toList(growable: false);
    final rawNext =
        value.nextSchedule == null ||
            (value.nextSchedule!.kind !=
                    sdk_overview.OverviewScheduleKind.course &&
                value.nextSchedule!.kind !=
                    sdk_overview.OverviewScheduleKind.exam &&
                value.nextSchedule!.kind !=
                    sdk_overview.OverviewScheduleKind.event)
        ? null
        : _courseFromSdk(value.nextSchedule!);
    final nowWall = campusWallTime(_now);
    final nextSchedule =
        rawNext != null &&
            (rawNext.endsAt == null || rawNext.endsAt!.isAfter(nowWall))
        ? rawNext
        : (upcomingCourses(courses, now: _now).firstOrNull);
    return OverviewData(
      generatedAt: metadata.observedAt,
      date: value.date,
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
            (item) => TodoItem(
              title: item.title,
              dueLabel: item.dueAtUtc == null
                  ? '未设置截止时间'
                  : campusDeadlineLabel(item.dueAtUtc!, _now),
              dueAtUtc: item.dueAtUtc,
            ),
          )
          .toList(growable: false),
      nextSchedule: nextSchedule,
      sectionErrors: OverviewSectionErrors(
        courses: failures.courses ? sectionUnavailable : null,
        schedule: failures.schedule ? sectionUnavailable : null,
        todos: failures.todos ? sectionUnavailable : null,
        services: failures.services ? sectionUnavailable : null,
        updates: failures.updates ? sectionUnavailable : null,
      ),
    );
  }

  Course _courseFromSdk(sdk_overview.OverviewSchedule event) {
    final start = campusWallTime(event.startsAtUtc);
    final end = event.endsAtUtc == null
        ? null
        : campusWallTime(event.endsAtUtc!);
    final now = campusWallTime(_now);
    final isExam =
        event.kind == sdk_overview.OverviewScheduleKind.exam ||
        isExamScheduleEvent(kind: event.kind.name, title: event.title);
    return Course(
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
