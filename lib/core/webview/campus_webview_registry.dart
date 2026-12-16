import 'package:flutter/foundation.dart';
import 'package:thukit/service_hall.dart';
import 'package:thukit/webview.dart';

/// High-level functional categories for Tsinghua campus WebView destinations.
enum CampusWebViewCategory {
  learn,
  thos,
  campusCard,
  registrar,
  finance,
  research,
  campusLife,
  digitalServices,
  careerAndAccount,
}

/// Typed descriptor for a Tsinghua campus WebView destination.
@immutable
class CampusWebViewDestination {
  const CampusWebViewDestination({
    required this.id,
    required this.title,
    required this.url,
    required this.category,
    this.yyfwid,
    this.canonicalFlowKey,
  });

  final String id;
  final String title;
  final String url;
  final CampusWebViewCategory category;
  final String? yyfwid;

  /// Canonical [CampusWebViewCatalog] flow key when this destination maps to
  /// one of `thukit`'s high-risk WebView-only campus flows.
  final String? canonicalFlowKey;
}

/// Centralized, typed registry of verified official Tsinghua Info Portal SSO
/// roaming URLs and direct campus system deep-links.
abstract final class CampusWebViewRegistry {
  static const String infoRoamingBaseUrl =
      'https://info.tsinghua.edu.cn/f/info/portal_fg/common/roamingToApp';

  /// Builds an official Tsinghua Info Portal SSO roaming URL for [yyfwid].
  static String infoRoamingUrl(String yyfwid) {
    final trimmed = yyfwid.trim();
    return '$infoRoamingBaseUrl?yyfwid=$trimmed';
  }

  // ---------------------------------------------------------------------------
  // Canonical High-Risk Flow Keys (backed by `package:thukit/webview.dart`)
  // ---------------------------------------------------------------------------

  static const String flowElectricityRecharge = 'electricity_recharge';
  static const String flowCampusCardQrTopUp = 'campus_card_qr_topup';
  static const String flowSportsOnlinePayment = 'sports_online_payment';
  static const String flowHospitalRegistration = 'hospital_registration';
  static const String flowHospitalReimbursement = 'hospital_reimbursement';
  static const String flowLogisticsRepair = 'logistics_93001_repair';
  static const String flowLogisticsDining = 'logistics_93001_dining';
  static const String flowLogisticsHotelBooking = 'logistics_93001_hotel_booking';
  static const String flowTuitionAndDormPayment = 'tuition_and_dorm_payment';
  static const String flowAccountPasswordChange = 'account_password_change';
  static const String flowElectronicFeeHall = 'electronic_fee_hall';
  static const String flowTuitionInvoicePortal = 'tuition_invoice_portal';
  static const String flowVisitorTemporaryReport = 'visitor_temporary_report';
  static const String flowVisitorRelativesReport = 'visitor_relatives_report';
  static const String flowHukouService = 'hukou_service';
  static const String flowCampusComplaintPortal = 'campus_complaint_portal';
  static const String flowLearningConsultBooking = 'learning_consult_booking';
  static const String flowLearningWorkshopBooking = 'learning_workshop_booking';
  static const String flowTeachingBuildingStudyRoom =
      'teaching_building_study_room';
  static const String flowHealthCheckupReport = 'health_checkup_report';
  static const String flowCampusRegulationsSearch = 'campus_regulations_search';
  static const String flowPersonalDataArchive = 'personal_data_archive';
  static const String flowItsUserService = 'its_user_service';
  static const String flowArchiveDestinationQuery = 'archive_destination_query';
  static const String flowCareerProcedures = 'career_procedures';
  static const String flowDegreeApplication = 'degree_application';
  static const String flowInfoAiAssistant = 'info_ai_assistant';
  static const String flowServiceHallOfflineMap = 'service_hall_offline_map';
  static const String flowGraduateCourseSelection = 'graduate_course_selection';
  static const String flowGraduateStatusChange = 'graduate_status_change';
  static const String flowScholarshipAidApply = 'scholarship_aid_apply';
  static const String flowFinanceReimbursement = 'finance_reimbursement';
  static const String flowFinanceTravelPlatform = 'finance_travel_platform';
  static const String flowFinanceApprovalSystem = 'finance_approval_system';
  static const String flowProcurementPlatform = 'procurement_platform';
  static const String flowResearchManagementSystem =
      'research_management_system';
  static const String flowTechTransferSystem = 'tech_transfer_system';
  static const String flowLabSafetySystem = 'lab_safety_system';
  static const String flowEquipmentSharingPlatform =
      'equipment_sharing_platform';
  static const String flowCampusFacilityBooking = 'campus_facility_booking';
  static const String flowForeignAffairsSystem = 'foreign_affairs_system';
  static const String flowDeepSeekCampusService = 'deepseek_campus_service';
  static const String flowCampusComputePlatform = 'campus_compute_platform';
  static const String flowStudentActivityApply = 'student_activity_apply';
  static const String flowSecondTranscriptPortal = 'second_transcript_portal';
  static const String flowElectronicBillDownload = 'electronic_bill_download';
  static const String flowThuGitHosting = 'thu_git_hosting';
  static const String flowThuOverleafLatex = 'thu_overleaf_latex';
  static const String flowAudioTranscriptionAssistant =
      'audio_transcription_assistant';
  static const String flowTunaMirrors = 'tuna_mirrors';
  static const String flowItFaultRepair = 'it_fault_repair';
  static const String flowEduroamGuest = 'eduroam_guest';
  static const String flowTranscriptPrintApply = 'transcript_print_apply';
  static const String flowEnrollmentCertPrintApply =
      'enrollment_cert_print_apply';
  static const String flowDeferredExamApply = 'deferred_exam_apply';
  static const String flowLibraryStudyRoomBooking =
      'library_study_room_booking';
  static const String flowLibraryBorrowingPermission =
      'library_borrowing_permission';
  static const String flowStudentHonorAwardApply = 'student_honor_award_apply';
  static const String flowStudentSocialPractice = 'student_social_practice';
  static const String flowIdeologicalPracticePlatform =
      'ideological_practice_platform';
  static const String flowOverseasShortTermStudy = 'overseas_short_term_study';
  static const String flowDormHousingApply = 'dorm_housing_apply';
  static const String flowGraduateOffCampusSubsidy =
      'graduate_off_campus_subsidy';
  static const String flowCampusCardAccessAuth = 'campus_card_access_auth';
  static const String flowInfoMeetingRoomBooking = 'info_meeting_room_booking';
  static const String flowMabeiSportsCompetition = 'mabei_sports_competition';
  static const String flowHistoryMuseumBooking = 'history_museum_booking';
  static const String flowCampusGroupVisitBooking =
      'campus_group_visit_booking';
  static const String flowThuIptv = 'thu_iptv';
  static const String flowFinanceComprehensivePortal =
      'finance_comprehensive_portal';
  static const String flowLabReagentManagement = 'lab_reagent_management';
  static const String flowStateAssetsManagement = 'state_assets_management';
  static const String flowPartyMemberManagement = 'party_member_management';
  static const String flowThuSurveyPlatform = 'thu_survey_platform';
  static const String flowPresidentMailbox = 'president_mailbox';
  static const String flowBanshiServiceSearch = 'banshi_service_search';
  static const String flowPersonalInfoMaintenance = 'personal_info_maintenance';
  static const String flowAuthwebFullLoginLog = 'authweb_full_login_log';

