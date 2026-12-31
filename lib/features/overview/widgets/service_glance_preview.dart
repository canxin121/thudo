import 'dart:async';
import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show ProviderBase;
import 'package:material_ui/material_ui.dart';

import '../../../core/core.dart'
    show
        ThudoAnimatedSwitcher,
        ThudoArcGauge,
        ThudoCardHeaderStatusPill,
        ThudoCardHeaderTools,
        ThudoDotMatrix,
        ThudoGlanceCardSkeleton,
        ThudoMiniSparkline,
        ThudoMotion,
        ThudoProgressRing,
        ThudoPulseDot,
        ThudoStatusPill,
        ThudoStatusTone,
        ThudoTearOffDateBadge,
        ThudoThemeExtension,
        courseAccentColor;
import 'package:thudo/core/refresh_policy.dart';
import 'package:thudo/core/service_data_sync.dart';
import 'package:thudo/core/utils/relative_time.dart';
import 'package:thukit/assessment.dart' show AssessmentList;
import 'package:thukit/bank.dart' as bank_sdk;
import 'package:thukit/invoice.dart' as invoice_sdk;
import 'package:thukit/laundry.dart' as laundry_sdk;
import 'package:thukit/library_room.dart' as library_room;
import 'package:thukit/physical_exam.dart' show PhysicalExamReport;
import 'package:thukit/program.dart' show ProgramCompletion;
import 'package:thukit/read.dart' as provenance;
import 'package:thukit/reserves.dart' as reserves;
import 'package:thukit/thukit.dart' as sdk;
import 'package:thukit/water.dart' as water;
import '../../../data/campus_clock.dart';
import '../../../data/experience_preferences.dart';
import '../../../data/extra_services_repository.dart'
    show DiscoverLoanDto, ExtraReadPolicy, extraServicesRepositoryProvider;
import '../../../data/laundry_read.dart'
    show laundryMachineHeadline, laundryMachineSummary;
import '../../../data/money_format.dart' show formatCents;
import '../../../data/thukit_failure.dart';
import '../../../state/campus_auth_controller.dart'
    show campusAuthProvider, runtimeErrorMessage;
import '../../../state/thukit_academic_extra_controller.dart'
    show assessmentListProvider, physicalExamProvider, programCompletionProvider;
import '../../../state/thukit_campus_card_controller.dart'
    show thuKitCampusCardAccountProvider;
import '../../../state/thukit_campus_life_extra_controller.dart'
    show libraryRoomRecordsProvider, reservesSearchProvider, waterBrandsProvider;
import '../../../state/thukit_classrooms_controller.dart'
    show thuKitClassroomBuildingsProvider;
import '../../../state/thukit_client_provider.dart' show thuKitClientProvider;
import '../../../state/thukit_electricity_controller.dart'
    show thuKitElectricityRemainderProvider;
import '../../../state/thukit_finance_controller.dart'
    show
        BankCombinedLedgerSnapshot,
        bankCombinedLedgerProvider,
        formatFinanceCents,
        graduateIncomeProvider,
        invoiceListProvider,
        summarizeGraduateIncomeByPeriod;
import '../../../state/thukit_mail_controller.dart'
    show MailInboxSummary, thuKitMailInboxProvider;
import '../../../state/thukit_laundry_controller.dart'
    show
        preferredLaundryRoomsProvider,
        refreshPreferredLaundryRoomsForContainer;
import '../../../state/thukit_learn_controller.dart'
    show thuKitLearnCoursesProvider;
import '../../../state/thukit_library_controller.dart'
    show
        LibraryGlanceSnapshot,
        thuKitLibraryDirectoryProvider,
        thuKitLibraryGlanceProvider,
        thuKitLibraryReservationsProvider;
import '../../../data/thukit_workspace_models.dart' show LibraryReservation;
import '../../services/library_booking_records.dart'
    show
        libraryRoomRecordStatusLabel,
        partitionLibraryRoomRecords,
        partitionLibrarySeatReservations;
import '../../../state/thukit_network_controller.dart'
    show thuKitPortalControllerProvider;
import '../../../state/thukit_news_controller.dart' show thuKitNewsFeedProvider;
import '../../../state/thukit_registrar_controller.dart'
    show thuKitExamsProvider, thuKitGradesProvider;
import '../../../state/thukit_sports_controller.dart'
    show
        SportsResourcesQuery,
        defaultSportsVenuePresets,
        sportsRecordsProvider,
        sportsResourcesProvider;
import '../../../state/thukit_thos_controller.dart'
    show thuKitThosPendingProvider;
import '../../services/service_models.dart';
import '../../services/widgets/service_state_views.dart'
    show requiresServiceSecondFactor;
import '../../services/widgets/service_card.dart'
    show ServiceCardHeaderConsumer, ServiceCardHeaderContext;

const Map<String, String> _capabilityGlanceServices = <String, String>{
  'learn': 'read_courses',
  'registrar': 'read_grades',
  'grades': 'read_grades',
  'exams': 'read_exams',
  'campus_card': 'read_card_balance',
  'electricity': 'read_electricity_remainder',
  'library': 'read_library_areas',
  'classroom': 'read_classroom_availability',
  'info': 'read_announcements',
  'usereg': 'read_network_balance',
  'tunet': 'read_network_status',
  'thos': 'read_pending',
  'laundry': 'read_laundry',
  'extra_library_traffic': 'read_library_traffic',
  'extra_cloud': 'read_cloud_info',
  'extra_hall': 'read_hall_events',
  'extra_career': 'read_career_talks',
  'extra_bus': 'read_campus_bus',
};

const Set<String> _nativePeerGlanceServiceIds = <String>{
  'sports_my_records',
  'sports_availability',
  'finance_graduate_income',
  'finance_bank_ledger',
  'finance_invoices',
  'campus_mail',
  'campus_reserves',
  'campus_water',
  'academic_program',
  'academic_physical_exam',
  'academic_assessment',
  'academic_course_selection',
  'academic_yuketang',
  'extra_discover',
  'extra_discover_library_account',
};

/// A preview uses the read capability advertised for core services, or enables
/// lightweight shared-provider glance previews for native peer services.
bool serviceSupportsGlance(ServiceItem service) {
  if (!service.canRead) return false;
  if (_nativePeerGlanceServiceIds.contains(service.id)) {
    return true;
  }
  final requiredCapability = _capabilityGlanceServices[service.id];
  if (requiredCapability == null) return false;
  return service.capabilities.contains(requiredCapability);
}

ServiceGlanceData? _passiveNativePeerGlance(String serviceId) => switch (serviceId) {
  'sports_my_records' => const ServiceGlanceData(
    headline: '我的体育预约',
    detail: '点击刷新查看已预约场馆与核销状态',
    source: 'passive',
    status: 'ok',
    generatedAt: '',
  ),
  'sports_availability' => const ServiceGlanceData(
    headline: '场馆空闲余量',
    detail: '查询气膜馆、西体与综合馆可预约时段',
    source: 'passive',
    status: 'ok',
    generatedAt: '',
  ),
  'finance_graduate_income' => const ServiceGlanceData(
    headline: '研究生奖助',
    detail: '点击刷新查看助研助教与奖助发放明细',
    source: 'passive',
    status: 'ok',
    generatedAt: '',
  ),
  'finance_bank_ledger' => const ServiceGlanceData(
    headline: '银行与基金会代发',
    detail: '点击刷新查看银行与基金会代发记录',
    source: 'passive',
    status: 'ok',
    generatedAt: '',
  ),
  'finance_invoices' => const ServiceGlanceData(
    headline: '校园电子票据',
    detail: '点击刷新查看最新缴费电子发票',
    source: 'passive',
    status: 'ok',
    generatedAt: '',
  ),
  'campus_mail' => const ServiceGlanceData(
    headline: '清华学生邮箱',
    detail: '只读查看收件箱与最新邮件内容',
    source: 'passive',
    status: 'ok',
    generatedAt: '',
  ),
  'campus_reserves' => const ServiceGlanceData(
    headline: '课程电子教参',
    detail: '支持按课程或书名检索指定教材',
    source: 'passive',
    status: 'ok',
    generatedAt: '',
  ),
  'campus_library_rooms' => const ServiceGlanceData(
    headline: '研讨间预约',
    detail: '点击刷新查看当前预约与可用讨论室',
    source: 'passive',
    status: 'ok',
    generatedAt: '',
  ),
  'campus_water' => const ServiceGlanceData(
    headline: '宿舍桶装水',
    detail: '点击刷新查看可用水品牌与订水余量',
    source: 'passive',
    status: 'ok',
    generatedAt: '',
  ),
  'academic_program' => const ServiceGlanceData(
    headline: '培养方案进度',
    detail: '点击刷新核对已修学分与课程组完成度',
    source: 'passive',
    status: 'ok',
    generatedAt: '',
  ),
  'academic_physical_exam' => const ServiceGlanceData(
    headline: '体质健康测试',
    detail: '点击刷新查看历年体测总分与分项记录',
    source: 'passive',
    status: 'ok',
    generatedAt: '',
  ),
  'academic_assessment' => const ServiceGlanceData(
    headline: '课程教学评估',
    detail: '点击刷新查看本学期已评与待评课程',
    source: 'passive',
    status: 'ok',
    generatedAt: '',
  ),
  'academic_course_selection' => const ServiceGlanceData(
    headline: '选课与开课目录',
    detail: '查看已选课程并检索全校开课安排',
    source: 'passive',
    status: 'ok',
    generatedAt: '',
  ),
  'academic_yuketang' => const ServiceGlanceData(
    headline: '荷塘雨课堂',
    detail: '查看课程列表、课堂活动、课件与回放',
    source: 'passive',
    status: 'ok',
    generatedAt: '',
  ),
  'extra_discover' => const ServiceGlanceData(
    headline: '水木搜索',
    detail: '点击刷新查看在借图书与到期时间',
    source: 'passive',
    status: 'ok',
    generatedAt: '',
  ),
  'extra_discover_library_account' => const ServiceGlanceData(
    headline: '我的图书馆账户',
    detail: '查看在借图书、借阅历史、预约书与欠费',
    source: 'passive',
    status: 'ok',
    generatedAt: '',
  ),
  _ => null,
};

SportsResourcesQuery _defaultSportsAvailabilityQuery() {
  final preset = defaultSportsVenuePresets.first;
  return SportsResourcesQuery(
    gymId: preset.gymId,
    itemId: preset.itemId,
    date: campusDate(DateTime.now()),
  );
}

int _commonLibraryPriorityRank(String name) {
  final n = name.trim();
  if (n.contains('北馆') || n.contains('李文正')) return 0;
  if (n.contains('西馆') || n.contains('逸夫')) return 1;
  if (n.contains('文科') || n.contains('人文')) return 2;
  if (n.contains('法律') || n.contains('法图')) return 3;
  if (n.contains('美术') || n.contains('美图')) return 4;
  if (n.contains('经管')) return 5;
  if (n.contains('金融')) return 6;
  return 99;
}

String _compactLibraryLabel(String name) {
  final n = name.trim();
  if (n.contains('北馆') || n.contains('李文正')) return '北馆';
  if (n.contains('西馆') || n.contains('逸夫')) return '西馆';
  if (n.contains('文科') || n.contains('人文')) return '文科馆';
  if (n.contains('法律') || n.contains('法图')) return '法图';
  if (n.contains('美术') || n.contains('美图')) return '美图';
  if (n.contains('经管')) return '经管馆';
  if (n.contains('金融')) return '金融馆';
  return n;
}

/// Projects a [LibraryGlanceSnapshot] using 2-tier priority:
/// 1. Active (生效中) personal seat or study room reservations, using the exact
///    same partitioning rules as `library_booking_records.dart`.
/// 2. Occupancy progress bars of commonly used Tsinghua libraries when no
///    active reservations exist.
@visibleForTesting
ServiceGlanceData buildLibraryGlanceData(
  LibraryGlanceSnapshot snapshot, {
  DateTime? now,
}) {
  final meta = snapshot.latestMetadata;
  final source = meta == null ? 'live' : _sourceFromMetadata(meta);
  final status = meta == null ? 'ok' : _statusFromMetadata(meta);
  final generatedAt = meta == null ? '' : _isoFromMetadata(meta);

  final rawSeats =
      snapshot.seatReservations?.data.reservations ??
      const <sdk.LibraryReservation>[];
  final seatItems = <LibraryReservation>[
    for (var i = 0; i < rawSeats.length; i++)
      LibraryReservation(
        selector: rawSeats[i].reference != null ? 'res-$i' : null,
        position: rawSeats[i].position,
        time: rawSeats[i].time,
        status: rawSeats[i].status,
      ),
  ];
  final activeSeats = partitionLibrarySeatReservations(
    seatItems,
    now: now,
  ).inProgress;
  final activeRooms = partitionLibraryRoomRecords(
    snapshot.roomRecords,
    now: now,
  ).inProgress;
  final totalActive = activeSeats.length + activeRooms.length;

  // Priority 1: Active / effective reservations present.
  if (totalActive > 0) {
    final String headline;
    final String typeLabel;
    final String statusLabel;
    final String timeLabel;
    if (activeSeats.isNotEmpty) {
      final seat = activeSeats.first;
      headline = seat.position.trim().isNotEmpty
          ? seat.position.trim()
          : '图书馆个人座位';
      typeLabel = '个人座位';
      statusLabel = seat.status.trim().isNotEmpty ? seat.status.trim() : '生效中';
      timeLabel = seat.time.trim();
    } else {
      final room = activeRooms.first;
      headline = room.deviceName.trim().isNotEmpty
          ? room.deviceName.trim()
          : (room.kindName.trim().isNotEmpty ? room.kindName.trim() : '图书馆研讨室');
      typeLabel = '研讨室';
      statusLabel = libraryRoomRecordStatusLabel(room, now: now);
      final timePart = '${room.beginTime.trim()}-${room.endTime.trim()}'.trim();
      timeLabel = '${room.date.trim()} $timePart'.trim();
    }
    final chips = <String>[
      typeLabel,
      statusLabel,
      if (timeLabel.isNotEmpty) timeLabel,
      if (totalActive > 1) '+${totalActive - 1} 条生效预约',
    ];
    final detailParts = <String>[
      typeLabel,
      statusLabel,
      if (timeLabel.isNotEmpty) timeLabel,
    ];
    final detailSuffix = totalActive > 1 ? '（共 $totalActive 条生效预约）' : '';
    return ServiceGlanceData(
      headline: headline,
      detail: '${detailParts.join(' · ')}$detailSuffix',
      source: source,
      status: status,
      generatedAt: generatedAt,
      visualSpec: GlanceChipsSpec(
        headerChip: '生效预约 $totalActive',
        chips: chips,
      ),
    );
  }

  // Priority 2: No active reservations -> occupancy progress of common libraries.
  final libs =
      snapshot.directory?.data.libraries ?? const <sdk.LibraryPlace>[];
  var totalAvailableAll = 0;
  for (final lib in libs) {
    final t = lib.totalSeats?.toInt() ?? 0;
    final a = (lib.availableSeats?.toInt() ?? 0).clamp(0, t);
    totalAvailableAll += a;
  }

  final withCapacity = libs
      .where((lib) => (lib.totalSeats?.toInt() ?? 0) > 0)
      .toList(growable: false);
  final candidates = (withCapacity.isNotEmpty ? withCapacity : libs).toList()
    ..sort((a, b) {
      final rankCmp = _commonLibraryPriorityRank(
        a.name,
      ).compareTo(_commonLibraryPriorityRank(b.name));
      if (rankCmp != 0) return rankCmp;
      final aTotal = a.totalSeats?.toInt() ?? 0;
      final bTotal = b.totalSeats?.toInt() ?? 0;
      return bTotal.compareTo(aTotal);
    });

  final selected = candidates.take(4).toList(growable: false);
  final barItems = <GlanceBarItem>[
    for (final lib in selected)
      if ((lib.totalSeats?.toInt() ?? 0) > 0)
        () {
          final total = lib.totalSeats!.toInt();
          final available = (lib.availableSeats?.toInt() ?? 0).clamp(0, total);
          final occupied = (total - available).clamp(0, total);
          final ratio = occupied / total;
          return GlanceBarItem(
            label: _compactLibraryLabel(lib.name),
            ratio: ratio,
            valueLabel: '$occupied/$total',
          );
        }(),
  ];

  return ServiceGlanceData(
    headline: barItems.isNotEmpty
        ? '常用馆人数进度'
        : (libs.isNotEmpty ? '${libs.length} 个场馆' : '暂无场馆数据'),
    detail: barItems.isNotEmpty
        ? barItems.map((e) => '${e.label} ${e.valueLabel}').join(' · ')
        : (libs.isEmpty
              ? '暂无场馆数据'
              : libs.take(3).map((e) => e.name).join(' · ')),
    source: source,
    status: status,
    generatedAt: generatedAt,
    visualSpec: barItems.isNotEmpty
        ? GlanceMultiBarSpec(
            items: barItems,
            badgeText: '余座 $totalAvailableAll',
          )
        : null,
  );
}

