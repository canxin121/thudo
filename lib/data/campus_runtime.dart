import 'dart:async';
import 'dart:typed_data';

import 'package:thyou/src/rust/campus_card_read.dart' as card_api;
import 'package:thyou/src/rust/library_read.dart' as library_api;
import 'package:thyou/src/rust/api/academic.dart' as academic_api;
import 'package:thyou/src/rust/api/campus.dart' as campus_api;
import 'package:thyou/src/rust/api/runtime.dart' as runtime_api;
import 'package:thyou/src/rust/api/service_catalog.dart' as service_catalog_api;

import 'registrar_repository.dart' as registrar;
import 'runtime_lifecycle.dart';
export 'runtime_lifecycle.dart' show CampusRuntimeStatusSource;

typedef CampusRuntimeStatus = runtime_api.CampusRuntimeStatusDto;
typedef CampusOverviewFacade = campus_api.CampusOverviewFacadeDto;
typedef CampusSemesterSchedule = campus_api.CampusSemesterScheduleDto;
typedef CampusGrade = academic_api.CampusGradeDto;
typedef CampusGradeReport = academic_api.CampusGradeReportDto;
typedef CampusExam = runtime_api.CampusExamDto;
typedef CampusExamReport = runtime_api.CampusExamReportDto;
typedef InfoNewsPage = runtime_api.InfoNewsPageDto;
typedef InfoNewsItem = runtime_api.InfoNewsItemDto;
typedef InfoNewsDetail = runtime_api.InfoNewsDetailDto;
typedef InfoNewsDetailResult = runtime_api.InfoNewsDetailResultDto;
typedef LearnCourse = runtime_api.LearnCourseDto;
typedef LearnCourseList = runtime_api.LearnCourseListDto;
typedef LearnAnnouncement = runtime_api.LearnAnnouncementDto;
typedef LearnAnnouncementList = runtime_api.LearnAnnouncementListDto;
typedef ClassroomBuilding = runtime_api.ClassroomBuildingDto;
typedef ClassroomState = runtime_api.ClassroomStateDto;
typedef ClassroomStateResult = runtime_api.ClassroomStateResultDto;
typedef ElectricityRemainder = runtime_api.ElectricityRemainderDto;
typedef ElectricityRemainderResult = runtime_api.ElectricityRemainderResultDto;
typedef ElectricityPaymentHistory = runtime_api.ElectricityPaymentHistoryDto;
typedef ClassroomBuildingsResult = runtime_api.ClassroomBuildingsResultDto;
typedef ElectricityPaymentHistoryResult =
    runtime_api.ElectricityPaymentHistoryResultDto;
typedef CampusCardTransactionsResult =
    runtime_api.CampusCardTransactionsResultDto;
typedef CampusCardAccountResult = runtime_api.CampusCardAccountResultDto;
typedef ElectricityPaymentRecord = runtime_api.ElectricityPaymentRecordDto;
typedef TunetNetworkStatus = runtime_api.TunetNetworkStatusDto;
typedef UseregAccount = runtime_api.UseregAccountDto;
typedef UseregBalance = runtime_api.UseregBalanceDto;
typedef UseregDevice = runtime_api.UseregDeviceDto;
typedef CampusServiceCatalog = service_catalog_api.ServiceCatalogDto;
typedef CampusCardAccount = card_api.CampusCardAccount;
typedef CampusCardTransactionReport = card_api.CampusCardTransactionReport;
typedef LibraryArea = library_api.LibraryAreaDto;
typedef LibraryAreaTree = library_api.LibraryAreaTreeDto;
typedef LibraryDaySegment = library_api.LibraryDaySegmentDto;
typedef LibraryDaySegments = library_api.LibraryDaySegmentsDto;
typedef LibraryAreaTreeResult = runtime_api.LibraryAreaTreeResultDto;
typedef LibraryDaySegmentsResult = runtime_api.LibraryDaySegmentsResultDto;
typedef LibrarySeatAvailability = library_api.LibrarySeatAvailabilityDto;
typedef LibrarySocketStatuses = library_api.LibrarySocketStatusesDto;
typedef LibrarySocketStatusRecord = library_api.LibrarySocketStatusRecordDto;
typedef LibrarySocketState = library_api.LibrarySocketState;

/// Validates the small runtime status envelope before it reaches the auth or
/// service-action state machines.  Rust owns the evidence for every state;
/// Dart only accepts the finite public vocabulary and refuses an unknown
/// value that could otherwise fall through to `signed_out` or a false
/// success.
CampusRuntimeStatus validateCampusRuntimeStatus(CampusRuntimeStatus status) {
  const states = {
    'signed_out',
    'authenticating',
    'requires_second_factor',
    'authenticated',
    'expired',
  };
  if (!states.contains(status.state)) {
    throw StateError('运行时状态未确认，请稍后重试');
  }

  final username = status.username?.trim();
  if (status.state == 'authenticated' &&
      (username == null || username.isEmpty)) {
    throw StateError('统一认证会话缺少用户信息');
  }
  if (status.overviewAvailable && status.state != 'authenticated') {
    throw StateError('概览可用状态未确认，请稍后重试');
  }

  const secondFactorMethods = {'mobile', 'sms', 'totp', 'wechat'};
  final methods = status.secondFactorMethods;
  if (methods.any(
    (method) => !secondFactorMethods.contains(method) || method.trim().isEmpty,
  )) {
    throw StateError('二次认证方式未确认，请稍后重试');
  }
  if (status.state == 'requires_second_factor' && methods.isEmpty) {
    throw StateError('二次认证方式未确认，请稍后重试');
  }
  return status;
}

/// Validates the provenance envelope carried by INFO news list/search reads.
/// Legacy deterministic gateways may omit provenance entirely; once any
/// provenance field is present, however, the complete finite vocabulary and
/// timestamp rules are required. Rust remains the authority for protocol and
/// cache validation, while this boundary prevents malformed bridge data from
/// being rendered as a live result.
InfoNewsPage validateInfoNewsPage(InfoNewsPage value) {
  final feed = value.feed.trim();
  final source = value.source?.trim();
  final status = value.status?.trim();
  final generatedAt = value.generatedAt?.trim();
  final error = value.error?.trim();
  final hasProvenance =
      source != null || status != null || generatedAt != null || error != null;
  if (feed.isEmpty || !_isSafeRuntimeText(feed)) {
    throw StateError('INFO 新闻列表来源未确认，请稍后重试');
  }
  if (value.items.any(
        (item) =>
            item.id.trim().isEmpty ||
            item.title.trim().isEmpty ||
            item.link.trim().isEmpty ||
            item.publishedAt.trim().isEmpty ||
            item.source.trim().isEmpty ||
            item.channel.trim().isEmpty ||
            !_isSafeRuntimeText(item.id) ||
            !_isSafeRuntimeText(item.title) ||
            !_isSafeRuntimeText(item.link) ||
            !_isSafeRuntimeText(item.publishedAt) ||
            !_isSafeRuntimeText(item.source) ||
            !_isSafeRuntimeText(item.channel),
      ) ||
      value.items.map((item) => item.id).toSet().length != value.items.length ||
      value.items.isEmpty != value.empty) {
    throw StateError('INFO 新闻列表响应未确认，请稍后重试');
  }
  if (!hasProvenance) {
    return value;
  }
  const sources = {'live', 'cache'};
  const statuses = {'ready', 'stale'};
  if (!{'list', 'search'}.contains(feed) ||
      source == null ||
      status == null ||
      generatedAt == null ||
      !sources.contains(source) ||
      !statuses.contains(status) ||
      !_isTimestamp(generatedAt) ||
      (source == 'live' && status != 'ready') ||
      (source == 'cache' &&
          status == 'stale' &&
          (error == null || error.isEmpty)) ||
      (source == 'live' && error != null) ||
      (error != null && (error.isEmpty || !_isSafeRuntimeText(error)))) {
    throw StateError('INFO 新闻列表来源未确认，请稍后重试');
  }
  return value;
}