  /// All 78 canonical high-risk/approval flow keys backed by
  /// [CampusWebViewCatalog].
  static const List<String> allCanonicalFlowKeys = <String>[
    flowElectricityRecharge,
    flowCampusCardQrTopUp,
    flowSportsOnlinePayment,
    flowHospitalRegistration,
    flowHospitalReimbursement,
    flowLogisticsRepair,
    flowLogisticsDining,
    flowLogisticsHotelBooking,
    flowTuitionAndDormPayment,
    flowAccountPasswordChange,
    flowElectronicFeeHall,
    flowTuitionInvoicePortal,
    flowVisitorTemporaryReport,
    flowVisitorRelativesReport,
    flowHukouService,
    flowCampusComplaintPortal,
    flowLearningConsultBooking,
    flowLearningWorkshopBooking,
    flowTeachingBuildingStudyRoom,
    flowHealthCheckupReport,
    flowCampusRegulationsSearch,
    flowPersonalDataArchive,
    flowItsUserService,
    flowArchiveDestinationQuery,
    flowCareerProcedures,
    flowDegreeApplication,
    flowInfoAiAssistant,
    flowServiceHallOfflineMap,
    flowGraduateCourseSelection,
    flowGraduateStatusChange,
    flowScholarshipAidApply,
    flowFinanceReimbursement,
    flowFinanceTravelPlatform,
    flowFinanceApprovalSystem,
    flowProcurementPlatform,
    flowResearchManagementSystem,
    flowTechTransferSystem,
    flowLabSafetySystem,
    flowEquipmentSharingPlatform,
    flowCampusFacilityBooking,
    flowForeignAffairsSystem,
    flowDeepSeekCampusService,
    flowCampusComputePlatform,
    flowStudentActivityApply,
    flowSecondTranscriptPortal,
    flowElectronicBillDownload,
    flowThuGitHosting,
    flowThuOverleafLatex,
    flowAudioTranscriptionAssistant,
    flowTunaMirrors,
    flowItFaultRepair,
    flowEduroamGuest,
    flowTranscriptPrintApply,
    flowEnrollmentCertPrintApply,
    flowDeferredExamApply,
    flowLibraryStudyRoomBooking,
    flowLibraryBorrowingPermission,
    flowStudentHonorAwardApply,
    flowStudentSocialPractice,
    flowIdeologicalPracticePlatform,
    flowOverseasShortTermStudy,
    flowDormHousingApply,
    flowGraduateOffCampusSubsidy,
    flowCampusCardAccessAuth,
    flowInfoMeetingRoomBooking,
    flowMabeiSportsCompetition,
    flowHistoryMuseumBooking,
    flowCampusGroupVisitBooking,
    flowThuIptv,
    flowFinanceComprehensivePortal,
    flowLabReagentManagement,
    flowStateAssetsManagement,
    flowPartyMemberManagement,
    flowThuSurveyPlatform,
    flowPresidentMailbox,
    flowBanshiServiceSearch,
    flowPersonalInfoMaintenance,
    flowAuthwebFullLoginLog,
  ];

  /// Direct fallback URLs for canonical finance WebView portals.
  static const String tuitionAndDormPaymentUrl =
      'https://xfzsf.tsinghua.edu.cn/';
  static const String electronicFeeHallUrl =
      'https://sfdt.tsinghua.edu.cn/roam.jsp';

  static final Map<String, String> _canonicalUrlCache = <String, String>{};

  @visibleForTesting
  static Future<List<CampusWebViewEntry>> Function()? debugCanonicalEntriesLoader;

  @visibleForTesting
  static Future<String?> Function(String flowKey)? debugCanonicalUrlLoader;

  @visibleForTesting
  static Future<String> Function(String serviceId)? debugThosServiceUrlLoader;

  /// Clears the in-memory cache of canonical high-risk WebView URLs.
  static void clearCanonicalUrlCache() {
    _canonicalUrlCache.clear();
  }

  @visibleForTesting
  static void resetCanonicalUrlCache() {
    clearCanonicalUrlCache();
  }

  /// Returns all canonical high-risk WebView entries from [CampusWebViewCatalog].
  static Future<List<CampusWebViewEntry>> canonicalHighRiskEntries() async {
    final entries = await (debugCanonicalEntriesLoader?.call() ??
        CampusWebViewCatalog.entries());
    for (final entry in entries) {
      if (entry.key.trim().isNotEmpty && entry.url.trim().isNotEmpty) {
        _canonicalUrlCache[entry.key.trim()] = entry.url.trim();
      }
    }
    return entries;
  }

  /// Preloads all canonical high-risk URLs from [CampusWebViewCatalog] into
  /// memory for synchronous lookup via [cachedCanonicalUrl].
  static Future<Map<String, String>> warmCanonicalUrls() async {
    try {
      await canonicalHighRiskEntries();
    } catch (_) {
      // Fall back to static registry URLs if native FFI is unavailable.
    }
    return Map<String, String>.unmodifiable(_canonicalUrlCache);
  }

  /// Returns a previously cached canonical URL for [flowKey], or `null` if not
  /// yet warmed.
  static String? cachedCanonicalUrl(String flowKey) =>
      _canonicalUrlCache[flowKey.trim()];

  /// Resolves the canonical URL for a high-risk [flowKey] via
  /// [CampusWebViewCatalog.urlFor], returning `null` if unknown or unavailable.
  static Future<String?> canonicalFlowUrl(String flowKey) async {
    final trimmed = flowKey.trim();
    if (trimmed.isEmpty) return null;
    final cached = _canonicalUrlCache[trimmed];
    if (cached != null && cached.isNotEmpty) return cached;
    try {
      final resolved = await (debugCanonicalUrlLoader?.call(trimmed) ??
          CampusWebViewCatalog.urlFor(trimmed));
      final normalized = resolved?.trim();
      if (normalized != null && normalized.isNotEmpty) {
        _canonicalUrlCache[trimmed] = normalized;
        return normalized;
      }
    } catch (_) {
      // Ignore native FFI errors and allow caller fallback.
    }
    return null;
  }

  /// Resolves the canonical URL for [flowKey] via [CampusWebViewCatalog],
  /// falling back to [fallbackUrl] when unavailable.
  static Future<String> resolveHighRiskUrl(
    String flowKey, {
    required String fallbackUrl,
  }) async {
    return (await canonicalFlowUrl(flowKey)) ?? fallbackUrl;
  }

