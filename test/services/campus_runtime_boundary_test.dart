import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:thudo/app.dart';
import 'package:thudo/data/campus_runtime.dart';
import 'package:thudo/data/overview_repository.dart';
import 'package:thudo/data/registrar_repository.dart';
import 'package:thudo/data/service_catalog_repository.dart';
import 'package:thudo/features/overview/overview_data.dart';
import 'package:thudo/features/services/service_models.dart';
import 'package:thudo/src/rust/api/academic.dart' as academic_api;
import 'package:thudo/src/rust/api/campus.dart' as campus_api;
import 'package:thudo/src/rust/api/runtime.dart' as runtime_api;
import 'package:thudo/src/rust/api/service_catalog.dart' as service_catalog_api;
import 'package:thudo/src/rust/campus_card_read.dart' as card_api;
import 'package:thudo/src/rust/library_read.dart' as library_api;
import 'package:thudo/state/campus_auth_controller.dart';
import 'package:thudo/state/overview_controller.dart';

void main() {
  test('rejects unknown or incomplete runtime status envelopes', () {
    expect(
      () => validateCampusRuntimeStatus(
        const runtime_api.CampusRuntimeStatusDto(
          state: 'future_state',
          secondFactorMethods: [],
          overviewAvailable: false,
          automaticRecoveryEnabled: false,
        ),
      ),
      throwsA(isA<StateError>()),
    );

    expect(
      () => validateCampusRuntimeStatus(
        const runtime_api.CampusRuntimeStatusDto(
          state: 'authenticated',
          secondFactorMethods: [],
          overviewAvailable: false,
          automaticRecoveryEnabled: false,
        ),
      ),
      throwsA(isA<StateError>()),
    );

    const signedOut = runtime_api.CampusRuntimeStatusDto(
      state: 'signed_out',
      secondFactorMethods: [],
      overviewAvailable: false,
      automaticRecoveryEnabled: false,
    );
    expect(validateCampusRuntimeStatus(signedOut), signedOut);
  });

  test(
    'validates Learn IDs and keeps a proven empty list distinct from invalid data',
    () {
      expect(validateLearnCourses(const <LearnCourse>[]), isEmpty);
      expect(
        () => validateLearnCourses(const [
          runtime_api.LearnCourseDto(courseId: 'same-course', title: '课程一'),
          runtime_api.LearnCourseDto(courseId: 'same-course', title: '课程二'),
        ]),
        throwsA(isA<StateError>()),
      );

      expect(
        () => validateLearnAnnouncements(const [
          runtime_api.LearnAnnouncementDto(
            courseId: 'course-a',
            announcementId: 'announcement-a',
            title: '通知',
            publishedAt: 'not-a-timestamp',
            expired: false,
          ),
        ], courseId: 'course-a'),
        throwsA(isA<StateError>()),
      );

      expect(
        () => validateLearnCourses(const [
          runtime_api.LearnCourseDto(
            courseId: 'course-a',
            title: '课程',
            courseCode: '',
          ),
        ]),
        throwsA(isA<StateError>()),
      );
      expect(
        () => validateLearnAnnouncements(const [
          runtime_api.LearnAnnouncementDto(
            courseId: 'course-a',
            announcementId: 'announcement-a',
            title: '通知',
            publishedAt: '2026-09-11T08:00:00Z',
            expiresAt: '2026-09-10T08:00:00Z',
            expired: false,
          ),
        ], courseId: 'course-a'),
        throwsA(isA<StateError>()),
      );
    },
  );

  test('validates INFO news provenance and keeps stale cache explicit', () {
    const item = runtime_api.InfoNewsItemDto(
      id: 'news-1',
      title: '公告',
      link: '/news/news-1',
      publishedAt: '2026-09-20 08:00:00',
      source: '教务处',
      topped: false,
      channel: '通知',
      favorited: false,
    );
    const live = runtime_api.InfoNewsPageDto(
      feed: 'list',
      items: [item],
      empty: false,
      generatedAt: '2026-09-20T00:00:00Z',
      source: 'live',
      status: 'ready',
    );
    expect(validateInfoNewsPage(live), live);

    const stale = runtime_api.InfoNewsPageDto(
      feed: 'search',
      items: [item],
      empty: false,
      generatedAt: '2026-09-19T00:00:00Z',
      source: 'cache',
      status: 'stale',
      error: '实时公告暂时不可用，当前显示已验证缓存',
    );
    expect(validateInfoNewsPage(stale), stale);

    expect(
      () => validateInfoNewsPage(
        const runtime_api.InfoNewsPageDto(
          feed: 'list',
          items: [item],
          empty: false,
          generatedAt: '2026-09-20T00:00:00Z',
          source: 'live',
          status: 'stale',
          error: '实时公告暂时不可用',
        ),
      ),
      throwsA(isA<StateError>()),
    );
    expect(
      () => validateInfoNewsPage(
        const runtime_api.InfoNewsPageDto(
          feed: 'list',
          items: [item],
          empty: false,
          generatedAt: '2026-09-20T00:00:00Z',
          source: 'cache',
          status: 'stale',
        ),
      ),
      throwsA(isA<StateError>()),
    );
  });

  test('validates slow-service provenance and exact query context', () {
    const classroom = runtime_api.ClassroomBuildingsResultDto(
      buildings: [runtime_api.ClassroomBuildingDto(name: '楼栋一', weekNumber: 3)],
      generatedAt: '2026-09-20T00:00:00Z',
      source: 'live',
      status: 'ready',
    );
    expect(validateClassroomBuildingsResult(classroom), classroom);
    expect(
      () => validateClassroomBuildingsResult(
        const runtime_api.ClassroomBuildingsResultDto(
          buildings: [
            runtime_api.ClassroomBuildingDto(name: '楼栋一', weekNumber: 3),
          ],
          generatedAt: '2026-09-20T00:00:00Z',
          source: 'live',
          status: 'stale',
          error: '实时楼栋暂不可用',
        ),
      ),
      throwsA(isA<StateError>()),
    );

    final electricity = runtime_api.ElectricityPaymentHistoryResultDto(
      records: [
        runtime_api.ElectricityPaymentRecordDto(
          sourceColumns: [
            'room',
            '7',
            '2026-09-14 10:11:12',
            'payment',
            '20.50',
            '成功',
          ],
          sequence: BigInt.from(7),
          occurredAt: '2026-09-14 10:11:12',
          amount: 20.5,
          status: '成功',
        ),
      ],
      empty: false,
      generatedAt: '2026-09-20T00:00:00Z',
      source: 'cache',
      status: 'stale',
      error: '实时电费暂不可用，当前显示已验证缓存',
    );
    expect(validateElectricityPaymentHistoryResult(electricity), electricity);
    expect(
      () => validateElectricityPaymentHistoryResult(
        runtime_api.ElectricityPaymentHistoryResultDto(
          records: [electricity.records.first],
          empty: true,
          generatedAt: electricity.generatedAt,
          source: electricity.source,
          status: electricity.status,
          error: electricity.error,
        ),
      ),
      throwsA(isA<StateError>()),
    );

    const card = runtime_api.CampusCardTransactionsResultDto(
      startDate: '2026-09-14',
      endDate: '2026-09-20',
      transactionType: 'any',
      transactions: [
        card_api.CampusCardTransactionDto(
          transactionId: 'tx-1',
          summary: '午餐',
          occurredAt: '2026-09-19 12:00:00',
          postBalanceCents: 12000,
          amountCents: -345,
          merchantAddress: '食堂',
          merchantName: '食堂',
          transactionName: '消费',
        ),
      ],
      generatedAt: '2026-09-20T00:00:00Z',
      source: 'cache',
      status: 'ready',
    );
    expect(
      validateCampusCardTransactionsResult(
        card,
        startDate: '2026-09-14',
        endDate: '2026-09-20',
      ),
      card,
    );
    expect(
      () => validateCampusCardTransactionsResult(
        card,
        startDate: '2026-09-13',
        endDate: '2026-09-20',
      ),
      throwsA(isA<StateError>()),
    );

    const account = card_api.CampusCardAccountDto(
      displayName: '测试用户',
      departmentName: '测试院系',
      departmentId: 1,
      effectiveAt: '2026-01-01',
      validUntil: '2027-12-31',
      balanceCents: 12345,
      cardStatus: '正常',
      lastTransactionAt: '',
      dailyLimitCents: 50000,
      oneTimeLimitCents: 10000,
    );
    const liveAccount = runtime_api.CampusCardAccountResultDto(
      account: account,
      generatedAt: '2026-09-20T00:00:00Z',
      source: 'live',
      status: 'ready',
    );
    expect(validateCampusCardAccountResult(liveAccount), liveAccount);

    const staleAccount = runtime_api.CampusCardAccountResultDto(
      account: account,
      generatedAt: '2026-09-19T00:00:00Z',
      source: 'cache',
      status: 'stale',
      error: '实时校园卡服务暂不可用，当前显示已验证缓存',
    );
    expect(validateCampusCardAccountResult(staleAccount), staleAccount);
    expect(
      () => validateCampusCardAccountResult(
        const runtime_api.CampusCardAccountResultDto(
          account: account,
          generatedAt: '2026-09-20T00:00:00Z',
          source: 'live',
          status: 'stale',
          error: '实时校园卡服务暂不可用',
        ),
      ),
      throwsA(isA<StateError>()),
    );
    expect(
      () => validateCampusCardAccountResult(
        const runtime_api.CampusCardAccountResultDto(
          account: account,
          generatedAt: '2026-09-19T00:00:00Z',
          source: 'cache',
          status: 'stale',
        ),
      ),
      throwsA(isA<StateError>()),
    );
    expect(
      () => validateCampusCardAccountResult(
        const runtime_api.CampusCardAccountResultDto(
          account: card_api.CampusCardAccountDto(
            displayName: '测试用户',
            departmentName: '测试院系',
            departmentId: 1,
            effectiveAt: '2026-01-01',
            validUntil: '2027-12-31',
            balanceCents: -1,
            cardStatus: '正常',
            lastTransactionAt: '',
            dailyLimitCents: 50000,
            oneTimeLimitCents: 10000,
          ),
          generatedAt: '2026-09-20T00:00:00Z',
          source: 'live',
          status: 'ready',
        ),
      ),
      throwsA(isA<StateError>()),
    );
    expect(
      () => validateCampusCardAccountResult(
        const runtime_api.CampusCardAccountResultDto(
          account: card_api.CampusCardAccountDto(
            displayName: '测试\n用户',
            departmentName: '测试院系',
            departmentId: 1,
            effectiveAt: '2026-01-01',
            validUntil: '2027-12-31',
            balanceCents: 12345,
            cardStatus: '正常',
            lastTransactionAt: '',
            dailyLimitCents: 50000,
            oneTimeLimitCents: 10000,
          ),
          generatedAt: '2026-09-20T00:00:00Z',
          source: 'live',
          status: 'ready',
        ),
      ),
      throwsA(isA<StateError>()),
    );

    final library = runtime_api.LibraryAreaTreeResultDto(
      areas: [
        library_api.LibraryAreaDto(
          id: BigInt.from(351),
          name: '北馆阅览区',
          isValid: true,
          childAreas: const [],
        ),
      ],
      generatedAt: '2026-09-19T00:00:00Z',
      source: 'cache',
      status: 'stale',
      error: '实时图书馆区域服务暂不可用，当前显示已验证缓存',
    );
    expect(validateLibraryAreaTreeResult(library), library);
    expect(
      () => validateLibraryAreaTreeResult(
        runtime_api.LibraryAreaTreeResultDto(
          areas: library.areas,
          generatedAt: library.generatedAt,
          source: 'live',
          status: 'stale',
          error: '实时图书馆区域服务暂不可用',
        ),
      ),
      throwsA(isA<StateError>()),
    );
    expect(
      () => validateLibraryAreaTreeResult(
        runtime_api.LibraryAreaTreeResultDto(
          areas: library.areas,
          generatedAt: library.generatedAt,
          source: 'cache',
          status: 'stale',
        ),
      ),
      throwsA(isA<StateError>()),
    );
  });

  test(
    'independent service proof does not require primary identity success',
    () {
      const primarySignedOut = runtime_api.CampusRuntimeStatusDto(
        state: 'signed_out',
        secondFactorMethods: [],
        overviewAvailable: false,
        automaticRecoveryEnabled: false,
      );
      const service = ServiceItem(
        id: 'tunet',
        title: '校园网',
        category: ServiceCategory.connectivity,
        status: ServiceStatus.available,
        availability: 'available',
      );

      expect(isCampusServiceLoginConfirmed(primarySignedOut, service), isTrue);
      expect(isTunetLoginConfirmed(primarySignedOut, service), isFalse);
      expect(
        isTunetLoginConfirmed(
          primarySignedOut,
          const ServiceItem(
            id: 'tunet',
            title: '校园网',
            category: ServiceCategory.connectivity,
            status: ServiceStatus.available,
            availability: 'available',
            capabilities: ['read_network_status', 'disconnect_network'],
          ),
        ),
        isTrue,
      );
      expect(
        isCampusServiceLoginConfirmed(
          const runtime_api.CampusRuntimeStatusDto(
            state: 'signed_out',
            secondFactorMethods: [],
            overviewAvailable: false,
            automaticRecoveryEnabled: false,
            error: '校园网账号或密码错误，请检查后重试',
          ),
          service,
        ),
        isFalse,
      );
    },
  );

  testWidgets('Registrar service action reaches the Registrar gateway', (
    tester,
  ) async {
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.binding.setSurfaceSize(const Size(1200, 900));

    final runtime = _RegistrarRuntime();
    final catalog = ServiceCatalogRepository(
      loadBridgeCatalog: () async =>
          const service_catalog_api.ServiceCatalogDto(
            services: [
              service_catalog_api.ServiceCatalogEntryDto(
                id: 'registrar',
                category: 'administration',
                categoryDisplayNameKey: 'service_category.administration',
                presentation: service_catalog_api.ServicePresentationDto(
                  displayName: '教务系统',
                  displayNameKey: 'service.registrar.name',
                  iconKey: 'school',
                ),
                availability: 'available',
                authenticationSource: 'identity_and_service_session',
                visibleByDefault: true,
                capabilities: [
                  service_catalog_api.ServiceCapabilityMetadataDto(
                    key: 'read_grades',
                    displayNameKey: 'service_capability.read_grades',
                    access: 'read',
                    authentication: 'identity_and_service_session',
                  ),
                ],
              ),
            ],
          ),
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          campusRuntimeProvider.overrideWith((ref) async => runtime),
          overviewRepositoryProvider.overrideWithValue(
            _FixedOverviewRepository(),
          ),
          serviceCatalogRepositoryProvider.overrideWithValue(catalog),
        ],
        child: const ThudoApp(),
      ),
    );
    await tester.pumpAndSettle();

    // The home page shows only the user's pinned services, so reach the
    // Registrar card through the full service catalog.
    await tester.tap(find.text('服务').first);
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('教务系统'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('教务系统'));
    await tester.pumpAndSettle();
    final gradesTab = find.byKey(const ValueKey('service-action-read_grades'));
    if (gradesTab.evaluate().isNotEmpty) {
      await tester.tap(gradesTab);
      await tester.pumpAndSettle();
    }

    expect(runtime.gradeCalls, 1);
    expect(find.text('数据库原理'), findsOneWidget);
    expect(find.text('2026-春 · 3 学分 · 绩点 4.00'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Learn course action reaches the Learn gateway', (tester) async {
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.binding.setSurfaceSize(const Size(1200, 900));

    final runtime = _LearnRuntime();
    final catalog = ServiceCatalogRepository(
      loadBridgeCatalog: () async => _singleCapabilityCatalog(
        id: 'learn',
        title: '网络学堂',
        category: 'academic',
        availability: 'available',
        authentication: 'identity_and_service_session',
        capability: 'read_courses',
      ),
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          campusRuntimeProvider.overrideWith((ref) async => runtime),
          overviewRepositoryProvider.overrideWithValue(
            _FixedOverviewRepository(),
          ),
          serviceCatalogRepositoryProvider.overrideWithValue(catalog),
        ],
        child: const ThudoApp(),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('网络学堂').first);
    await tester.pumpAndSettle();
    final coursesTab = find.byKey(const ValueKey('service-action-read_courses'));
    if (coursesTab.evaluate().isNotEmpty) {
      await tester.tap(coursesTab);
      await tester.pumpAndSettle();
    }

    expect(runtime.courseCalls, 1);
    expect(find.text('真实课程 DTO'), findsAtLeastNWidgets(1));
    expect(find.text('REAL-001'), findsAtLeastNWidgets(1));
    expect(tester.takeException(), isNull);
  });

  testWidgets('schedule action reaches the full-semester runtime gateway', (
    tester,
  ) async {
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.binding.setSurfaceSize(const Size(1200, 900));

    final runtime = _OverviewRuntime(
      sectionErrors: const campus_api.CampusOverviewSectionErrorsDto(
        courses: 'courses_failed',
      ),
    );
    final catalog = ServiceCatalogRepository(
      loadBridgeCatalog: () async => _singleCapabilityCatalog(
        id: 'learn',
        title: '网络学堂',
        category: 'academic',
        availability: 'available',
        authentication: 'identity_and_service_session',
        capability: 'read_schedule',
      ),
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          campusRuntimeProvider.overrideWith((ref) async => runtime),
          serviceCatalogRepositoryProvider.overrideWithValue(catalog),
        ],
        child: const ThudoApp(),
      ),
    );
    await tester.pumpAndSettle();

    final scheduleCallsBeforeTap = runtime.scheduleCalls;
    await tester.tap(find.text('课表').first);
    await tester.pumpAndSettle();

    expect(runtime.scheduleCalls, scheduleCallsBeforeTap + 1);
    expect(runtime.overviewCalls, 1);
    expect(find.text('来自真实 overview gateway'), findsOneWidget);
    expect(find.text('概览数据未确认'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('session recovery keeps the service detail route open', (
    tester,
  ) async {
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.binding.setSurfaceSize(const Size(1200, 900));

    final runtime = _SessionRecoveryRuntime();
    final overviewRepository = _SessionRecoveryOverviewRepository();
    var catalogProviderBuilds = 0;
    var catalogBridgeLoads = 0;

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          campusRuntimeProvider.overrideWith((ref) async => runtime),
          overviewRepositoryProvider.overrideWithValue(overviewRepository),
          serviceCatalogRepositoryProvider.overrideWith((ref) {
            catalogProviderBuilds++;
            return ServiceCatalogRepository(
              loadBridgeCatalog: () async {
                catalogBridgeLoads++;
                return _singleCapabilityCatalog(
                  id: 'registrar',
                  title: '教务系统',
                  category: 'administration',
                  availability: runtime.established
                      ? 'available'
                      : 'requires_service_session',
                  authentication: 'identity_and_service_session',
                  capability: 'read_grades',
                );
              },
            );
          }),
        ],
        child: const ThudoApp(),
      ),
    );
    await tester.pumpAndSettle();

    final initialOverviewLoads = overviewRepository.loadCalls;
    final initialCatalogProviderBuilds = catalogProviderBuilds;
    final initialCatalogBridgeLoads = catalogBridgeLoads;
    expect(initialOverviewLoads, greaterThanOrEqualTo(1));
    expect(initialCatalogProviderBuilds, greaterThanOrEqualTo(1));
    expect(initialCatalogBridgeLoads, greaterThanOrEqualTo(1));

    await tester.tap(find.text('服务').first);
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('教务系统'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('教务系统'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('workspace-connect')));
    await tester.pumpAndSettle();

    expect(runtime.establishCalls, 1);
    expect(overviewRepository.loadCalls, greaterThan(initialOverviewLoads));
    expect(catalogProviderBuilds, greaterThan(initialCatalogProviderBuilds));
    expect(catalogBridgeLoads, greaterThan(initialCatalogBridgeLoads));
    expect(find.byKey(const ValueKey('workspace-registrar')), findsOneWidget);
    expect(find.byKey(const ValueKey('workspace-connect')), findsNothing);
    expect(tester.takeException(), isNull);
  });
}

