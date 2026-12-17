import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:thukit/thukit.dart' as sdk;

import '../core/service_data_sync.dart';
import '../features/auth/campus_card_verification.dart'
    show CampusCardVerificationGateway;
import '../state/thukit_client_provider.dart';
import 'experience_preferences.dart';
import 'registrar_repository.dart';
import 'semester_schedule_repository.dart';
import 'service_catalog_repository.dart';
import 'service_glance_service.dart';
import 'thukit_failure.dart';
import 'thukit_workspace_models.dart';

export 'thukit_workspace_models.dart';

/// Pure-Dart workspace adapter backed exclusively by [sdk.ThuKitClient].
///
/// Bridges opaque SDK references (`LibraryReference`, `NewsArticleReference`,
/// `ClassroomBuildingReference`, etc.) to the workspace UI views in `app.dart`
/// and `service_workspace_content.dart` with zero legacy FRB/FFI code.
class ThuKitWorkspaceAdapter
    implements SwrGlanceRuntimeGateway, CampusCardVerificationGateway {
  ThuKitWorkspaceAdapter(this.client) : _glance = ServiceGlanceService(client);

  final sdk.ThuKitClient client;
  final ServiceGlanceService _glance;

  // Opaque reference registries keyed by synthetic UI IDs.
  final Map<BigInt, sdk.LibraryReference> _libraryRefs =
      <BigInt, sdk.LibraryReference>{};
  final Map<BigInt, sdk.LibraryFloorReference> _floorRefs =
      <BigInt, sdk.LibraryFloorReference>{};
  final Map<BigInt, sdk.LibrarySectionReference> _sectionRefs =
      <BigInt, sdk.LibrarySectionReference>{};
  final Map<BigInt, sdk.LibraryTimeWindowReference> _windowRefs =
      <BigInt, sdk.LibraryTimeWindowReference>{};
  final Map<BigInt, sdk.LibrarySeat> _seatRefs = <BigInt, sdk.LibrarySeat>{};
  final Map<BigInt, sdk.LibraryAvailabilityReference> _availabilityRefs =
      <BigInt, sdk.LibraryAvailabilityReference>{};
  final Map<String, sdk.LibraryReservationReference> _reservationRefs =
      <String, sdk.LibraryReservationReference>{};

  final List<sdk.ClassroomBuildingReference?> _buildingRefsList =
      <sdk.ClassroomBuildingReference?>[];

  final Map<String, sdk.NewsSourceReference> _newsSourceRefs =
      <String, sdk.NewsSourceReference>{};
  final Map<String, sdk.NewsChannelReference> _newsChannelRefs =
      <String, sdk.NewsChannelReference>{};
  final Map<String, sdk.NewsChannelReference> _newsChannelRefsByLabel =
      <String, sdk.NewsChannelReference>{};
  final Map<String, sdk.NewsArticleReference> _newsArticleRefs =
      <String, sdk.NewsArticleReference>{};
  final Map<String, sdk.NewsSubscriptionReference> _newsSubRefs =
      <String, sdk.NewsSubscriptionReference>{};

  final Map<int, sdk.SelfServiceDeviceReference> _deviceRefs =
      <int, sdk.SelfServiceDeviceReference>{};

  // Per-adapter in-memory cache slots for RuntimeReadPolicy.cacheOnly /
  // preferFreshCache reads on SDK endpoints that do not expose a Rust-side
  // ReadPolicy parameter.
  String? _cachedAccountUsername;
  LearnCourseList? _cachedLearnCourses;
  SemesterScheduleModel? _cachedSemesterSchedule;
  RegistrarExamReportModel? _cachedRegistrarExams;
  ElectricityRemainderResult? _cachedElectricityRemainder;
  ElectricityPaymentHistoryResult? _cachedElectricityHistory;
  CampusCardAccountResult? _cachedCampusCardAccount;
  final Map<String, CampusCardTransactionsResult>
  _cachedCampusCardTransactions = <String, CampusCardTransactionsResult>{};
  ClassroomBuildingsResult? _cachedClassroomBuildings;
  LibraryAreaTreeResult? _cachedLibraryAreaTree;

  /// Clears opaque library references and the cached library directory tree.
  void clearLibraryRefs() {
    _libraryRefs.clear();
    _floorRefs.clear();
    _sectionRefs.clear();
    _windowRefs.clear();
    _availabilityRefs.clear();
    _seatRefs.clear();
    _reservationRefs.clear();
    _cachedLibraryAreaTree = null;
  }

  /// Clears all per-adapter in-memory caches and opaque reference registries.
  void clearCache() {
    _cachedLearnCourses = null;
    _cachedSemesterSchedule = null;
    _cachedRegistrarExams = null;
    _cachedElectricityRemainder = null;
    _cachedElectricityHistory = null;
    _cachedCampusCardAccount = null;
    _cachedCampusCardTransactions.clear();
    _cachedClassroomBuildings = null;
    clearLibraryRefs();
    _buildingRefsList.clear();
    _newsSourceRefs.clear();
    _newsChannelRefs.clear();
    _newsChannelRefsByLabel.clear();
    _newsArticleRefs.clear();
    _newsSubRefs.clear();
    _deviceRefs.clear();
  }

  // --- Glance ---

  @override
  Future<ServiceGlanceData> loadServiceGlance(String serviceId) =>
      _glance.loadServiceGlance(serviceId);

  @override
  Future<ServiceGlanceData?> peekServiceGlance(String serviceId) =>
      _glance.peekServiceGlance(serviceId);

  @override
  Future<ServiceGlanceData> refreshServiceGlance(String serviceId) =>
      _glance.refreshServiceGlance(serviceId);

  // --- Helpers ---

  sdk.ReadPolicy _sdkReadPolicy(RuntimeReadPolicy policy) => switch (policy) {
    RuntimeReadPolicy.cacheOnly => sdk.ReadPolicy.cacheOnly,
    RuntimeReadPolicy.preferFreshCache => sdk.ReadPolicy.preferFreshCache,
    RuntimeReadPolicy.refresh => sdk.ReadPolicy.refresh,
  };

  String _sourceLabel(sdk.ReadMetadata meta) =>
      meta.source == sdk.ReadSource.live ? 'live' : 'cache';

  String _isoTime(sdk.ReadMetadata meta) =>
      meta.observedAt.toUtc().toIso8601String();

  // --- Auth / Status / Catalog ---

  static const Set<String> _directServiceSessionIds = <String>{
    'learn',
    'registrar',
    'info',
    'library',
    'classroom',
    'electricity',
    'campus_card',
  };

  Future<CampusRuntimeStatus> _mapStatusWithInteraction(
    sdk.AuthStatus s,
  ) async {
    final base = _mapAuthStatus(s);
    if (s.identity.state == sdk.AccountState.authenticated ||
        s.identity.state == sdk.AccountState.needsInteraction) {
      try {
        final interaction = await ThuKitFailure.guard(
          () => client.auth.identity.interaction(),
        );
        if (interaction != null && interaction.requiresInteraction) {
          final methods = interaction.methods
              .where((m) => m != sdk.SecondFactorMethod.unknown)
              .map((m) => m.name)
              .toList(growable: false);
          return CampusRuntimeStatus(
            state: 'requires_second_factor',
            username: interaction.status.identity.username ?? base.username,
            secondFactorMethods: methods,
            maskedPhone: interaction.maskedPhone,
            overviewAvailable: false,
            trustedDeviceStatus: base.trustedDeviceStatus,
            automaticRecoveryEnabled: base.automaticRecoveryEnabled,
            error: base.error,
          );
        }
      } on Object {
        // Fall back to base auth status when interaction query is unavailable.
      }
    }
    return base;
  }

  Future<CampusRuntimeStatus> status() async {
    final s = await ThuKitFailure.guard(() => client.auth.status());
    return _mapStatusWithInteraction(s);
  }

  Future<CampusRuntimeStatus> sendSecondFactorCode({
    required String method,
  }) async {
    final sdkMethod = _parseSecondFactorMethod(method);
    if (sdkMethod == sdk.SecondFactorMethod.unknown) {
      throw const ThuKitFailure(service: 'identity', code: 'unsupported');
    }
    final s = await ThuKitFailure.guard(
      () => client.auth.identity.sendServiceSecondFactorCode(sdkMethod),
    );
    return _mapStatusWithInteraction(s);
  }

  Future<CampusRuntimeStatus> completeSecondFactor({
    required String method,
    required String verificationCode,
  }) async {
    final sdkMethod = _parseSecondFactorMethod(method);
    if (sdkMethod == sdk.SecondFactorMethod.unknown) {
      throw const ThuKitFailure(service: 'identity', code: 'unsupported');
    }
    final s = await ThuKitFailure.guard(
      () => client.auth.identity.completeServiceSecondFactor(
        method: sdkMethod,
        verificationCode: verificationCode,
      ),
    );
    return _mapStatusWithInteraction(s);
  }

  /// Explicitly establishes or retries the requested downstream service session
  /// inside Rust, reopening its bounded retry gate on user action.
  Future<CampusRuntimeStatus> establishServiceSession({
    required String service,
  }) async {
    final normalized = service.trim();
    final s = await ThuKitFailure.guard(
      () => _directServiceSessionIds.contains(normalized)
          ? client.auth.identity.establishServiceSession(normalized)
          : client.auth.identity.revalidateRestoredSession(),
    );
    return _mapStatusWithInteraction(s);
  }

  /// Cancels any pending service-level second-factor challenge without altering
  /// the authenticated primary Identity session.
  Future<bool> cancelServiceSecondFactor() =>
      ThuKitFailure.guard(client.auth.identity.cancelServiceSecondFactor);

  @override
  Future<bool> campusCardPasswordPending() async =>
      await ThuKitFailure.guard(client.campusCard.pendingInteraction) ==
      sdk.CampusCardInteraction.passwordRequired;

  @override
  Future<void> submitCampusCardPassword(String password) =>
      ThuKitFailure.guard(() => client.campusCard.submitPassword(password));

  @override
  Future<void> cancelCampusCardPassword() async {
    await ThuKitFailure.guard(client.campusCard.cancelPasswordChallenge);
  }

  Future<Map<String, Object?>> serviceCatalog() async {
    final authStatus = await ThuKitFailure.guard(() => client.auth.status());
    final authed = authStatus.identity.state == sdk.AccountState.authenticated;
    final selfServiceAuthed =
        authStatus.selfService.state == sdk.AccountState.authenticated;
    final services = <Map<String, Object?>>[];
    const titles = <String, String>{
      'identity': '统一身份认证',
      'learn': '网络学堂',
      'registrar': '教务与成绩',
      'info': '信息门户通知',
      'classroom': '教室查询',
      'electricity': '宿舍电费',
      'usereg': '网络自助',
      'tunet': '校园网认证',
      'library': '图书馆座位',
      'campus_card': '校园卡',
    };
    const categories = <String, String>{
      'identity': 'other',
      'learn': 'academics',
      'registrar': 'administration',
      'info': 'campus',
      'classroom': 'campus',
      'electricity': 'life',
      'usereg': 'connectivity',
      'tunet': 'connectivity',
      'library': 'library',
      'campus_card': 'campus',
    };
    const iconKeys = <String, String>{
      'identity': 'identity',
      'learn': 'calendar',
      'registrar': 'grade',
      'info': 'news',
      'classroom': 'classroom',
      'electricity': 'generic',
      'usereg': 'wifi',
      'tunet': 'wifi',
      'library': 'library',
      'campus_card': 'campus_card',
    };
    const authSources = <String, String>{
      'identity': 'anonymous',
      'tunet': 'local_network_context',
      'usereg': 'service_session',
    };
    for (final entry in serviceCatalogAdvertisedCapabilityMatrix.entries) {
      final id = entry.key;
      final category = categories[id] ?? 'other';
      final authSource = authSources[id] ?? 'identity_and_service_session';
      final availability = switch (id) {
        'identity' || 'tunet' => 'available',
        'usereg' =>
          selfServiceAuthed ? 'available' : 'requires_independent_login',
        _ => authed ? 'available' : 'requires_authentication',
      };
      final presentation =
          serviceCatalogCapabilityPresentationMatrix[id] ?? const {};
      final capabilities = entry.value.map((capKey) {
        final pair =
            presentation[capKey] ?? const ['read', 'identity_and_service_session'];
        return <String, Object?>{
          'key': capKey,
          'displayNameKey': 'service.$id.capability.$capKey',
          'access': pair[0],
          'authentication': pair[1],
        };
      }).toList();
      services.add(<String, Object?>{
        'id': id,
        'category': category,
        'categoryDisplayNameKey': 'service.category.$category',
        'title': titles[id] ?? id,
        'iconKey': iconKeys[id] ?? 'generic',
        'availability': availability,
        'authenticationSource': authSource,
        'visibleByDefault': id != 'identity',
        'status': authed ? 'ready' : 'requires_login',
        'capabilities': capabilities,
      });
    }
    return <String, Object?>{'services': services};
  }

  CampusRuntimeStatus _mapAuthStatus(sdk.AuthStatus s) {
    if (s.identity.state == sdk.AccountState.signedOut) {
      if (_cachedAccountUsername != null) {
        clearCache();
      }
      _cachedAccountUsername = null;
    } else if (s.identity.username case final username?
        when username.isNotEmpty) {
      if (_cachedAccountUsername != null &&
          _cachedAccountUsername != username) {
        clearCache();
      }
      _cachedAccountUsername = username;
    }
    final state = switch (s.identity.state) {
      sdk.AccountState.authenticated => 'authenticated',
      sdk.AccountState.expired => 'expired',
      sdk.AccountState.signedOut => 'signed_out',
      sdk.AccountState.restoredUnverified => 'restored_unverified',
      sdk.AccountState.needsInteraction => 'requires_second_factor',
      sdk.AccountState.authenticating => 'authenticating',
      sdk.AccountState.unknown => 'signed_out',
    };
    return CampusRuntimeStatus(
      state: state,
      username: s.identity.username,
      overviewAvailable: s.identity.state == sdk.AccountState.authenticated,
    );
  }

  sdk.SecondFactorMethod _parseSecondFactorMethod(String raw) {
    final normalized = raw.trim().toLowerCase();
    for (final m in sdk.SecondFactorMethod.values) {
      if (m.name.toLowerCase() == normalized) return m;
    }
    if (normalized.contains('sms')) return sdk.SecondFactorMethod.sms;
    if (normalized.contains('wechat')) return sdk.SecondFactorMethod.wechat;
    if (normalized.contains('totp') || normalized.contains('token')) {
      return sdk.SecondFactorMethod.totp;
    }
    return sdk.SecondFactorMethod.unknown;
  }

  // --- Learn ---

  Future<List<LearnCourse>> loadLearnCourses() async {
    final list = await loadLearnCourseList();
    return list.courses;
  }

  Future<LearnCourseList> loadLearnCourseList() =>
      loadLearnCoursesWithPolicy(RuntimeReadPolicy.refresh);

  Future<LearnCourseList> loadLearnCoursesWithPolicy(
    RuntimeReadPolicy policy,
  ) async {
    final cached = _cachedLearnCourses;
    if (policy == RuntimeReadPolicy.cacheOnly) {
      if (cached == null) {
        throw const ThuKitFailure(service: 'learn', code: 'cache_miss');
      }
      return LearnCourseList(
        semester: cached.semester,
        stage: cached.stage,
        generatedAt: cached.generatedAt,
        source: 'cache',
        status: cached.status,
        courses: cached.courses,
      );
    }
    if (policy == RuntimeReadPolicy.preferFreshCache && cached != null) {
      return LearnCourseList(
        semester: cached.semester,
        stage: cached.stage,
        generatedAt: cached.generatedAt,
        source: 'cache',
        status: cached.status,
        courses: cached.courses,
      );
    }
    final res = await ThuKitFailure.guard(() => client.learn.courses());
    final result = LearnCourseList(
      semester: res.data.semester,
      stage: '',
      generatedAt: _isoTime(res.metadata),
      source: _sourceLabel(res.metadata),
      status: 'ok',
      courses: res.data.courses
          .asMap()
          .entries
          .map(
            (e) => LearnCourse(
              courseId: e.value.code ?? 'course-${e.key}',
              courseCode: e.value.code,
              title: e.value.title,
              instructor: e.value.instructor,
              semester: e.value.semester ?? res.data.semester,
            ),
          )
          .toList(growable: false),
    );
    _cachedLearnCourses = result;
    return result;
  }

  // --- Registrar / Schedule ---

  Future<SemesterScheduleModel> loadSemesterScheduleWithPolicy(
    RuntimeReadPolicy policy,
  ) async {
    final cached = _cachedSemesterSchedule;
    if (policy == RuntimeReadPolicy.cacheOnly) {
      if (cached == null) {
        throw const ThuKitFailure(service: 'registrar', code: 'cache_miss');
      }
      return cached;
    }
    if (policy == RuntimeReadPolicy.preferFreshCache && cached != null) {
      return cached;
    }
    final res = await ThuKitFailure.guard(
      () => client.registrar.semesterSchedule(),
    );
    final result = SemesterScheduleModel.fromSdk(res);
    _cachedSemesterSchedule = result;
    return result;
  }

  Future<RegistrarExamReportModel> loadRegistrarExamsWithPolicy(
    RuntimeReadPolicy policy,
  ) async {
    final cached = _cachedRegistrarExams;
    if (policy == RuntimeReadPolicy.cacheOnly) {
      if (cached == null) {
        throw const ThuKitFailure(service: 'registrar', code: 'cache_miss');
      }
      return cached;
    }
    if (policy == RuntimeReadPolicy.preferFreshCache && cached != null) {
      return cached;
    }
    final result = await ThuKitRegistrarGateway(
      client,
    ).loadRegistrarUndergraduateExams();
    _cachedRegistrarExams = result;
    return result;
  }

  // --- Electricity ---

  Future<ElectricityRemainder> loadElectricityRemainder() async {
    final res = await loadElectricityRemainderResult();
    return ElectricityRemainder(
      remainder: res.remainder,
      updateTime: res.updateTime,
    );
  }

  Future<ElectricityRemainderResult> loadElectricityRemainderResult() =>
      loadElectricityRemainderWithPolicy(RuntimeReadPolicy.refresh);

  Future<ElectricityRemainderResult> loadElectricityRemainderWithPolicy(
    RuntimeReadPolicy policy,
  ) async {
    final cached = _cachedElectricityRemainder;
    if (policy == RuntimeReadPolicy.cacheOnly) {
      if (cached == null) {
        throw const ThuKitFailure(service: 'electricity', code: 'cache_miss');
      }
      return ElectricityRemainderResult(
        remainder: cached.remainder,
        updateTime: cached.updateTime,
        generatedAt: cached.generatedAt,
        source: 'cache',
        status: cached.status,
      );
    }
    if (policy == RuntimeReadPolicy.preferFreshCache && cached != null) {
      return ElectricityRemainderResult(
        remainder: cached.remainder,
        updateTime: cached.updateTime,
        generatedAt: cached.generatedAt,
        source: 'cache',
        status: cached.status,
      );
    }
    final res = await ThuKitFailure.guard(() => client.electricity.remainder());
    final result = ElectricityRemainderResult(
      remainder: res.data.value,
      updateTime: res.data.updateTime,
      generatedAt: _isoTime(res.metadata),
      source: _sourceLabel(res.metadata),
      status: 'ok',
    );
    _cachedElectricityRemainder = result;
    return result;
  }

  Future<ElectricityPaymentHistory> loadElectricityPaymentHistory() async {
    final res = await loadElectricityPaymentHistoryResult();
    return ElectricityPaymentHistory(records: res.records, empty: res.empty);
  }

  Future<ElectricityPaymentHistoryResult>
  loadElectricityPaymentHistoryResult() =>
      loadElectricityHistoryWithPolicy(RuntimeReadPolicy.refresh);

  Future<ElectricityPaymentHistoryResult> loadElectricityHistoryWithPolicy(
    RuntimeReadPolicy policy,
  ) async {
    final cached = _cachedElectricityHistory;
    if (policy == RuntimeReadPolicy.cacheOnly) {
      if (cached == null) {
        throw const ThuKitFailure(service: 'electricity', code: 'cache_miss');
      }
      return ElectricityPaymentHistoryResult(
        records: cached.records,
        empty: cached.empty,
        generatedAt: cached.generatedAt,
        source: 'cache',
        status: cached.status,
      );
    }
    if (policy == RuntimeReadPolicy.preferFreshCache && cached != null) {
      return ElectricityPaymentHistoryResult(
        records: cached.records,
        empty: cached.empty,
        generatedAt: cached.generatedAt,
        source: 'cache',
        status: cached.status,
      );
    }
    final res = await ThuKitFailure.guard(
      () => client.electricity.paymentHistory(),
    );
    final result = ElectricityPaymentHistoryResult(
      records: res.data.records
          .asMap()
          .entries
          .map(
            (e) => ElectricityPaymentRecord(
              sequence: BigInt.from(e.key + 1),
              occurredAt: e.value.occurredAt,
              amount: e.value.amount,
              status: e.value.status,
            ),
          )
          .toList(growable: false),
      empty: res.data.isEmpty,
      generatedAt: _isoTime(res.metadata),
      source: _sourceLabel(res.metadata),
      status: 'ok',
    );
    _cachedElectricityHistory = result;
    return result;
  }

  // --- Campus Card ---

  Future<CampusCardAccount> loadCampusCardAccount() async {
    final res = await loadCampusCardAccountResult();
    return res.account;
  }

  Future<CampusCardAccountResult> loadCampusCardAccountResult() =>
      loadCampusCardAccountWithPolicy(RuntimeReadPolicy.refresh);

  Future<CampusCardAccountResult> loadCampusCardAccountWithPolicy(
    RuntimeReadPolicy policy,
  ) async {
    final cached = _cachedCampusCardAccount;
    if (policy == RuntimeReadPolicy.cacheOnly) {
      if (cached == null) {
        throw const ThuKitFailure(service: 'campus_card', code: 'cache_miss');
      }
      return CampusCardAccountResult(
        account: cached.account,
        generatedAt: cached.generatedAt,
        source: 'cache',
        status: cached.status,
      );
    }
    if (policy == RuntimeReadPolicy.preferFreshCache && cached != null) {
      return CampusCardAccountResult(
        account: cached.account,
        generatedAt: cached.generatedAt,
        source: 'cache',
        status: cached.status,
      );
    }
    final res = await ThuKitFailure.guard(() => client.campusCard.account());
    final a = res.data;
    final result = CampusCardAccountResult(
      account: CampusCardAccount(
        displayName: a.displayName,
        displayNameLatin: a.displayNameLatin,
        departmentName: a.departmentName,
        departmentNameLatin: a.departmentNameLatin,
        departmentId: a.departmentId.toInt(),
        gender: a.gender,
        effectiveAt: a.effectiveAt,
        validUntil: a.validUntil,
        balanceCents: a.balanceCents.toInt(),
        cardStatus: a.cardStatus,
        lastTransactionAt: a.lastTransactionAt,
        dailyLimitCents: a.dailyLimitCents.toInt(),
        oneTimeLimitCents: a.oneTimeLimitCents.toInt(),
      ),
      generatedAt: _isoTime(res.metadata),
      source: _sourceLabel(res.metadata),
      status: 'ok',
    );
    _cachedCampusCardAccount = result;
    return result;
  }

  Future<CampusCardTransactionReport> loadCampusCardTransactions({
    required String startDate,
    required String endDate,
    String transactionType = 'any',
  }) async {
    final res = await loadCampusCardTransactionsResult(
      startDate: startDate,
      endDate: endDate,
      transactionType: transactionType,
    );
    return CampusCardTransactionReport(transactions: res.transactions);
  }

  Future<CampusCardTransactionsResult> loadCampusCardTransactionsResult({
    required String startDate,
    required String endDate,
    String transactionType = 'any',
  }) => loadCampusCardTransactionsWithPolicy(
    startDate: startDate,
    endDate: endDate,
    transactionType: transactionType,
    policy: RuntimeReadPolicy.refresh,
  );

  Future<CampusCardTransactionsResult> loadCampusCardTransactionsWithPolicy({
    required String startDate,
    required String endDate,
    String transactionType = 'any',
    required RuntimeReadPolicy policy,
  }) async {
    final sdkType = switch (transactionType.toLowerCase()) {
      'consumption' || 'consume' => sdk.CampusCardTransactionType.consumption,
      'recharge' => sdk.CampusCardTransactionType.recharge,
      'subsidy' => sdk.CampusCardTransactionType.subsidy,
      _ => sdk.CampusCardTransactionType.any,
    };
    final cacheKey = '$startDate|$endDate|${sdkType.name}';
    final cached = _cachedCampusCardTransactions[cacheKey];
    if (policy == RuntimeReadPolicy.cacheOnly) {
      if (cached == null) {
        throw const ThuKitFailure(service: 'campus_card', code: 'cache_miss');
      }
      return CampusCardTransactionsResult(
        startDate: cached.startDate,
        endDate: cached.endDate,
        transactionType: cached.transactionType,
        transactions: cached.transactions,
        generatedAt: cached.generatedAt,
        source: 'cache',
        status: cached.status,
      );
    }
    if (policy == RuntimeReadPolicy.preferFreshCache && cached != null) {
      return CampusCardTransactionsResult(
        startDate: cached.startDate,
        endDate: cached.endDate,
        transactionType: cached.transactionType,
        transactions: cached.transactions,
        generatedAt: cached.generatedAt,
        source: 'cache',
        status: cached.status,
      );
    }
    final res = await ThuKitFailure.guard(
      () => client.campusCard.transactions(
        startDate: startDate,
        endDate: endDate,
        type: sdkType,
      ),
    );
    final result = CampusCardTransactionsResult(
      startDate: res.data.startDate,
      endDate: res.data.endDate,
      transactionType: transactionType,
      transactions: res.data.items
          .asMap()
          .entries
          .map(
            (e) => CampusCardTransaction(
              transactionId: 'txn-${e.key}',
              summary: e.value.summary,
              occurredAt: e.value.occurredAt,
              postBalanceCents: e.value.postBalanceCents.toInt(),
              amountCents: e.value.amountCents.toInt(),
              merchantAddress: e.value.merchantAddress,
              merchantName: e.value.merchantName,
              transactionName: e.value.transactionName,
            ),
          )
          .toList(growable: false),
      generatedAt: _isoTime(res.metadata),
      source: _sourceLabel(res.metadata),
      status: 'ok',
    );
    _cachedCampusCardTransactions[cacheKey] = result;
    return result;
  }

  // --- Classrooms ---

  Future<List<ClassroomBuilding>> loadClassroomBuildings() async {
    final res = await loadClassroomBuildingsResult();
    return res.buildings;
  }

  Future<ClassroomBuildingsResult> loadClassroomBuildingsResult() =>
      loadClassroomBuildingsWithPolicy(RuntimeReadPolicy.refresh);

  Future<ClassroomBuildingsResult> loadClassroomBuildingsWithPolicy(
    RuntimeReadPolicy policy,
  ) async {
    final cached = _cachedClassroomBuildings;
    if (policy == RuntimeReadPolicy.cacheOnly) {
      if (cached == null) {
        throw const ThuKitFailure(service: 'classrooms', code: 'cache_miss');
      }
      return ClassroomBuildingsResult(
        buildings: cached.buildings,
        generatedAt: cached.generatedAt,
        source: 'cache',
        status: cached.status,
      );
    }
    if (policy == RuntimeReadPolicy.preferFreshCache && cached != null) {
      return ClassroomBuildingsResult(
        buildings: cached.buildings,
        generatedAt: cached.generatedAt,
        source: 'cache',
        status: cached.status,
      );
    }
    final res = await ThuKitFailure.guard(() => client.classrooms.buildings());
    _buildingRefsList.clear();
    final buildings = <ClassroomBuilding>[];
    for (final b in res.data.items) {
      _buildingRefsList.add(b.reference);
      buildings.add(
        ClassroomBuilding(name: b.name, weekNumber: b.defaultWeek ?? 1),
      );
    }
    final result = ClassroomBuildingsResult(
      buildings: buildings,
      generatedAt: _isoTime(res.metadata),
      source: _sourceLabel(res.metadata),
      status: 'ok',
    );
    _cachedClassroomBuildings = result;
    return result;
  }

  Future<ClassroomStateResult> loadClassroomState({
    required int buildingIndex,
    required int weekNumber,
  }) async {
    if (_buildingRefsList.isEmpty) {
      await loadClassroomBuildingsResult();
    }
    final ref =
        (buildingIndex >= 0 && buildingIndex < _buildingRefsList.length)
        ? _buildingRefsList[buildingIndex]
        : null;
    if (ref == null) {
      throw StateError('未找到教学楼索引：$buildingIndex');
    }
    final res = await ThuKitFailure.guard(
      () => client.classrooms.availability(building: ref, week: weekNumber),
    );
    return ClassroomStateResult(
      validWeekNumbers: Uint32List.fromList(res.data.validWeeks),
      currentWeekNumber: res.data.week,
      datesOfCurrentWeek: res.data.weekDates,
      classroomStates: res.data.rooms
          .map(
            (r) => ClassroomState(
              name: r.name,
              statuses: r.slots
                  .map((slot) => slot.status.name)
                  .toList(growable: false),
            ),
          )
          .toList(growable: false),
    );
  }

  // --- Library ---

  Future<LibraryAreaTree> loadLibraryAreaTree() async {
    final res = await loadLibraryAreaTreeResult();
    return LibraryAreaTree(areas: res.areas);
  }

  Future<LibraryAreaTreeResult> loadLibraryAreaTreeResult() =>
      loadLibraryAreaTreeWithPolicy(RuntimeReadPolicy.refresh);

  Future<LibraryAreaTreeResult> loadLibraryAreaTreeWithPolicy(
    RuntimeReadPolicy policy,
  ) async {
    final cached = _cachedLibraryAreaTree;
    if (policy == RuntimeReadPolicy.cacheOnly) {
      if (cached == null) {
        throw const ThuKitFailure(service: 'library', code: 'cache_miss');
      }
      return LibraryAreaTreeResult(
        areas: cached.areas,
        generatedAt: cached.generatedAt,
        source: 'cache',
        status: cached.status,
      );
    }
    if (policy == RuntimeReadPolicy.preferFreshCache && cached != null) {
      return LibraryAreaTreeResult(
        areas: cached.areas,
        generatedAt: cached.generatedAt,
        source: 'cache',
        status: cached.status,
      );
    }
    final res = await ThuKitFailure.guard(() => client.library.directory());
    clearLibraryRefs();
    final areas = <LibraryArea>[];
    for (var i = 0; i < res.data.libraries.length; i++) {
      final lib = res.data.libraries[i];
      final id = BigInt.from(i + 1);
      if (lib.reference != null) {
        _libraryRefs[id] = lib.reference!;
      }
      areas.add(
        LibraryArea(
          id: id,
          name: lib.name,
          englishName: lib.englishName,
          isValid: lib.isValid,
          totalCount: lib.totalSeats,
          availableCount: lib.availableSeats,
        ),
      );
    }
    final result = LibraryAreaTreeResult(
      areas: areas,
      generatedAt: _isoTime(res.metadata),
      source: _sourceLabel(res.metadata),
      status: 'ok',
    );
    _cachedLibraryAreaTree = result;
    return result;
  }

  Future<LibraryAreaTree> loadLibraryFloors({
    required BigInt libraryId,
  }) async {
    final libRef = _libraryRefs[libraryId];
    if (libRef == null) {
      throw StateError('请先刷新图书馆列表');
    }
    final res = await ThuKitFailure.guard(() => client.library.floors(libRef));
    final floors = <LibraryArea>[];
    for (var i = 0; i < res.data.items.length; i++) {
      final f = res.data.items[i];
      final id = libraryId * BigInt.from(1000) + BigInt.from(i + 1);
      if (f.reference != null) {
        _floorRefs[id] = f.reference!;
      }
      floors.add(
        LibraryArea(
          id: id,
          name: f.name,
          isValid: f.isValid,
          totalCount: f.totalSeats,
          availableCount: f.availableSeats,
        ),
      );
    }
    return LibraryAreaTree(areas: floors);
  }

  Future<LibraryAreaTree> loadLibrarySectionsForDay({
    required BigInt floorId,
    required int dayOffset,
  }) async {
    final floorRef = _floorRefs[floorId];
    if (floorRef == null) {
      throw StateError('请先选择楼层');
    }
    final sdkDay = dayOffset > 0
        ? sdk.LibraryDay.tomorrow
        : sdk.LibraryDay.today;
    final res = await ThuKitFailure.guard(
      () => client.library.sections(floor: floorRef, day: sdkDay),
    );
    final sections = <LibraryArea>[];
    for (var i = 0; i < res.data.items.length; i++) {
      final sec = res.data.items[i];
      final id = floorId * BigInt.from(1000) + BigInt.from(i + 1);
      if (sec.reference != null) {
        _sectionRefs[id] = sec.reference!;
      }
      sections.add(
        LibraryArea(
          id: id,
          name: sec.name,
          isValid: sec.isValid,
          totalCount: sec.totalSeats,
          availableCount: sec.availableSeats,
        ),
      );
    }
    return LibraryAreaTree(areas: sections);
  }

  Future<LibraryDaySegments> loadLibraryDaySegments({
    required BigInt sectionId,
  }) async {
    final res = await loadLibraryDaySegmentsResult(sectionId: sectionId);
    return LibraryDaySegments(segments: res.segments);
  }

  Future<LibraryDaySegmentsResult> loadLibraryDaySegmentsResult({
    required BigInt sectionId,
  }) => loadLibraryDaySegmentsForDayResult(sectionId: sectionId, dayOffset: 0);

  Future<LibraryDaySegmentsResult> loadLibraryDaySegmentsForDayResult({
    required BigInt sectionId,
    required int dayOffset,
  }) async {
    final secRef = _sectionRefs[sectionId];
    if (secRef == null) {
      throw StateError('请先选择区域');
    }
    final res = await ThuKitFailure.guard(
      () => client.library.timeWindows(secRef),
    );
    final segments = <LibraryDaySegment>[];
    for (var i = 0; i < res.data.items.length; i++) {
      final w = res.data.items[i];
      final id = sectionId * BigInt.from(1000) + BigInt.from(i + 1);
      _windowRefs[id] = w.reference;
      segments.add(
        LibraryDaySegment(
          day: res.data.campusDate,
          startTime: w.startsAt,
          endTime: w.endsAt,
          id: id,
        ),
      );
    }
    return LibraryDaySegmentsResult(
      sectionId: sectionId,
      segments: segments,
      generatedAt: _isoTime(res.metadata),
      source: _sourceLabel(res.metadata),
      status: 'ok',
    );
  }

  Future<LibrarySeatAvailability> loadLibrarySeats({
    required BigInt areaId,
    required BigInt segmentId,
    required String day,
    required String startTime,
    required String endTime,
  }) async {
    final windowRef = _windowRefs[segmentId];
    if (windowRef == null) {
      throw StateError('请先选择开放时段');
    }
    final res = await ThuKitFailure.guard(() => client.library.seats(windowRef));
    _availabilityRefs[segmentId] = res.data.reference;
    final seats = <LibrarySeat>[];
    for (var i = 0; i < res.data.seats.length; i++) {
      final seat = res.data.seats[i];
      final id = segmentId * BigInt.from(10000) + BigInt.from(i + 1);
      _seatRefs[id] = seat;
      seats.add(
        LibrarySeat(
          id: id,
          name: seat.name,
          status: seat.isAvailable ? 1 : 6,
          areaType: 1,
          isValid: true,
        ),
      );
    }
    return LibrarySeatAvailability(seats: seats);
  }

  Future<LibrarySeatBrowseResult> loadLibrarySeatsWithSockets({
    required BigInt areaId,
    required BigInt segmentId,
    required String day,
    required String startTime,
    required String endTime,
  }) async {
    final avail = await loadLibrarySeats(
      areaId: areaId,
      segmentId: segmentId,
      day: day,
      startTime: startTime,
      endTime: endTime,
    );
    String? socketError;
    final socketBySeatRef = <sdk.LibrarySeatReference, LibrarySocketState>{};
    final availRef = _availabilityRefs[segmentId];
    if (availRef != null) {
      try {
        final socketsRes = await ThuKitFailure.guard(
          () => client.library.sockets(availRef),
        );
        for (final item in socketsRes.data.statuses) {
          socketBySeatRef[item.seat] = switch (item.state) {
            sdk.LibrarySocketState.available => LibrarySocketState.available,
            sdk.LibrarySocketState.unavailable => LibrarySocketState.unavailable,
            sdk.LibrarySocketState.unknown => LibrarySocketState.unknown,
          };
        }
      } on Object catch (error) {
        socketError = thuKitErrorMessage(error);
      }
    }
    final seats = avail.seats.map((s) {
      final sdkSeat = _seatRefs[s.id];
      final socketState = sdkSeat != null
          ? (socketBySeatRef[sdkSeat.reference] ?? LibrarySocketState.unknown)
          : LibrarySocketState.unknown;
      return LibrarySeatWithSocket(
        id: s.id,
        name: s.name,
        status: s.status,
        areaType: s.areaType,
        isValid: s.isValid,
        socketStatus: socketState,
      );
    }).toList(growable: false);
    return LibrarySeatBrowseResult(seats: seats, socketError: socketError);
  }

  Future<LibrarySocketStatuses> loadLibrarySocketStatus({
    required BigInt sectionId,
  }) async {
    return const LibrarySocketStatuses(records: <LibrarySocketStatusRecord>[]);
  }

  Future<LibraryReservations> loadLibraryReservations() async {
    final res = await ThuKitFailure.guard(() => client.library.reservations());
    _reservationRefs.clear();
    final items = <LibraryReservation>[];
    for (var i = 0; i < res.data.reservations.length; i++) {
      final r = res.data.reservations[i];
      String? selector;
      if (r.reference != null) {
        selector = 'res-$i';
        _reservationRefs[selector] = r.reference!;
      }
      items.add(
        LibraryReservation(
          selector: selector,
          position: r.position,
          time: r.time,
          status: r.status,
        ),
      );
    }
    return LibraryReservations(
      reservations: items,
      generatedAt: _isoTime(res.metadata),
      source: _sourceLabel(res.metadata),
      status: 'ok',
    );
  }

  Future<CampusRuntimeStatus> bookLibrarySeat({
    required BigInt sectionId,
    required BigInt segmentId,
    required BigInt seatId,
  }) async {
    final windowRef = _windowRefs[segmentId];
    final seat = _seatRefs[seatId];
    if (windowRef == null || seat == null) {
      throw StateError('座位引用已失效，请重新查询座位');
    }
    await ThuKitFailure.guard(() => client.library.reserve(windowRef, seat));
    return status();
  }

  Future<CampusRuntimeStatus> cancelLibraryBooking({
    required String selector,
  }) async {
    final ref = _reservationRefs[selector];
    if (ref == null) {
      throw StateError('预约引用已失效，请刷新预约列表');
    }
    await ThuKitFailure.guard(() => client.library.cancel(ref));
    return status();
  }

  Future<CampusRuntimeStatus> setLibrarySocketState({
    required BigInt sectionId,
    required BigInt seatId,
    required bool isAvailable,
  }) async {
    throw UnsupportedError('暂不支持上报插座状态');
  }

  // --- Info News ---

  InfoNewsItem _mapNewsArticle(sdk.NewsArticle a, String id) {
    _newsArticleRefs[id] = a.reference;
    return InfoNewsItem(
      id: id,
      title: a.title,
      link: '',
      publishedAt: a.publishedAt,
      source: a.source,
      topped: a.topped,
      channel: a.channel,
      favorited: a.favorited,
    );
  }

  InfoNewsPage _mapNewsPage(sdk.ReadResult<sdk.NewsPage> res, String feed) {
    final items = res.data.articles
        .asMap()
        .entries
        .map(
          (e) => _mapNewsArticle(
            e.value,
            '$feed:${res.data.page}:${e.key}:${e.value.title.hashCode}',
          ),
        )
        .toList(growable: false);
    return InfoNewsPage(
      feed: feed,
      items: items,
      empty: items.isEmpty,
      generatedAt: _isoTime(res.metadata),
      source: _sourceLabel(res.metadata),
      status: 'ok',
    );
  }

  Future<InfoNewsCatalog> loadInfoNewsCatalog() async {
    final res = await ThuKitFailure.guard(() => client.news.catalog());
    _newsSourceRefs.clear();
    _newsChannelRefs.clear();
    _newsChannelRefsByLabel.clear();
    final sources = res.data.sources.asMap().entries.map((e) {
      final id = 'src-${e.key}';
      _newsSourceRefs[id] = e.value.reference;
      return InfoNewsFilter(id: id, label: e.value.name);
    }).toList(growable: false);
    final channels = res.data.channels.asMap().entries.map((e) {
      final id = 'ch-${e.key}';
      _newsChannelRefs[id] = e.value.reference;
      _newsChannelRefsByLabel[e.value.title] = e.value.reference;
      return InfoNewsFilter(id: id, label: e.value.title);
    }).toList(growable: false);
    return InfoNewsCatalog(
      sources: sources,
      channels: channels,
      generatedAt: _isoTime(res.metadata),
      source: _sourceLabel(res.metadata),
      status: 'ok',
    );
  }

  Future<InfoNewsPage> loadInfoNews({
    required int page,
    int pageSize = 20,
    String? sourceId,
    String? channelId,
  }) => loadInfoNewsWithPolicy(
    page: page,
    pageSize: pageSize,
    sourceId: sourceId,
    channelId: channelId,
    policy: RuntimeReadPolicy.refresh,
  );

  Future<InfoNewsPage> loadInfoNewsWithPolicy({
    required int page,
    int pageSize = 20,
    String? sourceId,
    String? channelId,
    required RuntimeReadPolicy policy,
  }) async {
    final res = await ThuKitFailure.guard(
      () => client.news.articles(
        page: page,
        pageSize: pageSize,
        source: sourceId != null ? _newsSourceRefs[sourceId] : null,
        channel: channelId != null ? _newsChannelRefs[channelId] : null,
        policy: _sdkReadPolicy(policy),
      ),
    );
    return _mapNewsPage(res, 'articles');
  }

  Future<InfoNewsPage> searchInfoNews({
    required int page,
    required String keyword,
    String? channelFilterLabel,
    bool exactMatch = false,
  }) async {
    final res = await ThuKitFailure.guard(
      () => client.news.search(
        page: page,
        keyword: keyword,
        channel: channelFilterLabel != null
            ? (_newsChannelRefs[channelFilterLabel] ??
                  _newsChannelRefsByLabel[channelFilterLabel])
            : null,
        exactMatch: exactMatch,
        policy: sdk.ReadPolicy.refresh,
      ),
    );
    return _mapNewsPage(res, 'search');
  }

  Future<InfoNewsDetail> loadInfoNewsDetail({required String articleId}) async {
    final res = await loadInfoNewsDetailResult(articleId: articleId);
    return InfoNewsDetail(
      id: res.id,
      title: res.title,
      contentHtml: res.contentHtml,
      summary: res.summary,
      attachments: res.attachments,
    );
  }

  Future<InfoNewsDetailResult> loadInfoNewsDetailResult({
    required String articleId,
  }) async {
    final ref = _newsArticleRefs[articleId];
    if (ref == null) {
      throw StateError('文章引用已失效，请刷新列表后重试');
    }
    final res = await ThuKitFailure.guard(
      () => client.news.article(reference: ref, policy: sdk.ReadPolicy.refresh),
    );
    return InfoNewsDetailResult(
      id: articleId,
      title: res.data.title,
      contentHtml: res.data.contentHtml,
      summary: res.data.summary,
      attachments: res.data.attachments
          .asMap()
          .entries
          .map((e) {
            final rawId = e.value.id?.trim();
            return InfoNewsAttachment(
              id: (rawId != null && rawId.isNotEmpty) ? rawId : 'att-${e.key}',
              name: e.value.name,
            );
          })
          .toList(growable: false),
      generatedAt: _isoTime(res.metadata),
      source: _sourceLabel(res.metadata),
      status: 'ok',
    );
  }

  Future<InfoNewsFavorites> loadInfoNewsFavorites() async {
    final res = await ThuKitFailure.guard(() => client.news.favorites());
    final items = res.data.articles
        .asMap()
        .entries
        .map((e) => _mapNewsArticle(e.value, 'fav:${e.key}:${e.value.title.hashCode}'))
        .toList(growable: false);
    return InfoNewsFavorites(
      items: items,
      empty: items.isEmpty,
      generatedAt: _isoTime(res.metadata),
      source: _sourceLabel(res.metadata),
      status: 'ok',
    );
  }

  Future<InfoNewsSubscriptions> loadInfoNewsSubscriptions() async {
    final res = await ThuKitFailure.guard(() => client.news.subscriptions());
    _newsSubRefs.clear();
    final rules = res.data.rules.asMap().entries.map((e) {
      final selector = 'sub-${e.key}';
      _newsSubRefs[selector] = e.value.reference;
      return InfoNewsSubscription(
        selector: selector,
        title: e.value.title,
        order: e.value.order.toInt(),
        sources: e.value.sources,
        channels: e.value.channels,
        keyword: e.value.keyword,
      );
    }).toList(growable: false);
    return InfoNewsSubscriptions(
      rules: rules,
      generatedAt: _isoTime(res.metadata),
      source: _sourceLabel(res.metadata),
      status: 'ok',
    );
  }

  Future<InfoNewsPage> loadInfoNewsSubscriptionPage({
    required String selector,
    int page = 1,
  }) async {
    final ref = _newsSubRefs[selector];
    if (ref == null) {
      throw StateError('订阅规则引用已失效，请刷新订阅列表');
    }
    final res = await ThuKitFailure.guard(
      () => client.news.subscriptionArticles(reference: ref, page: page),
    );
    return _mapNewsPage(res, 'subscription:$selector');
  }

  Future<CampusRuntimeStatus> addInfoNewsFavorite({
    required BigInt generation,
    required String articleId,
  }) async {
    final ref = _newsArticleRefs[articleId];
    if (ref == null) throw StateError('文章引用已失效，请刷新列表');
    await ThuKitFailure.guard(() => client.news.addFavorite(ref));
    return status();
  }

  Future<CampusRuntimeStatus> removeInfoNewsFavorite({
    required BigInt generation,
    required String articleId,
  }) async {
    final ref = _newsArticleRefs[articleId];
    if (ref == null) throw StateError('文章引用已失效，请刷新列表');
    await ThuKitFailure.guard(() => client.news.removeFavorite(ref));
    return status();
  }

  Future<CampusRuntimeStatus> addInfoNewsSubscription({
    String? channelId,
    String? sourceId,
    String? keyword,
  }) async {
    await ThuKitFailure.guard(
      () => client.news.addSubscription(
        channel: channelId != null ? _newsChannelRefs[channelId] : null,
        source: sourceId != null ? _newsSourceRefs[sourceId] : null,
        keyword: keyword,
      ),
    );
    return status();
  }

  Future<CampusRuntimeStatus> removeInfoNewsSubscription({
    required String selector,
  }) async {
    final ref = _newsSubRefs[selector];
    if (ref == null) throw StateError('订阅规则引用已失效，请刷新订阅列表');
    await ThuKitFailure.guard(() => client.news.removeSubscription(ref));
    return status();
  }

  // --- Network (TUNet / USEREG SelfService) ---

  Future<TunetNetworkStatus> loadTunetStatus() async {
    final obs = await ThuKitFailure.guard(
      () => client.network.observePortalStatus(),
    );
    final online = obs.registration == sdk.PortalAddressRegistration.registered;
    return TunetNetworkStatus(
      state: obs.registration.name,
      online: online,
      signal: online ? 'online' : 'offline',
    );
  }

  Future<CampusRuntimeStatus> loginTunet({
    required String username,
    required String password,
  }) async {
    final profiles = await ThuKitFailure.guard(() => client.network.profiles.list());
    final existing = profiles
        .where(
          (p) =>
              p.label == username && p.method == sdk.NetworkAccessMethod.portal,
        )
        .firstOrNull;
    final sdk.NetworkProfile profile = existing ??
        await ThuKitFailure.guard(
          () => client.network.profiles.save(
            label: username,
            username: username,
            method: sdk.NetworkAccessMethod.portal,
          ),
        );
    final prepared = await ThuKitFailure.guard(
      () => client.network.profiles.prepareFill(profile.id),
    );
    await ThuKitFailure.guard(
      () => client.network.connectPortal(
        profile: prepared,
        password: password,
      ),
    );
    return status();
  }

  Future<TunetNetworkStatus> disconnectTunet() async {
    final res = await ThuKitFailure.guard(
      () => client.network.disconnectPortal(),
    );
    final online = res.state == sdk.PortalConnectionState.connected;
    return TunetNetworkStatus(
      state: res.state.name,
      online: online,
      signal: online ? 'connected' : 'disconnected',
    );
  }

  Future<UseregAccount> loadUseregAccount() async {
    final res = await ThuKitFailure.guard(() => client.selfService.account());
    final authStatus = await ThuKitFailure.guard(() => client.auth.status());
    final a = res.data;
    return UseregAccount(
      username: authStatus.selfService.username ?? '',
      contactEmail: a.contactEmail,
      contactPhone: a.contactPhone,
      contactLandline: a.contactLandline,
      realName: a.realName,
      status: a.status,
      userGroup: a.userGroup,
      location: a.location,
      allowedDevices: a.allowedDevices,
    );
  }

  Future<UseregBalance> loadUseregBalance() async {
    final res = await ThuKitFailure.guard(() => client.selfService.usage());
    final u = res.data;
    return UseregBalance(
      productName: u.productName,
      usedBytes: u.usedBytes,
      usedSeconds: u.usedSeconds,
      accountBalance: u.accountBalance,
      settlementDate: u.settlementDate,
    );
  }

  Future<List<UseregDevice>> loadUseregDevices() async {
    final res = await ThuKitFailure.guard(
      () => client.selfService.onlineDevices(),
    );
    _deviceRefs.clear();
    final devices = <UseregDevice>[];
    for (var i = 0; i < res.data.length; i++) {
      final d = res.data[i];
      _deviceRefs[i] = d.reference;
      devices.add(
        UseregDevice(
          index: i,
          ip4: d.ipv4,
          ip6: d.ipv6,
          loggedAt: d.loggedAt,
          authPermission: d.authorization,
          macSuffix: d.macSuffix,
        ),
      );
    }
    return devices;
  }

  Future<CampusRuntimeStatus> disconnectUseregDevice({
    required int index,
  }) async {
    if (!_deviceRefs.containsKey(index)) {
      throw StateError('设备引用已失效，请刷新在线设备列表');
    }
    throw UnsupportedError('请在网络自助网页端管理设备下线');
  }
}

final thuKitWorkspaceAdapterProvider = FutureProvider<ThuKitWorkspaceAdapter>((
  ref,
) async {
  final client = await ref.watch(thuKitClientProvider.future);
  final adapter = ThuKitWorkspaceAdapter(client);
  var lastResetGen = ServiceDataSyncBus.instance.resetGeneration;
  void handleSync() {
    final nextResetGen = ServiceDataSyncBus.instance.resetGeneration;
    if (nextResetGen == lastResetGen) return;
    lastResetGen = nextResetGen;
    adapter.clearCache();
  }

  ServiceDataSyncBus.instance.addListener(handleSync);
  ref.onDispose(() {
    ServiceDataSyncBus.instance.removeListener(handleSync);
  });
  return adapter;
});