  /// Resolves the best URL for [destinationId], preferring official INFO SSO
  /// roaming (`yyfwid`) when available so the native runtime can mint a
  /// one-time SSO ticket, and falling back to [CampusWebViewCatalog] or the
  /// static destination URL.
  static Future<String?> resolveDestinationUrl(String destinationId) async {
    final destination = findById(destinationId);
    if (destination == null) return null;
    if (destination.yyfwid != null && destination.yyfwid!.trim().isNotEmpty) {
      return destination.url;
    }
    final flowKey = destination.canonicalFlowKey;
    if (flowKey == null || flowKey.isEmpty) return destination.url;
    return resolveHighRiskUrl(flowKey, fallbackUrl: destination.url);
  }

  /// Resolves the canonical THOS service WebView URL via
  /// [ServiceHallClient.serviceWebViewUrl], falling back to [thosServiceUrl]
  /// if [serviceId] is blank or the native runtime is unavailable.
  static Future<String> resolveThosServiceUrl(String serviceId) async {
    final trimmed = serviceId.trim();
    if (trimmed.isEmpty) return thosDirectHomeUrl;
    try {
      final resolved = await (debugThosServiceUrlLoader?.call(trimmed) ??
          ServiceHallClient.serviceWebViewUrl(trimmed));
      final normalized = resolved.trim();
      if (normalized.isNotEmpty) return normalized;
    } catch (_) {
      // Fall back to deterministic URL builder when FFI is unavailable.
    }
    return thosServiceUrl(trimmed);
  }

  // ---------------------------------------------------------------------------
  // Learn (网络学堂)
  // ---------------------------------------------------------------------------

  static const String learnHomeUrl =
      'https://learn.tsinghua.edu.cn/f/wlxt/index/course/student/';

  /// Exact Learn homework submission / detail page.
  ///
  /// Defaults to the official Learn submission page (`tijiao?wlkcid=...&xszyid=...`).
  /// When [state] is `'graded'`, routes to the graded/score review page (`viewCj`).
  static String learnHomeworkUrl(
    String courseId,
    String homeworkId, {
    String? state,
  }) {
    final path = state == 'graded'
        ? '/f/wlxt/kczy/zy/student/viewCj'
        : '/f/wlxt/kczy/zy/student/tijiao';
    return Uri.https(
      'learn.tsinghua.edu.cn',
      path,
      <String, String>{
        'wlkcid': courseId.trim(),
        'xszyid': homeworkId.trim(),
      },
    ).toString();
  }

  /// Learn homework detail page (作业说明与附件).
  static String learnHomeworkDetailUrl(String courseId, String homeworkId) {
    return Uri.https(
      'learn.tsinghua.edu.cn',
      '/f/wlxt/kczy/zy/student/viewZy',
      <String, String>{
        'wlkcid': courseId.trim(),
        'xszyid': homeworkId.trim(),
      },
    ).toString();
  }

  /// Learn graded homework / score review page (查看批阅与成绩).
  static String learnHomeworkGradeUrl(String courseId, String homeworkId) {
    return Uri.https(
      'learn.tsinghua.edu.cn',
      '/f/wlxt/kczy/zy/student/viewCj',
      <String, String>{
        'wlkcid': courseId.trim(),
        'xszyid': homeworkId.trim(),
      },
    ).toString();
  }

  /// Learn homework list page for a specific course.
  static String learnCourseHomeworkListUrl(String courseId) {
    return Uri.https(
      'learn.tsinghua.edu.cn',
      '/f/wlxt/kczy/zy/student/beforePageList',
      <String, String>{'wlkcid': courseId.trim()},
    ).toString();
  }

  /// Learn course files page for a specific course.
  ///
  /// Must include `sfgk=0`; omitting it causes Learn backend to return HTTP 500.
  static String learnCourseFilesUrl(String courseId) {
    final encodedId = Uri.encodeQueryComponent(courseId.trim());
    return 'https://learn.tsinghua.edu.cn/f/wlxt/kj/wlkc_kjxxb/student/beforePageList?wlkcid=$encodedId&sfgk=0';
  }

  /// Rain Classroom (荷塘雨课堂) official Tsinghua portal.
  static const String rainClassroomUrl = 'https://pro.yuketang.cn/';

  // ---------------------------------------------------------------------------
  // THOS (清华在线服务系统 / 办事大厅)
  // ---------------------------------------------------------------------------

  static const String thosDirectHomeUrl = 'https://thos.tsinghua.edu.cn/fp/';
  static const String thosPortalUrl =
      '$infoRoamingBaseUrl?yyfwid=56B13DDF68BB3DEA13D98E1E3E776D3E';

  /// Exact THOS service form page, falling back to the THOS home when empty.
  static String thosServiceUrl(String serviceId) {
    final trimmed = serviceId.trim();
    if (trimmed.isEmpty) return thosDirectHomeUrl;
    final encodedId = Uri.encodeQueryComponent(trimmed);
    return 'https://thos.tsinghua.edu.cn/fp/view?m=fp#from=hall&serveID=$encodedId';
  }

  /// Exact THOS task / workflow detail page, falling back to task center when empty.
  static String thosTaskUrl(String taskId) {
    final trimmed = taskId.trim();
    if (trimmed.isEmpty) {
      return 'https://thos.tsinghua.edu.cn/fp/view?m=fp#act=fp/taskcenter';
    }
    final encodedId = Uri.encodeQueryComponent(trimmed);
    return 'https://thos.tsinghua.edu.cn/fp/view?m=fp#act=fp/taskcenter/taskdetail&taskId=$encodedId';
  }

  // ---------------------------------------------------------------------------
  // Campus Card (校园卡) & Dorm / Home Network
  // ---------------------------------------------------------------------------

  static const String campusCardServiceUrl =
      '$infoRoamingBaseUrl?yyfwid=2815F1713C4E71AADC36A84055CE273D';
  static const String campusCardTopUpUrl = campusCardServiceUrl;
  static const String campusCardLossUrl = campusCardServiceUrl;
  static const String campusCardSecuritySettingsUrl = campusCardServiceUrl;
  static const String campusCardAccessAuthUrl =
      '$infoRoamingBaseUrl?yyfwid=1282AA8C302795B03F2300DBAE6A9195';

  /// Dorm electricity purchase page on "我们的家园" (myhome.tsinghua.edu.cn).
  ///
  /// Note: INFO `yyfwid=C20D4771C54C52C878E4911F3ABC2F43` redirects to the
  /// network repair form (`Netweb_baoxiu_add2.aspx`), not electricity recharge,
  /// so electricity recharge opens the verified recharge page directly.
  static const String dormElectricityPurchaseUrl =
      'https://myhome.tsinghua.edu.cn/netweb_user/recharge_ele.aspx';
  static const String homePasswordResetUrl =
      '$infoRoamingBaseUrl?yyfwid=C20D4771C54C52C878E4911F3ABC2F43';