bool _hasSharedRiverpodProvider(String serviceId) => switch (serviceId) {
  'registrar' ||
  'grades' ||
  'exams' ||
  'learn' ||
  'campus_card' ||
  'electricity' ||
  'library' ||
  'classroom' ||
  'info' ||
  'thos' ||
  'laundry' ||
  'tunet' ||
  'sports_my_records' ||
  'sports_availability' ||
  'finance_graduate_income' ||
  'finance_bank_ledger' ||
  'finance_invoices' ||
  'academic_program' ||
  'academic_physical_exam' ||
  'academic_assessment' ||
  'campus_mail' ||
  'campus_library_rooms' ||
  'campus_water' ||
  'campus_reserves' => true,
  _ => false,
};

String _sourceFromMetadata(provenance.ReadMetadata metadata) =>
    metadata.source == provenance.ReadSource.live ? 'live' : 'cache';

String _statusFromMetadata(provenance.ReadMetadata metadata) =>
    metadata.freshness == provenance.CacheFreshness.stale ? 'stale' : 'ok';

String _isoFromMetadata(provenance.ReadMetadata metadata) =>
    metadata.observedAt.toUtc().toIso8601String();

ServiceGlanceData? _projectSharedProviderData(
  String serviceId,
  Object? raw,
  DateTime fallbackObservedAt,
) {
  final fallbackIso = fallbackObservedAt.toUtc().toIso8601String();
  switch (serviceId) {
    case 'registrar':
    case 'grades':
      if (raw is provenance.ReadResult<sdk.GradeReport>) {
        final grades = raw.data.courses;
        final credits = grades.fold<double>(0, (sum, g) => sum + g.credit);
        return ServiceGlanceData(
          headline: grades.isEmpty ? '暂无成绩' : '${grades.length} 门课程成绩',
          detail: '累计学分 ${credits.toStringAsFixed(1)}',
          source: _sourceFromMetadata(raw.metadata),
          status: _statusFromMetadata(raw.metadata),
          generatedAt: _isoFromMetadata(raw.metadata),
        );
      }
      return null;
    case 'exams':
      if (raw is provenance.ReadResult<sdk.ExamReport>) {
        final exams = raw.data.exams;
        final first = exams.isNotEmpty ? exams.first : null;
        return ServiceGlanceData(
          headline: exams.isEmpty ? '暂无考试安排' : '${exams.length} 场考试安排',
          detail: first == null
              ? '当前学期暂无已公布考场'
              : [
                  first.courseName.trim(),
                  if (first.month > 0 && first.day > 0) '${first.month}/${first.day}',
                  if (first.scheduleLabel.trim().isNotEmpty) first.scheduleLabel.trim(),
                  if (first.location.trim().isNotEmpty) first.location.trim(),
                ].where((e) => e.isNotEmpty).join(' · '),
          source: _sourceFromMetadata(raw.metadata),
          status: _statusFromMetadata(raw.metadata),
          generatedAt: _isoFromMetadata(raw.metadata),
        );
      }
      return null;
    case 'learn':
      if (raw is provenance.ReadResult<sdk.LearnCourseCatalog>) {
        final courses = raw.data.courses;
        return ServiceGlanceData(
          headline: '${courses.length} 门本学期课程',
          detail: courses.isEmpty
              ? '暂无课程'
              : courses.take(2).map((c) => c.title).join(' · '),
          source: _sourceFromMetadata(raw.metadata),
          status: _statusFromMetadata(raw.metadata),
          generatedAt: _isoFromMetadata(raw.metadata),
        );
      }
      return null;
    case 'campus_card':
      if (raw is provenance.ReadResult<sdk.CampusCardAccount>) {
        final account = raw.data;
        final yuan = account.balanceCents.toDouble() / 100.0;
        return ServiceGlanceData(
          headline: formatCents(account.balanceCents),
          detail: account.cardStatus.trim().isNotEmpty
              ? '卡状态：${account.cardStatus.trim()}'
              : '校园卡余额',
          source: _sourceFromMetadata(raw.metadata),
          status: _statusFromMetadata(raw.metadata),
          generatedAt: _isoFromMetadata(raw.metadata),
          visualSpec: GlanceThresholdBarSpec(
            value: yuan,
            maxValue: 500,
            warningThreshold: 30,
            cautionThreshold: 80,
            isWarning: yuan < 30,
          ),
        );
      }
      return null;
    case 'electricity':
      if (raw is provenance.ReadResult<sdk.ElectricityRemainder>) {
        final remainder = raw.data;
        return ServiceGlanceData(
          headline: remainder.value.isFinite
              ? remainder.value.toStringAsFixed(2)
              : '--',
          detail: remainder.updateTime.trim().isNotEmpty
              ? '更新于 ${remainder.updateTime.trim()}'
              : '宿舍剩余电量',
          source: _sourceFromMetadata(raw.metadata),
          status: _statusFromMetadata(raw.metadata),
          generatedAt: _isoFromMetadata(raw.metadata),
          visualSpec: GlanceThresholdBarSpec(
            value: remainder.value,
            maxValue: 200,
            warningThreshold: 20,
            cautionThreshold: 50,
            isWarning: remainder.value < 20,
          ),
        );
      }
      return null;
    case 'library':
      if (raw is LibraryGlanceSnapshot) {
        return buildLibraryGlanceData(raw);
      }
      if (raw is provenance.ReadResult<sdk.LibraryDirectory>) {
        return buildLibraryGlanceData(LibraryGlanceSnapshot(directory: raw));
      }
      return null;
    case 'classroom':
      if (raw is provenance.ReadResult<sdk.ClassroomBuildings>) {
        final buildings = raw.data.items;
        return ServiceGlanceData(
          headline: '${buildings.length} 栋教学楼',
          detail: buildings.isEmpty
              ? '暂无教学楼列表'
              : buildings.take(4).map((b) => b.name).join(' · '),
          source: _sourceFromMetadata(raw.metadata),
          status: _statusFromMetadata(raw.metadata),
          generatedAt: _isoFromMetadata(raw.metadata),
          visualSpec: buildings.isEmpty
              ? null
              : GlanceChipsSpec(
                  chips: buildings.take(3).map((b) => b.name).toList(),
                ),
        );
      }
      return null;
    case 'info':
      if (raw is provenance.ReadResult<sdk.NewsPage>) {
        final items = raw.data.articles;
        return ServiceGlanceData(
          headline: items.isNotEmpty ? items.first.title : '暂无最新校内信息',
          detail: items.isNotEmpty
              ? '${items.first.source} · ${items.length} 条通知'
              : '点击查看校内通知',
          source: _sourceFromMetadata(raw.metadata),
          status: _statusFromMetadata(raw.metadata),
          generatedAt: _isoFromMetadata(raw.metadata),
        );
      }
      return null;
    case 'thos':
      if (raw is provenance.ReadResult<sdk.ServiceHallPending>) {
        final count = raw.data.tasks.length > raw.data.reportedPendingCount
            ? raw.data.tasks.length
            : raw.data.reportedPendingCount;
        return ServiceGlanceData(
          headline: count > 0 ? '$count 项待办' : '暂无待办',
          detail: raw.data.tasks.isNotEmpty
              ? raw.data.tasks.first.title
              : '当前无待办事项',
          source: _sourceFromMetadata(raw.metadata),
          status: _statusFromMetadata(raw.metadata),
          generatedAt: _isoFromMetadata(raw.metadata),
        );
      }
      return null;
    case 'laundry':
      if (raw is laundry_sdk.LaundryRoomsReport) {
        return ServiceGlanceData(
          headline: laundryMachineHeadline(raw),
          detail: laundryMachineSummary(raw),
          source: 'live',
          status: raw.failedCategories.isEmpty ? 'ok' : 'partial',
          generatedAt:
              raw.fetchedAt?.toUtc().toIso8601String() ?? fallbackIso,
        );
      }
      return null;
    case 'tunet':
      if (raw is sdk.PortalObservation) {
        final connected =
            raw.registration == sdk.PortalAddressRegistration.registered;
        return ServiceGlanceData(
          headline: connected ? '校园网已连接' : '校园网未连接',
          detail: connected ? '校园网在线' : '点击管理校园网连接',
          source: 'live',
          status: 'ok',
          generatedAt: raw.observedAt.toUtc().toIso8601String(),
          visualSpec: GlancePulseSpec(
            online: connected,
            statusLabel: connected ? '已在线' : '未连接',
          ),
        );
      }
      return null;
    case 'sports_my_records':
      if (raw is provenance.ReadResult<List<sdk.SportsReservationRecord>>) {
        final records = raw.data;
        final active = records.where((r) => r.withdrawable != null).length;
        return ServiceGlanceData(
          headline: active > 0
              ? '$active 项有效预约'
              : (records.isEmpty ? '暂无体育预约' : '${records.length} 条预约记录'),
          detail: records.isNotEmpty
              ? '${records.first.name} · ${records.first.time}'
              : '当前无体育场馆预约',
          source: _sourceFromMetadata(raw.metadata),
          status: _statusFromMetadata(raw.metadata),
          generatedAt: _isoFromMetadata(raw.metadata),
        );
      }
      return null;
    case 'sports_availability':
      if (raw is provenance.ReadResult<sdk.SportsResources>) {
        final slots = raw.data.data;
        final bookable = slots.where((s) => s.bookable != null).length;
        final preset = defaultSportsVenuePresets.first;
        return ServiceGlanceData(
          headline: '$bookable 个可预约时段',
          detail: '${preset.label} · 共 ${slots.length} 个场地时段',
          source: _sourceFromMetadata(raw.metadata),
          status: _statusFromMetadata(raw.metadata),
          generatedAt: _isoFromMetadata(raw.metadata),
        );
      }
      return null;
    case 'finance_graduate_income':
      if (raw is provenance.ReadResult<bank_sdk.GraduateIncomePage>) {
        final page = raw.data;
        final reportedTotal = page.total?.toInt() ?? 0;
        final count = reportedTotal > page.records.length
            ? reportedTotal
            : page.records.length;
        final period = summarizeGraduateIncomeByPeriod(page);
        final monthText = formatFinanceCents(period.monthCents);
        final yearText = formatFinanceCents(period.yearCents);
        final headline = '本月 $monthText';
        final detail = count == 0
            ? '今年 $yearText · 暂无发放记录'
            : '今年 $yearText · 共 $count 笔';
        return ServiceGlanceData(
          headline: headline,
          detail: detail,
          source: _sourceFromMetadata(raw.metadata),
          status: _statusFromMetadata(raw.metadata),
          generatedAt: _isoFromMetadata(raw.metadata),
        );
      }
      return null;
    case 'finance_bank_ledger':
      if (raw is BankCombinedLedgerSnapshot) {
        final totalCount = raw.totalReceiptCount;
        final period = raw.summarizeByPeriod();
        final monthText = formatFinanceCents(period.monthCents);
        final yearText = formatFinanceCents(period.yearCents);
        final headline = '本月 $monthText';
        final detail = totalCount == 0
            ? '今年 $yearText · 暂无代发记录'
            : '今年 $yearText · 共 $totalCount 笔';
        final meta = raw.metadata;
        return ServiceGlanceData(
          headline: headline,
          detail: detail,
          source: meta != null ? _sourceFromMetadata(meta) : 'live',
          status: meta != null ? _statusFromMetadata(meta) : 'ok',
          generatedAt: meta != null ? _isoFromMetadata(meta) : fallbackIso,
        );
      }
      if (raw is provenance.ReadResult<bank_sdk.BankPaymentLedger>) {
        final snapshot = BankCombinedLedgerSnapshot(main: raw);
        final count = snapshot.totalReceiptCount;
        final period = snapshot.summarizeByPeriod();
        final monthText = formatFinanceCents(period.monthCents);
        final yearText = formatFinanceCents(period.yearCents);
        return ServiceGlanceData(
          headline: '本月 $monthText',
          detail: count > 0
              ? '今年 $yearText · 共 $count 笔'
              : '今年 $yearText · 暂无代发记录',
          source: _sourceFromMetadata(raw.metadata),
          status: _statusFromMetadata(raw.metadata),
          generatedAt: _isoFromMetadata(raw.metadata),
        );
      }
      return null;
    case 'campus_mail':
      if (raw is MailInboxSummary) {
        final headline = raw.unreadCount > 0
            ? (raw.totalCount > 0
                  ? '${raw.unreadCount} 封未读 · 共 ${raw.totalCount} 封'
                  : '${raw.unreadCount} 封未读')
            : raw.totalCount > 0
            ? '收件箱 ${raw.totalCount} 封 · 全部已读'
            : '收件箱为空';
        final detailParts = <String>[
          if (raw.latestSubject != null && raw.latestSubject!.isNotEmpty)
            raw.latestSubject!,
          if (raw.latestFrom != null && raw.latestFrom!.isNotEmpty)
            raw.latestFrom!,
          if (raw.latestTime != null && raw.latestTime!.isNotEmpty)
            raw.latestTime!,
        ];
        final detail = detailParts.isNotEmpty
            ? detailParts.join(' · ')
            : '暂无新邮件';
        return ServiceGlanceData(
          headline: headline,
          detail: detail,
          source: 'live',
          status: 'ok',
          generatedAt: raw.fetchedAt.toUtc().toIso8601String(),
        );
      }
      return null;
    case 'finance_invoices':
      if (raw is provenance.ReadResult<invoice_sdk.InvoicePage>) {
        final page = raw.data;
        return ServiceGlanceData(
          headline: '${page.total} 张电子发票',
          detail: page.records.isNotEmpty
              ? '当前页 ${page.records.length} 条票据记录'
              : '暂无电子票据记录',
          source: _sourceFromMetadata(raw.metadata),
          status: _statusFromMetadata(raw.metadata),
          generatedAt: _isoFromMetadata(raw.metadata),
        );
      }
      return null;
    case 'academic_program':
      if (raw is ProgramCompletion) {
        final requiredCredits = raw.courseSets.fold<double>(
          0,
          (sum, set) => sum + (set.requiredCredit ?? 0),
        );
        final completedSets = raw.courseSets
            .where((set) => set.fullCompleted)
            .length;
        final ratio = requiredCredits > 0
            ? (raw.completedCredit / requiredCredits).clamp(0.0, 1.0)
            : (raw.courseSets.isNotEmpty
                  ? (completedSets / raw.courseSets.length).clamp(0.0, 1.0)
                  : 0.0);
        final pct = (ratio * 100).round();
        final headline = requiredCredits > 0
            ? '${raw.completedCredit.toStringAsFixed(1)} / ${requiredCredits.toStringAsFixed(1)} 学分'
            : '已修 ${raw.completedCredit.toStringAsFixed(1)} 学分';
        final detail =
            '完成度 $pct% · 必修 ${raw.compulsoryCredit.toStringAsFixed(1)} · $completedSets/${raw.courseSets.length} 组达标';
        return ServiceGlanceData(
          headline: headline,
          detail: detail,
          source: 'live',
          status: 'ok',
          generatedAt: fallbackIso,
          visualSpec: GlanceMultiBarSpec(
            items: [
              GlanceBarItem(
                label: '修读进度',
                ratio: ratio,
                valueLabel: '$pct%',
              ),
            ],
            badgeText: requiredCredits > 0
                ? '${raw.completedCredit.toStringAsFixed(1)}/${requiredCredits.toStringAsFixed(1)}'
                : '$pct%',
          ),
        );
      }
      return null;
    case 'academic_physical_exam':
      if (raw is PhysicalExamReport) {
        final total = raw.total?.trim() ?? '';
        return ServiceGlanceData(
          headline: raw.noResult || total.isEmpty ? '暂无体测成绩' : '总分 $total',
          detail: raw.physicalEducationGrade?.isNotEmpty == true
              ? '体育成绩 ${raw.physicalEducationGrade} · ${raw.items.length} 项测试'
              : '${raw.items.length} 项体质测试记录',
          source: 'live',
          status: 'ok',
          generatedAt: fallbackIso,
        );
      }
      return null;
    case 'academic_assessment':
      if (raw is AssessmentList) {
        final evaluated = raw.items.where((i) => i.evaluated).length;
        final pending = raw.length - evaluated;
        return ServiceGlanceData(
          headline: pending > 0 ? '$pending 门待评教' : '全部已评教',
          detail: '已完成 $evaluated / ${raw.length} 门课程评估',
          source: 'live',
          status: 'ok',
          generatedAt: fallbackIso,
          visualSpec: raw.length > 0
              ? GlanceDonutSpec(
                  ratio: evaluated / raw.length,
                  centerLabel: '$pending',
                )
              : null,
        );
      }
      return null;
    case 'campus_library_rooms':
      if (raw is List<library_room.LibraryRoomRecord>) {
        return ServiceGlanceData(
          headline: raw.isNotEmpty ? '${raw.length} 项研讨间预约' : '暂无研讨间预约',
          detail: raw.isNotEmpty
              ? '${raw.first.deviceName} · ${raw.first.date} ${raw.first.beginTime}'
              : '点击查询并预约小组研讨间',
          source: 'live',
          status: 'ok',
          generatedAt: fallbackIso,
        );
      }
      return null;
    case 'campus_water':
      if (raw is List<water.WaterBrandOption>) {
        return ServiceGlanceData(
          headline: '${raw.length} 个饮用水品牌',
          detail: raw.isNotEmpty
              ? raw.take(3).map((b) => b.label).join(' · ')
              : '查看宿舍桶装水品牌与余量',
          source: 'live',
          status: 'ok',
          generatedAt: fallbackIso,
          visualSpec: raw.isNotEmpty
              ? GlanceChipsSpec(
                  chips: raw.take(3).map((b) => b.label).toList(),
                )
              : null,
        );
      }
      return null;
    case 'campus_reserves':
      if (raw is reserves.ReservesSearch) {
        return ServiceGlanceData(
          headline: '${raw.total} 本教参结果',
          detail: raw.books.isNotEmpty
              ? raw.books.first.title
              : '支持按课程名或书名检索电子教参',
          source: 'live',
          status: 'ok',
          generatedAt: fallbackIso,
        );
      }
      return null;
    default:
      return null;
  }
}

