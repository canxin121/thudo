import 'package:thudo/src/rust/api/academic.dart' as academic_api;
import 'package:thudo/src/rust/api/campus.dart' as campus_api;
import 'package:thudo/src/rust/api/runtime.dart' as runtime_api;

import 'campus_runtime.dart' show RuntimeReadPolicy, SwrPolicyRuntimeGateway;

typedef RegistrarGrade = academic_api.CampusGradeDto;
typedef RegistrarGradeReport = academic_api.CampusGradeReportDto;
typedef RegistrarSchedule = campus_api.CampusScheduleDto;
typedef RegistrarScheduleReport = campus_api.CampusOverviewFacadeDto;
typedef RegistrarExam = runtime_api.CampusExamDto;
typedef RegistrarExamReport = runtime_api.CampusExamReportDto;

/// The real FRB schedule operation is `CampusRuntime.loadOverview(date)`.  It
/// returns a source-aware facade; the repository keeps that facade intact so
/// the page can distinguish live data, stale cache data, and an error.
typedef RegistrarScheduleLoader =
    Future<RegistrarScheduleReport> Function({required String date});

/// The Registrar action surface is deliberately smaller than the old
/// compatibility route table. Courses belong to Learn. The schedule is the
/// verified Registrar calendar projection exposed by the runtime overview
/// facade, while grades and stage-specific examinations are direct Registrar
/// reads.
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

/// The single Rust-to-Dart boundary used by Registrar read pages.
///
/// The exam method intentionally has no date arguments.  Its implementation
/// calls Rust with two empty date values. Rust selects the undergraduate page
/// or the graduate current-term calendar from its verified account context.
abstract interface class RegistrarRuntimeGateway {
  Future<RegistrarGradeReport> loadRegistrarGrades();

  Future<RegistrarExamReport> loadRegistrarUndergraduateExams();
}

enum RegistrarRepositoryFailure {
  source,
  invalidPayload,
  sessionExpired,
  unsupported,
}

class RegistrarRepositoryException implements Exception {
  const RegistrarRepositoryException(this.failure, this.userMessage);

