import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:thudo/core/core.dart' show ThudoTheme;
import 'package:thudo/core/refresh_policy.dart';
import 'package:thudo/data/experience_preferences.dart';
import 'package:thudo/data/thukit_registrar_read.dart';
import 'package:thudo/features/overview/widgets/service_glance_preview.dart';
import 'package:thudo/features/services/peer_service_registry.dart';
import 'package:thudo/features/services/service_models.dart';
import 'package:thudo/state/thukit_academic_extra_controller.dart';
import 'package:thudo/state/thukit_registrar_controller.dart';
import 'package:thudo/data/thukit_library_read.dart';
import 'package:thudo/state/thukit_campus_life_extra_controller.dart'
    show libraryRoomRecordsProvider;
import 'package:thudo/state/thukit_library_controller.dart'
    show
        LibraryGlanceSnapshot,
        thuKitLibraryDirectoryProvider,
        thuKitLibraryReadProvider;
import 'package:thukit/library.dart' as lib_sdk;
import 'package:thukit/library_room.dart' as library_room;
import 'package:thukit/assessment.dart' hide ReadResult, ThuKitClient;
import 'package:thukit/course_score.dart' hide ReadResult, ThuKitClient;
import 'package:thukit/physical_exam.dart' hide ReadResult, ThuKitClient;
import 'package:thukit/program.dart' hide ReadResult, ThuKitClient;
import 'package:thukit/read.dart' as provenance;
import 'package:thukit/registrar_calendar.dart' as sdk;

class _FakeRegistrarRead implements ThuKitRegistrarRead {
  _FakeRegistrarRead();

  int gradeCalls = 0;
  Completer<provenance.ReadResult<sdk.GradeReport>>? nextGradesCompleter;
  List<sdk.CourseGrade> currentCourses = const [
    sdk.CourseGrade(
      courseName: '线性代数',
      credit: 4,
      grade: 'A',
      gradePoint: 4,
      oldGradePoint: 4,
      semester: '2025-2026-1',
    ),
  ];
  DateTime currentObservedAt = DateTime.now().toUtc().subtract(
    const Duration(minutes: 5),
  );

  @override
  Future<provenance.ReadResult<sdk.GradeReport>> grades({
    sdk.GradeSource? source,
    provenance.ReadPolicy policy = provenance.ReadPolicy.preferFreshCache,
  }) async {
    gradeCalls++;
    final pending = nextGradesCompleter;
    if (pending != null) {
      nextGradesCompleter = null;
      return pending.future;
    }
    return provenance.ReadResult(
      data: sdk.GradeReport(
        stage: sdk.AcademicStage.undergraduate,
        kind: sdk.GradeReportKind.firstDegree,
        courses: currentCourses,
      ),
      metadata: provenance.ReadMetadata(
        source: provenance.ReadSource.live,
        freshness: provenance.CacheFreshness.notApplicable,
        observedAt: currentObservedAt,
        coverage: provenance.ReadCoverage.complete,
      ),
    );
  }

  @override
  Future<provenance.ReadResult<sdk.SemesterSchedule>> semesterSchedule({
    provenance.ReadPolicy policy = provenance.ReadPolicy.preferFreshCache,
  }) =>
      throw UnimplementedError();

  @override
  Future<provenance.ReadResult<sdk.ExamReport>> exams({
    provenance.ReadPolicy policy = provenance.ReadPolicy.preferFreshCache,
  }) =>
      throw UnimplementedError();

  @override
  Future<provenance.ReadResult<sdk.LearnTermCalendar>> learnTerms() =>
      throw UnimplementedError();

  @override
  Future<provenance.ReadResult<sdk.SchoolCalendarImage>> schoolCalendarImage({
    int? year,
    required sdk.SchoolCalendarSemester semester,
    required sdk.SchoolCalendarLanguage language,
  }) => throw UnimplementedError();
}

class _FakeAcademicExtraGateway implements AcademicExtraGateway {
  int programCalls = 0;