class ServiceGlancePreview extends StatefulWidget
    implements ServiceCardHeaderConsumer {
  const ServiceGlancePreview({
    super.key,
    required this.serviceId,
    this.load,
    this.peek,
    this.refresh,
    required this.enabled,
    this.accent,
    this.autoRefresh = true,
    this.refreshKey,
    this.refreshInterval = const Duration(minutes: 15),
    this.disabledMessage = '点开查看概况',
    this.refreshCoordinator,
    this.onVerifySecondFactor,
    this.useSharedProvider = true,
  });
  final String serviceId;
  final Future<ServiceGlanceData> Function(String)? load;
  final bool useSharedProvider;
  final Future<ServiceGlanceData?> Function(String serviceId)? peek;
  final Future<ServiceGlanceData> Function(String serviceId)? refresh;
  final bool enabled;
  final Color? accent;
  final bool autoRefresh;
  final Object? refreshKey;
  final Duration refreshInterval;
  final String disabledMessage;
  final ServiceRefreshCoordinator? refreshCoordinator;
  final Future<void> Function(String serviceId)? onVerifySecondFactor;
  @override
  State<ServiceGlancePreview> createState() => _ServiceGlancePreviewState();
}

class _ServiceGlancePreviewState extends State<ServiceGlancePreview>
    with WidgetsBindingObserver {
  ServiceGlanceData? _value;
  bool _loading = false;
  bool _failed = false;
  bool _requiresSecondFactor = false;
  String? _errorMessage;
  bool _needsLoad = true;
  bool _pendingForceRefresh = false;
  bool _peekAttempted = false;
  bool _peekInFlight = false;
  bool _showPeekSkeleton = false;
  bool _liveRefreshAttempted = false;
  bool _peerAutoLoadAttempted = false;
  bool _scheduled = false;
  bool _foreground = true;
  bool _tickerEnabled = false;
  bool _routeCurrent = false;
  bool _wasVisible = false;
  int _generation = 0;
  int _seenRevision = 0;
  int _seenResetGeneration = 0;
  DateTime? _nextRefresh;
  Timer? _timer;
  Timer? _stagedRefreshTimer;
  Timer? _peekSkeletonTimer;
  Timer? _feedbackTimer;
  DateTime? _justRefreshedAt;
  ProviderSubscription<dynamic>? _sharedSubscription;
  bool _sharedProviderLoading = false;
  DateTime _sharedFallbackObservedAt = DateTime.now().toUtc();

  bool get _isRefreshing => _loading || _sharedProviderLoading;
  bool get _isNativePeerService =>
      _nativePeerGlanceServiceIds.contains(widget.serviceId);

  ProviderContainer? _maybeContainer() {
    if (!widget.useSharedProvider || !mounted) return null;
    try {
      return ProviderScope.containerOf(context, listen: false);
    } on Object {
      return null;
    }
  }

  bool _providerExists(
    ProviderContainer container,
    ProviderBase<Object?> provider,
  ) {
    // ignore: deprecated_member_use
    return container.exists(provider);
  }

  bool _sharedProviderExists(ProviderContainer container, String serviceId) {
    return switch (serviceId) {
      'registrar' || 'grades' => _providerExists(container, thuKitGradesProvider),
      'exams' => _providerExists(container, thuKitExamsProvider),
      'learn' => _providerExists(container, thuKitLearnCoursesProvider),
      'campus_card' => _providerExists(container, thuKitCampusCardAccountProvider),
      'electricity' => _providerExists(container, thuKitElectricityRemainderProvider),
      'library' =>
        _providerExists(container, thuKitLibraryGlanceProvider) ||
        _providerExists(container, thuKitLibraryDirectoryProvider) ||
        _providerExists(container, thuKitLibraryReservationsProvider) ||
        _providerExists(container, libraryRoomRecordsProvider),
      'classroom' => _providerExists(container, thuKitClassroomBuildingsProvider),
      'info' => _providerExists(container, thuKitNewsFeedProvider),
      'thos' => _providerExists(container, thuKitThosPendingProvider),
      'laundry' => _providerExists(container, preferredLaundryRoomsProvider),
      'tunet' => _providerExists(container, thuKitPortalControllerProvider),
      'sports_my_records' => _providerExists(container, sportsRecordsProvider),
      'sports_availability' => _providerExists(
        container,
        sportsResourcesProvider(_defaultSportsAvailabilityQuery()),
      ),
      'finance_graduate_income' => _providerExists(container, graduateIncomeProvider),
      'finance_bank_ledger' => _providerExists(container, bankCombinedLedgerProvider),
      'finance_invoices' => _providerExists(container, invoiceListProvider),
      'academic_program' => _providerExists(container, programCompletionProvider),
      'academic_physical_exam' => _providerExists(container, physicalExamProvider),
      'academic_assessment' => _providerExists(container, assessmentListProvider),
      'campus_mail' => _providerExists(container, thuKitMailInboxProvider),
      'campus_library_rooms' => _providerExists(container, libraryRoomRecordsProvider),
      'campus_water' => _providerExists(container, waterBrandsProvider),
      'campus_reserves' => _providerExists(container, reservesSearchProvider),
      _ => false,
    };
  }

  void _detachSharedProvider() {
    _sharedSubscription?.close();
    _sharedSubscription = null;
    _sharedProviderLoading = false;
  }

  void _tryAttachExistingSharedProvider() {
    if (_sharedSubscription != null || !_hasSharedRiverpodProvider(widget.serviceId)) {
      return;
    }
    final container = _maybeContainer();
    if (container == null) return;
    if (!_sharedProviderExists(container, widget.serviceId)) return;
    _attachSharedProvider(container);
  }

  void _attachSharedProvider(ProviderContainer container) {
    _detachSharedProvider();
    final serviceId = widget.serviceId;
    void onValue(AsyncValue<Object?> next) {
      if (!mounted || widget.serviceId != serviceId) return;
      _applySharedAsyncValue(serviceId, next);
    }

    switch (serviceId) {
      case 'registrar':
      case 'grades':
        _sharedSubscription = container.listen(
          thuKitGradesProvider,
          (_, next) => onValue(next),
          fireImmediately: true,
        );
      case 'exams':
        _sharedSubscription = container.listen(
          thuKitExamsProvider,
          (_, next) => onValue(next),
          fireImmediately: true,
        );
      case 'learn':
        _sharedSubscription = container.listen(
          thuKitLearnCoursesProvider,
          (_, next) => onValue(next),
          fireImmediately: true,
        );
      case 'campus_card':
        _sharedSubscription = container.listen(
          thuKitCampusCardAccountProvider,
          (_, next) => onValue(next),
          fireImmediately: true,
        );
      case 'electricity':
        _sharedSubscription = container.listen(
          thuKitElectricityRemainderProvider,
          (_, next) => onValue(next),
          fireImmediately: true,
        );
      case 'library':
        _sharedSubscription = container.listen(
          thuKitLibraryGlanceProvider,
          (_, next) => onValue(next),
          fireImmediately: true,
        );
      case 'classroom':
        _sharedSubscription = container.listen(
          thuKitClassroomBuildingsProvider,
          (_, next) => onValue(next),
          fireImmediately: true,
        );
      case 'info':
        _sharedSubscription = container.listen(
          thuKitNewsFeedProvider,
          (_, next) => onValue(next),
          fireImmediately: true,
        );
      case 'thos':
        _sharedSubscription = container.listen(
          thuKitThosPendingProvider,
          (_, next) => onValue(next),
          fireImmediately: true,
        );
      case 'laundry':
        _sharedSubscription = container.listen(
          preferredLaundryRoomsProvider,
          (_, next) => onValue(next),
          fireImmediately: true,
        );
      case 'tunet':
        _sharedSubscription = container.listen(
          thuKitPortalControllerProvider,
          (_, next) => onValue(next),
          fireImmediately: true,
        );
      case 'sports_my_records':
        _sharedSubscription = container.listen(
          sportsRecordsProvider,
          (_, next) => onValue(next),
          fireImmediately: true,
        );
      case 'sports_availability':
        _sharedSubscription = container.listen(
          sportsResourcesProvider(_defaultSportsAvailabilityQuery()),
          (_, next) => onValue(next),
          fireImmediately: true,
        );
      case 'finance_graduate_income':
        _sharedSubscription = container.listen(
          graduateIncomeProvider,
          (_, next) => onValue(next),
          fireImmediately: true,
        );
      case 'finance_bank_ledger':
        _sharedSubscription = container.listen(
          bankCombinedLedgerProvider,
          (_, next) => onValue(next),
          fireImmediately: true,
        );
      case 'campus_mail':
        _sharedSubscription = container.listen(
          thuKitMailInboxProvider,
          (_, next) => onValue(next),
          fireImmediately: true,
        );
      case 'finance_invoices':
        _sharedSubscription = container.listen(
          invoiceListProvider,
          (_, next) => onValue(next),
          fireImmediately: true,
        );
      case 'academic_program':
        _sharedSubscription = container.listen(
          programCompletionProvider,
          (_, next) => onValue(next),
          fireImmediately: true,
        );
      case 'academic_physical_exam':
        _sharedSubscription = container.listen(
          physicalExamProvider,
          (_, next) => onValue(next),
          fireImmediately: true,
        );
      case 'academic_assessment':
        _sharedSubscription = container.listen(
          assessmentListProvider,
          (_, next) => onValue(next),
          fireImmediately: true,
        );
      case 'campus_library_rooms':
        _sharedSubscription = container.listen(
          libraryRoomRecordsProvider,
          (_, next) => onValue(next),
          fireImmediately: true,
        );
      case 'campus_water':
        _sharedSubscription = container.listen(
          waterBrandsProvider,
          (_, next) => onValue(next),
          fireImmediately: true,
        );
      case 'campus_reserves':
        _sharedSubscription = container.listen(
          reservesSearchProvider,
          (_, next) => onValue(next),
          fireImmediately: true,
        );
    }
  }

  void _applySharedAsyncValue(String serviceId, AsyncValue<Object?> next) {
    final isLoading = next.isLoading;
    final hasData = next.hasValue && next.value != null;
    if (hasData && !isLoading) {
      _sharedFallbackObservedAt = DateTime.now().toUtc();
    }
    final projected = hasData
        ? _projectSharedProviderData(
            serviceId,
            next.value,
            _sharedFallbackObservedAt,
          )
        : null;
    final hasError = next.hasError;
    final error = hasError ? next.error : null;

    final settledEmptyWithoutValue =
        projected == null && !isLoading && !hasError && _value == null;
    _stagedRefreshTimer?.cancel();
    _stagedRefreshTimer = null;
    _timer?.cancel();
    _needsLoad = settledEmptyWithoutValue;
    _pendingForceRefresh = false;
    _liveRefreshAttempted = !settledEmptyWithoutValue;

    void apply() {
      _sharedProviderLoading = isLoading;
      if (projected != null) {
        _value = projected;
      }
      if (hasError && error != null && !isLoading) {
        final message = runtimeErrorMessage(error);
        final needsSecondFactor =
            (error is ThuKitFailure && error.code == 'interaction_required') ||
            requiresServiceSecondFactor(message);
        _failed = true;
        _requiresSecondFactor = needsSecondFactor;
        _errorMessage = message;
        _justRefreshedAt = null;
      } else if (projected != null && !isLoading) {
        _failed = false;
        _requiresSecondFactor = false;
        _errorMessage = null;
      }
    }

    if (mounted) {
      setState(apply);
    } else {
      apply();
    }
    if (settledEmptyWithoutValue && widget.enabled && _visible && !_loading) {
      _prepare();
    }
  }

  bool _shouldUseSharedProviderForRefresh(ProviderContainer container) {
    if (!_hasSharedRiverpodProvider(widget.serviceId)) return false;
    if (_sharedSubscription != null) return true;
    if (_sharedProviderExists(container, widget.serviceId)) return true;
    if (_isNativePeerService) return true;
    if (widget.load == null && widget.refresh == null) return true;
    return _providerExists(container, thuKitClientProvider);
  }

  void _markInteractiveRefreshSuccess() {
    _feedbackTimer?.cancel();
    _justRefreshedAt = DateTime.now();
    _feedbackTimer = Timer(const Duration(milliseconds: 2400), () {
      if (!mounted) return;
      setState(() => _justRefreshedAt = null);
    });
  }

  void _showInteractiveFailureNotice(String message) {
    if (!mounted) return;
    final messenger = ScaffoldMessenger.maybeOf(context);
    if (messenger == null) return;
    final trimmed = message.trim();
    final concise = trimmed.isEmpty
        ? '刷新失败，请稍后重试'
        : (trimmed.length > 60 ? '${trimmed.substring(0, 60)}…' : trimmed);
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(
      SnackBar(
        content: Text('刷新失败：$concise'),
        duration: const Duration(seconds: 3),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  Future<void> _refreshViaSharedProvider(
    ProviderContainer container, {
    bool interactive = true,
  }) async {
    if (_isRefreshing) return;
    final generation = _generation;
    final serviceId = widget.serviceId;
    _timer?.cancel();
    _stagedRefreshTimer?.cancel();
    _stagedRefreshTimer = null;
    _feedbackTimer?.cancel();
    _coordinator.clearBackoff(serviceId);
    setState(() {
      _loading = true;
      _failed = false;
      _requiresSecondFactor = false;
      _errorMessage = null;
      _justRefreshedAt = null;
      _needsLoad = false;
    });
    final alreadyExisted = _sharedProviderExists(container, serviceId);
    if (_sharedSubscription == null) {
      _attachSharedProvider(container);
    }
    Future<void> ensureLiveNotifier<T>(
      AsyncNotifierProvider<AsyncNotifier<T>, T> provider,
      Future<void> Function() refreshFn,
    ) async {
      if (alreadyExisted) {
        if (container.read(provider).isLoading) {
          // Wait for any in-flight build/refresh so refreshFn() does not
          // short-circuit on `if (state.isLoading) return Future.value()`.
          try {
            await container.read(provider.future);
          } on Object {
            // Proceed to explicit live refresh even if initial load failed.
          }
        }
        await refreshFn();
      } else {
        final result = await container.read(provider.future);
        if (result is provenance.ReadResult &&
            result.metadata.source != sdk.ReadSource.live) {
          await refreshFn();
        }
      }
      final latest = container.read(provider);
      if (latest.hasError) {
        Error.throwWithStackTrace(
          latest.error!,
          latest.stackTrace ?? StackTrace.current,
        );
      }
    }
    try {
      switch (serviceId) {
        case 'registrar':
        case 'grades':
          await ensureLiveNotifier(
            thuKitGradesProvider,
            () => container.read(thuKitGradesProvider.notifier).refresh(),
          );
        case 'exams':
          await ensureLiveNotifier(
            thuKitExamsProvider,
            () => container.read(thuKitExamsProvider.notifier).refresh(),
          );
        case 'learn':
          await ensureLiveNotifier(
            thuKitLearnCoursesProvider,
            () => container.read(thuKitLearnCoursesProvider.notifier).refresh(),
          );
        case 'campus_card':
          await ensureLiveNotifier(
            thuKitCampusCardAccountProvider,
            () => container.read(thuKitCampusCardAccountProvider.notifier).refresh(),
          );
        case 'electricity':
          await ensureLiveNotifier(
            thuKitElectricityRemainderProvider,
            () => container.read(thuKitElectricityRemainderProvider.notifier).refresh(),
          );
        case 'library':
          final dirExists = _providerExists(
            container,
            thuKitLibraryDirectoryProvider,
          );
          final seatExists = _providerExists(
            container,
            thuKitLibraryReservationsProvider,
          );
          final roomExists = _providerExists(
            container,
            libraryRoomRecordsProvider,
          );
          Object? firstError;
          var successCount = 0;
          await Future.wait<void>(<Future<void>>[
            (() async {
              if (dirExists) {
                if (container.read(thuKitLibraryDirectoryProvider).isLoading) {
                  try {
                    await container.read(thuKitLibraryDirectoryProvider.future);
                  } on Object {
                    // Proceed to explicit live refresh.
                  }
                }
                await container
                    .read(thuKitLibraryDirectoryProvider.notifier)
                    .refresh();
              } else {
                final res = await container.read(
                  thuKitLibraryDirectoryProvider.future,
                );
                if (res.metadata.source != sdk.ReadSource.live) {
                  await container
                      .read(thuKitLibraryDirectoryProvider.notifier)
                      .refresh();
                }
              }
              final dirState = container.read(thuKitLibraryDirectoryProvider);
              if (dirState.hasError) {
                Error.throwWithStackTrace(
                  dirState.error!,
                  dirState.stackTrace ?? StackTrace.current,
                );
              }
              successCount++;
            })().catchError((Object err, StackTrace _) {
              firstError ??= err;
            }),
            (() async {
              if (seatExists) {
                if (container.read(thuKitLibraryReservationsProvider).isLoading) {
                  try {
                    await container.read(thuKitLibraryReservationsProvider.future);
                  } on Object {
                    // Proceed to explicit live refresh.
                  }
                }
                await container
                    .read(thuKitLibraryReservationsProvider.notifier)
                    .refresh();
              } else {
                final res = await container.read(
                  thuKitLibraryReservationsProvider.future,
                );
                if (res.metadata.source != sdk.ReadSource.live) {
                  await container
                      .read(thuKitLibraryReservationsProvider.notifier)
                      .refresh();
                }
              }
              final seatState = container.read(thuKitLibraryReservationsProvider);
              if (seatState.hasError) {
                Error.throwWithStackTrace(
                  seatState.error!,
                  seatState.stackTrace ?? StackTrace.current,
                );
              }
              successCount++;
            })().catchError((Object err, StackTrace _) {
              firstError ??= err;
            }),
            (() async {
              if (roomExists) {
                container.invalidate(libraryRoomRecordsProvider);
              }
              await container.read(libraryRoomRecordsProvider.future);
              successCount++;
            })().catchError((Object err, StackTrace _) {
              firstError ??= err;
            }),
          ]);
          if (successCount == 0 && firstError != null) {
            throw firstError!;
          }
          await container.read(thuKitLibraryGlanceProvider.future);
        case 'classroom':
          await ensureLiveNotifier(
            thuKitClassroomBuildingsProvider,
            () => container.read(thuKitClassroomBuildingsProvider.notifier).refresh(),
          );
        case 'info':
          await ensureLiveNotifier(
            thuKitNewsFeedProvider,
            () => container.read(thuKitNewsFeedProvider.notifier).refresh(),
          );
        case 'thos':
          await ensureLiveNotifier(
            thuKitThosPendingProvider,
            () => container.read(thuKitThosPendingProvider.notifier).refresh(),
          );
        case 'laundry':
          await refreshPreferredLaundryRoomsForContainer(container);
        case 'tunet':
          await container.read(thuKitPortalControllerProvider.notifier).observe();
          final portalState = container.read(thuKitPortalControllerProvider);
          if (portalState.hasError) {
            Error.throwWithStackTrace(
              portalState.error!,
              portalState.stackTrace ?? StackTrace.current,
            );
          }
        case 'sports_my_records':
          await ensureLiveNotifier(
            sportsRecordsProvider,
            () => container.read(sportsRecordsProvider.notifier).refresh(),
          );
        case 'sports_availability':
          final provider = sportsResourcesProvider(
            _defaultSportsAvailabilityQuery(),
          );
          if (alreadyExisted) {
            container.invalidate(provider);
          }
          await container.read(provider.future);
        case 'finance_graduate_income':
          await ensureLiveNotifier(
            graduateIncomeProvider,
            () => container.read(graduateIncomeProvider.notifier).refresh(),
          );
        case 'finance_bank_ledger':
          await ensureLiveNotifier(
            bankCombinedLedgerProvider,
            () => container.read(bankCombinedLedgerProvider.notifier).refresh(),
          );
        case 'campus_mail':
          await ensureLiveNotifier(
            thuKitMailInboxProvider,
            () => container.read(thuKitMailInboxProvider.notifier).refresh(),
          );
        case 'finance_invoices':
          await ensureLiveNotifier(
            invoiceListProvider,
            () => container.read(invoiceListProvider.notifier).refresh(),
          );
        case 'academic_program':
          if (alreadyExisted) {
            container.invalidate(programCompletionProvider);
          }
          await container.read(programCompletionProvider.future);
        case 'academic_physical_exam':
          if (alreadyExisted) {
            container.invalidate(physicalExamProvider);
          }
          await container.read(physicalExamProvider.future);
        case 'academic_assessment':
          if (alreadyExisted) {
            container.invalidate(assessmentListProvider);
          }
          await container.read(assessmentListProvider.future);
        case 'campus_library_rooms':
          if (alreadyExisted) {
            container.invalidate(libraryRoomRecordsProvider);
          }
          await container.read(libraryRoomRecordsProvider.future);
        case 'campus_water':
          if (alreadyExisted) {
            container.invalidate(waterBrandsProvider);
          }
          await container.read(waterBrandsProvider.future);
        case 'campus_reserves':
          if (alreadyExisted) {
            container.invalidate(reservesSearchProvider);
          }
          await container.read(reservesSearchProvider.future);
      }
      // Core Riverpod controllers already listen to and notify ServiceDataSyncBus
      // internally (guarding against self-invalidation). Only emit a bus signal
      // here for peer services whose controllers do not self-notify on serviceId.
      if (_isNativePeerService) {
        ServiceDataSyncBus.instance.notifyUpdated(serviceId);
      }
      if (mounted && generation == _generation) {
        _seenRevision = ServiceDataSyncBus.instance.revisionOf(serviceId);
        _seenResetGeneration = ServiceDataSyncBus.instance.resetGeneration;
        if (interactive && !_failed && (_value == null || _value!.source != 'cache')) {
          setState(_markInteractiveRefreshSuccess);
        }
      }
    } on Object catch (error) {
      _coordinator.recordFailure(serviceId);
      if (mounted && generation == _generation) {
        final message = runtimeErrorMessage(error);
        final needsSecondFactor =
            (error is ThuKitFailure && error.code == 'interaction_required') ||
            requiresServiceSecondFactor(message);
        setState(() {
          _failed = true;
          _requiresSecondFactor = needsSecondFactor;
          _errorMessage = message;
          _justRefreshedAt = null;
        });
        if (interactive) {
          _showInteractiveFailureNotice(message);
        }
      }
    } finally {
      if (mounted && generation == _generation) {
        setState(() => _loading = false);
      }
    }
  }

  Future<void> _refreshDiscoverPeer(ProviderContainer container) async {
    if (_isRefreshing) return;
    final generation = _generation;
    final serviceId = widget.serviceId;
    setState(() {
      _loading = true;
      _failed = false;
      _requiresSecondFactor = false;
      _errorMessage = null;
    });
    try {
      final repo = container.read(extraServicesRepositoryProvider);
      final payload = await repo.fetchDiscoverLibLoansWithPolicy(
        policy: ExtraReadPolicy.refresh,
      );
      final loans = payload?.data ?? const <DiscoverLoanDto>[];
      final generatedAt =
          (payload?.metadata.observedAt ?? DateTime.now())
              .toUtc()
              .toIso8601String();
      final source = payload != null && payload.metadata.isFromCache
          ? 'cache'
          : 'live';
      final status = payload?.metadata.isStale == true ? 'stale' : 'ok';
      ServiceDataSyncBus.instance.notifyUpdated(serviceId);
      if (mounted && generation == _generation) {
        _seenRevision = ServiceDataSyncBus.instance.revisionOf(serviceId);
        _seenResetGeneration = ServiceDataSyncBus.instance.resetGeneration;
        setState(() {
          _value = buildDiscoverLoansGlanceData(
            loans,
            generatedAt: generatedAt,
            source: source,
            status: status,
          );
          if (source != 'cache') {
            _markInteractiveRefreshSuccess();
          }
        });
      }
    } on Object catch (error) {
      if (mounted && generation == _generation) {
        final message = runtimeErrorMessage(error);
        setState(() {
          _failed = true;
          _errorMessage = message;
          _justRefreshedAt = null;
        });
        _showInteractiveFailureNotice(message);
      }
    } finally {
      if (mounted && generation == _generation) {
        setState(() => _loading = false);
      }
    }
  }

  void _handleRefreshPressed() {
    if (!_visible || _isRefreshing) return;
    final container = _maybeContainer();
    if (container != null) {
      if (_shouldUseSharedProviderForRefresh(container)) {
        unawaited(_refreshViaSharedProvider(container));
        return;
      }
      if (widget.serviceId == 'extra_discover' ||
          widget.serviceId == 'extra_discover_library_account') {
        unawaited(_refreshDiscoverPeer(container));
        return;
      }
    }
    if (widget.refresh != null || widget.load != null) {
      unawaited(_load(interactive: true, forceRefresh: true));
      return;
    }
    // Never fabricate a fake 'live' success snapshot when no live loader exists.
  }

  ServiceRefreshCoordinator get _coordinator =>
      widget.refreshCoordinator ?? ServiceRefreshCoordinator.instance;

  bool get _visible =>
      mounted &&
      widget.enabled &&
      _foreground &&
      _tickerEnabled &&
      _routeCurrent;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _seenRevision = ServiceDataSyncBus.instance.revisionOf(widget.serviceId);
    _seenResetGeneration = ServiceDataSyncBus.instance.resetGeneration;
    ServiceDataSyncBus.instance.addListener(_onServiceDataSync);
    _foreground = !const {
      AppLifecycleState.paused,
      AppLifecycleState.hidden,
      AppLifecycleState.detached,
    }.contains(WidgetsBinding.instance.lifecycleState);
    _triggerPeek();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _tickerEnabled = TickerMode.valuesOf(context).enabled;
    _routeCurrent = ModalRoute.of(context)?.isCurrent ?? true;
    _tryAttachExistingSharedProvider();
    _visibilityChanged();
  }

  @override
  void didUpdateWidget(covariant ServiceGlancePreview oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.serviceId != widget.serviceId) {
      _generation++;
      _detachSharedProvider();
      _timer?.cancel();
      _stagedRefreshTimer?.cancel();
      _stagedRefreshTimer = null;
      _value = null;
      _loading = false;
      _failed = false;
      _requiresSecondFactor = false;
      _errorMessage = null;
      _needsLoad = true;
      _pendingForceRefresh = false;
      _peekSkeletonTimer?.cancel();
      _peekSkeletonTimer = null;
      _peekAttempted = false;
      _peekInFlight = false;
      _showPeekSkeleton = false;
      _liveRefreshAttempted = false;
      _peerAutoLoadAttempted = false;
      _seenRevision = ServiceDataSyncBus.instance.revisionOf(widget.serviceId);
      _seenResetGeneration = ServiceDataSyncBus.instance.resetGeneration;
      _nextRefresh = null;
      _tryAttachExistingSharedProvider();
      _triggerPeek();
    } else if (oldWidget.refreshKey != widget.refreshKey) {
      if (_failed && !_requiresSecondFactor) {
        // Give a transient non-2FA failure another chance without auto-retrying
        // a card blocked on interactive service-scoped 2FA.
        _stagedRefreshTimer?.cancel();
        _stagedRefreshTimer = null;
        _needsLoad = true;
        _pendingForceRefresh = false;
        _failed = false;
        _requiresSecondFactor = false;
      } else if (_value != null && !_failed) {
        final isExplicitManualRefresh = widget.refreshKey is int;
        final observedAt = parseCampusInstant(_value!.generatedAt);
        if (isExplicitManualRefresh || _shouldAutoRefreshCached(_value!, observedAt)) {
          // Explicit user refresh (or genuinely stale cache) performs a real
          // live refresh rather than bouncing PreferFreshCache into a spinner
          // that returns the exact same cached snapshot.
          _stagedRefreshTimer?.cancel();
          _stagedRefreshTimer = null;
          _needsLoad = true;
          _pendingForceRefresh = true;
          _failed = false;
          _requiresSecondFactor = false;
        }
      }
    } else if (oldWidget.peek == null &&
        widget.peek != null &&
        _value == null) {
      _peekAttempted = false;
      _triggerPeek();
    }
    _visibilityChanged();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (const {
      AppLifecycleState.paused,
      AppLifecycleState.hidden,
      AppLifecycleState.detached,
    }.contains(state)) {
      _foreground = false;
    } else if (state == AppLifecycleState.resumed) {
      _foreground = true;
    } else {
      return;
    }
    _visibilityChanged();
  }

  bool _isValueStale(ServiceGlanceData? value, DateTime? date) {
    if (value == null) return false;
    if (value.status == 'stale') return true;
    if (value.source == 'cache') {
      if (date == null) return true;
      final softTtl = _coordinator.specFor(widget.serviceId).softTtl;
      return DateTime.now().difference(date) >= softTtl;
    }
    return false;
  }

  /// Whether a cached card value should trigger an automatic background live
  /// refresh on startup / mount / re-peek.
  ///
  /// Strictly honors `widget.autoRefresh`, failure backoff, and
  /// `ServiceRefreshCoordinator.shouldAutoRefreshOnStartup` (which respects
  /// per-service `autoRefreshOnStartup` and `softTtl`), while still
  /// revalidating payloads explicitly marked `'stale'` by Rust.
  bool _shouldAutoRefreshCached(ServiceGlanceData value, DateTime? observedAt) {
    if (!widget.autoRefresh) return false;
    if (value.source != 'cache') return false;
    if (_coordinator.isInBackoff(widget.serviceId)) return false;
    if (value.status == 'stale') return true;
    return _coordinator.shouldAutoRefreshOnStartup(
      widget.serviceId,
      observedAt: observedAt,
    );
  }

  void _triggerPeek() {
    if (_peekAttempted || _value != null) return;
    if (widget.peek == null) {
      _peekAttempted = true;
      return;
    }
    _peekAttempted = true;
    _peekInFlight = true;
    _showPeekSkeleton = false;
    _peekSkeletonTimer?.cancel();
    final generation = _generation;
    _peekSkeletonTimer = Timer(const Duration(milliseconds: 80), () {
      _peekSkeletonTimer = null;
      if (mounted &&
          generation == _generation &&
          _peekInFlight &&
          _value == null &&
          !_failed) {
        setState(() => _showPeekSkeleton = true);
      }
    });
    unawaited(_runPeek(widget.peek, generation));
  }

  void _onServiceDataSync() {
    if (!mounted) return;
    final bus = ServiceDataSyncBus.instance;
    final currentRevision = bus.revisionOf(widget.serviceId);
    final currentResetGen = bus.resetGeneration;
    final didReset = currentResetGen != _seenResetGeneration;
    final revisionChanged = currentRevision != _seenRevision;
    if (!didReset && !revisionChanged) return;
    if (!_visible || _loading) return;
    if (_sharedSubscription == null && _hasSharedRiverpodProvider(widget.serviceId)) {
      _tryAttachExistingSharedProvider();
      if (_sharedSubscription != null) {
        _seenRevision = currentRevision;
        _seenResetGeneration = currentResetGen;
        return;
      }
    }
    if (_sharedSubscription != null) {
      _seenRevision = currentRevision;
      _seenResetGeneration = currentResetGen;
      return;
    }
    if (widget.peek == null) {
      _seenRevision = currentRevision;
      _seenResetGeneration = currentResetGen;
      if ((didReset && (_value != null || _failed)) ||
          (revisionChanged && _failed)) {
        _stagedRefreshTimer?.cancel();
        _stagedRefreshTimer = null;
        _timer?.cancel();
        setState(() {
          _value = null;
          _failed = false;
          _requiresSecondFactor = false;
          _errorMessage = null;
          _needsLoad = true;
          _pendingForceRefresh = false;
          _liveRefreshAttempted = false;
          _nextRefresh = null;
        });
        _prepare();
      }
      return;
    }
    _seenRevision = currentRevision;
    _seenResetGeneration = currentResetGen;
    unawaited(
      _repeekFromRustCache(
        _generation,
        clearIfNull: didReset || (revisionChanged && _failed),
      ),
    );
  }

  Future<void> _repeekFromRustCache(
    int generation, {
    bool clearIfNull = false,
  }) async {
    final peek = widget.peek;
    if (peek == null) return;
    try {
      final cached = await peek(widget.serviceId);
      if (!mounted || generation != _generation) return;
      if (cached == null) {
        if (clearIfNull && (_value != null || _failed)) {
          _stagedRefreshTimer?.cancel();
          _stagedRefreshTimer = null;
          _timer?.cancel();
          setState(() {
            _value = null;
            _failed = false;
            _requiresSecondFactor = false;
            _errorMessage = null;
            _needsLoad = true;
            _pendingForceRefresh = false;
            _liveRefreshAttempted = false;
            _nextRefresh = null;
          });
          if (_visible && !_loading) {
            _prepare();
          }
        } else if (_value == null && !_failed && !_loading) {
          _needsLoad = true;
          if (_visible && widget.enabled) {
            _prepare();
          }
        }
        return;
      }
      final observedAt = parseCampusInstant(cached.generatedAt);
      final shouldRefresh = _shouldAutoRefreshCached(cached, observedAt);
      _stagedRefreshTimer?.cancel();
      _stagedRefreshTimer = null;
      setState(() {
        _value = cached;
        _failed = false;
        _requiresSecondFactor = false;
        _errorMessage = null;
        _needsLoad = shouldRefresh;
        _pendingForceRefresh = shouldRefresh;
        if (!shouldRefresh) {
          if (widget.autoRefresh) {
            _liveRefreshAttempted = true;
          }
          _nextRefresh = DateTime.now().add(widget.refreshInterval);
        }
      });
      if (!shouldRefresh) {
        if (_visible && !_loading && !_failed) {
          _armRefresh();
        }
      } else if (_visible && !_loading && !_failed && !_liveRefreshAttempted) {
        _scheduleStagedLiveRefresh(generation);
      }
    } on Object {
      // Best-effort re-peek from Rust cache never marks the card as failed.
    }
  }

  void _scheduleStagedLiveRefresh(int generation) {
    if (!_visible || _loading || _failed) return;
    _stagedRefreshTimer?.cancel();
    _needsLoad = false;
    _pendingForceRefresh = false;
    final delay = _coordinator.startupDelayFor(widget.serviceId);
    _stagedRefreshTimer = Timer(delay, () {
      _stagedRefreshTimer = null;
      if (!mounted ||
          generation != _generation ||
          !_visible ||
          _loading ||
          _failed) {
        return;
      }
      unawaited(_load(forceRefresh: true));
    });
  }

  Future<void> _runPeek(
    Future<ServiceGlanceData?> Function(String)? peek,
    int generation,
  ) async {
    try {
      ServiceGlanceData? cached;
      if (peek != null) {
        try {
          cached = await peek(widget.serviceId);
        } on Object {
          cached = null;
        }
      }
      if (!mounted || generation != _generation || cached == null) return;
      if (_value == null) {
        final observedAt = parseCampusInstant(cached.generatedAt);
        final shouldRefresh = _shouldAutoRefreshCached(cached, observedAt);
        setState(() {
          _value = cached;
          _needsLoad = shouldRefresh;
          _pendingForceRefresh = shouldRefresh;
          if (!shouldRefresh) {
            if (widget.autoRefresh) {
              _liveRefreshAttempted = true;
            }
            _nextRefresh = DateTime.now().add(widget.refreshInterval);
          }
        });
        if (!shouldRefresh) {
          if (_visible && !_loading && !_failed) {
            _armRefresh();
          }
          return;
        }
        if (_visible && !_loading && !_failed && !_liveRefreshAttempted) {
          _scheduleStagedLiveRefresh(generation);
        }
      }
    } on Object {
      // Cache peek is strictly best-effort and never marks the card as failed.
    } finally {
      if (generation == _generation) {
        _peekSkeletonTimer?.cancel();
        _peekSkeletonTimer = null;
        _peekInFlight = false;
        _showPeekSkeleton = false;
        if (mounted && _value == null && _visible && !_loading && !_failed) {
          _prepare();
        }
      }
    }
  }

  void _visibilityChanged() {
    final visible = _visible;
    var repeeked = false;
    if (visible && !_wasVisible) {
      _triggerPeek();
      final bus = ServiceDataSyncBus.instance;
      final currentRevision = bus.revisionOf(widget.serviceId);
      final currentResetGen = bus.resetGeneration;
      final didReset = currentResetGen != _seenResetGeneration;
      if (didReset || currentRevision != _seenRevision) {
        final revisionChanged = currentRevision != _seenRevision;
        if (!_loading && widget.peek != null) {
          _seenRevision = currentRevision;
          _seenResetGeneration = currentResetGen;
          _stagedRefreshTimer?.cancel();
          _stagedRefreshTimer = null;
          _needsLoad = false;
          _pendingForceRefresh = false;
          repeeked = true;
          unawaited(
            _repeekFromRustCache(
              _generation,
              clearIfNull: didReset || (revisionChanged && _failed),
            ),
          );
        } else if (widget.peek == null) {
          _seenRevision = currentRevision;
          _seenResetGeneration = currentResetGen;
          if ((didReset && (_value != null || _failed)) ||
              (revisionChanged && _failed)) {
            _stagedRefreshTimer?.cancel();
            _stagedRefreshTimer = null;
            _timer?.cancel();
            setState(() {
              _value = null;
              _failed = false;
              _requiresSecondFactor = false;
              _errorMessage = null;
              _needsLoad = true;
              _pendingForceRefresh = false;
              _liveRefreshAttempted = false;
              _nextRefresh = null;
            });
          }
        }
      }
    }
    _wasVisible = visible;
    if (!visible) {
      _timer?.cancel();
      _stagedRefreshTimer?.cancel();
      _stagedRefreshTimer = null;
      return;
    }
    if (repeeked) return;
    if (_value?.source == 'cache' &&
        !_liveRefreshAttempted &&
        !_failed &&
        !_loading) {
      final observedAt = parseCampusInstant(_value!.generatedAt);
      if (_shouldAutoRefreshCached(_value!, observedAt)) {
        _scheduleStagedLiveRefresh(_generation);
        return;
      }
      _liveRefreshAttempted = true;
      _needsLoad = false;
      _pendingForceRefresh = false;
      _nextRefresh ??= DateTime.now().add(widget.refreshInterval);
    } else if (widget.autoRefresh &&
        !_failed &&
        _nextRefresh != null &&
        !DateTime.now().isBefore(_nextRefresh!)) {
      _needsLoad = true;
      _pendingForceRefresh = false;
    }
    _prepare();
  }

  void _prepare() {
    if (_isNativePeerService) {
      if (!widget.enabled ||
          !widget.autoRefresh ||
          !widget.useSharedProvider ||
          !_visible ||
          _isRefreshing ||
          _failed ||
          _peerAutoLoadAttempted ||
          _value != null) {
        return;
      }
      final container = _maybeContainer();
      if (container == null) return;
      final canAutoLoadShared = _hasSharedRiverpodProvider(widget.serviceId);
      final canAutoLoadDiscover =
          widget.serviceId == 'extra_discover' ||
          widget.serviceId == 'extra_discover_library_account';
      if (!canAutoLoadShared && !canAutoLoadDiscover) return;
      _peerAutoLoadAttempted = true;
      _stagedRefreshTimer?.cancel();
      final delay = _coordinator.startupDelayFor(widget.serviceId);
      final generation = _generation;
      _stagedRefreshTimer = Timer(delay, () {
        _stagedRefreshTimer = null;
        if (!mounted ||
            generation != _generation ||
            !_visible ||
            _isRefreshing ||
            _failed) {
          return;
        }
        final currentContainer = _maybeContainer();
        if (currentContainer == null) return;
        if (canAutoLoadShared) {
          unawaited(
            _refreshViaSharedProvider(currentContainer, interactive: false),
          );
        } else {
          unawaited(_refreshDiscoverPeer(currentContainer));
        }
      });
      return;
    }
    if (_sharedSubscription != null || widget.load == null) {
      return;
    }
    if (!_visible || _loading || _scheduled || _failed || _peekInFlight) return;
    if (!_needsLoad) {
      _armRefresh();
      return;
    }
    _scheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _scheduled = false;
      // Visibility must be checked at actual dispatch, not only at scheduling.
      if (!_visible || _loading || !_needsLoad || _failed) return;
      final forceRefresh = _pendingForceRefresh;
      _pendingForceRefresh = false;
      unawaited(_load(forceRefresh: forceRefresh));
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  void _armRefresh() {
    _timer?.cancel();
    if (!_visible ||
        !widget.autoRefresh ||
        _failed ||
        _loading ||
        _nextRefresh == null) {
      return;
    }
    final delay = _nextRefresh!.difference(DateTime.now());
    _timer = Timer(delay.isNegative ? Duration.zero : delay, () {
      if (!mounted || !_visible || _loading || _failed) return;
      if (_value != null) {
        final observedAt = parseCampusInstant(_value!.generatedAt);
        if (!_coordinator.shouldAutoRefresh(
              widget.serviceId,
              observedAt: observedAt,
            )) {
          _nextRefresh = DateTime.now().add(widget.refreshInterval);
          _armRefresh();
          return;
        }
        _needsLoad = true;
        _pendingForceRefresh = true;
      } else {
        _needsLoad = true;
        _pendingForceRefresh = false;
      }
      _prepare();
    });
  }

  Future<void> _load({
    bool interactive = false,
    bool forceRefresh = false,
  }) async {
    if (!_visible || _loading) return;
    // Structural anti-bounce invariant: once a card already holds a valid
    // cached value, a passive non-forced load must NEVER enter `_loading = true`
    // just to call PreferFreshCache and bounce back the exact same cache.
    if (!forceRefresh && !interactive && _value != null && !_failed) {
      final observedAt = parseCampusInstant(_value!.generatedAt);
      if (!_shouldAutoRefreshCached(_value!, observedAt)) {
        _needsLoad = false;
        _nextRefresh ??= DateTime.now().add(widget.refreshInterval);
        _armRefresh();
        return;
      }
      forceRefresh = true;
    }
    final generation = _generation;
    _timer?.cancel();
    _stagedRefreshTimer?.cancel();
    _stagedRefreshTimer = null;
    if (interactive) {
      _coordinator.clearBackoff(widget.serviceId);
    }
    if (forceRefresh || interactive) {
      _liveRefreshAttempted = true;
    }
    var scheduleStagedRefresh = false;
    setState(() {
      _loading = true;
      _failed = false;
      _requiresSecondFactor = false;
      _needsLoad = false;
    });
    final loader = (forceRefresh || interactive)
        ? (widget.refresh ?? widget.load)
        : widget.load;
    if (loader == null) {
      if (mounted && generation == _generation) {
        setState(() => _loading = false);
      }
      return;
    }
    try {
      final result = await loader(widget.serviceId);
      if (forceRefresh || interactive || result.source != 'cache') {
        _coordinator.recordSuccess(
          widget.serviceId,
          at: parseCampusInstant(result.generatedAt),
        );
      }
      if (mounted && generation == _generation) {
        _seenRevision = ServiceDataSyncBus.instance.revisionOf(
          widget.serviceId,
        );
        _seenResetGeneration = ServiceDataSyncBus.instance.resetGeneration;
        setState(() {
          _value = result;
          _failed = false;
          _errorMessage = null;
          _requiresSecondFactor = false;
          _nextRefresh = DateTime.now().add(widget.refreshInterval);
          if (interactive && result.source != 'cache') {
            _markInteractiveRefreshSuccess();
          }
        });
        if (!forceRefresh &&
            !interactive &&
            result.source == 'cache' &&
            widget.refresh != null &&
            !_liveRefreshAttempted) {
          final observedAt = parseCampusInstant(result.generatedAt);
          if (_shouldAutoRefreshCached(result, observedAt)) {
            scheduleStagedRefresh = true;
          } else {
            _liveRefreshAttempted = true;
          }
        }
      }
    } on Object catch (error) {
      _coordinator.recordFailure(widget.serviceId);
      if (mounted && generation == _generation) {
        final message = runtimeErrorMessage(error);
        final needsSecondFactor =
            (error is ThuKitFailure && error.code == 'interaction_required') ||
            requiresServiceSecondFactor(message);
        setState(() {
          _failed = true;
          _requiresSecondFactor = needsSecondFactor;
          _errorMessage = message;
          _justRefreshedAt = null;
        });
        if (interactive) {
          _showInteractiveFailureNotice(message);
        }
      }
    } finally {
      if (mounted && generation == _generation) {
        setState(() => _loading = false);
        if (scheduleStagedRefresh) {
          _scheduleStagedLiveRefresh(generation);
        } else {
          _prepare();
        }
      }
    }
  }

  @override
  void dispose() {
    _generation++;
    _detachSharedProvider();
    _timer?.cancel();
    _stagedRefreshTimer?.cancel();
    _stagedRefreshTimer = null;
    _peekSkeletonTimer?.cancel();
    _peekSkeletonTimer = null;
    _feedbackTimer?.cancel();
    _feedbackTimer = null;
    ServiceDataSyncBus.instance.removeListener(_onServiceDataSync);
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  String _compactStatusText(
    ServiceGlanceData? value,
    DateTime? date, {
    required bool isStale,
  }) {
    final relativeAge = date == null ? '' : formatRelativeCacheAge(date);
    if (_isRefreshing && value == null) {
      return isStale ? '过期同步' : '同步中';
    }
    if (_failed) {
      return '刷新失败';
    }
    if (value == null) return '';
    if (value.source == 'passive') return '待刷新';
    if (isStale) {
      return relativeAge.isNotEmpty ? '过期 $relativeAge' : '已过期';
    }
    final shortSource = switch (value.source) {
      'live' => '在线',
      'cache' => '缓存',
      _ => '',
    };
    if (shortSource.isNotEmpty && relativeAge.isNotEmpty) {
      return '$shortSource $relativeAge';
    }
    if (shortSource.isNotEmpty) return shortSource;
    return relativeAge;
  }

  Widget? _buildRefreshButton(BuildContext context, ServiceGlanceData? value) {
    if (!widget.enabled ||
        (value == null && !_isRefreshing && !_failed && !_isNativePeerService)) {
      return null;
    }
    final scheme = Theme.of(context).colorScheme;
    final refreshing = _isRefreshing;
    return SizedBox.square(
      dimension: 26,
      child: IconButton(
        tooltip: _failed && value == null ? '重试' : '刷新概况',
        onPressed: !_visible || refreshing ? null : _handleRefreshPressed,
        padding: EdgeInsets.zero,
        visualDensity: VisualDensity.compact,
        constraints: const BoxConstraints.tightFor(width: 26, height: 26),
        splashRadius: 13,
        style: IconButton.styleFrom(
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          padding: EdgeInsets.zero,
          minimumSize: const Size.square(26),
          maximumSize: const Size.square(26),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(7),
          ),
        ),
        icon: refreshing
            ? Semantics(
                key: const ValueKey('glance-refresh-loading'),
                label: '正在刷新概况',
                child: RepaintBoundary(
                  child: SizedBox(
                    width: 14,
                    height: 14,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      value: ThudoMotion.shouldAnimateLoop(context)
                          ? null
                          : 0.72,
                    ),
                  ),
                ),
              )
            : _justRefreshedAt != null && !_failed
            ? Icon(
                Icons.check_rounded,
                key: const ValueKey('glance-refresh-icon'),
                size: 15,
                color: ThudoThemeExtension.of(context).success,
              )
            : Icon(
                Icons.refresh_rounded,
                key: const ValueKey('glance-refresh-icon'),
                size: 15,
                color: scheme.onSurfaceVariant,
              ),
      ),
    );
  }

  Widget? _buildHeaderStatusPill({
    required BuildContext context,
    required ServiceGlanceData? value,
    required DateTime? date,
    required bool isStale,
    required Color accent,
    required String metadata,
  }) {
    final statusText = _compactStatusText(value, date, isStale: isStale);
    if (statusText.isEmpty) return null;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final tokens = ThudoThemeExtension.of(context);
    final showRedAlert = _failed || isStale;
    final showLoadingPill = _isRefreshing && value == null;
    final showSuccess = !_failed && !_isRefreshing && _justRefreshedAt != null;
    final dotColor = showRedAlert
        ? tokens.danger
        : showLoadingPill
        ? accent
        : (showSuccess || value?.source == 'live')
        ? tokens.success
        : scheme.onSurfaceVariant.withValues(alpha: 0.6);
    final textColor = showRedAlert
        ? tokens.danger
        : showLoadingPill
        ? accent
        : showSuccess
        ? tokens.success
        : scheme.onSurfaceVariant;
    final tooltipMessage = metadata.isNotEmpty
        ? metadata
        : (_failed && value == null ? (_errorMessage ?? '概况读取失败') : statusText);

    return Tooltip(
      message: tooltipMessage,
      triggerMode: TooltipTriggerMode.tap,
      waitDuration: const Duration(milliseconds: 300),
      child: ThudoCardHeaderStatusPill(
        label: statusText,
        dotColor: dotColor,
        textColor: textColor,
        isStale: showRedAlert,
        pulsing: showLoadingPill,
      ),
    );
  }

  void _syncCardWarning(ServiceCardHeaderContext? header, bool isWarning) {
    final notifier = header?.warningNotifier;
    if (notifier == null || notifier.value == isWarning) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && notifier.value != isWarning) {
        notifier.value = isWarning;
      }
    });
  }

  void _handleVerifySecondFactorTap() {
    final customHandler = widget.onVerifySecondFactor;
    if (customHandler != null) {
      unawaited(customHandler(widget.serviceId));
      return;
    }
    try {
      final container = ProviderScope.containerOf(context, listen: false);
      unawaited(
        container
            .read(campusAuthProvider.notifier)
            .ensureServiceSessionOrPrompt(widget.serviceId),
      );
    } on Object {
      // Standalone widget tests without a ProviderScope.
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final cardHeader = ServiceCardHeaderContext.maybeOf(context);
    final rawValue = _value ?? (_isNativePeerService && !_failed ? _passiveNativePeerGlance(widget.serviceId) : null);
    final value = rawValue == null
        ? null
        : (widget.serviceId == 'usereg'
              ? normalizeUseregGlanceData(rawValue)
              : rawValue);
    final date = value == null ? null : parseCampusInstant(value.generatedAt);
    final accent = widget.accent ?? cardHeader?.accent ?? scheme.primary;
    final sourceLabel = switch (value?.source) {
      null => null,
      'cache' => '本地缓存',
      'live' => '在线数据',
      'passive' => '按需加载',
      _ => '来源待确认',
    };
    final statusLabel = switch (value?.status) {
      'stale' => ' · 可能已变化',
      'partial' => ' · 部分数据',
      _ => '',
    };
    final provenance = value == null || sourceLabel == null
        ? null
        : '$sourceLabel$statusLabel';
    final metadata = [
      ?provenance,
      if (date != null) '${formatRelativeCacheAge(date)} 更新',
      if (_failed) '更新失败${value == null ? '' : '，当前显示上次结果'}',
    ].join(' · ');

    final spec = value?.visualSpec;
    final isLowBalance =
        value != null &&
        (value.headline.contains('余额偏低') ||
            value.headline.contains('电费偏低') ||
            value.detail.contains('余额偏低') ||
            value.detail.contains('电费偏低') ||
            (spec is GlanceThresholdBarSpec && spec.isWarning) ||
            (spec is GlanceSparklineSpec && spec.isWarning));

    _syncCardWarning(cardHeader, isLowBalance);

    Widget buildBody() {
      if (value == null && !_failed) {
        if (!widget.enabled && !_loading) {
          return Text(
            widget.disabledMessage,
            key: ValueKey('glance-disabled-${widget.disabledMessage}'),
            style: theme.textTheme.bodySmall,
          );
        }
        if (_peekInFlight && !_loading && !_showPeekSkeleton) {
          return SizedBox(height: (cardHeader?.compact ?? false) ? 32 : 48);
        }
        return Semantics(
          key: const ValueKey('glance-loading'),
          container: true,
          liveRegion: true,
          label: '正在读取概况',
          child: ThudoGlanceCardSkeleton(compact: cardHeader?.compact ?? false),
        );
      }
      if (_failed && value == null) {
        final needsSecondFactor =
            _requiresSecondFactor ||
            (_errorMessage != null &&
                requiresServiceSecondFactor(_errorMessage!));
        if (needsSecondFactor) {
          return InkWell(
            key: ValueKey('glance-verify-${widget.serviceId}'),
            borderRadius: BorderRadius.circular(8),
            onTap: _handleVerifySecondFactorTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 2),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.verified_user_outlined,
                    size: 14,
                    color: accent,
                  ),
                  const SizedBox(width: 5),
                  Flexible(
                    child: Text(
                      '需要二次验证',
                      key: const ValueKey('glance-error-需要二次验证'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: accent,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  const SizedBox(width: 4),
                  Text(
                    '去验证',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: accent,
                      fontWeight: FontWeight.w600,
                      decoration: TextDecoration.underline,
                      decorationColor: accent,
                    ),
                  ),
                ],
              ),
            ),
          );
        }
        final errorLabel = widget.serviceId == 'tunet'
            ? '无法确认本机网络'
            : '概况读取失败';
        return Text(
          errorLabel,
          key: ValueKey('glance-error-$errorLabel'),
          style: theme.textTheme.bodySmall,
        );
      }

      final detailText =
          widget.serviceId == 'thos' && value!.detail.trim() == '办事大厅'
          ? '网上服务大厅'
          : value!.detail.trim();

      return _GlanceVisualBody(
        key: const ValueKey('glance-data'),
        serviceId: widget.serviceId,
        headline: value.headline,
        detail: detailText,
        visualSpec: spec,
        isWarning: isLowBalance,
        accent: accent,
      );
    }

    final animatedBody = ThudoAnimatedSwitcher(
      duration: ThudoMotion.normal,
      alignment: Alignment.topLeft,
      child: buildBody(),
    );

    final isStale = _isValueStale(value, date);
    final enrichedMetadata = isStale && !metadata.contains('过期') && !metadata.contains('变化')
        ? [if (metadata.isNotEmpty) metadata, '缓存已过期，等待刷新'].join(' · ')
        : metadata;
    final refreshButton = _buildRefreshButton(context, value);
    final statusPill = _buildHeaderStatusPill(
      context: context,
      value: value,
      date: date,
      isStale: isStale,
      accent: accent,
      metadata: enrichedMetadata,
    );
    final headerTools = (statusPill != null || refreshButton != null)
        ? ThudoCardHeaderTools(
            status: statusPill,
            refresh: refreshButton,
          )
        : null;

    if (cardHeader != null) {
      return LayoutBuilder(
        builder: (context, constraints) {
          final narrowCard =
              constraints.hasBoundedWidth && constraints.maxWidth < 210;
          if (narrowCard) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Container(
                      width: 24,
                      height: 24,
                      decoration: BoxDecoration(
                        color: cardHeader.accent.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(7),
                      ),
                      alignment: Alignment.center,
                      child: Icon(
                        cardHeader.icon,
                        color: cardHeader.accent,
                        size: 14,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        cardHeader.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    if (refreshButton != null) ...[
                      const SizedBox(width: 4),
                      refreshButton,
                    ],
                  ],
                ),
                const SizedBox(height: 8),
                animatedBody,
                if (statusPill != null) ...[
                  const SizedBox(height: 8),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: statusPill,
                    ),
                  ),
                ],
              ],
            );
          }

          final maxToolsWidth = constraints.hasBoundedWidth
              ? (constraints.maxWidth - 42).clamp(0.0, double.infinity)
              : double.infinity;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Container(
                    width: 28,
                    height: 28,
                    decoration: BoxDecoration(
                      color: cardHeader.accent.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    alignment: Alignment.center,
                    child: Icon(
                      cardHeader.icon,
                      color: cardHeader.accent,
                      size: 16,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      cardHeader.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: cardHeader.compact
                          ? theme.textTheme.titleSmall
                          : theme.textTheme.titleMedium,
                    ),
                  ),
                  if (headerTools != null) ...[
                    const SizedBox(width: 6),
                    ConstrainedBox(
                      constraints: BoxConstraints(maxWidth: maxToolsWidth),
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerRight,
                        child: headerTools,
                      ),
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 10),
              animatedBody,
            ],
          );
        },
      );
    }

    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (headerTools != null) ...[
            Align(alignment: Alignment.centerRight, child: headerTools),
            const SizedBox(height: 6),
          ],
          animatedBody,
        ],
      ),
    );
  }
}