service_catalog_api.ServiceCatalogDto _singleCapabilityCatalog({
  required String id,
  required String title,
  required String category,
  required String availability,
  required String authentication,
  required String capability,
}) {
  return service_catalog_api.ServiceCatalogDto(
    services: [
      service_catalog_api.ServiceCatalogEntryDto(
        id: id,
        category: category,
        categoryDisplayNameKey: 'service_category.$category',
        presentation: service_catalog_api.ServicePresentationDto(
          displayName: title,
          displayNameKey: 'service.$id.name',
          iconKey: 'school',
        ),
        availability: availability,
        authenticationSource: authentication,
        visibleByDefault: true,
        capabilities: [
          service_catalog_api.ServiceCapabilityMetadataDto(
            key: capability,
            displayNameKey: 'service_capability.$capability',
            access:
                capability == 'read_schedule' ||
                    capability == 'read_courses' ||
                    capability == 'read_grades'
                ? 'read'
                : 'action',
            authentication: authentication,
          ),
        ],
      ),
    ],
  );
}

class _FixedOverviewRepository extends OverviewRepository {
  @override
  Future<OverviewData> load() async => const OverviewData(
    source: OverviewSource.live,
    semesterLabel: '2026 · 秋季学期',
  );
}

class _SessionRecoveryOverviewRepository extends OverviewRepository {
  var loadCalls = 0;