/// Validates the source-aware INFO detail envelope. Rust performs the
/// account/link binding and cache-age checks; this boundary ensures malformed
/// bridge data cannot be rendered as a live article or as an empty success.
InfoNewsDetailResult validateInfoNewsDetailResult(
  InfoNewsDetailResult value, {
  String? requestedArticleId,
}) {
  const sources = {'live', 'cache'};
  const statuses = {'ready', 'stale'};
  final id = value.id.trim();
  final title = value.title.trim();
  final contentHtml = value.contentHtml;
  final summary = value.summary;
  final source = value.source.trim();
  final status = value.status.trim();
  final error = value.error?.trim();
  if (id.isEmpty ||
      title.isEmpty ||
      !sources.contains(source) ||
      !statuses.contains(status) ||
      !_isTimestamp(value.generatedAt) ||
      !_isSafeRuntimeText(id) ||
      !_isSafeRuntimeText(title) ||
      !_isSafeRuntimeText(contentHtml, allowMultiline: true) ||
      !_isSafeRuntimeText(summary, allowMultiline: true) ||
      (contentHtml.trim().isEmpty && summary.trim().isEmpty) ||
      (requestedArticleId != null && id != requestedArticleId.trim()) ||
      (source == 'live' && status != 'ready') ||
      (status == 'stale' && source != 'cache') ||
      (status == 'stale' && (error == null || error.isEmpty)) ||
      (source == 'live' && error != null) ||
      (error != null && (error.isEmpty || !_isSafeRuntimeText(error))) ||
      value.attachments.any(
        (attachment) =>
            attachment.id.trim().isEmpty ||
            attachment.name.trim().isEmpty ||
            !_isSafeRuntimeText(attachment.id) ||
            !_isSafeRuntimeText(attachment.name),
      ) ||
      value.attachments.map((attachment) => attachment.id).toSet().length !=
          value.attachments.length) {
    throw StateError('INFO 新闻详情来源未确认，请稍后重试');
  }
  return value;
}

/// Validates Learn course records at the Dart gateway boundary as well as in
/// the Learn action page.  An empty list is a valid Rust-proven empty result;
/// malformed records and duplicate server IDs are errors.
List<LearnCourse> validateLearnCourses(Iterable<LearnCourse> values) {
  final result = <LearnCourse>[];
  final ids = <String>{};
  for (final course in values) {
    final courseId = course.courseId.trim();
    final title = course.title.trim();
    if (courseId.isEmpty ||
        title.isEmpty ||
        !_isSafeRuntimeText(courseId) ||
        !_isSafeRuntimeText(title) ||
        !_isSafeOptionalRuntimeText(course.courseCode) ||
        !_isSafeOptionalRuntimeText(course.instructor) ||
        !_isSafeOptionalRuntimeText(course.semester)) {
      throw StateError('网络学堂课程列表响应未确认，请稍后重试');
    }
    if (!ids.add(courseId)) {
      throw StateError('网络学堂课程列表响应未确认，请稍后重试');
    }
    result.add(course);
  }
  return List<LearnCourse>.unmodifiable(result);
}

/// Validates the source-aware Learn course envelope.  Rust performs the
/// protocol and cache checks; this second boundary only accepts the finite
/// provenance vocabulary and protects Flutter from malformed bridge data.
LearnCourseList validateLearnCourseList(LearnCourseList value) {
  const sources = {'live', 'cache'};
  const statuses = {'ready', 'stale'};
  const stages = {'undergraduate', 'graduate'};
  final semester = value.semester.trim();
  final stage = value.stage.trim();
  final source = value.source.trim();
  final status = value.status.trim();
  final error = value.error?.trim();
  if (!sources.contains(source) ||
      !statuses.contains(status) ||
      !stages.contains(stage) ||
      semester.isEmpty ||
      !_isSafeRuntimeText(semester) ||
      !_isTimestamp(value.generatedAt) ||
      (source == 'live' && status != 'ready') ||
      (status == 'stale' && source != 'cache') ||
      (error != null && (error.isEmpty || !_isSafeRuntimeText(error)))) {
    throw StateError('网络学堂课程列表来源未确认，请稍后重试');
  }
  final courses = validateLearnCourses(value.courses);
  return runtime_api.LearnCourseListDto(
    semester: semester,
    stage: stage,
    generatedAt: value.generatedAt,
    source: source,
    status: status,
    error: error,
    courses: courses,
  );
}

/// Compatibility adapter for small test/fallback gateways that predate the
/// source-aware course envelope.  It is intentionally marked as live because
/// those gateways provide no cache provenance; production Rust never uses
/// this path.
LearnCourseList learnCourseListFromLegacy(Iterable<LearnCourse> values) {
  final courses = validateLearnCourses(values);
  final semester = courses
      .map((course) => course.semester?.trim())
      .firstWhere(
        (value) => value != null && value.isNotEmpty,
        orElse: () => 'unknown',
      )!;
  return runtime_api.LearnCourseListDto(
    semester: semester,
    stage: 'undergraduate',
    generatedAt: DateTime.now().toUtc().toIso8601String(),
    source: 'live',
    status: 'ready',
    error: null,
    courses: courses,
  );
}

/// Validates the course binding and timestamps of Learn announcements.  The
/// selected course ID must come from the preceding validated course list.
List<LearnAnnouncement> validateLearnAnnouncements(
  Iterable<LearnAnnouncement> values, {
  required String courseId,
}) {
  final expectedCourseId = courseId.trim();
  if (expectedCourseId.isEmpty || !_isSafeRuntimeText(expectedCourseId)) {
    throw StateError('网络学堂课程 ID 无效');
  }

  final result = <LearnAnnouncement>[];
  final ids = <String>{};
  for (final announcement in values) {
    final announcementCourseId = announcement.courseId.trim();
    final announcementId = announcement.announcementId.trim();
    final title = announcement.title.trim();
    final publishedAt = announcement.publishedAt.trim();
    final expiresAt = announcement.expiresAt?.trim();
    final published = _parseRuntimeTimestamp(publishedAt);
    final expires = expiresAt == null
        ? null
        : _parseRuntimeTimestamp(expiresAt);
    if (announcementCourseId != expectedCourseId ||
        announcementId.isEmpty ||
        title.isEmpty ||
        publishedAt.isEmpty ||
        published == null ||
        (expiresAt != null &&
            (expiresAt.isEmpty ||
                expires == null ||
                expires.isBefore(published))) ||
        !_isSafeRuntimeText(announcementCourseId) ||
        !_isSafeRuntimeText(announcementId) ||
        !_isSafeRuntimeText(title) ||
        !_isSafeRuntimeText(publishedAt) ||
        !_isSafeOptionalRuntimeText(announcement.publisher) ||
        !_isSafeOptionalRuntimeText(
          announcement.content,
          allowMultiline: true,
        ) ||
        (expiresAt != null && !_isSafeRuntimeText(expiresAt))) {
      throw StateError('网络学堂公告响应未确认，请稍后重试');
    }
    if (!ids.add(announcementId)) {
      throw StateError('网络学堂公告响应未确认，请稍后重试');
    }
    result.add(announcement);
  }
  return List<LearnAnnouncement>.unmodifiable(result);
}

