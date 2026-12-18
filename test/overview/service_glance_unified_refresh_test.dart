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
  Future<provenance.ReadResult<sdk.GradeReport>> grades({sdk.GradeSource? source}) async {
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
  Future<provenance.ReadResult<sdk.SemesterSchedule>> semesterSchedule() =>
      throw UnimplementedError();

  @override
  Future<provenance.ReadResult<sdk.ExamReport>> exams() =>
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
        'campus_library_rooms',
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
}