  @override
  Future<OverviewData> load() async {
    loadCalls++;
    if (loadCalls == 1) {
      throw StateError('overview session is stale');
    }
    return const OverviewData(
      source: OverviewSource.live,
      semesterLabel: '2026 · 秋季学期',
      courses: [
        Course(
          startTime: '08:00',
          endTime: '09:35',
          title: '会话恢复后的课程',
          location: '六教 315',
          accent: Color(0xFF2D8D72),
        ),
      ],
    );
  }
}

class _RegistrarRuntime
    implements CampusRuntimeGateway, RegistrarRuntimeGateway {
  var gradeCalls = 0;

  final _status = const runtime_api.CampusRuntimeStatusDto(
    state: 'authenticated',
    username: 'student',
    secondFactorMethods: [],
    overviewAvailable: true,
    automaticRecoveryEnabled: false,
  );

  @override
  Future<runtime_api.CampusRuntimeStatusDto> status() async => _status;

  @override
  Future<runtime_api.CampusRuntimeStatusDto> login({
    required String username,
    required String password,
    bool? graduate,
    bool stageSelectionExplicit = false,
    bool trustDevice = false,
    bool rememberCredentials = false,
  }) async => _status;

  @override
  Future<runtime_api.CampusRuntimeStatusDto> sendSecondFactorCode({
    required String method,
  }) async => _status;

  @override
  Future<runtime_api.CampusRuntimeStatusDto> completeSecondFactor({
    required String method,
    required String verificationCode,
  }) async => _status;

  @override
  Future<campus_api.CampusOverviewFacadeDto> loadOverview({
    required String date,
  }) async => throw UnimplementedError();

  @override
  Future<CampusGradeReport> loadGrades() => loadRegistrarGrades();

  @override
  Future<runtime_api.CampusRuntimeStatusDto> logout() async =>
      const runtime_api.CampusRuntimeStatusDto(
        state: 'signed_out',
        secondFactorMethods: [],
        overviewAvailable: false,
        automaticRecoveryEnabled: false,
      );

  @override
  Future<RegistrarGradeReport> loadRegistrarGrades() async {
    gradeCalls++;
    return const academic_api.CampusGradeReportDto(
      stage: 'undergraduate',
      courses: [
        academic_api.CampusGradeDto(
          courseName: '数据库原理',
          credit: 3,
          grade: 'A',
          gradePoint: 4,
          semester: '2026-春',
        ),
      ],
    );
  }

  @override
  Future<RegistrarExamReport> loadRegistrarUndergraduateExams() async =>
      const runtime_api.CampusExamReportDto(
        stage: 'undergraduate',
        examCount: 0,
        exams: [],
      );
}