/// Validates the source-aware Learn announcement envelope. Rust owns the
/// account, semester, cache age, and protocol checks; Dart only accepts the
/// finite provenance vocabulary before rendering it.
LearnAnnouncementList validateLearnAnnouncementList(
  LearnAnnouncementList value, {
  required String courseId,
}) {
  const sources = {'live', 'cache'};
  const statuses = {'ready', 'stale'};
  final expectedCourseId = courseId.trim();
  final payloadCourseId = value.courseId.trim();
  final source = value.source.trim();
  final status = value.status.trim();
  final error = value.error?.trim();
  if (expectedCourseId.isEmpty ||
      payloadCourseId != expectedCourseId ||
      !_isSafeRuntimeText(payloadCourseId) ||
      !sources.contains(source) ||
      !statuses.contains(status) ||
      !_isTimestamp(value.generatedAt) ||
      (source == 'live' && status != 'ready') ||
      (status == 'stale' && source != 'cache') ||
      (status == 'stale' && (error == null || error.isEmpty)) ||
      (source == 'live' && error != null) ||
      (error != null && (error.isEmpty || !_isSafeRuntimeText(error)))) {
    throw StateError('网络学堂公告来源未确认，请稍后重试');
  }
  final announcements = validateLearnAnnouncements(
    value.announcements,
    courseId: expectedCourseId,
  );
  return runtime_api.LearnAnnouncementListDto(
    courseId: payloadCourseId,
    generatedAt: value.generatedAt,
    source: source,
    status: status,
    error: error,
    announcements: announcements,
  );
}

bool _isSafeRuntimeText(String value, {bool allowMultiline = false}) {
  if (allowMultiline) {
    return !value.contains(
      RegExp(r'[\u0000-\u0008\u000B\u000C\u000E-\u001F\u007F]'),
    );
  }
  return !value.contains(RegExp(r'[\u0000-\u001F\u007F]'));
}

DateTime? _parseRuntimeTimestamp(String value) {
  final trimmed = value.trim();
  if (!trimmed.contains('T') ||
      !RegExp(r'(?:Z|[+-]\d{2}:?\d{2})$').hasMatch(trimmed)) {
    return null;
  }
  return DateTime.tryParse(trimmed);
}

bool _isTimestamp(String value) => _parseRuntimeTimestamp(value) != null;

bool _isSafeOptionalRuntimeText(String? value, {bool allowMultiline = false}) {
  if (value == null) {
    return true;
  }
  final normalized = value.trim();
  if (normalized.isEmpty) {
    return false;
  }
  return allowMultiline
      ? !normalized.contains(
          RegExp(r'[\u0000-\u0008\u000B\u000C\u000E-\u001F\u007F]'),
        )
      : _isSafeRuntimeText(normalized);
}

/// Converts known Learn runtime failures into the small, safe vocabulary used
/// by the macOS actions. Rust keeps request URLs, cookies, CSRF values, and
/// response bodies private; Flutter only needs to distinguish a missing or
/// expired session from a rejected or unconfirmed response.
String? learnRuntimeErrorMessage(Object error) {
  final message = error.toString();
  final normalized = message.toLowerCase();
  final hasLearnContext =
      normalized.contains('learn') ||
      normalized.contains('learning') ||
      message.contains('学习平台') ||
      message.contains('网络学堂') ||
      message.contains('课程列表') ||
      message.contains('公告响应') ||
      message.contains('作业') ||
      message.contains('待办');
  if (!hasLearnContext) {
    return null;
  }

  if (message.contains('没有网络学堂公告能力')) {
    return '网络学堂公告服务暂时不可用，请稍后重试';
  }

  final sessionExpired =
      normalized.contains('session has expired') ||
      normalized.contains('session expired') ||
      message.contains('服务会话已过期') ||
      message.contains('会话已过期');
  if (sessionExpired) {
    return '学习平台服务会话已过期，请重新建立';
  }

  final sessionMissing =
      message.contains('服务会话未建立') ||
      message.contains('请先完成登录') ||
      normalized.contains('session is not established') ||
      normalized.contains('session not established');
  if (sessionMissing) {
    return '学习平台服务会话未建立，请重新建立';
  }

  if (message.contains('课程列表响应未确认') ||
      normalized.contains('learn course') ||
      normalized.contains('learning course')) {
    return '网络学堂课程暂时无法显示，请稍后重试';
  }

  if (message.contains('公告响应未确认') ||
      normalized.contains('learn announcement') ||
      normalized.contains('learning announcement')) {
    return '网络学堂公告暂时无法显示，请稍后重试';
  }

  if (normalized.contains('todo') ||
      message.contains('作业') ||
      message.contains('待办')) {
    return '网络学堂待办暂时无法显示，请稍后重试';
  }

  if (normalized.contains('network') ||
      normalized.contains('transport') ||
      normalized.contains('http request failed') ||
      message.contains('网络连接失败') ||
      message.contains('请求失败')) {
    return '网络学堂网络连接失败，请稍后重试';
  }

  return '网络学堂数据加载失败，请稍后重试';
}

Future<T> _runLearnRuntimeOperation<T>(Future<T> Function() operation) async {
  try {
    return await operation();
  } on Object catch (error, stackTrace) {
    final safeMessage = learnRuntimeErrorMessage(error);
    if (safeMessage == null) {
      Error.throwWithStackTrace(error, stackTrace);
    }
    Error.throwWithStackTrace(StateError(safeMessage), stackTrace);
  }
}

/// The only captcha data that is allowed to cross the Rust/Flutter boundary.
/// The bytes are needed for the macOS form renderer; credentials, CSRF values,
/// cookies, and the login page never enter this model.
class UseregCaptcha {
  const UseregCaptcha({required this.contentType, required this.bytes});

  factory UseregCaptcha.fromBridge(runtime_api.UseregCaptchaDto value) {
    try {
      final contentType = value.contentType;
      final bytes = Uint8List.fromList(value.bytes);
      if (contentType.trim().isEmpty || bytes.isEmpty) {
        throw const FormatException('empty captcha payload');
      }
      return UseregCaptcha(contentType: contentType, bytes: bytes);
    } on Object {
      throw const FormatException('网络自助验证码响应格式异常');
    }
  }

  final String contentType;
  final Uint8List bytes;
}

/// The Flutter side sees only this small application boundary.  The concrete
/// implementation keeps the Rust opaque runtime, while tests can provide a
/// deterministic implementation without constructing an HTTP client.
abstract interface class CampusRuntimeGateway {
  Future<CampusRuntimeStatus> status();

