import 'dart:typed_data';

enum RuntimeReadPolicy { cacheOnly, preferFreshCache, refresh }

class CampusRuntimeStatus {
  const CampusRuntimeStatus({
    required this.state,
    this.username,
    this.secondFactorMethods = const <String>[],
    this.maskedPhone,
    this.overviewAvailable = false,
    this.trustedDeviceStatus,
    this.automaticRecoveryEnabled = false,
    this.error,
  });

  final String state;
  final String? username;
  final List<String> secondFactorMethods;
  final String? maskedPhone;
  final bool overviewAvailable;
  final String? trustedDeviceStatus;
  final bool automaticRecoveryEnabled;
  final String? error;
}

class CampusCardAccount {
  const CampusCardAccount({
    required this.displayName,
    this.displayNameLatin,
    required this.departmentName,
    this.departmentNameLatin,
    required this.departmentId,
    this.gender,
    required this.effectiveAt,
    required this.validUntil,
    required this.balanceCents,
    required this.cardStatus,
    required this.lastTransactionAt,
    required this.dailyLimitCents,
    required this.oneTimeLimitCents,
  });

  final String displayName;
  final String? displayNameLatin;
  final String departmentName;
  final String? departmentNameLatin;
  final int departmentId;
  final String? gender;
  final String effectiveAt;
  final String validUntil;
  final int balanceCents;
  final String cardStatus;
  final String lastTransactionAt;
  final int dailyLimitCents;
  final int oneTimeLimitCents;
}

class CampusCardAccountResult {
  const CampusCardAccountResult({
    required this.account,
    required this.generatedAt,
    required this.source,
    required this.status,
    this.error,
  });

  final CampusCardAccount account;
  final String generatedAt;
  final String source;
  final String status;
  final String? error;
}

class CampusCardTransaction {
  const CampusCardTransaction({
    required this.transactionId,
    required this.summary,
    required this.occurredAt,
    required this.postBalanceCents,
    required this.amountCents,
    required this.merchantAddress,
    this.merchantName,
    required this.transactionName,
  });

  final String transactionId;
  final String summary;
  final String occurredAt;
  final int postBalanceCents;
  final int amountCents;
  final String merchantAddress;
  final String? merchantName;
  final String transactionName;
}

class CampusCardTransactionReport {
  const CampusCardTransactionReport({required this.transactions});

  final List<CampusCardTransaction> transactions;
}

class CampusCardTransactionsResult {
  const CampusCardTransactionsResult({
    required this.startDate,
    required this.endDate,
    required this.transactionType,
    required this.transactions,
    required this.generatedAt,
    required this.source,
    required this.status,
    this.error,
  });

  final String startDate;
  final String endDate;
  final String transactionType;
  final List<CampusCardTransaction> transactions;
  final String generatedAt;
  final String source;
  final String status;
  final String? error;
}

class ElectricityRemainder {
  const ElectricityRemainder({
    required this.remainder,
    required this.updateTime,
  });

  final double remainder;
  final String updateTime;
}

class ElectricityRemainderResult {
  const ElectricityRemainderResult({
    required this.remainder,
    required this.updateTime,
    required this.generatedAt,
    required this.source,
    required this.status,
    this.error,
  });

  final double remainder;
  final String updateTime;
  final String generatedAt;
  final String source;
  final String status;
  final String? error;
}

class ElectricityPaymentRecord {
  const ElectricityPaymentRecord({
    this.sourceColumns = const <String>[],
    this.sequence,
    required this.occurredAt,
    required this.amount,
    required this.status,
  });

  final List<String> sourceColumns;
  final BigInt? sequence;
  final String occurredAt;
  final double amount;
  final String status;
}

class ElectricityPaymentHistory {
  const ElectricityPaymentHistory({
    required this.records,
    required this.empty,
  });

  final List<ElectricityPaymentRecord> records;
  final bool empty;
}

