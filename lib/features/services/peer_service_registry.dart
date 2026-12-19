import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'package:thudo/core/webview/campus_webview_models.dart';
import 'package:thudo/core/webview/campus_webview_registry.dart';

import 'package:thudo/features/academic_extra/academic_extra_page.dart';
export 'package:thudo/features/registrar/all_exams_page.dart'
    show AllExamsPage, AllExamsView;
import 'package:thudo/features/campus_life_extra/campus_life_extra_page.dart';
import 'package:thudo/features/finance/finance_page.dart';
import 'package:thudo/features/sports/sports_page.dart';
import 'package:thudo/features/thos/thos_pending.dart';

import 'extra_campus_services_page.dart';
import 'p2_campus_read_views.dart';
import 'service_models.dart';
import 'yuketang_read_page.dart';
import 'teaching_study_room_page.dart';

/// Metadata for a peer-level campus service rendered as an equal [ServiceCard]
/// across the Service Catalog and Overview dashboard.
@immutable
class PeerServiceSpec {
  const PeerServiceSpec({
    required this.id,
    required this.title,
    required this.category,
    required this.summary,
    required this.icon,
    this.serviceIcon = ServiceIcon.generic,
    this.keywords = const [],
    this.supportsSwrGlance = false,
    this.supportsDashboardPin = true,
    this.glanceCapability,
    this.extraTabIndex,
    this.capabilityId,
  });

  final String id;
  final String title;
  final ServiceCategory category;
  final String summary;
  final IconData icon;
  final ServiceIcon serviceIcon;
  final List<String> keywords;
  final bool supportsSwrGlance;

  /// Whether this peer service is accepted by Rust's
  /// `ExperiencePreferencesDto::validate()` `pinned_services` allowlist.
  final bool supportsDashboardPin;
  final String? glanceCapability;

  /// Target tab index inside [ExtraCampusServicesPage] for `extra_*` services.
  final int? extraTabIndex;

  /// Optional student capability id (`featureAvailabilityProvider`) governing
  /// undergraduate/graduate visibility in the service catalog.
  final String? capabilityId;

  ServiceItem toServiceItem() => ServiceItem(
    id: id,
    title: title,
    category: category,
    summary: summary,
    icon: serviceIcon,
    customIcon: icon,
    keywords: keywords,
    status: ServiceStatus.available,
    availability: 'available',
    capabilities: glanceCapability == null
        ? const []
        : <String>[glanceCapability!],
  );
}

/// Metadata descriptor for any dashboard-pinnable campus service (core or peer).
@immutable
class DashboardServiceOption {
  const DashboardServiceOption({
    required this.id,
    required this.title,
    required this.category,
    required this.summary,
    required this.icon,
    this.keywords = const [],
    this.isPeer = false,
  });

  final String id;
  final String title;
  final ServiceCategory category;
  final String summary;
  final IconData icon;
  final List<String> keywords;
  final bool isPeer;

  bool matchesSearch(String normalizedQuery) {
    if (normalizedQuery.isEmpty) return true;
    if (title.toLowerCase().contains(normalizedQuery)) return true;
    if (category.label.toLowerCase().contains(normalizedQuery)) return true;
    if (summary.toLowerCase().contains(normalizedQuery)) return true;
    return keywords.any(
      (keyword) => keyword.toLowerCase().contains(normalizedQuery),
    );
  }
}

/// Core 9 Rust-catalog service descriptors used as presentation fallbacks
/// when customizing Overview before the live catalog resolves.
const List<DashboardServiceOption> coreDashboardServiceOptions = [
  DashboardServiceOption(
    id: 'learn',
    title: '网络学堂',
    category: ServiceCategory.academics,
    summary: '查看课程列表、公告、作业与教学文件',
    icon: Icons.school_outlined,
    keywords: ['网络学堂', '课程', '作业', '课件', '公告', 'learn'],
  ),
  DashboardServiceOption(
    id: 'grades',
    title: '考试成绩',
    category: ServiceCategory.academics,
    summary: '查询课程成绩、绩点与中英文成绩单',
    icon: Icons.school_outlined,
    keywords: ['教务', '成绩', '考试成绩', '绩点', 'GPA', '成绩单', 'grades', 'registrar'],
  ),
  DashboardServiceOption(
    id: 'exams',
    title: '考试安排',
    category: ServiceCategory.academics,
    summary: '查看考试日程、倒计时与考场座位',
    icon: Icons.event_note_outlined,
    keywords: ['教务', '考试', '考试安排', '考场', '座位', '倒计时', 'exams', 'registrar'],
  ),
  DashboardServiceOption(
    id: 'info',
    title: '信息门户',
    category: ServiceCategory.campus,
    summary: '浏览校园公告资讯、站内消息与信息门户全站检索',
    icon: Icons.newspaper_outlined,
    keywords: ['信息门户', '资讯', '公告', '新闻', '站内消息', '消息', '全站检索', '搜索', 'info'],
  ),
  DashboardServiceOption(
    id: 'library',
    title: '图书馆',
    category: ServiceCategory.library,
    summary: '查看图书馆座位区域与空闲状态',
    icon: Icons.local_library_outlined,
    keywords: ['图书馆', '座位', '自习', 'library'],
  ),
  DashboardServiceOption(
    id: 'campus_card',
    title: '校园卡',
    category: ServiceCategory.campus,
    summary: '查看校园卡余额与近期消费流水',
    icon: Icons.credit_card_outlined,
    keywords: ['校园卡', '一卡通', '余额', '消费', 'campus_card'],
  ),
  DashboardServiceOption(
    id: 'classroom',
    title: '空闲教室',
    category: ServiceCategory.campus,
    summary: '查看空闲教室、教学楼研讨间与借用申请',
    icon: Icons.meeting_room_outlined,
    keywords: ['教室', '空闲教室', '空教室', '教学楼', '研讨间', '自习', '自习室', '借用', 'classroom'],
  ),
  DashboardServiceOption(
    id: 'electricity',
    title: '宿舍电费',
    category: ServiceCategory.life,
    summary: '查看宿舍剩余电量与缴费记录',
    icon: Icons.bolt_outlined,
    keywords: ['电费', '宿舍电费', '电量', '缴费', 'electricity'],
  ),
  DashboardServiceOption(
    id: 'tunet',
    title: '校园网',
    category: ServiceCategory.connectivity,
    summary: '校园网认证连接、账户余额、流量与在线终端管理',
    icon: Icons.wifi_outlined,
    keywords: [
      '校园网',
      '网络自助',
      '上网',
      '认证',
      'wifi',
      '流量',
      '在线设备',
      '计费',
      '网费',
      'tunet',
      'usereg',
    ],
  ),
];

/// Peer services intentionally hidden from the Service Catalog and Home picker
/// because their capabilities are integrated into a primary service entry.
const Set<String> hiddenCatalogServiceIds = <String>{
  'usereg',
  'finance_graduate_income',
  'sports_my_records',
  'extra_discover_library_account',
  'academic_yuketang',
};

/// Canonical Service Catalog ID mapping for deduplicated legacy pinned IDs so
/// Home pinned cards are always a strict subset of visible Service Catalog cards.
const Map<String, String> canonicalCatalogServiceIdAliases = <String, String>{
  'usereg': 'tunet',
  'finance_graduate_income': 'finance_bank_ledger',
  'sports_my_records': 'sports_availability',
  'extra_discover_library_account': 'extra_discover',
  'extra_library_traffic': 'library',
};

/// Resolves a legacy or deduplicated service ID to its canonical Service Catalog ID.
String canonicalCatalogServiceId(String id) =>
    canonicalCatalogServiceIdAliases[id] ?? id;