  Future<CampusRuntimeStatus> login({
    required String username,
    required String password,
    bool? graduate,
    bool stageSelectionExplicit = false,
    bool trustDevice = false,
    bool rememberCredentials = true,
  });

  Future<CampusRuntimeStatus> sendSecondFactorCode({required String method});

  Future<CampusRuntimeStatus> completeSecondFactor({
    required String method,
    required String verificationCode,
  });

  Future<CampusOverviewFacade> loadOverview({required String date});

  Future<CampusGradeReport> loadGrades();

  Future<CampusRuntimeStatus> logout();
}

/// Complete semester schedule reads are kept separate from the legacy
/// day-scoped overview contract. The production bridge implements this
/// capability; small test gateways do not need to fabricate a calendar.
abstract interface class SemesterScheduleRuntimeGateway {
  Future<CampusSemesterSchedule> loadSemesterSchedule();
}

/// Academic-stage inference is a Rust-owned rule. Keeping it as an optional
/// capability preserves the small fake runtimes used by unrelated Flutter
/// tests while the production bridge always implements it.
abstract interface class AcademicStageInferenceRuntimeGateway {
  Future<bool?> inferAcademicStage({required String username});
}

/// Session operations that affect a named service and can be verified again
/// through the runtime catalog. The returned status describes the primary
/// runtime, so callers must use [serviceCatalog] to confirm the target service
/// actually reached an authenticated state.
abstract interface class CampusServiceSessionRuntimeGateway {
  Future<CampusServiceCatalog> serviceCatalog();

  Future<CampusRuntimeStatus> establishServiceSession({
    required String service,
  });

  Future<CampusRuntimeStatus> loginTunet({
    required String username,
    required String password,
  });
}

/// Optional capability implemented by the real Rust-backed runtime for the
/// independent network self-service login. Keeping it separate preserves the
/// small fake runtimes used by non-network UI tests.
abstract interface class UseregRuntimeGateway {
  /// Starts the independent USEREG login flow and returns only the captcha
  /// image needed by the human-facing macOS form.
  Future<UseregCaptcha> startUseregLogin({
    required String username,
    required String password,
  });

  /// Refreshes the captcha while retaining the Rust-owned login page and
  /// credentials in the same opaque runtime session.
  Future<UseregCaptcha> refreshUseregCaptcha();

  /// Completes the independent USEREG login. An empty SMS value is sent as
  /// null so the Rust side can omit the optional field.
  Future<CampusRuntimeStatus> completeUseregLogin({
    required String verifyCode,
    String? smsCode,
  });
}

/// Optional read capabilities for services whose authenticated sessions are
/// owned by Rust. Keeping these methods separate preserves small fake runtime
/// implementations used by the authentication and overview tests.
abstract interface class CampusReadRuntimeGateway {
  /// Reads the complete verified undergraduate exam page. The current page
  /// contract has no confirmed date filter, so callers pass empty date values
  /// and must not treat the rows as calendar events with inferred times.
  Future<CampusExamReport> loadExams({
    required String startDate,
    required String endDate,
  });

  Future<LibraryAreaTree> loadLibraryAreaTree();

  Future<LibraryDaySegments> loadLibraryDaySegments({
    required BigInt sectionId,
  });

  Future<LibrarySeatAvailability> loadLibrarySeats({
    required BigInt areaId,
    required BigInt segmentId,
    required String day,
    required String startTime,
    required String endTime,
  });

  /// Reads the independent socket-status response for one server-provided
  /// library section. An empty record list is a valid, explicitly proven
  /// empty response; request and parser failures remain errors.
  Future<LibrarySocketStatuses> loadLibrarySocketStatus({
    required BigInt sectionId,
  });

  Future<CampusCardAccount> loadCampusCardAccount();

  Future<CampusCardTransactionReport> loadCampusCardTransactions({
    required String startDate,
    required String endDate,
  });
}

/// Optional source-aware classroom directory capability. The weekly matrix
/// remains on [ClassroomRuntimeGateway] and is always read live.
abstract interface class ClassroomBuildingsResultRuntimeGateway {
  Future<ClassroomBuildingsResult> loadClassroomBuildingsResult();
}

/// Optional source-aware electricity remainder capability. The legacy
/// [ElectricityRuntimeGateway] method remains available for deterministic fake
/// runtimes, while the Rust-backed runtime also exposes cache provenance.
abstract interface class ElectricityRemainderResultRuntimeGateway {
  Future<ElectricityRemainderResult> loadElectricityRemainderResult();
}

/// Optional source-aware electricity history capability.
abstract interface class ElectricityPaymentHistoryResultRuntimeGateway {
  Future<ElectricityPaymentHistoryResult> loadElectricityPaymentHistoryResult();
}

/// Optional source-aware campus-card account capability. The legacy account
/// method remains available for deterministic fake runtimes, while the
/// Rust-backed runtime exposes cache provenance so a stale balance is not
/// rendered as current.
abstract interface class CampusCardAccountResultRuntimeGateway {
  Future<CampusCardAccountResult> loadCampusCardAccountResult();
}

/// Optional source-aware campus-card transaction capability.
abstract interface class CampusCardTransactionsResultRuntimeGateway {
  Future<CampusCardTransactionsResult> loadCampusCardTransactionsResult({
    required String startDate,
    required String endDate,
    String transactionType = 'any',
  });
}

bool _isValidSourceEnvelope({
  required String source,
  required String status,
  required String generatedAt,
  required String? error,
}) {
  const sources = {'live', 'cache'};
  const statuses = {'ready', 'stale'};
  final normalizedSource = source.trim();
  final normalizedStatus = status.trim();
  final normalizedError = error?.trim();
  return sources.contains(normalizedSource) &&
      statuses.contains(normalizedStatus) &&
      _isTimestamp(generatedAt) &&
      (normalizedSource != 'live' || normalizedStatus == 'ready') &&
      (normalizedSource != 'live' || normalizedError == null) &&
      (normalizedStatus != 'stale' || normalizedSource == 'cache') &&
      (normalizedStatus != 'stale' ||
          (normalizedError != null && normalizedError.isNotEmpty)) &&
      (normalizedError == null ||
          (normalizedError.isNotEmpty && _isSafeRuntimeText(normalizedError)));
}

/// Validates the source-aware classroom directory before it reaches the
/// selector. Rust performs account binding and cache age checks; this boundary
/// rejects malformed bridge values and prevents a stale matrix selector from
/// being inferred from arbitrary data.
ClassroomBuildingsResult validateClassroomBuildingsResult(
  ClassroomBuildingsResult value,
) {
  if (!_isValidSourceEnvelope(
        source: value.source,
        status: value.status,
        generatedAt: value.generatedAt,
        error: value.error,
      ) ||
      value.buildings.length > 4096 ||
      value.buildings.any(
        (building) =>
            building.name.trim().isEmpty ||
            !_isSafeRuntimeText(building.name) ||
            building.weekNumber < 0 ||
            building.weekNumber > 256,
      )) {
    throw StateError('教室楼栋来源未确认，请稍后重试');
  }
  return value;
}

