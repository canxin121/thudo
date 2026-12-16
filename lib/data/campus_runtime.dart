import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:thudo/src/rust/assessment_read.dart' as assessment_api;
import 'package:thudo/src/rust/bank_read.dart' as bank_api;
import 'package:thudo/src/rust/campus_card_read.dart' as card_api;
import 'package:thudo/src/rust/invoice_read.dart' as invoice_api;
import 'package:thudo/src/rust/library_read.dart' as library_api;
import 'package:thudo/src/rust/protocol.dart' as protocol_api;
import 'package:thudo/src/rust/reserves_read.dart' as reserves_api;
import 'package:thudo/src/rust/sports_write.dart' as sports_api;
import 'package:thudo/src/rust/api/academic.dart' as academic_api;
import 'package:thudo/src/rust/api/campus.dart' as campus_api;
import 'package:flutter_rust_bridge/flutter_rust_bridge_for_generated.dart' as frb;
import 'package:thudo/core/refresh_policy.dart';
import 'package:thudo/core/service_data_sync.dart';
import 'package:thudo/core/webview/campus_webview_models.dart';
import 'package:thudo/src/rust/api/experience.dart' as experience_api;
import 'package:thudo/src/rust/api/extra_services.dart' as extra_services_api;
import 'package:thudo/src/rust/api/runtime.dart' as runtime_api;
import 'package:thudo/src/rust/api/schedule.dart' as schedule_api;
import 'package:thudo/src/rust/api/service_catalog.dart' as service_catalog_api;
import 'package:thudo/src/rust/api/thos.dart' as thos_api;

import 'app_storage_layout.dart';
import 'campus_clock.dart' show campusDate;

import 'registrar_repository.dart' as registrar;
import 'campus_native_bridge.dart';
import 'runtime_lifecycle.dart';
import 'experience_preferences.dart';
import 'money_format.dart';
export 'runtime_lifecycle.dart' show CampusRuntimeStatusSource;

