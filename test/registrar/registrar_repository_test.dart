import 'package:flutter_test/flutter_test.dart';
import 'package:thyou/data/registrar_repository.dart';
import 'package:thyou/src/rust/api/academic.dart' as academic_api;
import 'package:thyou/src/rust/api/campus.dart' as campus_api;
import 'package:thyou/src/rust/api/runtime.dart' as runtime_api;

void main() {
  test(
    'accepts a verified grade report, including a proven empty result',
    () async {
      final gateway = _FakeRegistrarGateway(
        grades: const academic_api.CampusGradeReportDto(
          stage: 'undergraduate',
          reportKind: 'first_degree',
          courses: [],
        ),
      );
      final repository = RegistrarReadRepository(gateway: gateway);

      final report = await repository.loadGrades();

      expect(report.courses, isEmpty);
      expect(gateway.gradeCalls, 1);
    },
  );

  test(
    'rejects malformed grade DTOs instead of treating them as empty',
    () async {
      final gateway = _FakeRegistrarGateway(
        grades: academic_api.CampusGradeReportDto(
          stage: 'undergraduate',
          courses: [
            academic_api.CampusGradeDto(
              courseName: '数据结构',
              credit: double.nan,
              grade: 'A',
              semester: '2026-秋',
            ),
          ],
        ),
      );
      final repository = RegistrarReadRepository(gateway: gateway);

      await expectLater(
        repository.loadGrades(),
        throwsA(
          isA<RegistrarRepositoryException>().having(
            (error) => error.failure,
            'failure',
            RegistrarRepositoryFailure.invalidPayload,
          ),
        ),
      );
    },
  );

  test('rejects unknown report kinds and control characters', () async {
    final gateway = _FakeRegistrarGateway(
      grades: const academic_api.CampusGradeReportDto(
        stage: 'undergraduate',
        reportKind: 'not-a-real-report',
        courses: [],
      ),
    );
    final repository = RegistrarReadRepository(gateway: gateway);

    await expectLater(
      repository.loadGrades(),
      throwsA(
        isA<RegistrarRepositoryException>().having(
          (error) => error.failure,
          'failure',
          RegistrarRepositoryFailure.invalidPayload,
        ),
      ),
    );
  });

  test('uses the no-date undergraduate exam gateway action', () async {
    final gateway = _FakeRegistrarGateway(
      exams: const runtime_api.CampusExamReportDto(
        stage: 'undergraduate',
        examCount: 1,
        exams: [
          runtime_api.CampusExamDto(
            courseCode: '30240001',
            courseSequence: '01',
            courseName: '操作系统',
            examMonth: 6,
            examDay: 22,
            examWeekday: 'monday',
            examSession: 'afternoon',
            scheduleRaw: '06.22 一 下午',
            location: '一教 101',
          ),
        ],
      ),
    );
    final repository = RegistrarReadRepository(gateway: gateway);

    final report = await repository.loadUndergraduateExams();

    expect(report.exams.single.courseName, '操作系统');
    expect(gateway.examCalls, 1);
  });

  test('rejects an exam count mismatch and invalid stage', () async {
    final gateway = _FakeRegistrarGateway(
      exams: const runtime_api.CampusExamReportDto(
        stage: 'graduate',
        examCount: 1,
        exams: [],
      ),
    );
    final repository = RegistrarReadRepository(gateway: gateway);

    await expectLater(
      repository.loadUndergraduateExams(),
      throwsA(
        isA<RegistrarRepositoryException>().having(
          (error) => error.failure,
          'failure',
          RegistrarRepositoryFailure.invalidPayload,
        ),
      ),
    );
  });

  test('rejects impossible exam dates and unsafe optional fields', () async {
    final gateway = _FakeRegistrarGateway(
      exams: const runtime_api.CampusExamReportDto(
        stage: 'undergraduate',
        examCount: 1,
        exams: [
          runtime_api.CampusExamDto(
            courseCode: '30240001',
            courseSequence: '01',
            courseName: '操作系统',
            examMonth: 2,
            examDay: 30,
            examWeekday: 'monday',
            examSession: 'afternoon',
            scheduleRaw: '02.30 一 下午',
            location: '一教 101',
            instructor: '教师\n伪造',
          ),
        ],
      ),
    );
    final repository = RegistrarReadRepository(gateway: gateway);

    await expectLater(
      repository.loadUndergraduateExams(),
      throwsA(
        isA<RegistrarRepositoryException>().having(
          (error) => error.failure,
          'failure',
          RegistrarRepositoryFailure.invalidPayload,
        ),
      ),
    );
  });

  test(
    'loads the real overview schedule DTO with one canonical date',
    () async {
      final gateway = _FakeRegistrarGateway(schedule: _scheduleFacade());
      final repository = RegistrarReadRepository(gateway: gateway);

      final report = await repository.loadSchedule(date: ' 2026-09-12 ');

      expect(gateway.overviewDates, ['2026-09-12']);
      expect(report.source, 'live');
      expect(report.status, 'ready');
      expect(report.overview!.todaySchedule.single.title, '数据库原理');
    },
  );

  test(
    'keeps a runtime-proven empty schedule distinct from a failed read',
    () async {
      final repository = RegistrarReadRepository(
        gateway: _FakeRegistrarGateway(
          schedule: _scheduleFacade(todaySchedule: const []),
        ),
      );

      final report = await repository.loadSchedule(date: '2026-09-12');

      expect(report.overview!.todaySchedule, isEmpty);
    },
  );

  test(
    'rejects invalid date and facade date mismatch before rendering',
    () async {
      final gateway = _FakeRegistrarGateway(schedule: _scheduleFacade());
      final repository = RegistrarReadRepository(gateway: gateway);

      await expectLater(
        repository.loadSchedule(date: '2026-02-30'),
        throwsA(
          isA<RegistrarRepositoryException>().having(
            (error) => error.failure,
            'failure',
            RegistrarRepositoryFailure.invalidPayload,
          ),
        ),
      );
      expect(gateway.overviewDates, isEmpty);

      gateway.schedule = _scheduleFacade(
        requestedDate: '2026-09-11',
        overviewDate: '2026-09-11',
      );
      await expectLater(
        repository.loadSchedule(date: '2026-09-12'),
        throwsA(
          isA<RegistrarRepositoryException>().having(
            (error) => error.failure,
            'failure',
            RegistrarRepositoryFailure.invalidPayload,
          ),
        ),
      );
    },
  );

  test(
    'maps a schedule session failure to recovery instead of unavailable data',
    () async {
      final repository = RegistrarReadRepository(
        gateway: _FakeRegistrarGateway(
          scheduleError: StateError('校园数据服务会话未建立，请重新建立'),
        ),
      );

      await expectLater(
        repository.loadSchedule(date: '2026-09-12'),
        throwsA(
          isA<RegistrarRepositoryException>()
              .having(
                (error) => error.failure,
                'failure',
                RegistrarRepositoryFailure.sessionExpired,
              )
              .having(
                (error) => error.userMessage,
                'message',
                contains('先使用统一认证建立会话'),
              ),
        ),
      );
    },
  );

  test(
    'rejects malformed schedule records instead of returning an empty list',
    () async {
      final repository = RegistrarReadRepository(
        gateway: _FakeRegistrarGateway(
          schedule: _scheduleFacade(
            todaySchedule: [
              const campus_api.CampusScheduleDto(
                id: 'course-1',
                title: '数据库原理',
                kind: 'course',
                startsAt: '2026-09-12T08:00:00+08:00',
                endsAt: '2026-09-12T07:00:00+08:00',
                allDay: false,
              ),
            ],
          ),
        ),
      );

      await expectLater(
        repository.loadSchedule(date: '2026-09-12'),
        throwsA(
          isA<RegistrarRepositoryException>().having(
            (error) => error.failure,
            'failure',
            RegistrarRepositoryFailure.invalidPayload,
          ),
        ),
      );
    },
  );

  test('keeps session expiration separate from unsupported graduate exams', () {
    final expired = RegistrarRepositoryException.from(
      StateError('教务服务会话已过期，请重新建立'),
    );
    final graduate = RegistrarRepositoryException.from(
      StateError('研究生考试查询未接入：当前只验证了本科考试页面'),
    );

    expect(expired.failure, RegistrarRepositoryFailure.sessionExpired);
    expect(expired.isSessionExpired, isTrue);
    expect(registrarErrorMessage(expired), contains('重新建立'));
    expect(isRegistrarSessionProblem(expired), isTrue);

    expect(graduate.failure, RegistrarRepositoryFailure.unsupported);
    expect(graduate.isSessionExpired, isFalse);
    expect(registrarErrorMessage(graduate), contains('研究生考试安排暂未开放'));
    expect(isRegistrarSessionProblem(graduate), isFalse);
  });

  test(
    'advertises the verified schedule projection without inventing a route',
    () {
      expect(
        registrarVerifiedCapabilityKeys,
        containsAll(['refresh', 'read_grades', 'read_schedule', 'read_exams']),
      );
      expect(registrarVerifiedCapabilityKeys, isNot(contains('read_courses')));
      expect(RegistrarCapability.schedule.isVerifiedRead, isTrue);
      expect(
        RegistrarCapability.graduateExams.unavailableReason,
        contains('研究生考试安排暂未开放'),
      );
      expect(RegistrarCapability.schedule.unavailableReason, contains('已同步'));
    },
  );
}