/// Validates the source-aware electricity history. The six source columns
/// are part of the established table contract, while the current balance is
/// intentionally excluded from this cacheable result.
ElectricityPaymentHistoryResult validateElectricityPaymentHistoryResult(
  ElectricityPaymentHistoryResult value,
) {
  if (!_isValidSourceEnvelope(
        source: value.source,
        status: value.status,
        generatedAt: value.generatedAt,
        error: value.error,
      ) ||
      value.empty != value.records.isEmpty ||
      value.records.length > 100000 ||
      value.records.any(
        (record) =>
            record.sourceColumns.length != 6 ||
            record.sourceColumns.any(
              (column) => !_isSafeRuntimeText(column, allowMultiline: true),
            ) ||
            record.occurredAt.trim().isEmpty ||
            !_isSafeRuntimeText(record.occurredAt) ||
            !record.amount.isFinite ||
            record.status.trim().isEmpty ||
            !_isSafeRuntimeText(record.status) ||
            (record.sequence != null && record.sequence! < BigInt.zero),
      )) {
    throw StateError('电费缴费记录来源未确认，请稍后重试');
  }
  return value;
}

/// Validates the source-aware electricity remainder envelope. A cached
/// remainder is useful during an outage, but it must never cross this
/// boundary as an unlabelled current balance.
ElectricityRemainderResult validateElectricityRemainderResult(
  ElectricityRemainderResult value,
) {
  final updateTime = value.updateTime.trim();
  if (!_isValidSourceEnvelope(
        source: value.source,
        status: value.status,
        generatedAt: value.generatedAt,
        error: value.error,
      ) ||
      !value.remainder.isFinite ||
      updateTime.isEmpty ||
      !_isSafeRuntimeText(updateTime)) {
    throw StateError('电费余额来源未确认，请稍后重试');
  }
  return value;
}

/// Validates a campus-card transaction envelope against the exact request
/// context. A cache for another account, date range, or transaction type must
/// never be rendered as the requested result.
CampusCardTransactionsResult validateCampusCardTransactionsResult(
  CampusCardTransactionsResult value, {
  required String startDate,
  required String endDate,
  String transactionType = 'any',
}) {
  final requestedStart = startDate.trim();
  final requestedEnd = endDate.trim();
  final requestedType = transactionType.trim().toLowerCase();
  const transactionTypes = {'any', 'consumption', 'recharge', 'subsidy'};
  if (requestedStart.isEmpty ||
      requestedEnd.isEmpty ||
      !transactionTypes.contains(requestedType) ||
      value.startDate.trim() != requestedStart ||
      value.endDate.trim() != requestedEnd ||
      value.transactionType.trim().toLowerCase() != requestedType ||
      !_isValidSourceEnvelope(
        source: value.source,
        status: value.status,
        generatedAt: value.generatedAt,
        error: value.error,
      ) ||
      value.transactions.length > 1000 ||
      value.transactions.any(
        (transaction) =>
            transaction.transactionId.trim().isEmpty ||
            transaction.summary.trim().isEmpty ||
            transaction.occurredAt.trim().isEmpty ||
            transaction.transactionName.trim().isEmpty ||
            !_isSafeRuntimeText(transaction.transactionId) ||
            !_isSafeRuntimeText(transaction.summary) ||
            !_isSafeRuntimeText(transaction.occurredAt) ||
            !_isSafeRuntimeText(transaction.transactionName) ||
            !_isSafeRuntimeText(
              transaction.merchantAddress,
              allowMultiline: true,
            ) ||
            !_isSafeOptionalRuntimeText(transaction.merchantName),
      )) {
    throw StateError('校园卡交易来源未确认，请稍后重试');
  }
  final ids = <String>{};
  for (final transaction in value.transactions) {
    if (!ids.add(transaction.transactionId)) {
      throw StateError('校园卡交易来源未确认，请稍后重试');
    }
  }
  return value;
}

/// Validates the source-aware campus-card account envelope. Rust performs the
/// account binding, cache age, and normalized-field checks; this second
/// boundary keeps malformed bridge values from reaching the balance view and
/// makes the live/cache/stale contract explicit at the Dart edge.
CampusCardAccountResult validateCampusCardAccountResult(
  CampusCardAccountResult value,
) {
  final account = value.account;
  final integerFields = [
    account.departmentId,
    account.balanceCents,
    account.dailyLimitCents,
    account.oneTimeLimitCents,
  ];
  if (!_isValidSourceEnvelope(
        source: value.source,
        status: value.status,
        generatedAt: value.generatedAt,
        error: value.error,
      ) ||
      account.displayName.trim().isEmpty ||
      account.departmentName.trim().isEmpty ||
      account.effectiveAt.trim().isEmpty ||
      account.validUntil.trim().isEmpty ||
      account.cardStatus.trim().isEmpty ||
      !_isSafeRuntimeText(account.displayName) ||
      !_isSafeRuntimeText(account.departmentName) ||
      !_isSafeRuntimeText(account.effectiveAt) ||
      !_isSafeRuntimeText(account.validUntil) ||
      !_isSafeRuntimeText(account.cardStatus) ||
      !_isSafeOptionalRuntimeText(account.displayNameLatin) ||
      !_isSafeOptionalRuntimeText(account.departmentNameLatin) ||
      !_isSafeOptionalRuntimeText(account.gender) ||
      !_isSafeRuntimeText(account.lastTransactionAt) ||
      integerFields.any((value) => BigInt.tryParse(value.toString()) == null) ||
      BigInt.tryParse(account.departmentId.toString())!.isNegative ||
      BigInt.tryParse(account.balanceCents.toString())!.isNegative ||
      BigInt.tryParse(account.dailyLimitCents.toString())!.isNegative ||
      BigInt.tryParse(account.oneTimeLimitCents.toString())!.isNegative) {
    throw StateError('校园卡账户来源未确认，请稍后重试');
  }
  return value;
}

/// Optional source-aware capability for the slowly changing library
/// directory. Seat inventory and socket status intentionally remain on the
/// live-only methods above.
abstract interface class LibraryDirectoryResultRuntimeGateway {
  Future<LibraryAreaTreeResult> loadLibraryAreaTreeResult();

  Future<LibraryDaySegmentsResult> loadLibraryDaySegmentsResult({
    required BigInt sectionId,
  });
}

LibraryAreaTreeResult validateLibraryAreaTreeResult(
  LibraryAreaTreeResult value,
) {
  const sources = {'live', 'cache'};
  const statuses = {'ready', 'stale'};
  final source = value.source.trim();
  final status = value.status.trim();
  final error = value.error?.trim();
  if (!sources.contains(source) ||
      !statuses.contains(status) ||
      !_isTimestamp(value.generatedAt) ||
      (source == 'live' && status != 'ready') ||
      (status == 'stale' && source != 'cache') ||
      (status == 'stale' && (error == null || error.isEmpty)) ||
      (source == 'live' && error != null) ||
      (error != null && (error.isEmpty || !_isSafeRuntimeText(error))) ||
      !_validateLibraryAreas(value.areas)) {
    throw StateError('图书馆区域来源未确认，请稍后重试');
  }
  return value;
}

