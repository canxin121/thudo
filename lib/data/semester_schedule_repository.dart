import 'package:thukit/thukit.dart' as sdk;

import 'campus_clock.dart';
import 'registrar_repository.dart';
import 'thukit_failure.dart';

/// Pure-Dart schedule event matching `thukit` / `CampusScheduleDto` fields.
class ScheduleEventModel {
  const ScheduleEventModel({
    required this.id,
    required this.title,
    required this.kind,
    required this.startsAt,
    this.endsAt,
    required this.allDay,
    this.location,
    this.courseId,
    this.description,
  });

  factory ScheduleEventModel.fromJson(Map<String, dynamic> json) {
    return ScheduleEventModel(
      id: (json['id'] as String?) ?? '',
      title: (json['title'] as String?) ?? '',
      kind: (json['kind'] as String?) ?? 'event',
      startsAt:
          (json['starts_at'] as String?) ?? (json['startsAt'] as String?) ?? '',
      endsAt: (json['ends_at'] as String?) ?? (json['endsAt'] as String?),
      allDay:
          (json['all_day'] as bool?) ?? (json['allDay'] as bool?) ?? false,
      location: json['location'] as String?,
      courseId:
          (json['course_id'] as String?) ?? (json['courseId'] as String?),
      description: json['description'] as String?,
    );
  }

  factory ScheduleEventModel.fromSdk(
    sdk.ScheduleEvent event, {
    required String id,
  }) {
    return ScheduleEventModel(
      id: id,
      title: event.title,
      kind: event.kind.name,
      startsAt: event.startsAtUtc.toUtc().toIso8601String(),
      endsAt: event.endsAtUtc?.toUtc().toIso8601String(),
      allDay: event.isAllDay,
      location: event.location,
      description: event.description,
    );
  }

  final String id;
  final String title;
  final String kind;
  final String startsAt;
  final String? endsAt;
  final bool allDay;
  final String? location;
  final String? courseId;
  final String? description;
}

/// Pure-Dart full-semester schedule envelope matching `thukit` /
/// `CampusSemesterScheduleDto` fields.
class SemesterScheduleModel {
  const SemesterScheduleModel({
    required this.semester,
    required this.stage,
    required this.firstDay,
    required this.lastDay,
    required this.weekCount,
    required this.currentWeek,
    required this.generatedAt,
    required this.source,
    required this.status,
    this.error,
    required this.events,
  });

  factory SemesterScheduleModel.fromJson(Map<String, dynamic> json) {
    final rawEvents = (json['events'] as List<dynamic>?) ?? const <dynamic>[];
    return SemesterScheduleModel(
      semester: (json['semester'] as String?) ?? '',
      stage: (json['stage'] as String?) ?? '',
      firstDay:
          (json['first_day'] as String?) ?? (json['firstDay'] as String?) ?? '',
      lastDay:
          (json['last_day'] as String?) ?? (json['lastDay'] as String?) ?? '',
      weekCount:
          ((json['week_count'] ?? json['weekCount']) as num?)?.toInt() ?? 0,
      currentWeek:
          ((json['current_week'] ?? json['currentWeek']) as num?)?.toInt() ?? 0,
      generatedAt:
          (json['generated_at'] as String?) ??
          (json['generatedAt'] as String?) ??
          '',
      source: (json['source'] as String?) ?? '',
      status: (json['status'] as String?) ?? '',
      error: json['error'] as String?,
      events: rawEvents
          .map(
            (item) => ScheduleEventModel.fromJson(
              Map<String, dynamic>.from(item as Map),
            ),
          )
          .toList(growable: false),
    );
  }

  factory SemesterScheduleModel.fromSdk(
    sdk.ReadResult<sdk.SemesterSchedule> result,
  ) {
    final data = result.data;
    final metadata = result.metadata;
    final source = switch (metadata.source) {
      sdk.ReadSource.live => 'live',
      sdk.ReadSource.memoryCache ||
      sdk.ReadSource.clientCache ||
      sdk.ReadSource.persistentCache => 'cache',
      sdk.ReadSource.unknown => 'unknown',
    };
    final status = switch (metadata.freshness) {
      sdk.CacheFreshness.stale => 'stale',
      sdk.CacheFreshness.fresh || sdk.CacheFreshness.notApplicable => 'ready',
      sdk.CacheFreshness.unknown => 'unknown',
    };
    var index = 0;
    return SemesterScheduleModel(
      semester: data.semester,
      stage: switch (data.stage) {
        sdk.AcademicStage.undergraduate => 'undergraduate',
        sdk.AcademicStage.graduate => 'graduate',
        sdk.AcademicStage.unknown => 'unknown',
      },
      firstDay: data.firstDay,
      lastDay: data.lastDay,
      weekCount: data.weekCount,
      currentWeek: data.currentWeek,
      generatedAt: metadata.observedAt.toUtc().toIso8601String(),
      source: source,
      status: status,
      events: data.events
          .map(
            (event) => ScheduleEventModel.fromSdk(
              event,
              id: 'sdk-${data.semester}-${++index}-${event.startsAtUtc.millisecondsSinceEpoch}',
            ),
          )
          .toList(growable: false),
    );
  }