/// All 20 peer-level campus services matching Rust `experience.rs` pinned IDs.
const List<PeerServiceSpec> allPeerServices = [
  PeerServiceSpec(
    id: 'laundry',
    title: '洗衣机',
    category: ServiceCategory.life,
    summary: '查看默认宿舍楼空闲洗衣机与烘干机',
    icon: Icons.local_laundry_service_outlined,
    serviceIcon: ServiceIcon.laundry,
    keywords: ['洗衣机', '烘干机', '洗衣房', '宿舍', '生活', 'laundry'],
    supportsSwrGlance: true,
    glanceCapability: 'read_laundry',
  ),
  PeerServiceSpec(
    id: 'thos',
    title: '网上服务大厅',
    category: ServiceCategory.administration,
    summary: '查看办事大厅待办事项与校园在线服务',
    icon: Icons.account_balance_outlined,
    keywords: ['办事大厅', '网上服务大厅', '待办', '审批', '流程', 'thos'],
    supportsSwrGlance: true,
    glanceCapability: 'read_pending',
  ),
  PeerServiceSpec(
    id: 'sports_availability',
    title: '体育场馆余量',
    category: ServiceCategory.campus,
    summary: '查询场馆空闲时段与快速预约',
    icon: Icons.sports_tennis_outlined,
    keywords: ['体育', '场馆', '预约', '余量', '羽毛球', '游泳', '网球', 'sports'],
  ),
  PeerServiceSpec(
    id: 'sports_my_records',
    title: '我的体育预约',
    category: ServiceCategory.campus,
    summary: '查看已预约场馆与核销记录',
    icon: Icons.event_available_outlined,
    keywords: ['体育', '预约记录', '我的预约', '场馆', '核销', 'sports'],
    supportsDashboardPin: false,
  ),
  PeerServiceSpec(
    id: 'finance_graduate_income',
    title: '研究生补助',
    capabilityId: 'graduate_income_result',
    category: ServiceCategory.administration,
    summary: '查询助研助教与奖助发放明细',
    icon: Icons.payments_outlined,
    keywords: ['财务', '补助', '奖学金', '助研', '助教', '收入', 'finance', 'income'],
  ),
  PeerServiceSpec(
    id: 'finance_bank_ledger',
    title: '财务与奖助',
    category: ServiceCategory.administration,
    summary: '研究生补助、银行与基金会代发、学费住宿费与综合财务查询',
    icon: Icons.account_balance_wallet_outlined,
    keywords: [
      '财务',
      '奖助',
      '补助',
      '研究生补助',
      '奖学金',
      '助研',
      '助教',
      '银行',
      '基金会',
      '代发',
      '流水',
      '入账',
      '综合财务',
      '学费',
      '住宿费',
      '医保',
      'ledger',
      'income',
      'finance',
    ],
  ),
  PeerServiceSpec(
    id: 'finance_invoices',
    title: '电子发票',
    category: ServiceCategory.administration,
    summary: '查看并下载校园缴费电子票据',
    icon: Icons.receipt_long_outlined,
    keywords: ['财务', '发票', '电子票据', '报销', '收据', 'invoice', 'finance'],
  ),
  PeerServiceSpec(
    id: 'academic_program',
    title: '培养方案',
    category: ServiceCategory.academics,
    summary: '核对学分结构与专业修读进度',
    icon: Icons.account_tree_outlined,
    keywords: ['学业', '培养方案', '学分', '毕业要求', '修读', 'program', 'curriculum'],
  ),
  PeerServiceSpec(
    id: 'academic_physical_exam',
    title: '体测成绩',
    capabilityId: 'physical_exam_result',
    category: ServiceCategory.academics,
    summary: '查看历年体质健康测试记录',
    icon: Icons.directions_run_outlined,
    keywords: ['体测', '体育测试', '体质', '成绩', '长跑', 'physical', 'pe'],
  ),
  PeerServiceSpec(
    id: 'academic_assessment',
    title: '课程评教',
    category: ServiceCategory.academics,
    summary: '查看本学期教学评估与待评课程',
    icon: Icons.rate_review_outlined,
    keywords: ['评教', '教学评估', '课程评价', '问卷', 'assessment', 'evaluation'],
  ),
  PeerServiceSpec(
    id: 'academic_course_selection',
    title: '选课查询',
    category: ServiceCategory.academics,
    summary: '查看已选课程与检索全校开课目录',
    icon: Icons.fact_check_outlined,
    keywords: ['选课', '选课查询', '已选课程', '开课目录', '退课', '补退选', '教务', 'course', 'selection'],
    supportsDashboardPin: false,
  ),
  PeerServiceSpec(
    id: 'academic_yuketang',
    title: '荷塘雨课堂',
    category: ServiceCategory.academics,
    summary: '查看荷塘雨课堂课程、课堂活动、课件与回放',
    icon: Icons.cast_for_education_outlined,
    keywords: ['荷塘雨课堂', '雨课堂', 'yuketang', '课件', '回放', '签到'],
    supportsDashboardPin: false,
  ),
  PeerServiceSpec(
    id: 'campus_mail',
    title: '清华邮箱',
    category: ServiceCategory.campus,
    summary: '只读浏览清华学生邮箱收件箱与邮件正文',
    icon: Icons.mail_outline_rounded,
    keywords: ['邮箱', '邮件', '清华邮箱', '收件箱', '学生邮箱', 'mail', 'email', 'inbox'],
    supportsDashboardPin: false,
  ),
  PeerServiceSpec(
    id: 'campus_reserves',
    title: '教参检索',
    category: ServiceCategory.library,
    summary: '检索课程指定教材与电子教参',
    icon: Icons.menu_book_outlined,
    keywords: ['教参', '教材', '参考书', '馆藏', '图书馆', 'reserves', 'textbook'],
  ),
  PeerServiceSpec(
    id: 'campus_water',
    title: '宿舍订水',
    category: ServiceCategory.life,
    summary: '查看饮用水余量与宿舍送水订单',
    icon: Icons.water_drop_outlined,
    keywords: ['订水', '桶装水', '饮用水', '宿舍', '送水', '生活', 'water'],
  ),
  PeerServiceSpec(
    id: 'extra_library_traffic',
    title: '图书馆馆情',
    category: ServiceCategory.library,
    summary: '实时查看图书馆在馆人数与空余座位',
    icon: Icons.groups_outlined,
    keywords: ['图书馆', '馆情', '在馆人数', '座位', '流量', 'library', 'traffic'],
    supportsDashboardPin: false,
    supportsSwrGlance: true,
    glanceCapability: 'read_library_traffic',
    extraTabIndex: 0,
  ),
  PeerServiceSpec(
    id: 'extra_cloud',
    title: '清华云盘',
    category: ServiceCategory.campus,
    summary: '浏览清华云盘资料库与文件服务',
    icon: Icons.cloud_outlined,
    keywords: ['云盘', '网盘', '文件', '资料库', '云盘浏览', '清华云盘', 'cloud', 'drive', 'seafile'],
    supportsSwrGlance: true,
    glanceCapability: 'read_cloud_info',
    extraTabIndex: 5,
  ),
  PeerServiceSpec(
    id: 'extra_hall',
    title: '新清华学堂',
    category: ServiceCategory.campus,
    summary: '浏览近期演出、电影与校园活动',
    icon: Icons.theater_comedy_outlined,
    keywords: ['新清华学堂', '演出', '电影', '音乐会', '活动', '剧场', 'hall'],
    supportsSwrGlance: true,
    glanceCapability: 'read_hall_events',
    extraTabIndex: 1,
  ),
  PeerServiceSpec(
    id: 'extra_career',
    title: '就业宣讲与招聘',
    category: ServiceCategory.campus,
    summary: '查看校园宣讲会日程、分类招聘与最新岗位',
    icon: Icons.work_outline_rounded,
    keywords: ['宣讲会', '今日宣讲会', '就业', '招聘', '求职', 'career', 'job'],
    supportsSwrGlance: true,
    glanceCapability: 'read_career_talks',
    extraTabIndex: 2,
  ),
  PeerServiceSpec(
    id: 'extra_discover',
    title: '图书与电子资源',
    category: ServiceCategory.library,
    summary: '水木馆藏检索、个人借阅与 CARSI / WebVPN 校外电子资源指引',
    icon: Icons.manage_search_rounded,
    keywords: [
      '水木搜索',
      '图书与电子资源',
      '水木发现',
      '水木图书馆',
      '馆藏检索',
      '在借',
      '借阅',
      '续借',
      '预约书',
      '文献',
      '期刊',
      '论文',
      '图书馆',
      '校外',
      '电子资源',
      'CARSI',
      'WebVPN',
      'discover',
    ],
    extraTabIndex: 3,
  ),
  PeerServiceSpec(
    id: 'extra_discover_library_account',
    title: '水木图书馆',
    category: ServiceCategory.library,
    summary: '查看在借图书、借阅历史、预约书、欠费与馆藏检索',
    icon: Icons.local_library_outlined,
    keywords: [
      '水木图书馆',
      '馆藏检索',
      '借阅历史',
      '预约书',
      '图书馆欠费',
      '在借',
      '图书馆',
      'library',
      'discover',
    ],
    supportsDashboardPin: false,
  ),
  PeerServiceSpec(
    id: 'extra_bus',
    title: '校园班车',
    category: ServiceCategory.life,
    summary: '查看校内班车运行时间与线路信息',
    icon: Icons.directions_bus_outlined,
    keywords: ['班车', '校车', '巴士', '通勤', '交通', '时刻表', 'bus'],
    supportsSwrGlance: true,
    glanceCapability: 'read_campus_bus',
    extraTabIndex: 4,
  ),
];