LibraryDaySegmentsResult validateLibraryDaySegmentsResult(
  LibraryDaySegmentsResult value,
  BigInt requestedSectionId,
) {
  const sources = {'live', 'cache'};
  const statuses = {'ready', 'stale'};
  final source = value.source.trim();
  final status = value.status.trim();
  final error = value.error?.trim();
  if (value.sectionId != requestedSectionId ||
      requestedSectionId <= BigInt.zero ||
      !sources.contains(source) ||
      !statuses.contains(status) ||
      !_isTimestamp(value.generatedAt) ||
      (source == 'live' && status != 'ready') ||
      (status == 'stale' && source != 'cache') ||
      (status == 'stale' && (error == null || error.isEmpty)) ||
      (source == 'live' && error != null) ||
      (error != null && (error.isEmpty || !_isSafeRuntimeText(error))) ||
      value.segments.any(
        (segment) =>
            segment.id <= BigInt.zero ||
            segment.day.trim().isEmpty ||
            segment.startTime.trim().isEmpty ||
            segment.endTime.trim().isEmpty ||
            !_isSafeRuntimeText(segment.day) ||
            !_isSafeRuntimeText(segment.startTime) ||
            !_isSafeRuntimeText(segment.endTime),
      ) ||
      value.segments.map((segment) => segment.id).toSet().length !=
          value.segments.length) {
    throw StateError('图书馆时段来源未确认，请稍后重试');
  }
  return value;
}

bool _validateLibraryAreas(Iterable<LibraryArea> values, [Set<BigInt>? seen]) {
  final ids = seen ?? <BigInt>{};
  for (final area in values) {
    if (area.id <= BigInt.zero ||
        area.name.trim().isEmpty ||
        !_isSafeRuntimeText(area.name) ||
        !_isSafeOptionalRuntimeText(area.nameMerge) ||
        !_isSafeOptionalRuntimeText(area.englishName) ||
        !_isSafeOptionalRuntimeText(area.englishNameMerge) ||
        !ids.add(area.id) ||
        !_validateLibraryAreas(area.childAreas, ids)) {
      return false;
    }
  }
  return true;
}

/// Read-only classroom availability backed by the authenticated INFO/WebVPN
/// session. The building selector remains Rust-owned; Flutter can only use the
/// index returned by the validated building directory.
abstract interface class ClassroomRuntimeGateway {
  Future<List<ClassroomBuilding>> loadClassroomBuildings();

  Future<ClassroomStateResult> loadClassroomState({
    required int buildingIndex,
    required int weekNumber,
  });
}

/// Read-only dormitory electricity data backed by the authenticated
/// INFO/WebVPN session. The response structures and session proof stay in Rust.
abstract interface class ElectricityRuntimeGateway {
  Future<ElectricityRemainder> loadElectricityRemainder();

  Future<ElectricityPaymentHistory> loadElectricityPaymentHistory();
}

/// Read-only INFO capabilities backed by the authenticated Rust service
/// session.  Keeping this optional preserves the deterministic fake gateways
/// used by the authentication and overview tests.
abstract interface class InfoNewsRuntimeGateway {
  Future<InfoNewsPage> loadInfoNews({
    required int page,
    required int pageSize,
    String? sourceId,
    String? channelId,
  });

  Future<InfoNewsDetail> loadInfoNewsDetail({required String articleId});

  Future<InfoNewsPage> searchInfoNews({
    required int page,
    required String keyword,
    String? channelFilterLabel,
    bool exactMatch = false,
  });
}

/// Optional source-aware INFO detail capability. Legacy fake gateways can
/// continue to expose [InfoNewsRuntimeGateway] only; the Rust-backed runtime
/// implements this interface so the detail view can render cache provenance.
abstract interface class InfoNewsDetailResultRuntimeGateway {
  Future<InfoNewsDetailResult> loadInfoNewsDetailResult({
    required String articleId,
  });
}

/// Read-only Learn announcements backed by the same authenticated Rust
/// runtime as courses and assignments. The course list is loaded first so the
/// UI can only submit a course ID returned by Learn itself.
abstract interface class LearnAnnouncementsRuntimeGateway {
  Future<List<LearnCourse>> loadLearnCourses();

  Future<List<LearnAnnouncement>> loadLearnAnnouncements({
    required String courseId,
  });
}

/// Optional source-aware Learn announcement capability. Legacy fake gateways
/// can continue implementing only `LearnAnnouncementsRuntimeGateway`; the
/// production Rust gateway exposes this envelope so stale data is never
/// presented as live.
abstract interface class LearnAnnouncementListRuntimeGateway {
  Future<LearnAnnouncementList> loadLearnAnnouncementList({
    required String courseId,
  });
}

/// Optional source-aware capability implemented by the production Rust
/// gateway.  Keeping it separate lets small deterministic test gateways retain
/// the legacy list method while production pages can render live/cache/stale
/// provenance without inventing it in Flutter.
abstract interface class LearnCourseListRuntimeGateway {
  Future<LearnCourseList> loadLearnCourseList();
}

/// Independent network service capabilities. TUNet and USEREG credentials
/// are never represented by these DTOs; they remain inside Rust.
abstract interface class NetworkRuntimeGateway {
  Future<TunetNetworkStatus> loadTunetStatus();

  Future<TunetNetworkStatus> disconnectTunet();

  Future<UseregAccount> loadUseregAccount();

  Future<UseregBalance> loadUseregBalance();

  Future<List<UseregDevice>> loadUseregDevices();

  Future<CampusRuntimeStatus> disconnectUseregDevice({required int index});
}

