import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:thukit/campus_card.dart' as card_sdk;
import 'package:thukit/classrooms.dart' as class_sdk;
import 'package:thukit/electricity.dart' as elec_sdk;
import 'package:thukit/laundry.dart' as laundry_sdk;
import 'package:thukit/learn.dart' as learn_sdk;
import 'package:thukit/library.dart' as lib_sdk;
import 'package:thukit/read.dart' as provenance;
import 'package:thukit/registrar_calendar.dart' as reg_sdk;

import 'package:thudo/core/service_data_sync.dart';
import 'package:thudo/core/core.dart';
import 'package:thudo/data/experience_preferences.dart';
import 'package:thudo/data/laundry_read.dart';
import 'package:thudo/data/residence_preferences.dart';
import 'package:thudo/data/thukit_campus_card_read.dart';
import 'package:thudo/data/thukit_classrooms_read.dart';
import 'package:thudo/data/thukit_electricity_read.dart';
import 'package:thudo/data/thukit_failure.dart';
import 'package:thudo/data/thukit_learn_read.dart';
import 'package:thudo/data/thukit_library_read.dart';
import 'package:thudo/data/thukit_registrar_read.dart';
import 'package:thudo/features/overview/widgets/service_glance_preview.dart';
import 'package:thudo/features/services/widgets/service_card.dart';
import 'package:thudo/state/residence_preferences_controller.dart';
import 'package:thudo/state/thukit_campus_card_controller.dart';
import 'package:thudo/state/thukit_classrooms_controller.dart';
import 'package:thudo/state/thukit_electricity_controller.dart';
import 'package:thudo/state/thukit_laundry_controller.dart';
import 'package:thudo/state/thukit_learn_controller.dart';
import 'package:thudo/state/thukit_library_controller.dart';
import 'package:thudo/state/thukit_registrar_controller.dart';

provenance.ReadMetadata _meta(provenance.ReadPolicy policy) =>
    provenance.ReadMetadata(
      source: policy == provenance.ReadPolicy.refresh
          ? provenance.ReadSource.live
          : provenance.ReadSource.clientCache,
      freshness: policy == provenance.ReadPolicy.refresh
          ? provenance.CacheFreshness.notApplicable
          : provenance.CacheFreshness.fresh,
      observedAt: DateTime.now().toUtc(),
      coverage: provenance.ReadCoverage.complete,
    );

class _RecordingElectricityRead implements ThuKitElectricityRead {
  final List<provenance.ReadPolicy> remainderPolicies = [];
  final List<provenance.ReadPolicy> historyPolicies = [];
  Object? failOnRefresh;
  Completer<provenance.ReadResult<elec_sdk.ElectricityRemainder>>?
      pendingRefresh;

  @override
  Future<provenance.ReadResult<elec_sdk.ElectricityRemainder>> remainder({
    provenance.ReadPolicy policy = provenance.ReadPolicy.preferFreshCache,
  }) async {
    remainderPolicies.add(policy);
    if (policy == provenance.ReadPolicy.refresh && failOnRefresh != null) {
      throw failOnRefresh!;
    }
    if (policy == provenance.ReadPolicy.refresh && pendingRefresh != null) {
      return pendingRefresh!.future;
    }
    return provenance.ReadResult(
      data: elec_sdk.ElectricityRemainder(
        value: policy == provenance.ReadPolicy.refresh ? 55.25 : 42.50,
        updateTime: '2026-12-29 20:30',
      ),
      metadata: _meta(policy),
    );
  }

  @override
  Future<provenance.ReadResult<elec_sdk.ElectricityPaymentHistory>>
      paymentHistory({
    provenance.ReadPolicy policy = provenance.ReadPolicy.preferFreshCache,
  }) async {
    historyPolicies.add(policy);
    return provenance.ReadResult(
      data: elec_sdk.ElectricityPaymentHistory(isEmpty: true, records: const []),
      metadata: _meta(policy),
    );
  }
}