  final String semester;
  final String stage;
  final String firstDay;
  final String lastDay;
  final int weekCount;
  final int currentWeek;
  final String generatedAt;
  final String source;
  final String status;
  final String? error;
  final List<ScheduleEventModel> events;
}

/// Pure-Dart Learn course summary returned inside [ScheduleWorkspace].
class ScheduleLearnCourse {
  const ScheduleLearnCourse({
    required this.courseId,
    this.courseCode,
    required this.title,
    this.instructor,
    this.semester,
  });

  factory ScheduleLearnCourse.fromJson(Map<String, dynamic> json) {
    return ScheduleLearnCourse(
      courseId:
          (json['course_id'] as String?) ?? (json['courseId'] as String?) ?? '',
      courseCode:
          (json['course_code'] as String?) ?? (json['courseCode'] as String?),
      title: (json['title'] as String?) ?? '',
      instructor: json['instructor'] as String?,
      semester: json['semester'] as String?,
    );
  }

  final String courseId;
  final String? courseCode;
  final String title;
  final String? instructor;
  final String? semester;
}

/// Pure-Dart course link metadata returned inside [ScheduleWorkspace].
class ScheduleCourseLink {
  const ScheduleCourseLink({
    required this.eventId,
    this.courseId,
    required this.method,
    required this.candidateIds,
    required this.locallyEdited,
    required this.seriesCount,
  });

  factory ScheduleCourseLink.fromJson(Map<String, dynamic> json) {
    final rawCandidates =
        (json['candidate_ids'] as List<dynamic>?) ??
        (json['candidateIds'] as List<dynamic>?) ??
        const <dynamic>[];
    return ScheduleCourseLink(
      eventId:
          (json['event_id'] as String?) ?? (json['eventId'] as String?) ?? '',
      courseId:
          (json['course_id'] as String?) ?? (json['courseId'] as String?),
      method: (json['method'] as String?) ?? 'unmatched',
      candidateIds: rawCandidates.map((e) => e.toString()).toList(growable: false),
      locallyEdited:
          (json['locally_edited'] as bool?) ??
          (json['locallyEdited'] as bool?) ??
          false,
      seriesCount:
          ((json['series_count'] ?? json['seriesCount']) as num?)?.toInt() ?? 1,
    );
  }

  final String eventId;
  final String? courseId;
  final String method;
  final List<String> candidateIds;
  final bool locallyEdited;
  final int seriesCount;
}

/// Pure-Dart schedule edit payload serialized to `thukit`'s
/// `RegistrarClient.saveScheduleEvent`.
class ScheduleEdit {
  const ScheduleEdit({
    this.eventId,
    required this.scope,
    required this.title,
    required this.startsAt,
    required this.endsAt,
    this.location,
    this.description,
    required this.repeatWeeks,
    this.courseId,
  });

  final String? eventId;
  final String scope;
  final String title;
  final String startsAt;
  final String endsAt;
  final String? location;
  final String? description;
  final List<int> repeatWeeks;
  final String? courseId;

  Map<String, dynamic> toJson() => <String, dynamic>{
    if (eventId != null) 'event_id': eventId,
    'scope': scope,
    'title': title,
    'starts_at': startsAt,
    'ends_at': endsAt,
    if (location != null) 'location': location,
    if (description != null) 'description': description,
    'repeat_weeks': repeatWeeks,
    if (courseId != null) 'course_id': courseId,
  };
}

/// Pure-Dart editable semester schedule workspace returned by `thukit`'s
/// `RegistrarClient.scheduleWorkspace` and schedule mutation APIs.
class ScheduleWorkspace {
  const ScheduleWorkspace({
    required this.schedule,
    required this.courses,
    required this.links,
    required this.removedEvents,
    required this.conflictIds,
    this.courseError,
  });