/// Fast ID lookup for all peer services.
final Map<String, PeerServiceSpec> peerServiceById = Map.unmodifiable({
  for (final spec in allPeerServices) spec.id: spec,
});

/// Returns the optional student capability id for a peer service [id], if any.
String? peerServiceCapabilityId(String id) => peerServiceById[id]?.capabilityId;

/// All 29 dashboard-pinnable campus service options (9 core + 20 peer),
/// matching Rust's `ExperiencePreferencesDto::validate()` allowlist.
final List<DashboardServiceOption> allDashboardServiceOptions =
    List<DashboardServiceOption>.unmodifiable([
      ...coreDashboardServiceOptions,
      for (final spec in allPeerServices)
        if (spec.supportsDashboardPin &&
            !hiddenCatalogServiceIds.contains(spec.id))
          DashboardServiceOption(
            id: spec.id,
            title: spec.title,
            category: spec.category,
            summary: spec.summary,
            icon: spec.icon,
            keywords: spec.keywords,
            isPeer: true,
          ),
    ]);

/// Unified display-label lookup covering all 28 pinnable services (core + peer).
final Map<String, String> allDashboardServiceLabels = Map.unmodifiable({
  for (final option in allDashboardServiceOptions) option.id: option.title,
});

bool isPeerServiceId(String id) => peerServiceById.containsKey(id);

/// Concatenated lowercase search corpus for a [PeerServiceSpec].
String peerServiceSearchText(PeerServiceSpec spec) => [
  spec.title,
  spec.summary,
  spec.category.label,
  ...spec.keywords,
].join(' ').toLowerCase();

/// Builds equal peer [ServiceItem] cards for the Service Catalog and Overview.
List<ServiceItem> buildPeerServiceItems({
  bool includeLaundry = true,
  bool includeThos = true,
}) {
  return List<ServiceItem>.unmodifiable([
    for (final spec in allPeerServices)
      if ((includeLaundry || spec.id != 'laundry') &&
          (includeThos || spec.id != 'thos'))
        spec.toServiceItem(),
  ]);
}

/// Opens the destination page/tab for any registered peer service ID.
///
/// Returns `true` when [serviceId] is handled. Callers (e.g. `app.dart`) can
/// supply [onOpenLaundry], [onOpenThos], and [onOpenExtraCampus] to customize
/// routing (such as opening `ExtraCampusServicesPage(initialTabIndex: tab)`).
bool openPeerService(
  BuildContext context,
  String serviceId, {
  VoidCallback? onOpenLaundry,
  VoidCallback? onOpenThos,
  void Function(int tabIndex)? onOpenExtraCampus,
}) {
  if (serviceId == 'laundry') {
    if (onOpenLaundry != null) {
      onOpenLaundry();
      return true;
    }
    return false;
  }

  if (serviceId == 'thos') {
    if (onOpenThos != null) {
      onOpenThos();
      return true;
    }
    Navigator.of(context).push<void>(
      MaterialPageRoute<void>(builder: (_) => const ThosPendingPage()),
    );
    return true;
  }

  final spec = peerServiceById[serviceId];
  if (spec == null) {
    return openInfoPortalServiceById(context, serviceId);
  }

  if (serviceId == 'academic_course_selection') {
    unawaited(showCourseSelectionReadDialog(context));
    return true;
  }

  if (serviceId == 'campus_mail') {
    unawaited(showCampusMailReadDialog(context));
    return true;
  }

  if (serviceId == 'extra_discover_library_account') {
    unawaited(showDiscoverLibraryAccountDialog(context));
    return true;
  }

  if (serviceId.startsWith('extra_')) {
    final PublicCampusServiceKind? kind = switch (serviceId) {
      'extra_library_traffic' => PublicCampusServiceKind.libraryTraffic,
      'extra_cloud' => PublicCampusServiceKind.cloud,
      'extra_hall' => PublicCampusServiceKind.hall,
      'extra_career' => PublicCampusServiceKind.career,
      'extra_discover' => PublicCampusServiceKind.discover,
      'extra_bus' => PublicCampusServiceKind.bus,
      _ => null,
    };
    if (kind == null) return false;
    if (onOpenExtraCampus != null && spec.extraTabIndex != null) {
      onOpenExtraCampus(spec.extraTabIndex!);
      return true;
    }
    Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => PublicCampusServicePage(kind: kind),
      ),
    );
    return true;
  }

  final Widget? page = switch (serviceId) {
    'sports_availability' => const SportsPage(initialTabIndex: 0),
    'sports_my_records' => const SportsPage(initialTabIndex: 1),
    'finance_graduate_income' => const FinancePage(initialTabIndex: 0),
    'finance_bank_ledger' => const FinancePage(),
    'finance_invoices' => const InvoicesPage(),
    'academic_program' => const ProgramCompletionPage(),
    'academic_physical_exam' => const PhysicalExamPage(),
    'academic_assessment' => const AssessmentPage(),
    'academic_yuketang' => const YuketangReadPage(),
    'campus_reserves' => const ReservesPage(),
    'campus_library_rooms' => const LibraryRoomsPage(),
    'campus_water' => const DormWaterPage(),
    'seminar_room_booking' || 'campus_teaching_study_rooms' =>
      const TeachingStudyRoomPage(),
    _ => null,
  };
  if (page == null) {
    return false;
  }

  Navigator.of(context).push<void>(
    MaterialPageRoute<void>(builder: (_) => page),
  );
  return true;
}


/// Functional groups for high-frequency Tsinghua Info Portal SSO shortcuts.
enum InfoPortalGroup {
  academics,
  finance,
  campusLife,
  digitalAndResearch,
}

extension InfoPortalGroupPresentation on InfoPortalGroup {
  String get label => switch (this) {
    InfoPortalGroup.academics => '教务与培养',
    InfoPortalGroup.finance => '财务与资助',
    InfoPortalGroup.campusLife => '校园生活与访客',
    InfoPortalGroup.digitalAndResearch => '网信与科研工具',
  };

  IconData get icon => switch (this) {
    InfoPortalGroup.academics => Icons.school_outlined,
    InfoPortalGroup.finance => Icons.account_balance_wallet_outlined,
    InfoPortalGroup.campusLife => Icons.apartment_outlined,
    InfoPortalGroup.digitalAndResearch => Icons.hub_outlined,
  };

  ServiceCategory get accentCategory => switch (this) {
    InfoPortalGroup.academics => ServiceCategory.academics,
    InfoPortalGroup.finance => ServiceCategory.administration,
    InfoPortalGroup.campusLife => ServiceCategory.life,
    InfoPortalGroup.digitalAndResearch => ServiceCategory.connectivity,
  };
}

/// Verified Tsinghua Info Portal quick-launch shortcut descriptor backed by
/// [CampusWebViewRegistry].
@immutable
class InfoPortalServiceSpec {
  const InfoPortalServiceSpec({
    required this.destinationId,
    required this.title,
    required this.subtitle,
    required this.url,
    required this.group,
    required this.icon,
    this.yyfwid,
    this.keywords = const [],
    this.capabilityId,
  });

