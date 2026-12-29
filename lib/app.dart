// ignore_for_file: dead_code, invalid_null_aware_operator, unnecessary_null_comparison, unnecessary_type_check
import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:forui/forui.dart';
import 'package:thukit/auth.dart' show AccountState, AuthStatus;
import 'package:thukit/laundry.dart' show ReadPolicy;

import 'core/core.dart';
import 'core/refresh_policy.dart';
import 'core/service_data_sync.dart';
import 'data/app_data_reset.dart';
import 'data/thukit_failure.dart';
import 'data/thukit_workspace_adapter.dart';
import 'data/webview_bridge.dart';
import 'state/thukit_client_provider.dart';
import 'data/campus_clock.dart';
import 'data/experience_preferences.dart';
import 'data/laundry_read.dart';
import 'data/money_format.dart';
import 'data/residence_preferences.dart';
import 'data/registrar_repository.dart';
import 'data/service_catalog_repository.dart';
import 'data/extra_services_repository.dart';
import 'features/auth/dormitory_onboarding_page.dart';
import 'features/campus_life_extra/campus_life_extra_page.dart' show ClassroomApplicationsPage;
import 'features/auth/login_page.dart';
import 'features/auth/second_factor_page.dart';
import 'features/auth/session_lifecycle_observer.dart';
import 'features/auth/session_recovery_notice.dart';
import 'features/auth/usereg_login_page.dart';
import 'features/auth/account_management_panel.dart';
import 'features/auth/campus_card_verification.dart';
import 'state/campus_account_sessions.dart';
import 'features/learn_announcements/learn_announcements_page.dart';
import 'features/learn_calendar/learn_term_calendar_dialog.dart';
import 'features/school_calendar/school_calendar_page.dart';
import 'features/learn_files/learn_course_files_dialog.dart';
import 'features/learn_discussions/learn_course_discussions_dialog.dart';
import 'features/learn_homework/learn_course_homework_dialog.dart';
import 'features/registrar/registrar_read_pages.dart';
import 'features/schedule/semester_schedule_page.dart';
import 'features/overview/overview_data.dart';
import 'features/overview/widgets/campus_todos.dart';
import 'features/services/peer_service_registry.dart';
import 'features/info_portal/info_portal_directory_page.dart'
    show InfoPortalSearchPage;
import 'features/info_portal/info_workbench_page.dart' show InfoMessagesPage;
import 'features/services/teaching_study_room_page.dart'
    show TeachingStudyRoomPage;
import 'features/services/yuketang_read_page.dart';
import 'features/services/service_models.dart';
import 'features/services/service_workspace_page.dart';
import 'features/services/laundry_page.dart';
import 'features/services/library_seat_browser.dart';
import 'features/services/widgets/service_feature_frame.dart';
import 'features/services/widgets/campus_card_balance_trend.dart';
import 'features/services/widgets/electricity_payment_trend.dart';
import 'features/services/widgets/service_action_views.dart';
import 'features/services/widgets/service_state_views.dart'
    show requiresServiceSecondFactor;
import 'features/shell/app_shell.dart';
import 'features/widgets/thudo_widget_coordinator.dart';
import 'features/widgets/widget_snapshot.dart';
import 'state/app_settings_controller.dart';
import 'state/campus_auth_controller.dart';
import 'state/overview_controller.dart';
import 'state/student_capabilities_controller.dart';
import 'state/thos_controller.dart';
import 'state/thukit_registrar_controller.dart';
import 'state/experience_controller.dart';
import 'state/thukit_academic_extra_controller.dart';
import 'state/thukit_campus_life_extra_controller.dart';
import 'state/thukit_finance_controller.dart';
import 'state/thukit_info_portal_controller.dart';
import 'state/thukit_laundry_controller.dart';
import 'state/thukit_sports_controller.dart';
import 'state/residence_preferences_controller.dart';
import 'state/service_action_state.dart';

part 'features/services/service_workspace_content.dart';
part 'features/services/service_visual_components.dart';

const _publicExtraGlanceIds = <String>{
  'extra_library_traffic',
  'extra_hall',
  'extra_career',
  'extra_bus',
};

const _extraServicesRepository = ThukitExtraServicesRepository();

Future<ServiceGlanceData?> _loadAggregatedTodosGlance(
  WidgetRef ref,
  ThuKitWorkspaceAdapter? gateway, {
  required bool peekOnly,
  required bool forceRefresh,
}) async {
  ServiceGlanceData? thosGlance;
  Object? thosGlanceError;
  var refreshedThosViaGateway = false;
  try {
    final current = gateway;
    if (peekOnly) {
      if (current is SwrGlanceRuntimeGateway) {
        thosGlance = await (current as SwrGlanceRuntimeGateway)
            .peekServiceGlance('thos');
      }
    } else if (forceRefresh && current is SwrGlanceRuntimeGateway) {
      refreshedThosViaGateway = true;
      thosGlance = await (current as SwrGlanceRuntimeGateway)
          .refreshServiceGlance('thos');
    } else if (current is HomepageGlanceRuntimeGateway) {
      thosGlance = await (current as HomepageGlanceRuntimeGateway)
          .loadServiceGlance('thos');
    }
  } on Object catch (error) {
    thosGlanceError = error;
    // Non-fatal: homework, exams, and custom todos can still populate the card.
  }

  var overviewData = ref.read(overviewProvider).value;
  if (!peekOnly && overviewData == null) {
    try {
      overviewData = await ref.read(overviewProvider.future);
    } on Object {
      overviewData = ref.read(overviewProvider).value;
    }
  }

  var thosPending = ref.read(thosPendingProvider).value;
  if (!peekOnly && thosPending == null) {
    try {
      thosPending = await ref.read(thosPendingProvider.future);
    } on Object {
      thosPending = ref.read(thosPendingProvider).value;
    }
  } else if (forceRefresh && !refreshedThosViaGateway) {
    unawaited(ref.read(thosPendingProvider.notifier).refresh());
  }

  final examsState = ref.read(thuKitExamsProvider);
  final exams = examsState.value?.data.exams;
  if (forceRefresh && (examsState.hasValue || examsState.hasError)) {
    unawaited(
      ref.read(thuKitExamsProvider.notifier).refresh().catchError((_) {}),
    );
  }

  final workbenchState = ref.read(infoWorkbenchSummaryProvider);
  final workbenchDeadlines = workbenchState.value?.deadlines;
  if (forceRefresh && (workbenchState.hasValue || workbenchState.hasError)) {
    ref.invalidate(infoWorkbenchSummaryProvider);
  }

  final customTodos = ref.read(customTodosProvider);
  if (thosGlanceError != null &&
      thosGlance == null &&
      overviewData == null &&
      thosPending == null &&
      exams == null &&
      customTodos.isEmpty) {
    throw thosGlanceError;
  }
  if (peekOnly &&
      thosGlance == null &&
      overviewData == null &&
      thosPending == null &&
      exams == null &&
      customTodos.isEmpty) {
    return null;
  }

  final thosCount = thosPending?.items.length ??
      () {
        final spec = thosGlance?.visualSpec;
        if (spec is GlanceEventBadgeSpec) {
          return int.tryParse(spec.mainLabel.trim()) ?? 0;
        }
        return 0;
      }();
  final firstThosTitle = thosPending != null && thosPending.items.isNotEmpty
      ? thosPending.items.first.title
      : thosGlance?.detail;

  return buildAggregatedTodosGlance(
    overview: overviewData,
    thosCount: thosCount,
    firstThosTitle: firstThosTitle,
    customTodos: customTodos,
    exams: exams ?? const [],
    deadlines: workbenchDeadlines ?? const [],
    source: thosGlance?.source ?? (peekOnly || thosGlanceError != null ? 'cache' : 'live'),
    status: thosGlance?.status ?? (thosGlanceError != null ? 'partial' : 'complete'),
    generatedAt: thosGlance?.generatedAt ?? overviewData?.generatedAt?.toIso8601String() ?? '',
  );
}


bool _isPublicExtraGlanceId(String serviceId) =>
    _publicExtraGlanceIds.contains(serviceId);

void _notifyPublicExtraUpdated(String serviceId) {
  if (serviceId == 'extra_library_traffic') {
    ServiceDataSyncBus.instance.notifyMany(const [
      'extra_library_traffic',
      'library',
    ]);
  } else {
    ServiceDataSyncBus.instance.notifyUpdated(serviceId);
  }
}

Future<ServiceGlanceData> _loadExtraCloudGlance({
  required ThuKitWorkspaceAdapter? gateway,
  required CampusAuthState? auth,
  required bool refresh,
}) async {
  final isAuthenticated = auth?.phase == CampusAuthPhase.authenticated;
  if (!isAuthenticated) {
    if (gateway is SwrGlanceRuntimeGateway) {
      try {
        final cached = await (gateway as SwrGlanceRuntimeGateway)
            .peekServiceGlance('extra_cloud');
        if (cached != null) return cached;
      } on Object {
        // Fall through to neutral summary while session recovers.
      }
    }
    return const ServiceGlanceData(
      headline: '清华云盘',
      detail: '点开浏览资料库与免登录网页打开',
      source: 'cache',
      status: 'ready',
      generatedAt: '',
      visualSpec: null,
    );
  }
  try {
    if (gateway is SwrGlanceRuntimeGateway) {
      return refresh
          ? await (gateway as SwrGlanceRuntimeGateway)
              .refreshServiceGlance('extra_cloud')
          : await (gateway as HomepageGlanceRuntimeGateway)
              .loadServiceGlance('extra_cloud');
    }

  } on Object {
    if (refresh) rethrow;
    // Fall through to authenticated fallback below.
  }
  return ServiceGlanceData(
    headline: '暂未获取资料库',
    detail: '点开重试加载或免登录打开清华云盘',
    source: 'live',
    status: 'ready',
    generatedAt: DateTime.now().toUtc().toIso8601String(),
    visualSpec: null,
  );
}

ServiceGlanceData _publicExtraGlance({
  required String headline,
  required String detail,
  required SwrMetadata metadata,
  GlanceVisualSpec? visualSpec,
}) {
  final source = metadata.source == SwrDataSource.live ? 'live' : 'cache';
  final status = metadata.isStale ? 'stale' : 'ready';
  final generatedAt =
      (metadata.observedAt ?? DateTime.now()).toUtc().toIso8601String();
  return ServiceGlanceData(
    headline: headline,
    detail: detail,
    source: source,
    status: status,
    generatedAt: generatedAt,
    visualSpec: visualSpec,
  );
}

bool _isBusOperatingNow(String weekdayHours, String weekendHours) {
  final now = campusWallTime(DateTime.now());
  final isWeekend =
      now.weekday == DateTime.saturday || now.weekday == DateTime.sunday;
  final raw = isWeekend
      ? (weekendHours.trim().isNotEmpty ? weekendHours : weekdayHours)
      : (weekdayHours.trim().isNotEmpty ? weekdayHours : weekendHours);
  final matches = RegExp(r'(\d{1,2}):(\d{2})').allMatches(raw).toList();
  if (matches.length < 2) {
    return now.hour >= 7 && now.hour < 22;
  }
  final startMin =
      int.parse(matches.first.group(1)!) * 60 +
      int.parse(matches.first.group(2)!);
  final endMin =
      int.parse(matches[1].group(1)!) * 60 + int.parse(matches[1].group(2)!);
  final nowMin = now.hour * 60 + now.minute;
  return nowMin >= startMin && nowMin <= endMin;
}

({String topLabel, String mainLabel}) _parseHallShowDate(String showTime) {
  final iso = RegExp(r'(\d{1,2})[-/.](\d{1,2})').firstMatch(showTime);
  if (iso != null) {
    final m = int.tryParse(iso.group(1)!) ?? 0;
    final d = int.tryParse(iso.group(2)!) ?? 0;
    if (m >= 1 && m <= 12 && d >= 1 && d <= 31) {
      return (topLabel: '$m月', mainLabel: '$d');
    }
  }
  final cn = RegExp(r'(\d{1,2})\s*月\s*(\d{1,2})\s*日?').firstMatch(showTime);
  if (cn != null) {
    final m = int.tryParse(cn.group(1)!) ?? 0;
    final d = int.tryParse(cn.group(2)!) ?? 0;
    if (m >= 1 && m <= 12 && d >= 1 && d <= 31) {
      return (topLabel: '$m月', mainLabel: '$d');
    }
  }
  return (topLabel: '演出', mainLabel: '近期');
}

GlanceDotMatrixSpec? _buildLaundryDotMatrixSpec(dynamic report) {
  final rooms = laundryRoomsForSelection(report);
  final machines = rooms.expand((room) => room.machines).toList();
  if (machines.isEmpty) return null;
  int rank(String state) => switch (state) {
    'idle' => 0,
    'working' => 1,
    'error' => 2,
    _ => 3,
  };
  final states = machines
      .map((m) {
        final name = m.status.name;
        if (name == 'idle' || name == 'working' || name == 'error') {
          return name;
        }
        return 'offline';
      })
      .toList(growable: false)
    ..sort((a, b) => rank(a).compareTo(rank(b)));
  final idleCount = states.where((s) => s == 'idle').length;
  final workingCount = states.where((s) => s == 'working').length;
  return GlanceDotMatrixSpec(
    states: states,
    legendText: '$idleCount空 · $workingCount忙',
  );
}

Future<ServiceGlanceData?> _loadPublicExtraGlance(
  String serviceId, {
  required ExtraReadPolicy policy,
}) async {
  switch (serviceId) {
    case 'extra_library_traffic':
      final payload = await _extraServicesRepository
          .fetchLibraryTrafficWithPolicy(policy: policy);
      if (payload == null) return null;
      final d = payload.data;
      final ratio = d.totalSeats > 0
          ? (d.usedSeats / d.totalSeats).clamp(0.0, 1.0)
          : 0.0;
      final pct = (ratio * 100).round();
      final tone = ratio < 0.6
          ? 'success'
          : (ratio < 0.85 ? 'warning' : 'danger');
      return _publicExtraGlance(
        headline: '当前在馆 ${d.inLibraryCount} 人',
        detail: '剩余座位 ${d.availableSeats} / ${d.totalSeats}',
        metadata: payload.metadata,
        visualSpec: GlanceDonutSpec(
          ratio: ratio,
          centerLabel: '$pct%',
          tone: tone,
        ),
      );
    case 'extra_hall':
      final payload = await _extraServicesRepository.fetchHallEventsWithPolicy(
        policy: policy,
      );
      if (payload == null) return null;
      final items = payload.data;
      GlanceVisualSpec? hallSpec;
      if (items.isNotEmpty) {
        final first = items.first;
        final parsed = _parseHallShowDate(first.showTime);
        final chip = first.category.trim().isNotEmpty
            ? first.category.trim()
            : (first.venue.trim().isNotEmpty ? first.venue.trim() : null);
        hallSpec = GlanceEventBadgeSpec(
          topLabel: parsed.topLabel,
          mainLabel: parsed.mainLabel,
          chipLabel: chip,
        );
      }
      return _publicExtraGlance(
        headline: '${items.length} 场近期演出',
        detail: items.isEmpty ? '近期暂无演出安排' : items.first.title,
        metadata: payload.metadata,
        visualSpec: hallSpec,
      );
    case 'extra_career':
      final now = campusWallTime(DateTime.now());
      String formatYyyymmdd(DateTime d) =>
          '${d.year.toString().padLeft(4, '0')}'
          '${d.month.toString().padLeft(2, '0')}'
          '${d.day.toString().padLeft(2, '0')}';
      final payload = await _extraServicesRepository.fetchCareerTalksWithPolicy(
        dateYyyymmdd: formatYyyymmdd(now),
        policy: policy,
      );
      if (payload == null) return null;
      final items = payload.data;
      if (items.isNotEmpty) {
        return _publicExtraGlance(
          headline: '今日 ${items.length} 场宣讲会',
          detail: items.first.title,
          metadata: payload.metadata,
          visualSpec: GlanceEventBadgeSpec(
            topLabel: '今日',
            mainLabel: items.first.time.trim().isNotEmpty
                ? items.first.time.trim()
                : '${items.length}场',
            chipLabel: items.first.location.trim().isNotEmpty
                ? items.first.location.trim()
                : '${items.length}场宣讲',
            highlight: true,
          ),
        );
      }
      List<CareerTalkDto> tomorrowItems = const <CareerTalkDto>[];
      try {
        final tomorrowPayload = await _extraServicesRepository
            .fetchCareerTalksWithPolicy(
              dateYyyymmdd: formatYyyymmdd(now.add(const Duration(days: 1))),
              policy: policy,
            );
        tomorrowItems = tomorrowPayload?.data ?? const <CareerTalkDto>[];
      } on Object {
        // Non-fatal: fall back to job-post summary below.
      }
      if (tomorrowItems.isNotEmpty) {
        return _publicExtraGlance(
          headline: '明日 ${tomorrowItems.length} 场宣讲会',
          detail: tomorrowItems.first.title,
          metadata: payload.metadata,
          visualSpec: GlanceEventBadgeSpec(
            topLabel: '明日',
            mainLabel: '${tomorrowItems.length}场',
            chipLabel: '宣讲预告',
            highlight: true,
          ),
        );
      }
      return _publicExtraGlance(
        headline: '今日暂无宣讲',
        detail: '点击查看招聘岗位与近期宣讲',
        metadata: payload.metadata,
        visualSpec: const GlanceEventBadgeSpec(
          topLabel: '就业',
          mainLabel: '招聘',
          chipLabel: '今日无宣讲',
          highlight: false,
        ),
      );
    case 'extra_bus':
      final payload = await _extraServicesRepository
          .fetchCampusBusInfoWithPolicy(policy: policy);
      if (payload == null) return null;
      final d = payload.data;
      final isOperating = _isBusOperatingNow(d.weekdayHours, d.weekendHours);
      return _publicExtraGlance(
        headline: '${d.routes.length} 条班车线路',
        detail: d.weekdayHours.isNotEmpty
            ? '工作日 ${d.weekdayHours}'
            : '校内班车时刻表',
        metadata: payload.metadata,
        visualSpec: GlancePulseSpec(
          online: isOperating,
          statusLabel: isOperating ? '运营中' : '已停运',
        ),
      );
    default:
      return null;
  }
}

class _RetainingServiceCatalogRepository extends ServiceCatalogRepository {
  _RetainingServiceCatalogRepository({required super.loadBridgeCatalog});

  List<ServiceItem>? lastLoaded;

  ServiceItem? findLoaded(String serviceId) {
    final items = lastLoaded;
    if (items == null) return null;
    for (final item in items) {
      if (item.id == serviceId) return item;
    }
    return null;
  }

  @override
  Future<List<ServiceItem>> load() async {
    final services = await super.load();
    lastLoaded = services;
    return services;
  }
}

final serviceCatalogRepositoryProvider = Provider<ServiceCatalogRepository>((
  ref,
) {
  final runtime = ref.watch(thuKitWorkspaceAdapterProvider.future);
  return _RetainingServiceCatalogRepository(
    loadBridgeCatalog: () async {
      final gateway = await runtime;
      return gateway.serviceCatalog();
    },
  );
});

void _synchronizeServiceSession(WidgetRef ref) {
  if (!ref.context.mounted) return;
  ref.invalidate(serviceCatalogRepositoryProvider);
  unawaited(ref.read(campusAuthProvider.notifier).synchronizeFromRuntime());
}

/// Concrete Flutter-side destinations for the capabilities in the Rust
/// service catalog. Keeping this table pure makes it auditable in tests and
/// prevents a newly advertised key from silently falling through to a fake
/// acknowledgement.
enum CampusServiceActionRoute {
  authenticate,
  secondFactor,
  tunetLogin,
  useregLogin,
  establishIdentitySession,
  refresh,
  overview,
  learnCourses,
  learnCalendar,
  schoolCalendar,
  grades,
  exams,
  learnAnnouncements,
  infoNews,
  useregAccount,
  useregBalance,
  useregDevices,
  tunetStatus,
  tunetDisconnect,
  libraryAreas,
  librarySeats,
  librarySocketStatus,
  classroom,
  electricityRemainder,
  electricityHistory,
  cardBalance,
  cardTransactions,
  unsupported,
}

CampusServiceActionRoute serviceActionRouteFor(
  String serviceId,
  String actionId,
) {
  // These are authentication lifecycle actions, not capabilities silently
  // added to every service. They are available for services that reuse the
  // primary identity boundary. A service-session or independent-login service
  // must use its explicitly mapped lifecycle action below.
  if (actionId == 'authenticate' &&
      (serviceId == 'identity' ||
          serviceId == 'learn' ||
          serviceId == 'registrar' ||
          serviceId == 'grades' ||
          serviceId == 'exams' ||
          serviceId == 'info' ||
          serviceId == 'classroom' ||
          serviceId == 'electricity' ||
          serviceId == 'library' ||
          serviceId == 'campus_card')) {
    return CampusServiceActionRoute.authenticate;
  }
  if (actionId == 'second_factor' &&
      (serviceId == 'identity' ||
          serviceId == 'learn' ||
          serviceId == 'registrar' ||
          serviceId == 'grades' ||
          serviceId == 'exams' ||
          serviceId == 'info' ||
          serviceId == 'classroom' ||
          serviceId == 'electricity' ||
          serviceId == 'library' ||
          serviceId == 'campus_card')) {
    return CampusServiceActionRoute.secondFactor;
  }

  return switch ((serviceId, actionId)) {
    ('tunet', 'login_service' || 'connect_network') =>
      CampusServiceActionRoute.tunetLogin,
    ('usereg', 'login_service') => CampusServiceActionRoute.useregLogin,
    (
      'learn' ||
          'registrar' ||
          'grades' ||
          'exams' ||
          'info' ||
          'classroom' ||
          'electricity' ||
          'library' ||
          'campus_card',
      'establish_identity_session',
    ) =>
      CampusServiceActionRoute.establishIdentitySession,
    (
      'learn' ||
          'registrar' ||
          'grades' ||
          'exams' ||
          'info' ||
          'classroom' ||
          'electricity' ||
          'usereg' ||
          'tunet' ||
          'library' ||
          'campus_card',
      'refresh',
    ) =>
      CampusServiceActionRoute.refresh,
    ('learn', 'read_courses') => CampusServiceActionRoute.learnCourses,
    ('learn', 'read_yuketang') => CampusServiceActionRoute.learnCourses,
    ('learn', 'read_term_calendar') => CampusServiceActionRoute.learnCalendar,
    ('learn', 'read_school_calendar') =>
      CampusServiceActionRoute.schoolCalendar,
    ('learn', 'read_schedule') => CampusServiceActionRoute.overview,
    ('registrar' || 'grades', 'read_grades') => CampusServiceActionRoute.grades,
    ('registrar' || 'exams', 'read_exams') => CampusServiceActionRoute.exams,
    ('learn', 'read_announcements') =>
      CampusServiceActionRoute.learnAnnouncements,
    ('info', 'read_announcements') => CampusServiceActionRoute.infoNews,
    ('classroom', 'read_classroom_availability') =>
      CampusServiceActionRoute.classroom,
    ('electricity', 'read_electricity_remainder') =>
      CampusServiceActionRoute.electricityRemainder,
    ('electricity', 'read_electricity_history') =>
      CampusServiceActionRoute.electricityHistory,
    ('usereg', 'read_network_account') =>
      CampusServiceActionRoute.useregAccount,
    ('usereg', 'read_network_balance') =>
      CampusServiceActionRoute.useregBalance,
    ('usereg', 'manage_online_devices') =>
      CampusServiceActionRoute.useregDevices,
    ('tunet', 'read_network_status') => CampusServiceActionRoute.tunetStatus,
    ('tunet', 'disconnect_network') => CampusServiceActionRoute.tunetDisconnect,
    ('library', 'read_library_areas') => CampusServiceActionRoute.libraryAreas,
    ('library', 'read_library_seats') => CampusServiceActionRoute.librarySeats,
    ('library', 'read_library_socket_status') =>
      CampusServiceActionRoute.librarySocketStatus,
    ('campus_card', 'read_card_balance') =>
      CampusServiceActionRoute.cardBalance,
    ('campus_card', 'read_card_transactions') =>
      CampusServiceActionRoute.cardTransactions,
    _ => CampusServiceActionRoute.unsupported,
  };
}

