import 'package:thukit/thukit.dart' as sdk;

export 'package:thukit/thukit.dart' show GradeSource;

import 'campus_clock.dart' show campusDate;
import 'thukit_failure.dart';

/// Pure-Dart Registrar grade item.
class RegistrarGradeModel {
  const RegistrarGradeModel({
    required this.courseName,
    required this.credit,
    required this.grade,
    this.gradePoint,
    this.oldGradePoint,
    required this.semester,
  });

  final String courseName;
  final double credit;
  final String grade;
  final double? gradePoint;
  final double? oldGradePoint;
  final String semester;
}

/// Pure-Dart Registrar grade report envelope.
class RegistrarGradeReportModel {
  const RegistrarGradeReportModel({
    required this.stage,
    this.reportKind,
    required this.courses,
    this.generatedAt,
    this.source,
    this.status,
    this.error,
  });

  final String stage;
  final String? reportKind;
  final List<RegistrarGradeModel> courses;
  final String? generatedAt;
  final String? source;
  final String? status;
  final String? error;
}

/// Pure-Dart Registrar exam item.
class RegistrarExamModel {
  const RegistrarExamModel({
    required this.courseCode,
    required this.courseSequence,
    required this.courseName,
    required this.examMonth,
    required this.examDay,
    required this.examWeekday,
    required this.examSession,
    required this.scheduleRaw,
    required this.location,
    this.department,
    this.category,
    this.instructor,
    this.headcount,
  });

  final String courseCode;
  final String courseSequence;
  final String courseName;
  final int examMonth;
  final int examDay;
  final String examWeekday;
  final String examSession;
  final String scheduleRaw;
  final String location;
  final String? department;
  final String? category;
  final String? instructor;
  final int? headcount;
}

/// Pure-Dart Registrar exam report envelope.
class RegistrarExamReportModel {
  const RegistrarExamReportModel({
    required this.stage,
    required this.examCount,
    required this.exams,
    this.generatedAt,
    this.source,
    this.status,
    this.error,
  });

  final String stage;
  final int examCount;
  final List<RegistrarExamModel> exams;
  final String? generatedAt;
  final String? source;
  final String? status;
  final String? error;
}