  factory ScheduleWorkspace.fromJson(Map<String, dynamic> json) {
    final scheduleMap = Map<String, dynamic>.from(json['schedule'] as Map);
    final rawCourses = (json['courses'] as List<dynamic>?) ?? const <dynamic>[];
    final rawLinks = (json['links'] as List<dynamic>?) ?? const <dynamic>[];
    final rawRemoved =
        (json['removed_events'] as List<dynamic>?) ??
        (json['removedEvents'] as List<dynamic>?) ??
        const <dynamic>[];
    final rawConflicts =
        (json['conflict_ids'] as List<dynamic>?) ??
        (json['conflictIds'] as List<dynamic>?) ??
        const <dynamic>[];
    return ScheduleWorkspace(
      schedule: SemesterScheduleModel.fromJson(scheduleMap),
      courses: rawCourses
          .map(
            (item) => ScheduleLearnCourse.fromJson(
              Map<String, dynamic>.from(item as Map),
            ),
          )
          .toList(growable: false),
      links: rawLinks
          .map(
            (item) => ScheduleCourseLink.fromJson(
              Map<String, dynamic>.from(item as Map),
            ),
          )
          .toList(growable: false),
      removedEvents: rawRemoved
          .map(
            (item) => ScheduleEventModel.fromJson(
              Map<String, dynamic>.from(item as Map),
            ),
          )
          .toList(growable: false),
      conflictIds: rawConflicts.map((e) => e.toString()).toList(growable: false),
      courseError:
          (json['course_error'] as String?) ?? (json['courseError'] as String?),
    );
  }

  final SemesterScheduleModel schedule;
  final List<ScheduleLearnCourse> courses;
  final List<ScheduleCourseLink> links;
  final List<ScheduleEventModel> removedEvents;
  final List<String> conflictIds;
  final String? courseError;
}

/// Compatibility alias so untouched callers accepting either
/// [SemesterScheduleModel] or legacy DTOs keep compiling without legacy FFI.
typedef SemesterScheduleReport = dynamic;

/// Gateway interface for reading and editing the semester schedule workspace.
abstract interface class ScheduleWorkspaceGateway {
  Future<SemesterScheduleModel> loadSemesterSchedule({sdk.ReadPolicy? policy});

  Future<ScheduleWorkspace> loadScheduleWorkspace({sdk.ReadPolicy? policy});

  Future<ScheduleWorkspace> saveScheduleEvent(ScheduleEdit input);

  Future<ScheduleWorkspace> changeScheduleEvent({
    required String eventId,
    required String scope,
    required String action,
  });

  Future<ScheduleWorkspace> linkScheduleCourse({
    required String eventId,
    String? courseId,
    bool automatic = false,
  });
}

/// `thukit` SDK-backed implementation of [ScheduleWorkspaceGateway].
class ThuKitScheduleWorkspaceGateway implements ScheduleWorkspaceGateway {
  const ThuKitScheduleWorkspaceGateway(this._client);

  final sdk.ThuKitClient _client;

  @override
  Future<SemesterScheduleModel> loadSemesterSchedule({
    sdk.ReadPolicy? policy,
  }) async {
    final result = await ThuKitFailure.guard(
      () => _client.registrar.semesterSchedule(policy: policy),
      notifyAuthObserver: policy != sdk.ReadPolicy.cacheOnly,
    );
    return SemesterScheduleModel.fromSdk(result);
  }

  @override
  Future<ScheduleWorkspace> loadScheduleWorkspace({
    sdk.ReadPolicy? policy,
  }) async {
    final json = await ThuKitFailure.guard(
      () => _client.registrar.scheduleWorkspace(policy: policy),
      notifyAuthObserver: policy != sdk.ReadPolicy.cacheOnly,
    );
    return ScheduleWorkspace.fromJson(json);
  }

  @override
  Future<ScheduleWorkspace> saveScheduleEvent(ScheduleEdit input) async {
    final json = await ThuKitFailure.guard(
      () => _client.registrar.saveScheduleEvent(input.toJson()),
    );
    return ScheduleWorkspace.fromJson(json);
  }

  @override
  Future<ScheduleWorkspace> changeScheduleEvent({
    required String eventId,
    required String scope,
    required String action,
  }) async {
    final json = await ThuKitFailure.guard(
      () => _client.registrar.changeScheduleEvent(
        eventId: eventId,
        scope: scope,
        action: action,
      ),
    );
    return ScheduleWorkspace.fromJson(json);
  }

  @override
  Future<ScheduleWorkspace> linkScheduleCourse({
    required String eventId,
    String? courseId,
    bool automatic = false,
  }) async {
    final json = await ThuKitFailure.guard(
      () => _client.registrar.linkScheduleCourse(
        eventId: eventId,
        courseId: courseId,
        automatic: automatic,
      ),
    );
    return ScheduleWorkspace.fromJson(json);
  }
}