class ElectricityPaymentHistoryResult {
  const ElectricityPaymentHistoryResult({
    required this.records,
    required this.empty,
    required this.generatedAt,
    required this.source,
    required this.status,
    this.error,
  });

  final List<ElectricityPaymentRecord> records;
  final bool empty;
  final String generatedAt;
  final String source;
  final String status;
  final String? error;
}

class ClassroomBuilding {
  const ClassroomBuilding({required this.name, required this.weekNumber});

  final String name;
  final int weekNumber;
}

class ClassroomBuildingsResult {
  const ClassroomBuildingsResult({
    required this.buildings,
    required this.generatedAt,
    required this.source,
    required this.status,
    this.error,
  });

  final List<ClassroomBuilding> buildings;
  final String generatedAt;
  final String source;
  final String status;
  final String? error;
}

class ClassroomState {
  const ClassroomState({required this.name, required this.statuses});

  final String name;
  final List<String> statuses;
}

class ClassroomStateResult {
  const ClassroomStateResult({
    required this.validWeekNumbers,
    required this.currentWeekNumber,
    required this.datesOfCurrentWeek,
    required this.classroomStates,
  });

  final Uint32List validWeekNumbers;
  final int currentWeekNumber;
  final List<String> datesOfCurrentWeek;
  final List<ClassroomState> classroomStates;
}

class LibraryArea {
  const LibraryArea({
    required this.id,
    required this.name,
    this.nameMerge,
    this.englishName,
    this.englishNameMerge,
    this.isValid,
    this.totalCount,
    this.unavailableSpace,
    this.availableCount,
    this.pointX,
    this.pointY,
    this.childAreas = const <LibraryArea>[],
  });

  final BigInt id;
  final String name;
  final String? nameMerge;
  final String? englishName;
  final String? englishNameMerge;
  final bool? isValid;
  final BigInt? totalCount;
  final BigInt? unavailableSpace;
  final BigInt? availableCount;
  final double? pointX;
  final double? pointY;
  final List<LibraryArea> childAreas;
}

class LibraryAreaTree {
  const LibraryAreaTree({required this.areas});

  final List<LibraryArea> areas;
}

class LibraryAreaTreeResult {
  const LibraryAreaTreeResult({
    required this.areas,
    required this.generatedAt,
    required this.source,
    required this.status,
    this.error,
  });

  final List<LibraryArea> areas;
  final String generatedAt;
  final String source;
  final String status;
  final String? error;
}

class LibraryDaySegment {
  const LibraryDaySegment({
    required this.day,
    required this.startTime,
    required this.endTime,
    required this.id,
  });

  final String day;
  final String startTime;
  final String endTime;
  final BigInt id;
}

class LibraryDaySegments {
  const LibraryDaySegments({required this.segments});

  final List<LibraryDaySegment> segments;
}

class LibraryDaySegmentsResult {
  const LibraryDaySegmentsResult({
    required this.sectionId,
    required this.segments,
    required this.generatedAt,
    required this.source,
    required this.status,
    this.error,
  });

  final BigInt sectionId;
  final List<LibraryDaySegment> segments;
  final String generatedAt;
  final String source;
  final String status;
  final String? error;
}

enum LibrarySocketState { available, unavailable, unknown }

class LibrarySeat {
  const LibrarySeat({
    required this.id,
    required this.name,
    required this.status,
    required this.areaType,
    required this.isValid,
  });

  final BigInt id;
  final String name;
  final int status;
  final int areaType;
  final bool isValid;
}

class LibrarySeatAvailability {
  const LibrarySeatAvailability({required this.seats});

  final List<LibrarySeat> seats;
}

class LibrarySeatWithSocket {
  const LibrarySeatWithSocket({
    required this.id,
    required this.name,
    required this.status,
    required this.areaType,
    required this.isValid,
    required this.socketStatus,
  });

  final BigInt id;
  final String name;
  final int status;
  final int areaType;
  final bool isValid;
  final LibrarySocketState socketStatus;
}