  final String destinationId;
  final String title;
  final String subtitle;
  final String url;
  final InfoPortalGroup group;
  final IconData icon;
  final String? yyfwid;
  final List<String> keywords;

  /// Optional student capability id (`featureAvailabilityProvider`) governing
  /// undergraduate/graduate visibility in the portal service directory.
  final String? capabilityId;

  bool get isSsoRoaming => yyfwid != null && yyfwid!.isNotEmpty;

  ServiceCategory get serviceCategory => switch (destinationId) {
    'chinese_transcript' ||
    'english_transcript' ||
    'print_transcript_request' ||
    'enrollment_certificate' ||
    'student_status' ||
    'exam_deferment' => ServiceCategory.administration,
    'campus_deepseek' ||
    'collaborative_latex' ||
    'lab_safety_management' ||
    'instrument_sharing' ||
    'paper_claim' => ServiceCategory.academics,
    'campus_webvpn' ||
    'account_password_change' ||
    'software_resources' ||
    'code_hosting' => ServiceCategory.connectivity,
    'visitor_registration' ||
    'temporary_visitor_registration' ||
    'no_id_visitor_booking' ||
    'campus_appeals' ||
    'university_leadership_mailbox' ||
    'collective_hukou_service' ||
    'history_museum_booking' ||
    'campus_lost_and_found' ||
    'phone_directory' ||
    'campus_events' ||
    'campus_card_access_auth' ||
    'career_graduation' ||
    'graduation_clearance' ||
    'campus_mailbox' ||
    'campus_cloud_drive' ||
    'campus_card_service' => ServiceCategory.campus,
    _ => group.accentCategory,
  };

  CampusWebViewDestination? get registryDestination =>
      CampusWebViewRegistry.findById(destinationId);

  bool matchesQuery(String normalizedQuery) {
    if (normalizedQuery.isEmpty) return true;
    if (title.toLowerCase().contains(normalizedQuery)) return true;
    if (subtitle.toLowerCase().contains(normalizedQuery)) return true;
    if (group.label.toLowerCase().contains(normalizedQuery)) return true;
    if (destinationId.toLowerCase().contains(normalizedQuery)) return true;
    return keywords.any(
      (keyword) => keyword.toLowerCase().contains(normalizedQuery),
    );
  }
}