/// Resolves the catalog-level `refresh` action to the primary verified read
/// operation for that service. A generic refresh button is still useful in
/// the catalog, but it must end at a concrete gateway call rather than an
/// overview fallback that silently requires a different service proof.
CampusServiceActionRoute serviceRefreshRouteFor(String serviceId) {
  return switch (serviceId) {
    'learn' => CampusServiceActionRoute.learnCourses,
    'registrar' || 'grades' => CampusServiceActionRoute.grades,
    'exams' => CampusServiceActionRoute.exams,
    'info' => CampusServiceActionRoute.infoNews,
    'classroom' => CampusServiceActionRoute.classroom,
    'electricity' => CampusServiceActionRoute.electricityRemainder,
    'usereg' => CampusServiceActionRoute.useregAccount,
    'tunet' => CampusServiceActionRoute.tunetStatus,
    'library' => CampusServiceActionRoute.librarySeats,
    'campus_card' => CampusServiceActionRoute.cardBalance,
    _ => CampusServiceActionRoute.unsupported,
  };
}

/// Independent service login returns the primary runtime status as its DTO.
/// A primary `signed_out` state is therefore not evidence of failure. The
/// service catalog is the proof that the requested independent session was
/// actually established.
bool isCampusServiceLoginConfirmed(
  CampusRuntimeStatus status,
  ServiceItem? service,
) {
  final error = status.error?.trim();
  if (error != null && error.isNotEmpty) {
    return false;
  }
  return service != null &&
      (service.status == ServiceStatus.available ||
          service.status == ServiceStatus.degraded);
}

/// TUNet exposes a public status reader, so coarse availability is not an
/// account-bound SRun login proof. Logout is advertised only after that proof.
bool isTunetLoginConfirmed(CampusRuntimeStatus status, ServiceItem? service) =>
    isCampusServiceLoginConfirmed(status, service) &&
    service?.id == 'tunet' &&
    (service?.capabilities.contains('disconnect_network') ?? false);

String _serviceActionErrorMessage(Object error) {
  final message = error.toString();
  if (message.contains('INFO 服务会话未建立')) {
    return 'INFO 服务会话未建立，请先建立服务会话';
  }
  if (message.contains('INFO 服务会话已过期')) {
    return 'INFO 服务会话已过期，请重新建立';
  }
  if (message.contains('INFO 新闻详情正文未确认')) {
    return '校园资讯详情暂时无法显示，请稍后重试';
  }
  if (message.contains('INFO 新闻列表响应未确认')) {
    return '校园资讯暂时无法显示，请重试';
  }
  if (message.contains('INFO 新闻列表')) {
    return '校园资讯暂时无法显示，请稍后重试';
  }
  if (message.contains('INFO 新闻详情')) {
    return '校园资讯详情加载失败，请稍后重试';
  }
  if (message.contains('INFO 新闻搜索')) {
    return 'INFO 新闻搜索失败，请稍后重试';
  }
  if (message.contains('INFO 新闻能力')) {
    return 'INFO 新闻服务暂时不可用，请稍后重试';
  }
  if (message.contains('教室服务会话')) {
    return message.contains('已过期') ? '教室服务会话已过期，请重新建立' : '教室服务会话未建立，请先建立服务会话';
  }
  if (message.contains('电费服务会话')) {
    return message.contains('已过期') ? '电费服务会话已过期，请重新建立' : '电费服务会话未建立，请先建立服务会话';
  }
  if (message.contains('电费缴费记录响应未确认')) {
    return '电费缴费记录暂时无法显示，请稍后重试';
  }
  if (message.contains('学习平台服务会话已过期') || message.contains('网络学堂服务会话已过期')) {
    return '网络学堂服务会话已过期，请重新建立';
  }
  if (message.contains('学习平台服务会话未建立')) {
    return '网络学堂服务会话未建立，请先建立服务会话';
  }
  if (message.contains('learn course list') || message.contains('课程列表响应未确认')) {
    return '网络学堂课程暂时无法显示，请稍后重试';
  }
  if (message.contains('learn announcement') || message.contains('公告响应未确认')) {
    return '网络学堂公告暂时无法显示，请稍后重试';
  }
  if (message.contains('研究生考试查询未接入')) {
    return '研究生考试安排暂未开放，目前可查看本科考试安排';
  }
  if (message.contains('考试页面没有已确认的日期筛选语义')) {
    return '考试安排暂时无法查看，请重试';
  }
  if (message.contains('考试') || message.contains('exam')) {
    return '教务考试安排暂时无法显示，请稍后重试';
  }
  if (message.contains('服务会话结果未确认')) {
    return '服务连接状态暂时无法确认，请重试';
  }
  return runtimeErrorMessage(error);
}

class _ElectricityHistoryDisplay {
  const _ElectricityHistoryDisplay({
    required this.history,
    this.source,
    this.status,
    this.generatedAt,
    this.error,
  });

  final ElectricityPaymentHistory history;
  final String? source;
  final String? status;
  final String? generatedAt;
  final String? error;
}

class _ElectricityRemainderDisplay {
  const _ElectricityRemainderDisplay({
    required this.remainder,
    this.source,
    this.status,
    this.generatedAt,
    this.error,
  });

  final ElectricityRemainder remainder;
  final String? source;
  final String? status;
  final String? generatedAt;
  final String? error;
}

class _CampusCardTransactionsDisplay {
  const _CampusCardTransactionsDisplay({
    required this.report,
    this.source,
    this.status,
    this.generatedAt,
    this.error,
  });

  final CampusCardTransactionReport report;
  final String? source;
  final String? status;
  final String? generatedAt;
  final String? error;
}

final _useregLoginRouteGuardProvider = Provider(
  (ref) => UseregLoginRouteGuard(),
);

// A UI destination only. No credentials, loaded data or auth operation is
// retained/replayed; the destination starts its normal read after login.
class _CampusLoginDestination {
  const _CampusLoginDestination(this.serviceId, this.feature, this.username);
  final String serviceId;
  final String? feature;
  final String? username;
}

class _CampusLoginContinuation {
  _CampusLoginDestination? pending;
}

final _campusLoginContinuationProvider = Provider(
  (ref) => _CampusLoginContinuation(),
);

void _rememberCampusDestination(
  WidgetRef ref,
  String serviceId,
  String? feature,
  String? username,
) {
  ref.read(_campusLoginContinuationProvider).pending = _CampusLoginDestination(
    serviceId,
    feature,
    username,
  );
}

/// Unified entry point for establishing or re-establishing any Identity-backed
/// campus service session through the single [campusAuthProvider] owner.
///
/// If [CampusAuthController.ensureServiceSession] transitions auth into
/// [CampusAuthPhase.requiresSecondFactor] or [CampusAuthPhase.signedOut], the
/// root app shell automatically switches to the single unified
/// [SecondFactorPage] or [LoginPage].
Future<CampusAuthState> _ensureUnifiedCampusSession(
  BuildContext context,
  WidgetRef ref,
  String serviceId, {
  String? feature,
}) async {
  final auth = await ref
      .read(campusAuthProvider.notifier)
      .ensureServiceSession(serviceId);
  if (!context.mounted) return auth;
  if (!auth.isAuthenticated) {
    _rememberCampusDestination(ref, serviceId, feature, auth.username);
    return auth;
  }
  final gateway = await ref.read(thuKitWorkspaceAdapterProvider.future);
  if (!context.mounted) return auth;
  if (serviceId == 'campus_card' &&
      await gateway.campusCardPasswordPending()) {
    if (!context.mounted) return auth;
    await readCampusCardWithVerification(
      context,
      gateway,
      gateway.loadCampusCardAccountResult,
    );
    if (!context.mounted) return auth;
    ServiceDataSyncBus.instance.notifyUpdated('campus_card');
  }
  gateway.clearCache();
  ServiceDataSyncBus.instance.notifyUpdated(serviceId);
  ref.invalidate(serviceCatalogRepositoryProvider);
  if (serviceId == 'thos' || serviceId == 'service_hall') {
    ref.invalidate(thosPendingProvider);
  }
  return auth;
}

/// Hosts the service-scoped [SecondFactorPage] inside its own [Overlay] so
/// popovers/select menus work cleanly while [ThudoAppShell] and any pushed
/// routes stay mounted underneath.
class _ServiceSecondFactorOverlay extends StatefulWidget {
  const _ServiceSecondFactorOverlay({required this.builder});

  final Widget Function(BuildContext context, CampusAuthState session) builder;

  @override
  State<_ServiceSecondFactorOverlay> createState() =>
      _ServiceSecondFactorOverlayState();
}