class FrbCampusRuntimeGateway
    implements
        CampusRuntimeGateway,
        CampusRuntimeStatusSource,
        SemesterScheduleRuntimeGateway,
        AcademicStageInferenceRuntimeGateway,
        CampusServiceSessionRuntimeGateway,
        registrar.RegistrarRuntimeGateway,
        UseregRuntimeGateway,
        CampusReadRuntimeGateway,
        LibraryDirectoryResultRuntimeGateway,
        ClassroomRuntimeGateway,
        ClassroomBuildingsResultRuntimeGateway,
        ElectricityRuntimeGateway,
        ElectricityRemainderResultRuntimeGateway,
        ElectricityPaymentHistoryResultRuntimeGateway,
        CampusCardAccountResultRuntimeGateway,
        CampusCardTransactionsResultRuntimeGateway,
        InfoNewsRuntimeGateway,
        InfoNewsDetailResultRuntimeGateway,
        LearnAnnouncementsRuntimeGateway,
        LearnAnnouncementListRuntimeGateway,
        LearnCourseListRuntimeGateway,
        NetworkRuntimeGateway {
  FrbCampusRuntimeGateway(this._runtime);

  final runtime_api.CampusRuntime _runtime;
  late final _lifecycle = RuntimeOperationLifecycle(
    readStatus: () async =>
        validateCampusRuntimeStatus(await _runtime.status()),
  );

  @override
  Stream<CampusRuntimeStatus> get statusChanges => _lifecycle.changes;

  @override
  void disposeLifecycle() => _lifecycle.dispose();

  @override
  Future<CampusRuntimeStatus> status() async =>
      validateCampusRuntimeStatus(await _runtime.status());

  @override
  Future<CampusRuntimeStatus> login({
    required String username,
    required String password,
    bool? graduate,
    bool stageSelectionExplicit = false,
    bool trustDevice = false,
    bool rememberCredentials = true,
  }) async => validateCampusRuntimeStatus(
    await _lifecycle.run(
      () => _runtime.login(
        username: username,
        password: password,
        graduate: graduate,
        stageSelectionExplicit: stageSelectionExplicit,
        trustDevice: trustDevice,
        rememberCredentials: rememberCredentials,
      ),
      sessionBoundary: true,
    ),
  );

  @override
  Future<bool?> inferAcademicStage({required String username}) {
    return runtime_api.inferAcademicStage(username: username);
  }

  @override
  Future<CampusRuntimeStatus> sendSecondFactorCode({
    required String method,
  }) async => validateCampusRuntimeStatus(
    await _lifecycle.run(() => _runtime.sendSecondFactorCode(method: method)),
  );

  @override
  Future<CampusRuntimeStatus> completeSecondFactor({
    required String method,
    required String verificationCode,
  }) async => validateCampusRuntimeStatus(
    await _lifecycle.run(
      () => _runtime.completeSecondFactor(
        method: method,
        verificationCode: verificationCode,
      ),
    ),
  );

  @override
  Future<CampusOverviewFacade> loadOverview({required String date}) =>
      _runLearnRuntimeOperation(
        () => _lifecycle.run(
          () => _runtime.loadOverview(date: date),
          accountBound: true,
        ),
      );

  @override
  Future<CampusSemesterSchedule> loadSemesterSchedule() async {
    // Rust owns the cache-first decision.  A fresh or stale verified calendar
    // must be readable after a restart without an eager Learn/Registrar
    // handoff from Flutter; a cache miss is established lazily by the Rust
    // read path through the shared transport.
    return _lifecycle.run(
      () => _runtime.loadSemesterSchedule(),
      accountBound: true,
    );
  }

  @override
  Future<CampusGradeReport> loadGrades() async {
    // Do not establish Registrar before this call.  Rust can return a
    // validated account/stage/semester cache without any network request and
    // will establish the service only when a live read is actually needed.
    final report = await _lifecycle.run(
      () => _runtime.loadGrades(),
      accountBound: true,
    );
    return registrar.validateRegistrarGradeReport(report);
  }

  @override
  Future<CampusGradeReport> loadRegistrarGrades() => loadGrades();

  @override
  Future<CampusExamReport> loadExams({
    required String startDate,
    required String endDate,
  }) async {
    // As with grades, cache validation and any lazy Registrar handoff belong
    // to Rust.  Flutter must not turn a cache read into an authentication
    // request before the backend sees the requested operation.
    final report = await _lifecycle.run(
      () => _runtime.loadExams(startDate: startDate, endDate: endDate),
      accountBound: true,
    );
    return registrar.validateRegistrarExamReport(report);
  }

  /// Calls the independently verified undergraduate exam page.  The Rust
  /// bridge retains the legacy date parameters, but this Registrar adapter
  /// intentionally supplies empty values because the page has no confirmed
  /// date-filter contract.
  @override
  Future<CampusExamReport> loadRegistrarUndergraduateExams() =>
      loadExams(startDate: '', endDate: '');

  @override
  Future<InfoNewsPage> loadInfoNews({
    required int page,
    required int pageSize,
    String? sourceId,
    String? channelId,
  }) async => validateInfoNewsPage(
    await _lifecycle.run(
      () => _runtime.loadInfoNews(
        page: page,
        pageSize: pageSize,
        sourceId: sourceId,
        channelId: channelId,
      ),
      accountBound: true,
    ),
  );

  @override
  Future<InfoNewsDetail> loadInfoNewsDetail({required String articleId}) =>
      _lifecycle.run(
        () => _runtime.loadInfoNewsDetail(articleId: articleId),
        accountBound: true,
      );

  @override
  Future<InfoNewsDetailResult> loadInfoNewsDetailResult({
    required String articleId,
  }) async {
    final result = await _lifecycle.run(
      () => _runtime.loadInfoNewsDetailResult(articleId: articleId),
      accountBound: true,
    );
    return validateInfoNewsDetailResult(result, requestedArticleId: articleId);
  }

  @override
  Future<InfoNewsPage> searchInfoNews({
    required int page,
    required String keyword,
    String? channelFilterLabel,
    bool exactMatch = false,
  }) async => validateInfoNewsPage(
    await _lifecycle.run(
      () => _runtime.searchInfoNews(
        page: page,
        keyword: keyword,
        channelFilterLabel: channelFilterLabel,
        exactMatch: exactMatch,
      ),
      accountBound: true,
    ),
  );

  @override
  Future<List<LearnCourse>> loadLearnCourses() async {
    final payload = await loadLearnCourseList();
    return payload.courses;
  }

  @override
  Future<LearnCourseList> loadLearnCourseList() async {
    final payload = await _runLearnRuntimeOperation(
      () =>
          _lifecycle.run(() => _runtime.loadLearnCourses(), accountBound: true),
    );
    return validateLearnCourseList(payload);
  }

  @override
  Future<List<LearnAnnouncement>> loadLearnAnnouncements({
    required String courseId,
  }) async {
    // The Rust read path validates the course id, reuses a verified course
    // cache when possible, and establishes Learn only when the live read is
    // actually needed.  Flutter must not turn a cache-aware read into an
    // unconditional handoff first.
    final announcements = await _runLearnRuntimeOperation(
      () => _lifecycle.run(
        () => _runtime.loadLearnAnnouncements(courseId: courseId),
        accountBound: true,
      ),
    );
    return validateLearnAnnouncements(announcements, courseId: courseId);
  }

  @override
  Future<LearnAnnouncementList> loadLearnAnnouncementList({
    required String courseId,
  }) async {
    final payload = await _runLearnRuntimeOperation(
      () => _lifecycle.run(
        () => _runtime.loadLearnAnnouncementList(courseId: courseId),
        accountBound: true,
      ),
    );
    return validateLearnAnnouncementList(payload, courseId: courseId);
  }

  @override
  Future<TunetNetworkStatus> loadTunetStatus() =>
      _lifecycle.run(() => _runtime.loadTunetStatus());

  @override
  Future<TunetNetworkStatus> disconnectTunet() =>
      _lifecycle.run(() => _runtime.disconnectTunet());

  @override
  Future<UseregAccount> loadUseregAccount() =>
      _lifecycle.run(() => _runtime.loadUseregAccount());

  @override
  Future<UseregBalance> loadUseregBalance() =>
      _lifecycle.run(() => _runtime.loadUseregBalance());

  @override
  Future<List<UseregDevice>> loadUseregDevices() =>
      _lifecycle.run(() => _runtime.loadUseregDevices());

  @override
  Future<CampusRuntimeStatus> disconnectUseregDevice({
    required int index,
  }) async => validateCampusRuntimeStatus(
    await _lifecycle.run(() => _runtime.disconnectUseregDevice(index: index)),
  );

  /// Loads the catalog from the same opaque Rust runtime that owns the
  /// authenticated cookies and service session registry.
  @override
  Future<CampusServiceCatalog> serviceCatalog() =>
      _lifecycle.run(() => _runtime.serviceCatalog());

  /// Performs the independent TUNet login inside the Rust runtime.  The
  /// primary identity password never participates in this request.
  @override
  Future<CampusRuntimeStatus> loginTunet({
    required String username,
    required String password,
  }) async => validateCampusRuntimeStatus(
    await _lifecycle.run(
      () => _runtime.loginTunet(username: username, password: password),
    ),
  );

  /// Retries a service handoff with the already authenticated identity
  /// session.  The service key is presentation metadata; session material
  /// stays inside the opaque Rust runtime.
  @override
  Future<CampusRuntimeStatus> establishServiceSession({
    required String service,
  }) async => validateCampusRuntimeStatus(
    await _lifecycle.run(
      () => _runtime.establishServiceSession(service: service),
    ),
  );

  @override
  Future<CampusRuntimeStatus> logout() async => validateCampusRuntimeStatus(
    await _lifecycle.run(() => _runtime.logout(), sessionBoundary: true),
  );

  @override
  Future<UseregCaptcha> startUseregLogin({
    required String username,
    required String password,
  }) async {
    final result = await _lifecycle.run(
      () => _runtime.startUseregLogin(username: username, password: password),
    );
    return UseregCaptcha.fromBridge(result);
  }

  @override
  Future<UseregCaptcha> refreshUseregCaptcha() async {
    final result = await _lifecycle.run(() => _runtime.refreshUseregCaptcha());
    return UseregCaptcha.fromBridge(result);
  }

  @override
  Future<CampusRuntimeStatus> completeUseregLogin({
    required String verifyCode,
    String? smsCode,
  }) async {
    final result = await _lifecycle.run(
      () => _runtime.completeUseregLogin(
        verifyCode: verifyCode,
        smsCode: smsCode,
      ),
    );
    return validateCampusRuntimeStatus(result);
  }

  @override
  Future<LibraryAreaTree> loadLibraryAreaTree() =>
      _lifecycle.run(() => _runtime.loadLibraryAreaTree(), accountBound: true);

  @override
  Future<LibraryAreaTreeResult> loadLibraryAreaTreeResult() async =>
      validateLibraryAreaTreeResult(
        await _lifecycle.run(
          () => _runtime.loadLibraryAreaTreeResult(),
          accountBound: true,
        ),
      );

  @override
  Future<LibraryDaySegments> loadLibraryDaySegments({
    required BigInt sectionId,
  }) => _lifecycle.run(
    () => _runtime.loadLibraryDaySegments(sectionId: sectionId),
    accountBound: true,
  );

  @override
  Future<LibraryDaySegmentsResult> loadLibraryDaySegmentsResult({
    required BigInt sectionId,
  }) async => validateLibraryDaySegmentsResult(
    await _lifecycle.run(
      () => _runtime.loadLibraryDaySegmentsResult(sectionId: sectionId),
      accountBound: true,
    ),
    sectionId,
  );

  @override
  Future<LibrarySeatAvailability> loadLibrarySeats({
    required BigInt areaId,
    required BigInt segmentId,
    required String day,
    required String startTime,
    required String endTime,
  }) => _lifecycle.run(
    () => _runtime.loadLibrarySeats(
      areaId: areaId,
      segmentId: segmentId,
      day: day,
      startTime: startTime,
      endTime: endTime,
    ),
    accountBound: true,
  );

  @override
  Future<LibrarySocketStatuses> loadLibrarySocketStatus({
    required BigInt sectionId,
  }) => _lifecycle.run(
    () => _runtime.loadLibrarySocketStatus(sectionId: sectionId),
    accountBound: true,
  );

  @override
  Future<CampusCardAccount> loadCampusCardAccount() => _lifecycle.run(
    () => _runtime.loadCampusCardAccount(),
    accountBound: true,
  );

  @override
  Future<CampusCardAccountResult> loadCampusCardAccountResult() async =>
      validateCampusCardAccountResult(
        await _lifecycle.run(
          () => _runtime.loadCampusCardAccountResult(),
          accountBound: true,
        ),
      );

  @override
  Future<CampusCardTransactionReport> loadCampusCardTransactions({
    required String startDate,
    required String endDate,
  }) => _lifecycle.run(
    () => _runtime.loadCampusCardTransactions(
      startDate: startDate,
      endDate: endDate,
    ),
    accountBound: true,
  );

  @override
  Future<CampusCardTransactionsResult> loadCampusCardTransactionsResult({
    required String startDate,
    required String endDate,
    String transactionType = 'any',
  }) async {
    final result = await _lifecycle.run(
      () => _runtime.loadCampusCardTransactionsResult(
        startDate: startDate,
        endDate: endDate,
        transactionType: transactionType,
      ),
      accountBound: true,
    );
    return validateCampusCardTransactionsResult(
      result,
      startDate: startDate,
      endDate: endDate,
      transactionType: transactionType,
    );
  }

  @override
  Future<List<ClassroomBuilding>> loadClassroomBuildings() => _lifecycle.run(
    () => _runtime.loadClassroomBuildings(),
    accountBound: true,
  );

  @override
  Future<ClassroomBuildingsResult> loadClassroomBuildingsResult() async =>
      validateClassroomBuildingsResult(
        await _lifecycle.run(
          () => _runtime.loadClassroomBuildingsResult(),
          accountBound: true,
        ),
      );

  @override
  Future<ClassroomStateResult> loadClassroomState({
    required int buildingIndex,
    required int weekNumber,
  }) => _lifecycle.run(
    () => _runtime.loadClassroomState(
      buildingIndex: buildingIndex,
      weekNumber: weekNumber,
    ),
    accountBound: true,
  );

  @override
  Future<ElectricityRemainder> loadElectricityRemainder() => _lifecycle.run(
    () => _runtime.loadElectricityRemainder(),
    accountBound: true,
  );

  @override
  Future<ElectricityRemainderResult> loadElectricityRemainderResult() async =>
      validateElectricityRemainderResult(
        await _lifecycle.run(
          () => _runtime.loadElectricityRemainderResult(),
          accountBound: true,
        ),
      );

  @override
  Future<ElectricityPaymentHistory> loadElectricityPaymentHistory() =>
      _lifecycle.run(
        () => _runtime.loadElectricityPaymentHistory(),
        accountBound: true,
      );

  @override
  Future<ElectricityPaymentHistoryResult>
  loadElectricityPaymentHistoryResult() async =>
      validateElectricityPaymentHistoryResult(
        await _lifecycle.run(
          () => _runtime.loadElectricityPaymentHistoryResult(),
          accountBound: true,
        ),
      );
}

/// Ask Rust to discover the current Learn semester after authentication. The
/// value is a mode, not a production semester ID; Rust validates the returned
/// ID against Learn's live current-semester and semester-list responses before
/// using it for courses and overview data.
const defaultCampusSemester = 'auto';

Future<CampusRuntimeGateway> createDefaultCampusRuntime() async {
  final runtime = await runtime_api.createRuntime(
    semester: defaultCampusSemester,
    graduate: false,
    cachePath: '',
  );
  // Runtime owns session hydration.  A restored snapshot only revalidates the
  // shared portal here; Learn/Registrar/other service handoffs remain lazy so
  // Rust can serve an already verified cache without an eager network chain.
  await runtime.resumeRestoredSession();
  return FrbCampusRuntimeGateway(runtime);
}