class _GlanceVisualBody extends StatelessWidget {
  const _GlanceVisualBody({
    super.key,
    required this.serviceId,
    required this.headline,
    required this.detail,
    required this.visualSpec,
    required this.isWarning,
    required this.accent,
  });

  final String serviceId;
  final String headline;
  final String detail;
  final GlanceVisualSpec? visualSpec;
  final bool isWarning;
  final Color accent;

  TextStyle _headlineStyle(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final isBalanceService = const {
      'campus_card',
      'electricity',
    }.contains(serviceId);
    final isMetricCountService = const {
      'laundry',
      'library',
      'extra_library_traffic',
      'extra_cloud',
      'classroom',
      'learn',
      'thos',
      'tunet',
      'usereg',
      'registrar',
      'grades',
      'exams',
      'sports_my_records',
      'sports_availability',
      'finance_graduate_income',
      'finance_bank_ledger',
      'finance_invoices',
      'academic_program',
      'academic_physical_exam',
      'academic_assessment',
      'campus_mail',
      'campus_water',
    }.contains(serviceId);
    if (isBalanceService) {
      return (theme.textTheme.titleLarge ?? const TextStyle()).copyWith(
        fontSize: 19,
        fontWeight: FontWeight.w800,
        height: 1.18,
        color: isWarning ? scheme.error : null,
        fontFeatures: const [FontFeature.tabularFigures()],
      );
    }
    if (isMetricCountService) {
      return (theme.textTheme.titleMedium ?? const TextStyle()).copyWith(
        fontSize: 16.5,
        fontWeight: FontWeight.w700,
        height: 1.22,
        color: isWarning ? scheme.error : null,
        fontFeatures: const [FontFeature.tabularFigures()],
      );
    }
    return (theme.textTheme.titleMedium ?? const TextStyle()).copyWith(
      fontWeight: FontWeight.w700,
      height: 1.25,
      color: isWarning ? scheme.error : null,
      fontFeatures: const [FontFeature.tabularFigures()],
    );
  }