class _RecordingCampusCardRead implements ThuKitCampusCardRead {
  final List<provenance.ReadPolicy> accountPolicies = [];
  final List<provenance.ReadPolicy> txPolicies = [];

  @override
  Future<provenance.ReadResult<card_sdk.CampusCardAccount>> account({
    provenance.ReadPolicy policy = provenance.ReadPolicy.preferFreshCache,
  }) async {
    accountPolicies.add(policy);
    return provenance.ReadResult(
      data: card_sdk.CampusCardAccount(
        displayName: '测试同学',
        displayNameLatin: 'Test',
        departmentName: '软件学院',
        departmentId: BigInt.from(1),
        effectiveAt: '2024-09-01',
        validUntil: '2028-07-01',
        balanceCents: BigInt.from(
          policy == provenance.ReadPolicy.refresh ? 18800 : 12300,
        ),
        cardStatus: '正常',
        lastTransactionAt: '2026-12-29',
        dailyLimitCents: BigInt.from(20000),
        oneTimeLimitCents: BigInt.from(5000),
      ),
      metadata: _meta(policy),
    );
  }

  @override
  Future<provenance.ReadResult<card_sdk.CampusCardTransactions>> transactions({
    required String startDate,
    required String endDate,
    card_sdk.CampusCardTransactionType type =
        card_sdk.CampusCardTransactionType.any,
    provenance.ReadPolicy policy = provenance.ReadPolicy.preferFreshCache,
  }) async {
    txPolicies.add(policy);
    return provenance.ReadResult(
      data: card_sdk.CampusCardTransactions(
        startDate: startDate,
        endDate: endDate,
        transactionType: type,
        items: const [],
      ),
      metadata: _meta(policy),
    );
  }

  @override
  Future<card_sdk.CampusCardInteraction?> pendingInteraction() async => null;

  @override
  Future<void> submitPassword(String password) async {}

  @override
  Future<bool> cancelPasswordChallenge() async => false;
}

class _RecordingLearnRead implements ThuKitLearnRead {
  final List<provenance.ReadPolicy> coursesPolicies = [];