typedef CampusRuntimeStatus = runtime_api.CampusRuntimeStatusDto;
typedef RuntimeReadPolicy = runtime_api.RuntimeReadPolicy;
typedef CampusOverviewFacade = campus_api.CampusOverviewFacadeDto;
typedef ThosPending = thos_api.ThosPendingDto;
typedef ThosTask = thos_api.ThosTaskDto;
typedef ThosTaskList = thos_api.ThosTaskListDto;
typedef ThosPhaseSteps = thos_api.ThosPhaseStepsDto;
typedef ThosPhaseStep = thos_api.ThosPhaseStepDto;
typedef ThosPhaseStepItem = thos_api.ThosPhaseStepItemDto;
typedef ThosServices = thos_api.ThosServicesDto;
typedef ThosService = thos_api.ThosServiceDto;
typedef CampusSemesterSchedule = campus_api.CampusSemesterScheduleDto;
typedef ScheduleWorkspace = schedule_api.ScheduleWorkspaceDto;
typedef ScheduleCourseLink = schedule_api.ScheduleCourseLinkDto;
typedef ScheduleEdit = schedule_api.ScheduleEditDto;
typedef CampusGrade = academic_api.CampusGradeDto;
typedef CampusGradeReport = academic_api.CampusGradeReportDto;
typedef CampusExam = runtime_api.CampusExamDto;
typedef CampusExamReport = runtime_api.CampusExamReportDto;
typedef InfoNewsPage = runtime_api.InfoNewsPageDto;
typedef InfoNewsItem = runtime_api.InfoNewsItemDto;
typedef InfoNewsDetail = runtime_api.InfoNewsDetailDto;
typedef InfoNewsDetailResult = runtime_api.InfoNewsDetailResultDto;
typedef InfoNewsCatalog = runtime_api.InfoNewsCatalogDto;
typedef InfoNewsFilter = runtime_api.InfoNewsFilterDto;
typedef InfoNewsFavorites = runtime_api.InfoNewsFavoritesDto;
typedef InfoNewsSubscriptions = runtime_api.InfoNewsSubscriptionsDto;
typedef InfoNewsSubscription = runtime_api.InfoNewsSubscriptionDto;
typedef LearnCourse = runtime_api.LearnCourseDto;
typedef LearnCourseList = runtime_api.LearnCourseListDto;
typedef LearnTermCalendar = runtime_api.LearnTermCalendarDto;
typedef LearnTerm = runtime_api.LearnTermDto;
typedef SchoolCalendar = runtime_api.SchoolCalendarDto;
typedef LearnAnnouncement = runtime_api.LearnAnnouncementDto;
typedef LearnAnnouncementList = runtime_api.LearnAnnouncementListDto;
typedef LearnAnnouncementSpan = runtime_api.LearnAnnouncementSpanDto;
typedef LearnAnnouncementBlock = runtime_api.LearnAnnouncementBlockDto;
typedef LearnAnnouncementAttachment = runtime_api.LearnAnnouncementAttachmentDto;
typedef LearnAnnouncementImage = runtime_api.LearnAnnouncementImageDto;
typedef LearnAnnouncementDetail = runtime_api.LearnAnnouncementDetailDto;
typedef AssessmentRef = assessment_api.AssessmentRef;
typedef AssessmentAnswersDto = runtime_api.AssessmentAnswersDto;
typedef AssessmentPersonAnswersDto = runtime_api.AssessmentPersonAnswersDto;
typedef AssessmentQuestionAnswerDto = runtime_api.AssessmentQuestionAnswerDto;
typedef AssessmentListResultDto = runtime_api.AssessmentListResultDto;
typedef AssessmentFormViewDto = runtime_api.AssessmentFormViewDto;
typedef ProgramCompletionResultDto = runtime_api.ProgramCompletionResultDto;
typedef PhysicalExamResultDto = runtime_api.PhysicalExamResultDto;
typedef ThosCourseScoreDto = thos_api.ThosCourseScoreDto;
typedef GraduateIncomeResultDto = runtime_api.GraduateIncomeResultDto;
typedef BankLedger = bank_api.BankLedger;
typedef BankPaymentLedgerResultDto = runtime_api.BankPaymentLedgerResultDto;
typedef InvoiceRef = invoice_api.InvoiceRef;
typedef InvoiceListResultDto = runtime_api.InvoiceListResultDto;
typedef InvoiceDocumentResultDto = runtime_api.InvoiceDocumentResultDto;
typedef SportsResourcesResultDto = runtime_api.SportsResourcesResultDto;
typedef SportsRecordsResultDto = runtime_api.SportsRecordsResultDto;
typedef SportsCaptchaDto = sports_api.SportsCaptcha;
typedef ReservesRef = reserves_api.ReservesRef;
typedef ReservesBookItemDto = runtime_api.ReservesBookItemDto;
typedef ReservesSearchItemsResultDto = runtime_api.ReservesSearchItemsResultDto;
typedef ReservesDetailResultDto = runtime_api.ReservesDetailResultDto;
typedef LibraryRoomCatalogResultDto = runtime_api.LibraryRoomCatalogResultDto;
typedef LibraryRoomRecordsResultDto = runtime_api.LibraryRoomRecordsResultDto;
typedef LearnFile = runtime_api.LearnFileDto;
typedef LearnFileList = runtime_api.LearnFileListDto;
typedef LearnFileCategory = runtime_api.LearnFileCategoryDto;
typedef LearnFileCategoryList = runtime_api.LearnFileCategoryListDto;
typedef LearnFileDownload = runtime_api.LearnFileDownloadDto;
typedef LearnDiscussion = runtime_api.LearnDiscussionDto;
typedef LearnDiscussionList = runtime_api.LearnDiscussionListDto;
typedef LearnHomework = runtime_api.LearnHomeworkDto;
typedef LearnHomeworkList = runtime_api.LearnHomeworkListDto;
typedef LearnHomeworkDetail = runtime_api.LearnHomeworkDetailDto;
typedef LearnHomeworkAttachment = runtime_api.LearnHomeworkAttachmentDto;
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
typedef CampusCardAccount = card_api.CampusCardAccountDto;
typedef CampusCardTransactionReport = card_api.CampusCardTransactionReport;
typedef LibraryArea = library_api.LibraryAreaDto;
typedef LibraryAreaTree = library_api.LibraryAreaTreeDto;
typedef LibraryDaySegment = library_api.LibraryDaySegmentDto;
typedef LibraryDaySegments = library_api.LibraryDaySegmentsDto;
typedef LibraryAreaTreeResult = runtime_api.LibraryAreaTreeResultDto;
typedef LibraryDaySegmentsResult = runtime_api.LibraryDaySegmentsResultDto;
typedef LibrarySeatAvailability = library_api.LibrarySeatAvailabilityDto;
typedef LibrarySeatBrowseResult = runtime_api.LibrarySeatBrowseResultDto;
typedef LibrarySocketStatuses = library_api.LibrarySocketStatusesDto;
typedef LibrarySocketStatusRecord = library_api.LibrarySocketStatusRecordDto;
typedef LibrarySocketState = library_api.LibrarySocketState;
typedef LibraryReservation = runtime_api.LibraryReservationDto;
typedef LibraryReservations = runtime_api.LibraryReservationsDto;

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
  if (!_validInfoNewsItems(value.items, value.empty)) {
    throw StateError('INFO 新闻列表响应未确认，请稍后重试');
  }
  if (!hasProvenance) {
    return value;
  }
  const sources = {'live', 'cache'};
  const statuses = {'ready', 'stale'};
  if (!{'list', 'search', 'subscription'}.contains(feed) ||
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

bool _validInfoNewsItems(List<InfoNewsItem> items, bool empty) =>
    items.length <= 5000 &&
    !items.any(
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
    ) &&
    items.map((item) => item.id).toSet().length == items.length &&
    items.isEmpty == empty;

InfoNewsFavorites validateInfoNewsFavorites(InfoNewsFavorites value) {
  if (value.source != 'live' ||
      value.status != 'ready' ||
      !_isTimestamp(value.generatedAt) ||
      !_validInfoNewsItems(value.items, value.empty) ||
      value.items.any((item) => !item.favorited)) {
    throw StateError('INFO 收藏新闻数据未确认，请稍后重试');
  }
  return value;
}

InfoNewsSubscriptions validateInfoNewsSubscriptions(
  InfoNewsSubscriptions value,
) {
  bool safe(String text, {bool empty = false}) =>
      (empty || text.trim().isNotEmpty) &&
      text.length <= 512 &&
      !text.contains(RegExp(r'[<>]')) &&
      _isSafeRuntimeText(text);
  if (value.source != 'live' ||
      value.status != 'ready' ||
      !_isTimestamp(value.generatedAt) ||
      value.rules.length > 1000 ||
      value.rules.any(
        (rule) =>
            !safe(rule.title) ||
            !RegExp(r'^[0-9a-f]{32}$').hasMatch(rule.selector) ||
            !safe(rule.keyword, empty: true) ||
            rule.sources.length > 100 ||
            rule.channels.length > 100 ||
            rule.sources.any((source) => !safe(source)) ||
            rule.channels.any((channel) => !safe(channel)),
      )) {
    throw StateError('INFO 新闻订阅数据未确认，请稍后重试');
  }
  return value;
}

InfoNewsCatalog validateInfoNewsCatalog(InfoNewsCatalog value) {
  bool safe(String text) =>
      text.trim().isNotEmpty && _isSafeRuntimeText(text) && text.length <= 256;
  bool validOptions(List<InfoNewsFilter> options) =>
      options.length <= 1000 &&
      options.map((option) => option.id).toSet().length == options.length &&
      options.every(
        (option) =>
            safe(option.id) &&
            safe(option.label) &&
            option.id.length <= 128 &&
            !option.id.contains(RegExp(r'[\s/\\?#&=]')),
      );
  final channelError = value.channelError?.trim();
  if (value.source != 'live' ||
      !{'ready', 'partial'}.contains(value.status) ||
      !_isTimestamp(value.generatedAt) ||
      !validOptions(value.sources) ||
      !validOptions(value.channels) ||
      (value.status == 'ready' && channelError != null) ||
      (value.status == 'partial' &&
          (value.sources.isEmpty ||
              channelError == null ||
              channelError.isEmpty ||
              !_isSafeRuntimeText(channelError)))) {
    throw StateError('INFO 新闻来源与栏目数据格式未确认，请稍后重试');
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
  // Rust's pinned legacy article policies allow no title; the page uses the
  // already-verified list title. Non-empty content and provenance are still
  // required, and no title/content is invented at this boundary.
  if (id.isEmpty ||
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

/// The dates and teaching-week calculation come from Rust. Flutter checks
/// only the finite bridge shape before showing a claimed live term timeline.
LearnTermCalendar validateLearnTermCalendar(LearnTermCalendar value) {
  final day = RegExp(r'^\d{4}-\d{2}-\d{2}$');
  bool validDay(String text) {
    final parsed = DateTime.tryParse(text);
    return day.hasMatch(text) &&
        parsed != null &&
        parsed.toIso8601String().startsWith(text);
  }

  bool validTerm(LearnTerm term) =>
      RegExp(r'^\d{4}-\d{4}-[123]$').hasMatch(term.id) &&
      term.label.trim().isNotEmpty &&
      _isSafeRuntimeText(term.label) &&
      validDay(term.startDate) &&
      validDay(term.endDate) &&
      validDay(term.firstDay) &&
      term.weekCount >= 1 &&
      term.weekCount <= 80 &&
      DateTime.parse(
        term.startDate,
      ).isBefore(DateTime.parse(term.endDate).add(const Duration(days: 1))) &&
      !DateTime.parse(term.firstDay).isAfter(DateTime.parse(term.endDate));
  final ids = [value.current.id, ...value.upcoming.map((term) => term.id)];
  if (value.source != 'live' ||
      value.status != 'ready' ||
      !_isTimestamp(value.generatedAt) ||
      !validTerm(value.current) ||
      value.upcoming.length > 8 ||
      !value.upcoming.every(validTerm) ||
      ids.toSet().length != ids.length) {
    throw StateError('网络学堂学期日历数据未确认，请稍后重试');
  }
  return value;
}

SchoolCalendar validateSchoolCalendar(SchoolCalendar value) {
  final bytes = value.imageBytes;
  if (value.source != 'live' ||
      value.status != 'ready' ||
      !_isTimestamp(value.generatedAt) ||
      value.latestYear < 2000 ||
      value.latestYear > 2100 ||
      value.year < 2000 ||
      value.year > value.latestYear ||
      !const {'spring', 'autumn'}.contains(value.semester) ||
      !const {'zh', 'en'}.contains(value.language) ||
      bytes.length < 4 ||
      bytes.length > 12 * 1024 * 1024 ||
      bytes[0] != 0xff ||
      bytes[1] != 0xd8 ||
      bytes[bytes.length - 2] != 0xff ||
      bytes[bytes.length - 1] != 0xd9) {
    throw StateError('学校校历图片数据未确认，请稍后重试');
  }
  return value;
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

LearnFileList validateLearnFileList(
  LearnFileList value, {
  required String courseId,
}) {
  final ids = <String>{};
  if (courseId.trim().isEmpty ||
      value.courseId != courseId ||
      !_isSafeRuntimeText(value.courseId) ||
      value.source != 'live' ||
      value.status != (value.complete ? 'ready' : 'partial') ||
      value.complete != (value.error == null) ||
      (!value.complete && value.files.length != 200) ||
      (value.error != null &&
          (value.error!.trim().isEmpty || !_isSafeRuntimeText(value.error!))) ||
      !_isTimestamp(value.generatedAt) ||
      value.files.length > 200 ||
      value.files.any(
        (file) =>
            file.id.trim().isEmpty ||
            !ids.add(file.id) ||
            file.title.trim().isEmpty ||
            !_isSafeRuntimeText(file.id) ||
            !_isSafeRuntimeText(file.title) ||
            file.suggestedFilename.trim().isEmpty ||
            file.suggestedFilename.length > 255 ||
            file.suggestedFilename == '.' ||
            file.suggestedFilename == '..' ||
            file.suggestedFilename.contains(RegExp(r'[/\\]')) ||
            !_isSafeRuntimeText(file.suggestedFilename) ||
            (file.categorySelector != null &&
                (file.categorySelector!.trim().isEmpty ||
                    !_isSafeRuntimeText(file.categorySelector!))) ||
            ![
              file.description,
              file.size,
              file.uploadedAt,
              file.fileType,
            ].every(_isSafeOptionalRuntimeText),
      )) {
    throw StateError('网络学堂课程资料数据格式未确认，请稍后重试');
  }
  return value;
}

LearnFileDownload validateLearnFileDownload(
  LearnFileDownload value, {
  required String courseId,
  required String fileId,
}) {
  if (value.courseId != courseId ||
      value.fileId != fileId ||
      !_isSafeRuntimeText(value.courseId) ||
      !_isSafeRuntimeText(value.fileId) ||
      value.bytesWritten <= BigInt.zero ||
      value.bytesWritten > BigInt.from(512 * 1024 * 1024) ||
      !_isTimestamp(value.generatedAt) ||
      value.source != 'live' ||
      value.status != 'ready') {
    throw StateError('网络学堂资料下载结果未确认，请检查所选文件');
  }
  return value;
}

LearnDiscussionList validateLearnDiscussionList(
  LearnDiscussionList value, {
  required String courseId,
}) {
  final selectors = <String>{};
  if (courseId.trim().isEmpty ||
      value.courseId != courseId ||
      !_isSafeRuntimeText(value.courseId) ||
      value.source != 'live' ||
      value.status != (value.complete ? 'ready' : 'partial') ||
      value.complete != (value.error == null) ||
      (!value.complete && value.items.length != 200) ||
      value.items.length > 200 ||
      !_isTimestamp(value.generatedAt) ||
      (value.error != null &&
          (value.error!.trim().isEmpty || !_isSafeRuntimeText(value.error!))) ||
      value.items.any(
        (item) =>
            item.selector.trim().isEmpty ||
            !selectors.add(item.selector) ||
            !_isSafeRuntimeText(item.selector) ||
            item.title.trim().isEmpty ||
            !_isSafeRuntimeText(item.title) ||
            item.publisherName.trim().isEmpty ||
            !_isSafeRuntimeText(item.publisherName) ||
            item.publishedAt.trim().isEmpty ||
            !_isSafeRuntimeText(item.publishedAt) ||
            !_isSafeOptionalRuntimeText(item.lastReplyAt) ||
            item.replyCount < 0 ||
            item.replyCount > 1000000,
      )) {
    throw StateError('网络学堂课程讨论数据格式未确认，请稍后重试');
  }
  return value;
}

LearnFileCategoryList validateLearnFileCategoryList(
  LearnFileCategoryList value, {
  required String courseId,
}) {
  final selectors = <String>{};
  if (courseId.trim().isEmpty ||
      value.courseId != courseId ||
      !_isSafeRuntimeText(value.courseId) ||
      value.source != 'live' ||
      value.status != 'ready' ||
      !_isTimestamp(value.generatedAt) ||
      value.categories.length > 200 ||
      value.categories.any(
        (category) =>
            category.selector.trim().isEmpty ||
            category.title.trim().isEmpty ||
            !_isSafeRuntimeText(category.selector) ||
            !_isSafeRuntimeText(category.title) ||
            !selectors.add(category.selector),
      )) {
    throw StateError('网络学堂课程资料分类数据格式未确认，请稍后重试');
  }
  return value;
}

LearnHomeworkList validateLearnHomeworkList(
  LearnHomeworkList value, {
  required String courseId,
}) {
  final selectors = <String>{};
  if (courseId.trim().isEmpty ||
      value.courseId != courseId ||
      value.source != 'live' ||
      value.status != 'ready' ||
      !_isTimestamp(value.generatedAt) ||
      value.items.length >= 500 ||
      value.items.any(
        (item) =>
            item.selector.trim().isEmpty ||
            !selectors.add(item.selector) ||
            item.title.trim().isEmpty ||
            !_isSafeRuntimeText(item.selector) ||
            !_isSafeRuntimeText(item.title) ||
            !['pending', 'submitted', 'graded'].contains(item.state) ||
            !_isTimestamp(item.dueAt) ||
            (item.lateDueAt != null && !_isTimestamp(item.lateDueAt!)) ||
            (item.submittedAt != null && !_isTimestamp(item.submittedAt!)) ||
            (item.gradedAt != null && !_isTimestamp(item.gradedAt!)) ||
            (item.grade != null && !item.grade!.isFinite) ||
            !_isSafeOptionalRuntimeText(item.gradeLevel) ||
            !_isSafeOptionalRuntimeText(item.gradeDisplay) ||
            !_isSafeOptionalRuntimeText(item.graderName) ||
            !_isSafeOptionalRuntimeText(
              item.gradeContent,
              allowMultiline: true,
            ),
      )) {
    throw StateError('网络学堂课程作业数据格式未确认，请稍后重试');
  }
  return value;
}

LearnHomeworkDetail validateLearnHomeworkDetail(
  LearnHomeworkDetail value, {
  required String selector,
}) {
  if (value.selector != selector ||
      value.source != 'live' ||
      value.status != 'ready' ||
      !_isTimestamp(value.generatedAt) ||
      (value.grade != null && !value.grade!.isFinite) ||
      (value.gradedAt != null && !_isTimestamp(value.gradedAt!)) ||
      ![
        value.gradeLevel,
        value.gradeDisplay,
        value.graderName,
      ].every(_isSafeOptionalRuntimeText) ||
      ![
        value.description,
        value.answerContent,
        value.submittedContent,
        value.gradeContent,
      ].every(
        (text) => _isSafeOptionalRuntimeText(text, allowMultiline: true),
      ) ||
      value.attachments.length > 4 ||
      value.attachments.any(
        (file) =>
            ![
              'assignment',
              'answer',
              'submitted',
              'grade',
            ].contains(file.kind) ||
            file.name.trim().isEmpty ||
            !_isSafeRuntimeText(file.name) ||
            !_isSafeOptionalRuntimeText(file.size),
      )) {
    throw StateError('网络学堂作业详情数据格式未确认，请稍后重试');
  }
  return value;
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
    if (error is RuntimeOperationCancelled) {
      Error.throwWithStackTrace(error, stackTrace);
    }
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

class CampusLoginContinuation {
  const CampusLoginContinuation({
    this.useregUsername,
    this.useregCaptcha,
    this.issues = const [],
  });
  final String? useregUsername;
  final UseregCaptcha? useregCaptcha;
  final List<String> issues;
  bool get needsNetworkLogin => useregCaptcha != null;
}

abstract interface class LoginContinuationRuntimeGateway {
  Future<CampusLoginContinuation?> takeLoginContinuation();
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

typedef CampusAccountSession = runtime_api.CampusAccountSessionDto;
typedef CampusAccountSessions = runtime_api.CampusAccountSessionsDto;

/// Local evidence and independent account actions on the existing runtime.
abstract interface class CampusAccountManagementRuntimeGateway {
  Future<CampusAccountSessions> accountSessions();
  Future<CampusRuntimeStatus> logoutIdentity();
  Future<CampusAccountSessions> logoutUsereg();
}

/// Complete semester schedule reads are kept separate from the legacy
/// day-scoped overview contract. The production bridge implements this
/// capability; small test gateways do not need to fabricate a calendar.
abstract interface class SemesterScheduleRuntimeGateway {
  Future<CampusSemesterSchedule> loadSemesterSchedule();
}

abstract interface class ScheduleEditingRuntimeGateway {
  Future<ScheduleWorkspace> loadScheduleWorkspace();
  Future<ScheduleWorkspace> saveScheduleEvent(ScheduleEdit input);
  Future<ScheduleWorkspace> changeScheduleEvent({
    required String eventId,
    required String scope,
    required String action,
  });
  Future<ScheduleWorkspace> linkScheduleCourse({
    required String eventId,
    String? courseId,
    required bool automatic,
  });
}

/// Academic-stage inference is a Rust-owned rule. Keeping it as an optional
/// capability preserves the small fake runtimes used by unrelated Flutter
/// tests while the production bridge always implements it.
abstract interface class AcademicStageInferenceRuntimeGateway {
  Future<bool?> inferAcademicStage({required String username});
}

/// Status and scheduling hint only. All decisions about Cookie validation,
/// saved credentials, retry eligibility and backoff are made by Rust.
class SessionRecoveryResult {
  const SessionRecoveryResult({
    required this.status,
    this.retryAfter,
    this.requiresLogin = false,
  });
  final CampusRuntimeStatus status;
  final Duration? retryAfter;
  final bool requiresLogin;
}

abstract interface class SessionRecoveryRuntimeGateway {
  Future<SessionRecoveryResult> reconcileSession();
}

/// Local, account-scoped status hydration must not wait for an online probe.
/// Only gateways that implement this contract may use cache-first startup.
abstract interface class LocalSessionHydrationRuntimeGateway {
  Future<CampusRuntimeStatus> hydrateLocalSession();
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

/// Backend-owned lifecycle of an unfinished independent login. These fixed
/// states contain no credentials, URLs, CSRF values or Cookie material.
enum UseregLoginPhase { captchaReady, refreshRequired, restartRequired }

abstract interface class UseregLoginLifecycleRuntimeGateway {
  Future<UseregLoginPhase> useregLoginPhase();
  Future<void> cancelUseregLogin();
}

abstract interface class UseregEditableLoginRuntimeGateway {
  Future<void> updateUseregLoginCredentials({
    required String username,
    String? password,
  });
}

/// Optional read capabilities for services whose authenticated sessions are
/// owned by Rust. Keeping these methods separate preserves small fake runtime
/// implementations used by the authentication and overview tests.
abstract interface class CampusReadRuntimeGateway {
  /// Reads the stage-bound exam report. Rust selects the undergraduate exam
  /// page or the graduate calendar's complete confirmed semester window.
  /// Callers pass empty dates; no client-supplied date filter is supported.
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
  /// seat section discovered beneath a floor. An empty array means there
  /// are no reported statuses, not that the section physically has no sockets.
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

/// On-demand, server-bound seat directory levels. A root library is never a
/// selectable seat section; the Rust runtime checks each parent selector.
abstract interface class LibrarySeatDirectoryRuntimeGateway {
  Future<LibraryAreaTree> loadLibraryFloors({required BigInt libraryId});

  Future<LibraryAreaTree> loadLibrarySectionsForDay({
    required BigInt floorId,
    required int dayOffset,
  });

  Future<LibraryDaySegmentsResult> loadLibraryDaySegmentsForDayResult({
    required BigInt sectionId,
    required int dayOffset,
  });
}

/// Rust joins the live seat inventory and optional socket annotations by
/// seat ID. Socket failure is separate from the successful inventory result.
abstract interface class LibrarySeatBrowseRuntimeGateway {
  Future<LibrarySeatBrowseResult> loadLibrarySeatsWithSockets({
    required BigInt areaId,
    required BigInt segmentId,
    required String day,
    required String startTime,
    required String endTime,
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

/// Optional live catalog capability for server-provided news source and
/// channel filters. No fixed or front-end invented option list is accepted.
abstract interface class InfoNewsCatalogRuntimeGateway {
  Future<InfoNewsCatalog> loadInfoNewsCatalog();
}

abstract interface class InfoNewsPersonalRuntimeGateway {
  Future<InfoNewsSubscriptions> loadInfoNewsSubscriptions();
  Future<InfoNewsFavorites> loadInfoNewsFavorites();
  Future<InfoNewsPage> loadInfoNewsSubscriptionPage({
    required String selector,
    required int page,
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

abstract interface class LearnCalendarRuntimeGateway {
  Future<LearnTermCalendar> loadLearnTermCalendar();
}

abstract interface class SchoolCalendarRuntimeGateway {
  Future<SchoolCalendar> loadSchoolCalendar({
    int? year,
    required String semester,
    required String language,
  });
}

abstract interface class LearnFilesRuntimeGateway {
  Future<LearnFileList> loadLearnFiles({required String courseId});

  Future<LearnFileCategoryList> loadLearnFileCategories({
    required String courseId,
  });

  Future<LearnFileDownload> downloadLearnFile({
    required String courseId,
    required String fileId,
    required String outputPath,
  });
}

abstract interface class LearnDiscussionsRuntimeGateway {
  Future<LearnDiscussionList> loadLearnDiscussions({required String courseId});
}

abstract interface class LearnHomeworkRuntimeGateway {
  Future<LearnHomeworkList> loadLearnHomework({required String courseId});

  Future<LearnHomeworkDetail> loadLearnHomeworkDetail({
    required String selector,
  });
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

abstract interface class OverviewSnapshotRuntimeGateway {
  Future<CampusOverviewFacade?> peekOverview({required String date});
  Future<CampusOverviewFacade> refreshOverview({required String date});
}

abstract interface class ThosRuntimeGateway {
  Future<ThosPending> loadThosPending({bool forceRefresh = false});
  Future<ThosServices> loadThosServices({bool forceRefresh = false});
  Future<ThosTaskList> loadThosTaskList({
    required String kind,
    bool forceRefresh = false,
  });
  Future<ThosPhaseSteps> loadThosPhaseSteps({
    required String taskId,
    bool forceRefresh = false,
  });
}

/// Explicit one-time verification requested by the campus-card service.
/// The challenge, account binding and submission guard remain in Rust.
abstract interface class CampusCardPasswordRuntimeGateway {
  Future<bool> campusCardPasswordPending();
  Future<void> cancelCampusCardPassword();
  Future<CampusRuntimeStatus> completeCampusCardPassword(String password);
}

/// Optional stale-while-revalidate read policy gateway implemented by the
/// production Rust runtime. Callers can peek local verified cache instantly
/// with [RuntimeReadPolicy.cacheOnly] and force live upstream refreshes with
/// [RuntimeReadPolicy.refresh].
abstract interface class SwrPolicyRuntimeGateway {
  Future<ScheduleWorkspace> loadScheduleWorkspaceWithPolicy(
    RuntimeReadPolicy policy,
  );

  Future<CampusSemesterSchedule> loadSemesterScheduleWithPolicy(
    RuntimeReadPolicy policy,
  );

  Future<CampusGradeReport> loadRegistrarGradesWithPolicy(
    RuntimeReadPolicy policy,
  );

  Future<CampusExamReport> loadRegistrarExamsWithPolicy(
    RuntimeReadPolicy policy,
  );

  Future<LearnCourseList> loadLearnCoursesWithPolicy(
    RuntimeReadPolicy policy,
  );

  Future<LearnAnnouncementList> loadLearnAnnouncementListWithPolicy({
    required String courseId,
    required RuntimeReadPolicy policy,
  });

  Future<InfoNewsPage> loadInfoNewsWithPolicy({
    required int page,
    required int pageSize,
    String? sourceId,
    String? channelId,
    required RuntimeReadPolicy policy,
  });

  Future<CampusCardAccountResult> loadCampusCardAccountWithPolicy(
    RuntimeReadPolicy policy,
  );

  Future<CampusCardTransactionsResult> loadCampusCardTransactionsWithPolicy({
    required String startDate,
    required String endDate,
    String transactionType = 'any',
    required RuntimeReadPolicy policy,
  });

  Future<ElectricityRemainderResult> loadElectricityRemainderWithPolicy(
    RuntimeReadPolicy policy,
  );

  Future<ElectricityPaymentHistoryResult> loadElectricityHistoryWithPolicy(
    RuntimeReadPolicy policy,
  );

  Future<LibraryAreaTreeResult> loadLibraryAreaTreeWithPolicy(
    RuntimeReadPolicy policy,
  );

  Future<ClassroomBuildingsResult> loadClassroomBuildingsWithPolicy(
    RuntimeReadPolicy policy,
  );
}

abstract interface class LearnAnnouncementDetailRuntimeGateway {
  Future<LearnAnnouncementDetail> loadLearnAnnouncementDetail({
    required String courseId,
    required String announcementId,
    String? fallbackBodyHtml,
    String? fallbackAttachmentName,
  });

  Future<LearnAnnouncementImage> loadLearnAnnouncementImage({
    required String selector,
  });

  Future<LearnFileDownload> downloadLearnAnnouncementAttachment({
    required String selector,
    required String outputPath,
  });

  Future<bool> setLearnAnnouncementFavorite({
    required String courseId,
    required String announcementId,
    required bool favorited,
  });
}

/// Authenticated extra campus modules executed on the single shared
/// `CampusRuntime` session (zero secondary unauthenticated runtime).
abstract interface class ExtraCampusModulesRuntimeGateway {
  Future<ProgramCompletionResultDto> loadProgramCompletionResult();
  Future<PhysicalExamResultDto> loadPhysicalExamResult();
  Future<AssessmentListResultDto> loadAssessmentListResult();
  Future<AssessmentFormViewDto> loadAssessmentFormResult({
    required AssessmentRef reference,
  });
  Future<CampusRuntimeStatus> submitAssessmentFormDto({
    required AssessmentRef reference,
    required AssessmentAnswersDto answers,
  });
  Future<ThosCourseScoreDto> loadCourseScoreResult({required String courseId});

  Future<GraduateIncomeResultDto> loadGraduateIncomeResult({
    required String begin,
    required String end,
  });
  Future<BankPaymentLedgerResultDto> loadBankPaymentLedgerResult({
    required BankLedger ledger,
  });
  Future<InvoiceListResultDto> loadInvoiceListResult({required int page});
  Future<InvoiceDocumentResultDto> loadInvoiceDocumentResult({
    required InvoiceRef reference,
  });

  Future<SportsResourcesResultDto> loadSportsResourcesResult({
    required String gymId,
    required String itemId,
    required String date,
  });
  Future<SportsRecordsResultDto> loadSportsRecordsResult();
  Future<SportsCaptchaDto> loadSportsCaptcha();
  Future<CampusRuntimeStatus> bookSportsSlot({
    required String selector,
    required String captcha,
  });
  Future<CampusRuntimeStatus> cancelSportsReservation({
    required String selector,
  });

  Future<ReservesSearchItemsResultDto> loadReservesSearchItemsResult({
    required String bookName,
    required int page,
  });
  Future<ReservesDetailResultDto> loadReservesDetailResult({
    required ReservesRef reference,
  });
  Future<LibraryRoomCatalogResultDto> loadLibraryRoomCatalogResult();
  Future<LibraryRoomRecordsResultDto> loadLibraryRoomRecordsResult({
    required String begin,
    required String end,
  });
}

/// Authenticated WebView cookie handoff gateway backed by `CampusRuntime`.
abstract interface class WebViewSessionRuntimeGateway {
  Future<CampusWebViewSession> prepareWebviewSession({
    required String targetUrl,
  });
}

/// Safe read-only and reversible light-write campus actions exported from `CampusRuntime`.
abstract interface class SafeCampusActionsRuntimeGateway {
  Future<runtime_api.CourseSelectionSelectedResultDto>
  loadCourseSelectionSelected({String? term});

  Future<runtime_api.CourseCatalogSearchResultDto> searchCourseCatalog({
    required String query,
    String? term,
  });

  Future<runtime_api.DiscoverLibLoansResultDto> loadDiscoverLibMyLoans();

  Future<runtime_api.DiscoverLibRenewResultDto> renewDiscoverLibLoans({
    required List<String> loanIds,
  });

  Future<runtime_api.LibraryRoomBookResultDto> reserveLibraryRoom({
    required BigInt deviceId,
    required BigInt applicantAccNo,
    required String beginTime,
    required String endTime,
    required String topic,
    String? memo,
    required List<BigInt> memberAccNos,
  });

  Future<runtime_api.LibraryRoomCancelResultDto> cancelLibraryRoomReservation({
    required String uuid,
    BigInt? resvId,
  });

  Future<runtime_api.LearnAnnouncementReadResultDto>
  markLearnAnnouncementRead({
    required String courseId,
    required String announcementId,
  });

  Future<runtime_api.LearnWriteResultDto> createLearnDiscussionPost({
    required String courseId,
    required String title,
    required String content,
    String? boardId,
  });

  Future<runtime_api.LearnWriteResultDto> replyLearnDiscussion({
    required String courseId,
    required String topicId,
    required String content,
    String? parentReplyId,
  });

  Future<runtime_api.FullProgramResultDto> loadGraduateFullPlan();
}

/// Safe native library seat booking, cancellation, reservation listing, and
/// socket reporting operations exported from `CampusRuntime`.
abstract interface class LibrarySeatActionsRuntimeGateway {
  Future<CampusRuntimeStatus> bookLibrarySeat({
    required BigInt sectionId,
    required BigInt segmentId,
    required BigInt seatId,
  });

  Future<CampusRuntimeStatus> cancelLibraryBooking({required String selector});

  Future<LibraryReservations> loadLibraryReservations();

  Future<CampusRuntimeStatus> setLibrarySocketState({
    required BigInt sectionId,
    required BigInt seatId,
    required bool isAvailable,
  });
}

/// Safe native INFO news favorite and subscription mutations exported from
/// `CampusRuntime`.
abstract interface class InfoNewsMutationRuntimeGateway {
  Future<CampusRuntimeStatus> addInfoNewsFavorite({
    required BigInt generation,
    required String articleId,
  });

  Future<CampusRuntimeStatus> removeInfoNewsFavorite({
    required BigInt generation,
    required String articleId,
  });

  Future<CampusRuntimeStatus> addInfoNewsSubscription({
    String? channelId,
    String? sourceId,
    String? keyword,
  });

  Future<CampusRuntimeStatus> removeInfoNewsSubscription({
    required String selector,
  });
}

/// P2 read-only campus capabilities (Tsinghua Cloud libraries/dir, Student Mail
/// read-only inbox/detail, Career job postings, New Tsinghua Hall event detail).
abstract interface class P2ReadOnlyCampusRuntimeGateway {
  Future<runtime_api.CloudLibrariesResultDto> loadCloudLibraries();

  Future<runtime_api.CloudDirEntriesResultDto> listCloudDir({
    required String repoId,
    required String path,
  });

  Future<runtime_api.MailFoldersResultDto> loadMailFolders();

  Future<runtime_api.MailMessagesResultDto> loadMailMessages({
    required int fid,
    required int limit,
  });

  Future<runtime_api.MailDetailResultDto> loadMailDetail({required String mid});

  Future<runtime_api.CareerJobsResultDto> loadCareerJobs({required int page});

  Future<runtime_api.HallEventDetailResultDto> loadHallEventDetail({
    required String eventId,
  });
}

/// P3 extended safe read-only & light-action gateway (Yuketang, Discover Library,
/// Cloud search/download/shares, Mail profile & read/flag, Sports credit/history/period,
/// Course Selection wish list, Career search, Reserves search, per-service 2FA).
abstract interface class P3CampusRuntimeGateway {
  Future<runtime_api.YuketangCoursesResultDto> loadYuketangCourses();

  Future<runtime_api.YuketangActivitiesResultDto> loadYuketangActivities({
    required BigInt classroomId,
    required int page,
    required int offset,
  });

  Future<runtime_api.YuketangReplayInfoResultDto> loadYuketangReplayInfo({
    required BigInt lessonId,
  });

  Future<runtime_api.YuketangPresentationDetailResultDto>
  loadYuketangPresentationDetail({required BigInt presentationId});

  Future<runtime_api.YuketangCardDetailResultDto> loadYuketangCardDetail({
    required BigInt classroomId,
    required BigInt cardId,
  });

  Future<runtime_api.DiscoverCatalogSearchResultDto> searchDiscoverCatalog({
    required String keyword,
    String? scope,
    String? sort,
    required int offset,
    required int pageSize,
  });

  Future<runtime_api.DiscoverAccountCountersResultDto>
  loadDiscoverAccountCounters();

  Future<runtime_api.DiscoverLibLoansResultDto> loadDiscoverLoanHistory({
    required int offset,
    required int bulk,
  });

  Future<runtime_api.DiscoverHoldsResultDto> loadDiscoverHolds();

  Future<runtime_api.DiscoverCancelHoldResultDto> cancelDiscoverHold({
    required String requestId,
  });

  Future<runtime_api.DiscoverFinesResultDto> loadDiscoverFines();

  Future<runtime_api.CloudSearchFilesResultDto> searchCloudFiles({
    required String query,
    String? repoId,
    int? page,
    int? perPage,
  });

  Future<runtime_api.CloudFileDownloadLinkResultDto> getCloudFileDownloadLink({
    required String repoId,
    required String path,
    required bool reuse,
  });

  Future<runtime_api.CloudFileDownloadResultDto> downloadCloudFile({
    required String repoId,
    required String path,
    required String outputPath,
  });

  Future<runtime_api.CloudFileUploadResultDto> uploadCloudFile({
    required String repoId,
    required String parentDir,
    required String localPath,
    String? fileName,
    required bool replace,
  });

  Future<runtime_api.CloudShareLinksResultDto> loadCloudShareLinks({
    String? repoId,
    String? path,
  });

  Future<runtime_api.MailUserProfileResultDto> loadMailUserProfile();

  Future<runtime_api.MailMutationResultDto> markMailRead({
    required List<String> mids,
    required bool read,
  });

  Future<runtime_api.MailMutationResultDto> markMailFlagged({
    required List<String> mids,
    required bool flagged,
  });

  Future<runtime_api.SportsVenueCreditResultDto> loadSportsVenueCredit({
    required int pageNum,
    required int pageSize,
  });

  Future<runtime_api.SportsVenueHistoryResultDto> loadSportsVenueHistory({
    required String year,
    required String startDate,
    required String endDate,
    required int pageNum,
    required int pageSize,
  });

  Future<runtime_api.SportsVenuePeriodAvailabilityResultDto>
  loadSportsVenuePeriodAvailability({
    required String sceneUuid,
    required String siteUuid,
    required String siteType,
    required String startDate,
    required String endDate,
    required String startTime,
    required String endTime,
  });

  Future<runtime_api.CourseSelectionSelectedResultDto>
  loadCourseSelectionWishList({String? term});

  Future<runtime_api.CareerJobsResultDto> searchCareerJobs({
    String? keyword,
    String? employer,
    String? location,
    String? jobType,
    String? degree,
    required int page,
  });

  Future<runtime_api.ReservesSearchResultDto> loadReservesSearchResult({
    required String bookName,
    required int page,
  });

  Future<runtime_api.CampusRuntimeStatusDto> sendServiceSecondFactorCode({
    required String method,
  });

  Future<runtime_api.CampusRuntimeStatusDto> completeServiceSecondFactor({
    required String verificationCode,
  });

  Future<String> setSemester({required String semester});

  Future<protocol_api.AcademicStage> setAcademicStage({
    required protocol_api.AcademicStage stage,
  });

  Future<runtime_api.LearnAttachmentDownloadResultDto>
  downloadLearnAnnouncementAttachmentById({
    required String courseId,
    required String announcementId,
    required String savePath,
  });

  Future<runtime_api.InvoiceDocumentDownloadResultDto> downloadInvoiceDocument({
    required InvoiceRef reference,
    required String savePath,
  });

  Future<runtime_api.YuketangUserInfoResultDto> loadYuketangUserInfo();

  Future<runtime_api.YuketangPresentationDetailResultDto>
  loadYuketangLessonPresentationDetail({
    required BigInt lessonId,
    required BigInt presentationId,
  });

  Future<runtime_api.CloudSyncDiffResultDto> inspectCloudSyncDiff({
    required String syncDir,
    String? repoId,
  });

  Future<runtime_api.CloudSyncTransferResultDto> pushCloudSync({
    required String syncDir,
    String? repoId,
    required List<String> relativePaths,
  });

  Future<runtime_api.CloudSyncTransferResultDto> pullCloudSync({
    required String syncDir,
    String? repoId,
    required List<String> relativePaths,
  });
}

String _formatCloudLibraryBytes(BigInt bytes) {
  final value = bytes.toDouble();
  if (value < 1024) return '${bytes.toInt()} B';
  if (value < 1024 * 1024) {
    return '${(value / 1024).toStringAsFixed(1)} KB';
  }
  if (value < 1024 * 1024 * 1024) {
    return '${(value / (1024 * 1024)).toStringAsFixed(1)} MB';
  }
  return '${(value / (1024 * 1024 * 1024)).toStringAsFixed(2)} GB';
}

/// Builds the unified [ServiceGlanceData] summary for Tsinghua Cloud
/// (`extra_cloud`) from a [runtime_api.CloudLibrariesResultDto].
ServiceGlanceData? buildCloudLibrariesGlance(
  runtime_api.CloudLibrariesResultDto res,
) {
  if (res.error != null &&
      res.error!.trim().isNotEmpty &&
      res.libraries.isEmpty) {
    return null;
  }
  if (res.libraries.isEmpty) {
    return ServiceGlanceData(
      headline: '暂无资料库',
      detail: '点开进入清华云盘创建或同步文件',
      source: res.source,
      status: res.status,
      generatedAt: res.generatedAt,
      visualSpec: null,
    );
  }
  final sorted = List<runtime_api.CloudLibraryDto>.of(res.libraries)
    ..sort((a, b) => b.mtime.compareTo(a.mtime));
  final totalBytes = sorted.fold<BigInt>(
    BigInt.zero,
    (acc, lib) => acc + lib.size,
  );
  final usageLabel =
      totalBytes > BigInt.zero ? '已用 ${_formatCloudLibraryBytes(totalBytes)}' : null;
  final chips = <String>[
    for (final lib in sorted.take(2)) lib.name,
    if (sorted.length > 2) '+${sorted.length - 2}',
  ];
  return ServiceGlanceData(
    headline: '${sorted.length} 个资料库',
    detail: usageLabel != null
        ? '$usageLabel · 最近：${sorted.first.name}'
        : '最近：${sorted.first.name}',
    source: res.source,
    status: res.status,
    generatedAt: res.generatedAt,
    visualSpec: GlanceChipsSpec(
      chips: chips,
      headerChip: usageLabel ?? '云盘资料库',
    ),
  );
}

class FrbCampusRuntimeGateway
    implements
        P3CampusRuntimeGateway,
        P2ReadOnlyCampusRuntimeGateway,
        WebViewSessionRuntimeGateway,
        SafeCampusActionsRuntimeGateway,
        CampusRuntimeGateway,
        SwrPolicyRuntimeGateway,
        LearnAnnouncementDetailRuntimeGateway,
        ExtraCampusModulesRuntimeGateway,
        LoginContinuationRuntimeGateway,
        CampusAccountManagementRuntimeGateway,
        CampusCardPasswordRuntimeGateway,
        CampusRuntimeStatusSource,
        SessionRecoveryRuntimeGateway,
        LocalSessionHydrationRuntimeGateway,
        OverviewSnapshotRuntimeGateway,
        ThosRuntimeGateway,
        ExperienceRuntimeGateway,
        WorkspacePrefetchRuntimeGateway,
        HomepageGlanceRuntimeGateway,
        SwrGlanceRuntimeGateway,
        SemesterScheduleRuntimeGateway,
        ScheduleEditingRuntimeGateway,
        AcademicStageInferenceRuntimeGateway,
        CampusServiceSessionRuntimeGateway,
        registrar.RegistrarRuntimeGateway,
        UseregRuntimeGateway,
        UseregLoginLifecycleRuntimeGateway,
        UseregEditableLoginRuntimeGateway,
        CampusReadRuntimeGateway,
        LibraryDirectoryResultRuntimeGateway,
        LibrarySeatDirectoryRuntimeGateway,
        LibrarySeatBrowseRuntimeGateway,
        LibrarySeatActionsRuntimeGateway,
        ClassroomRuntimeGateway,
        ClassroomBuildingsResultRuntimeGateway,
        ElectricityRuntimeGateway,
        ElectricityRemainderResultRuntimeGateway,
        ElectricityPaymentHistoryResultRuntimeGateway,
        CampusCardAccountResultRuntimeGateway,
        CampusCardTransactionsResultRuntimeGateway,
        InfoNewsRuntimeGateway,
        InfoNewsDetailResultRuntimeGateway,
        InfoNewsCatalogRuntimeGateway,
        InfoNewsPersonalRuntimeGateway,
        InfoNewsMutationRuntimeGateway,
        LearnAnnouncementsRuntimeGateway,
        LearnAnnouncementListRuntimeGateway,
        LearnCourseListRuntimeGateway,
        LearnCalendarRuntimeGateway,
        SchoolCalendarRuntimeGateway,
        LearnFilesRuntimeGateway,
        LearnDiscussionsRuntimeGateway,
        LearnHomeworkRuntimeGateway,
        NetworkRuntimeGateway {
  FrbCampusRuntimeGateway(this._runtime) {
    ServiceDataSyncBus.instance.addListener(_onSyncBusEvent);
  }

  final runtime_api.CampusRuntime _runtime;
  Future<CampusRuntimeStatus>? _inFlightStatus;
  final Map<String, ServiceGlanceData> _sessionGlanceMemory =
      <String, ServiceGlanceData>{};
  int _seenSyncResetGeneration = ServiceDataSyncBus.instance.resetGeneration;
  late final _lifecycle = RuntimeOperationLifecycle(
    readStatus: () async =>
        validateCampusRuntimeStatus(await _runtime.status()),
  );

  void _onSyncBusEvent() {
    final gen = ServiceDataSyncBus.instance.resetGeneration;
    if (gen != _seenSyncResetGeneration) {
      _seenSyncResetGeneration = gen;
      _sessionGlanceMemory.clear();
    }
  }

  ServiceGlanceData? _peekSessionGlance(String serviceId) {
    _onSyncBusEvent();
    return _sessionGlanceMemory[serviceId];
  }

  void _rememberSessionGlance(String serviceId, ServiceGlanceData glance) {
    _onSyncBusEvent();
    _sessionGlanceMemory[serviceId] = glance;
  }

  @override
  Stream<CampusRuntimeStatus> get statusChanges => _lifecycle.changes;

  @override
  void disposeLifecycle() {
    ServiceDataSyncBus.instance.removeListener(_onSyncBusEvent);
    _sessionGlanceMemory.clear();
    _lifecycle.dispose();
  }

  void _notifyServiceUpdatedIfLive(String serviceId, String? source) {
    if (source == 'live') {
      if (serviceId == 'library' || serviceId == 'extra_library_traffic') {
        ServiceDataSyncBus.instance.notifyMany(const [
          'library',
          'extra_library_traffic',
        ]);
      } else {
        ServiceDataSyncBus.instance.notifyUpdated(serviceId);
      }
    }
  }

  ServiceGlanceData _buildThosGlance(ThosPending pending) {
    final thosCount = pending.items.length;
    return ServiceGlanceData(
      headline: thosCount == 0 ? '暂无待办' : '$thosCount 项待办',
      detail: thosCount == 0 ? '办事大厅' : pending.items.first.title,
      source: pending.source,
      status: pending.status,
      generatedAt: pending.generatedAt,
      visualSpec: GlanceEventBadgeSpec(
        topLabel: '待办',
        mainLabel: '$thosCount',
        chipLabel: thosCount == 0
            ? '全部已清'
            : (thosCount <= 3 ? '待处理' : '待办较多'),
        highlight: thosCount > 3,
      ),
    );
  }

  ServiceGlanceData _buildTunetGlanceFromStatus(TunetNetworkStatus status) {
    final detail = status.signal.trim().isNotEmpty
        ? status.signal.trim()
        : status.state.trim();
    return ServiceGlanceData(
      headline: status.online ? '校园网已连接' : '校园网未连接',
      detail: detail,
      source: 'live',
      status: 'ready',
      generatedAt: DateTime.now().toUtc().toIso8601String(),
      visualSpec: GlancePulseSpec(
        online: status.online,
        statusLabel: status.online ? '已在线' : '未连接',
      ),
    );
  }

  ServiceGlanceData _buildUseregGlanceFromBalance(UseregBalance balance) {
    final used = balance.usedBytes.trim();
    final product = balance.productName.trim();
    final accountBalance = balance.accountBalance.trim();
    return normalizeUseregGlanceData(
      ServiceGlanceData(
        headline: used.isNotEmpty
            ? '已用 $used'
            : (accountBalance.isNotEmpty ? '余额 $accountBalance' : '校园网账户'),
        detail: [
          if (product.isNotEmpty) product,
          if (accountBalance.isNotEmpty) '余额 $accountBalance',
        ].join(' · '),
        source: 'live',
        status: 'ready',
        generatedAt: DateTime.now().toUtc().toIso8601String(),
      ),
    );
  }

  @override
  Future<CampusRuntimeStatus> status() {
    final existing = _inFlightStatus;
    if (existing != null) return existing;
    late final Future<CampusRuntimeStatus> future;
    future = Future<runtime_api.CampusRuntimeStatusDto>.sync(_runtime.status)
        .then(validateCampusRuntimeStatus)
        .whenComplete(() {
          if (identical(_inFlightStatus, future)) {
            _inFlightStatus = null;
          }
        });
    _inFlightStatus = future;
    return future;
  }

  @override
  Future<CampusRuntimeStatus> hydrateLocalSession() => status();

  @override
  Future<CampusLoginContinuation?> takeLoginContinuation() =>
      _lifecycle.run(() async {
        final value = await _runtime.takeLoginContinuation();
        if (value == null) return null;
        return CampusLoginContinuation(
          useregUsername: value.useregUsername,
          useregCaptcha: value.useregCaptcha == null
              ? null
              : UseregCaptcha.fromBridge(value.useregCaptcha!),
          issues: List.unmodifiable(value.issues),
        );
      }, accountBound: true);

  @override
  Future<SessionRecoveryResult> reconcileSession() => _lifecycle.run(
    () async {
      final status = validateCampusRuntimeStatus(
        await _runtime.resumeRestoredSession(),
      );
      final seconds = await _runtime.sessionRecoveryRetrySeconds();
      final requiresLogin = await _runtime.sessionRecoveryRequiresLogin();
      return SessionRecoveryResult(
        status: status,
        retryAfter: seconds == null ? null : Duration(seconds: seconds),
        requiresLogin: requiresLogin,
      );
    },
    coalesceKey: 'session-reconciliation',
    priority: RuntimeOperationPriority.interactive,
  );

  /// Tries the 0ms lock-free disk cache fast-lane first; if it misses or
  /// throws (for example before fast-cache context sync or when semester
  /// resolution depends on in-memory runtime state), falls back to the locked
  /// Rust runtime's [RuntimeReadPolicy.cacheOnly] reader without touching the
  /// network or Identity login.
  Future<T> _loadCacheOnlyFastThenRuntime<T>({
    required Future<T?> Function() fastPeek,
    required Future<T> Function() runtimeCacheOnly,
    required String coalesceKey,
  }) async {
    try {
      final fast = await fastPeek();
      if (fast != null) {
        return fast;
      }
    } catch (_) {
      // Fall back to the locked runtime cache-only reader below.
    }
    return _lifecycle.run(
      runtimeCacheOnly,
      accountBound: true,
      coalesceKey: coalesceKey,
      priority: RuntimeOperationPriority.interactive,
    );
  }

  /// Best-effort variant of [_loadCacheOnlyFastThenRuntime] for glance cards
  /// where a cache miss simply returns `null`.
  Future<T?> _peekCacheOnlyFastThenRuntime<T>({
    required Future<T?> Function() fastPeek,
    required Future<T> Function() runtimeCacheOnly,
    required String coalesceKey,
  }) async {
    try {
      return await _loadCacheOnlyFastThenRuntime(
        fastPeek: fastPeek,
        runtimeCacheOnly: runtimeCacheOnly,
        coalesceKey: coalesceKey,
      );
    } on Object {
      return null;
    }
  }

  @override
  Future<CampusOverviewFacade?> peekOverview({required String date}) async {
    try {
      final fast = await runtime_api.peekOverviewFast(date: date);
      if (fast != null) {
        return fast;
      }
    } catch (_) {
      // Fall back to the locked runtime snapshot read if fast-lane fails.
    }
    return _lifecycle.run(
      () => _runtime.peekOverview(date: date),
      accountBound: true,
      coalesceKey: 'overview-snapshot:$date',
      priority: RuntimeOperationPriority.interactive,
    );
  }

  @override
  Future<CampusOverviewFacade> refreshOverview({required String date}) async {
    final result = await _runLearnRuntimeOperation(
      () => _lifecycle.run(
        () => _runtime.refreshOverview(date: date),
        accountBound: true,
        coalesceKey: 'overview-refresh:$date',
      ),
    );
    if (result.source == 'live') {
      ServiceDataSyncBus.instance.notifyMany(const ['schedule', 'learn']);
    }
    return result;
  }

  @override
  Future<ThosPending> loadThosPending({bool forceRefresh = false}) async {
    final pending = await _lifecycle.run(
      () => _runtime.loadThosPending(forceRefresh: forceRefresh),
      accountBound: true,
      coalesceKey: 'thos-pending:$forceRefresh',
    );
    _rememberSessionGlance('thos', _buildThosGlance(pending));
    if (forceRefresh || pending.source == 'live') {
      ServiceDataSyncBus.instance.notifyUpdated('thos');
    }
    return pending;
  }

  @override
  Future<ThosServices> loadThosServices({bool forceRefresh = false}) async {
    final result = await _lifecycle.run(
      () => _runtime.loadThosServices(forceRefresh: forceRefresh),
      accountBound: true,
      coalesceKey: 'thos-services:$forceRefresh',
    );
    if (forceRefresh || result.source == 'live') {
      ServiceDataSyncBus.instance.notifyUpdated('thos');
    }
    return result;
  }

  @override
  Future<ThosTaskList> loadThosTaskList({
    required String kind,
    bool forceRefresh = false,
  }) async {
    final result = await _lifecycle.run(
      () => _runtime.loadThosTaskList(kind: kind, forceRefresh: forceRefresh),
      accountBound: true,
      coalesceKey: 'thos-task-list:$kind:$forceRefresh',
    );
    if (forceRefresh || result.source == 'live') {
      ServiceDataSyncBus.instance.notifyUpdated('thos');
    }
    return result;
  }

  @override
  Future<ThosPhaseSteps> loadThosPhaseSteps({
    required String taskId,
    bool forceRefresh = false,
  }) => _lifecycle.run(
    () =>
        _runtime.loadThosPhaseSteps(taskId: taskId, forceRefresh: forceRefresh),
    accountBound: true,
    coalesceKey: 'thos-phase-steps:$taskId:$forceRefresh',
  );

  DashboardPreferences _preferences(
    experience_api.ExperiencePreferencesDto value,
  ) => DashboardPreferences(
    compact: value.compact,
    autoRefresh: value.autoRefresh,
    preload: value.preload,
    sectionOrder: List.unmodifiable(value.sectionOrder),
    hiddenSections: List.unmodifiable(value.hiddenSections),
    pinnedServices: _migrateDefaultServicePins(value.pinnedServices),
  );

  List<String> _migrateDefaultServicePins(List<String> current) {
    final selected = current.toSet();
    const previousDefaults = [
      {'learn', 'library', 'campus_card', 'electricity'},
      {'learn', 'electricity', 'campus_card', 'info', 'classroom', 'library'},
    ];
    if (previousDefaults.any(
      (previous) =>
          selected.length == previous.length && selected.containsAll(previous),
    )) {
      // Expand only exact former defaults so saved custom selections keep
      // their own order and choices.
      return const DashboardPreferences().pinnedServices;
    }
    return List.unmodifiable(current);
  }

  @override
  Future<DashboardPreferences> loadExperiencePreferences() async =>
      _preferences(
        await _lifecycle.run(
          () => _runtime.loadExperiencePreferences(),
          accountBound: true,
          coalesceKey: 'experience-preferences',
          priority: RuntimeOperationPriority.interactive,
        ),
      );

  @override
  Future<DashboardPreferences> saveExperiencePreferences(
    DashboardPreferences value,
  ) async => _preferences(
    await _lifecycle.run(
      () => _runtime.saveExperiencePreferences(
        preferences: experience_api.ExperiencePreferencesDto(
          compact: value.compact,
          autoRefresh: value.autoRefresh,
          preload: value.preload,
          sectionOrder: value.sectionOrder,
          hiddenSections: value.hiddenSections,
          pinnedServices: value.pinnedServices,
        ),
      ),
      accountBound: true,
      priority: RuntimeOperationPriority.interactive,
    ),
  );

  @override
  void cancelQueuedPrefetch() => _lifecycle.cancelQueuedPrefetch();

  @override
  Future<ServiceGlanceData> loadServiceGlance(String serviceId) async {
    final result = await _loadServiceGlanceWithPolicy(
      serviceId,
      RuntimeReadPolicy.preferFreshCache,
    );
    if (result == null) {
      throw StateError('此服务没有已验证的首页摘要');
    }
    _notifyServiceUpdatedIfLive(serviceId, result.source);
    return result;
  }

  @override
  Future<ServiceGlanceData?> peekServiceGlance(String serviceId) async {
    try {
      return await _loadServiceGlanceWithPolicy(
        serviceId,
        RuntimeReadPolicy.cacheOnly,
      );
    } catch (_) {
      return null;
    }
  }

  @override
  Future<ServiceGlanceData> refreshServiceGlance(String serviceId) async {
    final result = await _loadServiceGlanceWithPolicy(
      serviceId,
      RuntimeReadPolicy.refresh,
    );
    if (result == null) {
      throw StateError('此服务没有已验证的首页摘要');
    }
    _notifyServiceUpdatedIfLive(serviceId, result.source);
    return result;
  }

  Future<ServiceGlanceData?> _loadServiceGlanceWithPolicy(
    String serviceId,
    RuntimeReadPolicy policy,
  ) async {
    final priority = switch (policy) {
      RuntimeReadPolicy.cacheOnly => RuntimeOperationPriority.interactive,
      RuntimeReadPolicy.refresh => RuntimeOperationPriority.foreground,
      RuntimeReadPolicy.preferFreshCache => RuntimeOperationPriority.prefetch,
    };
    switch (serviceId) {
      case 'usereg':
      case 'tunet':
        if (policy == RuntimeReadPolicy.cacheOnly) {
          return _peekSessionGlance(serviceId);
        }
        final value = await _lifecycle.run(
          () => _runtime.loadNetworkGlance(service: serviceId),
          accountBound: serviceId == 'usereg',
          coalesceKey: 'network-glance:$serviceId:${policy.name}',
          priority: priority,
        );
        if (serviceId == 'usereg') {
          final glance = normalizeUseregGlanceData(
            ServiceGlanceData(
              headline: value.headline,
              detail: value.detail,
              source: value.source,
              status: value.status,
              generatedAt: value.generatedAt,
            ),
          );
          _rememberSessionGlance('usereg', glance);
          return glance;
        }
        final offline =
            value.headline.contains('未连接') ||
            value.headline.contains('离线') ||
            value.headline.contains('断开') ||
            value.headline.contains('无法');
        final tunetGlance = ServiceGlanceData(
          headline: value.headline,
          detail: value.detail,
          source: value.source,
          status: value.status,
          generatedAt: value.generatedAt,
          visualSpec: GlancePulseSpec(
            online: !offline,
            statusLabel: offline ? '未连接' : '已在线',
          ),
        );
        _rememberSessionGlance('tunet', tunetGlance);
        return tunetGlance;
      case 'thos':
        if (policy == RuntimeReadPolicy.cacheOnly) {
          return _peekSessionGlance('thos');
        }
        final pending = await _lifecycle.run(
          () => _runtime.loadThosPending(
            forceRefresh: policy == RuntimeReadPolicy.refresh,
          ),
          accountBound: true,
          coalesceKey: 'thos-pending:${policy.name}',
          priority: priority,
        );
        final thosGlance = _buildThosGlance(pending);
        _rememberSessionGlance('thos', thosGlance);
        return thosGlance;
      case 'extra_cloud':
        if (policy == RuntimeReadPolicy.cacheOnly) {
          return _peekSessionGlance('extra_cloud');
        }
        final res = await _lifecycle.run(
          () => _runtime.loadCloudLibraries(),
          accountBound: true,
          coalesceKey: 'p2-cloud-libraries:${policy.name}',
          priority: priority,
        );
        final cloudGlance = buildCloudLibrariesGlance(res);
        if (cloudGlance != null) {
          _rememberSessionGlance('extra_cloud', cloudGlance);
        }
        return cloudGlance;
      case 'library':
        final raw = policy == RuntimeReadPolicy.cacheOnly
            ? await _peekCacheOnlyFastThenRuntime(
                fastPeek: runtime_api.peekLibraryAreasFast,
                runtimeCacheOnly: () => _runtime
                    .loadLibraryAreaTreeResultWithPolicy(policy: policy),
                coalesceKey: 'library-areas:${policy.name}',
              )
            : await _lifecycle.run(
                () => _runtime.loadLibraryAreaTreeResultWithPolicy(
                  policy: policy,
                ),
                accountBound: true,
                coalesceKey: 'library-areas:${policy.name}',
                priority: priority,
              );
        if (raw == null) return null;
        final value = validateLibraryAreaTreeResult(raw);
        final extraPolicy = switch (policy) {
          RuntimeReadPolicy.cacheOnly =>
            extra_services_api.ExtraReadPolicy.cacheOnly,
          RuntimeReadPolicy.refresh =>
            extra_services_api.ExtraReadPolicy.refresh,
          _ => extra_services_api.ExtraReadPolicy.preferFreshCache,
        };
        extra_services_api.LibraryTrafficDto? traffic;
        try {
          final resp = await extra_services_api
              .fetchLibraryTrafficWithPolicy(policy: extraPolicy);
          traffic = resp?.data;
        } catch (_) {
          // Non-fatal fallback for real-time library traffic.
        }
        final totalIn = traffic?.inLibraryCount;
        ({int available, int total, bool hasData}) areaCounts(
          library_api.LibraryAreaDto a,
        ) {
          final t = a.totalCount?.toInt() ?? 0;
          if (t > 0) {
            final avail = a.availableCount?.toInt() ??
                (a.unavailableSpace != null
                    ? (t - a.unavailableSpace!.toInt()).clamp(0, t)
                    : null);
            if (avail != null) {
              return (
                available: avail.clamp(0, t),
                total: t,
                hasData: true,
              );
            }
          }
          var sumAvail = 0;
          var sumTotal = 0;
          var anyData = false;
          for (final child in a.childAreas) {
            final c = areaCounts(child);
            if (c.hasData && c.total > 0) {
              sumAvail += c.available;
              sumTotal += c.total;
              anyData = true;
            }
          }
          return (available: sumAvail, total: sumTotal, hasData: anyData);
        }
        final withCounts = value.areas
            .map((a) => (area: a, counts: areaCounts(a)))
            .toList(growable: false);
        final preferredAreas = withCounts
            .where((e) => e.counts.hasData && e.counts.total > 0)
            .toList(growable: false);
        if (preferredAreas.isNotEmpty) {
          final topAreas = preferredAreas.take(3).map((e) {
            final avail = e.counts.available;
            final tot = e.counts.total;
            final ratio = (avail / tot).clamp(0.0, 1.0);
            return GlanceBarItem(
              label: e.area.name,
              ratio: ratio,
              valueLabel: '$avail/$tot',
            );
          }).toList(growable: false);
          final sumAvail = preferredAreas.fold<int>(
            0,
            (acc, e) => acc + e.counts.available,
          );
          final sumTotal = preferredAreas.fold<int>(
            0,
            (acc, e) => acc + e.counts.total,
          );
          return ServiceGlanceData(
            headline: totalIn != null
                ? '在馆 $totalIn 人 · 余座 $sumAvail'
                : '余座 $sumAvail / $sumTotal',
            detail: value.areas.take(2).map((area) => area.name).join(' · '),
            source: value.source,
            status: value.status,
            generatedAt: value.generatedAt,
            visualSpec: GlanceMultiBarSpec(
              items: topAreas,
              badgeText: totalIn != null
                  ? '在馆 $totalIn'
                  : '${value.areas.length} 个场馆',
            ),
          );
        }
        if (traffic != null && traffic.totalSeats > 0) {
          final usedRatio =
              (traffic.usedSeats / traffic.totalSeats).clamp(0.0, 1.0);
          final pct = (usedRatio * 100).round();
          final tone = usedRatio < 0.6
              ? 'success'
              : (usedRatio < 0.85 ? 'warning' : 'danger');
          return ServiceGlanceData(
            headline: '在馆 ${traffic.inLibraryCount} 人',
            detail:
                '余座 ${traffic.availableSeats} / ${traffic.totalSeats} · ${value.areas.length} 个场馆',
            source: value.source,
            status: value.status,
            generatedAt: value.generatedAt,
            visualSpec: GlanceDonutSpec(
              ratio: usedRatio,
              centerLabel: '$pct%',
              tone: tone,
            ),
          );
        }
        final venueChips = <String>[
          for (final area in value.areas.take(3)) area.name,
          if (value.areas.length > 3) '+${value.areas.length - 3}',
        ];
        return ServiceGlanceData(
          headline: totalIn != null
              ? '在馆 $totalIn 人 · ${value.areas.length} 个场馆'
              : value.areas.isEmpty
                  ? '暂无开放场馆'
                  : '${value.areas.length} 个场馆',
          detail: value.areas.isEmpty
              ? '当前无开放场馆信息'
              : '点开查看各馆实时余座与预约',
          source: value.source,
          status: value.status,
          generatedAt: value.generatedAt,
          visualSpec: venueChips.isEmpty
              ? null
              : GlanceChipsSpec(
                  chips: venueChips,
                  headerChip: totalIn != null ? '在馆 $totalIn' : '座位预约',
                ),
        );
      case 'classroom':
        final raw = policy == RuntimeReadPolicy.cacheOnly
            ? await _peekCacheOnlyFastThenRuntime(
                fastPeek: runtime_api.peekClassroomBuildingsFast,
                runtimeCacheOnly: () => _runtime
                    .loadClassroomBuildingsResultWithPolicy(policy: policy),
                coalesceKey: 'classroom-buildings:${policy.name}',
              )
            : await _lifecycle.run(
                () => _runtime.loadClassroomBuildingsResultWithPolicy(
                  policy: policy,
                ),
                accountBound: true,
                coalesceKey: 'classroom-buildings:${policy.name}',
                priority: priority,
              );
        if (raw == null) return null;
        final value = validateClassroomBuildingsResult(raw);
        final buildingChips = <String>[
          for (final b in value.buildings.take(3)) b.name,
          if (value.buildings.length > 3) '+${value.buildings.length - 3}',
        ];
        final weekNumber = value.buildings.isNotEmpty &&
                value.buildings.first.weekNumber > 0
            ? value.buildings.first.weekNumber
            : null;
        return ServiceGlanceData(
          headline: '${value.buildings.length} 栋教学楼',
          detail: value.buildings.isEmpty
              ? '暂无可查询楼栋'
              : value.buildings.take(3).map((item) => item.name).join(' · '),
          source: value.source,
          status: value.status,
          generatedAt: value.generatedAt,
          visualSpec: buildingChips.isEmpty
              ? null
              : GlanceChipsSpec(
                  chips: buildingChips,
                  headerChip: weekNumber != null ? '第$weekNumber周' : null,
                ),
        );
      case 'info':
        final raw = policy == RuntimeReadPolicy.cacheOnly
            ? await _peekCacheOnlyFastThenRuntime(
                fastPeek: () =>
                    runtime_api.peekInfoNewsFast(page: 1, pageSize: 20),
                runtimeCacheOnly: () => _runtime.loadInfoNewsWithPolicyApi(
                  page: 1,
                  pageSize: 20,
                  policy: policy,
                ),
                coalesceKey: 'info-news:1:20:${policy.name}',
              )
            : await _lifecycle.run(
                () => _runtime.loadInfoNewsWithPolicyApi(
                  page: 1,
                  pageSize: 20,
                  policy: policy,
                ),
                accountBound: true,
                coalesceKey: 'info-news:1:20:${policy.name}',
                priority: priority,
              );
        if (raw == null) return null;
        final value = validateInfoNewsPage(raw);
        if (value.source == null ||
            value.status == null ||
            value.generatedAt == null) {
          throw StateError('校园资讯来源未确认');
        }
        GlanceVisualSpec? infoSpec;
        if (value.items.isNotEmpty) {
          final first = value.items.first;
          final dateMatch = RegExp(
            r'(?:\d{4}[-/.])?(\d{1,2})[-/.](\d{1,2})',
          ).firstMatch(first.publishedAt);
          final monthLabel = dateMatch != null
              ? '${int.parse(dateMatch.group(1)!)}月'
              : '最新';
          final dayLabel = dateMatch?.group(2)?.padLeft(2, '0');
          final rawChannel = first.channel.trim();
          final isOpaqueChannel =
              rawChannel.isEmpty ||
              RegExp(r'^[A-Za-z0-9_.\-]+$').hasMatch(rawChannel);
          final mainLabel =
              dayLabel ??
              (!isOpaqueChannel
                  ? rawChannel
                  : (first.source.trim().isNotEmpty
                        ? first.source.trim()
                        : '资讯'));
          final chipLabel = first.source.trim().isNotEmpty
              ? first.source.trim()
              : (!isOpaqueChannel && rawChannel != mainLabel
                    ? rawChannel
                    : null);
          infoSpec = GlanceEventBadgeSpec(
            topLabel: first.topped ? '置顶' : monthLabel,
            mainLabel: mainLabel,
            chipLabel: chipLabel,
            highlight: first.topped,
          );
        }
        return ServiceGlanceData(
          headline: value.items.isEmpty ? '暂无新资讯' : value.items.first.title,
          detail: value.items.length > 1 ? value.items[1].title : '校园资讯',
          source: value.source!,
          status: value.status!,
          generatedAt: value.generatedAt!,
          visualSpec: infoSpec,
        );
      case 'registrar':
        final raw = policy == RuntimeReadPolicy.cacheOnly
            ? await _peekCacheOnlyFastThenRuntime(
                fastPeek: runtime_api.peekGradesFast,
                runtimeCacheOnly: () =>
                    _runtime.loadGradesWithPolicy(policy: policy),
                coalesceKey: 'registrar-grades:${policy.name}',
              )
            : await _lifecycle.run(
                () => _runtime.loadGradesWithPolicy(policy: policy),
                accountBound: true,
                coalesceKey: 'registrar-grades:${policy.name}',
                priority: priority,
              );
        if (raw == null) return null;
        final value = registrar.validateRegistrarGradeReport(raw);
        if (value.source == null ||
            value.status == null ||
            value.generatedAt == null) {
          throw StateError('教务成绩来源未确认');
        }
        final graded = value.courses
            .where((course) => course.gradePoint != null)
            .toList(growable: false);
        final averageGradePoint = graded.isEmpty
            ? null
            : graded
                      .map((course) => course.gradePoint!)
                      .reduce((left, right) => left + right) /
                  graded.length;
        var examCount = 0;
        var examSuffix = '';
        try {
          final examReport = await _peekCacheOnlyFastThenRuntime(
            fastPeek: runtime_api.peekExamsFast,
            runtimeCacheOnly: () => _runtime.loadExamsWithPolicy(
              startDate: '',
              endDate: '',
              policy: RuntimeReadPolicy.cacheOnly,
            ),
            coalesceKey: 'registrar-exams:${RuntimeReadPolicy.cacheOnly.name}',
          );
          if (examReport != null && examReport.exams.isNotEmpty) {
            examCount = examReport.exams.length;
            examSuffix = ' · $examCount 场考试';
          }
        } catch (_) {
          // Non-fatal cache-only peek for upcoming exams.
        }
        final stage = value.stage == 'graduate' ? '研究生' : '本科';
        return ServiceGlanceData(
          headline: value.courses.isEmpty
              ? '暂无成绩记录'
              : averageGradePoint != null
              ? 'GPA ${averageGradePoint.toStringAsFixed(2)} · ${value.courses.length} 门'
              : '${value.courses.length} 门课程成绩',
          detail: '$stage成绩$examSuffix',
          source: value.source!,
          status: value.status!,
          generatedAt: value.generatedAt!,
          visualSpec: averageGradePoint != null
              ? GlanceArcGaugeSpec(
                  value: averageGradePoint,
                  maxValue: 4.0,
                  centerText: averageGradePoint.toStringAsFixed(2),
                  chipText: examCount > 0 ? '$examCount 场待考' : null,
                  chipWarning: examCount > 0,
                )
              : null,
        );
      case 'campus_card':
        final raw = policy == RuntimeReadPolicy.cacheOnly
            ? await _peekCacheOnlyFastThenRuntime(
                fastPeek: runtime_api.peekCampusCardAccountFast,
                runtimeCacheOnly: () => _runtime
                    .loadCampusCardAccountResultWithPolicy(policy: policy),
                coalesceKey: 'card-account:${policy.name}',
              )
            : await _lifecycle.run(
                () => _runtime.loadCampusCardAccountResultWithPolicy(
                  policy: policy,
                ),
                accountBound: true,
                coalesceKey: 'card-account:${policy.name}',
                priority: priority,
              );
        if (raw == null) return null;
        final value = validateCampusCardAccountResult(raw);
        final balanceYuan = value.account.balanceCents.toDouble() / 100.0;
        final isLowCard = value.account.balanceCents < 2000;
        GlanceVisualSpec cardSpec = GlanceThresholdBarSpec(
          value: balanceYuan,
          maxValue: 100.0,
          warningThreshold: 20.0,
          cautionThreshold: 50.0,
          isWarning: isLowCard,
        );
        try {
          final now = DateTime.now();
          final endDate = campusDate(now);
          final startDate = campusDate(now.subtract(const Duration(days: 30)));
          final txRes = await _lifecycle.run(
            () => _runtime.loadCampusCardTransactionsResultWithPolicy(
              startDate: startDate,
              endDate: endDate,
              transactionType: 'any',
              policy: RuntimeReadPolicy.cacheOnly,
            ),
            accountBound: true,
            coalesceKey: jsonEncode([
              'card-transactions-result',
              startDate,
              endDate,
              'any',
              RuntimeReadPolicy.cacheOnly.name,
            ]),
            priority: RuntimeOperationPriority.interactive,
          );
          final points = txRes.transactions
              .map((t) => t.postBalanceCents.toDouble() / 100.0)
              .toList(growable: false);
          if (points.length >= 2) {
            cardSpec = GlanceSparklineSpec(
              points: points
                  .take(12)
                  .toList(growable: false)
                  .reversed
                  .toList(growable: false),
              warningThreshold: 20.0,
              isWarning: isLowCard,
            );
          }
        } catch (_) {
          // Non-fatal 0ms cache-only peek for transaction sparkline.
        }
        return ServiceGlanceData(
          headline: formatCents(value.account.balanceCents),
          detail: isLowCard ? '余额偏低 · 校园卡' : '校园卡余额',
          source: value.source,
          status: value.status,
          generatedAt: value.generatedAt,
          visualSpec: cardSpec,
        );
      case 'electricity':
        final raw = policy == RuntimeReadPolicy.cacheOnly
            ? await _peekCacheOnlyFastThenRuntime(
                fastPeek: runtime_api.peekElectricityRemainderFast,
                runtimeCacheOnly: () => _runtime
                    .loadElectricityRemainderResultWithPolicy(policy: policy),
                coalesceKey: 'electricity-remainder:${policy.name}',
              )
            : await _lifecycle.run(
                () => _runtime.loadElectricityRemainderResultWithPolicy(
                  policy: policy,
                ),
                accountBound: true,
                coalesceKey: 'electricity-remainder:${policy.name}',
                priority: priority,
              );
        if (raw == null) return null;
        final value = validateElectricityRemainderResult(raw);
        final isLowElec = value.remainder < 20;
        return ServiceGlanceData(
          headline: formatYuanAmount(value.remainder),
          detail: isLowElec
              ? '电费偏低 · ${value.updateTime}'
              : '宿舍电费 · ${value.updateTime}',
          source: value.source,
          status: value.status,
          generatedAt: value.generatedAt,
          visualSpec: GlanceThresholdBarSpec(
            value: value.remainder,
            maxValue: 100.0,
            warningThreshold: 20.0,
            cautionThreshold: 50.0,
            isWarning: isLowElec,
          ),
        );
      case 'learn':
        final value = validateLearnCourseList(
          await _lifecycle.run(
            () => _runtime.loadLearnCoursesWithPolicy(policy: policy),
            accountBound: true,
            coalesceKey: 'learn-course-list:${policy.name}',
            priority: priority,
          ),
        );
        final courseKeys = value.courses
            .take(8)
            .map((c) => c.title)
            .toList(growable: false);
        final extraCourses = value.courses.length > 8
            ? value.courses.length - 8
            : 0;
        return ServiceGlanceData(
          headline: '${value.courses.length} 门在修课程',
          detail: value.courses.isEmpty
              ? '本学期暂无课程'
              : value.courses.take(2).map((course) => course.title).join(' · '),
          source: value.source,
          status: value.status,
          generatedAt: value.generatedAt,
          visualSpec: courseKeys.isEmpty
              ? null
              : GlanceCourseDotsSpec(
                  courseKeys: courseKeys,
                  extraCount: extraCourses,
                  badgeText: '${value.courses.length} 门',
                ),
        );
      default:
        throw StateError('此服务没有已验证的首页摘要');
    }
  }

  @override
  Future<void> prefetchCourses() async {
    // Overview has already proven Learn before the coordinator enables this.
    // Share the exact read with an opening Courses page; no Flutter data cache.
    final courses = validateLearnCourseList(
      await _lifecycle.run(
        () => _runtime.loadLearnCourses(),
        accountBound: true,
        coalesceKey: 'learn-course-list',
        priority: RuntimeOperationPriority.prefetch,
      ),
    );
    _notifyServiceUpdatedIfLive('learn', courses.source);
  }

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
  Future<CampusOverviewFacade> loadOverview({required String date}) async {
    final result = await _runLearnRuntimeOperation(
      () => _lifecycle.run(
        () => _runtime.loadOverview(date: date),
        accountBound: true,
        coalesceKey: 'overview:$date',
      ),
    );
    if (result.source == 'live') {
      ServiceDataSyncBus.instance.notifyMany(const ['schedule', 'learn']);
    }
    return result;
  }

  @override
  Future<CampusSemesterSchedule> loadSemesterSchedule() async {
    // Rust owns the cache-first decision.  A fresh or stale verified calendar
    // must be readable after a restart without an eager Learn/Registrar
    // handoff from Flutter; a cache miss is established lazily by the Rust
    // read path through the shared transport.
    final result = await _lifecycle.run(
      () => _runtime.loadSemesterSchedule(),
      accountBound: true,
      coalesceKey: 'semester-schedule',
    );
    _notifyServiceUpdatedIfLive('schedule', result.source);
    return result;
  }

  @override
  Future<ScheduleWorkspace> loadScheduleWorkspace() async {
    final result = await _lifecycle.run(
      () => _runtime.loadScheduleWorkspace(),
      accountBound: true,
      coalesceKey: 'schedule-workspace',
    );
    _notifyServiceUpdatedIfLive('schedule', result.schedule.source);
    return result;
  }

  @override
  Future<ScheduleWorkspace> saveScheduleEvent(ScheduleEdit input) async {
    final result = await _lifecycle.run(
      () => _runtime.saveScheduleEvent(input: input),
      accountBound: true,
    );
    ServiceDataSyncBus.instance.notifyUpdated('schedule');
    return result;
  }

  @override
  Future<ScheduleWorkspace> changeScheduleEvent({
    required String eventId,
    required String scope,
    required String action,
  }) async {
    final result = await _lifecycle.run(
      () => _runtime.changeScheduleEvent(
        eventId: eventId,
        scope: scope,
        action: action,
      ),
      accountBound: true,
    );
    ServiceDataSyncBus.instance.notifyUpdated('schedule');
    return result;
  }

  @override
  Future<ScheduleWorkspace> linkScheduleCourse({
    required String eventId,
    String? courseId,
    required bool automatic,
  }) async {
    final result = await _lifecycle.run(
      () => _runtime.linkScheduleCourse(
        eventId: eventId,
        courseId: courseId,
        automatic: automatic,
      ),
      accountBound: true,
    );
    ServiceDataSyncBus.instance.notifyUpdated('schedule');
    return result;
  }

  @override
  Future<CampusGradeReport> loadGrades() async {
    // Do not establish Registrar before this call.  Rust can return a
    // validated account/stage/semester cache without any network request and
    // will establish the service only when a live read is actually needed.
    final report = await _lifecycle.run(
      () => _runtime.loadGrades(),
      accountBound: true,
      coalesceKey: 'registrar-grades',
    );
    final validated = registrar.validateRegistrarGradeReport(report);
    _notifyServiceUpdatedIfLive('registrar', validated.source);
    return validated;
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
      coalesceKey: jsonEncode(['registrar-exams', startDate, endDate]),
    );
    final validated = registrar.validateRegistrarExamReport(report);
    _notifyServiceUpdatedIfLive('registrar', validated.source);
    return validated;
  }

  /// Legacy adapter name for the stage-bound Rust exam reader. Empty dates
  /// let Rust choose the verified undergraduate page or graduate term window.
  @override
  Future<CampusExamReport> loadRegistrarUndergraduateExams() =>
      loadExams(startDate: '', endDate: '');

  @override
  Future<InfoNewsPage> loadInfoNews({
    required int page,
    required int pageSize,
    String? sourceId,
    String? channelId,
  }) async {
    final validated = validateInfoNewsPage(
      await _lifecycle.run(
        () => _runtime.loadInfoNews(
          page: page,
          pageSize: pageSize,
          sourceId: sourceId,
          channelId: channelId,
        ),
        accountBound: true,
        coalesceKey: sourceId == null && channelId == null
            ? 'info-news:$page:$pageSize'
            : jsonEncode([
                'info-news-filtered',
                page,
                pageSize,
                sourceId,
                channelId,
              ]),
      ),
    );
    _notifyServiceUpdatedIfLive('info', validated.source);
    return validated;
  }

  @override
  Future<InfoNewsCatalog> loadInfoNewsCatalog() async =>
      validateInfoNewsCatalog(
        await _lifecycle.run(
          () => _runtime.loadInfoNewsCatalog(),
          accountBound: true,
          coalesceKey: 'info-news-catalog',
        ),
      );

  @override
  Future<InfoNewsSubscriptions> loadInfoNewsSubscriptions() async =>
      validateInfoNewsSubscriptions(
        await _lifecycle.run(
          () => _runtime.loadInfoNewsSubscriptions(),
          accountBound: true,
          coalesceKey: 'info-news-subscriptions',
        ),
      );

  @override
  Future<InfoNewsFavorites> loadInfoNewsFavorites() async =>
      validateInfoNewsFavorites(
        await _lifecycle.run(
          () => _runtime.loadInfoNewsFavorites(),
          accountBound: true,
          coalesceKey: 'info-news-favorites',
        ),
      );

  @override
  Future<InfoNewsPage> loadInfoNewsSubscriptionPage({
    required String selector,
    required int page,
  }) async {
    final result = validateInfoNewsPage(
      await _lifecycle.run(
        () => _runtime.loadInfoNewsSubscriptionPage(
          selector: selector,
          page: page,
        ),
        accountBound: true,
        coalesceKey: jsonEncode(['info-subscription-feed', selector, page]),
      ),
    );
    if (result.feed != 'subscription' ||
        result.source != 'live' ||
        result.status != 'ready') {
      throw StateError('INFO 订阅新闻来源未确认，请稍后重试');
    }
    return result;
  }

  @override
  Future<InfoNewsDetail> loadInfoNewsDetail({required String articleId}) =>
      _lifecycle.run(
        () => _runtime.loadInfoNewsDetail(articleId: articleId),
        accountBound: true,
        coalesceKey: jsonEncode(['info-detail', articleId]),
      );

  @override
  Future<InfoNewsDetailResult> loadInfoNewsDetailResult({
    required String articleId,
  }) async {
    final result = await _lifecycle.run(
      () => _runtime.loadInfoNewsDetailResult(articleId: articleId),
      accountBound: true,
      coalesceKey: jsonEncode(['info-detail-result', articleId]),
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
      coalesceKey: jsonEncode([
        'info-search',
        page,
        keyword,
        channelFilterLabel,
        exactMatch,
      ]),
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
      () => _lifecycle.run(
        () => _runtime.loadLearnCourses(),
        accountBound: true,
        coalesceKey: 'learn-course-list',
      ),
    );
    final validated = validateLearnCourseList(payload);
    _notifyServiceUpdatedIfLive('learn', validated.source);
    return validated;
  }

  @override
  Future<LearnTermCalendar> loadLearnTermCalendar() async {
    final payload = await _runLearnRuntimeOperation(
      () => _lifecycle.run(
        () => _runtime.loadLearnTermCalendar(),
        accountBound: true,
        coalesceKey: 'learn-term-calendar',
      ),
    );
    return validateLearnTermCalendar(payload);
  }

  @override
  Future<SchoolCalendar> loadSchoolCalendar({
    int? year,
    required String semester,
    required String language,
  }) async {
    final payload = await _runLearnRuntimeOperation(
      () => _lifecycle.run(
        () => _runtime.loadSchoolCalendar(
          year: year,
          semester: semester,
          language: language,
        ),
        accountBound: true,
        coalesceKey: 'school-calendar-$year-$semester-$language',
      ),
    );
    return validateSchoolCalendar(payload);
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
        coalesceKey: jsonEncode(['learn-announcements', courseId]),
      ),
    );
    final validated = validateLearnAnnouncements(
      announcements,
      courseId: courseId,
    );
    ServiceDataSyncBus.instance.notifyUpdated('learn');
    return validated;
  }

  @override
  Future<LearnAnnouncementList> loadLearnAnnouncementList({
    required String courseId,
  }) async {
    final payload = await _runLearnRuntimeOperation(
      () => _lifecycle.run(
        () => _runtime.loadLearnAnnouncementList(courseId: courseId),
        accountBound: true,
        coalesceKey: jsonEncode(['learn-announcement-list', courseId]),
      ),
    );
    return validateLearnAnnouncementList(payload, courseId: courseId);
  }

  @override
  Future<LearnFileList> loadLearnFiles({required String courseId}) async {
    final payload = await _runLearnRuntimeOperation(
      () => _lifecycle.run(
        () => _runtime.loadLearnFiles(courseId: courseId),
        accountBound: true,
        coalesceKey: jsonEncode(['learn-file-list', courseId]),
      ),
    );
    return validateLearnFileList(payload, courseId: courseId);
  }

  @override
  Future<LearnFileCategoryList> loadLearnFileCategories({
    required String courseId,
  }) async {
    final payload = await _runLearnRuntimeOperation(
      () => _lifecycle.run(
        () => _runtime.loadLearnFileCategories(courseId: courseId),
        accountBound: true,
        coalesceKey: jsonEncode(['learn-file-categories', courseId]),
      ),
    );
    return validateLearnFileCategoryList(payload, courseId: courseId);
  }

  @override
  Future<LearnFileDownload> downloadLearnFile({
    required String courseId,
    required String fileId,
    required String outputPath,
  }) async {
    final result = await _lifecycle.run(
      () => _runtime.downloadLearnFile(
        courseId: courseId,
        fileId: fileId,
        outputPath: outputPath,
      ),
      accountBound: true,
      priority: RuntimeOperationPriority.interactive,
    );
    return validateLearnFileDownload(
      result,
      courseId: courseId,
      fileId: fileId,
    );
  }

  @override
  Future<LearnDiscussionList> loadLearnDiscussions({
    required String courseId,
  }) async {
    final payload = await _lifecycle.run(
      () => _runtime.loadLearnDiscussions(courseId: courseId),
      accountBound: true,
      coalesceKey: jsonEncode(['learn-discussions', courseId]),
    );
    return validateLearnDiscussionList(payload, courseId: courseId);
  }

  @override
  Future<LearnHomeworkList> loadLearnHomework({
    required String courseId,
  }) async {
    final payload = await _runLearnRuntimeOperation(
      () => _lifecycle.run(
        () => _runtime.loadLearnHomework(courseId: courseId),
        accountBound: true,
        coalesceKey: jsonEncode(['learn-homework-list', courseId]),
      ),
    );
    return validateLearnHomeworkList(payload, courseId: courseId);
  }

  @override
  Future<LearnHomeworkDetail> loadLearnHomeworkDetail({
    required String selector,
  }) async {
    final payload = await _runLearnRuntimeOperation(
      () => _lifecycle.run(
        () => _runtime.loadLearnHomeworkDetail(selector: selector),
        accountBound: true,
        coalesceKey: jsonEncode(['learn-homework-detail', selector]),
      ),
    );
    return validateLearnHomeworkDetail(payload, selector: selector);
  }

  @override
  Future<TunetNetworkStatus> loadTunetStatus() async {
    final result = await _lifecycle.run(() => _runtime.loadTunetStatus());
    _rememberSessionGlance('tunet', _buildTunetGlanceFromStatus(result));
    ServiceDataSyncBus.instance.notifyUpdated('tunet');
    return result;
  }

  @override
  Future<TunetNetworkStatus> disconnectTunet() async {
    final result = await _lifecycle.run(() => _runtime.disconnectTunet());
    _rememberSessionGlance('tunet', _buildTunetGlanceFromStatus(result));
    ServiceDataSyncBus.instance.notifyUpdated('tunet');
    return result;
  }

  @override
  Future<UseregAccount> loadUseregAccount() async {
    final result = await _lifecycle.run(() => _runtime.loadUseregAccount());
    ServiceDataSyncBus.instance.notifyUpdated('usereg');
    return result;
  }

  @override
  Future<UseregBalance> loadUseregBalance() async {
    final result = await _lifecycle.run(() => _runtime.loadUseregBalance());
    _rememberSessionGlance('usereg', _buildUseregGlanceFromBalance(result));
    ServiceDataSyncBus.instance.notifyUpdated('usereg');
    return result;
  }

  @override
  Future<List<UseregDevice>> loadUseregDevices() async {
    final result = await _lifecycle.run(() => _runtime.loadUseregDevices());
    ServiceDataSyncBus.instance.notifyUpdated('usereg');
    return result;
  }

  @override
  Future<CampusRuntimeStatus> disconnectUseregDevice({
    required int index,
  }) async {
    final status = validateCampusRuntimeStatus(
      await _lifecycle.run(() => _runtime.disconnectUseregDevice(index: index)),
    );
    ServiceDataSyncBus.instance.notifyUpdated('usereg');
    return status;
  }

  /// Loads the catalog from the same opaque Rust runtime that owns the
  /// authenticated cookies and service session registry.
  @override
  Future<CampusServiceCatalog> serviceCatalog() => _lifecycle.run(
    () => _runtime.serviceCatalog(),
    coalesceKey: 'service-catalog',
    priority: RuntimeOperationPriority.interactive,
  );

  /// Performs the independent TUNet login inside the Rust runtime.  The
  /// primary identity password never participates in this request.
  @override
  Future<CampusRuntimeStatus> loginTunet({
    required String username,
    required String password,
  }) async {
    final status = validateCampusRuntimeStatus(
      await _lifecycle.run(
        () => _runtime.loginTunet(username: username, password: password),
      ),
    );
    ServiceDataSyncBus.instance.notifyUpdated('tunet');
    return status;
  }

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
  Future<CampusRuntimeStatus> logout() async {
    _sessionGlanceMemory.clear();
    ServiceRefreshCoordinator.instance.resetAll();
    ServiceDataSyncBus.instance.reset();
    return validateCampusRuntimeStatus(
      await _lifecycle.run(() => _runtime.logout(), sessionBoundary: true),
    );
  }

  @override
  Future<CampusAccountSessions> accountSessions() => _runtime.accountSessions();

  @override
  Future<bool> campusCardPasswordPending() =>
      _runtime.campusCardPasswordPending();

  @override
  Future<void> cancelCampusCardPassword() =>
      _lifecycle.run(_runtime.cancelCampusCardPassword);

  @override
  Future<CampusRuntimeStatus> completeCampusCardPassword(String password) =>
      _lifecycle.run(
        () => _runtime.completeCampusCardPassword(password: password),
      );

  @override
  Future<CampusRuntimeStatus> logoutIdentity() async {
    _sessionGlanceMemory.clear();
    ServiceDataSyncBus.instance.reset();
    return validateCampusRuntimeStatus(
      await _lifecycle.run(
        () => _runtime.logoutCampusAccount(),
        sessionBoundary: true,
      ),
    );
  }

  @override
  Future<CampusAccountSessions> logoutUsereg() async {
    final sessions = await _lifecycle.run(() => _runtime.logoutUsereg());
    _sessionGlanceMemory.remove('usereg');
    ServiceDataSyncBus.instance.notifyUpdated('usereg');
    return sessions;
  }

  @override
  Future<UseregLoginPhase> useregLoginPhase() async {
    final phase = await _lifecycle.run(() => _runtime.useregLoginPhase());
    return switch (phase) {
      'captcha_ready' => UseregLoginPhase.captchaReady,
      'refresh_required' => UseregLoginPhase.refreshRequired,
      'restart_required' => UseregLoginPhase.restartRequired,
      _ => throw StateError('网络自助登录状态未确认'),
    };
  }

  @override
  Future<void> cancelUseregLogin() =>
      _lifecycle.run(() => _runtime.cancelUseregLogin());

  @override
  Future<void> updateUseregLoginCredentials({
    required String username,
    String? password,
  }) => _lifecycle.run(
    () => _runtime.updateUseregLoginCredentials(
      username: username,
      password: password,
    ),
  );

  @override
  Future<UseregCaptcha> startUseregLogin({
    required String username,
    required String password,
  }) async {
    final result = await _lifecycle.run(
      () => _runtime.startUseregLoginWithOptions(
        username: username,
        password: password,
        rememberCredentials: true,
      ),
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
    final status = validateCampusRuntimeStatus(result);
    ServiceDataSyncBus.instance.notifyUpdated('usereg');
    return status;
  }

  @override
  Future<LibraryAreaTree> loadLibraryAreaTree() async {
    final result = await _lifecycle.run(
      () => _runtime.loadLibraryAreaTree(),
      accountBound: true,
      coalesceKey: 'library-areas-legacy',
    );
    ServiceDataSyncBus.instance.notifyUpdated('library');
    return result;
  }

  @override
  Future<LibraryAreaTreeResult> loadLibraryAreaTreeResult() async {
    final validated = validateLibraryAreaTreeResult(
      await _lifecycle.run(
        () => _runtime.loadLibraryAreaTreeResult(),
        accountBound: true,
        coalesceKey: 'library-areas',
      ),
    );
    _notifyServiceUpdatedIfLive('library', validated.source);
    return validated;
  }

  @override
  Future<LibraryAreaTree> loadLibraryFloors({required BigInt libraryId}) =>
      _lifecycle.run(
        () => _runtime.loadLibraryFloors(libraryId: libraryId),
        accountBound: true,
        coalesceKey: jsonEncode(['library-floors', libraryId.toString()]),
      );

  @override
  Future<LibraryAreaTree> loadLibrarySectionsForDay({
    required BigInt floorId,
    required int dayOffset,
  }) => _lifecycle.run(
    () => _runtime.loadLibrarySectionsForDay(
      floorId: floorId,
      dayOffset: dayOffset,
    ),
    accountBound: true,
    coalesceKey: jsonEncode([
      'library-sections',
      floorId.toString(),
      dayOffset,
    ]),
  );

  @override
  Future<LibraryDaySegmentsResult> loadLibraryDaySegmentsForDayResult({
    required BigInt sectionId,
    required int dayOffset,
  }) async => validateLibraryDaySegmentsResult(
    await _lifecycle.run(
      () => _runtime.loadLibraryDaySegmentsForDayResult(
        sectionId: sectionId,
        dayOffset: dayOffset,
      ),
      accountBound: true,
      coalesceKey: jsonEncode([
        'library-segments-for-day',
        sectionId.toString(),
        dayOffset,
      ]),
    ),
    sectionId,
  );

  @override
  Future<LibraryDaySegments> loadLibraryDaySegments({
    required BigInt sectionId,
  }) => _lifecycle.run(
    () => _runtime.loadLibraryDaySegments(sectionId: sectionId),
    accountBound: true,
    coalesceKey: jsonEncode(['library-segments', sectionId.toString()]),
  );

  @override
  Future<LibraryDaySegmentsResult> loadLibraryDaySegmentsResult({
    required BigInt sectionId,
  }) async => validateLibraryDaySegmentsResult(
    await _lifecycle.run(
      () => _runtime.loadLibraryDaySegmentsResult(sectionId: sectionId),
      accountBound: true,
      coalesceKey: jsonEncode([
        'library-segments-result',
        sectionId.toString(),
      ]),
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
  }) async {
    final result = await _lifecycle.run(
      () => _runtime.loadLibrarySeats(
        areaId: areaId,
        segmentId: segmentId,
        day: day,
        startTime: startTime,
        endTime: endTime,
      ),
      accountBound: true,
      coalesceKey: jsonEncode([
        'library-seats',
        areaId.toString(),
        segmentId.toString(),
        day,
        startTime,
        endTime,
      ]),
    );
    ServiceDataSyncBus.instance.notifyUpdated('library');
    return result;
  }

  @override
  Future<LibrarySeatBrowseResult> loadLibrarySeatsWithSockets({
    required BigInt areaId,
    required BigInt segmentId,
    required String day,
    required String startTime,
    required String endTime,
  }) => _lifecycle.run(
    () => _runtime.loadLibrarySeatsWithSockets(
      areaId: areaId,
      segmentId: segmentId,
      day: day,
      startTime: startTime,
      endTime: endTime,
    ),
    accountBound: true,
    coalesceKey: jsonEncode([
      'library-seats-with-sockets',
      areaId.toString(),
      segmentId.toString(),
      day,
      startTime,
      endTime,
    ]),
  );

  @override
  Future<LibrarySocketStatuses> loadLibrarySocketStatus({
    required BigInt sectionId,
  }) => _lifecycle.run(
    () => _runtime.loadLibrarySocketStatus(sectionId: sectionId),
    accountBound: true,
    coalesceKey: jsonEncode(['library-sockets', sectionId.toString()]),
  );

  @override
  Future<CampusCardAccount> loadCampusCardAccount() async {
    final result = await _lifecycle.run(
      () => _runtime.loadCampusCardAccount(),
      accountBound: true,
      coalesceKey: 'card-account-legacy',
    );
    ServiceDataSyncBus.instance.notifyUpdated('campus_card');
    return result;
  }

  @override
  Future<CampusCardAccountResult> loadCampusCardAccountResult() async {
    final validated = validateCampusCardAccountResult(
      await _lifecycle.run(
        () => _runtime.loadCampusCardAccountResult(),
        accountBound: true,
        coalesceKey: 'card-account',
      ),
    );
    _notifyServiceUpdatedIfLive('campus_card', validated.source);
    return validated;
  }

  @override
  Future<CampusCardTransactionReport> loadCampusCardTransactions({
    required String startDate,
    required String endDate,
  }) async {
    final result = await _lifecycle.run(
      () => _runtime.loadCampusCardTransactions(
        startDate: startDate,
        endDate: endDate,
      ),
      accountBound: true,
      coalesceKey: jsonEncode(['card-transactions', startDate, endDate]),
    );
    ServiceDataSyncBus.instance.notifyUpdated('campus_card');
    return result;
  }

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
      coalesceKey: jsonEncode([
        'card-transactions-result',
        startDate,
        endDate,
        transactionType,
      ]),
    );
    final validated = validateCampusCardTransactionsResult(
      result,
      startDate: startDate,
      endDate: endDate,
      transactionType: transactionType,
    );
    _notifyServiceUpdatedIfLive('campus_card', validated.source);
    return validated;
  }

  @override
  Future<List<ClassroomBuilding>> loadClassroomBuildings() async {
    final result = await _lifecycle.run(
      () => _runtime.loadClassroomBuildings(),
      accountBound: true,
      coalesceKey: 'classroom-buildings-legacy',
    );
    ServiceDataSyncBus.instance.notifyUpdated('classroom');
    return result;
  }

  @override
  Future<ClassroomBuildingsResult> loadClassroomBuildingsResult() async {
    final validated = validateClassroomBuildingsResult(
      await _lifecycle.run(
        () => _runtime.loadClassroomBuildingsResult(),
        accountBound: true,
        coalesceKey: 'classroom-buildings',
      ),
    );
    _notifyServiceUpdatedIfLive('classroom', validated.source);
    return validated;
  }

  @override
  Future<ClassroomStateResult> loadClassroomState({
    required int buildingIndex,
    required int weekNumber,
  }) async {
    final result = await _lifecycle.run(
      () => _runtime.loadClassroomState(
        buildingIndex: buildingIndex,
        weekNumber: weekNumber,
      ),
      accountBound: true,
      coalesceKey: jsonEncode(['classroom-state', buildingIndex, weekNumber]),
    );
    ServiceDataSyncBus.instance.notifyUpdated('classroom');
    return result;
  }

  @override
  Future<ElectricityRemainder> loadElectricityRemainder() async {
    final result = await _lifecycle.run(
      () => _runtime.loadElectricityRemainder(),
      accountBound: true,
      coalesceKey: 'electricity-remainder-legacy',
    );
    ServiceDataSyncBus.instance.notifyUpdated('electricity');
    return result;
  }

  @override
  Future<ElectricityRemainderResult> loadElectricityRemainderResult() async {
    final validated = validateElectricityRemainderResult(
      await _lifecycle.run(
        () => _runtime.loadElectricityRemainderResult(),
        accountBound: true,
        coalesceKey: 'electricity-remainder',
      ),
    );
    _notifyServiceUpdatedIfLive('electricity', validated.source);
    return validated;
  }

  @override
  Future<ElectricityPaymentHistory> loadElectricityPaymentHistory() async {
    final result = await _lifecycle.run(
      () => _runtime.loadElectricityPaymentHistory(),
      accountBound: true,
      coalesceKey: 'electricity-history-legacy',
    );
    ServiceDataSyncBus.instance.notifyUpdated('electricity');
    return result;
  }

  @override
  Future<ElectricityPaymentHistoryResult>
  loadElectricityPaymentHistoryResult() async {
    final validated = validateElectricityPaymentHistoryResult(
      await _lifecycle.run(
        () => _runtime.loadElectricityPaymentHistoryResult(),
        accountBound: true,
        coalesceKey: 'electricity-history-result',
      ),
    );
    _notifyServiceUpdatedIfLive('electricity', validated.source);
    return validated;
  }

  RuntimeOperationPriority _policyPriority(RuntimeReadPolicy policy) =>
      policy == RuntimeReadPolicy.cacheOnly
      ? RuntimeOperationPriority.interactive
      : RuntimeOperationPriority.foreground;

  @override
  Future<ScheduleWorkspace> loadScheduleWorkspaceWithPolicy(
    RuntimeReadPolicy policy,
  ) async {
    final result = await _lifecycle.run(
      () => _runtime.loadScheduleWorkspaceWithPolicy(policy: policy),
      accountBound: true,
      coalesceKey: 'schedule-workspace:${policy.name}',
      priority: _policyPriority(policy),
    );
    if (policy != RuntimeReadPolicy.cacheOnly) {
      _notifyServiceUpdatedIfLive('schedule', result.schedule.source);
    }
    return result;
  }

  @override
  Future<CampusSemesterSchedule> loadSemesterScheduleWithPolicy(
    RuntimeReadPolicy policy,
  ) async {
    final result = await _lifecycle.run(
      () => _runtime.loadSemesterScheduleWithPolicy(policy: policy),
      accountBound: true,
      coalesceKey: 'semester-schedule:${policy.name}',
      priority: _policyPriority(policy),
    );
    if (policy != RuntimeReadPolicy.cacheOnly) {
      _notifyServiceUpdatedIfLive('schedule', result.source);
    }
    return result;
  }

  @override
  Future<CampusGradeReport> loadRegistrarGradesWithPolicy(
    RuntimeReadPolicy policy,
  ) async {
    if (policy == RuntimeReadPolicy.cacheOnly) {
      final report = await _loadCacheOnlyFastThenRuntime(
        fastPeek: runtime_api.peekGradesFast,
        runtimeCacheOnly: () => _runtime.loadGradesWithPolicy(policy: policy),
        coalesceKey: 'registrar-grades:${policy.name}',
      );
      return registrar.validateRegistrarGradeReport(report);
    }
    final report = await _lifecycle.run(
      () => _runtime.loadGradesWithPolicy(policy: policy),
      accountBound: true,
      priority: _policyPriority(policy),
      coalesceKey: 'registrar-grades:${policy.name}',
    );
    final validated = registrar.validateRegistrarGradeReport(report);
    _notifyServiceUpdatedIfLive('registrar', validated.source);
    return validated;
  }

  @override
  Future<CampusExamReport> loadRegistrarExamsWithPolicy(
    RuntimeReadPolicy policy,
  ) async {
    if (policy == RuntimeReadPolicy.cacheOnly) {
      final report = await _loadCacheOnlyFastThenRuntime(
        fastPeek: runtime_api.peekExamsFast,
        runtimeCacheOnly: () => _runtime.loadExamsWithPolicy(
          startDate: '',
          endDate: '',
          policy: policy,
        ),
        coalesceKey: 'registrar-exams:${policy.name}',
      );
      return registrar.validateRegistrarExamReport(report);
    }
    final report = await _lifecycle.run(
      () => _runtime.loadExamsWithPolicy(
        startDate: '',
        endDate: '',
        policy: policy,
      ),
      accountBound: true,
      priority: _policyPriority(policy),
      coalesceKey: 'registrar-exams:${policy.name}',
    );
    final validated = registrar.validateRegistrarExamReport(report);
    _notifyServiceUpdatedIfLive('registrar', validated.source);
    return validated;
  }

  @override
  Future<LearnCourseList> loadLearnCoursesWithPolicy(
    RuntimeReadPolicy policy,
  ) async {
    final payload = await _runLearnRuntimeOperation(
      () => _lifecycle.run(
        () => _runtime.loadLearnCoursesWithPolicy(policy: policy),
        accountBound: true,
        coalesceKey: 'learn-course-list:${policy.name}',
        priority: _policyPriority(policy),
      ),
    );
    final validated = validateLearnCourseList(payload);
    if (policy != RuntimeReadPolicy.cacheOnly) {
      _notifyServiceUpdatedIfLive('learn', validated.source);
    }
    return validated;
  }

  @override
  Future<LearnAnnouncementList> loadLearnAnnouncementListWithPolicy({
    required String courseId,
    required RuntimeReadPolicy policy,
  }) async {
    final payload = await _runLearnRuntimeOperation(
      () => _lifecycle.run(
        () => _runtime.loadLearnAnnouncementListWithPolicy(
          courseId: courseId,
          policy: policy,
        ),
        accountBound: true,
        coalesceKey: jsonEncode([
          'learn-announcement-list',
          courseId,
          policy.name,
        ]),
        priority: _policyPriority(policy),
      ),
    );
    final validated = validateLearnAnnouncementList(
      payload,
      courseId: courseId,
    );
    _notifyServiceUpdatedIfLive('learn', validated.source);
    return validated;
  }

  @override
  Future<InfoNewsPage> loadInfoNewsWithPolicy({
    required int page,
    required int pageSize,
    String? sourceId,
    String? channelId,
    required RuntimeReadPolicy policy,
  }) async {
    if (policy == RuntimeReadPolicy.cacheOnly &&
        sourceId == null &&
        channelId == null) {
      final cached = await _loadCacheOnlyFastThenRuntime(
        fastPeek: () =>
            runtime_api.peekInfoNewsFast(page: page, pageSize: pageSize),
        runtimeCacheOnly: () => _runtime.loadInfoNewsWithPolicyApi(
          page: page,
          pageSize: pageSize,
          sourceId: sourceId,
          channelId: channelId,
          policy: policy,
        ),
        coalesceKey: 'info-news:$page:$pageSize:${policy.name}',
      );
      return validateInfoNewsPage(cached);
    }
    final validated = validateInfoNewsPage(
      await _lifecycle.run(
        () => _runtime.loadInfoNewsWithPolicyApi(
          page: page,
          pageSize: pageSize,
          sourceId: sourceId,
          channelId: channelId,
          policy: policy,
        ),
        accountBound: true,
        priority: _policyPriority(policy),
        coalesceKey: sourceId == null && channelId == null
            ? 'info-news:$page:$pageSize:${policy.name}'
            : jsonEncode([
                'info-news-filtered',
                page,
                pageSize,
                sourceId,
                channelId,
                policy.name,
              ]),
      ),
    );
    if (policy != RuntimeReadPolicy.cacheOnly) {
      _notifyServiceUpdatedIfLive('info', validated.source);
    }
    return validated;
  }

  @override
  Future<CampusCardAccountResult> loadCampusCardAccountWithPolicy(
    RuntimeReadPolicy policy,
  ) async {
    if (policy == RuntimeReadPolicy.cacheOnly) {
      final cached = await _loadCacheOnlyFastThenRuntime(
        fastPeek: runtime_api.peekCampusCardAccountFast,
        runtimeCacheOnly: () =>
            _runtime.loadCampusCardAccountResultWithPolicy(policy: policy),
        coalesceKey: 'card-account:${policy.name}',
      );
      return validateCampusCardAccountResult(cached);
    }
    final validated = validateCampusCardAccountResult(
      await _lifecycle.run(
        () => _runtime.loadCampusCardAccountResultWithPolicy(policy: policy),
        accountBound: true,
        priority: _policyPriority(policy),
        coalesceKey: 'card-account:${policy.name}',
      ),
    );
    _notifyServiceUpdatedIfLive('campus_card', validated.source);
    return validated;
  }

  @override
  Future<CampusCardTransactionsResult> loadCampusCardTransactionsWithPolicy({
    required String startDate,
    required String endDate,
    String transactionType = 'any',
    required RuntimeReadPolicy policy,
  }) async {
    final result = await _lifecycle.run(
      () => _runtime.loadCampusCardTransactionsResultWithPolicy(
        startDate: startDate,
        endDate: endDate,
        transactionType: transactionType,
        policy: policy,
      ),
      accountBound: true,
      priority: _policyPriority(policy),
      coalesceKey: jsonEncode([
        'card-transactions-result',
        startDate,
        endDate,
        transactionType,
        policy.name,
      ]),
    );
    final validated = validateCampusCardTransactionsResult(
      result,
      startDate: startDate,
      endDate: endDate,
      transactionType: transactionType,
    );
    if (policy != RuntimeReadPolicy.cacheOnly) {
      _notifyServiceUpdatedIfLive('campus_card', validated.source);
    }
    return validated;
  }

  @override
  Future<ElectricityRemainderResult> loadElectricityRemainderWithPolicy(
    RuntimeReadPolicy policy,
  ) async {
    if (policy == RuntimeReadPolicy.cacheOnly) {
      final cached = await _loadCacheOnlyFastThenRuntime(
        fastPeek: runtime_api.peekElectricityRemainderFast,
        runtimeCacheOnly: () =>
            _runtime.loadElectricityRemainderResultWithPolicy(policy: policy),
        coalesceKey: 'electricity-remainder:${policy.name}',
      );
      return validateElectricityRemainderResult(cached);
    }
    final validated = validateElectricityRemainderResult(
      await _lifecycle.run(
        () => _runtime.loadElectricityRemainderResultWithPolicy(policy: policy),
        accountBound: true,
        priority: _policyPriority(policy),
        coalesceKey: 'electricity-remainder:${policy.name}',
      ),
    );
    _notifyServiceUpdatedIfLive('electricity', validated.source);
    return validated;
  }

  @override
  Future<ElectricityPaymentHistoryResult> loadElectricityHistoryWithPolicy(
    RuntimeReadPolicy policy,
  ) async {
    final validated = validateElectricityPaymentHistoryResult(
      await _lifecycle.run(
        () => _runtime.loadElectricityPaymentHistoryResultWithPolicy(
          policy: policy,
        ),
        accountBound: true,
        priority: _policyPriority(policy),
        coalesceKey: 'electricity-history-result:${policy.name}',
      ),
    );
    if (policy != RuntimeReadPolicy.cacheOnly) {
      _notifyServiceUpdatedIfLive('electricity', validated.source);
    }
    return validated;
  }

  @override
  Future<LibraryAreaTreeResult> loadLibraryAreaTreeWithPolicy(
    RuntimeReadPolicy policy,
  ) async {
    if (policy == RuntimeReadPolicy.cacheOnly) {
      final cached = await _loadCacheOnlyFastThenRuntime(
        fastPeek: runtime_api.peekLibraryAreasFast,
        runtimeCacheOnly: () =>
            _runtime.loadLibraryAreaTreeResultWithPolicy(policy: policy),
        coalesceKey: 'library-areas:${policy.name}',
      );
      return validateLibraryAreaTreeResult(cached);
    }
    final validated = validateLibraryAreaTreeResult(
      await _lifecycle.run(
        () => _runtime.loadLibraryAreaTreeResultWithPolicy(policy: policy),
        accountBound: true,
        priority: _policyPriority(policy),
        coalesceKey: 'library-areas:${policy.name}',
      ),
    );
    _notifyServiceUpdatedIfLive('library', validated.source);
    return validated;
  }

  @override
  Future<ClassroomBuildingsResult> loadClassroomBuildingsWithPolicy(
    RuntimeReadPolicy policy,
  ) async {
    if (policy == RuntimeReadPolicy.cacheOnly) {
      final cached = await _loadCacheOnlyFastThenRuntime(
        fastPeek: runtime_api.peekClassroomBuildingsFast,
        runtimeCacheOnly: () =>
            _runtime.loadClassroomBuildingsResultWithPolicy(policy: policy),
        coalesceKey: 'classroom-buildings:${policy.name}',
      );
      return validateClassroomBuildingsResult(cached);
    }
    final validated = validateClassroomBuildingsResult(
      await _lifecycle.run(
        () => _runtime.loadClassroomBuildingsResultWithPolicy(policy: policy),
        accountBound: true,
        priority: _policyPriority(policy),
        coalesceKey: 'classroom-buildings:${policy.name}',
      ),
    );
    _notifyServiceUpdatedIfLive('classroom', validated.source);
    return validated;
  }

  @override
  Future<LearnAnnouncementDetail> loadLearnAnnouncementDetail({
    required String courseId,
    required String announcementId,
    String? fallbackBodyHtml,
    String? fallbackAttachmentName,
  }) => _runLearnRuntimeOperation(
    () => _lifecycle.run(
      () => _runtime.loadLearnAnnouncementDetail(
        courseId: courseId,
        announcementId: announcementId,
        fallbackBodyHtml: fallbackBodyHtml,
        fallbackAttachmentName: fallbackAttachmentName,
      ),
      accountBound: true,
    ),
  );

  @override
  Future<LearnAnnouncementImage> loadLearnAnnouncementImage({
    required String selector,
  }) => _runLearnRuntimeOperation(
    () => _lifecycle.run(
      () => _runtime.loadLearnAnnouncementImage(selector: selector),
      accountBound: true,
      coalesceKey: 'learn-announcement-image:$selector',
    ),
  );

  @override
  Future<LearnFileDownload> downloadLearnAnnouncementAttachment({
    required String selector,
    required String outputPath,
  }) => _runLearnRuntimeOperation(
    () => _lifecycle.run(
      () => _runtime.downloadLearnAnnouncementAttachment(
        selector: selector,
        outputPath: outputPath,
      ),
      accountBound: true,
    ),
  );

  @override
  Future<bool> setLearnAnnouncementFavorite({
    required String courseId,
    required String announcementId,
    required bool favorited,
  }) => _runLearnRuntimeOperation(
    () => _lifecycle.run(
      () => _runtime.setLearnAnnouncementFavorite(
        courseId: courseId,
        announcementId: announcementId,
        favorited: favorited,
      ),
      accountBound: true,
    ),
  );

  @override
  Future<ProgramCompletionResultDto> loadProgramCompletionResult() =>
      _lifecycle.run(
        () => _runtime.loadProgramCompletionResult(),
        accountBound: true,
        coalesceKey: 'extra-program-completion',
      );

  @override
  Future<PhysicalExamResultDto> loadPhysicalExamResult() => _lifecycle.run(
    () => _runtime.loadPhysicalExamResult(),
    accountBound: true,
    coalesceKey: 'extra-physical-exam',
  );

  @override
  Future<AssessmentListResultDto> loadAssessmentListResult() => _lifecycle.run(
    () => _runtime.loadAssessmentListResult(),
    accountBound: true,
    coalesceKey: 'extra-assessment-list',
  );

  @override
  Future<AssessmentFormViewDto> loadAssessmentFormResult({
    required AssessmentRef reference,
  }) => _lifecycle.run(
    () => _runtime.loadAssessmentFormResult(reference: reference),
    accountBound: true,
  );

  @override
  Future<CampusRuntimeStatus> submitAssessmentFormDto({
    required AssessmentRef reference,
    required AssessmentAnswersDto answers,
  }) async => validateCampusRuntimeStatus(
    await _lifecycle.run(
      () => _runtime.submitAssessmentFormDto(
        reference: reference,
        answers: answers,
      ),
      accountBound: true,
    ),
  );

  @override
  Future<ThosCourseScoreDto> loadCourseScoreResult({
    required String courseId,
  }) => _lifecycle.run(
    () => _runtime.loadCourseScoreResult(courseId: courseId),
    accountBound: true,
    coalesceKey: 'extra-course-score:${courseId.trim()}',
  );

  @override
  Future<GraduateIncomeResultDto> loadGraduateIncomeResult({
    required String begin,
    required String end,
  }) => _lifecycle.run(
    () => _runtime.loadGraduateIncomeResult(begin: begin, end: end),
    accountBound: true,
    coalesceKey: 'extra-graduate-income:$begin:$end',
  );

  @override
  Future<BankPaymentLedgerResultDto> loadBankPaymentLedgerResult({
    required BankLedger ledger,
  }) => _lifecycle.run(
    () => _runtime.loadBankPaymentLedgerResult(ledger: ledger),
    accountBound: true,
    coalesceKey: 'extra-bank-ledger:${ledger.name}',
  );

  @override
  Future<InvoiceListResultDto> loadInvoiceListResult({required int page}) =>
      _lifecycle.run(
        () => _runtime.loadInvoiceListResult(page: page),
        accountBound: true,
        coalesceKey: 'extra-invoice-list:$page',
      );

  @override
  Future<InvoiceDocumentResultDto> loadInvoiceDocumentResult({
    required InvoiceRef reference,
  }) => _lifecycle.run(
    () => _runtime.loadInvoiceDocumentResult(reference: reference),
    accountBound: true,
  );

  @override
  Future<SportsResourcesResultDto> loadSportsResourcesResult({
    required String gymId,
    required String itemId,
    required String date,
  }) => _lifecycle.run(
    () => _runtime.loadSportsResourcesResult(
      gymId: gymId,
      itemId: itemId,
      date: date,
    ),
    accountBound: true,
    coalesceKey: 'extra-sports-resources:$gymId:$itemId:$date',
  );

  @override
  Future<SportsRecordsResultDto> loadSportsRecordsResult() => _lifecycle.run(
    () => _runtime.loadSportsRecordsResult(),
    accountBound: true,
    coalesceKey: 'extra-sports-records',
  );

  @override
  Future<SportsCaptchaDto> loadSportsCaptcha() => _lifecycle.run(
    () => _runtime.loadSportsCaptcha(),
    accountBound: true,
  );

  @override
  Future<CampusRuntimeStatus> bookSportsSlot({
    required String selector,
    required String captcha,
  }) async => validateCampusRuntimeStatus(
    await _lifecycle.run(
      () => _runtime.bookSportsSlot(selector: selector, captcha: captcha),
      accountBound: true,
    ),
  );

  @override
  Future<CampusRuntimeStatus> cancelSportsReservation({
    required String selector,
  }) async => validateCampusRuntimeStatus(
    await _lifecycle.run(
      () => _runtime.cancelSportsReservation(selector: selector),
      accountBound: true,
    ),
  );

  @override
  Future<ReservesSearchItemsResultDto> loadReservesSearchItemsResult({
    required String bookName,
    required int page,
  }) => _lifecycle.run(
    () => _runtime.loadReservesSearchItemsResult(
      bookName: bookName,
      page: page,
    ),
    accountBound: true,
    coalesceKey: 'extra-reserves-search:$bookName:$page',
  );

  @override
  Future<ReservesDetailResultDto> loadReservesDetailResult({
    required ReservesRef reference,
  }) => _lifecycle.run(
    () => _runtime.loadReservesDetailResult(reference: reference),
    accountBound: true,
  );

  @override
  Future<LibraryRoomCatalogResultDto> loadLibraryRoomCatalogResult() =>
      _lifecycle.run(
        () => _runtime.loadLibraryRoomCatalogResult(),
        accountBound: true,
        coalesceKey: 'extra-library-room-catalog',
      );

  @override
  Future<LibraryRoomRecordsResultDto> loadLibraryRoomRecordsResult({
    required String begin,
    required String end,
  }) => _lifecycle.run(
    () => _runtime.loadLibraryRoomRecordsResult(begin: begin, end: end),
    accountBound: true,
    coalesceKey: 'extra-library-room-records:$begin:$end',
  );

  @override
  Future<CampusWebViewSession> prepareWebviewSession({
    required String targetUrl,
  }) async {
    try {
      final dto = await _lifecycle.run(
        () => _runtime.prepareWebviewSession(targetUrl: targetUrl),
        accountBound: false,
      );
      return CampusWebViewSession(
        targetUrl: dto.targetUrl,
        authenticated: dto.authenticated,
        note: dto.note,
        cookies: dto.cookies
            .map(
              (c) => CampusWebViewCookie(
                name: c.name,
                value: c.value,
                domain: c.domain,
                path: c.path,
                secure: c.secure,
                httpOnly: c.httpOnly,
                expiresEpochMs: c.expiresEpochMs?.toInt(),
              ),
            )
            .toList(growable: false),
      );
    } catch (error) {
      return CampusWebViewSession.unauthenticated(
        targetUrl,
        note: error.toString(),
      );
    }
  }

  @override
  Future<runtime_api.CourseSelectionSelectedResultDto>
  loadCourseSelectionSelected({String? term}) => _lifecycle.run(
    () => _runtime.loadCourseSelectionSelected(term: term),
    accountBound: true,
    coalesceKey: 'safe-course-selection-selected:${term ?? ''}',
  );

  @override
  Future<runtime_api.CourseCatalogSearchResultDto> searchCourseCatalog({
    required String query,
    String? term,
  }) => _lifecycle.run(
    () => _runtime.searchCourseCatalog(query: query, term: term),
    accountBound: true,
  );

  @override
  Future<runtime_api.DiscoverLibLoansResultDto> loadDiscoverLibMyLoans() =>
      _lifecycle.run(
        () => _runtime.loadDiscoverLibMyLoans(),
        accountBound: true,
        coalesceKey: 'safe-discover-lib-loans',
      );

  @override
  Future<runtime_api.DiscoverLibRenewResultDto> renewDiscoverLibLoans({
    required List<String> loanIds,
  }) => _lifecycle.run(
    () => _runtime.renewDiscoverLibLoans(loanIds: loanIds),
    accountBound: true,
  );

  @override
  Future<runtime_api.LibraryRoomBookResultDto> reserveLibraryRoom({
    required BigInt deviceId,
    required BigInt applicantAccNo,
    required String beginTime,
    required String endTime,
    required String topic,
    String? memo,
    required List<BigInt> memberAccNos,
  }) => _lifecycle.run(
    () => _runtime.reserveLibraryRoom(
      deviceId: deviceId,
      applicantAccNo: applicantAccNo,
      beginTime: beginTime,
      endTime: endTime,
      topic: topic,
      memo: memo,
      memberAccNos: frb.Uint64List.fromList(memberAccNos.map((id) => id.toInt()).toList()),
    ),
    accountBound: true,
  );

  @override
  Future<runtime_api.LibraryRoomCancelResultDto> cancelLibraryRoomReservation({
    required String uuid,
    BigInt? resvId,
  }) => _lifecycle.run(
    () => _runtime.cancelLibraryRoomReservation(uuid: uuid, resvId: resvId),
    accountBound: true,
  );

  @override
  Future<runtime_api.LearnAnnouncementReadResultDto>
  markLearnAnnouncementRead({
    required String courseId,
    required String announcementId,
  }) => _lifecycle.run(
    () => _runtime.markLearnAnnouncementRead(
      courseId: courseId,
      announcementId: announcementId,
    ),
    accountBound: true,
  );

  @override
  Future<runtime_api.LearnWriteResultDto> createLearnDiscussionPost({
    required String courseId,
    required String title,
    required String content,
    String? boardId,
  }) => _lifecycle.run(
    () => _runtime.createLearnDiscussionPost(
      courseId: courseId,
      title: title,
      content: content,
      boardId: boardId,
    ),
    accountBound: true,
  );

  @override
  Future<runtime_api.LearnWriteResultDto> replyLearnDiscussion({
    required String courseId,
    required String topicId,
    required String content,
    String? parentReplyId,
  }) => _lifecycle.run(
    () => _runtime.replyLearnDiscussion(
      courseId: courseId,
      topicId: topicId,
      content: content,
      parentReplyId: parentReplyId,
    ),
    accountBound: true,
  );

  @override
  Future<runtime_api.FullProgramResultDto> loadGraduateFullPlan() =>
      _lifecycle.run(
        () => _runtime.loadGraduateFullPlan(),
        accountBound: true,
        coalesceKey: 'safe-graduate-full-plan',
      );

  @override
  Future<runtime_api.CloudLibrariesResultDto> loadCloudLibraries() async {
    final result = await _lifecycle.run(
      () => _runtime.loadCloudLibraries(),
      accountBound: true,
      coalesceKey: 'p2-cloud-libraries',
    );
    final glance = buildCloudLibrariesGlance(result);
    if (glance != null) {
      _rememberSessionGlance('extra_cloud', glance);
    }
    _notifyServiceUpdatedIfLive('extra_cloud', result.source);
    return result;
  }

  @override
  Future<runtime_api.CloudDirEntriesResultDto> listCloudDir({
    required String repoId,
    required String path,
  }) => _lifecycle.run(
    () => _runtime.listCloudDir(repoId: repoId, path: path),
    accountBound: true,
    coalesceKey: 'p2-cloud-dir:$repoId:$path',
  );

  @override
  Future<runtime_api.MailFoldersResultDto> loadMailFolders() => _lifecycle.run(
    () => _runtime.loadMailFolders(),
    accountBound: true,
    coalesceKey: 'p2-mail-folders',
  );

  @override
  Future<runtime_api.MailMessagesResultDto> loadMailMessages({
    required int fid,
    required int limit,
  }) => _lifecycle.run(
    () => _runtime.loadMailMessages(fid: fid, limit: limit),
    accountBound: true,
    coalesceKey: 'p2-mail-messages:$fid:$limit',
  );

  @override
  Future<runtime_api.MailDetailResultDto> loadMailDetail({
    required String mid,
  }) => _lifecycle.run(
    () => _runtime.loadMailDetail(mid: mid),
    accountBound: true,
    coalesceKey: 'p2-mail-detail:$mid',
  );

  @override
  Future<runtime_api.CareerJobsResultDto> loadCareerJobs({required int page}) =>
      _lifecycle.run(
        () => _runtime.loadCareerJobs(page: page),
        accountBound: false,
        coalesceKey: 'p2-career-jobs:$page',
      );

  @override
  Future<runtime_api.HallEventDetailResultDto> loadHallEventDetail({
    required String eventId,
  }) => _lifecycle.run(
    () => _runtime.loadHallEventDetail(eventId: eventId),
    accountBound: false,
    coalesceKey: 'p2-hall-event-detail:$eventId',
  );


  @override
  Future<runtime_api.YuketangCoursesResultDto> loadYuketangCourses() =>
      _lifecycle.run(
        () => _runtime.loadYuketangCourses(),
        accountBound: true,
        coalesceKey: 'p3-yuketang-courses',
      );

  @override
  Future<runtime_api.YuketangActivitiesResultDto> loadYuketangActivities({
    required BigInt classroomId,
    required int page,
    required int offset,
  }) => _lifecycle.run(
    () => _runtime.loadYuketangActivities(
      classroomId: classroomId,
      page: page,
      offset: offset,
    ),
    accountBound: true,
    coalesceKey: 'p3-yuketang-activities:$classroomId:$page:$offset',
  );

  @override
  Future<runtime_api.YuketangReplayInfoResultDto> loadYuketangReplayInfo({
    required BigInt lessonId,
  }) => _lifecycle.run(
    () => _runtime.loadYuketangReplayInfo(lessonId: lessonId),
    accountBound: true,
    coalesceKey: 'p3-yuketang-replay:$lessonId',
  );

  @override
  Future<runtime_api.YuketangPresentationDetailResultDto>
  loadYuketangPresentationDetail({required BigInt presentationId}) =>
      _lifecycle.run(
        () => _runtime.loadYuketangPresentationDetail(
          presentationId: presentationId,
        ),
        accountBound: true,
        coalesceKey: 'p3-yuketang-presentation:$presentationId',
      );

  @override
  Future<runtime_api.YuketangCardDetailResultDto> loadYuketangCardDetail({
    required BigInt classroomId,
    required BigInt cardId,
  }) => _lifecycle.run(
    () => _runtime.loadYuketangCardDetail(
      classroomId: classroomId,
      cardId: cardId,
    ),
    accountBound: true,
    coalesceKey: 'p3-yuketang-card:$classroomId:$cardId',
  );

  @override
  Future<runtime_api.DiscoverCatalogSearchResultDto> searchDiscoverCatalog({
    required String keyword,
    String? scope,
    String? sort,
    required int offset,
    required int pageSize,
  }) => _lifecycle.run(
    () => _runtime.searchDiscoverCatalog(
      keyword: keyword,
      scope: scope,
      sort: sort,
      offset: offset,
      pageSize: pageSize,
    ),
    accountBound: false,
    coalesceKey: 'p3-discover-search:$keyword:$scope:$sort:$offset:$pageSize',
  );

  @override
  Future<runtime_api.DiscoverAccountCountersResultDto>
  loadDiscoverAccountCounters() => _lifecycle.run(
    () => _runtime.loadDiscoverAccountCounters(),
    accountBound: true,
    coalesceKey: 'p3-discover-counters',
  );

  @override
  Future<runtime_api.DiscoverLibLoansResultDto> loadDiscoverLoanHistory({
    required int offset,
    required int bulk,
  }) => _lifecycle.run(
    () => _runtime.loadDiscoverLoanHistory(offset: offset, bulk: bulk),
    accountBound: true,
    coalesceKey: 'p3-discover-loan-history:$offset:$bulk',
  );

  @override
  Future<runtime_api.DiscoverHoldsResultDto> loadDiscoverHolds() =>
      _lifecycle.run(
        () => _runtime.loadDiscoverHolds(),
        accountBound: true,
        coalesceKey: 'p3-discover-holds',
      );

  @override
  Future<runtime_api.DiscoverCancelHoldResultDto> cancelDiscoverHold({
    required String requestId,
  }) => _lifecycle.run(
    () => _runtime.cancelDiscoverHold(requestId: requestId),
    accountBound: true,
  );

  @override
  Future<runtime_api.DiscoverFinesResultDto> loadDiscoverFines() =>
      _lifecycle.run(
        () => _runtime.loadDiscoverFines(),
        accountBound: true,
        coalesceKey: 'p3-discover-fines',
      );

  @override
  Future<runtime_api.CloudSearchFilesResultDto> searchCloudFiles({
    required String query,
    String? repoId,
    int? page,
    int? perPage,
  }) => _lifecycle.run(
    () => _runtime.searchCloudFiles(
      query: query,
      repoId: repoId,
      page: page,
      perPage: perPage,
    ),
    accountBound: true,
    coalesceKey: 'p3-cloud-search:$query:$repoId:$page:$perPage',
  );

  @override
  Future<runtime_api.CloudFileDownloadLinkResultDto> getCloudFileDownloadLink({
    required String repoId,
    required String path,
    required bool reuse,
  }) => _lifecycle.run(
    () => _runtime.getCloudFileDownloadLink(
      repoId: repoId,
      path: path,
      reuse: reuse,
    ),
    accountBound: true,
  );

  @override
  Future<runtime_api.CloudFileDownloadResultDto> downloadCloudFile({
    required String repoId,
    required String path,
    required String outputPath,
  }) => _lifecycle.run(
    () => _runtime.downloadCloudFile(
      repoId: repoId,
      path: path,
      outputPath: outputPath,
    ),
    accountBound: true,
  );

  @override
  Future<runtime_api.CloudFileUploadResultDto> uploadCloudFile({
    required String repoId,
    required String parentDir,
    required String localPath,
    String? fileName,
    required bool replace,
  }) => _lifecycle.run(
    () => _runtime.uploadCloudFile(
      repoId: repoId,
      parentDir: parentDir,
      localPath: localPath,
      fileName: fileName,
      replace: replace,
    ),
    accountBound: true,
  );

  @override
  Future<runtime_api.CloudShareLinksResultDto> loadCloudShareLinks({
    String? repoId,
    String? path,
  }) => _lifecycle.run(
    () => _runtime.loadCloudShareLinks(repoId: repoId, path: path),
    accountBound: true,
    coalesceKey: 'p3-cloud-shares:$repoId:$path',
  );

  @override
  Future<runtime_api.MailUserProfileResultDto> loadMailUserProfile() =>
      _lifecycle.run(
        () => _runtime.loadMailUserProfile(),
        accountBound: true,
        coalesceKey: 'p3-mail-profile',
      );

  @override
  Future<runtime_api.MailMutationResultDto> markMailRead({
    required List<String> mids,
    required bool read,
  }) => _lifecycle.run(
    () => _runtime.markMailRead(mids: mids, read: read),
    accountBound: true,
  );

  @override
  Future<runtime_api.MailMutationResultDto> markMailFlagged({
    required List<String> mids,
    required bool flagged,
  }) => _lifecycle.run(
    () => _runtime.markMailFlagged(mids: mids, flagged: flagged),
    accountBound: true,
  );

  @override
  Future<runtime_api.SportsVenueCreditResultDto> loadSportsVenueCredit({
    required int pageNum,
    required int pageSize,
  }) => _lifecycle.run(
    () => _runtime.loadSportsVenueCredit(pageNum: pageNum, pageSize: pageSize),
    accountBound: true,
    coalesceKey: 'p3-sports-credit:$pageNum:$pageSize',
  );

  @override
  Future<runtime_api.SportsVenueHistoryResultDto> loadSportsVenueHistory({
    required String year,
    required String startDate,
    required String endDate,
    required int pageNum,
    required int pageSize,
  }) => _lifecycle.run(
    () => _runtime.loadSportsVenueHistory(
      year: year,
      startDate: startDate,
      endDate: endDate,
      pageNum: pageNum,
      pageSize: pageSize,
    ),
    accountBound: true,
    coalesceKey: 'p3-sports-history:$year:$startDate:$endDate:$pageNum:$pageSize',
  );

  @override
  Future<runtime_api.SportsVenuePeriodAvailabilityResultDto>
  loadSportsVenuePeriodAvailability({
    required String sceneUuid,
    required String siteUuid,
    required String siteType,
    required String startDate,
    required String endDate,
    required String startTime,
    required String endTime,
  }) => _lifecycle.run(
    () => _runtime.loadSportsVenuePeriodAvailability(
      sceneUuid: sceneUuid,
      siteUuid: siteUuid,
      siteType: siteType,
      startDate: startDate,
      endDate: endDate,
      startTime: startTime,
      endTime: endTime,
    ),
    accountBound: true,
    coalesceKey:
        'p3-sports-period:$sceneUuid:$siteUuid:$siteType:$startDate:$endDate:$startTime:$endTime',
  );

  @override
  Future<runtime_api.CourseSelectionSelectedResultDto>
  loadCourseSelectionWishList({String? term}) => _lifecycle.run(
    () => _runtime.loadCourseSelectionWishList(term: term),
    accountBound: true,
    coalesceKey: 'p3-course-selection-wishlist:${term ?? ''}',
  );

  @override
  Future<runtime_api.CareerJobsResultDto> searchCareerJobs({
    String? keyword,
    String? employer,
    String? location,
    String? jobType,
    String? degree,
    required int page,
  }) => _lifecycle.run(
    () => _runtime.searchCareerJobs(
      keyword: keyword,
      employer: employer,
      location: location,
      jobType: jobType,
      degree: degree,
      page: page,
    ),
    accountBound: false,
    coalesceKey:
        'p3-career-search:${keyword ?? ''}:${employer ?? ''}:${location ?? ''}:${jobType ?? ''}:${degree ?? ''}:$page',
  );

  @override
  Future<runtime_api.ReservesSearchResultDto> loadReservesSearchResult({
    required String bookName,
    required int page,
  }) => _lifecycle.run(
    () => _runtime.loadReservesSearchResult(bookName: bookName, page: page),
    accountBound: false,
    coalesceKey: 'p3-reserves-search:$bookName:$page',
  );

  @override
  Future<runtime_api.CampusRuntimeStatusDto> sendServiceSecondFactorCode({
    required String method,
  }) => _lifecycle.run(
    () => _runtime.sendServiceSecondFactorCode(method: method),
    accountBound: true,
  );

  @override
  Future<runtime_api.CampusRuntimeStatusDto> completeServiceSecondFactor({
    required String verificationCode,
  }) => _lifecycle.run(
    () => _runtime.completeServiceSecondFactor(
      verificationCode: verificationCode,
    ),
    accountBound: true,
  );

  @override
  Future<String> setSemester({required String semester}) => _lifecycle.run(
    () => _runtime.setSemester(semester: semester),
    accountBound: false,
  );

  @override
  Future<protocol_api.AcademicStage> setAcademicStage({
    required protocol_api.AcademicStage stage,
  }) => _lifecycle.run(
    () => _runtime.setAcademicStage(stage: stage),
    accountBound: false,
  );

  @override
  Future<runtime_api.LearnAttachmentDownloadResultDto>
  downloadLearnAnnouncementAttachmentById({
    required String courseId,
    required String announcementId,
    required String savePath,
  }) => _lifecycle.run(
    () => _runtime.downloadLearnAnnouncementAttachmentById(
      courseId: courseId,
      announcementId: announcementId,
      savePath: savePath,
    ),
    accountBound: true,
  );

  @override
  Future<runtime_api.InvoiceDocumentDownloadResultDto> downloadInvoiceDocument({
    required InvoiceRef reference,
    required String savePath,
  }) => _lifecycle.run(
    () => _runtime.downloadInvoiceDocument(
      reference: reference,
      savePath: savePath,
    ),
    accountBound: true,
  );

  @override
  Future<runtime_api.YuketangUserInfoResultDto> loadYuketangUserInfo() =>
      _lifecycle.run(
        () => _runtime.loadYuketangUserInfo(),
        accountBound: true,
        coalesceKey: 'p3-yuketang-user-info',
      );

  @override
  Future<runtime_api.YuketangPresentationDetailResultDto>
  loadYuketangLessonPresentationDetail({
    required BigInt lessonId,
    required BigInt presentationId,
  }) => _lifecycle.run(
    () => _runtime.loadYuketangLessonPresentationDetail(
      lessonId: lessonId,
      presentationId: presentationId,
    ),
    accountBound: true,
    coalesceKey: 'p3-yuketang-lesson-presentation:$lessonId:$presentationId',
  );

  @override
  Future<CampusRuntimeStatus> bookLibrarySeat({
    required BigInt sectionId,
    required BigInt segmentId,
    required BigInt seatId,
  }) async {
    final status = await _lifecycle.run(
      () => _runtime.bookLibrarySeat(
        sectionId: sectionId,
        segmentId: segmentId,
        seatId: seatId,
      ),
      accountBound: true,
    );
    ServiceDataSyncBus.instance.notifyUpdated('library');
    return status;
  }

  @override
  Future<CampusRuntimeStatus> cancelLibraryBooking({
    required String selector,
  }) async {
    final status = await _lifecycle.run(
      () => _runtime.cancelLibraryBooking(selector: selector),
      accountBound: true,
    );
    ServiceDataSyncBus.instance.notifyUpdated('library');
    return status;
  }

  @override
  Future<LibraryReservations> loadLibraryReservations() async {
    final result = await _lifecycle.run(
      () => _runtime.loadLibraryReservations(),
      accountBound: true,
      coalesceKey: 'library-reservations',
    );
    _notifyServiceUpdatedIfLive('library', result.source);
    return result;
  }

  @override
  Future<CampusRuntimeStatus> setLibrarySocketState({
    required BigInt sectionId,
    required BigInt seatId,
    required bool isAvailable,
  }) => _lifecycle.run(
    () => _runtime.setLibrarySocketState(
      sectionId: sectionId,
      seatId: seatId,
      isAvailable: isAvailable,
    ),
    accountBound: true,
  );

  @override
  Future<CampusRuntimeStatus> addInfoNewsFavorite({
    required BigInt generation,
    required String articleId,
  }) => _lifecycle.run(
    () => _runtime.addInfoNewsFavorite(
      generation: generation,
      articleId: articleId,
    ),
    accountBound: true,
  );

  @override
  Future<CampusRuntimeStatus> removeInfoNewsFavorite({
    required BigInt generation,
    required String articleId,
  }) => _lifecycle.run(
    () => _runtime.removeInfoNewsFavorite(
      generation: generation,
      articleId: articleId,
    ),
    accountBound: true,
  );

  @override
  Future<CampusRuntimeStatus> addInfoNewsSubscription({
    String? channelId,
    String? sourceId,
    String? keyword,
  }) => _lifecycle.run(
    () => _runtime.addInfoNewsSubscription(
      channelId: channelId,
      sourceId: sourceId,
      keyword: keyword,
    ),
    accountBound: true,
  );

  @override
  Future<CampusRuntimeStatus> removeInfoNewsSubscription({
    required String selector,
  }) => _lifecycle.run(
    () => _runtime.removeInfoNewsSubscription(selector: selector),
    accountBound: true,
  );

  @override
  Future<runtime_api.CloudSyncDiffResultDto> inspectCloudSyncDiff({
    required String syncDir,
    String? repoId,
  }) => _lifecycle.run(
    () => _runtime.inspectCloudSyncDiff(syncDir: syncDir, repoId: repoId),
    accountBound: true,
  );

  @override
  Future<runtime_api.CloudSyncTransferResultDto> pushCloudSync({
    required String syncDir,
    String? repoId,
    required List<String> relativePaths,
  }) => _lifecycle.run(
    () => _runtime.pushCloudSync(
      syncDir: syncDir,
      repoId: repoId,
      relativePaths: relativePaths,
    ),
    accountBound: true,
  );

  @override
  Future<runtime_api.CloudSyncTransferResultDto> pullCloudSync({
    required String syncDir,
    String? repoId,
    required List<String> relativePaths,
  }) => _lifecycle.run(
    () => _runtime.pullCloudSync(
      syncDir: syncDir,
      repoId: repoId,
      relativePaths: relativePaths,
    ),
    accountBound: true,
  );
}

/// Ask Rust to discover the current Learn semester after authentication. The
/// value is a mode, not a production semester ID; Rust validates the returned
/// ID against Learn's live current-semester and semester-list responses before
/// using it for courses and overview data.
const defaultCampusSemester = 'auto';

Future<CampusRuntimeGateway> createDefaultCampusRuntime() async {
  await initializeCampusNativeBridge();
  final layout = await AppStorageLayout.resolveDefault();
  if (layout != null) {
    await AppStorageLayout.migrateLegacyMacOsNonSecretDataIfNeeded(layout);
    try {
      await extra_services_api.configureExtraCacheDir(
        dir: layout.thukitExtraCacheDir.path,
      );
    } catch (_) {
      // Non-fatal: unit tests without native bridge continue working.
    }
  }
  // Rust validates a non-empty cachePath strictly as a file inside its own
  // private application_data_dir() boundary (session_persistence.rs), which
  // differs from path_provider's AppStorageLayout root on macOS/desktop/mobile.
  // Passing '' lets Rust resolve its verified `<persistence_root>/cache/campus-cache.json`.
  final runtime = await runtime_api.createRuntime(
    semester: defaultCampusSemester,
    graduate: false,
    cachePath: '',
  );
  if (layout != null) {
    try {
      await runtime.configureSyncDir(syncDir: layout.syncDir.path);
    } catch (_) {
      // Non-fatal: unit tests without native bridge continue working.
    }
  }
  // Construction hydrates only local, account-bound state. The controller
  // restores the online session after publishing that state, not before the
  // first cache-backed frame. Never run the same startup probe twice here.
  final gateway = FrbCampusRuntimeGateway(runtime);
  AppWebViewBridge.instance.registerSessionLoader(
    (targetUrl) => gateway.prepareWebviewSession(targetUrl: targetUrl),
  );
  return gateway;
}