  @override
  Future<provenance.ReadResult<ProgramCompletion>> programCompletion() async {
    programCalls++;
    return provenance.ReadResult(
      data: ProgramCompletion(
        completedCredit: 82.5,
        compulsoryCredit: 44.0,
        restrictedCredit: 22.5,
        electiveCredit: 16.0,
        excludedCredit: null,
        courseSets: const [],
        duplicatedCourses: const [],
      ),
      metadata: provenance.ReadMetadata(
        source: provenance.ReadSource.live,
        freshness: provenance.CacheFreshness.notApplicable,
        observedAt: DateTime.now().toUtc(),
        coverage: provenance.ReadCoverage.complete,
      ),
    );
  }

  @override
  Future<provenance.ReadResult<PhysicalExamReport>> physicalExamResult() =>
      throw UnimplementedError();

  @override
  Future<provenance.ReadResult<AssessmentList>> assessmentList() =>
      throw UnimplementedError();

  @override
  Future<AssessmentForm> assessmentForm({required String referenceId}) =>
      throw UnimplementedError();

  @override
  Future<provenance.ReadResult<CourseScore>> courseScore({
    required String courseId,
  }) => throw UnimplementedError();
}

Widget _appHost(Widget child, {ProviderContainer? container}) {
  final material = MaterialApp(
    theme: ThudoTheme.light(),
    home: Scaffold(body: Center(child: child)),
  );
  if (container == null) return material;
  return UncontrolledProviderScope(container: container, child: material);
}