  @override
  Future<provenance.ReadResult<learn_sdk.LearnCourseCatalog>> courses({
    provenance.ReadPolicy policy = provenance.ReadPolicy.preferFreshCache,
  }) async {
    coursesPolicies.add(policy);
    return provenance.ReadResult(
      data: learn_sdk.LearnCourseCatalog(
        semester: '2026-2027-1',
        courses: const [],
      ),
      metadata: _meta(policy),
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _RecordingClassroomsRead implements ThuKitClassroomsRead {
  final List<provenance.ReadPolicy> buildingsPolicies = [];

  @override
  Future<provenance.ReadResult<class_sdk.ClassroomBuildings>> buildings({
    provenance.ReadPolicy policy = provenance.ReadPolicy.preferFreshCache,
  }) async {
    buildingsPolicies.add(policy);
    return provenance.ReadResult(
      data: class_sdk.ClassroomBuildings(items: const []),
      metadata: _meta(policy),
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _RecordingLibraryRead implements ThuKitLibraryRead {
  final List<provenance.ReadPolicy> directoryPolicies = [];

  @override
  Future<provenance.ReadResult<lib_sdk.LibraryDirectory>> directory({
    provenance.ReadPolicy policy = provenance.ReadPolicy.preferFreshCache,
  }) async {
    directoryPolicies.add(policy);
    return provenance.ReadResult(
      data: lib_sdk.LibraryDirectory(libraries: const []),
      metadata: _meta(policy),
    );
  }

  @override
  Future<provenance.ReadResult<lib_sdk.LibraryReservations>>
      reservations() async => provenance.ReadResult(
            data: lib_sdk.LibraryReservations(reservations: const []),
            metadata: _meta(provenance.ReadPolicy.refresh),
          );

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _RecordingRegistrarRead implements ThuKitRegistrarRead {
  final List<provenance.ReadPolicy> gradesPolicies = [];
  final List<provenance.ReadPolicy> examsPolicies = [];
  final List<provenance.ReadPolicy> schedulePolicies = [];

  @override
  Future<provenance.ReadResult<reg_sdk.GradeReport>> grades({
    reg_sdk.GradeSource? source,
    provenance.ReadPolicy policy = provenance.ReadPolicy.preferFreshCache,
  }) async {
    gradesPolicies.add(policy);
    return provenance.ReadResult(
      data: reg_sdk.GradeReport(
        stage: reg_sdk.AcademicStage.graduate,
        kind: reg_sdk.GradeReportKind.firstDegree,
        courses: const [],
      ),
      metadata: _meta(policy),
    );
  }

  @override
  Future<provenance.ReadResult<reg_sdk.ExamReport>> exams({
    provenance.ReadPolicy policy = provenance.ReadPolicy.preferFreshCache,
  }) async {
    examsPolicies.add(policy);
    return provenance.ReadResult(
      data: reg_sdk.ExamReport(
        stage: reg_sdk.AcademicStage.graduate,
        exams: const [],
      ),
      metadata: _meta(policy),
    );
  }

  @override
  Future<provenance.ReadResult<reg_sdk.SemesterSchedule>> semesterSchedule({
    provenance.ReadPolicy policy = provenance.ReadPolicy.preferFreshCache,
  }) async {
    schedulePolicies.add(policy);
    return provenance.ReadResult(
      data: reg_sdk.SemesterSchedule(
        semester: '2026-2027-1',
        stage: reg_sdk.AcademicStage.graduate,
        firstDay: '2026-09-14',
        lastDay: '2027-01-17',
        weekCount: 16,
        currentWeek: 16,
        events: const [],
      ),
      metadata: _meta(policy),
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _RecordingLaundryGateway implements PolicyAwareLaundryReadGateway {
  final List<laundry_sdk.ReadPolicy> roomsPolicies = [];

  @override
  Future<List<laundry_sdk.LaundryProviderOption>> providers() async => const [
    laundry_sdk.LaundryProviderOption(key: 'haier', label: '海尔'),
  ];

  @override
  Future<List<laundry_sdk.LaundryBuildingGroup>> buildings(
    String provider,
  ) =>
      buildingsWithPolicy(provider, policy: laundry_sdk.ReadPolicy.preferFreshCache);

  @override
  Future<List<laundry_sdk.LaundryBuildingGroup>> buildingsWithPolicy(
    String provider, {
    required laundry_sdk.ReadPolicy policy,
  }) async => [
    laundry_sdk.LaundryBuildingGroup(
      key: 'zijing',
      label: '紫荆公寓',
      buildings: [
        laundry_sdk.LaundryBuilding(
          id: 'b1',
          name: '紫荆1号楼',
          provider: provider,
        ),
      ],
    ),
  ];

  @override
  Future<laundry_sdk.LaundryRoomsReport> rooms({
    required String provider,
    required String buildingId,
  }) =>
      roomsWithPolicy(
        provider: provider,
        buildingId: buildingId,
        policy: laundry_sdk.ReadPolicy.refresh,
      );

  @override
  Future<laundry_sdk.LaundryRoomsReport> roomsWithPolicy({
    required String provider,
    required String buildingId,
    required laundry_sdk.ReadPolicy policy,
  }) async {
    roomsPolicies.add(policy);
    return laundry_sdk.LaundryRoomsReport(
      provider: provider,
      fetchedAt: DateTime.now().toUtc(),
      rooms: const [],
      failedCategories: const [],
    );
  }
}

void main() {
  setUp(() {
    ServiceDataSyncBus.instance.reset();
  });

  group('Core controllers MUST pass ReadPolicy.refresh on explicit refresh()', () {
    test('electricity remainder & history controllers forward ReadPolicy.refresh', () async {
      final read = _RecordingElectricityRead();
      final container = ProviderContainer(
        overrides: [
          thuKitElectricityReadProvider.overrideWith((ref) async => read),
        ],
      );
      addTearDown(container.dispose);

      await container.read(thuKitElectricityRemainderProvider.future);
      expect(read.remainderPolicies, [provenance.ReadPolicy.preferFreshCache]);

      await container.read(thuKitElectricityRemainderProvider.notifier).refresh();
      expect(read.remainderPolicies, [
        provenance.ReadPolicy.preferFreshCache,
        provenance.ReadPolicy.refresh,
      ]);

      await container.read(thuKitElectricityHistoryProvider.future);
      expect(read.historyPolicies, [provenance.ReadPolicy.preferFreshCache]);

      await container.read(thuKitElectricityHistoryProvider.notifier).refresh();
      expect(read.historyPolicies, [
        provenance.ReadPolicy.preferFreshCache,
        provenance.ReadPolicy.refresh,
      ]);
    });

    test('campus_card, learn, classrooms, library, grades, exams, schedule controllers forward ReadPolicy.refresh', () async {
      final card = _RecordingCampusCardRead();
      final learn = _RecordingLearnRead();
      final classrooms = _RecordingClassroomsRead();
      final library = _RecordingLibraryRead();
      final registrar = _RecordingRegistrarRead();

      final container = ProviderContainer(
        overrides: [
          thuKitCampusCardReadProvider.overrideWith((ref) async => card),
          thuKitLearnReadProvider.overrideWith((ref) async => learn),
          thuKitClassroomsReadProvider.overrideWith((ref) async => classrooms),
          thuKitLibraryReadProvider.overrideWith((ref) async => library),
          thuKitRegistrarReadProvider.overrideWith((ref) async => registrar),
        ],
      );
      addTearDown(container.dispose);

      await container.read(thuKitCampusCardAccountProvider.future);
      await container.read(thuKitCampusCardAccountProvider.notifier).refresh();
      expect(card.accountPolicies, [
        provenance.ReadPolicy.preferFreshCache,
        provenance.ReadPolicy.refresh,
      ]);

      await container.read(thuKitLearnCoursesProvider.future);
      await container.read(thuKitLearnCoursesProvider.notifier).refresh();
      expect(learn.coursesPolicies, [
        provenance.ReadPolicy.preferFreshCache,
        provenance.ReadPolicy.refresh,
      ]);

      await container.read(thuKitClassroomBuildingsProvider.future);
      await container.read(thuKitClassroomBuildingsProvider.notifier).refresh();
      expect(classrooms.buildingsPolicies, [
        provenance.ReadPolicy.preferFreshCache,
        provenance.ReadPolicy.refresh,
      ]);

      await container.read(thuKitLibraryDirectoryProvider.future);
      await container.read(thuKitLibraryDirectoryProvider.notifier).refresh();
      expect(library.directoryPolicies, [
        provenance.ReadPolicy.preferFreshCache,
        provenance.ReadPolicy.refresh,
      ]);

      await container.read(thuKitGradesProvider.future);
      await container.read(thuKitGradesProvider.notifier).refresh();
      expect(registrar.gradesPolicies, [
        provenance.ReadPolicy.preferFreshCache,
        provenance.ReadPolicy.refresh,
      ]);

      await container.read(thuKitExamsProvider.future);
      await container.read(thuKitExamsProvider.notifier).refresh();
      expect(registrar.examsPolicies, [
        provenance.ReadPolicy.preferFreshCache,
        provenance.ReadPolicy.refresh,
      ]);

      await container.read(thuKitSemesterScheduleProvider.future);
      await container.read(thuKitSemesterScheduleProvider.notifier).refresh();
      expect(registrar.schedulePolicies, [
        provenance.ReadPolicy.preferFreshCache,
        provenance.ReadPolicy.refresh,
      ]);
    });

    test('refreshPreferredLaundryRoomsForContainer forces ReadPolicy.refresh instead of PreferFreshCache', () async {
      final laundry = _RecordingLaundryGateway();
      final prefs = const ResidencePreferences(
        laundryBuilding: LaundryBuildingPreference(
          provider: 'haier',
          buildingId: 'b1',
          buildingName: '紫荆1号楼',
        ),
      );
      final container = ProviderContainer(
        overrides: [
          thuKitLaundryReadProvider.overrideWith((ref) async => laundry),
          residencePreferencesProvider.overrideWith(
            () => _FixedResidencePreferencesController(prefs),
          ),
        ],
      );
      addTearDown(container.dispose);

      // Cold start uses preferFreshCache.
      await container.read(preferredLaundryRoomsProvider.future);
      expect(laundry.roomsPolicies, [laundry_sdk.ReadPolicy.preferFreshCache]);

      // Explicit refresh MUST execute ReadPolicy.refresh before re-hydrating.
      await refreshPreferredLaundryRoomsForContainer(container);
      expect(laundry.roomsPolicies, [
        laundry_sdk.ReadPolicy.preferFreshCache,
        laundry_sdk.ReadPolicy.refresh,
      ]);
    });
  });

  group('ServiceGlancePreview interactive refresh enforces genuine live read & accurate error feedback', () {
    testWidgets('electricity card refresh executes ReadPolicy.refresh and updates from cached to live value', (tester) async {
      final elecRead = _RecordingElectricityRead();
      final pendingLive =
          Completer<provenance.ReadResult<elec_sdk.ElectricityRemainder>>();
      elecRead.pendingRefresh = pendingLive;

      final container = ProviderContainer(
        overrides: [
          thuKitElectricityReadProvider.overrideWith((ref) async => elecRead),
        ],
      );
      addTearDown(container.dispose);

      // Pre-populate provider from disk cache so card attaches to shared provider.
      await container.read(thuKitElectricityRemainderProvider.future);
      expect(elecRead.remainderPolicies, [provenance.ReadPolicy.preferFreshCache]);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            theme: ThudoTheme.dark(),
            home: Scaffold(
              body: SizedBox(
                width: 340,
                child: ServiceCardHeaderContext(
                  title: '宿舍电费',
                  icon: Icons.bolt,
                  accent: Colors.amber,
                  compact: false,
                  child: const ServiceGlancePreview(
                    serviceId: 'electricity',
                    enabled: true,
                    autoRefresh: false,
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('42.50'), findsOneWidget);

      // Tap refresh button: MUST NOT instantly show green checkmark while live fetch is pending.
      await tester.tap(find.byTooltip('刷新概况'));
      await tester.pump();
      expect(elecRead.remainderPolicies, [
        provenance.ReadPolicy.preferFreshCache,
        provenance.ReadPolicy.refresh,
      ]);
      expect(find.byKey(const ValueKey('glance-refresh-loading')), findsOneWidget);
      expect(find.byIcon(Icons.check_rounded), findsNothing);

      // Complete live fetch -> updates value to 55.25 and shows green check.
      pendingLive.complete(
        provenance.ReadResult(
          data: const elec_sdk.ElectricityRemainder(
            value: 55.25,
            updateTime: '2026-12-29 20:35',
          ),
          metadata: _meta(provenance.ReadPolicy.refresh),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('55.25'), findsOneWidget);
      expect(find.byIcon(Icons.check_rounded), findsOneWidget);
    });

    testWidgets('electricity card refresh failure shows error feedback and NEVER a fake green checkmark', (tester) async {
      final elecRead = _RecordingElectricityRead();
      final container = ProviderContainer(
        overrides: [
          thuKitElectricityReadProvider.overrideWith((ref) async => elecRead),
        ],
      );
      addTearDown(container.dispose);

      await container.read(thuKitElectricityRemainderProvider.future);
      elecRead.failOnRefresh = const ThuKitFailure(
        service: 'electricity',
        code: 'network_unavailable',
      );

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            theme: ThudoTheme.dark(),
            home: Scaffold(
              body: SizedBox(
                width: 340,
                child: ServiceCardHeaderContext(
                  title: '宿舍电费',
                  icon: Icons.bolt,
                  accent: Colors.amber,
                  compact: false,
                  child: const ServiceGlancePreview(
                    serviceId: 'electricity',
                    enabled: true,
                    autoRefresh: false,
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('刷新概况'));
      await tester.pumpAndSettle();

      expect(find.byIcon(Icons.check_rounded), findsNothing);
      expect(find.text('刷新失败'), findsOneWidget);
      expect(find.textContaining('刷新失败：'), findsOneWidget);
    });

    testWidgets('callback-based refresh never shows green checkmark if backend returned cached data', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: ThudoTheme.dark(),
          home: Scaffold(
            body: SizedBox(
              width: 340,
              child: ServiceCardHeaderContext(
                title: '宿舍电费',
                icon: Icons.bolt,
                accent: Colors.amber,
                compact: false,
                child: ServiceGlancePreview(
                  serviceId: 'electricity',
                  enabled: true,
                  useSharedProvider: false,
                  autoRefresh: false,
                  peek: (_) async => ServiceGlanceData(
                    headline: '42.50',
                    detail: '缓存',
                    source: 'cache',
                    status: 'ok',
                    generatedAt: DateTime.now().toUtc().toIso8601String(),
                  ),
                  refresh: (_) async => ServiceGlanceData(
                    headline: '42.50',
                    detail: '仍是缓存',
                    source: 'cache',
                    status: 'ok',
                    generatedAt: DateTime.now().toUtc().toIso8601String(),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('刷新概况'));
      await tester.pumpAndSettle();
      expect(find.byIcon(Icons.check_rounded), findsNothing);
    });
  });

  group('Static anti-regression guardrail: refresh() paths must never drop ReadPolicy.refresh', () {
    test('core controllers and workspace adapter forward ReadPolicy.refresh', () {
      final controllerChecks = <String, String>{
        'lib/state/thukit_electricity_controller.dart': 'provenance.ReadPolicy.refresh',
        'lib/state/thukit_campus_card_controller.dart': 'provenance.ReadPolicy.refresh',
        'lib/state/thukit_learn_controller.dart': 'provenance.ReadPolicy.refresh',
        'lib/state/thukit_classrooms_controller.dart': 'provenance.ReadPolicy.refresh',
        'lib/state/thukit_library_controller.dart': 'provenance.ReadPolicy.refresh',
        'lib/state/thukit_registrar_controller.dart': 'provenance.ReadPolicy.refresh',
        'lib/state/thukit_laundry_controller.dart': 'sdk.ReadPolicy.refresh',
      };
      for (final entry in controllerChecks.entries) {
        final content = File(entry.key).readAsStringSync();
        expect(
          content.contains(entry.value),
          isTrue,
          reason: '${entry.key} must explicitly pass ${entry.value} on refresh',
        );
      }

      final adapter = File('lib/data/thukit_workspace_adapter.dart').readAsStringSync();
      for (final forbidden in [
        'client.learn.courses()',
        'client.registrar.semesterSchedule()',
        'client.electricity.remainder()',
        'client.electricity.paymentHistory()',
        'client.classrooms.buildings()',
        'client.library.directory()',
      ]) {
        expect(
          adapter.contains(forbidden),
          isFalse,
          reason: 'ThuKitWorkspaceAdapter must forward _sdkReadPolicy(policy) instead of calling $forbidden',
        );
      }
    });
  });
}

class _FixedResidencePreferencesController
    extends ResidencePreferencesController {
  _FixedResidencePreferencesController(this._value);
  final ResidencePreferences _value;

  @override
  Future<ResidencePreferences> build() async => _value;
}