  // ---------------------------------------------------------------------------
  // Registrar & Academic Services (教务 / 研究生院 / 学籍 / 成绩)
  // ---------------------------------------------------------------------------

  static const String undergradCourseSelectionUrl =
      'https://zhjwxk.cic.tsinghua.edu.cn/xklogin.do';
  static const String gradCourseSelectionUrl =
      '$infoRoamingBaseUrl?yyfwid=1A31E069DEC5B045258D3C2C5F77606C';
  static const String studentStatusUrl =
      '$infoRoamingBaseUrl?yyfwid=AD359089D10D1EE4CE8CDAAE7CDA6ABC';
  static const String personalInfoMaintenanceUrl =
      '$infoRoamingBaseUrl?yyfwid=96949577F3AA95150F9FA86B817291F5';
  static const String gradRegistrationFormUrl =
      '$infoRoamingBaseUrl?yyfwid=702895F7A81C2188ABDD3CB5C57B3DB7';
  static const String courseOfferingsUrl =
      '$infoRoamingBaseUrl?yyfwid=73AF25D82DEFE49E9F2BB0A038EBE86E';
  static const String cetAdmissionTicketUrl =
      '$infoRoamingBaseUrl?yyfwid=86B7A38C3F3A1A86A1C9B393D7A3C3EE';
  static const String examDefermentUrl =
      '$infoRoamingBaseUrl?yyfwid=CD72A35E8A424D819EB2EB62B638CF30';
  static const String gradForeignLanguageExemptionUrl =
      '$infoRoamingBaseUrl?yyfwid=3BFFCBAA57846F62E2A2CA0082A1FA6A';
  static const String chineseTranscriptUrl =
      '$infoRoamingBaseUrl?yyfwid=E35232808C08C8C5F199F13BF6B7F5D0';
  static const String englishTranscriptUrl =
      '$infoRoamingBaseUrl?yyfwid=597A332960976516F3BFCCABD225C745';
  static const String printTranscriptRequestUrl =
      '$infoRoamingBaseUrl?yyfwid=DA6CC288DA0DA2939ABB0ECB8498FC02';
  static const String gradElectronicTranscriptUrl =
      '$infoRoamingBaseUrl?yyfwid=BB52F3912639721172593296761D8961';
  static const String enrollmentCertificateUrl =
      '$infoRoamingBaseUrl?yyfwid=614E30ABBA5842DB4A84F0A750CCB413';
  static const String courseAssessmentUrl =
      '$infoRoamingBaseUrl?yyfwid=0D8B99BA23FD2BA22428D9C8AA0AB508';
  static const String majorCurriculumPlanUrl =
      '$infoRoamingBaseUrl?yyfwid=15471EC97AF02C78E99247DBF679D232';
  static const String personalStudyPlanUrl =
      '$infoRoamingBaseUrl?yyfwid=60F05F1E7517DF754BAD56B23F7049BF';
  static const String gradFundingAwardsUrl =
      '$infoRoamingBaseUrl?yyfwid=93B36360E7DC8BFEF943F824E4B11FC5';
  static const String scholarshipApplicationUrl =
      '$infoRoamingBaseUrl?yyfwid=C40FD86CD80E21F3C7651DFF4B05CB3D';
  static const String gradDegreeApplicationUrl =
      '$infoRoamingBaseUrl?yyfwid=1470F1FCE74B3C17B52F9030FE206E0C';
  static const String gradPreGraduationUrl =
      '$infoRoamingBaseUrl?yyfwid=BB8CDF7324F3904643A83434DCE8F18B';
  static const String gradKeyStatusUpdateUrl =
      '$infoRoamingBaseUrl?yyfwid=566BDBBEAD92A218574910E54299A86D';
  static const String gradStatusChangeUrl =
      '$infoRoamingBaseUrl?yyfwid=E341FA19EFFC25FAA77C0534F3A6CE2C';
  static const String gradDeferredRegistrationUrl =
      '$infoRoamingBaseUrl?yyfwid=EE0A498108F887D7B236F7A3BF66F581';
  static const String seminarRoomBookingUrl =
      '$infoRoamingBaseUrl?yyfwid=764E8808EA090B2727B8A9C9E374B469';
  static const String libraryStudyRoomUrl = 'https://cab.lib.tsinghua.edu.cn/';
  static const String paperClaimUrl =
      '$infoRoamingBaseUrl?yyfwid=5DE9624C25DEFE7D4E155067B8ADBA71';

  // ---------------------------------------------------------------------------
  // Finance & Reimbursement (财务 / 交费 / 医保 / 报账)
  // ---------------------------------------------------------------------------

  static const String onlinePaymentUrl =
      '$infoRoamingBaseUrl?yyfwid=FF64DE15F6E17E49236E60789BD789E2';
  static const String stipendQueryUrl =
      '$infoRoamingBaseUrl?yyfwid=097FFD6A5B33EE36CE00572177222262';
  static const String paymentInfoUrl =
      '$infoRoamingBaseUrl?yyfwid=FEB9E1CD3E0E364BC1566E6E179F5748';
  static const String medicalInsuranceUrl =
      '$infoRoamingBaseUrl?yyfwid=421A30234FC02A186C8245CAD6FFF0AC';
  static const String dormFeeUrl =
      '$infoRoamingBaseUrl?yyfwid=CC2AD3456D7662CC2979720DDEEF8FDE';
  static const String bankAccountUrl =
      '$infoRoamingBaseUrl?yyfwid=0E38950DDF6EB68B526369E7C81E672C';
  static const String financePlatformUrl =
      '$infoRoamingBaseUrl?yyfwid=4E316FC5EDBC7161F39108B20D98588D';
  static const String selfServiceReimbursementUrl =
      '$infoRoamingBaseUrl?yyfwid=95E04FA9C49C5555E6ED1A642A043B9B';
  static const String travelPlatformUrl =
      '$infoRoamingBaseUrl?yyfwid=CD05729FB854ED49C7375EA27ECE7225';

  // ---------------------------------------------------------------------------
  // Research & Lab Services (科研 / 实验室)
  // ---------------------------------------------------------------------------

  static const String labSafetyManagementUrl =
      '$infoRoamingBaseUrl?yyfwid=7523FAA09A554A9BA95EFED1674BCD4B';
  static const String instrumentSharingUrl =
      '$infoRoamingBaseUrl?yyfwid=7046B512438406452AF0E67DF66EB0BC';

  // ---------------------------------------------------------------------------
  // Campus Life & Public Services (校园生活 / 报备 / 医疗 / 报修 / 活动)
  // ---------------------------------------------------------------------------