/// Validates the full-semester envelope before the grid can render it.
/// An empty event list is valid only when the backend has returned a complete,
/// source-backed semester envelope; malformed records remain errors.
class SemesterScheduleRepository {
  const SemesterScheduleRepository({required this.gateway});

  final ScheduleWorkspaceGateway gateway;

  Future<SemesterScheduleModel> load({sdk.ReadPolicy? policy}) async {
    try {
      return validateSemesterSchedule(
            await gateway.loadSemesterSchedule(policy: policy),
          )
          as SemesterScheduleModel;
    } on RegistrarRepositoryException {
      rethrow;
    } on Object catch (error) {
      throw RegistrarRepositoryException.from(error);
    }
  }
}

SemesterScheduleReport validateSemesterSchedule(SemesterScheduleReport report) {
  final semester = (report.semester as String).trim();
  final stage = (report.stage as String).trim();
  final source = (report.source as String).trim();
  final status = (report.status as String).trim();
  final firstDay = _parseDate(report.firstDay as String);
  final lastDay = _parseDate(report.lastDay as String);
  final generatedAt = parseCampusInstant(report.generatedAt as String);
  final weekCount = report.weekCount as int;
  final currentWeek = report.currentWeek as int;
  final error = report.error as String?;
  const stages = {'undergraduate', 'graduate'};
  const sources = {'live', 'cache'};
  const statuses = {'ready', 'stale'};

  if (semester.isEmpty ||
      !_safeText(semester) ||
      !stages.contains(stage) ||
      !sources.contains(source) ||
      !statuses.contains(status) ||
      firstDay == null ||
      lastDay == null ||
      firstDay.isAfter(lastDay) ||
      generatedAt == null ||
      weekCount < 1 ||
      currentWeek < 1 ||
      currentWeek > weekCount ||
      _weekCount(firstDay, lastDay) != weekCount ||
      (source == 'live' && status != 'ready') ||
      (error != null && !_safeText(error))) {
    throw const RegistrarRepositoryException(
      RegistrarRepositoryFailure.invalidPayload,
      '学期课表暂时无法显示，请重试',
    );
  }

  final ids = <String>{};
  for (final event in (report.events as Iterable<dynamic>)) {
    _validateSemesterScheduleEvent(
      event,
      firstDay: firstDay,
      lastDay: lastDay,
      ids: ids,
    );
  }
  return report;
}

void _validateSemesterScheduleEvent(
  dynamic event, {
  required DateTime firstDay,
  required DateTime lastDay,
  required Set<String> ids,
}) {
  final id = (event.id as String).trim();
  final title = (event.title as String).trim();
  final kind = (event.kind as String).trim();
  final startsAt = parseCampusWallTimestamp(event.startsAt as String);
  final rawEndsAt = event.endsAt as String?;
  final endsAt = rawEndsAt == null ? null : parseCampusWallTimestamp(rawEndsAt);
  const kinds = {'course', 'exam', 'event', 'deadline', 'reminder'};
  if (id.isEmpty ||
      title.isEmpty ||
      !_safeText(id) ||
      !_safeText(title) ||
      !kinds.contains(kind) ||
      startsAt == null ||
      (rawEndsAt != null && endsAt == null) ||
      (endsAt != null && !endsAt.isAfter(startsAt)) ||
      (endsAt != null ? !endsAt.isAfter(firstDay) : startsAt.isBefore(firstDay)) ||
      !startsAt.isBefore(lastDay.add(const Duration(days: 1))) ||
      !_safeOptionalText(event.location as String?) ||
      !_safeOptionalMultilineText(event.description as String?) ||
      !ids.add(id)) {
    throw const RegistrarRepositoryException(
      RegistrarRepositoryFailure.invalidPayload,
      '学期课表暂时无法显示，请重试',
    );
  }
}

DateTime? _parseDate(String value) {
  return parseCampusCalendarDate(value);
}

int _weekCount(DateTime firstDay, DateTime lastDay) {
  final days = lastDay.difference(firstDay).inDays + 1;
  return ((days + 6) ~/ 7).clamp(1, 0x7fffffff).toInt();
}

bool _safeText(String value) {
  return !value.contains(RegExp(r'[\u0000-\u001F\u007F]'));
}

bool _safeOptionalText(String? value) {
  if (value == null) {
    return true;
  }
  final trimmed = value.trim();
  return trimmed.isNotEmpty && _safeText(trimmed);
}

bool _safeOptionalMultilineText(String? value) {
  if (value == null) {
    return true;
  }
  final trimmed = value.trim();
  return trimmed.isNotEmpty &&
      !trimmed.contains(RegExp(r'[\u0000-\u0008\u000B\u000C\u000E-\u001F\u007F]'));
}