  Widget _buildHeadlineRow(BuildContext context, {Widget? trailing}) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Expanded(
          child: Text(
            headline,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: _headlineStyle(context),
          ),
        ),
        if (isWarning) ...[
          const SizedBox(width: 6),
          const ThudoStatusPill(
            label: '预警',
            tone: ThudoStatusTone.danger,
            compact: true,
          ),
        ] else if (trailing != null) ...[
          const SizedBox(width: 6),
          trailing,
        ],
      ],
    );
  }

  Widget _buildDetailText(BuildContext context, {int maxLines = 2}) {
    if (detail.isEmpty) return const SizedBox.shrink();
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Text(
      detail,
      maxLines: maxLines,
      overflow: TextOverflow.ellipsis,
      style: theme.textTheme.bodySmall?.copyWith(
        color: isWarning
            ? scheme.error.withValues(alpha: 0.85)
            : scheme.onSurfaceVariant,
      ),
    );
  }

  Color _toneColor(BuildContext context, String? tone) {
    final scheme = Theme.of(context).colorScheme;
    final tokens = ThudoThemeExtension.of(context);
    return switch (tone) {
      'success' => tokens.success,
      'warning' => tokens.warning,
      'danger' => tokens.danger,
      'info' => tokens.info,
      'primary' => scheme.primary,
      'neutral' => scheme.onSurfaceVariant,
      _ => accent,
    };
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final tokens = ThudoThemeExtension.of(context);

    switch (visualSpec) {
      case final GlanceSparklineSpec spec:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildHeadlineRow(context),
            const SizedBox(height: 6),
            SizedBox(
              width: double.infinity,
              child: ThudoMiniSparkline(
                values: spec.points,
                lineColor: spec.isWarning ? scheme.error : accent,
                width: double.infinity,
                height: 28,
                thresholdValue: spec.warningThreshold,
                thresholdColor: scheme.error.withValues(alpha: 0.55),
              ),
            ),
            if (detail.isNotEmpty) ...[
              const SizedBox(height: 4),
              _buildDetailText(context, maxLines: 1),
            ],
          ],
        );

      case final GlanceThresholdBarSpec spec:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildHeadlineRow(context),
            const SizedBox(height: 7),
            _GlanceThresholdGauge(spec: spec, accent: accent),
            if (detail.isNotEmpty) ...[
              const SizedBox(height: 5),
              _buildDetailText(context, maxLines: 1),
            ],
          ],
        );

      case final GlanceDonutSpec spec:
        final ringColor = _toneColor(context, spec.tone);
        return Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            ThudoProgressRing(
              value: spec.ratio,
              size: 46,
              strokeWidth: 4.5,
              activeColor: ringColor,
              centerText: spec.centerLabel,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    headline,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: _headlineStyle(context),
                  ),
                  if (detail.isNotEmpty) ...[
                    const SizedBox(height: 3),
                    _buildDetailText(context, maxLines: 2),
                  ],
                ],
              ),
            ),
          ],
        );

      case final GlanceMultiBarSpec spec:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildHeadlineRow(
              context,
              trailing: spec.badgeText != null && spec.badgeText!.isNotEmpty
                  ? ThudoStatusPill(
                      label: spec.badgeText!,
                      tone: ThudoStatusTone.info,
                      compact: true,
                    )
                  : null,
            ),
            const SizedBox(height: 7),
            for (var i = 0; i < spec.items.length; i++) ...[
              if (i > 0) const SizedBox(height: 4),
              _GlanceMultiBarRow(item: spec.items[i], accent: accent),
            ],
          ],
        );

      case final GlanceDotMatrixSpec spec:
        final colors = spec.states
            .map(
              (s) => switch (s) {
                'idle' => tokens.success,
                'working' => tokens.warning,
                'error' => tokens.danger,
                _ => scheme.outlineVariant,
              },
            )
            .toList(growable: false);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildHeadlineRow(
              context,
              trailing: spec.legendText != null && spec.legendText!.isNotEmpty
                  ? ThudoStatusPill(
                      label: spec.legendText!,
                      tone: ThudoStatusTone.neutral,
                      compact: true,
                    )
                  : null,
            ),
            const SizedBox(height: 7),
            ThudoDotMatrix(
              dotColors: colors,
              dotSize: 7.5,
              spacing: 3.5,
              maxPerRow: 12,
            ),
            if (detail.isNotEmpty) ...[
              const SizedBox(height: 5),
              _buildDetailText(context, maxLines: 1),
            ],
          ],
        );

      case final GlanceArcGaugeSpec spec:
        final ratio = spec.maxValue > 0
            ? (spec.value / spec.maxValue).clamp(0.0, 1.0)
            : 0.0;
        return Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            SizedBox(
              width: 54,
              height: 36,
              child: ClipRect(
                child: OverflowBox(
                  maxHeight: 54,
                  alignment: Alignment.topCenter,
                  child: ThudoArcGauge(
                    value: ratio,
                    size: 54,
                    strokeWidth: 5,
                    startAngle: math.pi,
                    sweepAngle: math.pi,
                    activeColor: accent,
                    center: Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: Text(
                        spec.centerText,
                        style: theme.textTheme.labelMedium?.copyWith(
                          fontWeight: FontWeight.w800,
                          color: scheme.onSurface,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    headline,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: _headlineStyle(context),
                  ),
                  const SizedBox(height: 3),
                  if (spec.chipText != null && spec.chipText!.isNotEmpty)
                    ThudoStatusPill(
                      label: spec.chipText!,
                      tone: spec.chipWarning
                          ? ThudoStatusTone.warning
                          : ThudoStatusTone.info,
                      compact: true,
                    )
                  else
                    _buildDetailText(context, maxLines: 1),
                ],
              ),
            ),
          ],
        );

      case final GlanceCourseDotsSpec spec:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildHeadlineRow(context),
            const SizedBox(height: 7),
            Row(
              children: [
                for (var i = 0; i < spec.courseKeys.length; i++) ...[
                  if (i > 0) const SizedBox(width: 5),
                  Container(
                    width: 8.5,
                    height: 8.5,
                    decoration: BoxDecoration(
                      color: courseAccentColor(
                        title: spec.courseKeys[i],
                        brightness: theme.brightness,
                      ),
                      shape: BoxShape.circle,
                    ),
                  ),
                ],
                if (spec.extraCount > 0) ...[
                  const SizedBox(width: 5),
                  Text(
                    '+${spec.extraCount}',
                    style: theme.textTheme.labelSmall?.copyWith(
                      fontSize: 10.5,
                      color: scheme.onSurfaceVariant,
                      fontWeight: FontWeight.w600,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ],
              ],
            ),
            if (detail.isNotEmpty) ...[
              const SizedBox(height: 5),
              _buildDetailText(context, maxLines: 1),
            ],
          ],
        );

      case final GlancePulseSpec spec:
        final pulseColor = spec.online ? tokens.success : scheme.error;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                ThudoPulseDot(
                  color: pulseColor,
                  size: 8,
                  animate: spec.online,
                ),
                const SizedBox(width: 7),
                Expanded(
                  child: Text(
                    headline,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: _headlineStyle(context),
                  ),
                ),
                const SizedBox(width: 6),
                ThudoStatusPill(
                  label: spec.statusLabel,
                  tone: spec.online
                      ? ThudoStatusTone.success
                      : ThudoStatusTone.danger,
                  compact: true,
                ),
              ],
            ),
            if (detail.isNotEmpty) ...[
              const SizedBox(height: 5),
              _buildDetailText(context, maxLines: 2),
            ],
          ],
        );

      case final GlanceEventBadgeSpec spec:
        final isCleared = spec.chipLabel == '全部已清';
        final isThosWarn = serviceId == 'thos' && !isCleared && !spec.highlight;
        final badgeAccent = isCleared
            ? tokens.success
            : spec.highlight
            ? (serviceId == 'thos' ? tokens.danger : accent)
            : isThosWarn
            ? tokens.warning
            : accent;
        final chipTone = isCleared
            ? ThudoStatusTone.success
            : spec.highlight
            ? (serviceId == 'thos'
                  ? ThudoStatusTone.danger
                  : ThudoStatusTone.primary)
            : isThosWarn
            ? ThudoStatusTone.warning
            : ThudoStatusTone.neutral;
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ThudoTearOffDateBadge(
              topLabel: spec.topLabel,
              dayText: spec.mainLabel,
              accentColor: badgeAccent,
              width: 46,
              compact: true,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    headline,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: _headlineStyle(context),
                  ),
                  if (spec.chipLabel != null && spec.chipLabel!.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    ThudoStatusPill(
                      label: spec.chipLabel!,
                      tone: chipTone,
                      compact: true,
                    ),
                  ] else if (detail.isNotEmpty) ...[
                    const SizedBox(height: 3),
                    _buildDetailText(context, maxLines: 1),
                  ],
                ],
              ),
            ),
          ],
        );

      case final GlanceChipsSpec spec:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildHeadlineRow(
              context,
              trailing: spec.headerChip != null && spec.headerChip!.isNotEmpty
                  ? ThudoStatusPill(
                      label: spec.headerChip!,
                      tone: ThudoStatusTone.primary,
                      compact: true,
                    )
                  : null,
            ),
            const SizedBox(height: 6),
            Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 5,
              runSpacing: 4,
              children: [
                for (final chip in spec.chips)
                  ThudoStatusPill(
                    label: chip,
                    tone: ThudoStatusTone.neutral,
                    compact: true,
                  ),
              ],
            ),
          ],
        );

      case null:
        final microBar = _resolveGlanceMicroBar(
          serviceId: serviceId,
          headline: headline,
          detail: detail,
          isLowBalance: isWarning,
          accent: accent,
          scheme: scheme,
        );
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildHeadlineRow(context),
            if (microBar != null) ...[
              const SizedBox(height: 6),
              _GlanceMicroBar(
                ratio: microBar.ratio,
                color: microBar.color,
                trackColor: scheme.surfaceContainerHighest.withValues(
                  alpha: 0.75,
                ),
              ),
            ],
            if (detail.isNotEmpty) ...[
              const SizedBox(height: 4),
              _buildDetailText(context),
            ],
          ],
        );
    }
  }
}