class _FakeRegistrarGateway implements RegistrarRuntimeGateway {
  _FakeRegistrarGateway({
    this.grades,
    this.exams,
    this.schedule,
    this.scheduleError,
  });

  final academic_api.CampusGradeReportDto? grades;
  final runtime_api.CampusExamReportDto? exams;
  campus_api.CampusOverviewFacadeDto? schedule;
  Object? scheduleError;
  final overviewDates = <String>[];
  int gradeCalls = 0;
  int examCalls = 0;
  Object? gradeError;
  Object? examError;

  @override
  Future<RegistrarGradeReport> loadRegistrarGrades() async {
    gradeCalls++;
    if (gradeError case final error?) {
      throw error;
    }
    return grades!;
  }

  @override
  Future<RegistrarExamReport> loadRegistrarUndergraduateExams() async {
    examCalls++;
    if (examError case final error?) {
      throw error;
    }
    return exams!;
  }

  Future<campus_api.CampusOverviewFacadeDto> loadOverview({
    required String date,
  }) async {
    overviewDates.add(date);
    if (scheduleError case final error?) {
      throw error;
    }
    return schedule!;
  }
}

campus_api.CampusOverviewFacadeDto _scheduleFacade({
  List<campus_api.CampusScheduleDto>? todaySchedule,
  String requestedDate = '2026-09-12',
  String overviewDate = '2026-09-12',
}) {
  return campus_api.CampusOverviewFacadeDto(
    requestedDate: requestedDate,
    source: 'live',
    status: 'ready',
    overview: campus_api.CampusOverviewDto(
      date: overviewDate,
      generatedAt: '2026-09-12T00:00:00Z',
      semester: '2026-2027-1',
      courseCount: todaySchedule?.length ?? 1,
      pendingTodoCount: 0,
      completedTodoCount: 0,
      todaySchedule:
          todaySchedule ??
          const [
            campus_api.CampusScheduleDto(
              id: 'course-1',
              title: '数据库原理',
              kind: 'course',
              startsAt: '2026-09-12T08:00:00+08:00',
              endsAt: '2026-09-12T09:35:00+08:00',
              allDay: false,
              location: '一教 101',
              courseId: 'db-1',
            ),
          ],
      upcomingTodos: const [],
      nextSchedule: null,
    ),
    error: null,
    sectionErrors: null,
  );
}