/// Pure-Dart Registrar schedule item.
class RegistrarScheduleModel {
  const RegistrarScheduleModel({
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

/// Pure-Dart Registrar daily overview section errors.
class RegistrarScheduleSectionErrorsModel {
  const RegistrarScheduleSectionErrorsModel({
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

/// Pure-Dart Registrar daily overview payload.
class RegistrarScheduleOverviewModel {
  const RegistrarScheduleOverviewModel({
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
  final List<RegistrarScheduleModel> todaySchedule;
  final List<dynamic> upcomingTodos;
  final RegistrarScheduleModel? nextSchedule;
}

/// Pure-Dart Registrar schedule report facade.
class RegistrarScheduleReportModel {
  const RegistrarScheduleReportModel({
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
  final RegistrarScheduleOverviewModel? overview;
  final String? error;
  final RegistrarScheduleSectionErrorsModel? sectionErrors;
}

// Compatibility type aliases so untouched legacy callers keep compiling while
// new SDK-backed paths use the pure-Dart models above with zero legacy FFI
// imports.
typedef RegistrarGrade = dynamic;
typedef RegistrarGradeReport = dynamic;
typedef RegistrarSchedule = dynamic;
typedef RegistrarScheduleReport = dynamic;
typedef RegistrarExam = dynamic;
typedef RegistrarExamReport = dynamic;

/// Loads a source-aware schedule facade for a requested campus ISO date.
typedef RegistrarScheduleLoader =
    Future<RegistrarScheduleReport> Function({required String date});

/// The Registrar action surface is deliberately smaller than the old
/// compatibility route table. Courses belong to Learn. The schedule is the
/// verified Registrar calendar projection exposed by the overview facade,
/// while grades and stage-specific examinations are direct Registrar reads.
const registrarVerifiedCapabilityKeys = <String>{
  'refresh',
  'read_grades',
  'read_schedule',
  'read_exams',
};

enum RegistrarCapability {
  courses,
  schedule,
  grades,
  undergraduateExams,
  graduateExams,
}

extension RegistrarCapabilityPresentation on RegistrarCapability {
  String get title => switch (this) {
    RegistrarCapability.courses => '教务课程',
    RegistrarCapability.schedule => '教务课表',
    RegistrarCapability.grades => '成绩',
    RegistrarCapability.undergraduateExams => '本科考试安排',
    RegistrarCapability.graduateExams => '研究生考试安排',
  };

  bool get isVerifiedRead => switch (this) {
    RegistrarCapability.grades ||
    RegistrarCapability.undergraduateExams ||
    RegistrarCapability.graduateExams => true,
    RegistrarCapability.courses => false,
    RegistrarCapability.schedule => true,
  };

  String get unavailableReason => switch (this) {
    RegistrarCapability.courses => '教务课程暂未开放；课程列表请前往网络学堂查看。',
    RegistrarCapability.schedule => '可查看已同步的教务课表安排。',
    RegistrarCapability.grades ||
    RegistrarCapability.undergraduateExams ||
    RegistrarCapability.graduateExams => '',
  };
}

/// The single boundary used by Registrar read pages.
abstract interface class RegistrarRuntimeGateway {
  Future<RegistrarGradeReport> loadRegistrarGrades({sdk.GradeSource? source});

  Future<RegistrarExamReport> loadRegistrarUndergraduateExams();
}

/// `thukit` SDK-backed implementation of [RegistrarRuntimeGateway].
class ThuKitRegistrarGateway implements RegistrarRuntimeGateway {
  const ThuKitRegistrarGateway(this._client);

  final sdk.ThuKitClient _client;

  @override
  Future<RegistrarGradeReportModel> loadRegistrarGrades({
    sdk.GradeSource? source,
    sdk.ReadPolicy? policy,
  }) async {
    final result = await ThuKitFailure.guard(
      () => _client.registrar.grades(source: source, policy: policy),
    );
    return _mapSdkGradeReport(result);
  }

  @override
  Future<RegistrarExamReportModel> loadRegistrarUndergraduateExams({
    sdk.ReadPolicy? policy,
  }) async {
    final result = await ThuKitFailure.guard(
      () => _client.registrar.exams(policy: policy),
    );
    return _mapSdkExamReport(result);
  }

  Future<RegistrarScheduleReportModel> loadSchedule({
    required String date,
    sdk.ReadPolicy policy = sdk.ReadPolicy.preferFreshCache,
  }) async {
    final result = await ThuKitFailure.guard(
      () => _client.overview.day(date, policy: policy),
    );
    return _mapSdkScheduleReport(result, requestedDate: date);
  }

  static RegistrarGradeReportModel _mapSdkGradeReport(
    sdk.ReadResult<sdk.GradeReport> result,
  ) {
    final data = result.data;
    final provenance = _sdkProvenance(result.metadata);
    return RegistrarGradeReportModel(
      stage: switch (data.stage) {
        sdk.AcademicStage.undergraduate => 'undergraduate',
        sdk.AcademicStage.graduate => 'graduate',
        sdk.AcademicStage.unknown => 'unknown',
      },
      reportKind: switch (data.kind) {
        sdk.GradeReportKind.firstDegree => 'first_degree',
        sdk.GradeReportKind.secondDegree => 'second_degree',
        sdk.GradeReportKind.minor => 'minor',
        sdk.GradeReportKind.unknown => 'unknown',
        null => null,
      },
      courses: data.courses
          .map(
            (course) => RegistrarGradeModel(
              courseName: course.courseName,
              credit: course.credit,
              grade: course.grade,
              gradePoint: course.gradePoint,
              oldGradePoint: course.oldGradePoint,
              semester: course.semester,
            ),
          )
          .toList(growable: false),
      generatedAt: provenance.generatedAt,
      source: provenance.source,
      status: provenance.status,
    );
  }

  static RegistrarExamReportModel _mapSdkExamReport(
    sdk.ReadResult<sdk.ExamReport> result,
  ) {
    final data = result.data;
    final provenance = _sdkProvenance(result.metadata);
    final rawExams = data.exams
        .map(
          (exam) => RegistrarExamModel(
            courseCode: exam.courseCode,
            courseSequence: exam.courseSequence,
            courseName: exam.courseName,
            examMonth: exam.month,
            examDay: exam.day,
            examWeekday: switch (exam.weekday) {
              sdk.ExamWeekday.monday => '周一',
              sdk.ExamWeekday.tuesday => '周二',
              sdk.ExamWeekday.wednesday => '周三',
              sdk.ExamWeekday.thursday => '周四',
              sdk.ExamWeekday.friday => '周五',
              sdk.ExamWeekday.saturday => '周六',
              sdk.ExamWeekday.sunday => '周日',
              sdk.ExamWeekday.unknown => '待定',
            },
            examSession: exam.scheduleLabel,
            scheduleRaw: exam.scheduleLabel,
            location: exam.location,
            department: exam.department,
            category: exam.category,
            instructor: exam.instructor,
            headcount: exam.headcount,
          ),
        )
        .toList(growable: false);
    final exams = mergeDuplicateRegistrarExams(rawExams);
    return RegistrarExamReportModel(
      stage: switch (data.stage) {
        sdk.AcademicStage.undergraduate => 'undergraduate',
        sdk.AcademicStage.graduate => 'graduate',
        sdk.AcademicStage.unknown => 'unknown',
      },
      examCount: exams.length,
      exams: exams,
      generatedAt: provenance.generatedAt,
      source: provenance.source,
      status: provenance.status,
    );
  }

  static RegistrarScheduleReportModel _mapSdkScheduleReport(
    sdk.ReadResult<sdk.DailyOverview> result, {
    required String requestedDate,
  }) {
    final data = result.data;
    final provenance = _sdkProvenance(result.metadata);
    var idx = 0;
    RegistrarScheduleModel mapEvent(sdk.OverviewSchedule event) {
      idx++;
      return RegistrarScheduleModel(
        id: 'sdk-${data.date}-$idx-${event.startsAtUtc.millisecondsSinceEpoch}',
        title: event.title,
        kind: event.kind.name,
        startsAt: event.startsAtUtc.toUtc().toIso8601String(),
        endsAt: event.endsAtUtc?.toUtc().toIso8601String(),
        allDay: event.allDay,
        location: event.location,
      );
    }

    final failures = data.sectionFailures;
    return RegistrarScheduleReportModel(
      requestedDate: requestedDate,
      source: provenance.source,
      status: provenance.status,
      overview: RegistrarScheduleOverviewModel(
        date: data.date,
        generatedAt: provenance.generatedAt,
        semester: data.semester,
        courseCount: data.courseCount,
        pendingTodoCount: data.pendingTodoCount,
        completedTodoCount: data.completedTodoCount,
        todaySchedule: data.todaySchedule.map(mapEvent).toList(growable: false),
        upcomingTodos: const <dynamic>[],
        nextSchedule: data.nextSchedule == null
            ? null
            : mapEvent(data.nextSchedule!),
      ),
      sectionErrors: failures.any
          ? RegistrarScheduleSectionErrorsModel(
              courses: failures.courses ? 'section_unavailable' : null,
              schedule: failures.schedule ? 'section_unavailable' : null,
              todos: failures.todos ? 'section_unavailable' : null,
              services: failures.services ? 'section_unavailable' : null,
              updates: failures.updates ? 'section_unavailable' : null,
            )
          : null,
    );
  }

  static ({String generatedAt, String source, String status}) _sdkProvenance(
    sdk.ReadMetadata metadata,
  ) {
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
    return (
      generatedAt: metadata.observedAt.toUtc().toIso8601String(),
      source: source,
      status: status,
    );
  }
}

enum RegistrarRepositoryFailure {
  source,
  invalidPayload,
  sessionExpired,
  interactionRequired,
  unsupported,
}

class RegistrarRepositoryException implements Exception {
  const RegistrarRepositoryException(this.failure, this.userMessage);

  factory RegistrarRepositoryException.from(Object error) {
    if (error case RegistrarRepositoryException()) {
      return error;
    }

    final ThuKitFailure? failure = switch (error) {
      ThuKitFailure() => error,
      sdk.ThuKitException() => ThuKitFailure.fromSdk(error),
      _ => null,
    };
    if (failure != null) {
      final code = failure.code;
      if (code == 'session_required') {
        return const RegistrarRepositoryException(
          RegistrarRepositoryFailure.sessionExpired,
          '教务服务会话未建立，请先使用统一认证建立会话',
        );
      }
      if (code == 'session_expired' ||
          code == 'unauthenticated' ||
          code == 'unauthorized') {
        return const RegistrarRepositoryException(
          RegistrarRepositoryFailure.sessionExpired,
          '教务服务会话已过期，请重新建立',
        );
      }
      if (code == 'interaction_required') {
        return const RegistrarRepositoryException(
          RegistrarRepositoryFailure.interactionRequired,
          '教务服务需要先完成安全验证，请前往统一认证完成验证后重试',
        );
      }
      if (code == 'unsupported' || code == 'audience_not_supported') {
        return RegistrarRepositoryException(
          RegistrarRepositoryFailure.unsupported,
          code == 'audience_not_supported'
              ? thuKitErrorMessage(failure)
              : '当前暂不支持该教务查询，请重试',
        );
      }
      if (code == 'invalid_payload' ||
          code == 'invalid_response' ||
          code == 'incomplete_result') {
        return RegistrarRepositoryException(
          RegistrarRepositoryFailure.invalidPayload,
          code == 'invalid_payload'
              ? '教务数据格式异常，请重试'
              : thuKitErrorMessage(failure),
        );
      }
      if (code == 'network_error' || code == 'network_unavailable') {
        return const RegistrarRepositoryException(
          RegistrarRepositoryFailure.source,
          '教务平台网络连接失败，请稍后重试',
        );
      }
      if (code == 'timeout') {
        return const RegistrarRepositoryException(
          RegistrarRepositoryFailure.source,
          '教务服务响应超时，请稍后重试',
        );
      }
      if (code == 'rate_limited') {
        return RegistrarRepositoryException(
          RegistrarRepositoryFailure.source,
          thuKitErrorMessage(failure),
        );
      }
      if (code == 'service_unavailable') {
        return const RegistrarRepositoryException(
          RegistrarRepositoryFailure.source,
          '教务服务暂时不可用，请稍后重试',
        );
      }
      if (code == 'invalid_input') {
        return RegistrarRepositoryException(
          RegistrarRepositoryFailure.source,
          thuKitErrorMessage(failure),
        );
      }
      return RegistrarRepositoryException(
        RegistrarRepositoryFailure.source,
        thuKitErrorMessage(failure),
      );
    }

    final message = error.toString();
    if (message.contains('研究生考试查询未接入')) {
      return const RegistrarRepositoryException(
        RegistrarRepositoryFailure.unsupported,
        '研究生考试安排暂未开放，目前可查看本科考试安排',
      );
    }
    if (message.contains('考试页面没有已确认的日期筛选语义')) {
      return const RegistrarRepositoryException(
        RegistrarRepositoryFailure.unsupported,
        '考试安排暂时无法查看，请重试',
      );
    }
    if (message.contains('当前 runtime 没有课表读取能力')) {
      return const RegistrarRepositoryException(
        RegistrarRepositoryFailure.unsupported,
        '当前暂时无法查看课表，请更新应用后重试',
      );
    }
    if (_isScheduleSessionMessage(message)) {
      return RegistrarRepositoryException(
        RegistrarRepositoryFailure.sessionExpired,
        message.contains('未建立') ? '课表服务会话未建立，请先使用统一认证建立会话' : '课表服务会话已过期，请重新建立',
      );
    }
    if (_isSessionMessage(message)) {
      return RegistrarRepositoryException(
        RegistrarRepositoryFailure.sessionExpired,
        message.contains('未建立') ? '教务服务会话未建立，请先使用统一认证建立会话' : '教务服务会话已过期，请重新建立',
      );
    }
    if (message.contains('教务平台网络连接失败')) {
      return const RegistrarRepositoryException(
        RegistrarRepositoryFailure.source,
        '教务平台网络连接失败，请稍后重试',
      );
    }
    if (message.contains('教务服务暂时不可用')) {
      return const RegistrarRepositoryException(
        RegistrarRepositoryFailure.source,
        '教务服务暂时不可用，请稍后重试',
      );
    }
    if (message.contains('课表') ||
        message.contains('overview') ||
        message.contains('概览')) {
      return const RegistrarRepositoryException(
        RegistrarRepositoryFailure.source,
        '课表服务暂时不可用，请稍后重试',
      );
    }
    return const RegistrarRepositoryException(
      RegistrarRepositoryFailure.source,
      '教务数据暂时无法显示，请重试',
    );
  }

  final RegistrarRepositoryFailure failure;
  final String userMessage;

  bool get isSessionExpired =>
      failure == RegistrarRepositoryFailure.sessionExpired;

  bool get isInteractionRequired =>
      failure == RegistrarRepositoryFailure.interactionRequired;

  @override
  String toString() => 'RegistrarRepositoryException($failure)';
}

/// Reads Registrar data through a gateway and validates the complete payload
/// before a page can render it. A valid empty report remains empty; malformed
/// or incomplete data is an error and never becomes an empty result.
class RegistrarReadRepository {
  const RegistrarReadRepository({required this.gateway, this.scheduleLoader});

  factory RegistrarReadRepository.fromThuKitClient(sdk.ThuKitClient client) {
    final sdkGateway = ThuKitRegistrarGateway(client);
    return RegistrarReadRepository(
      gateway: sdkGateway,
      scheduleLoader: ({required date}) => sdkGateway.loadSchedule(date: date),
    );
  }

  final RegistrarRuntimeGateway gateway;
  final RegistrarScheduleLoader? scheduleLoader;

  Future<RegistrarGradeReport> loadGrades({sdk.GradeSource? source}) {
    return _read(
      () => gateway.loadRegistrarGrades(source: source),
      validateRegistrarGradeReport,
    );
  }

  Future<RegistrarGradeReport?> peekCachedGrades() async {
    return null;
  }

  Future<RegistrarGradeReport> refreshGrades({sdk.GradeSource? source}) {
    final gw = gateway;
    if (gw is ThuKitRegistrarGateway) {
      return _read(
        () => gw.loadRegistrarGrades(
          source: source,
          policy: sdk.ReadPolicy.refresh,
        ),
        validateRegistrarGradeReport,
      );
    }
    return loadGrades(source: source);
  }

  Future<RegistrarExamReport> loadUndergraduateExams() {
    return loadExams();
  }

  Future<RegistrarExamReport> loadExams() {
    return _read(
      gateway.loadRegistrarUndergraduateExams,
      validateRegistrarExamReport,
    );
  }

  Future<RegistrarExamReport?> peekCachedExams() async {
    return null;
  }

  Future<RegistrarExamReport> refreshExams() {
    final gw = gateway;
    if (gw is ThuKitRegistrarGateway) {
      return _read(
        () => gw.loadRegistrarUndergraduateExams(
          policy: sdk.ReadPolicy.refresh,
        ),
        validateRegistrarExamReport,
      );
    }
    return loadExams();
  }

  Future<RegistrarScheduleReport> loadSchedule({String? date}) async {
    try {
      final requestedDate = _scheduleDate(date);
      final report = await (scheduleLoader ?? _loadScheduleFromGateway)(
        date: requestedDate,
      );
      return validateRegistrarScheduleReport(
        report,
        requestedDate: requestedDate,
      );
    } on RegistrarRepositoryException {
      rethrow;
    } on Object catch (error) {
      throw RegistrarRepositoryException.from(error);
    }
  }

  Future<RegistrarScheduleReport> _loadScheduleFromGateway({
    required String date,
  }) async {
    if (gateway case final ThuKitRegistrarGateway sdkGateway) {
      return sdkGateway.loadSchedule(date: date);
    }
    try {
      final dynamic runtime = gateway;
      final dynamic result = await runtime.loadOverview(date: date);
      if (result == null) {
        throw const RegistrarRepositoryException(
          RegistrarRepositoryFailure.invalidPayload,
          '课表暂时无法显示，请重试',
        );
      }
      return result;
    } on RegistrarRepositoryException {
      rethrow;
    } on NoSuchMethodError {
      throw const RegistrarRepositoryException(
        RegistrarRepositoryFailure.unsupported,
        '当前暂时无法查看课表，请更新应用后重试',
      );
    }
  }

  Future<T> _read<T>(
    Future<T> Function() operation,
    T Function(T) validate,
  ) async {
    try {
      return validate(await operation());
    } on RegistrarRepositoryException {
      rethrow;
    } on Object catch (error) {
      throw RegistrarRepositoryException.from(error);
    }
  }
}

/// Validates the source-aware overview facade used by the schedule operation.
RegistrarScheduleReport validateRegistrarScheduleReport(
  RegistrarScheduleReport report, {
  String? requestedDate,
}) {
  final rawRequestedDate = (report.requestedDate as String);
  final responseDate = _scheduleDate(rawRequestedDate);
  final expectedDate = requestedDate == null
      ? responseDate
      : _scheduleDate(requestedDate);
  if (rawRequestedDate.trim() != responseDate || responseDate != expectedDate) {
    throw const RegistrarRepositoryException(
      RegistrarRepositoryFailure.invalidPayload,
      '课表日期信息不完整，请重试',
    );
  }

  final source = (report.source as String).trim();
  if (source != 'live' && source != 'cache') {
    throw const RegistrarRepositoryException(
      RegistrarRepositoryFailure.invalidPayload,
      '课表来源信息不完整，请重试',
    );
  }
  final status = (report.status as String).trim();
  final error = report.error as String?;
  if (status != 'ready' && status != 'stale') {
    if (error != null) {
      _throwScheduleEnvelopeError(error);
    }
    throw const RegistrarRepositoryException(
      RegistrarRepositoryFailure.source,
      '课表服务暂时不可用，请稍后重试',
    );
  }
  if (source == 'live' && status != 'ready') {
    throw const RegistrarRepositoryException(
      RegistrarRepositoryFailure.invalidPayload,
      '课表状态信息不完整，请重试',
    );
  }
  if (error != null) {
    _throwScheduleEnvelopeError(error);
  }

  final sectionErrors = report.sectionErrors;
  final scheduleSectionError = sectionErrors?.schedule as String?;
  if (scheduleSectionError != null) {
    _throwScheduleEnvelopeError(scheduleSectionError);
  }

  final overview = report.overview;
  if (overview == null || (overview.date as String).trim() != expectedDate) {
    throw const RegistrarRepositoryException(
      RegistrarRepositoryFailure.invalidPayload,
      '课表当天数据不完整，请重试',
    );
  }
  _validateScheduleOverview(overview);
  return report;
}

void _throwScheduleEnvelopeError(String error) {
  if (_isScheduleSessionMessage(error)) {
    throw RegistrarRepositoryException.from(StateError(error));
  }
  throw const RegistrarRepositoryException(
    RegistrarRepositoryFailure.source,
    '课表服务暂时不可用，请稍后重试',
  );
}

void _validateScheduleOverview(dynamic overview) {
  final date = overview.date as String;
  final generatedAt = overview.generatedAt as String;
  final semester = overview.semester as String?;
  if (_scheduleDate(date) != date.trim() ||
      !_isTimestamp(generatedAt) ||
      (semester != null && !_isSafeScheduleText(semester, allowEmpty: false))) {
    throw const RegistrarRepositoryException(
      RegistrarRepositoryFailure.invalidPayload,
      '课表概览暂时无法显示，请重试',
    );
  }

  final ids = <String>{};
  for (final item in (overview.todaySchedule as Iterable<dynamic>)) {
    _validateScheduleItem(item);
    if (!ids.add((item.id as String).trim())) {
      throw const RegistrarRepositoryException(
        RegistrarRepositoryFailure.invalidPayload,
        '课表记录存在重复内容，请重试',
      );
    }
  }

  final next = overview.nextSchedule;
  if (next != null) {
    _validateScheduleItem(next);
  }
}

void _validateScheduleItem(RegistrarSchedule item) {
  const kinds = {'course', 'exam', 'event', 'deadline', 'reminder'};
  final id = item.id as String;
  final title = item.title as String;
  final kind = item.kind as String;
  final startsAt = item.startsAt as String;
  if (!_isSafeScheduleText(id) ||
      !_isSafeScheduleText(title) ||
      !kinds.contains(_wireKey(kind)) ||
      !_isTimestamp(startsAt)) {
    throw const RegistrarRepositoryException(
      RegistrarRepositoryFailure.invalidPayload,
      '课表记录暂时无法显示，请重试',
    );
  }

  final endsAt = item.endsAt as String?;
  if (endsAt != null) {
    final start = _parseTimestamp(startsAt);
    final end = _parseTimestamp(endsAt);
    if (start == null || end == null || end.isBefore(start)) {
      throw const RegistrarRepositoryException(
        RegistrarRepositoryFailure.invalidPayload,
        '课表时间信息不完整，请重试',
      );
    }
  }
  if (!_isSafeOptionalScheduleText(item.location as String?) ||
      !_isSafeOptionalScheduleText(item.courseId as String?) ||
      !_isSafeOptionalScheduleText(
        item.description as String?,
        allowEmpty: true,
      )) {
    throw const RegistrarRepositoryException(
      RegistrarRepositoryFailure.invalidPayload,
      '课表记录信息不完整，请重试',
    );
  }
}

bool _isScheduleSessionMessage(String message) {
  return message.contains('课表服务会话') ||
      message.contains('校园数据服务会话') ||
      message.contains('overview session') ||
      message.contains('overview service session');
}

String _scheduleDate(String? value) {
  if (value == null) {
    return campusDate(DateTime.now());
  }
  final text = value.trim();
  final match = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$').firstMatch(text);
  if (match == null) {
    throw const RegistrarRepositoryException(
      RegistrarRepositoryFailure.invalidPayload,
      '课表请求日期无效，请重试',
    );
  }
  final year = int.parse(match.group(1)!);
  final month = int.parse(match.group(2)!);
  final day = int.parse(match.group(3)!);
  if (year < 1 || month < 1 || month > 12 || day < 1) {
    throw const RegistrarRepositoryException(
      RegistrarRepositoryFailure.invalidPayload,
      '课表请求日期无效，请重试',
    );
  }
  final parsed = DateTime.utc(year, month, day);
  if (parsed.year != year || parsed.month != month || parsed.day != day) {
    throw const RegistrarRepositoryException(
      RegistrarRepositoryFailure.invalidPayload,
      '课表请求日期无效，请重试',
    );
  }
  return text;
}

bool _isSafeScheduleText(String value, {bool allowEmpty = false}) {
  final trimmed = value.trim();
  return (allowEmpty || trimmed.isNotEmpty) &&
      !value.contains(RegExp(r'[\u0000-\u001F\u007F]'));
}

bool _isSafeOptionalScheduleText(String? value, {bool allowEmpty = false}) {
  return value == null || _isSafeScheduleText(value, allowEmpty: allowEmpty);
}

bool _isTimestamp(String value) => _parseTimestamp(value) != null;

DateTime? _parseTimestamp(String value) {
  final text = value.trim();
  if (!text.contains('T') ||
      !RegExp(r'(?:Z|[+-]\d{2}:?\d{2})$').hasMatch(text)) {
    return null;
  }
  return DateTime.tryParse(text);
}

RegistrarGradeReport validateRegistrarGradeReport(RegistrarGradeReport report) {
  final stage = _wireKey(report.stage as String);
  if (stage != 'undergraduate' && stage != 'graduate') {
    throw const RegistrarRepositoryException(
      RegistrarRepositoryFailure.invalidPayload,
      '成绩响应的学业阶段未确认，请重试',
    );
  }
  final reportKind = report.reportKind as String?;
  if (reportKind != null && !_validReportKind(reportKind)) {
    throw const RegistrarRepositoryException(
      RegistrarRepositoryFailure.invalidPayload,
      '成绩响应的报告类型未确认，请重试',
    );
  }
  _validateRegistrarReadProvenance(
    generatedAt: report.generatedAt as String?,
    source: report.source as String?,
    status: report.status as String?,
    error: report.error as String?,
    label: '成绩',
  );

  for (final grade in (report.courses as Iterable<dynamic>)) {
    _requireText(grade.courseName as String, '成绩响应缺少课程名称');
    _requireNonNegativeFinite((grade.credit as num).toDouble(), '成绩响应的学分无效');
    _requireText(grade.grade as String, '成绩响应缺少成绩');
    _requireText(grade.semester as String, '成绩响应缺少学期');
    final point = (grade.gradePoint as num?)?.toDouble();
    if (point != null && (!point.isFinite || point < 0)) {
      throw const RegistrarRepositoryException(
        RegistrarRepositoryFailure.invalidPayload,
        '成绩响应的绩点无效，请重试',
      );
    }
  }
  return report;
}

RegistrarExamReport validateRegistrarExamReport(RegistrarExamReport report) {
  final graduate = _wireKey(report.stage as String) == 'graduate';
  if (!graduate && _wireKey(report.stage as String) != 'undergraduate') {
    throw const RegistrarRepositoryException(
      RegistrarRepositoryFailure.invalidPayload,
      '考试响应的学业阶段未确认，请重试',
    );
  }
  final exams = report.exams as List<dynamic>;
  if ((report.examCount as int) != exams.length) {
    throw const RegistrarRepositoryException(
      RegistrarRepositoryFailure.invalidPayload,
      '考试响应数量未确认，请重试',
    );
  }
  _validateRegistrarReadProvenance(
    generatedAt: report.generatedAt as String?,
    source: report.source as String?,
    status: report.status as String?,
    error: report.error as String?,
    label: '考试',
  );

  for (final exam in exams) {
    final courseCode = exam.courseCode as String;
    final courseSequence = exam.courseSequence as String;
    final location = exam.location as String;
    if (!graduate) {
      _requireText(courseCode, '考试响应缺少课程号');
      _requireText(courseSequence, '考试响应缺少课序号');
    } else {
      _requireOptionalText(
        courseCode.isEmpty ? null : courseCode,
        '考试响应的课程号无效',
      );
      _requireOptionalText(
        courseSequence.isEmpty ? null : courseSequence,
        '考试响应的课序号无效',
      );
    }
    _requireText(exam.courseName as String, '考试响应缺少课程名称');
    _requireText(exam.examWeekday as String, '考试响应缺少星期信息');
    _requireText(exam.examSession as String, '考试响应缺少场次信息');
    _requireText(exam.scheduleRaw as String, '考试响应缺少原始安排');
    if (!graduate) {
      _requireText(location, '考试响应缺少考场');
    } else {
      _requireOptionalText(
        location.isEmpty ? null : location,
        '考试响应的考场信息无效',
      );
    }
    _requireOptionalText(exam.department as String?, '考试响应的院系信息无效');
    _requireOptionalText(exam.category as String?, '考试响应的考试类别无效');
    _requireOptionalText(exam.instructor as String?, '考试响应的教师信息无效');
    final examMonth = exam.examMonth as int;
    final examDay = exam.examDay as int;
    if (examMonth < 1 ||
        examMonth > 12 ||
        examDay < 1 ||
        examDay > _daysInMonth(examMonth)) {
      throw const RegistrarRepositoryException(
        RegistrarRepositoryFailure.invalidPayload,
        '考试响应的日期未确认，请重试',
      );
    }
    final headcount = exam.headcount as int?;
    if (headcount != null && headcount < 0) {
      throw const RegistrarRepositoryException(
        RegistrarRepositoryFailure.invalidPayload,
        '考试响应的人数无效，请重试',
      );
    }
  }
  return report;
}

void _validateRegistrarReadProvenance({
  required String? generatedAt,
  required String? source,
  required String? status,
  required String? error,
  required String label,
}) {
  final values = [generatedAt, source, status, error];
  if (values.every((value) => value == null)) {
    return;
  }
  if (generatedAt == null ||
      source == null ||
      status == null ||
      !_isTimestamp(generatedAt) ||
      (source != 'live' && source != 'cache') ||
      (status != 'ready' && status != 'stale') ||
      (source == 'live' && status != 'ready') ||
      (status == 'stale' && source != 'cache') ||
      (error != null &&
          (error.trim().isEmpty || !_isSafeScheduleText(error)))) {
    throw RegistrarRepositoryException(
      RegistrarRepositoryFailure.invalidPayload,
      '$label来源信息不完整，请重试',
    );
  }
}

String registrarErrorMessage(Object error) {
  if (error case RegistrarRepositoryException(:final userMessage)) {
    return userMessage;
  }
  return RegistrarRepositoryException.from(error).userMessage;
}

bool isRegistrarSessionProblem(Object error) {
  if (error case RegistrarRepositoryException(:final isSessionExpired)) {
    return isSessionExpired;
  }
  return RegistrarRepositoryException.from(error).isSessionExpired;
}

bool _isSessionMessage(String message) {
  return message.contains('教务服务会话未建立') ||
      message.contains('教务服务会话已过期') ||
      message.contains('教务服务会话失效') ||
      message.contains('registrar session') ||
      message.contains('RegistrarSessionExpired') ||
      message.contains('统一认证会话已过期') ||
      message.contains('统一认证凭证已失效') ||
      message.contains('请重新登录') ||
      message.contains('请先登录') ||
      message.contains('请先完成登录');
}

String _wireKey(String value) {
  final text = value.trim();
  final separator = text.lastIndexOf('.');
  return (separator == -1 ? text : text.substring(separator + 1))
      .replaceAllMapped(
        RegExp(r'([a-z0-9])([A-Z])'),
        (match) => '${match.group(1)}_${match.group(2)}',
      )
      .replaceAll('-', '_')
      .toLowerCase();
}

void _requireText(String value, String message) {
  if (value.trim().isEmpty ||
      value.contains(RegExp(r'[\u0000-\u001F\u007F]'))) {
    throw RegistrarRepositoryException(
      RegistrarRepositoryFailure.invalidPayload,
      message,
    );
  }
}

void _requireOptionalText(String? value, String message) {
  if (value != null &&
      (value.trim().isEmpty ||
          value.contains(RegExp(r'[\u0000-\u001F\u007F]')))) {
    throw RegistrarRepositoryException(
      RegistrarRepositoryFailure.invalidPayload,
      message,
    );
  }
}

bool _validReportKind(String value) {
  return const {
    'first_degree',
    'second_degree',
    'minor',
  }.contains(_wireKey(value));
}

int _daysInMonth(int month) {
  return switch (month) {
    2 => 29,
    4 || 6 || 9 || 11 => 30,
    _ => 31,
  };
}

void _requireNonNegativeFinite(double value, String message) {
  if (!value.isFinite || value < 0) {
    throw RegistrarRepositoryException(
      RegistrarRepositoryFailure.invalidPayload,
      message,
    );
  }
}

/// Merges multi-room exam rows that refer to the exact same course and exam
/// slot (e.g. graduate calendar returning one row per classroom) into a single
/// [RegistrarExamModel] with distinct locations joined by `' / '`.
List<RegistrarExamModel> mergeDuplicateRegistrarExams(
  List<RegistrarExamModel> exams,
) {
  if (exams.length <= 1) return exams;
  final merged = <RegistrarExamModel>[];
  final indexByKey = <String, int>{};

  for (final exam in exams) {
    final key = [
      exam.courseName.trim().toLowerCase(),
      exam.courseCode.trim().toLowerCase(),
      '${exam.examMonth}-${exam.examDay}',
      exam.scheduleRaw.trim().toLowerCase(),
    ].join('|');
    final existingIdx = indexByKey[key];
    if (existingIdx == null) {
      indexByKey[key] = merged.length;
      merged.add(exam);
      continue;
    }
    final existing = merged[existingIdx];
    merged[existingIdx] = RegistrarExamModel(
      courseCode: existing.courseCode.isNotEmpty
          ? existing.courseCode
          : exam.courseCode,
      courseSequence: existing.courseSequence.isNotEmpty
          ? existing.courseSequence
          : exam.courseSequence,
      courseName: existing.courseName,
      examMonth: existing.examMonth > 0 ? existing.examMonth : exam.examMonth,
      examDay: existing.examDay > 0 ? existing.examDay : exam.examDay,
      examWeekday: existing.examWeekday.isNotEmpty
          ? existing.examWeekday
          : exam.examWeekday,
      examSession: existing.examSession.isNotEmpty
          ? existing.examSession
          : exam.examSession,
      scheduleRaw: existing.scheduleRaw.isNotEmpty
          ? existing.scheduleRaw
          : exam.scheduleRaw,
      location: _mergeExamFieldValues(existing.location, exam.location),
      department: (existing.department?.trim().isNotEmpty ?? false)
          ? existing.department
          : exam.department,
      category: (existing.category?.trim().isNotEmpty ?? false)
          ? existing.category
          : exam.category,
      instructor: _mergeOptionalExamFieldValues(
        existing.instructor,
        exam.instructor,
      ),
      headcount: existing.headcount ?? exam.headcount,
    );
  }
  return List<RegistrarExamModel>.unmodifiable(merged);
}

String _mergeExamFieldValues(String first, String second) {
  final parts = <String>[];
  final seen = <String>{};
  for (final raw in [first, second]) {
    for (final piece in raw.split(RegExp(r'\s*/\s*'))) {
      final trimmed = piece.trim();
      if (trimmed.isNotEmpty && seen.add(trimmed)) {
        parts.add(trimmed);
      }
    }
  }
  parts.sort();
  return parts.join(' / ');
}

String? _mergeOptionalExamFieldValues(String? first, String? second) {
  final merged = _mergeExamFieldValues(first ?? '', second ?? '');
  return merged.isEmpty ? null : merged;
}