class _LearnRuntime
    implements CampusRuntimeGateway, LearnAnnouncementsRuntimeGateway {
  var courseCalls = 0;

  final _status = const runtime_api.CampusRuntimeStatusDto(
    state: 'authenticated',
    username: 'student',
    secondFactorMethods: [],
    overviewAvailable: true,
    automaticRecoveryEnabled: false,
  );

  @override
  Future<runtime_api.CampusRuntimeStatusDto> status() async => _status;

  @override
  Future<runtime_api.CampusRuntimeStatusDto> login({
    required String username,
    required String password,
    bool? graduate,
    bool stageSelectionExplicit = false,
    bool trustDevice = false,
    bool rememberCredentials = false,
  }) async => _status;

  @override
  Future<runtime_api.CampusRuntimeStatusDto> sendSecondFactorCode({
    required String method,
  }) async => _status;

  @override
  Future<runtime_api.CampusRuntimeStatusDto> completeSecondFactor({
    required String method,
    required String verificationCode,
  }) async => _status;

  @override
  Future<campus_api.CampusOverviewFacadeDto> loadOverview({
    required String date,
  }) async => throw UnimplementedError();

  @override
  Future<CampusGradeReport> loadGrades() async => throw UnimplementedError();

  @override
  Future<runtime_api.CampusRuntimeStatusDto> logout() async =>
      const runtime_api.CampusRuntimeStatusDto(
        state: 'signed_out',
        secondFactorMethods: [],
        overviewAvailable: false,
        automaticRecoveryEnabled: false,
      );

  @override
  Future<List<LearnCourse>> loadLearnCourses() async {
    courseCalls++;
    return const [
      runtime_api.LearnCourseDto(
        courseId: 'learn-course-1',
        title: '真实课程 DTO',
        courseCode: 'REAL-001',
      ),
    ];
  }

  @override
  Future<List<LearnAnnouncement>> loadLearnAnnouncements({
    required String courseId,
  }) async => const [];
}

