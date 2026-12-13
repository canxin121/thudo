import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:thudo/core/core.dart';
import 'package:thudo/data/campus_runtime.dart';
import 'package:thudo/data/registrar_repository.dart';
import 'package:thudo/features/auth/account_management_panel.dart';
import 'package:thudo/features/registrar/registrar_read_pages.dart';
import 'package:thudo/features/schedule/semester_schedule_page.dart';
import 'package:thudo/features/services/widgets/service_feature_frame.dart';
import 'package:thudo/src/rust/api/academic.dart' as academic_api;
import 'package:thudo/src/rust/api/campus.dart' as campus_api;
import 'package:thudo/src/rust/api/runtime.dart' as runtime_api;
import 'package:thudo/src/rust/protocol.dart' as protocol_api;
import 'package:thudo/state/app_settings_controller.dart';
import 'package:thudo/state/campus_auth_controller.dart';

class _MemoryAppSettingsStore implements AppSettingsStore {
  AppSettingsState saved = const AppSettingsState();

  @override
  Future<AppSettingsState> load() async => saved;

  @override
  Future<void> save(AppSettingsState settings) async {
    saved = settings;
  }
}

class _FakeP3RuntimeGateway
    implements
        CampusRuntimeGateway,
        P3CampusRuntimeGateway,
        CampusAccountManagementRuntimeGateway,
        AcademicStageInferenceRuntimeGateway,
        SemesterScheduleRuntimeGateway,
        RegistrarRuntimeGateway {
  _FakeP3RuntimeGateway({
    this.schedule,
    this.grades,
    this.exams,
  });

  final campus_api.CampusSemesterScheduleDto? schedule;
  final academic_api.CampusGradeReportDto? grades;
  final runtime_api.CampusExamReportDto? exams;

  final List<protocol_api.AcademicStage> setAcademicStageCalls = [];
  final List<String> setSemesterCalls = [];
  int scheduleLoadCalls = 0;
  int gradeLoadCalls = 0;
  int examLoadCalls = 0;

  CampusRuntimeStatus campus = const CampusRuntimeStatus(
    state: 'authenticated',
    username: '2024010001',
    secondFactorMethods: [],
    maskedPhone: null,
    overviewAvailable: false,
    automaticRecoveryEnabled: false,
    error: null,
  );

  CampusAccountSession network = const CampusAccountSession(
    state: 'authenticated',
    username: '2024010001',
    requiresIdentity: false,
  );

  @override
  Future<CampusRuntimeStatus> status() async => campus;

  @override
  Future<CampusAccountSessions> accountSessions() async =>
      CampusAccountSessions(identity: campus, selfService: network);

  @override
  Future<bool?> inferAcademicStage({required String username}) async => false;

  @override
  Future<protocol_api.AcademicStage> setAcademicStage({
    required protocol_api.AcademicStage stage,
  }) async {
    setAcademicStageCalls.add(stage);
    return stage;
  }

  @override
  Future<String> setSemester({required String semester}) async {
    setSemesterCalls.add(semester);
    return semester;
  }

  @override
  Future<campus_api.CampusSemesterScheduleDto> loadSemesterSchedule() async {
    scheduleLoadCalls++;
    return schedule!;
  }

  @override
  Future<academic_api.CampusGradeReportDto> loadRegistrarGrades() async {
    gradeLoadCalls++;
    return grades!;
  }

  @override
  Future<runtime_api.CampusExamReportDto> loadRegistrarUndergraduateExams() async {
    examLoadCalls++;
    return exams!;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

campus_api.CampusSemesterScheduleDto _sampleSchedule() =>
    const campus_api.CampusSemesterScheduleDto(
      semester: '2026-2027-1',
      stage: 'undergraduate',
      firstDay: '2026-09-14',
      lastDay: '2027-01-17',
      weekCount: 18,
      currentWeek: 1,
      generatedAt: '2026-12-13T10:00:00+08:00',
      source: 'live',
      status: 'ready',
      events: [
        campus_api.CampusScheduleDto(
          id: 'c-1',
          title: '编译原理',
          startsAt: '2026-09-14T08:00:00+08:00',
          endsAt: '2026-09-14T09:35:00+08:00',
          allDay: false,
          location: '六教 6A201',
          kind: 'course',
        ),
      ],
    );

void main() {
  group('Wave 3B selectedSemester persistence', () {
    late Directory tempDir;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('thudo_wave3b_settings_');
    });

    tearDown(() async {
      if (await tempDir.exists()) {
        await tempDir.delete(recursive: true);
      }
    });

    test('defaults selectedSemester to auto and persists across containers', () async {
      final store = FileAppSettingsStore(
        supportDirectoryProvider: () async => tempDir,
      );
      final container1 = ProviderContainer(
        overrides: [appSettingsStoreProvider.overrideWithValue(store)],
      );
      addTearDown(container1.dispose);

      expect(
        container1.read(appSettingsProvider).selectedSemester,
        defaultSelectedSemester,
      );

      await container1
          .read(appSettingsProvider.notifier)
          .setSelectedSemester('2025-2026-2');

      expect(container1.read(appSettingsProvider).selectedSemester, '2025-2026-2');

      final container2 = ProviderContainer(
        overrides: [appSettingsStoreProvider.overrideWithValue(store)],
      );
      addTearDown(container2.dispose);
      await container2.read(appSettingsProvider.notifier).reload();

      expect(container2.read(appSettingsProvider).selectedSemester, '2025-2026-2');
    });
  });

  group('Wave 3B runtime sync', () {
    testWidgets(
      'AccountManagementPanel calls P3CampusRuntimeGateway.setAcademicStage and persists stage',
      (tester) async {
        final runtime = _FakeP3RuntimeGateway();
        final store = _MemoryAppSettingsStore();

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              campusRuntimeProvider.overrideWith((ref) async => runtime),
              appSettingsStoreProvider.overrideWithValue(store),
            ],
            child: MaterialApp(
              theme: ThudoTheme.light(),
              home: Scaffold(
                body: SingleChildScrollView(
                  child: AccountManagementPanel(
                    onIdentityLogin: () {},
                    onSelfServiceLogin: () async {},
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.ensureVisible(find.text('研究生'));
        await tester.tap(find.text('研究生'));
        await tester.pumpAndSettle();

        expect(runtime.setAcademicStageCalls, [protocol_api.AcademicStage.graduate]);
        expect(store.saved.academicStage, AcademicStage.graduate);

        await tester.ensureVisible(find.text('本科生'));
        await tester.tap(find.text('本科生'));
        await tester.pumpAndSettle();

        expect(runtime.setAcademicStageCalls, [
          protocol_api.AcademicStage.graduate,
          protocol_api.AcademicStage.undergraduate,
        ]);
        expect(store.saved.academicStage, AcademicStage.undergraduate);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'SemesterSchedulePage calls P3CampusRuntimeGateway.setSemester and persists selectedSemester',
      (tester) async {
        addTearDown(() => tester.binding.setSurfaceSize(null));
        await tester.binding.setSurfaceSize(const Size(1200, 900));

        final runtime = _FakeP3RuntimeGateway(schedule: _sampleSchedule());
        final store = _MemoryAppSettingsStore();
        final switched = <String>[];

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              campusRuntimeProvider.overrideWith((ref) async => runtime),
              appSettingsStoreProvider.overrideWithValue(store),
            ],
            child: MaterialApp(
              theme: ThudoTheme.light(),
              home: ServicePageHost(
                child: SemesterSchedulePage(
                  gateway: runtime,
                  availableSemesters: const ['2025-2026-2', '2025-2026-1'],
                  onSemesterChanged: switched.add,
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(runtime.scheduleLoadCalls, 1);

        await tester.tap(
          find.byKey(const ValueKey('schedule-semester-switcher')),
        );
        await tester.pumpAndSettle();

        await tester.tap(
          find.byKey(const ValueKey('schedule-semester-option-2025-2026-2')),
        );
        await tester.pumpAndSettle();

        expect(runtime.setSemesterCalls, ['2025-2026-2']);
        expect(store.saved.selectedSemester, '2025-2026-2');
        expect(switched, ['2025-2026-2']);
        expect(runtime.scheduleLoadCalls, 2);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'RegistrarGradesActionDialog calls P3CampusRuntimeGateway.setSemester and persists selectedSemester',
      (tester) async {
        final runtime = _FakeP3RuntimeGateway(
          grades: const academic_api.CampusGradeReportDto(
            stage: 'undergraduate',
            courses: [
              academic_api.CampusGradeDto(
                courseName: '计算机网络',
                credit: 4,
                grade: 'A',
                gradePoint: 4.0,
                semester: '2025-2026-2',
              ),
            ],
          ),
        );
        final store = _MemoryAppSettingsStore();
        final repository = RegistrarReadRepository(gateway: runtime);
        final switched = <String>[];

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              campusRuntimeProvider.overrideWith((ref) async => runtime),
              appSettingsStoreProvider.overrideWithValue(store),
            ],
            child: MaterialApp(
              theme: ThudoTheme.light(),
              home: Scaffold(
                body: RegistrarGradesActionDialog(
                  repository: repository,
                  onSemesterChanged: switched.add,
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(runtime.gradeLoadCalls, 1);

        await tester.tap(
          find.byKey(const ValueKey('registrar-grades-semester-switcher')),
        );
        await tester.pumpAndSettle();

        await tester.tap(
          find.byKey(
            const ValueKey('registrar-grades-semester-option-2025-2026-2'),
          ),
        );
        await tester.pumpAndSettle();

        expect(runtime.setSemesterCalls, ['2025-2026-2']);
        expect(store.saved.selectedSemester, '2025-2026-2');
        expect(switched, ['2025-2026-2']);
        expect(runtime.gradeLoadCalls, 2);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'RegistrarExamsActionDialog calls P3CampusRuntimeGateway.setSemester and persists selectedSemester',
      (tester) async {
        final runtime = _FakeP3RuntimeGateway(
          exams: const runtime_api.CampusExamReportDto(
            stage: 'undergraduate',
            examCount: 1,
            exams: [
              runtime_api.CampusExamDto(
                courseCode: 'CS301',
                courseSequence: '01',
                courseName: '人工智能导论',
                examMonth: 1,
                examDay: 12,
                examWeekday: '周一',
                examSession: '上午',
                scheduleRaw: '01.12 08:30-10:30',
                location: '六教 6C201',
              ),
            ],
          ),
        );
        final store = _MemoryAppSettingsStore();
        final repository = RegistrarReadRepository(gateway: runtime);
        final switched = <String>[];

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              campusRuntimeProvider.overrideWith((ref) async => runtime),
              appSettingsStoreProvider.overrideWithValue(store),
            ],
            child: MaterialApp(
              theme: ThudoTheme.light(),
              home: Scaffold(
                body: RegistrarExamsActionDialog(
                  repository: repository,
                  onSemesterChanged: switched.add,
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(runtime.examLoadCalls, 1);

        await tester.tap(
          find.byKey(const ValueKey('registrar-exams-semester-switcher')),
        );
        await tester.pumpAndSettle();

        await tester.tap(
          find.byKey(
            const ValueKey('registrar-exams-semester-option-2025-2026-1'),
          ),
        );
        await tester.pumpAndSettle();

        expect(runtime.setSemesterCalls, ['2025-2026-1']);
        expect(store.saved.selectedSemester, '2025-2026-1');
        expect(switched, ['2025-2026-1']);
        expect(runtime.examLoadCalls, 2);
        expect(tester.takeException(), isNull);
      },
    );
  });
}