  factory RegistrarRepositoryException.from(Object error) {
    if (error case RegistrarRepositoryException()) {
      return error;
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

  @override
  String toString() => 'RegistrarRepositoryException($failure)';
}

/// Reads Registrar data through a gateway and validates the complete DTO
/// before a page can render it.  A valid empty report remains empty; malformed
/// or incomplete bridge data is an error and never becomes an empty result.
class RegistrarReadRepository {
  const RegistrarReadRepository({required this.gateway, this.scheduleLoader});

  final RegistrarRuntimeGateway gateway;
  final RegistrarScheduleLoader? scheduleLoader;

  Future<RegistrarGradeReport> loadGrades() {
    return _read(gateway.loadRegistrarGrades, validateRegistrarGradeReport);
  }

  Future<RegistrarGradeReport?> peekCachedGrades() async {
    if (gateway case final SwrPolicyRuntimeGateway swr) {
      try {
        return validateRegistrarGradeReport(
          await swr.loadRegistrarGradesWithPolicy(RuntimeReadPolicy.cacheOnly),
        );
      } on Object {
        return null;
      }
    }
    return null;
  }

  Future<RegistrarGradeReport> refreshGrades() {
    if (gateway case final SwrPolicyRuntimeGateway swr) {
      return _read(
        () => swr.loadRegistrarGradesWithPolicy(RuntimeReadPolicy.refresh),
        validateRegistrarGradeReport,
      );
    }
    return loadGrades();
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
    if (gateway case final SwrPolicyRuntimeGateway swr) {
      try {
        return validateRegistrarExamReport(
          await swr.loadRegistrarExamsWithPolicy(RuntimeReadPolicy.cacheOnly),
        );
      } on Object {
        return null;
      }
    }
    return null;
  }

  Future<RegistrarExamReport> refreshExams() {
    if (gateway case final SwrPolicyRuntimeGateway swr) {
      return _read(
        () => swr.loadRegistrarExamsWithPolicy(RuntimeReadPolicy.refresh),
        validateRegistrarExamReport,
      );
    }
    return loadExams();
  }

  /// Loads one real calendar day through the FRB runtime's
  /// `CampusRuntime.loadOverview(date)` operation.
  ///
  /// The runtime owns the configured semester and academic stage. Flutter
  /// therefore sends only the requested ISO calendar date; it never invents a
  /// semester identifier, grade flag, date window, or JSONP callback. When no
  /// loader is injected, the concrete `FrbCampusRuntimeGateway` is invoked by
  /// its existing `loadOverview` method through this small compatibility
  /// boundary. The dynamic call is intentional: `RegistrarRuntimeGateway`
  /// remains a narrow interface so existing test gateways do not have to
  /// implement unrelated operations.
  Future<RegistrarScheduleReport> loadSchedule({String? date}) async {
    try {
      final requestedDate = _scheduleDate(date);
      final report = await (scheduleLoader ?? _loadScheduleFromRuntime)(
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

  Future<RegistrarScheduleReport> _loadScheduleFromRuntime({
    required String date,
  }) async {
    try {
      final dynamic runtime = gateway;
      final dynamic result = await runtime.loadOverview(date: date);
      if (result is! campus_api.CampusOverviewFacadeDto) {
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

/// Validates the source-aware overview facade used by the real runtime
/// schedule operation. The facade is deliberately validated here instead of
/// treating a missing overview, an error envelope, or a partial schedule as an
/// empty list.
RegistrarScheduleReport validateRegistrarScheduleReport(
  RegistrarScheduleReport report, {
  String? requestedDate,
}) {
  final responseDate = _scheduleDate(report.requestedDate);
  final expectedDate = requestedDate == null
      ? responseDate
      : _scheduleDate(requestedDate);
  if (report.requestedDate.trim() != responseDate ||
      responseDate != expectedDate) {
    throw const RegistrarRepositoryException(
      RegistrarRepositoryFailure.invalidPayload,
      '课表日期信息不完整，请重试',
    );
  }

  final source = report.source.trim();
  if (source != 'live' && source != 'cache') {
    throw const RegistrarRepositoryException(
      RegistrarRepositoryFailure.invalidPayload,
      '课表来源信息不完整，请重试',
    );
  }
  final status = report.status.trim();
  if (status != 'ready' && status != 'stale') {
    if (report.error case final error?) {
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
  if (report.error != null) {
    _throwScheduleEnvelopeError(report.error!);
  }

  final sectionErrors = report.sectionErrors;
  if (sectionErrors?.schedule != null) {
    _throwScheduleEnvelopeError(sectionErrors!.schedule!);
  }

  final overview = report.overview;
  if (overview == null || overview.date.trim() != expectedDate) {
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

void _validateScheduleOverview(campus_api.CampusOverviewDto overview) {
  if (_scheduleDate(overview.date) != overview.date.trim() ||
      !_isTimestamp(overview.generatedAt) ||
      (overview.semester != null &&
          !_isSafeScheduleText(overview.semester!, allowEmpty: false))) {
    throw const RegistrarRepositoryException(
      RegistrarRepositoryFailure.invalidPayload,
      '课表概览暂时无法显示，请重试',
    );
  }

  final ids = <String>{};
  var courseCount = 0;
  for (final item in overview.todaySchedule) {
    _validateScheduleItem(item);
    if (!ids.add(item.id.trim())) {
      throw const RegistrarRepositoryException(
        RegistrarRepositoryFailure.invalidPayload,
        '课表记录存在重复内容，请重试',
      );
    }
    if (_wireKey(item.kind) == 'course') {
      courseCount++;
    }
  }
  if (courseCount > overview.courseCount) {
    throw const RegistrarRepositoryException(
      RegistrarRepositoryFailure.invalidPayload,
      '课表课程数量信息不完整，请重试',
    );
  }

  final next = overview.nextSchedule;
  if (next != null) {
    _validateScheduleItem(next);
  }
}

void _validateScheduleItem(RegistrarSchedule item) {
  const kinds = {'course', 'exam', 'event', 'deadline', 'reminder'};
  if (!_isSafeScheduleText(item.id) ||
      !_isSafeScheduleText(item.title) ||
      !kinds.contains(_wireKey(item.kind)) ||
      !_isTimestamp(item.startsAt)) {
    throw const RegistrarRepositoryException(
      RegistrarRepositoryFailure.invalidPayload,
      '课表记录暂时无法显示，请重试',
    );
  }

  final endsAt = item.endsAt;
  if (endsAt != null) {
    final start = _parseTimestamp(item.startsAt);
    final end = _parseTimestamp(endsAt);
    if (start == null || end == null || end.isBefore(start)) {
      throw const RegistrarRepositoryException(
        RegistrarRepositoryFailure.invalidPayload,
        '课表时间信息不完整，请重试',
      );
    }
  }
  if (!_isSafeOptionalScheduleText(item.location) ||
      !_isSafeOptionalScheduleText(item.courseId) ||
      !_isSafeOptionalScheduleText(item.description, allowEmpty: true)) {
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
    final now = DateTime.now();
    return _formatDate(now.year, now.month, now.day);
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

String _formatDate(int year, int month, int day) {
  final yearText = year.toString().padLeft(4, '0');
  final monthText = month.toString().padLeft(2, '0');
  final dayText = day.toString().padLeft(2, '0');
  return '$yearText-$monthText-$dayText';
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
  final stage = _wireKey(report.stage);
  if (stage != 'undergraduate' && stage != 'graduate') {
    throw const RegistrarRepositoryException(
      RegistrarRepositoryFailure.invalidPayload,
      '成绩响应的学业阶段未确认，请重试',
    );
  }
  final reportKind = report.reportKind;
  if (reportKind != null && !_validReportKind(reportKind)) {
    throw const RegistrarRepositoryException(
      RegistrarRepositoryFailure.invalidPayload,
      '成绩响应的报告类型未确认，请重试',
    );
  }
  _validateRegistrarReadProvenance(
    generatedAt: report.generatedAt,
    source: report.source,
    status: report.status,
    error: report.error,
    label: '成绩',
  );

  for (final grade in report.courses) {
    _requireText(grade.courseName, '成绩响应缺少课程名称');
    _requirePositiveFinite(grade.credit, '成绩响应的学分无效');
    _requireText(grade.grade, '成绩响应缺少成绩');
    _requireText(grade.semester, '成绩响应缺少学期');
    final point = grade.gradePoint;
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
  final graduate = _wireKey(report.stage) == 'graduate';
  if (!graduate && _wireKey(report.stage) != 'undergraduate') {
    throw const RegistrarRepositoryException(
      RegistrarRepositoryFailure.invalidPayload,
      '考试响应的学业阶段未确认，请重试',
    );
  }
  if (report.examCount != report.exams.length) {
    throw const RegistrarRepositoryException(
      RegistrarRepositoryFailure.invalidPayload,
      '考试响应数量未确认，请重试',
    );
  }
  _validateRegistrarReadProvenance(
    generatedAt: report.generatedAt,
    source: report.source,
    status: report.status,
    error: report.error,
    label: '考试',
  );

  for (final exam in report.exams) {
    if (!graduate) {
      _requireText(exam.courseCode, '考试响应缺少课程号');
      _requireText(exam.courseSequence, '考试响应缺少课序号');
    } else {
      _requireOptionalText(
        exam.courseCode.isEmpty ? null : exam.courseCode,
        '考试响应的课程号无效',
      );
      _requireOptionalText(
        exam.courseSequence.isEmpty ? null : exam.courseSequence,
        '考试响应的课序号无效',
      );
    }
    _requireText(exam.courseName, '考试响应缺少课程名称');
    _requireText(exam.examWeekday, '考试响应缺少星期信息');
    _requireText(exam.examSession, '考试响应缺少场次信息');
    _requireText(exam.scheduleRaw, '考试响应缺少原始安排');
    if (!graduate) {
      _requireText(exam.location, '考试响应缺少考场');
    } else {
      _requireOptionalText(
        exam.location.isEmpty ? null : exam.location,
        '考试响应的考场信息无效',
      );
    }
    _requireOptionalText(exam.department, '考试响应的院系信息无效');
    _requireOptionalText(exam.category, '考试响应的考试类别无效');
    _requireOptionalText(exam.instructor, '考试响应的教师信息无效');
    if (exam.examMonth < 1 ||
        exam.examMonth > 12 ||
        exam.examDay < 1 ||
        exam.examDay > _daysInMonth(exam.examMonth)) {
      throw const RegistrarRepositoryException(
        RegistrarRepositoryFailure.invalidPayload,
        '考试响应的日期未确认，请重试',
      );
    }
    final headcount = exam.headcount;
    if (headcount != null && headcount < 0) {
      throw const RegistrarRepositoryException(
        RegistrarRepositoryFailure.invalidPayload,
        '考试响应的人数无效，请重试',
      );
    }
  }
  return report;
}

/// Older deterministic fake gateways do not carry the source-aware fields;
/// those are accepted as a compatibility shape and are treated as live by
/// the existing page.  Production Rust supplies all fields together, and a
/// partial or contradictory envelope is rejected before rendering.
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

void _requirePositiveFinite(double value, String message) {
  if (!value.isFinite || value <= 0) {
    throw RegistrarRepositoryException(
      RegistrarRepositoryFailure.invalidPayload,
      message,
    );
  }
}