class _OverviewRuntime
    implements CampusRuntimeGateway, SemesterScheduleRuntimeGateway {
  _OverviewRuntime({this.sectionErrors});

  var overviewCalls = 0;
  var scheduleCalls = 0;
  final campus_api.CampusOverviewSectionErrorsDto? sectionErrors;

  final _status = const runtime_api.CampusRuntimeStatusDto(
    state: 'authenticated',
    username: 'student',
    secondFactorMethods: [],
    overviewAvailable: true,
    automaticRecoveryEnabled: false,
  );

  @override
  Future<runtime_api.CampusRuntimeStatusDto> status() async => _status;

  @override
  Future<runtime_api.CampusRuntimeStatusDto> login({
    required String username,
    required String password,
    bool? graduate,
    bool stageSelectionExplicit = false,
    bool trustDevice = false,
    bool rememberCredentials = false,
  }) async => _status;

  @override
  Future<runtime_api.CampusRuntimeStatusDto> sendSecondFactorCode({
    required String method,
  }) async => _status;

  @override
  Future<runtime_api.CampusRuntimeStatusDto> completeSecondFactor({
    required String method,
    required String verificationCode,
  }) async => _status;

  @override
  Future<campus_api.CampusOverviewFacadeDto> loadOverview({
    required String date,
  }) async {
    overviewCalls++;
    return campus_api.CampusOverviewFacadeDto(
      requestedDate: date,
      source: 'live',
      status: 'ready',
      overview: campus_api.CampusOverviewDto(
        date: date,
        generatedAt: '${date}T08:00:00Z',
        semester: '2026-fall',
        courseCount: 1,
        pendingTodoCount: 0,
        completedTodoCount: 0,
        todaySchedule: [
          campus_api.CampusScheduleDto(
            id: 'overview-course-1',
            title: '来自真实 overview gateway',
            kind: 'course',
            startsAt: '${date}T08:00:00+08:00',
            endsAt: '${date}T09:35:00+08:00',
            allDay: false,
            location: '真实地点',
          ),
        ],
        upcomingTodos: const [],
        nextSchedule: null,
      ),
      sectionErrors: sectionErrors,
    );
  }

  @override
  Future<campus_api.CampusSemesterScheduleDto> loadSemesterSchedule() async {
    scheduleCalls++;
    return campus_api.CampusSemesterScheduleDto(
      semester: '2026-2027-1',
      stage: 'graduate',
      firstDay: '2026-09-14',
      lastDay: '2026-09-27',
      weekCount: 2,
      currentWeek: 1,
      generatedAt: '2026-09-19T00:00:00Z',
      source: 'live',
      status: 'ready',
      events: [
        campus_api.CampusScheduleDto(
          id: 'semester-overview-course-1',
          title: '来自真实 overview gateway',
          kind: 'course',
          startsAt: '2026-09-17T08:00:00+08:00',
          endsAt: '2026-09-17T09:35:00+08:00',
          allDay: false,
          location: '真实地点',
        ),
      ],
    );
  }

  @override
  Future<CampusGradeReport> loadGrades() async => throw UnimplementedError();

  @override
  Future<runtime_api.CampusRuntimeStatusDto> logout() async => _status;
}