  static const String campusAppealsUrl =
      '$infoRoamingBaseUrl?yyfwid=2C12D1DA93D576295AF6FE321F2C42DD';
  static const String domesticDormApplicationUrl =
      '$infoRoamingBaseUrl?yyfwid=99EE3B4CD5592FBE4FEFE33B196E8AE0';
  static const String gradOffCampusSubsidyUrl =
      '$infoRoamingBaseUrl?yyfwid=182A13588B985642E8D5E567CAF05E5E';
  static const String hospitalRegistrationUrl =
      '$infoRoamingBaseUrl?yyfwid=7BEE09CDD1249B1AB3E2CF2E598C0B0B';
  static const String healthCheckupQueryUrl =
      '$infoRoamingBaseUrl?yyfwid=805533365A32CFB9FE596D36CC35271B';
  static const String diningServicesUrl =
      '$infoRoamingBaseUrl?yyfwid=DCD747B37D4A0D9A077278E9AB98EC56';
  static const String dormRepairUrl =
      '$infoRoamingBaseUrl?yyfwid=4AC7B911EE3330B25E87E355A83F3EAD';
  static const String logisticsRepairDirectUrl =
      'https://93001.tsinghua.edu.cn/#/repair';
  static const String housingServicesUrl =
      '$infoRoamingBaseUrl?yyfwid=A66975F9F5122E0CCF6AB3BFDA473986';
  static const String phoneDirectoryUrl =
      '$infoRoamingBaseUrl?yyfwid=1840BBF188342360C6D9D4494118B66E';
  static const String sportsVenueBookingUrl =
      '$infoRoamingBaseUrl?yyfwid=5539ECF8CD815C7D3F5A8EE0A2D72441';
  static const String visitorRegistrationUrl =
      '$infoRoamingBaseUrl?yyfwid=29D037F2FD63BA8209FA410A8FBDD799';
  static const String temporaryVisitorRegistrationUrl =
      '$infoRoamingBaseUrl?yyfwid=C52889552AA7F89258B3A38DF9DBAF27';
  static const String noIdVisitorBookingUrl =
      '$infoRoamingBaseUrl?yyfwid=3E5289463C389D0101E9BE262CDA49DD';
  static const String collectiveHukouServiceUrl =
      '$infoRoamingBaseUrl?yyfwid=B91DE4BB14A920179EBF6E4784F63298';
  static const String meetingRoomBookingUrl =
      '$infoRoamingBaseUrl?yyfwid=DC94DB62749D3B58D3C5A90FF1B3176E';
  static const String historyMuseumBookingUrl =
      '$infoRoamingBaseUrl?yyfwid=1B4071DFDFC3E5BB2E4078096EE65A1A';
  static const String campusEventsUrl =
      'https://info.tsinghua.edu.cn/f/info/hdrc_fg/student/index';
  static const String universityLeadershipMailboxUrl =
      'https://info.tsinghua.edu.cn/f/info/protal/route/P_JSSY_ZCDH_YJYFK_XLDXX';

  // ---------------------------------------------------------------------------
  // Digital & Productivity Services (信息化服务)
  // ---------------------------------------------------------------------------

  static const String campusMailboxUrl =
      '$infoRoamingBaseUrl?yyfwid=F315577F5BF20E1B1668EDD594B2C04F';
  static const String campusCloudDriveUrl =
      '$infoRoamingBaseUrl?yyfwid=A3F93CECF784DC16DC009C166AC6299C';
  static const String softwareResourcesUrl =
      '$infoRoamingBaseUrl?yyfwid=9AE1CAA493EDCAE0E937837696350BB6';
  static const String campusDeepSeekUrl =
      '$infoRoamingBaseUrl?yyfwid=19D04E39D96B36C494F2E48A1A4741FD';
  static const String codeHostingUrl =
      '$infoRoamingBaseUrl?yyfwid=8D679B2A230EEBCE6B24D6B0BAE6ECA5';
  static const String collaborativeLatexUrl =
      '$infoRoamingBaseUrl?yyfwid=DF6AFB0519D0E8F7954BF5B588B64F6C';

  // ---------------------------------------------------------------------------
  // Career, Graduation & Identity Account (就业 / 离校 / 统一身份认证)
  // ---------------------------------------------------------------------------

  static const String careerGraduationUrl =
      '$infoRoamingBaseUrl?yyfwid=C8327B5B856A776D11F3CD0414045143';
  static const String graduationClearanceUrl =
      '$infoRoamingBaseUrl?yyfwid=3208B28882E8FF5E101D936F5EA4DD0B';
  static const String accountPasswordChangeUrl =
      'https://id.tsinghua.edu.cn/do/off/ui/pwd/change';

  // ---------------------------------------------------------------------------
  // Additional High-Frequency Campus Portals
  // ---------------------------------------------------------------------------

  static const String campusWebVpnUrl = 'https://webvpn.tsinghua.edu.cn/';
  static const String counselingCenterUrl = 'https://xinli.tsinghua.edu.cn/';
  static const String workStudyUrl =
      '$infoRoamingBaseUrl?yyfwid=C40FD86CD80E21F3C7651DFF4B05CB3D';
  static const String internationalExchangeUrl =
      '$infoRoamingBaseUrl?yyfwid=E40FEBE22D5EA347AB39DCE1F64F8B21';
  // No standalone Info Portal yyfwid exists for campus-wide lost & found;
  // keep the Info Portal entry as a safe fallback.
  static const String campusLostAndFoundUrl = 'https://info.tsinghua.edu.cn/';