class LibrarySeatBrowseResult {
  const LibrarySeatBrowseResult({required this.seats, this.socketError});

  final List<LibrarySeatWithSocket> seats;
  final String? socketError;
}

class LibrarySocketStatusRecord {
  const LibrarySocketStatusRecord({required this.seatId, required this.status});

  final BigInt seatId;
  final LibrarySocketState status;
}

class LibrarySocketStatuses {
  const LibrarySocketStatuses({required this.records});

  final List<LibrarySocketStatusRecord> records;
}

class LibraryReservation {
  const LibraryReservation({
    this.selector,
    required this.position,
    required this.time,
    required this.status,
  });

  final String? selector;
  final String position;
  final String time;
  final String status;
}

class LibraryReservations {
  const LibraryReservations({
    required this.reservations,
    required this.generatedAt,
    required this.source,
    required this.status,
  });

  final List<LibraryReservation> reservations;
  final String generatedAt;
  final String source;
  final String status;
}

class InfoNewsItem {
  const InfoNewsItem({
    required this.id,
    required this.title,
    required this.link,
    required this.publishedAt,
    required this.source,
    required this.topped,
    required this.channel,
    required this.favorited,
  });

  final String id;
  final String title;
  final String link;
  final String publishedAt;
  final String source;
  final bool topped;
  final String channel;
  final bool favorited;
}

class InfoNewsPage {
  const InfoNewsPage({
    required this.feed,
    required this.items,
    required this.empty,
    this.generatedAt,
    this.source,
    this.status,
    this.error,
  });

  final String feed;
  final List<InfoNewsItem> items;
  final bool empty;
  final String? generatedAt;
  final String? source;
  final String? status;
  final String? error;
}

class InfoNewsAttachment {
  const InfoNewsAttachment({required this.id, required this.name});

  final String id;
  final String name;
}

class InfoNewsDetail {
  const InfoNewsDetail({
    required this.id,
    required this.title,
    required this.contentHtml,
    required this.summary,
    this.attachments = const <InfoNewsAttachment>[],
  });

  final String id;
  final String title;
  final String contentHtml;
  final String summary;
  final List<InfoNewsAttachment> attachments;
}

class InfoNewsDetailResult {
  const InfoNewsDetailResult({
    required this.id,
    required this.title,
    required this.contentHtml,
    required this.summary,
    this.attachments = const <InfoNewsAttachment>[],
    required this.generatedAt,
    required this.source,
    required this.status,
    this.error,
  });

  final String id;
  final String title;
  final String contentHtml;
  final String summary;
  final List<InfoNewsAttachment> attachments;
  final String generatedAt;
  final String source;
  final String status;
  final String? error;
}

class InfoNewsFilter {
  const InfoNewsFilter({required this.id, required this.label});

  final String id;
  final String label;
}

class InfoNewsCatalog {
  const InfoNewsCatalog({
    required this.sources,
    required this.channels,
    required this.generatedAt,
    required this.source,
    required this.status,
    this.channelError,
  });

  final List<InfoNewsFilter> sources;
  final List<InfoNewsFilter> channels;
  final String generatedAt;
  final String source;
  final String status;
  final String? channelError;
}

class InfoNewsFavorites {
  const InfoNewsFavorites({
    required this.items,
    required this.empty,
    required this.generatedAt,
    required this.source,
    required this.status,
  });

  final List<InfoNewsItem> items;
  final bool empty;
  final String generatedAt;
  final String source;
  final String status;
}

class InfoNewsSubscription {
  const InfoNewsSubscription({
    required this.selector,
    required this.title,
    required this.order,
    required this.sources,
    required this.channels,
    required this.keyword,
  });

  final String selector;
  final String title;
  final int order;
  final List<String> sources;
  final List<String> channels;
  final String keyword;
}

class InfoNewsSubscriptions {
  const InfoNewsSubscriptions({
    required this.rules,
    required this.generatedAt,
    required this.source,
    required this.status,
  });