class _SessionRecoveryRuntime
    implements CampusRuntimeGateway, CampusServiceSessionRuntimeGateway {
  var establishCalls = 0;
  var established = false;

  final _status = const runtime_api.CampusRuntimeStatusDto(
    state: 'authenticated',
    username: 'student',
    secondFactorMethods: [],
    overviewAvailable: true,
    automaticRecoveryEnabled: false,
  );

  @override
  Future<runtime_api.CampusRuntimeStatusDto> status() async => _status;

  @override
  Future<runtime_api.CampusRuntimeStatusDto> login({
    required String username,
    required String password,
    bool? graduate,
    bool stageSelectionExplicit = false,
    bool trustDevice = false,
    bool rememberCredentials = false,
  }) async => _status;

  @override
  Future<runtime_api.CampusRuntimeStatusDto> sendSecondFactorCode({
    required String method,
  }) async => _status;

  @override
  Future<runtime_api.CampusRuntimeStatusDto> completeSecondFactor({
    required String method,
    required String verificationCode,
  }) async => _status;

  @override
  Future<campus_api.CampusOverviewFacadeDto> loadOverview({
    required String date,
  }) async => throw UnimplementedError();

  @override
  Future<CampusGradeReport> loadGrades() async => throw UnimplementedError();

  @override
  Future<runtime_api.CampusRuntimeStatusDto> logout() async => _status;

  @override
  Future<runtime_api.CampusRuntimeStatusDto> establishServiceSession({
    required String service,
  }) async {
    establishCalls++;
    established = true;
    return _status;
  }

  @override
  Future<runtime_api.CampusRuntimeStatusDto> loginTunet({
    required String username,
    required String password,
  }) async => _status;

  @override
  Future<CampusServiceCatalog> serviceCatalog() async {
    return _singleCapabilityCatalog(
      id: 'registrar',
      title: '教务系统',
      category: 'administration',
      availability: established ? 'available' : 'requires_service_session',
      authentication: 'identity_and_service_session',
      capability: 'read_grades',
    );
  }
}