void main() {
  group('serviceSupportsGlance native coverage (Task 5)', () {
    test('covers all required core and native peer services', () {
      const coreCapabilities = <String, String>{
        'registrar': 'read_grades',
        'learn': 'read_courses',
        'campus_card': 'read_card_balance',
        'electricity': 'read_electricity_remainder',
        'library': 'read_library_areas',
        'info': 'read_announcements',
        'laundry': 'read_laundry',
        'thos': 'read_pending',
        'extra_library_traffic': 'read_library_traffic',
        'extra_cloud': 'read_cloud_info',
        'extra_hall': 'read_hall_events',
        'extra_career': 'read_career_talks',
        'extra_bus': 'read_campus_bus',
      };

      for (final entry in coreCapabilities.entries) {
        final item = ServiceItem(
          id: entry.key,
          title: entry.key,
          category: ServiceCategory.campus,
          status: ServiceStatus.available,
          availability: 'available',
          capabilities: [entry.value],
        );
        expect(
          serviceSupportsGlance(item),
          isTrue,
          reason: '${entry.key} should support glance',
        );
      }

      const nativePeerIds = <String>[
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
      ];

      final peerById = {for (final item in buildPeerServiceItems()) item.id: item};
      for (final id in nativePeerIds) {
        final item = peerById[id];
        expect(item, isNotNull, reason: 'Peer service $id must exist');
        expect(
          serviceSupportsGlance(item!),
          isTrue,
          reason: 'Native peer service $id should support glance',
        );
      }
    });
  });

  group('card refresh button spinner and click blocking (Task 2)', () {
    testWidgets(
      'replaces refresh icon with CircularProgressIndicator(strokeWidth: 2), disables button, and blocks rapid clicks while in-flight',
      (tester) async {
        final now = DateTime.now().toUtc();
        final coordinator = ServiceRefreshCoordinator(clock: () => now);
        var refreshCalls = 0;
        final refreshCompleter = Completer<ServiceGlanceData>();

        await tester.pumpWidget(
          _appHost(
            ServiceGlancePreview(
              serviceId: 'campus_card',
              enabled: true,
              autoRefresh: false,
              useSharedProvider: false,
              refreshCoordinator: coordinator,
              load: (_) async => ServiceGlanceData(
                headline: '¥128.50',
                detail: '卡状态：正常',
                source: 'live',
                status: 'ok',
                generatedAt: now.subtract(const Duration(minutes: 3)).toIso8601String(),
              ),
              refresh: (_) {
                refreshCalls++;
                return refreshCompleter.future;
              },
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('¥128.50'), findsOneWidget);
        expect(find.text('在线 3m 前'), findsOneWidget);
        expect(find.byKey(const ValueKey('glance-refresh-icon')), findsOneWidget);

        // Tap refresh once — starts in-flight refresh.
        await tester.tap(find.byTooltip('刷新概况'));
        await tester.pump();

        expect(refreshCalls, 1);
        expect(find.byKey(const ValueKey('glance-refresh-loading')), findsOneWidget);
        final indicator = tester.widget<CircularProgressIndicator>(
          find.byType(CircularProgressIndicator),
        );
        expect(indicator.strokeWidth, 2);

        final button = tester.widget<IconButton>(find.byType(IconButton));
        expect(button.onPressed, isNull);

        // Rapid repeated taps must NOT queue additional refreshes.
        await tester.tap(find.byType(IconButton), warnIfMissed: false);
        await tester.tap(find.byType(IconButton), warnIfMissed: false);
        await tester.pump();
        expect(refreshCalls, 1);

        // Complete refresh -> spinner disappears, button re-enables, fresh data shown.
        refreshCompleter.complete(
          ServiceGlanceData(
            headline: '¥200.00',
            detail: '卡状态：正常',
            source: 'live',
            status: 'ok',
            generatedAt: now.toIso8601String(),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('¥200.00'), findsOneWidget);
        expect(find.text('在线 刚刚'), findsOneWidget);
        expect(find.byKey(const ValueKey('glance-refresh-icon')), findsOneWidget);
        expect(tester.widget<IconButton>(find.byType(IconButton)).onPressed, isNotNull);
      },
    );
  });

  group('unified single-source Riverpod cache & timestamp (Task 3)', () {
    testWidgets(
      'card and detail page share thuKitGradesProvider state and observedAt timestamp bidirectionally',
      (tester) async {
        final fakeRead = _FakeRegistrarRead();
        final container = ProviderContainer(
          overrides: [
            thuKitRegistrarReadProvider.overrideWith((ref) async => fakeRead),
          ],
        );
        addTearDown(container.dispose);

        // Pre-warm provider as if detail page or shared runtime initialized it.
        await container.read(thuKitGradesProvider.future);
        expect(fakeRead.gradeCalls, 1);

        await tester.pumpWidget(
          _appHost(
            Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const ServiceGlancePreview(
                  serviceId: 'registrar',
                  enabled: true,
                  autoRefresh: false,
                ),
                Consumer(
                  builder: (context, ref, _) {
                    final grades = ref.watch(thuKitGradesProvider);
                    return Text(
                      'detail-count:${grades.value?.data.courses.length ?? -1}',
                    );
                  },
                ),
              ],
            ),
            container: container,
          ),
        );
        await tester.pumpAndSettle();

        // Card renders directly from shared provider with ZERO extra network calls!
        expect(fakeRead.gradeCalls, 1);
        expect(find.text('1 门课程成绩'), findsOneWidget);
        expect(find.text('detail-count:1'), findsOneWidget);
        expect(find.text('在线 5m 前'), findsOneWidget);

        // 1. Refresh from the card -> updates detail page and timestamp immediately.
        fakeRead.currentCourses = const [
          sdk.CourseGrade(
            courseName: '线性代数',
            credit: 4,
            grade: 'A',
            gradePoint: 4,
            oldGradePoint: 4,
            semester: '2025-2026-1',
          ),
          sdk.CourseGrade(
            courseName: '数据结构',
            credit: 3,
            grade: 'A-',
            gradePoint: 3.7,
            oldGradePoint: 3.7,
            semester: '2025-2026-1',
          ),
        ];
        fakeRead.currentObservedAt = DateTime.now().toUtc();

        await tester.tap(find.byTooltip('刷新概况'));
        await tester.pumpAndSettle();

        expect(fakeRead.gradeCalls, 2);
        expect(find.text('2 门课程成绩'), findsOneWidget);
        expect(find.text('detail-count:2'), findsOneWidget);
        expect(find.text('在线 刚刚'), findsOneWidget);

        // 2. Refresh from inside the detail page -> updates the card immediately.
        fakeRead.currentCourses = [
          ...fakeRead.currentCourses,
          const sdk.CourseGrade(
            courseName: '操作系统',
            credit: 4,
            grade: 'A',
            gradePoint: 4,
            oldGradePoint: 4,
            semester: '2025-2026-2',
          ),
        ];
        await container.read(thuKitGradesProvider.notifier).refresh();
        await tester.pumpAndSettle();

        expect(fakeRead.gradeCalls, 3);
        expect(find.text('3 门课程成绩'), findsOneWidget);
        expect(find.text('detail-count:3'), findsOneWidget);
      },
    );

    testWidgets(
      'native peer service mounts passively without network storm and loads live data on refresh',
      (tester) async {
        final fakeGateway = _FakeAcademicExtraGateway();
        final container = ProviderContainer(
          overrides: [
            thuKitAcademicExtraGatewayProvider.overrideWith(
              (ref) async => fakeGateway,
            ),
          ],
        );
        addTearDown(container.dispose);

        await tester.pumpWidget(
          _appHost(
            const ServiceGlancePreview(
              serviceId: 'academic_program',
              enabled: true,
              autoRefresh: false,
            ),
            container: container,
          ),
        );
        await tester.pumpAndSettle();

        // Lightweight passive mount: zero network calls!
        expect(fakeGateway.programCalls, 0);
        expect(find.text('培养方案进度'), findsOneWidget);
        expect(find.text('待刷新'), findsOneWidget);

        // Tapping top-right refresh loads from shared programCompletionProvider.
        await tester.tap(find.byTooltip('刷新概况'));
        await tester.pumpAndSettle();

        expect(fakeGateway.programCalls, 1);
        expect(find.text('已修 82.5 学分'), findsOneWidget);
        expect(find.text('在线 刚刚'), findsOneWidget);
      },
    );
  });
  _registerLibraryGlanceTests();
}

class _FakeLibraryRead implements ThuKitLibraryRead {
  _FakeLibraryRead({
    required this.libraries,
    required this.reservationsList,
    DateTime? observedAt,
  }) : observedAt =
           observedAt ??
           DateTime.now().toUtc().subtract(const Duration(minutes: 12));

  List<lib_sdk.LibraryPlace> libraries;
  List<lib_sdk.LibraryReservation> reservationsList;
  DateTime observedAt;
  int directoryCalls = 0;
  int reservationCalls = 0;

  provenance.ReadMetadata _meta() => provenance.ReadMetadata(
    source: provenance.ReadSource.memoryCache,
    freshness: provenance.CacheFreshness.fresh,
    observedAt: observedAt,
    coverage: provenance.ReadCoverage.complete,
  );

  @override
  Future<provenance.ReadResult<lib_sdk.LibraryDirectory>> directory({
    provenance.ReadPolicy policy = provenance.ReadPolicy.preferFreshCache,
  }) async {
    directoryCalls++;
    return provenance.ReadResult(
      data: lib_sdk.LibraryDirectory(libraries: libraries),
      metadata: _meta(),
    );
  }

  @override
  Future<provenance.ReadResult<lib_sdk.LibraryReservations>>
  reservations() async {
    reservationCalls++;
    return provenance.ReadResult(
      data: lib_sdk.LibraryReservations(reservations: reservationsList),
      metadata: _meta(),
    );
  }

  @override
  Future<provenance.ReadResult<lib_sdk.LibraryFloors>> floors(
    lib_sdk.LibraryReference library,
  ) => throw UnimplementedError();

  @override
  Future<provenance.ReadResult<lib_sdk.LibrarySections>> sections({
    required lib_sdk.LibraryFloorReference floor,
    required lib_sdk.LibraryDay day,
  }) => throw UnimplementedError();

  @override
  Future<provenance.ReadResult<lib_sdk.LibraryTimeWindows>> timeWindows(
    lib_sdk.LibrarySectionReference section,
  ) => throw UnimplementedError();

  @override
  Future<provenance.ReadResult<lib_sdk.LibraryAvailability>> seats(
    lib_sdk.LibraryTimeWindowReference window,
  ) => throw UnimplementedError();

  @override
  Future<provenance.ReadResult<lib_sdk.LibrarySockets>> sockets(
    lib_sdk.LibraryAvailabilityReference availability,
  ) => throw UnimplementedError();
}

List<lib_sdk.LibraryPlace> _sampleLibraries() => <lib_sdk.LibraryPlace>[
  lib_sdk.LibraryPlace(
    name: '金融图书馆',
    totalSeats: BigInt.from(120),
    availableSeats: BigInt.from(40),
  ),
  lib_sdk.LibraryPlace(
    name: '人文社科图书馆（文科馆）',
    totalSeats: BigInt.from(260),
    availableSeats: BigInt.from(50),
  ),
  lib_sdk.LibraryPlace(
    name: '西馆（逸夫馆）',
    totalSeats: BigInt.from(300),
    availableSeats: BigInt.from(120),
  ),
  lib_sdk.LibraryPlace(
    name: '北馆（李文正馆）',
    totalSeats: BigInt.from(400),
    availableSeats: BigInt.from(80),
  ),
  lib_sdk.LibraryPlace(
    name: '法律图书馆',
    totalSeats: BigInt.from(150),
    availableSeats: BigInt.from(60),
  ),
];

void _registerLibraryGlanceTests() {
  group('Library glance card 2-tier priority', () {
    final fixedNow = DateTime(2026, 12, 18, 15, 0);

    test(
      'Priority 1: active seat & room reservations take precedence over occupancy',
      () {
        final meta = provenance.ReadMetadata(
          source: provenance.ReadSource.live,
          freshness: provenance.CacheFreshness.notApplicable,
          observedAt: DateTime.utc(2026, 12, 18, 6, 50),
          coverage: provenance.ReadCoverage.complete,
        );
        final snapshot = LibraryGlanceSnapshot(
          directory: provenance.ReadResult(
            data: lib_sdk.LibraryDirectory(libraries: _sampleLibraries()),
            metadata: meta,
          ),
          seatReservations: provenance.ReadResult(
            data: lib_sdk.LibraryReservations(
              reservations: const [
                lib_sdk.LibraryReservation(
                  position: '北馆 3层东区 128号',
                  time: '2026-12-18 14:00-18:00',
                  status: '预约成功',
                ),
                lib_sdk.LibraryReservation(
                  position: '西馆 2层 012号',
                  time: '2026-12-17 09:00-12:00',
                  status: '已结束',
                ),
              ],
            ),
            metadata: meta,
          ),
          roomRecords: [
            library_room.LibraryRoomRecord(
              name: '论文讨论',
              deviceName: 'G201 研讨间',
              kindName: '李文正馆研读间',
              date: '2026-12-18',
              beginTime: '17:00',
              endTime: '19:00',
              members: [],
              uuid: '12345678-1234-1234-1234-1234567890ab',
              status: 1027,
            ),
          ],
        );

        final glance = buildLibraryGlanceData(snapshot, now: fixedNow);
        expect(glance.headline, '北馆 3层东区 128号');
        expect(glance.visualSpec, isA<GlanceChipsSpec>());
        final spec = glance.visualSpec! as GlanceChipsSpec;
        expect(spec.headerChip, '生效预约 2');
        expect(spec.chips, contains('个人座位'));
        expect(spec.chips, contains('预约成功'));
        expect(spec.chips, contains('2026-12-18 14:00-18:00'));
        expect(spec.chips, contains('+1 条生效预约'));
      },
    );

    test(
      'Priority 2: ended/expired reservations fall back to common libraries occupancy progress',
      () {
        final meta = provenance.ReadMetadata(
          source: provenance.ReadSource.memoryCache,
          freshness: provenance.CacheFreshness.fresh,
          observedAt: DateTime.utc(2026, 12, 18, 6, 45),
          coverage: provenance.ReadCoverage.complete,
        );
        final snapshot = LibraryGlanceSnapshot(
          directory: provenance.ReadResult(
            data: lib_sdk.LibraryDirectory(libraries: _sampleLibraries()),
            metadata: meta,
          ),
          seatReservations: provenance.ReadResult(
            data: lib_sdk.LibraryReservations(
              reservations: const [
                lib_sdk.LibraryReservation(
                  position: '北馆 3层东区 128号',
                  time: '2026-12-18 08:00-11:00',
                  status: '已签退',
                ),
                lib_sdk.LibraryReservation(
                  position: '西馆 1层 005号',
                  time: '2026-12-17 13:00-15:00',
                  status: '已取消',
                ),
              ],
            ),
            metadata: meta,
          ),
          roomRecords: [
            library_room.LibraryRoomRecord(
              name: '已结束讨论',
              deviceName: 'G202 研讨间',
              kindName: '李文正馆研读间',
              date: '2026-12-18',
              beginTime: '09:00',
              endTime: '11:00',
              members: [],
              uuid: null,
              status: 1091,
            ),
          ],
        );

        final glance = buildLibraryGlanceData(snapshot, now: fixedNow);
        expect(glance.headline, '常用馆人数进度');
        expect(glance.visualSpec, isA<GlanceMultiBarSpec>());
        final spec = glance.visualSpec! as GlanceMultiBarSpec;
        expect(spec.badgeText, '余座 350');
        expect(
          spec.items.map((e) => e.label).toList(),
          <String>['北馆', '西馆', '文科馆', '法图'],
        );
        expect(
          spec.items.map((e) => e.valueLabel).toList(),
          <String>['320/400', '180/300', '210/260', '90/150'],
        );
        expect(spec.items.first.ratio, closeTo(0.8, 1e-6));
      },
    );

    test(
      'Priority 2: no reservations shows common libraries occupancy progress and handles custom names',
      () {
        final meta = provenance.ReadMetadata(
          source: provenance.ReadSource.live,
          freshness: provenance.CacheFreshness.notApplicable,
          observedAt: DateTime.utc(2026, 12, 18, 6, 55),
          coverage: provenance.ReadCoverage.complete,
        );
        final snapshot = LibraryGlanceSnapshot(
          directory: provenance.ReadResult(
            data: lib_sdk.LibraryDirectory(
              libraries: [
                lib_sdk.LibraryPlace(
                  name: '分馆A',
                  totalSeats: BigInt.from(80),
                  availableSeats: BigInt.from(20),
                ),
                lib_sdk.LibraryPlace(
                  name: '分馆B',
                  totalSeats: BigInt.from(200),
                  availableSeats: BigInt.from(50),
                ),
              ],
            ),
            metadata: meta,
          ),
        );

        final glance = buildLibraryGlanceData(snapshot, now: fixedNow);
        expect(glance.headline, '常用馆人数进度');
        expect(glance.visualSpec, isA<GlanceMultiBarSpec>());
        final spec = glance.visualSpec! as GlanceMultiBarSpec;
        expect(spec.badgeText, '余座 70');
        expect(spec.items.map((e) => e.label).toList(), <String>['分馆B', '分馆A']);
        expect(spec.items.map((e) => e.valueLabel).toList(), <String>['150/200', '60/80']);
      },
    );

    testWidgets(
      'Library ServiceGlancePreview refreshes reservations + occupancy live and switches between tiers',
      (tester) async {
        final fakeLibrary = _FakeLibraryRead(
          libraries: _sampleLibraries(),
          reservationsList: const [
            lib_sdk.LibraryReservation(
              position: '北馆 4层 088号',
              time: '2099-12-18 14:00-18:00',
              status: '预约成功',
            ),
          ],
          observedAt: DateTime.now().toUtc().subtract(
            const Duration(minutes: 15),
          ),
        );
        final container = ProviderContainer(
          overrides: [
            thuKitLibraryReadProvider.overrideWith((ref) async => fakeLibrary),
            libraryRoomRecordsProvider.overrideWith(
              (ref) async => const <library_room.LibraryRoomRecord>[],
            ),
          ],
        );
        addTearDown(container.dispose);

        // Pre-warm directory as if user visited Library detail page.
        await container.read(thuKitLibraryDirectoryProvider.future);

        await tester.pumpWidget(
          _appHost(
            const ServiceGlancePreview(
              serviceId: 'library',
              enabled: true,
              autoRefresh: false,
            ),
            container: container,
          ),
        );
        await tester.pumpAndSettle();

        // Priority 1 rendered with relative cache age.
        expect(find.text('北馆 4层 088号'), findsOneWidget);
        expect(find.text('生效预约 1'), findsOneWidget);
        expect(find.text('缓存 15m 前'), findsOneWidget);

        // Reservation ends; tapping card refresh fetches new state and switches
        // to Priority 2 common libraries occupancy bars.
        fakeLibrary.reservationsList = const [
          lib_sdk.LibraryReservation(
            position: '北馆 4层 088号',
            time: '2026-12-18 08:00-10:00',
            status: '已结束',
          ),
        ];
        fakeLibrary.observedAt = DateTime.now().toUtc();

        await tester.tap(find.byTooltip('刷新概况'));
        await tester.pumpAndSettle();

        expect(fakeLibrary.reservationCalls, greaterThanOrEqualTo(2));
        expect(fakeLibrary.directoryCalls, greaterThanOrEqualTo(2));
        expect(find.text('常用馆人数进度'), findsOneWidget);
        expect(find.text('北馆'), findsOneWidget);
        expect(find.text('320/400'), findsOneWidget);
        expect(find.text('西馆'), findsOneWidget);
        expect(find.text('余座 350'), findsOneWidget);
      },
    );
  });
}