/// Complete catalog of 56 high-frequency Tsinghua Info Portal shortcuts,
/// organized into 4 functional groups and backed by verified
/// [CampusWebViewRegistry] URLs.
const List<InfoPortalServiceSpec> allInfoPortalServices = [
  // ---------------------------------------------------------------------------
  // 教务与培养 (16)
  // ---------------------------------------------------------------------------
  InfoPortalServiceSpec(
    destinationId: 'grad_course_selection',
    capabilityId: 'graduate_course_selection',
    title: '研究生选课',
    subtitle: '研究生选课、退补选与志愿填报',
    url: CampusWebViewRegistry.gradCourseSelectionUrl,
    yyfwid: '1A31E069DEC5B045258D3C2C5F77606C',
    group: InfoPortalGroup.academics,
    icon: Icons.playlist_add_check_outlined,
    keywords: ['选课', '研究生', '退课', '补选', '课表', 'course', 'grad'],
  ),
  InfoPortalServiceSpec(
    destinationId: 'undergrad_course_selection',
    capabilityId: 'undergraduate_course_selection',
    title: '本科生选课',
    subtitle: '本科生选课系统直达入口',
    url: CampusWebViewRegistry.undergradCourseSelectionUrl,
    group: InfoPortalGroup.academics,
    icon: Icons.fact_check_outlined,
    keywords: ['选课', '本科生', 'zhjwxk', '退补选', 'course', 'undergrad'],
  ),
  InfoPortalServiceSpec(
    destinationId: 'chinese_transcript',
    title: '中文成绩单',
    subtitle: '查看并核对官方中文成绩单',
    url: CampusWebViewRegistry.chineseTranscriptUrl,
    yyfwid: 'E35232808C08C8C5F199F13BF6B7F5D0',
    group: InfoPortalGroup.academics,
    icon: Icons.description_outlined,
    keywords: ['成绩单', '中文', '成绩', '绩点', 'gpa', 'transcript'],
  ),
  InfoPortalServiceSpec(
    destinationId: 'english_transcript',
    title: '英文成绩单',
    subtitle: '查看并核对官方英文成绩单',
    url: CampusWebViewRegistry.englishTranscriptUrl,
    yyfwid: '597A332960976516F3BFCCABD225C745',
    group: InfoPortalGroup.academics,
    icon: Icons.translate_outlined,
    keywords: ['成绩单', '英文', '成绩', '申请', 'transcript', 'english'],
  ),
  InfoPortalServiceSpec(
    destinationId: 'print_transcript_request',
    title: '打印成绩单申请',
    subtitle: '在线提交中英文成绩单打印申请',
    url: CampusWebViewRegistry.printTranscriptRequestUrl,
    yyfwid: 'DA6CC288DA0DA2939ABB0ECB8498FC02',
    group: InfoPortalGroup.academics,
    icon: Icons.print_outlined,
    keywords: ['打印', '成绩单', '证明', '自助打印', 'transcript'],
  ),
  InfoPortalServiceSpec(
    destinationId: 'enrollment_certificate',
    title: '打印在读证明',
    subtitle: '在线申请中英文在读证明与学籍证明',
    url: CampusWebViewRegistry.enrollmentCertificateUrl,
    yyfwid: '614E30ABBA5842DB4A84F0A750CCB413',
    group: InfoPortalGroup.academics,
    icon: Icons.verified_outlined,
    keywords: ['在读证明', '学籍证明', '打印', '证明', 'certificate', 'enrollment'],
  ),
  InfoPortalServiceSpec(
    destinationId: 'student_status',
    title: '学籍信息',
    subtitle: '查看个人学籍卡片、导师与培养层次',
    url: CampusWebViewRegistry.studentStatusUrl,
    yyfwid: 'AD359089D10D1EE4CE8CDAAE7CDA6ABC',
    group: InfoPortalGroup.academics,
    icon: Icons.badge_outlined,
    keywords: ['学籍', '档案', '导师', '个人信息', 'status'],
  ),
  InfoPortalServiceSpec(
    destinationId: 'course_assessment',
    title: '学生课程学习反馈(评教)',
    subtitle: '填写学期教学评估与课程学习反馈',
    url: CampusWebViewRegistry.courseAssessmentUrl,
    yyfwid: '0D8B99BA23FD2BA22428D9C8AA0AB508',
    group: InfoPortalGroup.academics,
    icon: Icons.rate_review_outlined,
    keywords: ['评教', '课程反馈', '教学评估', '问卷', 'assessment', 'evaluation'],
  ),
  InfoPortalServiceSpec(
    destinationId: 'major_curriculum_plan',
    capabilityId: 'major_curriculum_plan',
    title: '本专业培养方案',
    subtitle: '查询专业课程设置与学分修读要求',
    url: CampusWebViewRegistry.majorCurriculumPlanUrl,
    yyfwid: '15471EC97AF02C78E99247DBF679D232',
    group: InfoPortalGroup.academics,
    icon: Icons.account_tree_outlined,
    keywords: ['培养方案', '专业', '学分', '课程设置', 'curriculum'],
  ),
  InfoPortalServiceSpec(
    destinationId: 'personal_study_plan',
    capabilityId: 'personal_study_plan',
    title: '制定个人培养计划',
    subtitle: '维护并提交研究生个人培养计划',
    url: CampusWebViewRegistry.personalStudyPlanUrl,
    yyfwid: '60F05F1E7517DF754BAD56B23F7049BF',
    group: InfoPortalGroup.academics,
    icon: Icons.edit_calendar_outlined,
    keywords: ['培养计划', '个人计划', '选课计划', 'study plan'],
  ),
  InfoPortalServiceSpec(
    destinationId: 'exam_deferment',
    title: '缓考申请',
    subtitle: '在线办理课程期末缓考审批申请',
    url: CampusWebViewRegistry.examDefermentUrl,
    yyfwid: 'CD72A35E8A424D819EB2EB62B638CF30',
    group: InfoPortalGroup.academics,
    icon: Icons.event_busy_outlined,
    keywords: ['缓考', '考试', '请假', 'exam', 'deferment'],
  ),
  InfoPortalServiceSpec(
    destinationId: 'cet_admission_ticket',
    capabilityId: 'info_cet_ticket_info_json',
    title: '四六级准考证',
    subtitle: '查询并打印全国大学英语四六级准考证',
    url: CampusWebViewRegistry.cetAdmissionTicketUrl,
    yyfwid: '86B7A38C3F3A1A86A1C9B393D7A3C3EE',
    group: InfoPortalGroup.academics,
    icon: Icons.confirmation_number_outlined,
    keywords: ['四六级', '准考证', '英语', 'cet', 'cet4', 'cet6'],
  ),
  InfoPortalServiceSpec(
    destinationId: 'grad_foreign_language_exemption',
    capabilityId: 'graduate_progress_overview',
    title: '外语免修申请',
    subtitle: '研究生学位要求外语课程免修申请',
    url: CampusWebViewRegistry.gradForeignLanguageExemptionUrl,
    yyfwid: '3BFFCBAA57846F62E2A2CA0082A1FA6A',
    group: InfoPortalGroup.academics,
    icon: Icons.language_outlined,
    keywords: ['外语', '免修', '英语免修', '研究生', 'exemption'],
  ),
  InfoPortalServiceSpec(
    destinationId: 'seminar_room_booking',
    title: '教学楼研讨间预约',
    subtitle: '预约六教、三教等教学楼讨论室',
    url: CampusWebViewRegistry.seminarRoomBookingUrl,
    yyfwid: '764E8808EA090B2727B8A9C9E374B469',
    group: InfoPortalGroup.academics,
    icon: Icons.meeting_room_outlined,
    keywords: ['研讨间', '教学楼', '讨论室', '预约', '自习', 'seminar'],
  ),
  InfoPortalServiceSpec(
    destinationId: 'grad_degree_application',
    capabilityId: 'degree_application',
    title: '研究生学位申请',
    subtitle: '论文送审、答辩与学位授予材料提交',
    url: CampusWebViewRegistry.gradDegreeApplicationUrl,
    yyfwid: '1470F1FCE74B3C17B52F9030FE206E0C',
    group: InfoPortalGroup.academics,
    icon: Icons.workspace_premium_outlined,
    keywords: ['学位', '答辩', '论文', '研究生', 'degree'],
  ),
  InfoPortalServiceSpec(
    destinationId: 'grad_pre_graduation',
    capabilityId: 'grad_pre_graduation',
    title: '毕业预申请',
    subtitle: '提交研究生毕业资格预审与毕业申请',
    url: CampusWebViewRegistry.gradPreGraduationUrl,
    yyfwid: 'BB8CDF7324F3904643A83434DCE8F18B',
    group: InfoPortalGroup.academics,
    icon: Icons.school_outlined,
    keywords: ['毕业', '预申请', '毕业审核', 'graduation'],
  ),

  // ---------------------------------------------------------------------------
  // 财务与资助 (10)
  // ---------------------------------------------------------------------------
  InfoPortalServiceSpec(
    destinationId: 'online_payment',
    title: '网上交费',
    subtitle: '学费、住宿费及各类校园费用在线缴纳',
    url: CampusWebViewRegistry.onlinePaymentUrl,
    yyfwid: 'FF64DE15F6E17E49236E60789BD789E2',
    group: InfoPortalGroup.finance,
    icon: Icons.payment_outlined,
    keywords: ['交费', '缴费', '学费', '支付', 'payment'],
  ),
  InfoPortalServiceSpec(
    destinationId: 'scholarship_application',
    title: '奖助学金申请',
    subtitle: '奖学金与助学金在线申报及进度查询',
    url: CampusWebViewRegistry.scholarshipApplicationUrl,
    group: InfoPortalGroup.finance,
    icon: Icons.emoji_events_outlined,
    keywords: ['奖学金', '助学金', '奖助', '申请', 'scholarship'],
  ),
  InfoPortalServiceSpec(
    destinationId: 'grad_funding_awards',
    capabilityId: 'graduate_income_result',
    title: '研究生资助奖励',
    subtitle: '研究生奖助体系、三助岗位与奖励评定',
    url: CampusWebViewRegistry.gradFundingAwardsUrl,
    yyfwid: '93B36360E7DC8BFEF943F824E4B11FC5',
    group: InfoPortalGroup.finance,
    icon: Icons.card_giftcard_outlined,
    keywords: ['资助', '奖励', '研究生', '助研', '助教', 'funding'],
  ),
  InfoPortalServiceSpec(
    destinationId: 'stipend_query',
    title: '奖助学金',
    subtitle: '奖学金与助学金申请及发放查询（网页版）',
    url: CampusWebViewRegistry.stipendQueryUrl,
    group: InfoPortalGroup.finance,
    icon: Icons.savings_outlined,
    keywords: ['奖助学金', '奖学金', '助学金', '补助', '发放', '查询', 'stipend'],
  ),
  InfoPortalServiceSpec(
    destinationId: 'finance_platform',
    title: '财务综合服务平台',
    subtitle: '经费查询、报销审批与财务综合办理',
    url: CampusWebViewRegistry.financePlatformUrl,
    yyfwid: '4E316FC5EDBC7161F39108B20D98588D',
    group: InfoPortalGroup.finance,
    icon: Icons.account_balance_outlined,
    keywords: ['财务', '综合服务', '经费', '报销', 'finance'],
  ),
  InfoPortalServiceSpec(
    destinationId: 'self_service_reimbursement',
    title: '自助报账',
    subtitle: '科研经费与日常费用在线填单报销',
    url: CampusWebViewRegistry.selfServiceReimbursementUrl,
    yyfwid: '95E04FA9C49C5555E6ED1A642A043B9B',
    group: InfoPortalGroup.finance,
    icon: Icons.receipt_long_outlined,
    keywords: ['报账', '报销', '发票', '财务', 'reimbursement'],
  ),
  InfoPortalServiceSpec(
    destinationId: 'travel_platform',
    title: '差旅服务平台',
    subtitle: '因公出差机票、火车票与酒店预订',
    url: CampusWebViewRegistry.travelPlatformUrl,
    yyfwid: 'CD05729FB854ED49C7375EA27ECE7225',
    group: InfoPortalGroup.finance,
    icon: Icons.flight_takeoff_outlined,
    keywords: ['差旅', '出差', '机票', '酒店', '报销', 'travel'],
  ),
  InfoPortalServiceSpec(
    destinationId: 'dorm_fee',
    title: '住宿费',
    subtitle: '查询各学年宿舍住宿费标准与缴费状态',
    url: CampusWebViewRegistry.dormFeeUrl,
    yyfwid: 'CC2AD3456D7662CC2979720DDEEF8FDE',
    group: InfoPortalGroup.finance,
    icon: Icons.home_work_outlined,
    keywords: ['住宿费', '宿舍费', '缴费', 'dorm', 'fee'],
  ),
  InfoPortalServiceSpec(
    destinationId: 'bank_account',
    title: '银行账号',
    subtitle: '维护奖助发放与缴费扣款绑定银行卡',
    url: CampusWebViewRegistry.bankAccountUrl,
    yyfwid: '0E38950DDF6EB68B526369E7C81E672C',
    group: InfoPortalGroup.finance,
    icon: Icons.credit_card_outlined,
    keywords: ['银行卡', '银行账号', '绑定', '卡号', 'bank'],
  ),

  // ---------------------------------------------------------------------------
  // 校园生活与访客 (15)
  // ---------------------------------------------------------------------------
  InfoPortalServiceSpec(
    destinationId: 'visitor_registration',
    title: '亲友来访报备',
    subtitle: '在校师生邀请亲友入校预约与报备',
    url: CampusWebViewRegistry.visitorRegistrationUrl,
    yyfwid: '29D037F2FD63BA8209FA410A8FBDD799',
    group: InfoPortalGroup.campusLife,
    icon: Icons.group_add_outlined,
    keywords: ['亲友', '来访', '报备', '访客', '入校', 'visitor'],
  ),
  InfoPortalServiceSpec(
    destinationId: 'temporary_visitor_registration',
    title: '临时来访报备',
    subtitle: '公务或临时校外人员入校报备审批',
    url: CampusWebViewRegistry.temporaryVisitorRegistrationUrl,
    yyfwid: 'C52889552AA7F89258B3A38DF9DBAF27',
    group: InfoPortalGroup.campusLife,
    icon: Icons.person_add_alt_1_outlined,
    keywords: ['临时来访', '来访', '报备', '入校', '访客', 'visitor'],
  ),
  InfoPortalServiceSpec(
    destinationId: 'no_id_visitor_booking',
    title: '无身份证访客预约',
    subtitle: '港澳台、外籍或无二代身份证访客预约',
    url: CampusWebViewRegistry.noIdVisitorBookingUrl,
    yyfwid: '3E5289463C389D0101E9BE262CDA49DD',
    group: InfoPortalGroup.campusLife,
    icon: Icons.badge_outlined,
    keywords: ['无身份证', '访客', '预约', '护照', '入校', 'visitor'],
  ),
  InfoPortalServiceSpec(
    destinationId: 'hospital_registration',
    title: '校医院网上挂号',
    subtitle: '清华大学校医院门诊预约挂号与排班',
    url: CampusWebViewRegistry.hospitalRegistrationUrl,
    yyfwid: '7BEE09CDD1249B1AB3E2CF2E598C0B0B',
    group: InfoPortalGroup.campusLife,
    icon: Icons.local_hospital_outlined,
    keywords: ['校医院', '挂号', '门诊', '看病', '医疗', 'hospital'],
  ),
  InfoPortalServiceSpec(
    destinationId: 'health_checkup_query',
    title: '健康体检查询',
    subtitle: '查询入学及年度校医院健康体检报告',
    url: CampusWebViewRegistry.healthCheckupQueryUrl,
    yyfwid: '805533365A32CFB9FE596D36CC35271B',
    group: InfoPortalGroup.campusLife,
    icon: Icons.monitor_heart_outlined,
    keywords: ['体检', '健康', '报告', '校医院', 'checkup', 'health'],
  ),
  InfoPortalServiceSpec(
    destinationId: 'dorm_repair',
    title: '网上报修',
    subtitle: '学生公寓与教学楼水电设施在线报修',
    url: CampusWebViewRegistry.dormRepairUrl,
    yyfwid: '4AC7B911EE3330B25E87E355A83F3EAD',
    group: InfoPortalGroup.campusLife,
    icon: Icons.build_outlined,
    keywords: ['报修', '维修', '宿舍', '水电', '物业', 'repair'],
  ),
  InfoPortalServiceSpec(
    destinationId: 'domestic_dorm_application',
    title: '住宿申请及调整',
    subtitle: '国内学生宿舍申请、调宿与退宿办理',
    url: CampusWebViewRegistry.domesticDormApplicationUrl,
    yyfwid: '99EE3B4CD5592FBE4FEFE33B196E8AE0',
    group: InfoPortalGroup.campusLife,
    icon: Icons.bed_outlined,
    keywords: ['住宿', '宿舍', '调宿', '退宿', '申请', 'dorm', 'housing'],
  ),
  InfoPortalServiceSpec(
    destinationId: 'grad_off_campus_subsidy',
    capabilityId: 'graduate_off_campus_subsidy',
    title: '不住宿专项补助',
    subtitle: '研究生校外居住专项补助在线申报',
    url: CampusWebViewRegistry.gradOffCampusSubsidyUrl,
    yyfwid: '182A13588B985642E8D5E567CAF05E5E',
    group: InfoPortalGroup.campusLife,
    icon: Icons.volunteer_activism_outlined,
    keywords: ['不住宿', '补助', '校外', '住宿补贴', 'subsidy'],
  ),
  InfoPortalServiceSpec(
    destinationId: 'dining_services',
    title: '餐饮服务',
    subtitle: '食堂供餐信息、餐饮服务与反馈入口',
    url: CampusWebViewRegistry.diningServicesUrl,
    yyfwid: 'DCD747B37D4A0D9A077278E9AB98EC56',
    group: InfoPortalGroup.campusLife,
    icon: Icons.restaurant_outlined,
    keywords: ['餐饮', '食堂', '吃饭', '饮食', 'dining'],
  ),
  InfoPortalServiceSpec(
    destinationId: 'phone_directory',
    title: '电话查询',
    subtitle: '校内院系、部处与值班办公电话查询',
    url: CampusWebViewRegistry.phoneDirectoryUrl,
    yyfwid: '1840BBF188342360C6D9D4494118B66E',
    group: InfoPortalGroup.campusLife,
    icon: Icons.contact_phone_outlined,
    keywords: ['电话', '黄页', '联系方式', '办公电话', 'phone'],
  ),
  InfoPortalServiceSpec(
    destinationId: 'campus_appeals',
    title: '校园接诉即办',
    subtitle: '校园问题反馈、投诉建议与办理进度',
    url: CampusWebViewRegistry.campusAppealsUrl,
    yyfwid: '2C12D1DA93D576295AF6FE321F2C42DD',
    group: InfoPortalGroup.campusLife,
    icon: Icons.support_agent_outlined,
    keywords: ['接诉即办', '反馈', '投诉', '建议', '热线', 'appeals'],
  ),
  InfoPortalServiceSpec(
    destinationId: 'university_leadership_mailbox',
    title: '校领导信箱',
    subtitle: '向学校领导提交意见建议与工作咨询',
    url: CampusWebViewRegistry.universityLeadershipMailboxUrl,
    group: InfoPortalGroup.campusLife,
    icon: Icons.mark_email_unread_outlined,
    keywords: ['校领导', '信箱', '校长信箱', '建议', 'mailbox'],
  ),
  InfoPortalServiceSpec(
    destinationId: 'collective_hukou_service',
    title: '集体户口服务',
    subtitle: '学生集体户口卡借用、迁入与迁出办理',
    url: CampusWebViewRegistry.collectiveHukouServiceUrl,
    yyfwid: 'B91DE4BB14A920179EBF6E4784F63298',
    group: InfoPortalGroup.campusLife,
    icon: Icons.assignment_ind_outlined,
    keywords: ['户口', '集体户口', '户籍', '保卫处', 'hukou'],
  ),
  InfoPortalServiceSpec(
    destinationId: 'campus_events',
    title: '活动日程',
    subtitle: '全校讲座、演出、展览与校园活动日历',
    url: CampusWebViewRegistry.campusEventsUrl,
    group: InfoPortalGroup.campusLife,
    icon: Icons.event_note_outlined,
    keywords: ['活动', '日程', '讲座', '日历', '演出', 'events'],
  ),
  InfoPortalServiceSpec(
    destinationId: 'history_museum_booking',
    title: '校史馆预约',
    subtitle: '清华大学校史馆个人与团体参观预约',
    url: CampusWebViewRegistry.historyMuseumBookingUrl,
    yyfwid: '1B4071DFDFC3E5BB2E4078096EE65A1A',
    group: InfoPortalGroup.campusLife,
    icon: Icons.museum_outlined,
    keywords: ['校史馆', '预约', '参观', '博物馆', 'museum'],
  ),

  // ---------------------------------------------------------------------------
  // 网信与科研工具 (15)
  // ---------------------------------------------------------------------------
  InfoPortalServiceSpec(
    destinationId: 'campus_mailbox',
    title: '清华邮箱',
    subtitle: '访问清华大学师生官方电子邮箱',
    url: CampusWebViewRegistry.campusMailboxUrl,
    yyfwid: 'F315577F5BF20E1B1668EDD594B2C04F',
    group: InfoPortalGroup.digitalAndResearch,
    icon: Icons.mail_outline_rounded,
    keywords: ['邮箱', '邮件', 'mails', 'tsinghua', 'email', 'mail'],
  ),
  InfoPortalServiceSpec(
    destinationId: 'campus_cloud_drive',
    title: '清华云盘',
    subtitle: '校内云存储、团队共享与文件同步',
    url: CampusWebViewRegistry.campusCloudDriveUrl,
    yyfwid: 'A3F93CECF784DC16DC009C166AC6299C',
    group: InfoPortalGroup.digitalAndResearch,
    icon: Icons.cloud_outlined,
    keywords: ['云盘', '网盘', 'seafile', 'cloud', 'drive'],
  ),
  InfoPortalServiceSpec(
    destinationId: 'campus_deepseek',
    title: 'DeepSeek服务',
    subtitle: '校内满血版 DeepSeek 大模型科研助手',
    url: CampusWebViewRegistry.campusDeepSeekUrl,
    yyfwid: '19D04E39D96B36C494F2E48A1A4741FD',
    group: InfoPortalGroup.digitalAndResearch,
    icon: Icons.auto_awesome_outlined,
    keywords: ['deepseek', 'ai', '大模型', '智能助手', '问答', 'llm'],
  ),
  InfoPortalServiceSpec(
    destinationId: 'campus_card_service',
    title: '校园卡综合服务',
    subtitle: '校园卡挂失、解挂、消费流水与自助业务',
    url: CampusWebViewRegistry.campusCardServiceUrl,
    yyfwid: '2815F1713C4E71AADC36A84055CE273D',
    group: InfoPortalGroup.digitalAndResearch,
    icon: Icons.credit_score_outlined,
    keywords: ['校园卡', '一卡通', '挂失', '充值', '流水', 'card'],
  ),
  InfoPortalServiceSpec(
    destinationId: 'campus_card_access_auth',
    title: '校园卡门禁授权',
    subtitle: '楼宇实验室校园卡门禁数据授权申请',
    url: CampusWebViewRegistry.campusCardAccessAuthUrl,
    yyfwid: '1282AA8C302795B03F2300DBAE6A9195',
    group: InfoPortalGroup.digitalAndResearch,
    icon: Icons.vpn_key_outlined,
    keywords: ['门禁', '校园卡', '授权', '刷卡', 'access'],
  ),
  InfoPortalServiceSpec(
    destinationId: 'software_resources',
    title: '软件资源',
    subtitle: '正版 MATLAB、Office、Windows 等校内软件',
    url: CampusWebViewRegistry.softwareResourcesUrl,
    yyfwid: '9AE1CAA493EDCAE0E937837696350BB6',
    group: InfoPortalGroup.digitalAndResearch,
    icon: Icons.apps_outlined,
    keywords: ['软件', '正版软件', 'matlab', 'office', 'windows', 'software'],
  ),
  InfoPortalServiceSpec(
    destinationId: 'collaborative_latex',
    title: '在线协作LaTeX',
    subtitle: '校内 Overleaf 在线协作论文排版平台',
    url: CampusWebViewRegistry.collaborativeLatexUrl,
    yyfwid: 'DF6AFB0519D0E8F7954BF5B588B64F6C',
    group: InfoPortalGroup.digitalAndResearch,
    icon: Icons.functions_outlined,
    keywords: ['latex', 'overleaf', '论文', '排版', '协作'],
  ),
  InfoPortalServiceSpec(
    destinationId: 'code_hosting',
    title: '代码托管服务',
    subtitle: '校内 GitLab 代码仓库与协作开发平台',
    url: CampusWebViewRegistry.codeHostingUrl,
    yyfwid: '8D679B2A230EEBCE6B24D6B0BAE6ECA5',
    group: InfoPortalGroup.digitalAndResearch,
    icon: Icons.code_rounded,
    keywords: ['代码', 'git', 'gitlab', '仓库', 'code'],
  ),
  InfoPortalServiceSpec(
    destinationId: 'lab_safety_management',
    title: '实验室安全管理',
    subtitle: '实验室安全准入考试、隐患排查与登记',
    url: CampusWebViewRegistry.labSafetyManagementUrl,
    yyfwid: '7523FAA09A554A9BA95EFED1674BCD4B',
    group: InfoPortalGroup.digitalAndResearch,
    icon: Icons.science_outlined,
    keywords: ['实验室', '安全', '准入', '考试', 'lab', 'safety'],
  ),
  InfoPortalServiceSpec(
    destinationId: 'instrument_sharing',
    title: '仪器共享平台',
    subtitle: '大型科研仪器设备检索、预约与测试',
    url: CampusWebViewRegistry.instrumentSharingUrl,
    yyfwid: '7046B512438406452AF0E67DF66EB0BC',
    group: InfoPortalGroup.digitalAndResearch,
    icon: Icons.biotech_outlined,
    keywords: ['仪器', '设备', '共享', '科研', '预约', 'instrument'],
  ),
  InfoPortalServiceSpec(
    destinationId: 'paper_claim',
    title: '论文认领',
    subtitle: '学术论文成果检索、认领与归档维护',
    url: CampusWebViewRegistry.paperClaimUrl,
    yyfwid: '5DE9624C25DEFE7D4E155067B8ADBA71',
    group: InfoPortalGroup.digitalAndResearch,
    icon: Icons.article_outlined,
    keywords: ['论文', '认领', '学术', '成果', 'paper'],
  ),
  InfoPortalServiceSpec(
    destinationId: 'career_graduation',
    title: '就业手续办理',
    subtitle: '毕业生三方协议、就业推荐表与派遣手续',
    url: CampusWebViewRegistry.careerGraduationUrl,
    yyfwid: 'C8327B5B856A776D11F3CD0414045143',
    group: InfoPortalGroup.digitalAndResearch,
    icon: Icons.work_outline_rounded,
    keywords: ['就业', '三方', '毕业', '招聘', 'career'],
  ),
  InfoPortalServiceSpec(
    destinationId: 'graduation_clearance',
    title: '离校办理',
    subtitle: '毕业生离校各部门手续一站式核验',
    url: CampusWebViewRegistry.graduationClearanceUrl,
    yyfwid: '3208B28882E8FF5E101D936F5EA4DD0B',
    group: InfoPortalGroup.digitalAndResearch,
    icon: Icons.fact_check_outlined,
    keywords: ['离校', '毕业', '手续', '退宿', 'clearance'],
  ),
  InfoPortalServiceSpec(
    destinationId: 'account_password_change',
    title: '统一身份修改密码',
    subtitle: '修改 Tsinghua ID 统一身份认证账号密码',
    url: CampusWebViewRegistry.accountPasswordChangeUrl,
    group: InfoPortalGroup.digitalAndResearch,
    icon: Icons.password_outlined,
    keywords: ['密码', '修改密码', '统一身份', '账号安全', 'password'],
  ),
  InfoPortalServiceSpec(
    destinationId: 'rain_classroom',
    title: '荷塘雨课堂',
    subtitle: '清华大学荷塘雨课堂在线教学与课件互动平台',
    url: CampusWebViewRegistry.rainClassroomUrl,
    group: InfoPortalGroup.academics,
    icon: Icons.cast_for_education_outlined,
    keywords: ['荷塘雨课堂', '雨课堂', '课件', '签到', 'yuketang'],
  ),
  InfoPortalServiceSpec(
    destinationId: 'international_exchange',
    title: '国际交流与出国境审批',
    subtitle: '因公/学生出国境交流、联培与派出审批办理',
    url: CampusWebViewRegistry.internationalExchangeUrl,
    yyfwid: 'E40FEBE22D5EA347AB39DCE1F64F8B21',
    group: InfoPortalGroup.academics,
    icon: Icons.flight_takeoff_outlined,
    keywords: ['国际交流', '出国', '出境', '审批', 'exchange'],
  ),
  InfoPortalServiceSpec(
    destinationId: 'work_study',
    title: '勤工助学与三助岗位',
    subtitle: '助研、助教、助管三助及勤工助学岗位申报',
    url: CampusWebViewRegistry.workStudyUrl,
    yyfwid: 'C40FD86CD80E21F3C7651DFF4B05CB3D',
    group: InfoPortalGroup.finance,
    icon: Icons.volunteer_activism_outlined,
    keywords: ['勤工助学', '三助', '助教', '助研', '助管', '岗位'],
  ),
  InfoPortalServiceSpec(
    destinationId: 'counseling_center',
    title: '心理发展指导中心',
    subtitle: '学生心理咨询预约、心理测评与健康指导服务',
    url: CampusWebViewRegistry.counselingCenterUrl,
    group: InfoPortalGroup.campusLife,
    icon: Icons.psychology_outlined,
    keywords: ['心理', '咨询', '心理发展', '心理中心', 'counseling'],
  ),
  InfoPortalServiceSpec(
    destinationId: 'campus_lost_and_found',
    title: '校园失物招领',
    subtitle: '校内遗失物品登记、查询与招领信息发布',
    url: CampusWebViewRegistry.campusLostAndFoundUrl,
    group: InfoPortalGroup.campusLife,
    icon: Icons.find_in_page_outlined,
    keywords: ['失物招领', '失物', '寻物', '丢失', 'lost'],
  ),
  InfoPortalServiceSpec(
    destinationId: 'campus_webvpn',
    title: '校外 WebVPN',
    subtitle: '校外安全访问校内教务、图书馆与科研资源入口',
    url: CampusWebViewRegistry.campusWebVpnUrl,
    group: InfoPortalGroup.digitalAndResearch,
    icon: Icons.vpn_lock_outlined,
    keywords: ['webvpn', 'vpn', '校外', '远程访问', '内网'],
  ),
  InfoPortalServiceSpec(
    destinationId: 'personal_info_maintenance',
    title: '个人信息维护',
    subtitle: '更新学籍联系方式、银行卡与基础档案信息',
    url: CampusWebViewRegistry.personalInfoMaintenanceUrl,
    yyfwid: '96949577F3AA95150F9FA86B817291F5',
    group: InfoPortalGroup.academics,
    icon: Icons.manage_accounts_outlined,
    keywords: ['个人信息', '维护', '档案', '联系方式', '学籍'],
  ),
  InfoPortalServiceSpec(
    destinationId: 'grad_registration_form',
    capabilityId: 'graduate_course_selection',
    title: '研究生登记表',
    subtitle: '填写与导出研究生学籍登记表',
    url: CampusWebViewRegistry.gradRegistrationFormUrl,
    yyfwid: '702895F7A81C2188ABDD3CB5C57B3DB7',
    group: InfoPortalGroup.academics,
    icon: Icons.assignment_ind_outlined,
    keywords: ['研究生', '登记表', '学籍', '档案'],
  ),
  InfoPortalServiceSpec(
    destinationId: 'grad_electronic_transcript',
    capabilityId: 'graduate_course_selection',
    title: '研究生电子成绩单下载',
    subtitle: '毕业生官方中英文电子成绩单下载入口',
    url: CampusWebViewRegistry.gradElectronicTranscriptUrl,
    yyfwid: 'BB52F3912639721172593296761D8961',
    group: InfoPortalGroup.academics,
    icon: Icons.file_download_outlined,
    keywords: ['研究生', '电子成绩单', '成绩单', '毕业生', '下载'],
  ),
  InfoPortalServiceSpec(
    destinationId: 'grad_key_status_update',
    capabilityId: 'graduate_course_selection',
    title: '研究生学籍关键信息更新',
    subtitle: '变更研究生学籍关键字段与培养信息',
    url: CampusWebViewRegistry.gradKeyStatusUpdateUrl,
    yyfwid: '566BDBBEAD92A218574910E54299A86D',
    group: InfoPortalGroup.academics,
    icon: Icons.edit_note_outlined,
    keywords: ['研究生', '学籍', '关键信息', '更新'],
  ),
  InfoPortalServiceSpec(
    destinationId: 'grad_status_change',
    capabilityId: 'graduate_course_selection',
    title: '研究生学籍异动申请',
    subtitle: '休学、复学、延期等研究生学籍异动办理',
    url: CampusWebViewRegistry.gradStatusChangeUrl,
    yyfwid: 'E341FA19EFFC25FAA77C0534F3A6CE2C',
    group: InfoPortalGroup.academics,
    icon: Icons.swap_horiz_outlined,
    keywords: ['研究生', '学籍异动', '休学', '复学', '延期'],
  ),
  InfoPortalServiceSpec(
    destinationId: 'grad_deferred_registration',
    capabilityId: 'graduate_course_selection',
    title: '研究生暂缓注册申请',
    subtitle: '在线提交学期暂缓报到与注册申请',
    url: CampusWebViewRegistry.gradDeferredRegistrationUrl,
    yyfwid: 'EE0A498108F887D7B236F7A3BF66F581',
    group: InfoPortalGroup.academics,
    icon: Icons.pending_actions_outlined,
    keywords: ['研究生', '暂缓注册', '注册', '报到'],
  ),
  InfoPortalServiceSpec(
    destinationId: 'payment_info',
    title: '交费信息',
    subtitle: '查询学费、住宿费应缴明细与历史缴费记录',
    url: CampusWebViewRegistry.paymentInfoUrl,
    yyfwid: 'FEB9E1CD3E0E364BC1566E6E179F5748',
    group: InfoPortalGroup.finance,
    icon: Icons.receipt_outlined,
    keywords: ['交费', '缴费', '学费', '住宿费', '财务'],
  ),
  InfoPortalServiceSpec(
    destinationId: 'housing_services',
    title: '住宿服务',
    subtitle: '学生公寓调宿、退宿与住宿信息办理',
    url: CampusWebViewRegistry.housingServicesUrl,
    yyfwid: 'A66975F9F5122E0CCF6AB3BFDA473986',
    group: InfoPortalGroup.campusLife,
    icon: Icons.bedroom_child_outlined,
    keywords: ['住宿', '宿舍', '公寓', '调宿', '退宿'],
  ),
  InfoPortalServiceSpec(
    destinationId: 'dorm_electricity_purchase',
    title: '宿舍电费购电',
    subtitle: '官方宿舍电费在线购电直达入口',
    url: CampusWebViewRegistry.dormElectricityPurchaseUrl,
    group: InfoPortalGroup.campusLife,
    icon: Icons.electric_bolt_outlined,
    keywords: ['电费', '购电', '充值', '宿舍电费', '电量'],
  ),
];

