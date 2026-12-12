import 'package:flutter/material.dart';

import 'package:thudo/features/academic_extra/academic_extra_page.dart';
import 'package:thudo/features/campus_life_extra/campus_life_extra_page.dart';
import 'package:thudo/features/finance/finance_page.dart';
import 'package:thudo/features/sports/sports_page.dart';
import 'package:thudo/features/thos/thos_pending.dart';

import 'extra_campus_services_page.dart';
import 'service_models.dart';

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
    this.glanceCapability,
    this.extraTabIndex,
  });

  final String id;
  final String title;
  final ServiceCategory category;
  final String summary;
  final IconData icon;
  final ServiceIcon serviceIcon;
  final List<String> keywords;
  final bool supportsSwrGlance;
  final String? glanceCapability;

  /// Target tab index inside [ExtraCampusServicesPage] for `extra_*` services.
  final int? extraTabIndex;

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
    id: 'registrar',
    title: '教务',
    category: ServiceCategory.administration,
    summary: '查询课程成绩、绩点与考试安排',
    icon: Icons.assignment_outlined,
    keywords: ['教务', '成绩', '绩点', '考试', 'registrar'],
  ),
  DashboardServiceOption(
    id: 'info',
    title: '校园资讯',
    category: ServiceCategory.campus,
    summary: '浏览清华信息门户公告与校内资讯',
    icon: Icons.newspaper_outlined,
    keywords: ['信息门户', '资讯', '公告', '新闻', 'info'],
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
    summary: '按教学楼查询当前空闲自习教室',
    icon: Icons.meeting_room_outlined,
    keywords: ['教室', '空闲教室', '自习', '教学楼', 'classroom'],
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
    id: 'usereg',
    title: '网络自助',
    category: ServiceCategory.connectivity,
    summary: '查看校园网账户余额与在线终端',
    icon: Icons.router_outlined,
    keywords: ['网络自助', '流量', '在线设备', '计费', 'usereg'],
  ),
  DashboardServiceOption(
    id: 'tunet',
    title: '校园网',
    category: ServiceCategory.connectivity,
    summary: '查看当前校园网认证连接状态',
    icon: Icons.wifi_outlined,
    keywords: ['校园网', '上网', '认证', 'wifi', 'tunet'],
  ),
];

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
  ),
  PeerServiceSpec(
    id: 'finance_graduate_income',
    title: '研究生补助',
    category: ServiceCategory.administration,
    summary: '查询助研助教与奖助发放明细',
    icon: Icons.payments_outlined,
    keywords: ['财务', '补助', '奖学金', '助研', '助教', '收入', 'finance', 'income'],
  ),
  PeerServiceSpec(
    id: 'finance_bank_ledger',
    title: '银行缴费流水',
    category: ServiceCategory.administration,
    summary: '核对学费、住宿费与银行入账记录',
    icon: Icons.account_balance_wallet_outlined,
    keywords: ['财务', '银行', '流水', '缴费', '学费', '住宿费', 'ledger', 'finance'],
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
    id: 'academic_course_score',
    title: '单科成绩速查',
    category: ServiceCategory.academics,
    summary: '按课程编号快速查询单科成绩',
    icon: Icons.school_outlined,
    keywords: ['成绩', '单科成绩', '绩点', 'gpa', '课程', '学分绩', 'score', 'grade'],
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
    id: 'campus_library_rooms',
    title: '图书馆研讨间',
    category: ServiceCategory.library,
    summary: '查询并预约小组研讨间与讨论室',
    icon: Icons.meeting_room_outlined,
    keywords: ['图书馆', '研讨间', '讨论室', '预约', '自习', 'library', 'room'],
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
    supportsSwrGlance: true,
    glanceCapability: 'read_library_traffic',
    extraTabIndex: 0,
  ),
  PeerServiceSpec(
    id: 'extra_cloud',
    title: '清华云盘',
    category: ServiceCategory.campus,
    summary: '查看清华云盘服务状态与特性',
    icon: Icons.cloud_outlined,
    keywords: ['云盘', '网盘', '文件', '清华云盘', 'cloud', 'seafile'],
    supportsSwrGlance: true,
    glanceCapability: 'read_cloud_info',
    extraTabIndex: 0,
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
    title: '今日宣讲会',
    category: ServiceCategory.campus,
    summary: '查看今日校园招聘宣讲会安排',
    icon: Icons.work_outline_rounded,
    keywords: ['宣讲会', '就业', '招聘', '求职', 'career', 'job'],
    supportsSwrGlance: true,
    glanceCapability: 'read_career_talks',
    extraTabIndex: 2,
  ),
  PeerServiceSpec(
    id: 'extra_discover',
    title: '水木搜索',
    category: ServiceCategory.library,
    summary: '检索清华大学图书馆水木发现资源',
    icon: Icons.manage_search_rounded,
    keywords: ['水木搜索', '水木发现', '文献', '期刊', '论文', '图书馆', 'discover'],
    extraTabIndex: 3,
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

/// All 29 dashboard-pinnable campus service options (9 core + 20 peer).
final List<DashboardServiceOption> allDashboardServiceOptions =
    List<DashboardServiceOption>.unmodifiable([
      ...coreDashboardServiceOptions,
      for (final spec in allPeerServices)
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

/// Unified display-label lookup covering all 29 pinnable services (core + peer).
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
    return false;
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
    'finance_graduate_income' => const GraduateIncomePage(),
    'finance_bank_ledger' => const BankLedgerPage(),
    'finance_invoices' => const InvoicesPage(),
    'academic_program' => const ProgramCompletionPage(),
    'academic_physical_exam' => const PhysicalExamPage(),
    'academic_assessment' => const AssessmentPage(),
    'academic_course_score' => const CourseScoreLookupPage(),
    'campus_reserves' => const ReservesPage(),
    'campus_library_rooms' => const LibraryRoomsPage(),
    'campus_water' => const DormWaterPage(),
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