  /// Complete catalog of verified Tsinghua WebView destinations.
  static const List<CampusWebViewDestination> destinations =
      <CampusWebViewDestination>[
        // THOS & Governance
        CampusWebViewDestination(
          id: 'campus_appeals',
          title: '校园接诉即办',
          url: campusAppealsUrl,
          category: CampusWebViewCategory.campusLife,
          yyfwid: '2C12D1DA93D576295AF6FE321F2C42DD',
        ),
        CampusWebViewDestination(
          id: 'thos_portal',
          title: '在线服务系统 (THOS)',
          url: thosPortalUrl,
          category: CampusWebViewCategory.thos,
          yyfwid: '56B13DDF68BB3DEA13D98E1E3E776D3E',
        ),
        CampusWebViewDestination(
          id: 'domestic_dorm_application',
          title: '国内学生住宿申请及调整',
          url: domesticDormApplicationUrl,
          category: CampusWebViewCategory.campusLife,
          yyfwid: '99EE3B4CD5592FBE4FEFE33B196E8AE0',
        ),
        CampusWebViewDestination(
          id: 'grad_off_campus_subsidy',
          title: '研究生不住宿专项补助申请',
          url: gradOffCampusSubsidyUrl,
          category: CampusWebViewCategory.campusLife,
          yyfwid: '182A13588B985642E8D5E567CAF05E5E',
        ),

        // Registrar & Academic
        CampusWebViewDestination(
          id: 'student_status',
          title: '学籍信息',
          url: studentStatusUrl,
          category: CampusWebViewCategory.registrar,
          yyfwid: 'AD359089D10D1EE4CE8CDAAE7CDA6ABC',
        ),
        CampusWebViewDestination(
          id: 'personal_info_maintenance',
          title: '个人信息维护',
          url: personalInfoMaintenanceUrl,
          category: CampusWebViewCategory.registrar,
          yyfwid: '96949577F3AA95150F9FA86B817291F5',
        ),
        CampusWebViewDestination(
          id: 'undergrad_course_selection',
          title: '本科生选课',
          url: undergradCourseSelectionUrl,
          category: CampusWebViewCategory.registrar,
        ),
        CampusWebViewDestination(
          id: 'grad_course_selection',
          title: '研究生选课',
          url: gradCourseSelectionUrl,
          category: CampusWebViewCategory.registrar,
          yyfwid: '1A31E069DEC5B045258D3C2C5F77606C',
        ),
        CampusWebViewDestination(
          id: 'grad_registration_form',
          title: '研究生登记表',
          url: gradRegistrationFormUrl,
          category: CampusWebViewCategory.registrar,
          yyfwid: '702895F7A81C2188ABDD3CB5C57B3DB7',
        ),
        CampusWebViewDestination(
          id: 'course_offerings',
          title: '开课信息',
          url: courseOfferingsUrl,
          category: CampusWebViewCategory.registrar,
          yyfwid: '73AF25D82DEFE49E9F2BB0A038EBE86E',
        ),
        CampusWebViewDestination(
          id: 'cet_admission_ticket',
          title: '四六级准考证',
          url: cetAdmissionTicketUrl,
          category: CampusWebViewCategory.registrar,
          yyfwid: '86B7A38C3F3A1A86A1C9B393D7A3C3EE',
        ),
        CampusWebViewDestination(
          id: 'exam_deferment',
          title: '缓考申请',
          url: examDefermentUrl,
          category: CampusWebViewCategory.registrar,
          yyfwid: 'CD72A35E8A424D819EB2EB62B638CF30',
        ),
        CampusWebViewDestination(
          id: 'grad_foreign_language_exemption',
          title: '研究生学位要求外语课程免修申请',
          url: gradForeignLanguageExemptionUrl,
          category: CampusWebViewCategory.registrar,
          yyfwid: '3BFFCBAA57846F62E2A2CA0082A1FA6A',
        ),
        CampusWebViewDestination(
          id: 'chinese_transcript',
          title: '中文成绩单',
          url: chineseTranscriptUrl,
          category: CampusWebViewCategory.registrar,
          yyfwid: 'E35232808C08C8C5F199F13BF6B7F5D0',
        ),
        CampusWebViewDestination(
          id: 'english_transcript',
          title: '英文成绩单',
          url: englishTranscriptUrl,
          category: CampusWebViewCategory.registrar,
          yyfwid: '597A332960976516F3BFCCABD225C745',
        ),
        CampusWebViewDestination(
          id: 'print_transcript_request',
          title: '打印成绩单申请',
          url: printTranscriptRequestUrl,
          category: CampusWebViewCategory.registrar,
          yyfwid: 'DA6CC288DA0DA2939ABB0ECB8498FC02',
        ),
        CampusWebViewDestination(
          id: 'grad_electronic_transcript',
          title: '研究生电子成绩单下载（毕业生）',
          url: gradElectronicTranscriptUrl,
          category: CampusWebViewCategory.registrar,
          yyfwid: 'BB52F3912639721172593296761D8961',
        ),
        CampusWebViewDestination(
          id: 'enrollment_certificate',
          title: '打印在读证明申请',
          url: enrollmentCertificateUrl,
          category: CampusWebViewCategory.registrar,
          yyfwid: '614E30ABBA5842DB4A84F0A750CCB413',
        ),
        CampusWebViewDestination(
          id: 'course_assessment',
          title: '学生课程学习反馈 (评教)',
          url: courseAssessmentUrl,
          category: CampusWebViewCategory.registrar,
          yyfwid: '0D8B99BA23FD2BA22428D9C8AA0AB508',
        ),
        CampusWebViewDestination(
          id: 'major_curriculum_plan',
          title: '本专业培养方案',
          url: majorCurriculumPlanUrl,
          category: CampusWebViewCategory.registrar,
          yyfwid: '15471EC97AF02C78E99247DBF679D232',
        ),
        CampusWebViewDestination(
          id: 'personal_study_plan',
          title: '制定个人培养计划',
          url: personalStudyPlanUrl,
          category: CampusWebViewCategory.registrar,
          yyfwid: '60F05F1E7517DF754BAD56B23F7049BF',
        ),
        CampusWebViewDestination(
          id: 'grad_funding_awards',
          title: '研究生资助奖励',
          url: gradFundingAwardsUrl,
          category: CampusWebViewCategory.registrar,
          yyfwid: '93B36360E7DC8BFEF943F824E4B11FC5',
        ),
        CampusWebViewDestination(
          id: 'scholarship_application',
          title: '奖助学金申请',
          url: scholarshipApplicationUrl,
          category: CampusWebViewCategory.registrar,
          yyfwid: 'C40FD86CD80E21F3C7651DFF4B05CB3D',
        ),
        CampusWebViewDestination(
          id: 'grad_degree_application',
          title: '研究生学位申请',
          url: gradDegreeApplicationUrl,
          category: CampusWebViewCategory.registrar,
          yyfwid: '1470F1FCE74B3C17B52F9030FE206E0C',
        ),
        CampusWebViewDestination(
          id: 'grad_pre_graduation',
          title: '研究生毕业预申请',
          url: gradPreGraduationUrl,
          category: CampusWebViewCategory.registrar,
          yyfwid: 'BB8CDF7324F3904643A83434DCE8F18B',
        ),
        CampusWebViewDestination(
          id: 'grad_key_status_update',
          title: '研究生学籍关键信息更新',
          url: gradKeyStatusUpdateUrl,
          category: CampusWebViewCategory.registrar,
          yyfwid: '566BDBBEAD92A218574910E54299A86D',
        ),
        CampusWebViewDestination(
          id: 'grad_status_change',
          title: '研究生学籍异动申请',
          url: gradStatusChangeUrl,
          category: CampusWebViewCategory.registrar,
          yyfwid: 'E341FA19EFFC25FAA77C0534F3A6CE2C',
        ),
        CampusWebViewDestination(
          id: 'grad_deferred_registration',
          title: '研究生暂缓注册申请',
          url: gradDeferredRegistrationUrl,
          category: CampusWebViewCategory.registrar,
          yyfwid: 'EE0A498108F887D7B236F7A3BF66F581',
        ),
        CampusWebViewDestination(
          id: 'seminar_room_booking',
          title: '教学楼研讨间预约',
          url: seminarRoomBookingUrl,
          category: CampusWebViewCategory.registrar,
          yyfwid: '764E8808EA090B2727B8A9C9E374B469',
        ),
        CampusWebViewDestination(
          id: 'paper_claim',
          title: '论文认领',
          url: paperClaimUrl,
          category: CampusWebViewCategory.research,
          yyfwid: '5DE9624C25DEFE7D4E155067B8ADBA71',
        ),

        // Finance
        CampusWebViewDestination(
          id: 'online_payment',
          title: '网上交费',
          url: onlinePaymentUrl,
          category: CampusWebViewCategory.finance,
          yyfwid: 'FF64DE15F6E17E49236E60789BD789E2',
          canonicalFlowKey: flowTuitionAndDormPayment,
        ),
        CampusWebViewDestination(
          id: 'stipend_query',
          title: '助学金查询',
          url: stipendQueryUrl,
          category: CampusWebViewCategory.finance,
          yyfwid: '097FFD6A5B33EE36CE00572177222262',
        ),
        CampusWebViewDestination(
          id: 'payment_info',
          title: '交费信息',
          url: paymentInfoUrl,
          category: CampusWebViewCategory.finance,
          yyfwid: 'FEB9E1CD3E0E364BC1566E6E179F5748',
        ),
        CampusWebViewDestination(
          id: 'medical_insurance',
          title: '医疗保险',
          url: medicalInsuranceUrl,
          category: CampusWebViewCategory.finance,
          yyfwid: '421A30234FC02A186C8245CAD6FFF0AC',
          canonicalFlowKey: flowHospitalReimbursement,
        ),
        CampusWebViewDestination(
          id: 'dorm_fee',
          title: '住宿费',
          url: dormFeeUrl,
          category: CampusWebViewCategory.finance,
          yyfwid: 'CC2AD3456D7662CC2979720DDEEF8FDE',
          canonicalFlowKey: flowTuitionAndDormPayment,
        ),
        CampusWebViewDestination(
          id: 'bank_account',
          title: '银行账号',
          url: bankAccountUrl,
          category: CampusWebViewCategory.finance,
          yyfwid: '0E38950DDF6EB68B526369E7C81E672C',
        ),
        CampusWebViewDestination(
          id: 'finance_platform',
          title: '财务综合服务平台',
          url: financePlatformUrl,
          category: CampusWebViewCategory.finance,
          yyfwid: '4E316FC5EDBC7161F39108B20D98588D',
        ),
        CampusWebViewDestination(
          id: 'self_service_reimbursement',
          title: '自助报账',
          url: selfServiceReimbursementUrl,
          category: CampusWebViewCategory.finance,
          yyfwid: '95E04FA9C49C5555E6ED1A642A043B9B',
        ),
        CampusWebViewDestination(
          id: 'travel_platform',
          title: '差旅服务平台',
          url: travelPlatformUrl,
          category: CampusWebViewCategory.finance,
          yyfwid: 'CD05729FB854ED49C7375EA27ECE7225',
        ),

        // Research & Lab
        CampusWebViewDestination(
          id: 'lab_safety_management',
          title: '实验室安全管理',
          url: labSafetyManagementUrl,
          category: CampusWebViewCategory.research,
          yyfwid: '7523FAA09A554A9BA95EFED1674BCD4B',
        ),
        CampusWebViewDestination(
          id: 'instrument_sharing',
          title: '仪器共享服务平台',
          url: instrumentSharingUrl,
          category: CampusWebViewCategory.research,
          yyfwid: '7046B512438406452AF0E67DF66EB0BC',
        ),

        // Campus Life & Public Services
        CampusWebViewDestination(
          id: 'hospital_registration',
          title: '网上挂号',
          url: hospitalRegistrationUrl,
          category: CampusWebViewCategory.campusLife,
          yyfwid: '7BEE09CDD1249B1AB3E2CF2E598C0B0B',
          canonicalFlowKey: flowHospitalRegistration,
        ),
        CampusWebViewDestination(
          id: 'health_checkup_query',
          title: '健康体检查询',
          url: healthCheckupQueryUrl,
          category: CampusWebViewCategory.campusLife,
          yyfwid: '805533365A32CFB9FE596D36CC35271B',
        ),
        CampusWebViewDestination(
          id: 'dining_services',
          title: '餐饮服务',
          url: diningServicesUrl,
          category: CampusWebViewCategory.campusLife,
          yyfwid: 'DCD747B37D4A0D9A077278E9AB98EC56',
          canonicalFlowKey: flowLogisticsDining,
        ),
        CampusWebViewDestination(
          id: 'dorm_repair',
          title: '网上报修',
          url: dormRepairUrl,
          category: CampusWebViewCategory.campusLife,
          yyfwid: '4AC7B911EE3330B25E87E355A83F3EAD',
          canonicalFlowKey: flowLogisticsRepair,
        ),
        CampusWebViewDestination(
          id: 'housing_services',
          title: '住宿服务',
          url: housingServicesUrl,
          category: CampusWebViewCategory.campusLife,
          yyfwid: 'A66975F9F5122E0CCF6AB3BFDA473986',
          canonicalFlowKey: flowLogisticsHotelBooking,
        ),
        CampusWebViewDestination(
          id: 'phone_directory',
          title: '电话查询',
          url: phoneDirectoryUrl,
          category: CampusWebViewCategory.campusLife,
          yyfwid: '1840BBF188342360C6D9D4494118B66E',
        ),
        CampusWebViewDestination(
          id: 'sports_venue_booking',
          title: '体育场馆预约',
          url: sportsVenueBookingUrl,
          category: CampusWebViewCategory.campusLife,
          yyfwid: '5539ECF8CD815C7D3F5A8EE0A2D72441',
          canonicalFlowKey: flowSportsOnlinePayment,
        ),
        CampusWebViewDestination(
          id: 'visitor_registration',
          title: '亲友来访人员报备',
          url: visitorRegistrationUrl,
          category: CampusWebViewCategory.campusLife,
          yyfwid: '29D037F2FD63BA8209FA410A8FBDD799',
        ),
        CampusWebViewDestination(
          id: 'temporary_visitor_registration',
          title: '临时来访报备',
          url: temporaryVisitorRegistrationUrl,
          category: CampusWebViewCategory.campusLife,
          yyfwid: 'C52889552AA7F89258B3A38DF9DBAF27',
        ),
        CampusWebViewDestination(
          id: 'no_id_visitor_booking',
          title: '学生访客（无身份证人员）预约',
          url: noIdVisitorBookingUrl,
          category: CampusWebViewCategory.campusLife,
          yyfwid: '3E5289463C389D0101E9BE262CDA49DD',
        ),
        CampusWebViewDestination(
          id: 'collective_hukou_service',
          title: '集体户口服务',
          url: collectiveHukouServiceUrl,
          category: CampusWebViewCategory.campusLife,
          yyfwid: 'B91DE4BB14A920179EBF6E4784F63298',
        ),
        CampusWebViewDestination(
          id: 'meeting_room_booking',
          title: '会议室预定',
          url: meetingRoomBookingUrl,
          category: CampusWebViewCategory.campusLife,
          yyfwid: 'DC94DB62749D3B58D3C5A90FF1B3176E',
          canonicalFlowKey: flowInfoMeetingRoomBooking,
        ),
        CampusWebViewDestination(
          id: 'history_museum_booking',
          title: '校史馆预约服务',
          url: historyMuseumBookingUrl,
          category: CampusWebViewCategory.campusLife,
          yyfwid: '1B4071DFDFC3E5BB2E4078096EE65A1A',
          canonicalFlowKey: flowHistoryMuseumBooking,
        ),
        CampusWebViewDestination(
          id: 'campus_events',
          title: '活动日程',
          url: campusEventsUrl,
          category: CampusWebViewCategory.campusLife,
        ),
        CampusWebViewDestination(
          id: 'university_leadership_mailbox',
          title: '校领导信箱',
          url: universityLeadershipMailboxUrl,
          category: CampusWebViewCategory.campusLife,
          canonicalFlowKey: flowPresidentMailbox,
        ),
        CampusWebViewDestination(
          id: 'dorm_electricity_purchase',
          title: '宿舍电费购电',
          url: dormElectricityPurchaseUrl,
          category: CampusWebViewCategory.campusLife,
          canonicalFlowKey: flowElectricityRecharge,
        ),
        CampusWebViewDestination(
          id: 'library_study_room',
          title: '图书馆研讨间预约',
          url: libraryStudyRoomUrl,
          category: CampusWebViewCategory.campusLife,
          canonicalFlowKey: flowLibraryStudyRoomBooking,
        ),

        // Campus Card & Digital Services
        CampusWebViewDestination(
          id: 'campus_card_service',
          title: '校园卡综合服务',
          url: campusCardServiceUrl,
          category: CampusWebViewCategory.campusCard,
          yyfwid: '2815F1713C4E71AADC36A84055CE273D',
          canonicalFlowKey: flowCampusCardQrTopUp,
        ),
        CampusWebViewDestination(
          id: 'campus_card_access_auth',
          title: '校园卡门禁数据授权申请',
          url: campusCardAccessAuthUrl,
          category: CampusWebViewCategory.campusCard,
          yyfwid: '1282AA8C302795B03F2300DBAE6A9195',
          canonicalFlowKey: flowCampusCardAccessAuth,
        ),
        CampusWebViewDestination(
          id: 'campus_mailbox',
          title: '清华邮箱',
          url: campusMailboxUrl,
          category: CampusWebViewCategory.digitalServices,
          yyfwid: 'F315577F5BF20E1B1668EDD594B2C04F',
        ),
        CampusWebViewDestination(
          id: 'campus_cloud_drive',
          title: '清华云盘',
          url: campusCloudDriveUrl,
          category: CampusWebViewCategory.digitalServices,
          yyfwid: 'A3F93CECF784DC16DC009C166AC6299C',
        ),
        CampusWebViewDestination(
          id: 'software_resources',
          title: '软件资源',
          url: softwareResourcesUrl,
          category: CampusWebViewCategory.digitalServices,
          yyfwid: '9AE1CAA493EDCAE0E937837696350BB6',
        ),
        CampusWebViewDestination(
          id: 'campus_deepseek',
          title: 'DeepSeek服务',
          url: campusDeepSeekUrl,
          category: CampusWebViewCategory.digitalServices,
          yyfwid: '19D04E39D96B36C494F2E48A1A4741FD',
        ),
        CampusWebViewDestination(
          id: 'code_hosting',
          title: '代码托管服务',
          url: codeHostingUrl,
          category: CampusWebViewCategory.digitalServices,
          yyfwid: '8D679B2A230EEBCE6B24D6B0BAE6ECA5',
        ),
        CampusWebViewDestination(
          id: 'collaborative_latex',
          title: '在线协作LaTeX编辑',
          url: collaborativeLatexUrl,
          category: CampusWebViewCategory.digitalServices,
          yyfwid: 'DF6AFB0519D0E8F7954BF5B588B64F6C',
        ),

        // Career, Graduation & Account
        CampusWebViewDestination(
          id: 'career_graduation',
          title: '就业手续办理',
          url: careerGraduationUrl,
          category: CampusWebViewCategory.careerAndAccount,
          yyfwid: 'C8327B5B856A776D11F3CD0414045143',
        ),
        CampusWebViewDestination(
          id: 'graduation_clearance',
          title: '离校办理',
          url: graduationClearanceUrl,
          category: CampusWebViewCategory.careerAndAccount,
          yyfwid: '3208B28882E8FF5E101D936F5EA4DD0B',
        ),
        CampusWebViewDestination(
          id: 'account_password_change',
          title: '统一身份修改密码',
          url: accountPasswordChangeUrl,
          category: CampusWebViewCategory.careerAndAccount,
          canonicalFlowKey: flowAccountPasswordChange,
        ),

        // Additional High-Frequency Portals
        CampusWebViewDestination(
          id: 'rain_classroom',
          title: '荷塘雨课堂',
          url: rainClassroomUrl,
          category: CampusWebViewCategory.learn,
        ),
        CampusWebViewDestination(
          id: 'campus_webvpn',
          title: '校外 WebVPN',
          url: campusWebVpnUrl,
          category: CampusWebViewCategory.digitalServices,
        ),
        CampusWebViewDestination(
          id: 'counseling_center',
          title: '心理发展指导中心',
          url: counselingCenterUrl,
          category: CampusWebViewCategory.campusLife,
        ),
        CampusWebViewDestination(
          id: 'work_study',
          title: '勤工助学与三助岗位',
          url: workStudyUrl,
          category: CampusWebViewCategory.finance,
          yyfwid: 'C40FD86CD80E21F3C7651DFF4B05CB3D',
        ),
        CampusWebViewDestination(
          id: 'international_exchange',
          title: '国际交流与出国境审批',
          url: internationalExchangeUrl,
          category: CampusWebViewCategory.registrar,
          yyfwid: 'E40FEBE22D5EA347AB39DCE1F64F8B21',
        ),
        CampusWebViewDestination(
          id: 'campus_lost_and_found',
          title: '校园失物招领',
          url: campusLostAndFoundUrl,
          category: CampusWebViewCategory.campusLife,
        ),
      ];

  static CampusWebViewDestination? findById(String id) {
    for (final destination in destinations) {
      if (destination.id == id) return destination;
    }
    return null;
  }

  static List<CampusWebViewDestination> byCategory(
    CampusWebViewCategory category,
  ) {
    return destinations
        .where((destination) => destination.category == category)
        .toList(growable: false);
  }
}