/// Fast lookup map from verified [CampusWebViewDestination.id] to
/// [InfoPortalServiceSpec].
final Map<String, InfoPortalServiceSpec> infoPortalServiceById = {
  for (final spec in allInfoPortalServices) spec.destinationId: spec,
};

/// Returns all portal shortcuts matching [group] (or all 56 when `null`).
List<InfoPortalServiceSpec> infoPortalServicesForGroup(
  InfoPortalGroup? group,
) {
  if (group == null) return allInfoPortalServices;
  return allInfoPortalServices
      .where((spec) => spec.group == group)
      .toList(growable: false);
}

/// Opens a verified Info Portal shortcut in the full-page authenticated WebView.
Future<void> openInfoPortalService(
  BuildContext context,
  InfoPortalServiceSpec spec,
) {
  if (spec.destinationId == 'seminar_room_booking') {
    return Navigator.of(context).push<void>(
      MaterialPageRoute<void>(builder: (_) => const TeachingStudyRoomPage()),
    );
  }
  return openAuthenticatedWebView(
    context,
    title: spec.title,
    url: spec.url,
    subtitle: spec.subtitle,
  );
}

/// Opens a registered Info Portal shortcut by destination ID (with or without
/// a `portal_` prefix). Returns `true` when matched and launched.
bool openInfoPortalServiceById(BuildContext context, String serviceId) {
  final normalizedId = serviceId.startsWith('portal_')
      ? serviceId.substring('portal_'.length)
      : serviceId;
  final spec = infoPortalServiceById[normalizedId];
  if (spec == null) {
    return false;
  }
  openInfoPortalService(context, spec);
  return true;
}