  final List<InfoNewsSubscription> rules;
  final String generatedAt;
  final String source;
  final String status;
}

class LearnCourse {
  const LearnCourse({
    required this.courseId,
    this.courseCode,
    required this.title,
    this.instructor,
    this.semester,
  });

  final String courseId;
  final String? courseCode;
  final String title;
  final String? instructor;
  final String? semester;
}

class LearnCourseList {
  const LearnCourseList({
    required this.semester,
    required this.stage,
    required this.generatedAt,
    required this.source,
    required this.status,
    this.error,
    required this.courses,
  });

  final String semester;
  final String stage;
  final String generatedAt;
  final String source;
  final String status;
  final String? error;
  final List<LearnCourse> courses;
}

class TunetNetworkStatus {
  const TunetNetworkStatus({
    required this.state,
    required this.online,
    required this.signal,
  });

  final String state;
  final bool online;
  final String signal;
}

class UseregAccount {
  const UseregAccount({
    required this.username,
    required this.contactEmail,
    required this.contactPhone,
    required this.contactLandline,
    required this.realName,
    required this.status,
    required this.userGroup,
    required this.location,
    required this.allowedDevices,
  });

  final String username;
  final String contactEmail;
  final String contactPhone;
  final String contactLandline;
  final String realName;
  final String status;
  final String userGroup;
  final String location;
  final int allowedDevices;
}

class UseregBalance {
  const UseregBalance({
    required this.productName,
    required this.usedBytes,
    required this.usedSeconds,
    required this.accountBalance,
    required this.settlementDate,
  });

  final String productName;
  final String usedBytes;
  final String usedSeconds;
  final String accountBalance;
  final String settlementDate;
}

class UseregDevice {
  const UseregDevice({
    required this.index,
    required this.ip4,
    required this.ip6,
    required this.loggedAt,
    required this.authPermission,
    required this.macSuffix,
  });

  final int index;
  final String ip4;
  final String ip6;
  final String loggedAt;
  final String authPermission;
  final String macSuffix;
}

// Identity pass-through validators (SDK models are already validated in Rust).
CampusCardAccountResult validateCampusCardAccountResult(
  CampusCardAccountResult value,
) => value;

CampusCardTransactionsResult validateCampusCardTransactionsResult(
  CampusCardTransactionsResult value, {
  String? startDate,
  String? endDate,
}) => value;

ClassroomBuildingsResult validateClassroomBuildingsResult(
  ClassroomBuildingsResult value,
) => value;

ElectricityRemainderResult validateElectricityRemainderResult(
  ElectricityRemainderResult value,
) => value;

ElectricityPaymentHistoryResult validateElectricityPaymentHistoryResult(
  ElectricityPaymentHistoryResult value,
) => value;

InfoNewsCatalog validateInfoNewsCatalog(InfoNewsCatalog value) => value;
InfoNewsFavorites validateInfoNewsFavorites(InfoNewsFavorites value) => value;
InfoNewsPage validateInfoNewsPage(InfoNewsPage value) => value;
InfoNewsSubscriptions validateInfoNewsSubscriptions(
  InfoNewsSubscriptions value,
) => value;

LearnCourseList validateLearnCourseList(LearnCourseList value) => value;
LearnCourseList learnCourseListFromLegacy(List<LearnCourse> courses) =>
    LearnCourseList(
      semester: courses.isNotEmpty ? (courses.first.semester ?? '') : '',
      stage: '',
      generatedAt: DateTime.now().toUtc().toIso8601String(),
      source: 'live',
      status: 'ok',
      courses: courses,
    );

LibraryAreaTreeResult validateLibraryAreaTreeResult(
  LibraryAreaTreeResult value,
) => value;

LibraryDaySegmentsResult validateLibraryDaySegmentsResult(
  LibraryDaySegmentsResult value, [
  BigInt? sectionId,
]) => value;