class _ServiceSecondFactorOverlayState
    extends State<_ServiceSecondFactorOverlay> {
  late final OverlayEntry _entry;

  @override
  void initState() {
    super.initState();
    _entry = OverlayEntry(
      builder: (_) => Consumer(
        builder: (consumerContext, ref, _) {
          final session = ref.watch(campusAuthProvider).value;
          if (session == null ||
              !session.requiresSecondFactor ||
              session.verificationScope != CampusVerificationScope.service) {
            return const SizedBox.shrink();
          }
          return widget.builder(consumerContext, session);
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Overlay(initialEntries: <OverlayEntry>[_entry]);
  }
}

class ThudoApp extends ConsumerWidget {
  const ThudoApp({super.key});

  // `_homeForAuthentication` is evaluated while building the MaterialApp, so
  // its BuildContext is above the Navigator and root ScaffoldMessenger.  Keep
  // the two application-level keys here for actions that originate in a
  // service detail route but are owned by this root widget.
  static final _navigatorKey = GlobalKey<NavigatorState>();
  static final _scaffoldMessengerKey = GlobalKey<ScaffoldMessengerState>();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.listen<AsyncValue<CampusAuthState>>(campusAuthProvider, (
      previous,
      next,
    ) {
      if (next.isLoading) return;
      final old = previous?.value;
      final current = next.value;
      if (old == null || current == null) return;
      final changedAccount =
          old.username != null && current.username != old.username;
      final enteredRecoverableShell =
          old.isAuthenticated &&
          !current.requiresInteractiveLogin &&
          current.phase == CampusAuthPhase.expired &&
          current.username != null &&
          current.username == old.username;
      final endedSession =
          !enteredRecoverableShell &&
          ((old.isAuthenticated ||
                  old.requiresSecondFactor ||
                  !old.requiresInteractiveLogin) &&
              current.requiresInteractiveLogin);
      final enteredVerification =
          !old.requiresSecondFactor && current.requiresSecondFactor;
      final enteredPrimaryVerification =
          enteredVerification &&
          current.verificationScope != CampusVerificationScope.service;
      final continuation = ref.read(_campusLoginContinuationProvider);
      final oldAwaitingOnboarding =
          old.needsNetworkLogin ||
          (old.needsDormitorySetup && continuation.pending == null);
      final currentAwaitingOnboarding =
          current.needsNetworkLogin ||
          (current.needsDormitorySetup && continuation.pending == null);
      final beganAuthenticatedSession =
          (!old.isAuthenticated || oldAwaitingOnboarding) &&
          current.isAuthenticated &&
          !currentAwaitingOnboarding;
      if (beganAuthenticatedSession &&
          current.loginContinuation?.issues.isNotEmpty == true) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          final navContext = _navigatorKey.currentContext;
          if (navContext == null || !navContext.mounted) return;
          showThudoToast(
            navContext,
            current.loginContinuation!.issues.join('\n'),
          );
        });
      }
      if (changedAccount &&
          continuation.pending?.username != null &&
          continuation.pending!.username != current.username) {
        continuation.pending = null;
      }
      if (beganAuthenticatedSession && continuation.pending != null) {
        final destination = continuation.pending!;
        continuation.pending = null;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!context.mounted ||
              ref.read(campusAuthProvider).value?.isAuthenticated != true) {
            return;
          }
          if (destination.serviceId == 'schedule') {
            _navigatorKey.currentState?.push<void>(
              MaterialPageRoute<void>(
                builder: (_) => _buildScheduleWorkspace(ref),
              ),
            );
          } else {
            unawaited(
              _openCampusWorkspace(
                ref,
                destination.serviceId,
                initialFeature: destination.feature,
              ),
            );
          }
        });
      }
      if (changedAccount ||
          (endedSession && current.phase == CampusAuthPhase.signedOut)) {
        unawaited(clearNativeWebViewCookies());
      }
      if (changedAccount || endedSession) {
        ServiceDataSyncBus.instance.reset();
        ServiceRefreshCoordinator.instance.resetAll();
        ref.invalidate(thuKitWorkspaceAdapterProvider);
      }
      final returnedFromServiceSecondFactor =
          beganAuthenticatedSession &&
          !changedAccount &&
          !endedSession &&
          old.requiresSecondFactor &&
          old.verificationScope == CampusVerificationScope.service &&
          old.username != null &&
          old.username == current.username &&
          !oldAwaitingOnboarding;
      final recoveredFromExpired =
          beganAuthenticatedSession &&
          !changedAccount &&
          !endedSession &&
          old.phase == CampusAuthPhase.expired &&
          old.username != null &&
          old.username == current.username &&
          !oldAwaitingOnboarding;
      if (returnedFromServiceSecondFactor) {
        // Service-scoped 2FA keeps ThudoAppShell mounted and notifies only the
        // verified service via ServiceDataSyncBus.notifyUpdated inside
        // CampusAuthController.completeSecondFactor — never globally resetting
        // the sync bus or invalidating unrelated providers.
        final verifiedServiceId = old.verificationServiceId;
        final wasDismissed = ref
            .read(campusAuthProvider.notifier)
            .isServiceVerificationDismissed(verifiedServiceId);
        if (!wasDismissed && verifiedServiceId != null) {
          final normalized = verifiedServiceId.trim().toLowerCase();
          if (normalized == 'thos' || normalized == 'service_hall') {
            // ignore: deprecated_member_use
            if (ref.exists(thosPendingProvider) &&
                !ref.read(thosPendingProvider).isLoading) {
              unawaited(ref.read(thosPendingProvider.notifier).refresh());
            }
          } else if (normalized == 'registrar' || normalized == 'grades' || normalized == 'exams') {
            ref.invalidate(overviewSemesterScheduleProvider);
          }
        }
      } else if (recoveredFromExpired) {
        // When the same account merely upgrades from its cache-only shell to
        // an active session, refresh in place instead of wiping cached
        // overview/THOS cards back to skeletons.
        // ignore: deprecated_member_use
        if (ref.exists(overviewProvider)) {
          unawaited(ref.read(overviewProvider.notifier).refresh(force: false));
        }
        // Start the in-place THOS SWR refresh before resetting
        // ServiceDataSyncBus so ThosPendingController marks itself busy and
        // does not also self-invalidate on the sync bus reset (preventing a
        // duplicate THOS fetch).
        // ignore: deprecated_member_use
        if (ref.exists(thosPendingProvider) &&
            !ref.read(thosPendingProvider).isLoading) {
          unawaited(ref.read(thosPendingProvider.notifier).refresh());
        }
        ServiceDataSyncBus.instance.reset();
        ref.invalidate(overviewSemesterScheduleProvider);
        ref.invalidate(studentIdentityProvider);
        ref.invalidate(apiAvailabilityProvider);
        ref.invalidate(serviceCatalogRepositoryProvider);
        ref.invalidate(thuKitAcademicExtraGatewayProvider);
        ref.invalidate(thuKitFinanceGatewayProvider);
        ref.invalidate(thuKitSportsGatewayProvider);
        ref.invalidate(thuKitCampusLifeExtraGatewayProvider);
        unawaited(_hydrateWidgetsFromRuntimeCaches(ref));
      } else if (changedAccount || endedSession || beganAuthenticatedSession) {
        // Invalidate before the new account shell mounts, not after its first
        // frame has already started an identical overview read.
        ref.invalidate(overviewProvider);
        ref.invalidate(overviewSemesterScheduleProvider);
        ref.invalidate(studentIdentityProvider);
        ref.invalidate(apiAvailabilityProvider);
        ref.invalidate(infoUserProfileProvider);
        ref.invalidate(thuKitExamsProvider);
        ref.invalidate(thosPendingProvider);
        ref.invalidate(serviceCatalogRepositoryProvider);
        ref.invalidate(thuKitAcademicExtraGatewayProvider);
        ref.invalidate(thuKitFinanceGatewayProvider);
        ref.invalidate(thuKitSportsGatewayProvider);
        ref.invalidate(thuKitCampusLifeExtraGatewayProvider);
        if (beganAuthenticatedSession) {
          unawaited(_hydrateWidgetsFromRuntimeCaches(ref));
        }
      }
      if (changedAccount || endedSession || enteredPrimaryVerification) {
        // Rebuilding MaterialApp.home alone leaves pushed feature pages
        // above the new login/account screen. Dispose those page instances
        // and their loaded data without making any additional API request.
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!context.mounted) return;
          _navigatorKey.currentState?.popUntil((route) => route.isFirst);
          _scaffoldMessengerKey.currentState?.clearSnackBars();
        });
      }
    });
    final platform = _foruiPlatform;
    // Keep the home-screen / desktop widget sync coordinator active across the
    // app lifecycle without triggering root widget rebuilds on every snapshot.
    ref.watch(thudoWidgetCoordinatorProvider.select((_) => null));
    final authentication = ref.watch(campusAuthProvider);
    final activeSession = authentication.value;
    final showServiceSecondFactorOverlay =
        activeSession != null &&
        activeSession.requiresSecondFactor &&
        activeSession.verificationScope == CampusVerificationScope.service;
    final themeMode = ref.watch(
      appSettingsProvider.select((settings) => settings.themeMode),
    );
    final home = _homeForAuthentication(context, ref, authentication);

    return MaterialApp(
      title: AppBrand.name,
      debugShowCheckedModeBanner: false,
      navigatorKey: _navigatorKey,
      scaffoldMessengerKey: _scaffoldMessengerKey,
      theme: ThudoTheme.light(),
      darkTheme: ThudoTheme.dark(),
      themeMode: themeMode,
      locale: const Locale('zh', 'CN'),
      localizationsDelegates: [
        ...GlobalMaterialLocalizations.delegates,
        ...FLocalizations.localizationsDelegates,
      ],
      supportedLocales: const [Locale('zh', 'CN'), Locale('en', 'US')],
      builder: (context, child) => AppVisibilityTickerGate(
        child: FTheme(
          data: _foruiTheme(context, desktop: platform.desktop),
          platform: platform,
          child: FTooltipGroup(
            child: FToaster(
              child: SessionLifecycleObserver(
              onResume: () async {
                await ref
                    .read(campusAuthProvider.notifier)
                    .resumeSessionRecovery();
                await ref
                    .read(thudoWidgetCoordinatorProvider.notifier)
                    .onAppResumed();
              },
              onBackground: () {
                ref.read(campusAuthProvider.notifier).pauseSessionRecovery();
                unawaited(
                  ref
                      .read(thudoWidgetCoordinatorProvider.notifier)
                      .onAppBackgrounded(),
                );
              },
              child: _ThudoWidgetDeepLinkBridge(
                onOpenTarget: (target) => _handleWidgetOpenTarget(ref, target),
                child: AppInputNavigationScope(
                  navigatorKey: _navigatorKey,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      child ?? const SizedBox.shrink(),
                      if (showServiceSecondFactorOverlay) ...[
                        const ModalBarrier(
                          key: ValueKey<String>(
                            'service-second-factor-barrier',
                          ),
                          dismissible: false,
                          color: Colors.black54,
                        ),
                        Positioned.fill(
                          child: _ServiceSecondFactorOverlay(
                            builder: (_, session) =>
                                _buildSecondFactorPage(ref, session),
                          ),
                        ),
                      ],
                    ],
                  ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
      home: ThudoAnimatedSwitcher(
        duration: ThudoMotion.medium,
        slideOffset: const Offset(0, 0.015),
        alignment: Alignment.center,
        child: RepaintBoundary(child: home),
      ),
    );
  }

  void _handleWidgetOpenTarget(WidgetRef ref, ThudoWidgetOpenTarget target) {
    final session = ref.read(campusAuthProvider).value;
    if (target == ThudoWidgetOpenTarget.auth) {
      if (session?.isAuthenticated != true) {
        ref.read(campusAuthProvider.notifier).requestLogin();
      }
      return;
    }
    if (session?.isAuthenticated != true) {
      return;
    }
    switch (target) {
      case ThudoWidgetOpenTarget.schedule:
        _navigatorKey.currentState?.push<void>(
          MaterialPageRoute<void>(
            builder: (_) => _buildScheduleWorkspace(ref),
          ),
        );
      case ThudoWidgetOpenTarget.todos:
        unawaited(_openTodosWorkspace(ref));
      case ThudoWidgetOpenTarget.campusStatus:
      case ThudoWidgetOpenTarget.electricity:
        unawaited(_openCampusWorkspace(ref, 'electricity'));
      case ThudoWidgetOpenTarget.campusCard:
        unawaited(_openCampusWorkspace(ref, 'campus_card'));
      case ThudoWidgetOpenTarget.library:
        unawaited(_openCampusWorkspace(ref, 'library'));
      case ThudoWidgetOpenTarget.classrooms:
        unawaited(_openCampusWorkspace(ref, 'classroom'));
      case ThudoWidgetOpenTarget.laundry:
        unawaited(_openCampusWorkspace(ref, 'laundry'));
      case ThudoWidgetOpenTarget.tunet:
        unawaited(_openCampusWorkspace(ref, 'network'));
      case ThudoWidgetOpenTarget.learn:
        unawaited(_openCampusWorkspace(ref, 'learn'));
      case ThudoWidgetOpenTarget.exam:
        unawaited(
          _openCampusWorkspace(
            ref,
            'exams',
            initialFeature: 'read_exams',
          ),
        );
      case ThudoWidgetOpenTarget.calendar:
        unawaited(
          _openCampusWorkspace(
            ref,
            'registrar',
            initialFeature: 'read_school_calendar',
          ),
        );
      case ThudoWidgetOpenTarget.overview:
        _navigatorKey.currentState?.popUntil((route) => route.isFirst);
      case ThudoWidgetOpenTarget.auth:
        break;
    }
  }

  FThemeData _foruiTheme(BuildContext context, {required bool desktop}) {
    final scheme = Theme.of(context).colorScheme;
    final family = scheme.brightness == Brightness.dark
        ? FTheme.neutral.dark
        : FTheme.neutral.light;
    final base = desktop ? family.desktop : family.touch;
    final tokens = ThudoThemeExtension.of(context);
    return FThemeData(
      touch: !desktop,
      typography: base.typography,
      style: base.style,
      colors: base.colors.copyWith(
        background: tokens.canvas,
        foreground: scheme.onSurface,
        primary: scheme.primary,
        primaryForeground: scheme.onPrimary,
        secondary: scheme.secondaryContainer,
        secondaryForeground: scheme.onSecondaryContainer,
        muted: tokens.surfaceSubtle,
        mutedForeground: scheme.onSurfaceVariant,
        card: tokens.surfaceRaised,
        border: scheme.outlineVariant,
        destructive: scheme.error,
        destructiveForeground: scheme.onError,
        error: scheme.error,
        errorForeground: scheme.onError,
      ),
    );
  }

  Future<AppDataResetReport> _resetAllLocalData(WidgetRef ref) {
    return resetAllLocalAppData(
      ref,
      onAfterInvalidate: () {
        ref.read(_campusLoginContinuationProvider).pending = null;
        ref.invalidate(serviceCatalogRepositoryProvider);
      },
    );
  }

  Widget _buildSecondFactorPage(WidgetRef ref, CampusAuthState session) {
    final isServiceScope =
        session.verificationScope == CampusVerificationScope.service;
    return SecondFactorPage(
      key: ValueKey<String>(
        isServiceScope ? 'auth-stage-service-2fa' : 'auth-stage-2fa',
      ),
      state: session,
      onSendCode: (method) =>
          ref.read(campusAuthProvider.notifier).sendSecondFactorCode(method),
      onComplete: (method, code) => ref
          .read(campusAuthProvider.notifier)
          .completeSecondFactor(method: method, verificationCode: code),
      onLogout: isServiceScope
          ? () {
              ref.read(_campusLoginContinuationProvider).pending = null;
              unawaited(
                ref
                    .read(campusAuthProvider.notifier)
                    .cancelPendingVerification(),
              );
            }
          : () => ref.read(campusAuthProvider.notifier).logout(),
      onRetry: isServiceScope
          ? () => unawaited(
              ref
                  .read(campusAuthProvider.notifier)
                  .synchronizeFromRuntime(respectCancelCooldown: false),
            )
          : () => ref.invalidate(campusAuthProvider),
    );
  }

  Widget _homeForAuthentication(
    BuildContext context,
    WidgetRef ref,
    AsyncValue<CampusAuthState> authentication,
  ) {
    final session = authentication.value;
    if (session == null) {
      return LoginPage(
        key: const ValueKey<String>('auth-stage-login'),
        onOpenNetworkLogin: () => _openNetworkLoginFromLoginPage(ref),
        onResetLocalData: () => _resetAllLocalData(ref),
        isConnecting: authentication.isLoading,
        isServiceReady: false,
        errorMessage: authentication.hasError
            ? runtimeErrorMessage(authentication.error!)
            : null,
        onRetry: authentication.isLoading
            ? null
            : () {
                ref.invalidate(thuKitClientProvider);
                ref.invalidate(campusAuthProvider);
              },
        onInferAcademicStage: (username) =>
            ref.read(campusAuthProvider.notifier).inferAcademicStage(username),
        onSubmit:
            (
              username,
              password,
              graduate,
              stageSelectionExplicit,
              trustDevice,
              rememberCredentials,
            ) => ref
                .read(campusAuthProvider.notifier)
                .login(
                  username: username,
                  password: password,
                  graduate: graduate,
                  stageSelectionExplicit: stageSelectionExplicit,
                  trustDevice: trustDevice,
                  rememberCredentials: rememberCredentials,
                ),
      );
    }
    final isServiceSecondFactor =
        session.requiresSecondFactor &&
        session.verificationScope == CampusVerificationScope.service;
    if (session.requiresSecondFactor && !isServiceSecondFactor) {
      return _buildSecondFactorPage(ref, session);
    }
    final recoveringOrOfflineShell =
        session.phase == CampusAuthPhase.expired &&
        session.username != null &&
        !session.requiresInteractiveLogin;
    if (session.isAuthenticated && session.needsNetworkLogin) {
      final continuation = session.loginContinuation!;
      final preferredUsereg = _resolvePreferredNetworkUsername(
        ref,
        savedSelfServiceUsername: continuation.useregUsername,
      );
      return ServicePageHost(
        key: const ValueKey<String>('auth-stage-usereg'),
        title: const Text('登录网络自助'),
        showBack: false,
        child: UseregLoginPage(
          initialUsername: preferredUsereg.username,
          autoFetchCaptcha: preferredUsereg.isSaved,
          initialCaptcha: continuation.useregCaptcha,
          onSessionChanged: () => ref.invalidate(campusAccountSessionsProvider),
          onFinished: (status) => ref
              .read(campusAuthProvider.notifier)
              .finishNetworkLoginFlow(status),
        ),
      );
    }
    if (session.isAuthenticated &&
        session.needsDormitorySetup &&
        ref.read(_campusLoginContinuationProvider).pending == null) {
      return DormitoryOnboardingPage(
        key: const ValueKey<String>('auth-stage-dormitory'),
        username: session.username,
        onSave: (preferences) async {
          await ref
              .read(residencePreferencesProvider.notifier)
              .save(preferences);
          ref.read(campusAuthProvider.notifier).finishDormitorySetup();
        },
        onSkip: () async {
          try {
            await ref
                .read(residencePreferencesProvider.notifier)
                .dismissDormitoryPrompt();
          } on Object {
            // Skipping must never block entering the app.
          }
          ref.read(campusAuthProvider.notifier).finishDormitorySetup();
        },
      );
    }
    if (session.isAuthenticated ||
        recoveringOrOfflineShell ||
        isServiceSecondFactor) {
      final overview = ref.watch(overviewProvider);
      final preferences = ref.watch(experiencePreferencesProvider);
      final dashboardPreferences =
          preferences.value ??
          (preferences.isLoading
              ? const DashboardPreferences(autoRefresh: false, preload: false)
              : const DashboardPreferences());
      final residencePreferences = ref.watch(residencePreferencesProvider);
      final gateway = ref.watch(thuKitWorkspaceAdapterProvider).value;
      Future<ThuKitWorkspaceAdapter?> resolveGateway() async {
        if (gateway != null) return gateway;
        if (!ref.context.mounted) return null;
        return ref.read(thuKitWorkspaceAdapterProvider.future);
      }
      return ThudoAppShell(
        accountManagement: AccountManagementPanel(
          onSessionsChanged: () =>
              ref.invalidate(serviceCatalogRepositoryProvider),
          onIdentityLogin: () =>
              ref.read(campusAuthProvider.notifier).requestLogin(),
          onSelfServiceLogin: () =>
              _showUseregLoginDialog(_navigatorKey.currentContext!, ref),
          onResetLocalData: () => _resetAllLocalData(ref),
        ),
        key: ValueKey('account-shell:${session.username}'),
        overview: overview,
        todosSection: CampusTodosSection(
          onViewAll: () => unawaited(_openTodosWorkspace(ref)),
          onHomeworkTap: (item) => unawaited(_openHomeworkTodoLink(ref, item)),
        ),
        preferences: dashboardPreferences,
        preferencesReady: preferences.hasValue || !preferences.isLoading,
        preferencesError: preferences.hasError
            ? '首页设置读取失败，可在「定制首页」中重新保存'
            : null,
        onSavePreferences: (value) =>
            ref.read(experiencePreferencesProvider.notifier).save(value),
        residencePreferences:
            residencePreferences.value ?? const ResidencePreferences(),
        residencePreferencesReady:
            residencePreferences.hasValue || !residencePreferences.isLoading,
        residencePreferencesError: residencePreferences.hasError
            ? '宿舍位置暂不可读，可重新设置并保存'
            : null,
        onAutomaticRefresh: () => unawaited(
          ref.read(overviewProvider.notifier).refresh(force: true),
        ),
        onPullToRefresh: () =>
            ref.read(overviewProvider.notifier).refresh(force: true),
        onPrefetch: gateway is WorkspacePrefetchRuntimeGateway
            ? (gateway as WorkspacePrefetchRuntimeGateway).prefetchCourses
            : null,
        onCancelPrefetch: gateway is WorkspacePrefetchRuntimeGateway
            ? (gateway as WorkspacePrefetchRuntimeGateway).cancelQueuedPrefetch
            : null,
        onLoadServiceGlance: (serviceId) async {
          // A visible laundry card reads the selected building independently
          // of academic preloading and primary account-session recovery.
          if (serviceId == 'laundry') {
            final (:location, :report) = await loadLaundryForHome(ref);
            ref
                .read(thudoWidgetCoordinatorProvider.notifier)
                .recordLaundryReport(
                  buildingName: location.buildingName,
                  report: report,
                  roomName: location.roomName,
                );
            return ServiceGlanceData(
              headline: laundryMachineHeadline(report),
              detail:
                  '${location.buildingName} · ${laundryMachineSummary(report)}',
              source: 'live',
              status: report.failedCategories.isEmpty ? 'complete' : 'partial',
              generatedAt: report.fetchedAt?.toIso8601String() ?? '',
              visualSpec: _buildLaundryDotMatrixSpec(report),
            );
          }
          if (serviceId == 'thos') {
            final current = await resolveGateway();
            final data = await _loadAggregatedTodosGlance(
              ref,
              current,
              peekOnly: false,
              forceRefresh: false,
            );
            if (data != null) {
              if (ref.context.mounted) {
                ref
                    .read(thudoWidgetCoordinatorProvider.notifier)
                    .recordServiceGlance(serviceId, data);
              }
              return data;
            }
          }
          if (serviceId == 'extra_cloud') {
            final current = await resolveGateway();
            return _loadExtraCloudGlance(
              gateway: current,
              auth: ref.context.mounted
                  ? ref.read(campusAuthProvider).value
                  : null,
              refresh: false,
            );
          }
          if (_isPublicExtraGlanceId(serviceId)) {
            final extra = await _loadPublicExtraGlance(
              serviceId,
              policy: ExtraReadPolicy.preferFreshCache,
            );
            if (extra != null) {
              if (extra.source == 'live') {
                _notifyPublicExtraUpdated(serviceId);
              }
              return extra;
            }
            throw StateError('暂未获取到公开校园服务摘要');
          }
          final current = await resolveGateway();
          if (current != null) {
            final data = await current.loadServiceGlance(serviceId);
            if (ref.context.mounted) {
              ref
                  .read(thudoWidgetCoordinatorProvider.notifier)
                  .recordServiceGlance(serviceId, data);
            }
            return data;
          }
          throw StateError('当前运行时不支持该服务摘要');
        },
        onPeekServiceGlance: (serviceId) async {
          ServiceGlanceData? data;
          if (serviceId == 'laundry') {
            final peeked = await peekLaundryForHome(ref);
            if (peeked != null) {
              final (:location, :report) = peeked;
              data = ServiceGlanceData(
                headline: laundryMachineHeadline(report),
                detail:
                    '${location.buildingName} · ${laundryMachineSummary(report)}',
                source: 'cache',
                status:
                    report.failedCategories.isEmpty ? 'complete' : 'partial',
                generatedAt: report.fetchedAt?.toIso8601String() ?? '',
                visualSpec: _buildLaundryDotMatrixSpec(report),
              );
            }
          } else if (serviceId == 'thos') {
            final current = await resolveGateway();
            data = await _loadAggregatedTodosGlance(
              ref,
              current,
              peekOnly: true,
              forceRefresh: false,
            );
          } else if (serviceId == 'extra_cloud') {
            final current = await resolveGateway();
            if (current is SwrGlanceRuntimeGateway) {
              data = await (current as SwrGlanceRuntimeGateway)
                  .peekServiceGlance('extra_cloud');
            }
          } else if (_isPublicExtraGlanceId(serviceId)) {
            data = await _loadPublicExtraGlance(
              serviceId,
              policy: ExtraReadPolicy.cacheOnly,
            );
          } else {
            final current = await resolveGateway();
            if (current is SwrGlanceRuntimeGateway) {
              data = await (current as SwrGlanceRuntimeGateway)
                  .peekServiceGlance(serviceId);
            }
          }
          if (data != null) {
            ref
                .read(thudoWidgetCoordinatorProvider.notifier)
                .recordServiceGlance(serviceId, data);
          }
          return data;
        },
        onRefreshServiceGlance: (serviceId) async {
          if (serviceId == 'laundry') {
            final (:location, :report) = await loadLaundryForHome(
              ref,
              policy: ReadPolicy.refresh,
            );
            ref.invalidate(preferredLaundryRoomsProvider);
            ref
                .read(thudoWidgetCoordinatorProvider.notifier)
                .recordLaundryReport(
                  buildingName: location.buildingName,
                  report: report,
                  roomName: location.roomName,
                );
            notifyLaundrySyncFromProvider();
            return ServiceGlanceData(
              headline: laundryMachineHeadline(report),
              detail:
                  '${location.buildingName} · ${laundryMachineSummary(report)}',
              source: 'live',
              status: report.failedCategories.isEmpty ? 'complete' : 'partial',
              generatedAt: report.fetchedAt?.toIso8601String() ?? '',
              visualSpec: _buildLaundryDotMatrixSpec(report),
            );
          }
          if (serviceId == 'thos') {
            final current = await resolveGateway();
            final data = await _loadAggregatedTodosGlance(
              ref,
              current,
              peekOnly: false,
              forceRefresh: true,
            );
            if (data != null) {
              if (ref.context.mounted) {
                ref
                    .read(thudoWidgetCoordinatorProvider.notifier)
                    .recordServiceGlance(serviceId, data);
              }
              return data;
            }
          }
          if (serviceId == 'extra_cloud') {
            final current = await resolveGateway();
            return _loadExtraCloudGlance(
              gateway: current,
              auth: ref.context.mounted
                  ? ref.read(campusAuthProvider).value
                  : null,
              refresh: true,
            );
          }
          if (_isPublicExtraGlanceId(serviceId)) {
            final extra = await _loadPublicExtraGlance(
              serviceId,
              policy: ExtraReadPolicy.refresh,
            );
            if (extra != null) {
              _notifyPublicExtraUpdated(serviceId);
              return extra;
            }
            throw StateError('暂未获取到公开校园服务摘要');
          }
          final current = await resolveGateway();
          if (current is SwrGlanceRuntimeGateway) {
            final data = await (current as SwrGlanceRuntimeGateway)
                .refreshServiceGlance(serviceId);
            if (ref.context.mounted) {
              ref
                  .read(thudoWidgetCoordinatorProvider.notifier)
                  .recordServiceGlance(serviceId, data);
            }
            return data;
          }

          throw StateError('当前运行时不支持该服务摘要');
        },
        onOpenLaundry: () {
          _navigatorKey.currentState?.push<void>(
            MaterialPageRoute<void>(builder: (_) => const LaundryPage()),
          );
        },
        peerServices: buildPeerServiceItems(),
        onPeerServiceTap: (service) {
          final navContext = _navigatorKey.currentContext;
          if (navContext == null) return;
          openPeerService(
            navContext,
            service.id,
            onOpenLaundry: () {
              _navigatorKey.currentState?.push<void>(
                MaterialPageRoute<void>(builder: (_) => const LaundryPage()),
              );
            },
            onOpenThos: () => unawaited(_openTodosWorkspace(ref)),
          );
        },
        serviceCatalogRepository: ref.watch(serviceCatalogRepositoryProvider),
        accountLabel: session.username,
        recoveryNotice:
            recoveringOrOfflineShell && !session.isRecoveringSession
            ? SessionRecoveryNotice(
                recovering: session.isRecoveringSession,
                scheduled: session.sessionRecoveryScheduled,
                error: session.error,
                onRetry: () => unawaited(
                  ref.read(campusAuthProvider.notifier).reconcileSession(),
                ),
              )
            : null,
        onRetry: () {
          unawaited(ref.read(overviewProvider.notifier).refresh());
          unawaited(ref.read(thosPendingProvider.notifier).refresh());
        },
        onRefreshOverview: () =>
            unawaited(ref.read(overviewProvider.notifier).refresh()),
        onLogout: () => ref.read(campusAuthProvider.notifier).logout(),
        onServiceAction: (service, action) =>
            _handleServiceAction(ref, service, action),
        schedulePageBuilder: (_) =>
            _buildScheduleWorkspace(ref, embedded: true),
        coursesPageBuilder: (_) =>
            _buildCampusWorkspace(ref, 'learn', embedded: true),
        onCourseTap: (course) => unawaited(_openTodayCourseLink(ref, course)),
        onNotifications: () => unawaited(_openCampusWorkspace(ref, 'info')),
        onTodos: () => unawaited(_openTodosWorkspace(ref)),
      );
    }

    return LoginPage(
      key: const ValueKey<String>('auth-stage-login'),
      onOpenNetworkLogin: () => _openNetworkLoginFromLoginPage(ref),
      onResetLocalData: () => _resetAllLocalData(ref),
      initialUsername: session.username,
      errorMessage: session.phase == CampusAuthPhase.expired
          ? (session.error ?? '统一认证已过期，请重新登录')
          : session.error,
      isSubmitting:
          session.isBusy || session.phase == CampusAuthPhase.authenticating,
      onInferAcademicStage: (username) =>
          ref.read(campusAuthProvider.notifier).inferAcademicStage(username),
      onSubmit:
          (
            username,
            password,
            graduate,
            stageSelectionExplicit,
            trustDevice,
            rememberCredentials,
          ) => ref
              .read(campusAuthProvider.notifier)
              .login(
                username: username,
                password: password,
                graduate: graduate,
                stageSelectionExplicit: stageSelectionExplicit,
                trustDevice: trustDevice,
                rememberCredentials: rememberCredentials,
              ),
    );
  }

  void _handleServiceAction(
    WidgetRef ref,
    ServiceItem service,
    ServiceAction action,
  ) {
    final actionContext = _navigatorKey.currentContext;
    if (actionContext == null) {
      return;
    }
    final features = serviceWorkspaceFeatures[service.id];
    final featureKey = serviceWorkspaceFeatureKey(service.id, action.id);
    if (features != null &&
        (action.id == 'open_page' ||
            action.id == 'refresh' ||
            action.id == 'disconnect_network' ||
            features.any((feature) => feature.key == featureKey))) {
      unawaited(
        _openCampusWorkspace(
          ref,
          service.id,
          initialService: service,
          initialFeature: action.id == 'disconnect_network'
              ? 'read_network_status'
              : featureKey,
        ),
      );
      return;
    }
    switch (serviceActionRouteFor(service.id, action.id)) {
      case CampusServiceActionRoute.authenticate:
        // The service detail is a pushed route.  Invalidating the provider
        // alone would rebuild the root home underneath that route, leaving
        // the newly-created LoginPage inaccessible and making the action look
        // like a dead button.  Return to the root first, then re-read the
        // opaque Rust runtime so the real login form is visible.
        _returnToAuthenticationFlow(ref);
        return;
      case CampusServiceActionRoute.secondFactor:
        _returnToAuthenticationFlow(ref);
        return;
      case CampusServiceActionRoute.tunetLogin:
        unawaited(_showTunetLoginDialog(actionContext, ref));
        return;
      case CampusServiceActionRoute.useregLogin:
        unawaited(_showUseregLoginDialog(actionContext, ref));
        return;
      case CampusServiceActionRoute.establishIdentitySession:
        unawaited(_connectServiceSession(actionContext, ref, service));
        return;
      case CampusServiceActionRoute.refresh:
        unawaited(_refreshService(actionContext, ref, service));
        return;
      case CampusServiceActionRoute.overview:
        // The schedule capability always opens the complete semester reader.
        // Keep this compatibility route aligned with the workspace entry so
        // it can never regress to the old one-day course list.
        unawaited(
          _openCampusWorkspace(
            ref,
            service.id,
            initialService: service,
            initialFeature: action.id,
          ),
        );
        return;
      case CampusServiceActionRoute.learnCourses:
        unawaited(_showLearnCourses(actionContext, ref, service));
        return;
      case CampusServiceActionRoute.learnCalendar:
        unawaited(_showLearnCalendar(actionContext, ref, service));
        return;
      case CampusServiceActionRoute.schoolCalendar:
        unawaited(_showSchoolCalendar(actionContext, ref, service));
        return;
      case CampusServiceActionRoute.grades:
        unawaited(_showGrades(actionContext, ref, service));
        return;
      case CampusServiceActionRoute.exams:
        unawaited(_showExams(actionContext, ref, service));
        return;
      case CampusServiceActionRoute.learnAnnouncements:
        unawaited(_showLearnAnnouncements(actionContext, ref, service));
        return;
      case CampusServiceActionRoute.infoNews:
        unawaited(_showInfoNews(actionContext, ref, service));
        return;
      case CampusServiceActionRoute.useregAccount:
        unawaited(_showUseregAccount(actionContext, ref, service));
        return;
      case CampusServiceActionRoute.useregBalance:
        unawaited(_showUseregBalance(actionContext, ref, service));
        return;
      case CampusServiceActionRoute.useregDevices:
        unawaited(_showUseregDevices(actionContext, ref, service));
        return;
      case CampusServiceActionRoute.tunetStatus:
        unawaited(_showTunetStatus(actionContext, ref, service));
        return;
      case CampusServiceActionRoute.tunetDisconnect:
        unawaited(
          _showTunetStatus(actionContext, ref, service, allowDisconnect: true),
        );
        return;
      case CampusServiceActionRoute.libraryAreas:
      case CampusServiceActionRoute.librarySocketStatus:
      case CampusServiceActionRoute.librarySeats:
        unawaited(_showLibrarySeatDialog(actionContext, ref, service));
        return;
      case CampusServiceActionRoute.classroom:
        unawaited(_showClassroom(actionContext, ref, service));
        return;
      case CampusServiceActionRoute.electricityRemainder:
        unawaited(_showElectricityRemainder(actionContext, ref, service));
        return;
      case CampusServiceActionRoute.electricityHistory:
        unawaited(_showElectricityHistory(actionContext, ref, service));
        return;
      case CampusServiceActionRoute.cardBalance:
        unawaited(_showCampusCardAccount(actionContext, ref, service));
        return;
      case CampusServiceActionRoute.cardTransactions:
        unawaited(_showCampusCardTransactions(actionContext, ref, service));
        return;
      case CampusServiceActionRoute.unsupported:
        _showUnsupportedAction(service, action);
    }
  }

  void _returnToAuthenticationFlow(WidgetRef ref) {
    _navigatorKey.currentState?.popUntil((route) => route.isFirst);
    ref.read(campusAuthProvider.notifier).requestLogin();
  }

  void _returnToLogin(WidgetRef ref, CampusRuntimeStatus status) {
    unawaited(
      ref.read(campusAuthProvider.notifier).recoverSessionForService(status),
    );
  }

  void _showUnsupportedAction(ServiceItem service, ServiceAction action) {
    _showMessage('这项功能暂时无法使用，请刷新服务状态后重试。');
  }

  Future<void> _refreshService(
    BuildContext context,
    WidgetRef ref,
    ServiceItem service,
  ) async {
    ref.invalidate(serviceCatalogRepositoryProvider);
    switch (serviceRefreshRouteFor(service.id)) {
      case CampusServiceActionRoute.learnCourses:
        await _showLearnCourses(context, ref, service);
        return;
      case CampusServiceActionRoute.grades:
        await _showGrades(context, ref, service);
        return;
      case CampusServiceActionRoute.infoNews:
        await _showInfoNews(context, ref, service);
        return;
      case CampusServiceActionRoute.classroom:
        await _showClassroom(context, ref, service);
        return;
      case CampusServiceActionRoute.electricityRemainder:
        await _showElectricityRemainder(context, ref, service);
        return;
      case CampusServiceActionRoute.useregAccount:
        await _showUseregAccount(context, ref, service);
        return;
      case CampusServiceActionRoute.tunetStatus:
        await _showTunetStatus(context, ref, service);
        return;
      case CampusServiceActionRoute.librarySeats:
        await _showLibrarySeatDialog(context, ref, service);
        return;
      case CampusServiceActionRoute.cardBalance:
        await _showCampusCardAccount(context, ref, service);
        return;
      default:
        _showUnsupportedAction(
          service,
          const ServiceAction(id: 'refresh', label: '刷新数据'),
        );
    }
  }

  Future<void> _showGrades(
    BuildContext context,
    WidgetRef ref,
    ServiceItem service,
  ) async {
    final repository = await _readRegistrarRepository(ref);
    if (repository == null || !context.mounted) {
      return;
    }
    final selectedSemester = ref.read(appSettingsProvider).selectedSemester;
    await showServicePage<void>(
      context: context,
      builder: (_) => RegistrarGradesActionDialog(
        repository: repository,
        initialSemester: selectedSemester,
        onSemesterChanged: (_) => unawaited(
          ref.read(overviewProvider.notifier).refresh(force: false),
        ),
        onSessionExpired: () =>
            unawaited(_connectServiceSession(context, ref, service)),
        onError: (_) => _synchronizeServiceSession(ref),
      ),
    );
  }

  Future<void> _showExams(
    BuildContext context,
    WidgetRef ref,
    ServiceItem service,
  ) async {
    if (!context.mounted) {
      return;
    }
    await showServicePage<void>(
      context: context,
      builder: (_) => const AllExamsPage(title: '考试安排'),
    );
  }

  Future<void> _showUseregAccount(
    BuildContext context,
    WidgetRef ref,
    ServiceItem service,
  ) async {
    await showServicePage<void>(
      context: context,
      builder: (dialogContext) {
        final metrics = _responsiveDialogMetrics(
          dialogContext,
          minWidth: 460,
          maxWidth: 700,
          widthFraction: 0.58,
          minHeight: 320,
          maxHeight: 500,
          heightFraction: 0.56,
        );
        return ServiceActionDialog<UseregAccount>(
        title: '网络自助账户',
        width: metrics.width,
        height: metrics.height,
        load: () => _readNetworkRuntime(
          ref,
        ).then((runtime) => runtime.loadUseregAccount()),
        errorMessage: _serviceActionErrorMessage,
        onSessionExpired: () => unawaited(_showUseregLoginDialog(context, ref)),
        contentBuilder: (_, account) => _WorkspaceFacts(
          headline: account.username,
          caption: _displayWireStatus(account.status),
          facts: {
            '姓名': account.realName,
            '用户组': account.userGroup,
            '位置': account.location,
            '允许设备数': '${account.allowedDevices}',
            '邮箱': account.contactEmail,
            '手机': account.contactPhone,
            '座机': account.contactLandline,
          },
        ),
        );
      },
    );
  }

  Future<void> _showUseregBalance(
    BuildContext context,
    WidgetRef ref,
    ServiceItem service,
  ) async {
    await showServicePage<void>(
      context: context,
      builder: (dialogContext) {
        final metrics = _responsiveDialogMetrics(
          dialogContext,
          minWidth: 440,
          maxWidth: 640,
          widthFraction: 0.54,
          minHeight: 240,
          maxHeight: 380,
          heightFraction: 0.44,
        );
        return ServiceActionDialog<UseregBalance>(
        title: '网络自助用量与余额',
        width: metrics.width,
        height: metrics.height,
        load: () => _readNetworkRuntime(
          ref,
        ).then((runtime) => runtime.loadUseregBalance()),
        errorMessage: _serviceActionErrorMessage,
        onSessionExpired: () => unawaited(_showUseregLoginDialog(context, ref)),
        contentBuilder: (_, balance) => _WorkspaceFacts(
          headline: balance.accountBalance,
          caption: '网络账户余额',
          facts: {
            '套餐': balance.productName,
            '已用流量': balance.usedBytes,
            '已用时长': balance.usedSeconds,
            '结算日期': balance.settlementDate,
          },
        ),
        );
      },
    );
  }

  Future<void> _showUseregDevices(
    BuildContext context,
    WidgetRef ref,
    ServiceItem service,
  ) async {
    await showServicePage<void>(
      context: context,
      builder: (_) => _UseregDevicesDialog(
        runtimeFuture: _readNetworkRuntime(ref),
        onChanged: () => ref.invalidate(serviceCatalogRepositoryProvider),
        onSessionExpired: () => unawaited(_showUseregLoginDialog(context, ref)),
      ),
    );
  }

  Future<void> _showTunetStatus(
    BuildContext context,
    WidgetRef ref,
    ServiceItem service, {
    bool allowDisconnect = false,
  }) async {
    await showServicePage<void>(
      context: context,
      builder: (_) => _TunetStatusDialog(
        runtimeFuture: _readNetworkRuntime(ref),
        allowDisconnect: allowDisconnect,
        onChanged: () => ref.invalidate(serviceCatalogRepositoryProvider),
        onSessionExpired: () => unawaited(_showTunetLoginDialog(context, ref)),
      ),
    );
  }

  /// Reads the real INFO news feed through the authenticated Rust session.
  /// The article link and session cookies stay inside Rust; selecting an item
  /// asks Rust for the normalized detail record rather than opening an
  /// unauthenticated web page from Flutter.
  Future<void> _showInfoNews(
    BuildContext context,
    WidgetRef ref,
    ServiceItem service,
  ) async {
    await showServicePage<void>(
      context: context,
      builder: (_) => _InfoNewsDialog(
        gatewayFuture: _readInfoRuntime(ref),
        onRequestError: (_) => ref.invalidate(serviceCatalogRepositoryProvider),
        onSessionExpired: () =>
            unawaited(_connectServiceSession(context, ref, service)),
      ),
    );
  }

  /// Reads Learn's real course list first, then asks Rust for announcements
  /// using the selected ID returned by that list. This route is deliberately
  /// separate from INFO news because the two services have different sessions,
  /// CSRF contracts, and response DTOs.
  Future<void> _showLearnAnnouncements(
    BuildContext context,
    WidgetRef ref,
    ServiceItem service,
  ) async {
    await showServicePage<void>(
      context: context,
      builder: (_) => LearnAnnouncementsDialog(
        gatewayFuture: _readLearnAnnouncementsRuntime(ref),
        onRequestError: (_) => ref.invalidate(serviceCatalogRepositoryProvider),
        onSessionExpired: () =>
            unawaited(_connectServiceSession(context, ref, service)),
      ),
    );
  }

  Future<void> _showLearnCourses(
    BuildContext context,
    WidgetRef ref,
    ServiceItem service,
  ) async {
    await showServicePage<void>(
      context: context,
      builder: (dialogContext) {
        final metrics = _responsiveDialogMetrics(
          dialogContext,
          minWidth: 520,
          maxWidth: 840,
          widthFraction: 0.68,
          minHeight: 400,
          maxHeight: 640,
          heightFraction: 0.70,
        );
        return ServiceActionDialog<LearnCourseList>(
        title: '网络学堂课程',
        width: metrics.width,
        height: metrics.height,
        load: () => _readLearnAnnouncementsRuntime(ref).then((runtime) async {
          final payload = runtime is ThuKitWorkspaceAdapter
              ? await runtime
                    .loadLearnCourseList()
              : learnCourseListFromLegacy(await runtime.loadLearnCourses());
          return validateLearnCourseList(payload);
        }),
        peekCached: () async {
          try {
            final runtime = await _readLearnAnnouncementsRuntime(ref);
            if (runtime case final ThuKitWorkspaceAdapter swr) {
              return validateLearnCourseList(
                await swr.loadLearnCoursesWithPolicy(
                  RuntimeReadPolicy.cacheOnly,
                ),
              );
            }
          } on Object {
            return null;
          }
          return null;
        },
        refresh: () =>
            _readLearnAnnouncementsRuntime(ref).then((runtime) async {
              if (runtime case final ThuKitWorkspaceAdapter swr) {
                return validateLearnCourseList(
                  await swr.loadLearnCoursesWithPolicy(
                    RuntimeReadPolicy.refresh,
                  ),
                );
              }
              final payload = runtime is ThuKitWorkspaceAdapter
                  ? await runtime
                        .loadLearnCourseList()
                  : learnCourseListFromLegacy(await runtime.loadLearnCourses());
              return validateLearnCourseList(payload);
            }),
        errorMessage: _serviceActionErrorMessage,
        onSessionExpired: () =>
            unawaited(_connectServiceSession(context, ref, service)),
        onError: (_) => _synchronizeServiceSession(ref),
        contentBuilder: (_, payload) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _WorkspaceProvenanceNotice(
              source: payload.source,
              status: payload.status,
              prefix: '课程列表',
              generatedAt: payload.generatedAt,
              error: payload.error,
            ),
            Expanded(
              child: payload.courses.isEmpty
                  ? const ServiceActionEmptyView(
                      title: '当前没有课程',
                      message: '当前学期没有可显示的课程',
                    )
                  : _WorkspaceCourses(courses: payload.courses, onOpen: null),
            ),
          ],
        ),
        );
      },
    );
  }

  Future<void> _showLearnCalendar(
    BuildContext context,
    WidgetRef ref,
    ServiceItem service,
  ) async {
    try {
      if (!context.mounted) return;
      await showServicePage<void>(
        context: context,
        builder: (_) => LearnTermCalendarDialog(
          onRequestError: (_) =>
              ref.invalidate(serviceCatalogRepositoryProvider),
          onSessionExpired: () =>
              unawaited(_connectServiceSession(context, ref, service)),
        ),
      );
    } on Object catch (error) {
      _reportActionError(ref, error);
    }
  }

  Future<void> _showSchoolCalendar(
    BuildContext context,
    WidgetRef ref,
    ServiceItem service,
  ) async {
    try {
      if (!context.mounted) return;
      await showServicePage<void>(
        context: context,
        builder: (_) => SchoolCalendarPage(
          onRequestError: (_) =>
              ref.invalidate(serviceCatalogRepositoryProvider),
          onSessionExpired: () =>
              unawaited(_connectServiceSession(context, ref, service)),
        ),
      );
    } on Object catch (error) {
      _reportActionError(ref, error);
    }
  }

  Future<ThuKitWorkspaceAdapter> _readInfoRuntime(WidgetRef ref) async {
    final runtime = await ref.read(thuKitWorkspaceAdapterProvider.future);
    return runtime;
  }

  Future<ThuKitWorkspaceAdapter> _readLearnAnnouncementsRuntime(
    WidgetRef ref,
  ) async {
    final runtime = await ref.read(thuKitWorkspaceAdapterProvider.future);
    return runtime;
  }

  Future<ThuKitWorkspaceAdapter> _readNetworkRuntime(WidgetRef ref) async {
    final runtime = await ref.read(thuKitWorkspaceAdapterProvider.future);
    return runtime;
  }

  Future<ThuKitWorkspaceAdapter> _readServiceSessionRuntime(
    WidgetRef ref,
  ) async {
    final runtime = await ref.read(thuKitWorkspaceAdapterProvider.future);
    return runtime;
  }

  Future<ServiceItem?> _runtimeService(
    ThuKitWorkspaceAdapter runtime,
    String serviceId,
  ) async {
    final catalog = await runtime.serviceCatalog();
    for (final service in ServiceCatalogMapper.fromBridge(catalog)) {
      if (service.id == serviceId) {
        return service;
      }
    }
    return null;
  }

  bool _isUsableService(ServiceItem service) {
    return service.status == ServiceStatus.available ||
        service.status == ServiceStatus.degraded;
  }

  String _serviceNotReadyMessage(String title, ServiceItem? service) {
    if (service == null) {
      return '$title服务目录未返回该服务，会话结果无法确认';
    }
    return '$title当前状态为“${service.resolvedStatusLabel}”，服务会话结果未确认';
  }

  Future<void> _connectServiceSession(
    BuildContext context,
    WidgetRef ref,
    ServiceItem service,
  ) async {
    try {
      final auth = await _ensureUnifiedCampusSession(
        context,
        ref,
        service.id,
      );
      if (!context.mounted) return;
      if (auth.requiresSecondFactor ||
          auth.phase == CampusAuthPhase.signedOut) {
        return;
      }
      if (!auth.isAuthenticated) {
        _showMessage(auth.error ?? '统一认证已过期，请先重新登录');
        return;
      }
      if (auth.error case final error? when _trimmedText(error).isNotEmpty) {
        _showMessage(_trimmedText(error));
        return;
      }
      final runtime = await _readServiceSessionRuntime(ref);
      final actual = await _runtimeService(runtime, service.id);
      if (!context.mounted) return;
      if (actual == null || !_isUsableService(actual)) {
        _showMessage(_serviceNotReadyMessage(service.title, actual));
        return;
      }
      _showMessage('${service.title}已连接');
    } on Object catch (error) {
      if (context.mounted) {
        _showMessage(_serviceActionErrorMessage(error));
      }
    }
  }

  ({String username, bool isSaved}) _resolvePreferredNetworkUsername(
    WidgetRef ref, {
    String? savedSelfServiceUsername,
  }) {
    final saved = savedSelfServiceUsername?.trim() ?? '';
    if (saved.isNotEmpty) {
      return (username: saved, isSaved: true);
    }
    // Network self-service (usereg) and TUNet/SRun expect the English
    // account username (from AUTHWEB), not the 10-digit student ID.
    final englishUsername =
        ref.read(infoUserProfileProvider).value?.username?.trim() ?? '';
    return (username: englishUsername, isSaved: false);
  }

  Future<void> _showTunetLoginDialog(
    BuildContext context,
    WidgetRef ref,
  ) async {
    final savedSelfServiceUsername =
        ref.read(campusAccountSessionsProvider).value?.selfService.username;
    final preferredNetwork = _resolvePreferredNetworkUsername(
      ref,
      savedSelfServiceUsername: savedSelfServiceUsername,
    );
    final usernameController = TextEditingController(
      text: preferredNetwork.username,
    );
    final passwordController = TextEditingController();
    var openUseregAfterClose = false;
    final status = await showServicePage<CampusRuntimeStatus>(
      context: context,
      builder: (dialogContext) {
        var isSubmitting = false;
        String? errorMessage;

        return StatefulBuilder(
          builder: (context, setState) {
            Future<void> submit() async {
              final username = usernameController.text.trim();
              final password = passwordController.text;
              if (username.isEmpty || password.isEmpty) {
                setState(() => errorMessage = '请输入校园网账号和密码');
                return;
              }
              setState(() {
                isSubmitting = true;
                errorMessage = null;
              });
              try {
                final runtime = await _readServiceSessionRuntime(ref);
                final result = await runtime.loginTunet(
                  username: username,
                  password: password,
                );
                if (result.error case final error?
                    when _trimmedText(error).isNotEmpty) {
                  ref.invalidate(serviceCatalogRepositoryProvider);
                  if (dialogContext.mounted) {
                    setState(() => errorMessage = runtimeErrorMessage(error));
                  }
                  return;
                }
                // The service itself is available for read-only portal
                // status even without SRun login. Only the logout capability
                // proves that this Runtime owns an account-bound SRun session.
                final actual = await _runtimeService(runtime, 'tunet');
                if (!isTunetLoginConfirmed(result, actual)) {
                  ref.invalidate(serviceCatalogRepositoryProvider);
                  if (dialogContext.mounted) {
                    setState(
                      () =>
                          errorMessage = _serviceNotReadyMessage('校园网', actual),
                    );
                  }
                  return;
                }
                if (dialogContext.mounted) {
                  Navigator.of(dialogContext).pop(result);
                }
              } on Object catch (error) {
                ref.invalidate(serviceCatalogRepositoryProvider);
                if (dialogContext.mounted) {
                  setState(() => errorMessage = runtimeErrorMessage(error));
                }
              } finally {
                if (dialogContext.mounted) {
                  setState(() => isSubmitting = false);
                }
              }
            }

            final metrics = _responsiveDialogMetrics(
              dialogContext,
              minWidth: 340,
              maxWidth: 480,
              widthFraction: 0.44,
            );
            return ServiceFeatureFrame(
              title: const Text('登录 TUNet 门户'),
              content: SizedBox(
                width: metrics.width,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Align(
                      alignment: Alignment.centerLeft,
                      child: Text(
                        '此入口只用于 TUNet 网页门户认证，不会设置或登录 Tsinghua-Secure Wi-Fi。已在系统 Wi-Fi 设置中连接 Tsinghua-Secure 时，可直接查看门户状态；Wi-Fi 的 802.1X 密码可能与 TUNet、网络自助密码不同。查询流量、余额或设备请使用网络自助。',
                      ),
                    ),
                    const SizedBox(height: 4),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: ThudoButton(
                        variant: FButtonVariant.ghost,
                        size: FButtonSizeVariant.sm,
                        onPress: isSubmitting
                            ? null
                            : () {
                                openUseregAfterClose = true;
                                Navigator.of(dialogContext).pop();
                              },
                        prefix: const Icon(Icons.open_in_new, size: 16),
                        child: const Text('转到网络自助（图片验证码）'),
                      ),
                    ),
                    const SizedBox(height: 12),
                    ThudoTextField(
                      controller: usernameController,
                      autofocus: true,
                      enabled: !isSubmitting,
                      label: const Text('TUNet 门户账号'),
                    ),
                    const SizedBox(height: 10),
                    ThudoTextField(
                      controller: passwordController,
                      enabled: !isSubmitting,
                      obscureText: true,
                      label: const Text('TUNet 门户密码'),
                      onSubmitted: isSubmitting ? null : (_) => submit(),
                    ),
                    if (errorMessage case final message?) ...[
                      const SizedBox(height: 8),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: Text(
                          message,
                          style: TextStyle(
                            color: Theme.of(context).colorScheme.error,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              actions: [
                ThudoButton(
                  variant: FButtonVariant.ghost,
                  onPress: isSubmitting
                      ? null
                      : () => Navigator.of(dialogContext).pop(),
                  child: const Text('取消'),
                ),
                ThudoButton(
                  variant: FButtonVariant.primary,
                  onPress: isSubmitting ? null : submit,
                  child: isSubmitting
                      ? const ThudoActivityIndicator(size: 18, label: '正在登录')
                      : const Text('登录'),
                ),
              ],
            );
          },
        );
      },
    );
    usernameController.dispose();
    passwordController.dispose();

    if (openUseregAfterClose && context.mounted) {
      await _showUseregLoginDialog(context, ref);
      return;
    }

    if (status != null) {
      ref.invalidate(serviceCatalogRepositoryProvider);
      if (context.mounted) {
        _showMessage('校园网登录状态已确认');
      }
    }
  }

  Future<NetworkLoginEntryResult> _openNetworkLoginFromLoginPage(
    WidgetRef ref,
  ) async {
    final context = _navigatorKey.currentContext;
    if (context == null) return NetworkLoginEntryResult.handled;
    try {
      final sessions = await ref.read(campusAccountSessionsProvider.future);
      if (!context.mounted) return NetworkLoginEntryResult.handled;
      // Use Rust's local session evidence; opening this entry must not start
      // authentication or fetch a captcha before campus access is available.
      if (sessions.selfService.requiresIdentity) {
        return NetworkLoginEntryResult.campusLoginRequired;
      }
      await _showUseregLoginDialog(context, ref);
    } on Object catch (error) {
      if (ref.context.mounted) _reportActionError(ref, error);
    }
    return NetworkLoginEntryResult.handled;
  }

  Future<void> _showUseregLoginDialog(
    BuildContext context,
    WidgetRef ref,
  ) async {
    try {
      await ref
          .read(_useregLoginRouteGuardProvider)
          .open(() => _showSingleUseregLoginPage(context, ref));
    } on Object catch (error) {
      if (ref.context.mounted) _reportActionError(ref, error);
    }
  }

  Future<void> _showSingleUseregLoginPage(
    BuildContext context,
    WidgetRef ref,
  ) async {
    final sessions = ref.read(campusAccountSessionsProvider).value;
    if (!context.mounted) return;
    final preferredUsereg = _resolvePreferredNetworkUsername(
      ref,
      savedSelfServiceUsername: sessions?.selfService.username,
    );
    final status = await showServicePage<AuthStatus>(
      context: context,
      builder: (_) => UseregLoginPage(
        initialUsername: preferredUsereg.username,
        autoFetchCaptcha: preferredUsereg.isSaved,
        onSessionChanged: () {
          if (ref.context.mounted) {
            ref.invalidate(campusAccountSessionsProvider);
            ref.invalidate(serviceCatalogRepositoryProvider);
          }
        },
      ),
    );

    if (status == null || !context.mounted) {
      return;
    }
    // USEREG has its own service session.  The returned status describes the
    // primary identity runtime and may legitimately be `signed_out`; the
    // catalog proof below is the only success criterion for this action.
    try {
      final runtime = await _readServiceSessionRuntime(ref);
      final actual = await _runtimeService(runtime, 'usereg');
      final runtimeStatus = await runtime.status();
      if (!isCampusServiceLoginConfirmed(runtimeStatus, actual)) {
        ref.invalidate(serviceCatalogRepositoryProvider);
        _showMessage(_serviceNotReadyMessage('网络自助', actual));
        return;
      }
      ref.invalidate(serviceCatalogRepositoryProvider);
      _showMessage('网络自助登录状态已确认');
    } on Object catch (error) {
      _reportActionError(ref, error);
    }
  }

  Future<ThuKitWorkspaceAdapter> _readRuntime(WidgetRef ref) async {
    final runtime = await ref.read(thuKitWorkspaceAdapterProvider.future);
    return runtime;
  }

  Future<RegistrarReadRepository?> _readRegistrarRepository(
    WidgetRef ref,
  ) async {
    try {
      final client = await ref.read(thuKitClientProvider.future);
      return RegistrarReadRepository(gateway: ThuKitRegistrarGateway(client));
    } on Object catch (error) {
      _reportActionError(ref, error);
      return null;
    }
  }

  Future<ThuKitWorkspaceAdapter> _readClassroomRuntime(WidgetRef ref) async {
    final runtime = await ref.read(thuKitWorkspaceAdapterProvider.future);
    return runtime;
  }

  Future<ThuKitWorkspaceAdapter> _readElectricityRuntime(
    WidgetRef ref,
  ) async {
    final runtime = await ref.read(thuKitWorkspaceAdapterProvider.future);
    return runtime;
  }

  Future<void> _showLibrarySeatDialog(
    BuildContext context,
    WidgetRef ref,
    ServiceItem service,
  ) async {
    await showServicePage<void>(
      context: context,
      builder: (_) => _LibrarySeatDialog(
        runtimeFuture: _readRuntime(ref),
        onSessionChanged: () => _synchronizeServiceSession(ref),
        onSessionExpired: () =>
            unawaited(_connectServiceSession(context, ref, service)),
      ),
    );
  }

  Future<void> _showClassroom(
    BuildContext context,
    WidgetRef ref,
    ServiceItem service,
  ) async {
    await showServicePage<void>(
      context: context,
      builder: (_) => _ClassroomDialog(
        runtimeFuture: _readClassroomRuntime(ref),
        onSessionChanged: () => _synchronizeServiceSession(ref),
        onSessionExpired: () =>
            unawaited(_connectServiceSession(context, ref, service)),
      ),
    );
  }

  Future<void> _showElectricityRemainder(
    BuildContext context,
    WidgetRef ref,
    ServiceItem service,
  ) async {
    await showServicePage<void>(
      context: context,
      builder: (dialogContext) {
        final metrics = _responsiveDialogMetrics(
          dialogContext,
          minWidth: 440,
          maxWidth: 640,
          widthFraction: 0.54,
          minHeight: 240,
          maxHeight: 380,
          heightFraction: 0.44,
        );
        _ElectricityRemainderDisplay toDisplay(
          ElectricityRemainderResult result,
        ) => _ElectricityRemainderDisplay(
          remainder: ElectricityRemainder(
            remainder: result.remainder,
            updateTime: result.updateTime,
          ),
          source: result.source,
          status: result.status,
          generatedAt: result.generatedAt,
          error: result.error,
        );
        return ServiceActionDialog<_ElectricityRemainderDisplay>(
          title: '宿舍电费余额',
          width: metrics.width,
          height: metrics.height,
          load: () async {
            final runtime = await _readElectricityRuntime(ref);
            final sourceAware =
                runtime;
            if (sourceAware != null) {
              return toDisplay(
                validateElectricityRemainderResult(
                  await sourceAware.loadElectricityRemainderResult(),
                ),
              );
            }
            return _ElectricityRemainderDisplay(
              remainder: await runtime.loadElectricityRemainder(),
            );
          },
          peekCached: () async {
            try {
              final runtime = await _readElectricityRuntime(ref);
              if (runtime case final ThuKitWorkspaceAdapter swr) {
                return toDisplay(
                  validateElectricityRemainderResult(
                    await swr.loadElectricityRemainderWithPolicy(
                      RuntimeReadPolicy.cacheOnly,
                    ),
                  ),
                );
              }
            } on Object {
              return null;
            }
            return null;
          },
          refresh: () async {
            final runtime = await _readElectricityRuntime(ref);
            if (runtime case final ThuKitWorkspaceAdapter swr) {
              return toDisplay(
                validateElectricityRemainderResult(
                  await swr.loadElectricityRemainderWithPolicy(
                    RuntimeReadPolicy.refresh,
                  ),
                ),
              );
            }
            final sourceAware =
                runtime;
            if (sourceAware != null) {
              return toDisplay(
                validateElectricityRemainderResult(
                  await sourceAware.loadElectricityRemainderResult(),
                ),
              );
            }
            return _ElectricityRemainderDisplay(
              remainder: await runtime.loadElectricityRemainder(),
            );
          },
        errorMessage: _serviceActionErrorMessage,
        onSessionExpired: () =>
            unawaited(_connectServiceSession(context, ref, service)),
        onError: (_) => _synchronizeServiceSession(ref),
        contentBuilder: (_, display) => _WorkspaceElectricityRemainder(
          remainder: display.remainder,
          source: display.source,
          status: display.status,
          generatedAt: display.generatedAt,
          error: display.error,
        ),
        );
      },
    );
  }

  Future<void> _showElectricityHistory(
    BuildContext context,
    WidgetRef ref,
    ServiceItem service,
  ) async {
    await showServicePage<void>(
      context: context,
      builder: (dialogContext) {
        final metrics = _responsiveDialogMetrics(
          dialogContext,
          minWidth: 520,
          maxWidth: 840,
          widthFraction: 0.68,
          minHeight: 400,
          maxHeight: 640,
          heightFraction: 0.70,
        );
        _ElectricityHistoryDisplay toDisplay(
          ElectricityPaymentHistoryResult result,
        ) => _ElectricityHistoryDisplay(
          history: ElectricityPaymentHistory(
            records: result.records,
            empty: result.empty,
          ),
          source: result.source,
          status: result.status,
          generatedAt: result.generatedAt,
          error: result.error,
        );
        return ServiceActionDialog<_ElectricityHistoryDisplay>(
          title: '宿舍电费缴费记录',
          width: metrics.width,
          height: metrics.height,
          load: () async {
            final runtime = await _readElectricityRuntime(ref);
            final sourceAware =
                runtime;
            if (sourceAware != null) {
              return toDisplay(
                validateElectricityPaymentHistoryResult(
                  await sourceAware.loadElectricityPaymentHistoryResult(),
                ),
              );
            }
            final history = await runtime.loadElectricityPaymentHistory();
            if (history.records.isEmpty && !history.empty) {
              throw StateError('电费缴费记录响应未确认');
            }
            return _ElectricityHistoryDisplay(history: history);
          },
          peekCached: () async {
            try {
              final runtime = await _readElectricityRuntime(ref);
              if (runtime case final ThuKitWorkspaceAdapter swr) {
                return toDisplay(
                  validateElectricityPaymentHistoryResult(
                    await swr.loadElectricityHistoryWithPolicy(
                      RuntimeReadPolicy.cacheOnly,
                    ),
                  ),
                );
              }
            } on Object {
              return null;
            }
            return null;
          },
          refresh: () async {
            final runtime = await _readElectricityRuntime(ref);
            if (runtime case final ThuKitWorkspaceAdapter swr) {
              return toDisplay(
                validateElectricityPaymentHistoryResult(
                  await swr.loadElectricityHistoryWithPolicy(
                    RuntimeReadPolicy.refresh,
                  ),
                ),
              );
            }
            final sourceAware =
                runtime;
            if (sourceAware != null) {
              return toDisplay(
                validateElectricityPaymentHistoryResult(
                  await sourceAware.loadElectricityPaymentHistoryResult(),
                ),
              );
            }
            final history = await runtime.loadElectricityPaymentHistory();
            if (history.records.isEmpty && !history.empty) {
              throw StateError('电费缴费记录响应未确认');
            }
            return _ElectricityHistoryDisplay(history: history);
          },
        errorMessage: _serviceActionErrorMessage,
        onSessionExpired: () =>
            unawaited(_connectServiceSession(context, ref, service)),
        onError: (_) => _synchronizeServiceSession(ref),
        contentBuilder: (_, display) => _WorkspaceElectricityHistory(
          history: display.history,
          source: display.source,
          status: display.status,
          generatedAt: display.generatedAt,
          error: display.error,
        ),
        );
      },
    );
  }

  Future<void> _showCampusCardAccount(
    BuildContext context,
    WidgetRef ref,
    ServiceItem service,
  ) async {
    await showServicePage<void>(
      context: context,
      builder: (_) {
        void onSessionExpired() {
          unawaited(_connectServiceSession(context, ref, service));
        }

        return FutureBuilder<ThuKitWorkspaceAdapter>(
          future: _readRuntime(ref),
          builder: (context, snapshot) {
            if (snapshot.hasError) {
              return ServiceActionErrorView(
                message: _serviceActionErrorMessage(snapshot.error!),
                onRetry: () => Navigator.of(context).maybePop(),
              );
            }
            if (!snapshot.hasData) {
              return const ServiceActionLoadingView();
            }
            final runtime = snapshot.requireData;
            final metrics = _responsiveDialogMetrics(
              context,
              minWidth: 460,
              maxWidth: 700,
              widthFraction: 0.58,
              minHeight: 320,
              maxHeight: 500,
              heightFraction: 0.56,
            );
            final sourceAware = runtime;
            if (sourceAware != null) {
              final swrCard = runtime;
              return ServiceActionDialog<CampusCardAccountResult>(
                title: '校园卡账户',
                width: metrics.width,
                height: metrics.height,
                load: () async => validateCampusCardAccountResult(
                  await readCampusCardWithVerification(
                    context,
                    runtime,
                    sourceAware.loadCampusCardAccountResult,
                  ),
                ),
                peekCached: swrCard == null
                    ? null
                    : () async {
                        try {
                          return validateCampusCardAccountResult(
                            await swrCard.loadCampusCardAccountWithPolicy(
                              RuntimeReadPolicy.cacheOnly,
                            ),
                          );
                        } on Object {
                          return null;
                        }
                      },
                refresh: swrCard == null
                    ? null
                    : () async => validateCampusCardAccountResult(
                        await readCampusCardWithVerification(
                          context,
                          runtime,
                          () => swrCard.loadCampusCardAccountWithPolicy(
                            RuntimeReadPolicy.refresh,
                          ),
                        ),
                      ),
                errorMessage: _serviceActionErrorMessage,
                onSessionExpired: onSessionExpired,
                onError: (_) => _synchronizeServiceSession(ref),
                contentBuilder: (_, result) =>
                    _WorkspaceCampusCardAccount(result: result),
              );
            }
            return ServiceActionDialog<CampusCardAccount>(
              title: '校园卡账户',
              width: metrics.width,
              height: metrics.height,
              load: () => readCampusCardWithVerification(
                context,
                runtime,
                runtime.loadCampusCardAccount,
              ),
              errorMessage: _serviceActionErrorMessage,
              onSessionExpired: onSessionExpired,
              onError: (_) => _synchronizeServiceSession(ref),
              contentBuilder: (_, account) => _WorkspaceFacts(
                headline: _formatCents(account.balanceCents),
                caption: '账户余额',
                facts: {
                  '持卡人': account.displayName,
                  '部门': account.departmentName,
                  '卡状态': account.cardStatus,
                  '生效时间': account.effectiveAt,
                  '有效期至': account.validUntil,
                  '日限额': _formatCents(account.dailyLimitCents),
                  '单笔限额': _formatCents(account.oneTimeLimitCents),
                  '最近交易': account.lastTransactionAt,
                },
              ),
            );
          },
        );
      },
    );
  }

  Future<void> _showCampusCardTransactions(
    BuildContext context,
    WidgetRef ref,
    ServiceItem service,
  ) async {
    final end = DateTime.now();
    final start = end.subtract(const Duration(days: 7));
    final startDate = _dateText(start);
    final endDate = _dateText(end);
    await showServicePage<void>(
      context: context,
      builder: (dialogContext) {
        final metrics = _responsiveDialogMetrics(
          dialogContext,
          minWidth: 500,
          maxWidth: 820,
          widthFraction: 0.66,
          minHeight: 380,
          maxHeight: 620,
          heightFraction: 0.68,
        );
        _CampusCardTransactionsDisplay toDisplay(
          CampusCardTransactionsResult result,
        ) => _CampusCardTransactionsDisplay(
          report: CampusCardTransactionReport(
            transactions: result.transactions,
          ),
          source: result.source,
          status: result.status,
          generatedAt: result.generatedAt,
          error: result.error,
        );
        return ServiceActionDialog<_CampusCardTransactionsDisplay>(
          title: '校园卡流水（$startDate 至 $endDate）',
          width: metrics.width,
          height: metrics.height,
          load: () async {
            final runtime = await _readRuntime(ref);
            if (!context.mounted) throw StateError('校园卡页面已关闭');
            final sourceAware =
                runtime;
            if (sourceAware != null) {
              return toDisplay(
                validateCampusCardTransactionsResult(
                  await readCampusCardWithVerification(
                    context,
                    runtime,
                    () => sourceAware.loadCampusCardTransactionsResult(
                      startDate: startDate,
                      endDate: endDate,
                    ),
                  ),
                  startDate: startDate,
                  endDate: endDate,
                ),
              );
            }
            return _CampusCardTransactionsDisplay(
              report: await readCampusCardWithVerification(
                context,
                runtime,
                () => runtime.loadCampusCardTransactions(
                  startDate: startDate,
                  endDate: endDate,
                ),
              ),
            );
          },
          peekCached: () async {
            try {
              final runtime = await _readRuntime(ref);
              if (runtime case final ThuKitWorkspaceAdapter swr) {
                return toDisplay(
                  validateCampusCardTransactionsResult(
                    await swr.loadCampusCardTransactionsWithPolicy(
                      startDate: startDate,
                      endDate: endDate,
                      policy: RuntimeReadPolicy.cacheOnly,
                    ),
                    startDate: startDate,
                    endDate: endDate,
                  ),
                );
              }
            } on Object {
              return null;
            }
            return null;
          },
          refresh: () async {
            final runtime = await _readRuntime(ref);
            if (!context.mounted) throw StateError('校园卡页面已关闭');
            if (runtime case final ThuKitWorkspaceAdapter swr) {
              return toDisplay(
                validateCampusCardTransactionsResult(
                  await readCampusCardWithVerification(
                    context,
                    runtime,
                    () => swr.loadCampusCardTransactionsWithPolicy(
                      startDate: startDate,
                      endDate: endDate,
                      policy: RuntimeReadPolicy.refresh,
                    ),
                  ),
                  startDate: startDate,
                  endDate: endDate,
                ),
              );
            }
            final sourceAware =
                runtime;
            if (sourceAware != null) {
              return toDisplay(
                validateCampusCardTransactionsResult(
                  await readCampusCardWithVerification(
                    context,
                    runtime,
                    () => sourceAware.loadCampusCardTransactionsResult(
                      startDate: startDate,
                      endDate: endDate,
                    ),
                  ),
                  startDate: startDate,
                  endDate: endDate,
                ),
              );
            }
            return _CampusCardTransactionsDisplay(
              report: await readCampusCardWithVerification(
                context,
                runtime,
                () => runtime.loadCampusCardTransactions(
                  startDate: startDate,
                  endDate: endDate,
                ),
              ),
            );
          },
        errorMessage: _serviceActionErrorMessage,
        onSessionExpired: () =>
            unawaited(_connectServiceSession(context, ref, service)),
        onError: (_) => _synchronizeServiceSession(ref),
        contentBuilder: (_, display) => _WorkspaceTransactionReport(
          report: display.report,
          source: display.source,
          status: display.status,
          generatedAt: display.generatedAt,
          error: display.error,
        ),
        );
      },
    );
  }

  void _showMessage(String message) {
    final navContext = _navigatorKey.currentContext;
    if (navContext != null && navContext.mounted) {
      showThudoToast(navContext, message);
    }
  }

  void _reportActionError(WidgetRef ref, Object error) {
    // A failed read can also mean that Rust expired the service session. Ask
    // the catalog to re-read its coarse state before showing the sanitized
    // error, so the next detail view cannot keep advertising stale actions.
    _synchronizeServiceSession(ref);
    _showMessage(_serviceActionErrorMessage(error));
  }

  FPlatformVariant get _foruiPlatform {
    return switch (defaultTargetPlatform) {
      TargetPlatform.android => .android,
      TargetPlatform.iOS => .iOS,
      TargetPlatform.windows => .windows,
      TargetPlatform.linux => .linux,
      TargetPlatform.macOS => .macOS,
      TargetPlatform.fuchsia => .fuchsia,
    };
  }
}

({double width, double? height}) _responsiveDialogMetrics(
  BuildContext context, {
  required double minWidth,
  required double maxWidth,
  double widthFraction = 0.72,
  double? minHeight,
  double? maxHeight,
  double heightFraction = 0.76,
}) {
  final viewport = MediaQuery.sizeOf(context);
  final safeMaxWidth = viewport.width > 312 ? viewport.width - 32 : 280.0;
  final upperW = maxWidth < safeMaxWidth ? maxWidth : safeMaxWidth;
  final lowerW = minWidth < upperW ? minWidth : upperW;
  final width = (viewport.width * widthFraction)
      .clamp(lowerW, upperW)
      .toDouble();

  double? height;
  if (minHeight != null && maxHeight != null) {
    final safeMaxHeight = viewport.height > 320 ? viewport.height - 96 : 224.0;
    final upperH = maxHeight < safeMaxHeight ? maxHeight : safeMaxHeight;
    final lowerH = minHeight < upperH ? minHeight : upperH;
    height = (viewport.height * heightFraction)
        .clamp(lowerH, upperH)
        .toDouble();
  }
  return (width: width, height: height);
}

class _TunetStatusDialog extends StatefulWidget {
  const _TunetStatusDialog({
    required this.runtimeFuture,
    required this.allowDisconnect,
    required this.onChanged,
    required this.onSessionExpired,
  });

  final Future<ThuKitWorkspaceAdapter> runtimeFuture;
  final bool allowDisconnect;
  final VoidCallback onChanged;
  final VoidCallback onSessionExpired;

  @override
  State<_TunetStatusDialog> createState() => _TunetStatusDialogState();
}

class _TunetStatusDialogState extends State<_TunetStatusDialog> {
  ThuKitWorkspaceAdapter? _runtime;
  TunetNetworkStatus? _status;
  String? _errorMessage;
  var _isBusy = false;
  var _generation = 0;

  @override
  void initState() {
    super.initState();
    Future<void>.microtask(_reload);
  }

  Future<void> _reload() async {
    if (_isBusy) {
      return;
    }
    final generation = ++_generation;
    setState(() {
      _isBusy = true;
      _errorMessage = null;
    });
    try {
      _runtime ??= await widget.runtimeFuture;
      final status = await _runtime!.loadTunetStatus();
      if (!mounted || generation != _generation) {
        return;
      }
      setState(() {
        _status = status;
        _errorMessage = null;
      });
    } on Object catch (error) {
      widget.onChanged();
      if (!mounted || generation != _generation) {
        return;
      }
      setState(() => _errorMessage = runtimeErrorMessage(error));
    } finally {
      if (mounted && generation == _generation) {
        setState(() => _isBusy = false);
      }
    }
  }

  Future<void> _disconnect() async {
    final status = _status;
    final runtime = _runtime;
    if (_isBusy ||
        status == null ||
        runtime == null ||
        !status.online ||
        status.state != 'online') {
      return;
    }
    final confirmed = await showThudoDialog<bool>(
      context: context,
      builder: (confirmContext) => ThudoDialog(
        title: const Text('退出 TUNet 门户'),
        body: const Text(
          '确定退出当前 TUNet 网页门户会话吗？此操作不会断开 Tsinghua-Secure Wi-Fi。',
        ),
        actions: [
          ThudoButton(
            variant: FButtonVariant.ghost,
            onPress: () => Navigator.of(confirmContext).pop(),
            child: const Text('取消'),
          ),
          ThudoButton(
            variant: FButtonVariant.destructive,
            onPress: () => Navigator.of(confirmContext).pop(true),
            child: const Text('断开'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) {
      return;
    }
    setState(() {
      _isBusy = true;
      _errorMessage = null;
    });
    try {
      final disconnected = await runtime.disconnectTunet();
      if (!disconnected.online && disconnected.state == 'offline') {
        if (mounted) {
          setState(() => _status = disconnected);
          widget.onChanged();
        }
        return;
      }
      if (mounted) {
        setState(() => _errorMessage = '校园网断开状态未确认，请刷新后重试');
      }
      widget.onChanged();
    } on Object catch (error) {
      widget.onChanged();
      if (mounted) {
        setState(() => _errorMessage = runtimeErrorMessage(error));
      }
    } finally {
      if (mounted) {
        setState(() => _isBusy = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final status = _status;
    final content = status == null && _errorMessage == null
        ? const ThudoDetailDialogSkeleton(minHeight: 220, lineCount: 4)
        : status == null
        ? ServiceActionErrorView(
            message: _errorMessage ?? '校园网状态未确认，请重试',
            sessionExpired: isServiceSessionProblem(_errorMessage ?? ''),
            onRetry: _reload,
          )
        : Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ThudoFixedProgressSlot(active: _isBusy),
              const SizedBox(height: 6),
              Expanded(
                child: _WorkspaceNetworkStatusCard(
                  status: status,
                  busy: _isBusy,
                  errorMessage: _errorMessage,
                ),
              ),
            ],
          );

    final metrics = _responsiveDialogMetrics(
      context,
      minWidth: 480,
      maxWidth: 760,
      widthFraction: 0.62,
      minHeight: 310,
      maxHeight: 460,
      heightFraction: 0.52,
    );
    return ServiceFeatureFrame(
      title: const Text('TUNet 门户状态'),
      content: SizedBox(
        width: metrics.width,
        height: metrics.height,
        child: content,
      ),
      actions: [
        if (isServiceSessionProblem(_errorMessage ?? ''))
          ThudoButton(
            variant: FButtonVariant.ghost,
            onPress: _isBusy
                ? null
                : () {
                    recoverServiceSession(context, widget.onSessionExpired);
                  },
            child: const Text('重新登录'),
          ),
        ThudoButton(
          variant: FButtonVariant.ghost,
          onPress: _isBusy ? null : _reload,
          child: const Text('刷新'),
        ),
        if (widget.allowDisconnect && status?.online == true)
          ThudoButton(
            variant: FButtonVariant.secondary,
            onPress: _isBusy ? null : _disconnect,
            child: const Text('断开'),
          ),
        const ServiceCloseButton(),
      ],
    );
  }
}

class _UseregDevicesDialog extends StatefulWidget {
  const _UseregDevicesDialog({
    required this.runtimeFuture,
    required this.onChanged,
    required this.onSessionExpired,
  });

  final Future<ThuKitWorkspaceAdapter> runtimeFuture;
  final VoidCallback onChanged;
  final VoidCallback onSessionExpired;

  @override
  State<_UseregDevicesDialog> createState() => _UseregDevicesDialogState();
}

class _UseregDevicesDialogState extends State<_UseregDevicesDialog> {
  ThuKitWorkspaceAdapter? _runtime;
  List<UseregDevice>? _devices;
  String? _errorMessage;
  var _isBusy = false;

  @override
  void initState() {
    super.initState();
    Future<void>.microtask(_reload);
  }

  Future<void> _reload() async {
    if (_isBusy) {
      return;
    }
    setState(() {
      _isBusy = true;
      _errorMessage = null;
    });
    try {
      _runtime ??= await widget.runtimeFuture;
      final devices = await _runtime!.loadUseregDevices();
      if (!mounted) {
        return;
      }
      setState(() {
        _devices = List<UseregDevice>.unmodifiable(devices);
        _errorMessage = null;
      });
    } on Object catch (error) {
      widget.onChanged();
      if (mounted) {
        setState(() => _errorMessage = runtimeErrorMessage(error));
      }
    } finally {
      if (mounted) {
        setState(() => _isBusy = false);
      }
    }
  }

  Future<void> _disconnect(UseregDevice device) async {
    final runtime = _runtime;
    if (_isBusy || runtime == null) {
      return;
    }
    final ip4 = _trimmedText(device.ip4);
    final ip6 = _trimmedText(device.ip6);
    final address = ip4.isEmpty ? ip6 : ip4;
    final confirmed = await showThudoDialog<bool>(
      context: context,
      builder: (confirmContext) => ThudoDialog(
        title: const Text('断开在线设备'),
        body: Text('确定断开 $address（${device.macSuffix}）吗？'),
        actions: [
          ThudoButton(
            variant: FButtonVariant.ghost,
            onPress: () => Navigator.of(confirmContext).pop(),
            child: const Text('取消'),
          ),
          ThudoButton(
            variant: FButtonVariant.destructive,
            onPress: () => Navigator.of(confirmContext).pop(true),
            child: const Text('断开'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) {
      return;
    }
    setState(() {
      _isBusy = true;
      _errorMessage = null;
    });
    try {
      final disconnectResult = await runtime.disconnectUseregDevice(
        index: device.index,
      );
      if (disconnectResult.error case final error?
          when _trimmedText(error).isNotEmpty) {
        throw StateError(_trimmedText(error));
      }
      final refreshed = await runtime.loadUseregDevices();
      if (refreshed.any((candidate) => _sameUseregDevice(candidate, device))) {
        throw StateError('设备断开状态未确认，请刷新后重试');
      }
      if (mounted) {
        setState(() => _devices = List<UseregDevice>.unmodifiable(refreshed));
        widget.onChanged();
      }
    } on Object catch (error) {
      widget.onChanged();
      if (mounted) {
        setState(() => _errorMessage = runtimeErrorMessage(error));
      }
    } finally {
      if (mounted) {
        setState(() => _isBusy = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final devices = _devices;
    final body = devices == null && _errorMessage == null
        ? const ThudoListSkeleton(itemCount: 4)
        : devices == null
        ? ServiceActionErrorView(
            message: _errorMessage ?? '在线设备未确认，请重试',
            sessionExpired: isServiceSessionProblem(_errorMessage ?? ''),
            onRetry: _reload,
          )
        : Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ThudoFixedProgressSlot(active: _isBusy),
              const SizedBox(height: 6),
              Expanded(
                child: devices.isEmpty
                    ? const ServiceActionEmptyView(
                        title: '当前没有在线设备',
                        message: '服务已确认当前没有在线设备',
                      )
                    : Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _WorkspaceMetricStrip(
                            items: [
                              _WorkspaceMetricData(
                                label: '在线设备',
                                value: '${devices.length}',
                                icon: Icons.devices_outlined,
                                accent: ThudoThemeExtension.of(context).success,
                              ),
                              _WorkspaceMetricData(
                                label: '可断开设备',
                                value: '${devices.length}',
                                icon: Icons.power_settings_new_outlined,
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          Expanded(
                            child: ListView.separated(
                              itemCount: devices.length,
                              separatorBuilder: (_, _) =>
                                  const SizedBox(height: 6),
                              itemBuilder: (_, index) {
                                final device = devices[index];
                                final ip4 = _trimmedText(device.ip4);
                                final ip6 = _trimmedText(device.ip6);
                                final address = ip4.isEmpty ? ip6 : ip4;
                                final metadata = [
                                  if (address.isNotEmpty) address,
                                  if (_trimmedText(device.loggedAt).isNotEmpty)
                                    _trimmedText(device.loggedAt),
                                  if (_trimmedText(
                                    device.authPermission,
                                  ).isNotEmpty)
                                    _trimmedText(device.authPermission),
                                  if (_trimmedText(device.macSuffix).isNotEmpty)
                                    'MAC · ${_trimmedText(device.macSuffix)}',
                                ].join(' · ');
                                return _WorkspaceRecordCard(
                                  icon: Icons.devices_other_outlined,
                                  title: '设备 ${device.index + 1}',
                                  subtitle: metadata.isEmpty ? '在线设备' : metadata,
                                  trailing: '',
                                  badge: const _WorkspaceStatusPill(
                                    label: '在线',
                                    positive: true,
                                    icon: Icons.wifi_rounded,
                                  ),
                                  trailingWidget: ThudoButton(
                                    variant: FButtonVariant.ghost,
                                    size: FButtonSizeVariant.sm,
                                    onPress: _isBusy
                                        ? null
                                        : () => _disconnect(device),
                                    child: const Text('断开'),
                                  ),
                                );
                              },
                            ),
                          ),
                          if (_errorMessage case final message?) ...[
                            const SizedBox(height: 8),
                            Text(
                              message,
                              style: TextStyle(
                                color: Theme.of(context).colorScheme.error,
                              ),
                            ),
                          ],
                        ],
                      ),
              ),
            ],
          );

    final metrics = _responsiveDialogMetrics(
      context,
      minWidth: 540,
      maxWidth: 860,
      widthFraction: 0.70,
      minHeight: 420,
      maxHeight: 680,
      heightFraction: 0.74,
    );
    return ServiceFeatureFrame(
      title: const Text('网络自助在线设备'),
      content: SizedBox(
        width: metrics.width,
        height: metrics.height,
        child: body,
      ),
      actions: [
        if (isServiceSessionProblem(_errorMessage ?? ''))
          ThudoButton(
            variant: FButtonVariant.ghost,
            onPress: _isBusy
                ? null
                : () {
                    recoverServiceSession(context, widget.onSessionExpired);
                  },
            child: const Text('重新登录'),
          ),
        ThudoButton(
          variant: FButtonVariant.ghost,
          onPress: _isBusy ? null : _reload,
          child: const Text('刷新'),
        ),
        const ServiceCloseButton(),
      ],
    );
  }
}

bool _sameUseregDevice(UseregDevice left, UseregDevice right) {
  return _trimmedText(left.ip4) == _trimmedText(right.ip4) &&
      _trimmedText(left.ip6) == _trimmedText(right.ip6) &&
      _trimmedText(left.loggedAt) == _trimmedText(right.loggedAt) &&
      _trimmedText(left.authPermission) == _trimmedText(right.authPermission) &&
      _trimmedText(left.macSuffix) == _trimmedText(right.macSuffix);
}

String _trimmedText(String? value) => value?.trim() ?? '';

List<_LibraryAreaChoice> _flattenLibraryAreaChoices(
  Iterable<LibraryArea> areas,
) {
  final choices = <_LibraryAreaChoice>[];
  final seen = <BigInt>{};

  void visit(Iterable<LibraryArea> current, String parentLabel) {
    for (final area in current) {
      if (area.id <= BigInt.zero || area.isValid == false) {
        continue;
      }
      final name = _trimmedText(area.name).isEmpty
          ? '未命名区域'
          : _trimmedText(area.name);
      final label = parentLabel.isEmpty ? name : '$parentLabel / $name';
      if (seen.add(area.id)) {
        choices.add(_LibraryAreaChoice(area: area, label: label));
      }
      visit(area.childAreas, label);
    }
  }

  visit(areas, '');
  return choices;
}

List<_LibraryAreaChoice> _directLibraryAreaChoices(
  Iterable<LibraryArea> areas,
) => [
  for (final area in areas)
    if (area.id > BigInt.zero && area.isValid != false)
      _LibraryAreaChoice(
        area: area,
        label: _trimmedText(area.name).isEmpty
            ? '未命名区域'
            : _trimmedText(area.name),
      ),
];

class _LibrarySeatDialog extends StatefulWidget {
  const _LibrarySeatDialog({
    required this.runtimeFuture,
    required this.onSessionChanged,
    required this.onSessionExpired,
  });

  final Future<ThuKitWorkspaceAdapter> runtimeFuture;
  final VoidCallback onSessionChanged;
  final VoidCallback onSessionExpired;

  @override
  State<_LibrarySeatDialog> createState() => _LibrarySeatDialogState();
}

class _LibrarySeatDialogState extends State<_LibrarySeatDialog> {
  ThuKitWorkspaceAdapter? _runtime;
  ThuKitWorkspaceAdapter? _directoryGateway;
  ThuKitWorkspaceAdapter? _seatDirectoryGateway;
  LibraryAreaTreeResult? _areaResult;
  LibraryDaySegmentsResult? _segmentResult;
  List<_LibraryAreaChoice> _libraries = const [];
  _LibraryAreaChoice? _selectedLibrary;
  List<_LibraryAreaChoice> _floors = const [];
  _LibraryAreaChoice? _selectedFloor;
  int _dayOffset = 0;
  List<_LibraryAreaChoice> _choices = const [];
  _LibraryAreaChoice? _selectedArea;
  List<LibraryDaySegment> _segments = const [];
  LibraryDaySegment? _selectedSegment;
  LibrarySeatAvailability? _availability;
  LibrarySeatBrowseResult? _seatResult;
  String? _errorMessage;
  String _errorScope = 'area';
  var _areaResponseReceived = false;
  var _segmentResponseReceived = false;
  var _isBusy = false;

  @override
  void initState() {
    super.initState();
    Future<void>.microtask(_initialize);
  }

  Future<void> _initialize() async {
    if (_isBusy) {
      return;
    }
    setState(() {
      _isBusy = true;
      _directoryGateway = null;
      _seatDirectoryGateway = null;
      _areaResult = null;
      _segmentResult = null;
      _libraries = const [];
      _selectedLibrary = null;
      _floors = const [];
      _selectedFloor = null;
      _choices = const [];
      _selectedArea = null;
      _segments = const [];
      _selectedSegment = null;
      _availability = null;
      _seatResult = null;
      _errorMessage = null;
      _areaResponseReceived = false;
      _segmentResponseReceived = false;
      _errorScope = 'area';
    });
    try {
      _runtime ??= await widget.runtimeFuture;
      final runtime = _runtime!;
      final sourceAware = runtime;
      final areaResult = sourceAware == null
          ? null
          : validateLibraryAreaTreeResult(
              await sourceAware.loadLibraryAreaTreeResult(),
            );
      final areas =
          areaResult?.areas ?? (await runtime.loadLibraryAreaTree()).areas;
      final hierarchy = runtime;
      final choices = hierarchy == null
          ? _flattenLibraryAreaChoices(areas)
          : _directLibraryAreaChoices(areas);
      if (!mounted) {
        return;
      }
      setState(() {
        _directoryGateway = sourceAware;
        _seatDirectoryGateway = hierarchy;
        _areaResult = areaResult;
        if (hierarchy == null) {
          _choices = List<_LibraryAreaChoice>.unmodifiable(choices);
          _selectedArea = choices.isEmpty ? null : choices.first;
        } else {
          _libraries = List<_LibraryAreaChoice>.unmodifiable(choices);
          _selectedLibrary = choices.isEmpty ? null : choices.first;
        }
        _areaResponseReceived = true;
      });
      if (choices.isEmpty) {
        return;
      }

      if (hierarchy == null) {
        try {
          final areaId = choices.first.area.id;
          final segmentResult = sourceAware == null
              ? null
              : validateLibraryDaySegmentsResult(
                  await sourceAware.loadLibraryDaySegmentsResult(
                    sectionId: areaId,
                  ),
                  areaId,
                );
          final segments =
              segmentResult?.segments ??
              (await runtime.loadLibraryDaySegments(
                sectionId: areaId,
              )).segments;
          if (!mounted) {
            return;
          }
          setState(() {
            _segmentResult = segmentResult;
            _segments = List<LibraryDaySegment>.unmodifiable(segments);
            _selectedSegment = segments.isEmpty ? null : segments.first;
            _segmentResponseReceived = true;
            _errorScope = 'segments';
            _errorMessage = null;
          });
        } on Object catch (error) {
          if (mounted) {
            setState(() {
              _errorScope = 'segments';
              _errorMessage = runtimeErrorMessage(error);
            });
            widget.onSessionChanged();
          }
        }
      }
    } on Object catch (error) {
      if (mounted) {
        setState(() {
          _errorScope = 'area';
          _errorMessage = runtimeErrorMessage(error);
        });
        widget.onSessionChanged();
      }
    } finally {
      if (mounted) {
        setState(() => _isBusy = false);
      }
    }
    if (mounted &&
        _errorMessage == null &&
        _seatDirectoryGateway != null &&
        _selectedLibrary != null) {
      await _loadFloors();
      return;
    }
    if (mounted && _errorMessage == null && _selectedSegment != null) {
      await _loadSeats();
    }
  }

  Future<void> _loadFloors() async {
    final gateway = _seatDirectoryGateway;
    final library = _selectedLibrary;
    if (_isBusy || gateway == null || library == null) return;
    setState(() {
      _isBusy = true;
      _floors = const [];
      _selectedFloor = null;
      _choices = const [];
      _selectedArea = null;
      _segments = const [];
      _selectedSegment = null;
      _segmentResult = null;
      _availability = null;
      _seatResult = null;
      _segmentResponseReceived = false;
      _errorMessage = null;
      _errorScope = 'floor';
    });
    try {
      final result = await gateway.loadLibraryFloors(
        libraryId: library.area.id,
      );
      final floors = _directLibraryAreaChoices(result.areas);
      if (!mounted) return;
      setState(() {
        _floors = List<_LibraryAreaChoice>.unmodifiable(floors);
        _selectedFloor = floors.firstOrNull;
      });
    } on Object catch (error) {
      if (mounted) {
        setState(() => _errorMessage = runtimeErrorMessage(error));
        widget.onSessionChanged();
      }
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
    if (mounted && _errorMessage == null && _selectedFloor != null) {
      await _loadSections();
    }
  }

  Future<void> _loadSections() async {
    final gateway = _seatDirectoryGateway;
    final floor = _selectedFloor;
    if (_isBusy || gateway == null || floor == null) return;
    setState(() {
      _isBusy = true;
      _choices = const [];
      _selectedArea = null;
      _segments = const [];
      _selectedSegment = null;
      _segmentResult = null;
      _availability = null;
      _seatResult = null;
      _segmentResponseReceived = false;
      _errorMessage = null;
      _errorScope = 'section';
    });
    try {
      final result = await gateway.loadLibrarySectionsForDay(
        floorId: floor.area.id,
        dayOffset: _dayOffset,
      );
      final sections = _flattenLibraryAreaChoices(result.areas);
      if (!mounted) return;
      setState(() {
        _choices = List<_LibraryAreaChoice>.unmodifiable(sections);
        _selectedArea = sections.firstOrNull;
      });
    } on Object catch (error) {
      if (mounted) {
        setState(() => _errorMessage = runtimeErrorMessage(error));
        widget.onSessionChanged();
      }
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
    if (mounted && _errorMessage == null && _selectedArea != null) {
      await _loadSegments();
    }
  }

  Future<void> _loadSegments() async {
    final runtime = _runtime;
    final area = _selectedArea;
    if (_isBusy || runtime == null || area == null) {
      return;
    }
    setState(() {
      _isBusy = true;
      _segments = const [];
      _selectedSegment = null;
      _segmentResult = null;
      _availability = null;
      _seatResult = null;
      _segmentResponseReceived = false;
      _errorMessage = null;
    });
    try {
      final sourceAware = _directoryGateway;
      final hierarchy = _seatDirectoryGateway;
      final segmentResult = hierarchy != null
          ? validateLibraryDaySegmentsResult(
              await hierarchy.loadLibraryDaySegmentsForDayResult(
                sectionId: area.area.id,
                dayOffset: _dayOffset,
              ),
              area.area.id,
            )
          : sourceAware == null
          ? null
          : validateLibraryDaySegmentsResult(
              await sourceAware.loadLibraryDaySegmentsResult(
                sectionId: area.area.id,
              ),
              area.area.id,
            );
      final segments =
          segmentResult?.segments ??
          (await runtime.loadLibraryDaySegments(
            sectionId: area.area.id,
          )).segments;
      if (mounted) {
        setState(() {
          _segmentResult = segmentResult;
          _segments = List<LibraryDaySegment>.unmodifiable(segments);
          _selectedSegment = segments.isEmpty ? null : segments.first;
          _segmentResponseReceived = true;
          _errorScope = 'segments';
        });
      }
    } on Object catch (error) {
      if (mounted) {
        setState(() {
          _errorScope = 'segments';
          _errorMessage = runtimeErrorMessage(error);
        });
        widget.onSessionChanged();
      }
    } finally {
      if (mounted) {
        setState(() => _isBusy = false);
      }
    }
    if (mounted && _errorMessage == null && _selectedSegment != null) {
      await _loadSeats();
    }
  }

  Future<void> _loadSeats() async {
    final runtime = _runtime;
    final area = _selectedArea;
    final segment = _selectedSegment;
    if (_isBusy || runtime == null || area == null || segment == null) {
      if (segment == null && mounted) {
        setState(() => _errorMessage = '请先等待可用时间段返回');
      }
      return;
    }
    setState(() {
      _isBusy = true;
      _errorScope = 'seats';
      _errorMessage = null;
    });
    try {
      if (runtime is ThuKitWorkspaceAdapter) {
        final result = await runtime
            .loadLibrarySeatsWithSockets(
              areaId: area.area.id,
              segmentId: segment.id,
              day: segment.day,
              startTime: segment.startTime,
              endTime: segment.endTime,
            );
        if (mounted) setState(() => _seatResult = result);
      } else {
        final result = await runtime.loadLibrarySeats(
          areaId: area.area.id,
          segmentId: segment.id,
          day: segment.day,
          startTime: segment.startTime,
          endTime: segment.endTime,
        );
        if (mounted) setState(() => _availability = result);
      }
    } on Object catch (error) {
      if (mounted) {
        setState(() => _errorMessage = runtimeErrorMessage(error));
        widget.onSessionChanged();
      }
    } finally {
      if (mounted) {
        setState(() => _isBusy = false);
      }
    }
  }

  Future<void> _retry() {
    if (_errorScope == 'area' || !_areaResponseReceived) {
      return _initialize();
    }
    if (_errorScope == 'floor') return _loadFloors();
    if (_errorScope == 'section') return _loadSections();
    if (_errorScope == 'segments' || !_segmentResponseReceived) {
      return _loadSegments();
    }
    return _loadSeats();
  }

  List<Widget> _seatDirectorySelectors() {
    if (_seatDirectoryGateway == null || _libraries.isEmpty) return const [];
    return [
      ThudoSelect<_LibraryAreaChoice>(
        key: ValueKey('library-${_selectedLibrary?.area.id}'),
        label: '图书馆',
        value: _selectedLibrary,
        options: [
          for (final choice in _libraries)
            ThudoSelectOption(value: choice, label: choice.label),
        ],
        enabled: !_isBusy,
        onChanged: _isBusy
            ? null
            : (value) {
                if (value == null) return;
                setState(() => _selectedLibrary = value);
                unawaited(_loadFloors());
              },
      ),
      const SizedBox(height: 10),
      ThudoSelect<_LibraryAreaChoice>(
        key: ValueKey(
          'floor-${_selectedLibrary?.area.id}-${_selectedFloor?.area.id}',
        ),
        label: '楼层',
        value: _selectedFloor,
        options: [
          for (final choice in _floors)
            ThudoSelectOption(value: choice, label: choice.label),
        ],
        enabled: !(_isBusy || _floors.isEmpty),
        onChanged: _isBusy || _floors.isEmpty
            ? null
            : (value) {
                if (value == null) return;
                setState(() => _selectedFloor = value);
                unawaited(_loadSections());
              },
      ),
      const SizedBox(height: 10),
      ThudoSelect<int>(
        key: ValueKey('library-day-$_dayOffset'),
        label: '日期',
        value: _dayOffset,
        options: const [
          ThudoSelectOption(value: 0, label: '今天'),
          ThudoSelectOption(value: 1, label: '明天'),
        ],
        enabled: !(_isBusy || _selectedFloor == null),
        onChanged: _isBusy || _selectedFloor == null
            ? null
            : (value) {
                if (value == null) return;
                setState(() => _dayOffset = value);
                unawaited(_loadSections());
              },
      ),
      const SizedBox(height: 12),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final summary = [
      if (_selectedLibrary != null) _selectedLibrary!.label,
      if (_selectedFloor != null) _selectedFloor!.label,
      if (_selectedArea != null) _selectedArea!.label,
      if (_selectedSegment case final segment?)
        '${segment.day} ${segment.startTime}–${segment.endTime}',
    ].join(' · ');
    final filters = <Widget>[
      ..._seatDirectorySelectors().where((widget) => widget is! SizedBox),
      ThudoSelect<_LibraryAreaChoice>(
        key: ValueKey('seat-section-${_selectedArea?.area.id}'),
        label: '座位分区',
        value: _selectedArea,
        options: [
          for (final choice in _choices)
            ThudoSelectOption(value: choice, label: choice.label),
        ],
        enabled: !_isBusy,
        onChanged: _isBusy
            ? null
            : (value) {
                if (value == null) return;
                setState(() {
                  _selectedArea = value;
                  _errorMessage = null;
                });
                unawaited(_loadSegments());
              },
      ),
      ThudoSelect<LibraryDaySegment>(
        key: ValueKey(
          'seat-time-${_selectedArea?.area.id}-${_selectedSegment?.id}',
        ),
        label: '时间段',
        value: _selectedSegment,
        options: [
          for (final segment in _segments)
            ThudoSelectOption(
              value: segment,
              label: '${segment.startTime}–${segment.endTime}',
            ),
        ],
        enabled: !_isBusy,
        onChanged: _isBusy
            ? null
            : (value) {
                if (value == null) return;
                setState(() {
                  _selectedSegment = value;
                  _errorMessage = null;
                });
                unawaited(_loadSeats());
              },
      ),
    ];
    final message =
        _errorMessage ??
        (!_isBusy && _availability == null && _seatResult == null
            ? (!_areaResponseReceived
                  ? '场馆列表尚未读取'
                  : _choices.isEmpty
                  ? '所选楼层和日期没有开放分区，请调整筛选'
                  : _segments.isEmpty
                  ? '该分区暂无开放时段，请调整筛选'
                  : '请选择时间段查询座位')
            : null);
    final metrics = _responsiveDialogMetrics(
      context,
      minWidth: 620,
      maxWidth: 1080,
      widthFraction: 0.82,
      minHeight: 500,
      maxHeight: 800,
      heightFraction: 0.82,
    );
    final hasSeatData = _availability != null || _seatResult != null;
    final showInitialSkeleton =
        _isBusy && !_areaResponseReceived && !hasSeatData && _errorMessage == null;
    return ServiceFeatureFrame(
      title: const Text('图书馆座位'),
      content: SizedBox(
        width: metrics.width,
        height: metrics.height,
        child: Column(
          children: [
            ThudoFixedProgressSlot(active: _isBusy && hasSeatData),
            if (_areaResult case final value?)
              _WorkspaceProvenanceNotice(
                source: value.source,
                status: value.status,
                prefix: '区域目录',
                generatedAt: value.generatedAt,
                error: value.error,
              ),
            if (_segmentResult case final value?)
              _WorkspaceProvenanceNotice(
                source: value.source,
                status: value.status,
                prefix: '开放时段',
                generatedAt: value.generatedAt,
                error: value.error,
              ),
            Expanded(
              child: showInitialSkeleton
                  ? const Padding(
                      padding: EdgeInsets.only(top: 8),
                      child: ThudoListSkeleton(itemCount: 4),
                    )
                  : LibrarySeatBrowser(
                      summary: summary,
                      filters: filters,
                      availability: _availability,
                      result: _seatResult,
                      loading: _isBusy && !hasSeatData,
                      message: message,
                      onRetry: _errorMessage == null ? null : _retry,
                      onRefresh:
                          _selectedSegment == null ? _retry : _loadSeats,
                    ),
            ),
          ],
        ),
      ),
      actions: [
        if (isServiceSessionProblem(_errorMessage ?? ''))
          ThudoButton(
            variant: FButtonVariant.ghost,
            onPress: _isBusy
                ? null
                : () => recoverServiceSession(context, widget.onSessionExpired),
            child: const Text('登录'),
          ),
        ThudoIconButton(
          tooltip: '刷新座位',
          onPressed: _isBusy
              ? null
              : _selectedSegment == null
              ? _retry
              : _loadSeats,
          icon: const Icon(Icons.refresh),
        ),
        const ServiceCloseButton(),
      ],
    );
  }
}

enum _InfoNewsView { news, favorites, subscriptions, subscriptionFeed }

class _InfoNewsDialog extends StatefulWidget {
  const _InfoNewsDialog({
    required this.gatewayFuture,
    this.onRequestError,
    required this.onSessionExpired,
  });

  final Future<ThuKitWorkspaceAdapter> gatewayFuture;
  final void Function(Object error)? onRequestError;
  final VoidCallback onSessionExpired;

  @override
  State<_InfoNewsDialog> createState() => _InfoNewsDialogState();
}

class _InfoNewsDialogState extends State<_InfoNewsDialog> {
  static const _listPageSize = 30;

  late final TextEditingController _searchController;
  ThuKitWorkspaceAdapter? _gateway;
  InfoNewsPage? _page;
  InfoNewsCatalog? _catalog;
  InfoNewsFavorites? _favorites;
  InfoNewsSubscriptions? _subscriptions;
  InfoNewsPage? _subscriptionPage;
  String? _subscriptionSelector;
  String? _subscriptionTitle;
  int _subscriptionPageNumber = 1;
  _InfoNewsView _view = _InfoNewsView.news;
  String? _personalError;
  String _activeKeyword = '';
  String? _sourceId;
  String? _channelId;
  int _pageNumber = 1;
  String? _errorMessage;
  String? _catalogError;
  var _isBusy = false;
  var _catalogBusy = false;
  var _initialized = false;

  @override
  void initState() {
    super.initState();
    _searchController = TextEditingController();
    Future<void>.microtask(_initialize);
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _initialize() async {
    if (_isBusy || _initialized) {
      return;
    }
    setState(() {
      _isBusy = true;
      _page = null;
      _errorMessage = null;
    });
    try {
      _gateway = await widget.gatewayFuture;
      final gateway = _gateway!;
      if (gateway is ThuKitWorkspaceAdapter) {
        final swr = gateway;
        try {
          final cached = validateInfoNewsPage(
            await swr.loadInfoNewsWithPolicy(
              page: 1,
              pageSize: _listPageSize,
              policy: RuntimeReadPolicy.cacheOnly,
            ),
          );
          if (!mounted) return;
          _initialized = true;
          setState(() {
            _page = cached;
            _pageNumber = 1;
            _activeKeyword = '';
            _errorMessage = null;
            _isBusy = false;
          });
          unawaited(_loadCatalog());
          unawaited(
            swr
                .loadInfoNewsWithPolicy(
                  page: 1,
                  pageSize: _listPageSize,
                  policy: RuntimeReadPolicy.refresh,
                )
                .then((fresh) {
                  if (!mounted ||
                      _pageNumber != 1 ||
                      _activeKeyword.isNotEmpty ||
                      _sourceId != null ||
                      _channelId != null) {
                    return;
                  }
                  setState(() => _page = validateInfoNewsPage(fresh));
                })
                .catchError((Object _) {}),
          );
          return;
        } on Object {
          // Cache miss: fall through to normal load.
        }
      }
      final result = validateInfoNewsPage(
        await gateway.loadInfoNews(page: 1, pageSize: _listPageSize),
      );
      if (!mounted) {
        return;
      }
      _initialized = true;
      setState(() {
        _page = result;
        _pageNumber = 1;
        _activeKeyword = '';
        _errorMessage = null;
        _isBusy = false;
      });
      unawaited(_loadCatalog());
    } on Object catch (error) {
      widget.onRequestError?.call(error);
      if (!mounted) {
        return;
      }
      setState(() {
        _page = null;
        _errorMessage = _serviceActionErrorMessage(error);
        _isBusy = false;
      });
    }
  }

  Future<void> _loadCatalog() async {
    final gateway = _gateway;
    if (gateway is! ThuKitWorkspaceAdapter) return;
    if (_catalogBusy) return;
    final catalogGateway = gateway;
    setState(() {
      _catalogBusy = true;
      _catalogError = null;
    });
    try {
      final catalog = validateInfoNewsCatalog(
        await catalogGateway.loadInfoNewsCatalog(),
      );
      if (mounted) {
        setState(() {
          _catalog = catalog;
          // Upstream INFO channel directory endpoint is permanently 404;
          // channels are already derived gracefully from latest news items,
          // so suppress the permanent partial-degradation banner in the UI.
          _catalogError = null;
        });
      }
    } on Object catch (error) {
      widget.onRequestError?.call(error);
      if (mounted) {
        setState(() {
          _catalogError = _serviceActionErrorMessage(error);
        });
      }
    } finally {
      if (mounted) setState(() => _catalogBusy = false);
    }
  }

  Future<void> _loadPage({
    required int page,
    required String keyword,
    bool forceRefresh = false,
  }) async {
    if (_isBusy) {
      return;
    }
    final gateway = _gateway;
    if (gateway == null) {
      await _initialize();
      return;
    }
    final normalizedKeyword = keyword.trim();
    setState(() {
      _isBusy = true;
      _errorMessage = null;
      _pageNumber = page;
      _activeKeyword = normalizedKeyword;
    });

    try {
      final result = validateInfoNewsPage(
        normalizedKeyword.isEmpty
            ? (forceRefresh && gateway is ThuKitWorkspaceAdapter
                  ? await gateway
                        .loadInfoNewsWithPolicy(
                          page: page,
                          pageSize: _listPageSize,
                          sourceId: _sourceId,
                          channelId: _channelId,
                          policy: RuntimeReadPolicy.refresh,
                        )
                  : await gateway.loadInfoNews(
                      page: page,
                      pageSize: _listPageSize,
                      sourceId: _sourceId,
                      channelId: _channelId,
                    ))
            : await gateway.searchInfoNews(
                page: page,
                keyword: normalizedKeyword,
                exactMatch: false,
              ),
      );
      if (!mounted) {
        return;
      }
      setState(() {
        _page = result;
        _errorMessage = null;
        _isBusy = false;
      });
    } on Object catch (error) {
      widget.onRequestError?.call(error);
      if (!mounted) {
        return;
      }
      setState(() {
        _errorMessage = _serviceActionErrorMessage(error);
        _isBusy = false;
      });
    }
  }

  Future<void> _submitSearch() {
    if (_searchController.text.trim().isNotEmpty) {
      setState(() {
        _sourceId = null;
        _channelId = null;
      });
    }
    return _loadPage(page: 1, keyword: _searchController.text);
  }

  Future<void> _applyFilter({String? sourceId, String? channelId}) {
    if (_isBusy) return Future<void>.value();
    _searchController.clear();
    setState(() {
      _sourceId = sourceId;
      _channelId = channelId;
    });
    return _loadPage(page: 1, keyword: '');
  }

  Future<void> _clearSearch() {
    _searchController.clear();
    return _loadPage(page: 1, keyword: '');
  }

  Future<void> _loadPersonal(_InfoNewsView view) async {
    if (_isBusy ||
        view == _InfoNewsView.news ||
        view == _InfoNewsView.subscriptionFeed) {
      return;
    }
    final gateway = _gateway;
    if (gateway is! ThuKitWorkspaceAdapter) return;
    final personalGateway = gateway;
    setState(() {
      _view = view;
      _isBusy = true;
      _personalError = null;
    });
    try {
      if (view == _InfoNewsView.favorites) {
        final result = validateInfoNewsFavorites(
          await personalGateway.loadInfoNewsFavorites(),
        );
        if (mounted) setState(() => _favorites = result);
      } else {
        final result = validateInfoNewsSubscriptions(
          await personalGateway.loadInfoNewsSubscriptions(),
        );
        if (mounted) setState(() => _subscriptions = result);
      }
    } on Object catch (error) {
      widget.onRequestError?.call(error);
      if (mounted) {
        setState(() => _personalError = _serviceActionErrorMessage(error));
      }
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  Future<void> _loadSubscriptionPage({
    required String selector,
    required String title,
    required int page,
  }) async {
    if (_isBusy) return;
    final gateway = _gateway;
    if (gateway is! ThuKitWorkspaceAdapter) return;
    final personalGateway = gateway;
    setState(() {
      _view = _InfoNewsView.subscriptionFeed;
      _subscriptionSelector = selector;
      _subscriptionTitle = title;
      _subscriptionPageNumber = page;
      _personalError = null;
      _isBusy = true;
    });
    try {
      final result = validateInfoNewsPage(
        await personalGateway.loadInfoNewsSubscriptionPage(
          selector: selector,
          page: page,
        ),
      );
      if (result.feed != 'subscription' ||
          result.source != 'live' ||
          result.status != 'ready') {
        throw StateError('INFO 订阅新闻来源未确认，请稍后重试');
      }
      if (mounted) setState(() => _subscriptionPage = result);
    } on Object catch (error) {
      widget.onRequestError?.call(error);
      if (mounted) {
        setState(() => _personalError = _serviceActionErrorMessage(error));
      }
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  Widget _buildPersonalContent(BuildContext context) {
    final favorites = _favorites;
    final subscriptions = _subscriptions;
    final subscriptionPage = _subscriptionPage;
    final error = _personalError;
    final hasPersonalData = switch (_view) {
      _InfoNewsView.subscriptionFeed => subscriptionPage != null,
      _InfoNewsView.favorites => favorites != null,
      _InfoNewsView.subscriptions => subscriptions != null,
      _InfoNewsView.news => false,
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ThudoFixedProgressSlot(active: _isBusy && hasPersonalData),
        if (error != null) ...[
          const SizedBox(height: 6),
          Text(
            error,
            key: const ValueKey<String>('info-personal-error'),
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
          const SizedBox(height: 12),
        ],
        Expanded(
          child: _isBusy && !hasPersonalData
              ? const ThudoListSkeleton(itemCount: 4)
              : _view == _InfoNewsView.subscriptionFeed
              ? subscriptionPage == null
                    ? Center(
                        child: ThudoButton(
                          variant: FButtonVariant.secondary,
                          onPress: _subscriptionSelector == null
                              ? null
                              : () => unawaited(
                                  _loadSubscriptionPage(
                                    selector: _subscriptionSelector!,
                                    title: _subscriptionTitle ?? '',
                                    page: _subscriptionPageNumber,
                                  ),
                                ),
                          child: const Text('重试订阅新闻'),
                        ),
                      )
                    : subscriptionPage.empty
                    ? const Center(child: Text('本页没有订阅新闻'))
                    : ListView.separated(
                        key: const ValueKey<String>(
                          'info-subscription-feed-list',
                        ),
                        itemCount: subscriptionPage.items.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 6),
                        itemBuilder: (_, index) {
                          final item = subscriptionPage.items[index];
                          return _WorkspaceNewsCard(
                            item: item,
                            onTap: () => unawaited(_openDetail(item)),
                          );
                        },
                      )
              : _view == _InfoNewsView.favorites
              ? favorites == null
                    ? Center(
                        child: ThudoButton(
                          variant: FButtonVariant.secondary,
                          onPress: () => unawaited(_loadPersonal(_view)),
                          child: const Text('重试收藏'),
                        ),
                      )
                    : favorites.empty
                    ? const Center(child: Text('暂无收藏新闻'))
                    : ListView.separated(
                        key: const ValueKey<String>('info-favorites-list'),
                        itemCount: favorites.items.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 6),
                        itemBuilder: (_, index) {
                          final item = favorites.items[index];
                          return _WorkspaceNewsCard(
                            item: item,
                            onTap: () => unawaited(_openDetail(item)),
                          );
                        },
                      )
              : subscriptions == null
              ? Center(
                  child: ThudoButton(
                    variant: FButtonVariant.secondary,
                    onPress: () => unawaited(_loadPersonal(_view)),
                    child: const Text('重试订阅'),
                  ),
                )
              : subscriptions.rules.isEmpty
              ? const Center(child: Text('暂无新闻订阅规则'))
              : ListView.separated(
                  key: const ValueKey<String>('info-subscriptions-list'),
                  itemCount: subscriptions.rules.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 6),
                  itemBuilder: (_, index) {
                    final rule = subscriptions.rules[index];
                    final descriptions = [
                      if (rule.channels.isNotEmpty)
                        '栏目：${rule.channels.join('、')}',
                      if (rule.sources.isNotEmpty)
                        '来源：${rule.sources.join('、')}',
                      if (rule.keyword.trim().isNotEmpty)
                        '关键词：${rule.keyword}',
                    ];
                    return ThudoSurface(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 11,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            rule.title,
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                          for (final description in descriptions) ...[
                            const SizedBox(height: 5),
                            Text(description),
                          ],
                          const SizedBox(height: 8),
                          ThudoButton(
                            variant: FButtonVariant.ghost,
                            size: FButtonSizeVariant.sm,
                            onPress: () => unawaited(
                              _loadSubscriptionPage(
                                selector: rule.selector,
                                title: rule.title,
                                page: 1,
                              ),
                            ),
                            child: const Text('查看订阅新闻'),
                          ),
                        ],
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }

  Future<void> _retry() => _initialized
      ? _loadPage(
          page: _pageNumber,
          keyword: _activeKeyword,
          forceRefresh: true,
        )
      : _initialize();

  Future<void> _openDetail(InfoNewsItem item) async {
    if (_isBusy) {
      return;
    }
    setState(() {
      _isBusy = true;
      _errorMessage = null;
    });
    try {
      final gateway = _gateway;
      if (gateway == null) {
        await _initialize();
        return;
      }
      InfoNewsDetail? legacyDetail;
      InfoNewsDetailResult? sourceAwareDetail;
      if (gateway case final ThuKitWorkspaceAdapter sourceAware) {
        sourceAwareDetail = await sourceAware.loadInfoNewsDetailResult(
          articleId: item.id,
        );
      } else {
        legacyDetail = await gateway.loadInfoNewsDetail(articleId: item.id);
      }
      final detailTitle = _trimmedText(
        sourceAwareDetail?.title ?? legacyDetail?.title ?? item.title,
      );
      final contentHtml = _trimmedText(
        sourceAwareDetail?.contentHtml ?? legacyDetail?.contentHtml ?? '',
      );
      final summary = _trimmedText(
        sourceAwareDetail?.summary ?? legacyDetail?.summary ?? '',
      );
      final attachments =
          sourceAwareDetail?.attachments ??
          legacyDetail?.attachments ??
          const [];
      final content = _plainInfoContent(
        contentHtml.isEmpty ? summary : contentHtml,
      );
      if (content.isEmpty) {
        throw StateError('INFO 新闻详情正文未确认');
      }
      if (!mounted) {
        return;
      }
      await showServicePage<void>(
        context: context,
        builder: (detailContext) {
          final detailMetrics = _responsiveDialogMetrics(
            detailContext,
            minWidth: 540,
            maxWidth: 880,
            widthFraction: 0.72,
            minHeight: 440,
            maxHeight: 720,
            heightFraction: 0.78,
          );
          return ServiceFeatureFrame(
            title: Text(detailTitle.isEmpty ? item.title : detailTitle),
            content: SizedBox(
              width: detailMetrics.width,
              height: detailMetrics.height,
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    ThudoSurface(
                      tone: ThudoSurfaceTone.subtle,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 10,
                      ),
                      child: Wrap(
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          if (_trimmedText(item.source).isNotEmpty)
                            _WorkspaceStatusPill(
                              label: _trimmedText(item.source),
                              icon: Icons.account_balance_outlined,
                            ),
                          if (_trimmedText(item.channel).isNotEmpty)
                            _WorkspaceStatusPill(
                              label: _trimmedText(item.channel),
                              icon: Icons.tag_outlined,
                            ),
                          if (_trimmedText(item.publishedAt).isNotEmpty)
                            _WorkspaceStatusPill(
                              label: _shortDate(item.publishedAt),
                              icon: Icons.schedule_outlined,
                            ),
                          if (item.topped)
                            const _WorkspaceStatusPill(
                              label: '置顶',
                              warning: true,
                              icon: Icons.push_pin_outlined,
                            ),
                          if (sourceAwareDetail?.source == 'cache')
                            _WorkspaceStatusPill(
                              label: sourceAwareDetail?.status == 'stale'
                                  ? '过期缓存'
                                  : '缓存',
                              warning: sourceAwareDetail?.status == 'stale',
                              icon: Icons.cached_outlined,
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    SelectableText(content),
                    if (attachments.isNotEmpty) ...[
                      const SizedBox(height: 14),
                      Text(
                        '附件',
                        style: Theme.of(detailContext).textTheme.titleMedium,
                      ),
                      const SizedBox(height: 6),
                      for (final attachment in attachments)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 6),
                          child: ThudoSurface(
                            tone: ThudoSurfaceTone.subtle,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 9,
                            ),
                            child: Row(
                              children: [
                                const Icon(
                                  Icons.attach_file_outlined,
                                  size: 19,
                                ),
                                const SizedBox(width: 9),
                                Expanded(child: Text(attachment.name)),
                              ],
                            ),
                          ),
                        ),
                    ],
                  ],
                ),
              ),
            ),
            actions: [const ServiceCloseButton()],
          );
        },
      );
    } on Object catch (error) {
      widget.onRequestError?.call(error);
      if (mounted) {
        setState(() => _errorMessage = _serviceActionErrorMessage(error));
      }
    } finally {
      if (mounted) {
        setState(() => _isBusy = false);
      }
    }
  }

  bool get _canLoadNextPage {
    final page = _page;
    if (page == null || page.items.isEmpty) {
      return false;
    }
    // The list endpoint has an explicit page size. The search endpoint only
    // exposes its page number, so a non-empty search page permits one more
    // real server request; an empty response then becomes the authoritative
    // end-of-results state.
    return _activeKeyword.isNotEmpty || page.items.length == _listPageSize;
  }

  @override
  Widget build(BuildContext context) {
    final page = _page;
    final errorMessage = _errorMessage;
    final hasSearch = _activeKeyword.isNotEmpty;

    final metrics = _responsiveDialogMetrics(
      context,
      minWidth: 580,
      maxWidth: 960,
      widthFraction: 0.76,
      minHeight: 480,
      maxHeight: 760,
      heightFraction: 0.80,
    );
    return ServiceFeatureFrame(
      title: Text(switch (_view) {
        _InfoNewsView.news => hasSearch ? '公告搜索' : '校园公告',
        _InfoNewsView.favorites => '我的收藏新闻',
        _InfoNewsView.subscriptions => '我的新闻订阅',
        _InfoNewsView.subscriptionFeed => _subscriptionTitle ?? '订阅新闻',
      }),
      content: SizedBox(
        width: metrics.width,
        height: metrics.height,
        child: _view == _InfoNewsView.news
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (_gateway is ThuKitWorkspaceAdapter) ...[
                    Wrap(
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        ThudoButton(
                          key: const ValueKey<String>('info-open-favorites'),
                          variant: FButtonVariant.outline,
                          size: FButtonSizeVariant.sm,
                          onPress: _isBusy
                              ? null
                              : () => unawaited(
                                  _loadPersonal(_InfoNewsView.favorites),
                                ),
                          prefix: const Icon(Icons.star_outline_rounded, size: 16),
                          child: const Text('我的收藏'),
                        ),
                        ThudoButton(
                          key: const ValueKey<String>(
                            'info-open-subscriptions',
                          ),
                          variant: FButtonVariant.outline,
                          size: FButtonSizeVariant.sm,
                          onPress: _isBusy
                              ? null
                              : () => unawaited(
                                  _loadPersonal(_InfoNewsView.subscriptions),
                                ),
                          prefix: const Icon(
                            Icons.subscriptions_outlined,
                            size: 16,
                          ),
                          child: const Text('我的订阅'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                  ],
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Expanded(
                        child: ThudoTextField(
                          key: const ValueKey<String>('info-news-search-field'),
                          controller: _searchController,
                          enabled: !_isBusy,
                          label: const Text('搜索公告'),
                          hint: '输入标题或关键词',
                          onSubmitted: (_) => unawaited(_submitSearch()),
                        ),
                      ),
                      const SizedBox(width: 12),
                      ThudoButton(
                        variant: FButtonVariant.primary,
                        onPress: _isBusy
                            ? null
                            : () => unawaited(_submitSearch()),
                        child: const Text('搜索'),
                      ),
                    ],
                  ),
                  if (_catalogBusy) ...[
                    const SizedBox(height: 8),
                    const Text('正在读取来源与栏目…'),
                  ],
                  if (_catalogError case final catalogError?) ...[
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            catalogError,
                            key: const ValueKey<String>(
                              'info-news-catalog-error',
                            ),
                            style: TextStyle(
                              color: Theme.of(context).colorScheme.error,
                            ),
                          ),
                        ),
                        ThudoButton(
                          variant: FButtonVariant.ghost,
                          size: FButtonSizeVariant.sm,
                          onPress: _catalogBusy
                              ? null
                              : () => unawaited(_loadCatalog()),
                          child: const Text('重试筛选'),
                        ),
                      ],
                    ),
                  ],
                  if (_catalog case final catalog?) ...[
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: DropdownButton<String>(
                            key: const ValueKey<String>(
                              'info-news-source-filter',
                            ),
                            value: _sourceId ?? '',
                            isExpanded: true,
                            hint: const Text('来源'),
                            items: [
                              const DropdownMenuItem(
                                value: '',
                                child: Text('全部来源'),
                              ),
                              for (final option in catalog.sources)
                                DropdownMenuItem(
                                  value: option.id,
                                  child: Text(
                                    option.label,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                            ],
                            onChanged: _isBusy || hasSearch
                                ? null
                                : (id) => unawaited(
                                    _applyFilter(
                                      sourceId: id == null || id.isEmpty
                                          ? null
                                          : id,
                                      channelId: _channelId,
                                    ),
                                  ),
                          ),
                        ),
                        if (catalog.channels.isNotEmpty) ...[
                          const SizedBox(width: 16),
                          Expanded(
                            child: DropdownButton<String>(
                              key: const ValueKey<String>(
                                'info-news-channel-filter',
                              ),
                              value: _channelId ?? '',
                              isExpanded: true,
                              hint: const Text('栏目'),
                              items: [
                                const DropdownMenuItem(
                                  value: '',
                                  child: Text('全部栏目'),
                                ),
                                for (final option in catalog.channels)
                                  DropdownMenuItem(
                                    value: option.id,
                                    child: Text(
                                      option.label,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                              ],
                              onChanged: _isBusy || hasSearch
                                  ? null
                                  : (id) => unawaited(
                                      _applyFilter(
                                        sourceId: _sourceId,
                                        channelId: id == null || id.isEmpty
                                            ? null
                                            : id,
                                      ),
                                    ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ],
                  if (page?.source != null)
                    ServiceReadMetadata(
                      key: page?.source == 'cache'
                          ? const ValueKey<String>('info-news-cache-provenance')
                          : null,
                      source: page?.source,
                      status: page?.status,
                      generatedAt: page?.generatedAt == null
                          ? null
                          : parseCampusInstant(page!.generatedAt!),
                      error: page?.error,
                      updating: _isBusy,
                    ),
                  if (errorMessage case final message?) ...[
                    const SizedBox(height: 12),
                    Text(
                      message,
                      key: const ValueKey<String>('info-news-error'),
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                  ],
                  const SizedBox(height: 6),
                  ThudoFixedProgressSlot(active: _isBusy && page != null),
                  const SizedBox(height: 6),
                  Expanded(
                    child: _isBusy && page == null
                        ? const ThudoListSkeleton(itemCount: 5)
                        : page == null
                        ? Center(
                            child: ThudoButton(
                              variant: FButtonVariant.secondary,
                              onPress: () => unawaited(_retry()),
                              child: const Text('重试'),
                            ),
                          )
                        : page.items.isEmpty
                        ? Center(
                            child: Text(
                              page.empty
                                  ? hasSearch
                                        ? '没有匹配公告'
                                        : '暂无公告'
                                  : '公告暂时无法显示，请刷新重试',
                            ),
                          )
                        : ListView.separated(
                            itemCount: page.items.length,
                            padding: const EdgeInsets.only(bottom: 4),
                            separatorBuilder: (_, _) =>
                                const SizedBox(height: 6),
                            itemBuilder: (_, index) {
                              final item = page.items[index];
                              return _WorkspaceNewsCard(
                                item: item,
                                onTap: () => unawaited(_openDetail(item)),
                              );
                            },
                          ),
                  ),
                ],
              )
            : _buildPersonalContent(context),
      ),
      actions: [
        if (isServiceSessionProblem(
          _view == _InfoNewsView.news
              ? (_errorMessage ?? _catalogError ?? '')
              : (_personalError ?? ''),
        ))
          ThudoButton(
            variant: FButtonVariant.ghost,
            onPress: _isBusy
                ? null
                : () {
                    recoverServiceSession(context, widget.onSessionExpired);
                  },
            child: const Text('重试连接'),
          ),
        if (_view == _InfoNewsView.news && hasSearch)
          ThudoButton(
            variant: FButtonVariant.ghost,
            onPress: _isBusy ? null : () => unawaited(_clearSearch()),
            child: const Text('清除搜索'),
          ),
        if (_view == _InfoNewsView.news)
          ThudoButton(
            variant: FButtonVariant.ghost,
            onPress: _isBusy ? null : () => unawaited(_retry()),
            child: const Text('刷新'),
          )
        else if (_view == _InfoNewsView.subscriptionFeed) ...[
          ThudoButton(
            variant: FButtonVariant.ghost,
            onPress: _isBusy || _subscriptionSelector == null
                ? null
                : () => unawaited(
                    _loadSubscriptionPage(
                      selector: _subscriptionSelector!,
                      title: _subscriptionTitle ?? '',
                      page: _subscriptionPageNumber,
                    ),
                  ),
            child: const Text('刷新'),
          ),
          ThudoButton(
            variant: FButtonVariant.ghost,
            onPress: _isBusy
                ? null
                : () => setState(() {
                    _view = _InfoNewsView.subscriptions;
                    _personalError = null;
                  }),
            child: const Text('返回订阅'),
          ),
        ] else ...[
          ThudoButton(
            variant: FButtonVariant.ghost,
            onPress: _isBusy ? null : () => unawaited(_loadPersonal(_view)),
            child: const Text('刷新'),
          ),
          ThudoButton(
            variant: FButtonVariant.ghost,
            onPress: _isBusy
                ? null
                : () => setState(() {
                    _view = _InfoNewsView.news;
                    _personalError = null;
                  }),
            child: const Text('返回公告'),
          ),
        ],
        if (_view == _InfoNewsView.news && _pageNumber > 1)
          ThudoButton(
            variant: FButtonVariant.ghost,
            onPress: _isBusy
                ? null
                : () => unawaited(
                    _loadPage(page: _pageNumber - 1, keyword: _activeKeyword),
                  ),
            child: const Text('上一页'),
          ),
        if (_view == _InfoNewsView.news && _canLoadNextPage)
          ThudoButton(
            variant: FButtonVariant.ghost,
            onPress: _isBusy
                ? null
                : () => unawaited(
                    _loadPage(page: _pageNumber + 1, keyword: _activeKeyword),
                  ),
            child: const Text('下一页'),
          ),
        if (_view == _InfoNewsView.subscriptionFeed &&
            _subscriptionPageNumber > 1)
          ThudoButton(
            variant: FButtonVariant.ghost,
            onPress: _isBusy || _subscriptionSelector == null
                ? null
                : () => unawaited(
                    _loadSubscriptionPage(
                      selector: _subscriptionSelector!,
                      title: _subscriptionTitle ?? '',
                      page: _subscriptionPageNumber - 1,
                    ),
                  ),
            child: const Text('上一页'),
          ),
        if (_view == _InfoNewsView.subscriptionFeed &&
            _subscriptionPage != null &&
            _subscriptionPage!.items.isNotEmpty &&
            _subscriptionPageNumber < 100)
          ThudoButton(
            variant: FButtonVariant.ghost,
            onPress: _isBusy || _subscriptionSelector == null
                ? null
                : () => unawaited(
                    _loadSubscriptionPage(
                      selector: _subscriptionSelector!,
                      title: _subscriptionTitle ?? '',
                      page: _subscriptionPageNumber + 1,
                    ),
                  ),
            child: const Text('下一页'),
          ),
        ServiceCloseButton(enabled: !_isBusy),
      ],
    );
  }
}

String _plainInfoContent(String? value) {
  return _trimmedText(value)
      .replaceAll(RegExp(r'<br\s*/?>', caseSensitive: false), '\n')
      .replaceAll(RegExp(r'</p\s*>', caseSensitive: false), '\n\n')
      .replaceAll(RegExp(r'<[^>]*>'), '')
      .replaceAll(RegExp(r'&nbsp;', caseSensitive: false), ' ')
      .replaceAll(RegExp(r'&amp;', caseSensitive: false), '&')
      .replaceAll(RegExp(r'&lt;', caseSensitive: false), '<')
      .replaceAll(RegExp(r'&gt;', caseSensitive: false), '>')
      .trim();
}

bool _classroomLooksAvailable(Iterable<String> statuses) {
  final value = statuses.join(' ').trim().toLowerCase();
  return value.contains('空闲') ||
      value.contains('可用') ||
      value.contains('free') ||
      value.contains('available');
}

String _classroomStateLabel(Iterable<String> statuses) {
  if (_classroomLooksAvailable(statuses)) return '空闲';
  final value = statuses.join(' ').trim().toLowerCase();
  if (value.isEmpty) return '未知';
  if (value.contains('disabled') || value.contains('维护')) return '不可用';
  if (value.contains('占用') ||
      value.contains('使用') ||
      value.contains('busy') ||
      value.contains('occupied') ||
      value.contains('exam') ||
      value.contains('borrowed')) {
    return '有安排';
  }
  return '未知';
}

String _classroomSlotDisplayLabel(String value) {
  final trimmed = value.trim();
  final normalized = trimmed.toLowerCase();
  return switch (normalized) {
    '' || 'unknown' => '状态未知',
    'free' || 'available' => '空闲',
    'occupied' || 'busy' => '有安排',
    'exam' => '考试占用',
    'borrowed' => '借用中',
    'disabled' => '不可用',
    _ when normalized.startsWith('unknown:') => '状态未确认',
    _ => trimmed,
  };
}

String _dateText(DateTime value) {
  final month = value.month.toString().padLeft(2, '0');
  final day = value.day.toString().padLeft(2, '0');
  return '${value.year}-$month-$day';
}

String _formatCents(Object value) {
  return formatCents(value);
}

class _LibraryAreaChoice {
  const _LibraryAreaChoice({required this.area, required this.label});

  final LibraryArea area;
  final String label;
}

/// Queries the real classroom directory first and then uses only the returned
/// building index and validated week list for the matrix request. Keeping this
/// as a stateful dialog prevents a stale or guessed selector from reaching the
/// Rust adapter and makes an empty response distinguishable from an unmade
/// request.
class _ClassroomDialog extends StatefulWidget {
  const _ClassroomDialog({
    required this.runtimeFuture,
    required this.onSessionChanged,
    required this.onSessionExpired,
  });

  final Future<ThuKitWorkspaceAdapter> runtimeFuture;
  final VoidCallback onSessionChanged;
  final VoidCallback onSessionExpired;

  @override
  State<_ClassroomDialog> createState() => _ClassroomDialogState();
}

class _ClassroomDialogState extends State<_ClassroomDialog> {
  ThuKitWorkspaceAdapter? _runtime;
  List<ClassroomBuilding> _buildings = const [];
  ClassroomBuilding? _selectedBuilding;
  List<int> _weeks = const [];
  int? _selectedWeek;
  ClassroomStateResult? _result;
  String? _directorySource;
  String? _directoryStatus;
  String? _errorMessage;
  var _buildingsResponseReceived = false;
  var _isBusy = false;

  @override
  void initState() {
    super.initState();
    Future<void>.microtask(_initialize);
  }

  Future<void> _initialize() async {
    if (_isBusy) {
      return;
    }
    setState(() {
      _isBusy = true;
      _buildings = const [];
      _selectedBuilding = null;
      _weeks = const [];
      _selectedWeek = null;
      _result = null;
      _directorySource = null;
      _directoryStatus = null;
      _errorMessage = null;
      _buildingsResponseReceived = false;
    });
    try {
      _runtime ??= await widget.runtimeFuture;
      final sourceAware = _runtime;
      final sourceResult = sourceAware == null
          ? null
          : validateClassroomBuildingsResult(
              await sourceAware.loadClassroomBuildingsResult(),
            );
      final buildings =
          sourceResult?.buildings ?? await _runtime!.loadClassroomBuildings();
      if (!mounted) {
        return;
      }
      final normalized = buildings
          .where((building) => building.name.trim().isNotEmpty)
          .toList(growable: false);
      if (buildings.isNotEmpty && normalized.isEmpty) {
        throw StateError('教室楼栋响应未确认');
      }
      setState(() {
        _buildings = List<ClassroomBuilding>.unmodifiable(normalized);
        _selectedBuilding = normalized.isEmpty ? null : normalized.first;
        _directorySource = sourceResult?.source;
        _directoryStatus = sourceResult?.status;
        _buildingsResponseReceived = true;
        _errorMessage = null;
      });
      if (normalized.isNotEmpty) {
        await _loadState(fromInitialize: true);
      }
    } on Object catch (error) {
      widget.onSessionChanged();
      if (mounted) {
        setState(() {
          _errorMessage = runtimeErrorMessage(error);
          _buildingsResponseReceived = false;
        });
      }
    } finally {
      if (mounted) {
        setState(() => _isBusy = false);
      }
    }
  }

  Future<void> _loadState({bool fromInitialize = false}) async {
    final runtime = _runtime;
    final building = _selectedBuilding;
    if (_isBusy && !fromInitialize) {
      return;
    }
    if (runtime == null || building == null) {
      return;
    }

    final requestedWeek =
        _selectedWeek ?? (building.weekNumber > 0 ? building.weekNumber : 1);
    setState(() {
      _isBusy = true;
      _errorMessage = null;
    });
    try {
      final result = await runtime.loadClassroomState(
        buildingIndex: _buildings.indexOf(building),
        weekNumber: requestedWeek,
      );
      if (!mounted) {
        return;
      }
      final weeks = result.validWeekNumbers.toSet().toList()..sort();
      final selected = weeks.contains(result.currentWeekNumber)
          ? result.currentWeekNumber
          : weeks.contains(requestedWeek)
          ? requestedWeek
          : weeks.isEmpty
          ? requestedWeek
          : weeks.first;
      setState(() {
        _result = result;
        _weeks = List<int>.unmodifiable(weeks);
        _selectedWeek = selected;
        _errorMessage = null;
      });
    } on Object catch (error) {
      widget.onSessionChanged();
      if (mounted) {
        setState(() {
          _errorMessage = runtimeErrorMessage(error);
        });
      }
    } finally {
      if (mounted) {
        setState(() => _isBusy = false);
      }
    }
  }

  Widget _stateContent(ClassroomStateResult result) {
    if (result.classroomStates.isEmpty) {
      return const ServiceActionEmptyView(
        title: '当前没有教室状态记录',
        message: '服务已确认当前楼栋和周次没有可显示的教室记录',
      );
    }
    final availableCount = result.classroomStates
        .where((classroom) => _classroomLooksAvailable(classroom.statuses))
        .length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _WorkspaceMetricStrip(
          items: [
            _WorkspaceMetricData(
              label: '教室总数',
              value: '${result.classroomStates.length}',
              icon: Icons.meeting_room_outlined,
            ),
            _WorkspaceMetricData(
              label: '可用教室',
              value: '$availableCount',
              icon: Icons.check_circle_outline,
              accent: ThudoThemeExtension.of(context).success,
            ),
            _WorkspaceMetricData(
              label: '查询周次',
              value: '第${_selectedWeek ?? result.currentWeekNumber}周',
              icon: Icons.calendar_view_week_outlined,
            ),
          ],
        ),
        const SizedBox(height: 10),
        Expanded(
          child: ListView.separated(
            itemCount: result.classroomStates.length,
            separatorBuilder: (_, _) => const SizedBox(height: 6),
            itemBuilder: (_, index) {
              final classroom = result.classroomStates[index];
              final statuses = classroom.statuses.isEmpty
                  ? '暂无时段状态'
                  : classroom.statuses
                        .map(_classroomSlotDisplayLabel)
                        .join(' · ');
              final available = _classroomLooksAvailable(classroom.statuses);
              return _WorkspaceRecordCard(
                icon: Icons.meeting_room_outlined,
                title: classroom.name,
                subtitle: statuses,
                trailing: _classroomStateLabel(classroom.statuses),
                trailingColor: available
                    ? ThudoThemeExtension.of(context).success
                    : Theme.of(context).colorScheme.onSurfaceVariant,
                badge: _WorkspaceStatusPill(
                  label: available
                      ? '可使用'
                      : _classroomStateLabel(classroom.statuses) == '未知'
                      ? '状态未知'
                      : '已有安排',
                  positive: available,
                  warning:
                      !available &&
                      _classroomStateLabel(classroom.statuses) == '未知',
                  icon: available
                      ? Icons.check_circle_outline
                      : _classroomStateLabel(classroom.statuses) == '未知'
                      ? Icons.help_outline
                      : Icons.event_busy_outlined,
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final result = _result;
    final body = !_buildingsResponseReceived && _errorMessage == null
        ? const ThudoListSkeleton(itemCount: 4)
        : !_buildingsResponseReceived
        ? ServiceActionErrorView(
            message: _errorMessage ?? '教室楼栋暂时无法显示，请重试',
            sessionExpired: isServiceSessionProblem(_errorMessage ?? ''),
            onRetry: _initialize,
          )
        : _buildings.isEmpty
        ? const ServiceActionEmptyView(
            title: '当前没有可查询楼栋',
            message: '当前没有可查询的楼栋',
          )
        : Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (_directorySource != null && _directoryStatus != null)
                _WorkspaceProvenanceNotice(
                  source: _directorySource!,
                  status: _directoryStatus!,
                  prefix: '教室楼栋',
                ),
              ThudoSelect<ClassroomBuilding>(
                label: '楼栋',
                value: _selectedBuilding,
                options: [
                  for (final building in _buildings)
                    ThudoSelectOption<ClassroomBuilding>(
                      value: building,
                      label: building.weekNumber > 0
                          ? '${building.name}（第${building.weekNumber}周）'
                          : building.name,
                    ),
                ],
                enabled: !_isBusy,
                onChanged: _isBusy
                    ? null
                    : (value) {
                        if (value == null) {
                          return;
                        }
                        setState(() {
                          _selectedBuilding = value;
                          _selectedWeek = value.weekNumber > 0
                              ? value.weekNumber
                              : null;
                          _weeks = const [];
                        });
                        unawaited(_loadState());
                      },
              ),
              const SizedBox(height: 8),
              if (_weeks.isNotEmpty)
                ThudoSelect<int>(
                  label: '周次',
                  value: _weeks.contains(_selectedWeek) ? _selectedWeek : null,
                  options: [
                    for (final week in _weeks)
                      ThudoSelectOption<int>(value: week, label: '第$week周'),
                  ],
                  enabled: !_isBusy,
                  onChanged: _isBusy
                      ? null
                      : (value) {
                          if (value == null) {
                            return;
                          }
                          setState(() {
                            _selectedWeek = value;
                          });
                          unawaited(_loadState());
                        },
                ),
              if (_weeks.isNotEmpty) const SizedBox(height: 8),
              ThudoFixedProgressSlot(active: _isBusy && result != null),
              const SizedBox(height: 6),
              if (result != null && _errorMessage != null) ...[
                Text(
                  _errorMessage!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
                const SizedBox(height: 6),
              ],
              if (result != null)
                Expanded(child: _stateContent(result))
              else if (_errorMessage == null)
                const Expanded(
                  child: ThudoListSkeleton(itemCount: 4),
                )
              else
                Expanded(
                  child: ServiceActionErrorView(
                    message: _errorMessage!,
                    sessionExpired: isServiceSessionProblem(_errorMessage!),
                    onRetry: _loadState,
                  ),
                ),
            ],
          );

    final metrics = _responsiveDialogMetrics(
      context,
      minWidth: 540,
      maxWidth: 860,
      widthFraction: 0.70,
      minHeight: 440,
      maxHeight: 680,
      heightFraction: 0.74,
    );
    return ServiceFeatureFrame(
      title: const Text('查询教室状态'),
      content: SizedBox(
        width: metrics.width,
        height: metrics.height,
        child: body,
      ),
      actions: [
        if (isServiceSessionProblem(_errorMessage ?? ''))
          ThudoButton(
            variant: FButtonVariant.ghost,
            onPress: _isBusy
                ? null
                : () {
                    recoverServiceSession(context, widget.onSessionExpired);
                  },
            child: const Text('重试连接'),
          ),
        ThudoButton(
          variant: FButtonVariant.primary,
          loading: _isBusy,
          loadingLabel: '正在刷新',
          onPress: _isBusy || _selectedBuilding == null ? null : _loadState,
          child: const Text('刷新状态'),
        ),
        const ServiceCloseButton(),
      ],
    );
  }
}

Future<void> _hydrateWidgetsFromRuntimeCaches(WidgetRef ref) async {
  ThuKitWorkspaceAdapter? gateway;
  try {
    gateway = ref.read(thuKitWorkspaceAdapterProvider).value;
  } on Object {
    return;
  }
  if (gateway == null || !ref.context.mounted) return;
  final container = ProviderScope.containerOf(ref.context, listen: false);
  final coordinator = activeWidgetCoordinatorOrNull(container);
  if (coordinator == null) return;

  if (gateway case final ThuKitWorkspaceAdapter swr) {
    try {
      final schedule = await swr.loadSemesterScheduleWithPolicy(
        RuntimeReadPolicy.cacheOnly,
      );
      if (ref.context.mounted) {
        coordinator.recordSemesterSchedule(schedule);
      }
    } on Object {
      // Cache-only peek: miss is expected before first semester schedule read.
    }
    try {
      final exams = await swr.loadRegistrarExamsWithPolicy(
        RuntimeReadPolicy.cacheOnly,
      );
      if (ref.context.mounted) {
        coordinator.recordExamReport(exams);
      }
    } on Object {
      // Cache-only peek: miss is expected before first exam read.
    }
  }

  if (gateway case final SwrGlanceRuntimeGateway glance) {
    for (final serviceId in const ['campus_card', 'electricity']) {
      try {
        final data = await glance.peekServiceGlance(serviceId);
        if (data != null && ref.context.mounted) {
          coordinator.recordServiceGlance(serviceId, data);
        }
      } on Object {
        // Cache-only peek: ignore cache misses.
      }
    }
  }
}

class _ThudoWidgetDeepLinkBridge extends ConsumerStatefulWidget {
  const _ThudoWidgetDeepLinkBridge({
    required this.onOpenTarget,
    required this.child,
  });

  final void Function(ThudoWidgetOpenTarget target) onOpenTarget;
  final Widget child;

  @override
  ConsumerState<_ThudoWidgetDeepLinkBridge> createState() =>
      _ThudoWidgetDeepLinkBridgeState();
}

class _ThudoWidgetDeepLinkBridgeState
    extends ConsumerState<_ThudoWidgetDeepLinkBridge> {
  StreamSubscription<Uri?>? _subscription;

  @override
  void initState() {
    super.initState();
    final syncService = ref.read(thudoWidgetSyncServiceProvider);
    unawaited(
      syncService
          .initiallyLaunchedFromWidgetsKit()
          .then(_handleUri)
          .catchError((Object _) {}),
    );
    _subscription = syncService.widgetClicked.listen(
      _handleUri,
      onError: (Object _) {},
    );
  }

  void _handleUri(Uri? uri) {
    if (!mounted) return;
    final link = ThudoWidgetDeepLink.tryParse(uri);
    if (link == null) return;
    if (link.isRefresh) {
      unawaited(
        ref
            .read(thudoWidgetCoordinatorProvider.notifier)
            .syncNow(forceRefresh: true),
      );
      return;
    }
    final target = link.openTarget;
    if (target == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      widget.onOpenTarget(target);
    });
  }

  @override
  void dispose() {
    unawaited(_subscription?.cancel());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