class _GlanceThresholdGauge extends StatelessWidget {
  const _GlanceThresholdGauge({required this.spec, required this.accent});

  final GlanceThresholdBarSpec spec;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final tokens = ThudoThemeExtension.of(context);
    final maxVal = spec.maxValue <= 0 ? 100.0 : spec.maxValue;
    final ratio = (spec.value / maxVal).clamp(0.04, 1.0);
    final tickRatio = (spec.warningThreshold / maxVal).clamp(0.05, 0.95);
    final Color fillColor;
    if (spec.isWarning || spec.value < spec.warningThreshold) {
      fillColor = tokens.danger;
    } else if (spec.cautionThreshold != null &&
        spec.value < spec.cautionThreshold!) {
      fillColor = tokens.warning;
    } else {
      fillColor = tokens.success;
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final w = constraints.maxWidth.isFinite ? constraints.maxWidth : 120.0;
        final tickX = (w * tickRatio).clamp(2.0, w - 2.0);
        return SizedBox(
          height: 8,
          width: double.infinity,
          child: Stack(
            clipBehavior: Clip.none,
            alignment: Alignment.centerLeft,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(999),
                child: SizedBox(
                  height: 5,
                  width: double.infinity,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      ColoredBox(
                        color: scheme.surfaceContainerHighest.withValues(
                          alpha: 0.85,
                        ),
                      ),
                      AnimatedFractionallySizedBox(
                        duration: ThudoMotion.durationOf(
                          context,
                          ThudoMotion.slow,
                        ),
                        curve: ThudoMotion.standard,
                        alignment: Alignment.centerLeft,
                        widthFactor: ratio,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            color: fillColor,
                            borderRadius: BorderRadius.circular(999),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              Positioned(
                left: tickX - 0.75,
                top: 0,
                bottom: 0,
                child: Container(
                  width: 1.5,
                  decoration: BoxDecoration(
                    color: scheme.error.withValues(alpha: 0.7),
                    borderRadius: BorderRadius.circular(1),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _GlanceMultiBarRow extends StatelessWidget {
  const _GlanceMultiBarRow({required this.item, required this.accent});

  final GlanceBarItem item;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final tokens = ThudoThemeExtension.of(context);
    final trimmedValue = item.valueLabel.trim();
    final hasMetric =
        item.ratio >= 0 &&
        trimmedValue.isNotEmpty &&
        trimmedValue != '—' &&
        trimmedValue != '-';
    if (!hasMetric) {
      return Row(
        children: [
          Expanded(
            child: Text(
              item.label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.labelSmall?.copyWith(
                fontSize: 10.5,
                color: scheme.onSurfaceVariant,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Text(
            '暂无实时余座',
            style: theme.textTheme.labelSmall?.copyWith(
              fontSize: 10,
              color: scheme.onSurfaceVariant.withValues(alpha: 0.72),
            ),
          ),
        ],
      );
    }
    final barColor = item.ratio <= 0.1
        ? tokens.danger
        : item.ratio < 0.3
        ? tokens.warning
        : accent;
    return Row(
      children: [
        SizedBox(
          width: 56,
          child: Text(
            item.label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.labelSmall?.copyWith(
              fontSize: 10.5,
              color: scheme.onSurfaceVariant,
            ),
          ),
        ),
        const SizedBox(width: 6),
        Expanded(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: SizedBox(
              height: 4,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  ColoredBox(
                    color: scheme.surfaceContainerHighest.withValues(
                      alpha: 0.85,
                    ),
                  ),
                  if (item.ratio > 0)
                    AnimatedFractionallySizedBox(
                      duration: ThudoMotion.durationOf(
                        context,
                        ThudoMotion.slow,
                      ),
                      curve: ThudoMotion.standard,
                      alignment: Alignment.centerLeft,
                      widthFactor: item.ratio.clamp(0.05, 1.0),
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: barColor,
                          borderRadius: BorderRadius.circular(999),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(width: 6),
        Text(
          item.valueLabel,
          style: theme.textTheme.labelSmall?.copyWith(
            fontSize: 10,
            fontWeight: FontWeight.w600,
            color: scheme.onSurfaceVariant,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ],
    );
  }
}

({double ratio, Color color})? _resolveGlanceMicroBar({
  required String serviceId,
  required String headline,
  required String detail,
  required bool isLowBalance,
  required Color accent,
  required ColorScheme scheme,
}) {
  final combined = '$headline $detail';
  final fractionMatch = RegExp(r'(\d+)\s*/\s*(\d+)').firstMatch(combined);
  if (fractionMatch != null) {
    final numerator = double.tryParse(fractionMatch.group(1) ?? '');
    final denominator = double.tryParse(fractionMatch.group(2) ?? '');
    if (numerator != null && denominator != null && denominator > 0) {
      final ratio = (numerator / denominator).clamp(0.0, 1.0);
      final color = ratio <= 0.01
          ? scheme.error
          : (ratio < 0.25 ? scheme.tertiary : accent);
      return (ratio: ratio.clamp(0.06, 1.0), color: color);
    }
  }
  switch (serviceId) {
    case 'campus_card':
    case 'electricity':
      if (isLowBalance) {
        return (ratio: 0.16, color: scheme.error);
      }
      final numMatch = RegExp(r'(\d+(?:\.\d+)?)').firstMatch(headline);
      final value = numMatch == null ? null : double.tryParse(numMatch.group(1)!);
      if (value != null) {
        const baseline = 100.0;
        final ratio = (value / baseline).clamp(0.12, 1.0);
        final color = value < 20 ? scheme.error : accent;
        return (ratio: ratio, color: color);
      }
      return null;
    case 'laundry':
    case 'library':
    case 'extra_library_traffic':
    case 'classroom':
      final numMatch = RegExp(r'(\d+)').firstMatch(headline);
      final count = numMatch == null ? null : int.tryParse(numMatch.group(1)!);
      if (count == null) return null;
      if (count == 0) {
        return (ratio: 0.08, color: scheme.error);
      }
      final ratio = (count / (serviceId == 'laundry' ? 8.0 : 30.0)).clamp(
        0.18,
        1.0,
      );
      return (ratio: ratio, color: accent);
    case 'tunet':
      final offline =
          headline.contains('未连接') ||
          headline.contains('离线') ||
          headline.contains('断开');
      return (
        ratio: offline ? 0.18 : 1.0,
        color: offline ? scheme.error : accent,
      );
    case 'thos':
      final numMatch = RegExp(r'(\d+)').firstMatch(headline);
      final count = numMatch == null ? null : int.tryParse(numMatch.group(1)!);
      if (count == null) return null;
      return (
        ratio: count == 0 ? 1.0 : (count / 5.0).clamp(0.25, 1.0),
        color: count > 0 ? scheme.tertiary : accent,
      );
    default:
      return null;
  }
}

class _GlanceMicroBar extends StatelessWidget {
  const _GlanceMicroBar({
    required this.ratio,
    required this.color,
    required this.trackColor,
  });

  final double ratio;
  final Color color;
  final Color trackColor;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(999),
      child: SizedBox(
        height: 3.5,
        width: double.infinity,
        child: Stack(
          fit: StackFit.expand,
          children: [
            ColoredBox(color: trackColor),
            AnimatedFractionallySizedBox(
              duration: ThudoMotion.durationOf(context, ThudoMotion.slow),
              curve: ThudoMotion.standard,
              alignment: Alignment.centerLeft,
              widthFactor: ratio.clamp(0.05, 1.0),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: color,
                  borderRadius: BorderRadius.circular(999),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Clear action chip shown on the laundry card when no dormitory/laundry
/// building has been configured yet.
class LaundryBindLocationChip extends StatelessWidget {
  const LaundryBindLocationChip({
    super.key,
    this.message,
    this.accent,
  });

  final String? message;
  final Color? accent;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    if (message != null && message!.trim().isNotEmpty) {
      return Padding(
        padding: const EdgeInsets.only(top: 10),
        child: Text(
          message!,
          style: theme.textTheme.bodySmall?.copyWith(
            color: scheme.onSurfaceVariant,
          ),
        ),
      );
    }
    final chipAccent = accent ?? scheme.primary;
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Align(
        alignment: Alignment.centerLeft,
        child: Container(
          key: const ValueKey('laundry-bind-location-chip'),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          decoration: BoxDecoration(
            color: chipAccent.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: chipAccent.withValues(alpha: 0.34)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.location_on_outlined, size: 14, color: chipAccent),
              const SizedBox(width: 4),
              Flexible(
                child: Text(
                  '去绑定宿舍楼 →',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: chipAccent,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

DateTime? _parseDiscoverLoanDueDate(String? rawDueDate) {
  final raw = rawDueDate?.trim() ?? '';
  if (raw.isEmpty) return null;
  final ymdMatch = RegExp(
    r'(\d{4})[-/.](\d{1,2})[-/.](\d{1,2})',
  ).firstMatch(raw);
  if (ymdMatch != null) {
    final y = int.tryParse(ymdMatch.group(1)!);
    final m = int.tryParse(ymdMatch.group(2)!);
    final d = int.tryParse(ymdMatch.group(3)!);
    if (y != null && m != null && d != null && m >= 1 && m <= 12 && d >= 1 && d <= 31) {
      return DateTime(y, m, d);
    }
  } else if (RegExp(r'^\d{8}$').hasMatch(raw)) {
    final y = int.tryParse(raw.substring(0, 4));
    final m = int.tryParse(raw.substring(4, 6));
    final d = int.tryParse(raw.substring(6, 8));
    if (y != null && m != null && d != null && m >= 1 && m <= 12 && d >= 1 && d <= 31) {
      return DateTime(y, m, d);
    }
  }
  return null;
}

String _truncateGlanceBookTitle(String title, {int maxChars = 14}) {
  final clean = title.trim();
  if (clean.length <= maxChars) return clean;
  return '${clean.substring(0, maxChars - 1)}…';
}

/// Builds the glance card payload for the 水木搜索 / 图书馆借阅 peer card from
/// active DiscoverLib loans instead of search-scope metadata.
ServiceGlanceData buildDiscoverLoansGlanceData(
  List<DiscoverLoanDto> loans, {
  required String generatedAt,
  String source = 'live',
  String status = 'ok',
  DateTime? now,
}) {
  if (loans.isEmpty) {
    return ServiceGlanceData(
      headline: '当前无在借图书',
      detail: '支持馆藏文献检索与图书续借',
      source: source,
      status: status,
      generatedAt: generatedAt,
    );
  }

  final current = now ?? DateTime.now();
  final today = DateTime(current.year, current.month, current.day);

  final dated = <(DiscoverLoanDto, DateTime)>[];
  var overdueCount = 0;
  var renewableCount = 0;
  for (final loan in loans) {
    if (loan.renewable) renewableCount++;
    final due = _parseDiscoverLoanDueDate(loan.dueDate);
    if (due != null) {
      dated.add((loan, due));
      if (due.difference(today).inDays < 0) {
        overdueCount++;
      }
    }
  }
  dated.sort((a, b) => a.$2.compareTo(b.$2));

  final nearestLoan = dated.isNotEmpty ? dated.first.$1 : loans.first;
  final nearestDue = dated.isNotEmpty ? dated.first.$2 : null;
  final nearestDiff = nearestDue?.difference(today).inDays;

  String? headerChip;
  if (overdueCount > 1) {
    headerChip = '已逾期 $overdueCount 本';
  } else if (nearestDiff != null) {
    if (nearestDiff < 0) {
      headerChip = '已逾期 ${-nearestDiff} 天';
    } else if (nearestDiff == 0) {
      headerChip = '今日到期';
    } else if (nearestDiff == 1) {
      headerChip = '明日到期';
    } else {
      headerChip = '$nearestDiff 天后到期';
    }
  }

  final chips = <String>[];
  String? dateLabel;
  if (nearestDue != null) {
    final mm = nearestDue.month.toString().padLeft(2, '0');
    final dd = nearestDue.day.toString().padLeft(2, '0');
    dateLabel = '$mm-$dd';
    chips.add('最近 $dateLabel 到期');
  }
  if (renewableCount > 0) {
    chips.add('可续借 $renewableCount 本');
  }
  final titleChip = _truncateGlanceBookTitle(nearestLoan.title);
  if (titleChip.isNotEmpty) {
    chips.add(titleChip);
  }

  final detailParts = <String>[
    if (dateLabel != null && headerChip != null)
      '最近到期：$dateLabel（$headerChip）'
    else if (dateLabel != null)
      '最近到期：$dateLabel',
    if (nearestLoan.title.trim().isNotEmpty) nearestLoan.title.trim(),
  ];

  return ServiceGlanceData(
    headline: '${loans.length} 本在借',
    detail: detailParts.isNotEmpty ? detailParts.join(' · ') : '点击查看在借图书与续借',
    source: source,
    status: status,
    generatedAt: generatedAt,
    visualSpec: chips.isEmpty && headerChip == null
        ? null
        : GlanceChipsSpec(
            headerChip: headerChip,
            chips: chips,
          ),
  );
}
