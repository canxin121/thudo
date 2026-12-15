import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:thudo/data/registrar_repository.dart';
import 'package:thudo/features/registrar/registrar_read_pages.dart';
import 'package:thudo/src/rust/api/academic.dart' as academic_api;
import 'package:thudo/src/rust/api/campus.dart' as campus_api;
import 'package:thudo/src/rust/api/runtime.dart' as runtime_api;

void main() {
  testWidgets(
    'renders real grade DTO fields and keeps an empty result explicit',
    (tester) async {
      final repository = RegistrarReadRepository(
        gateway: _FakeRegistrarGateway(
          grades: const academic_api.CampusGradeReportDto(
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
          ),
        ),
      );

      await tester.pumpWidget(
        _host(RegistrarGradesActionDialog(repository: repository)),
      );
      await tester.pumpAndSettle();

      expect(find.text('数据库原理'), findsOneWidget);
      expect(find.text('本科生成绩'), findsOneWidget);
      expect(find.text('2026-春 · 3 学分 · 绩点 4.00'), findsOneWidget);
      expect(find.text('A'), findsOneWidget);
    },
  );

  testWidgets('renders the graduate stage from the verified grade report', (
    tester,
  ) async {
    final repository = RegistrarReadRepository(
      gateway: _FakeRegistrarGateway(
        grades: const academic_api.CampusGradeReportDto(
          stage: 'graduate',
          courses: [
            academic_api.CampusGradeDto(
              courseName: '研究方法',
              credit: 2,
              grade: 'A',
              gradePoint: 4,
              semester: '2026-春',
            ),
          ],
        ),
      ),
    );

    await tester.pumpWidget(
      _host(RegistrarGradesActionDialog(repository: repository)),
    );
    await tester.pumpAndSettle();

    expect(find.text('研究生成绩'), findsOneWidget);
    expect(find.text('本科生成绩'), findsNothing);
  });

  testWidgets(
    'renders a proven empty grade report as an explicit empty state',
    (tester) async {
      final repository = RegistrarReadRepository(
        gateway: _FakeRegistrarGateway(
          grades: const academic_api.CampusGradeReportDto(
            stage: 'undergraduate',
            courses: [],
          ),
        ),
      );

      await tester.pumpWidget(
        _host(RegistrarGradesActionDialog(repository: repository)),
      );
      await tester.pumpAndSettle();

      expect(find.text('当前没有成绩记录'), findsOneWidget);
      expect(find.text('教务页面已确认当前账户没有可显示的成绩'), findsOneWidget);
      expect(find.text('成绩响应未确认'), findsNothing);
    },
  );

  testWidgets(
    'schedule action calls the runtime overview and renders real DTO fields',
    (tester) async {
      final gateway = _FakeRegistrarGateway(schedule: _scheduleFacade());
      final repository = RegistrarReadRepository(gateway: gateway);

      await tester.pumpWidget(
        _host(
          RegistrarScheduleActionDialog(
            repository: repository,
            date: '2026-09-12',
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(gateway.overviewDates, ['2026-09-12']);
      expect(find.text('数据库原理'), findsOneWidget);
      expect(find.textContaining('08:00–09:35'), findsOneWidget);
      expect(find.textContaining('一教 101'), findsOneWidget);
      expect(find.textContaining('来源：实时服务 · 已验证'), findsOneWidget);
      expect(find.text('课表服务暂时不可用，请稍后重试'), findsNothing);
    },
  );

  testWidgets(
    'schedule action exposes session recovery after a real runtime error',
    (tester) async {
      final gateway = _FakeRegistrarGateway(
        scheduleError: StateError('校园数据服务会话未建立，请重新建立'),
      );
      var recoveryCalls = 0;
      final repository = RegistrarReadRepository(gateway: gateway);

      await tester.pumpWidget(
        _host(
          RegistrarScheduleActionDialog(
            repository: repository,
            onSessionExpired: () => recoveryCalls++,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('登录后继续查看'), findsOneWidget);
      expect(find.text('登录'), findsOneWidget);

      await tester.tap(find.text('登录'));
      await tester.pumpAndSettle();

      expect(recoveryCalls, 1);
    },
  );

  testWidgets('exam action renders the verified undergraduate fields', (
    tester,
  ) async {
    final repository = RegistrarReadRepository(
      gateway: _FakeRegistrarGateway(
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
              instructor: '教师甲',
              headcount: 80,
            ),
          ],
        ),
      ),
    );

    await tester.pumpWidget(
      _host(RegistrarExamsActionDialog(repository: repository)),
    );
    await tester.pumpAndSettle();

    expect(find.text('操作系统'), findsOneWidget);
    expect(find.textContaining('06.22'), findsOneWidget);
    expect(find.textContaining('一教 101'), findsOneWidget);
    expect(find.text('30240001-01'), findsOneWidget);
  });

  testWidgets('offers retry and shared-session recovery after expiration', (
    tester,
  ) async {
    final gateway = _FakeRegistrarGateway(
      exams: const runtime_api.CampusExamReportDto(
        stage: 'undergraduate',
        examCount: 0,
        exams: [],
      ),
    )..examError = StateError('教务服务会话已过期，请重新建立');
    var recoveryCalls = 0;
    final repository = RegistrarReadRepository(gateway: gateway);

    // Without a shared-session login callback, expiration exposes inline retry.
    await tester.pumpWidget(
      _host(RegistrarExamsActionDialog(repository: repository)),
    );
    await tester.pumpAndSettle();

    expect(find.text('登录后继续查看'), findsOneWidget);
    expect(find.text('教务服务会话已过期，请重新建立'), findsOneWidget);
    expect(find.text('重试'), findsWidgets);

    gateway.examError = null;
    await tester.tap(find.text('重试').first);
    await tester.pumpAndSettle();

    expect(find.text('当前没有本科考试安排'), findsOneWidget);

    await tester.tap(find.text('刷新').first);
    await tester.pumpAndSettle();
    expect(gateway.examCalls, 3);

    // With a shared-session recovery callback, expiration offers direct login recovery.
    gateway.examError = StateError('教务服务会话已过期，请重新建立');
    await tester.pumpWidget(
      _host(
        RegistrarExamsActionDialog(
          key: const ValueKey('exams-recovery-dialog'),
          repository: repository,
          onSessionExpired: () => recoveryCalls++,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('登录后继续查看'), findsOneWidget);
    expect(find.text('登录'), findsOneWidget);

    await tester.tap(find.text('登录'));
    await tester.pumpAndSettle();
    expect(recoveryCalls, 1);
  });

  testWidgets(
    'unsupported Registrar routes explain the boundary without login or fake empty data',
    (tester) async {
      for (final capability in const [RegistrarCapability.courses]) {
        await tester.pumpWidget(
          _host(RegistrarUnsupportedPage(capability: capability)),
        );
        await tester.pumpAndSettle();

        expect(find.text('此功能暂未开放'), findsOneWidget);
        expect(find.text(capability.unavailableReason), findsOneWidget);
        expect(find.text('登录'), findsNothing);
        expect(find.textContaining('暂无'), findsNothing);
      }
    },
  );

  testWidgets(
    'RegistrarScheduleReportView renders UTC timestamps in campus UTC+8 time and treats cached event courses as courses',
    (tester) async {
      final facade = campus_api.CampusOverviewFacadeDto(
        requestedDate: '2026-12-15',
        source: 'cache',
        status: 'ready',
        overview: const campus_api.CampusOverviewDto(
          date: '2026-12-15',
          generatedAt: '2026-12-15T01:00:00Z',
          semester: '2026-2027-1',
          courseCount: 2,
          pendingTodoCount: 0,
          completedTodoCount: 0,
          todaySchedule: [
            campus_api.CampusScheduleDto(
              id: 'event-afternoon',
              title: '数值分析',
              kind: 'event',
              startsAt: '2026-12-15T07:20:00Z', // 15:20 CST (第8-9节)
              endsAt: '2026-12-15T08:55:00Z', // 16:55 CST
              allDay: false,
              location: '六教 6A102',
            ),
            campus_api.CampusScheduleDto(
              id: 'event-evening',
              title: '编译原理',
              kind: 'event',
              startsAt: '2026-12-15T11:20:00Z', // 19:20 CST (第10-12节)
              endsAt: '2026-12-15T12:55:00Z', // 20:55 CST
              allDay: false,
              location: '三教 2102',
            ),
          ],
          upcomingTodos: [],
        ),
      );

      await tester.pumpWidget(
        _host(Scaffold(body: RegistrarScheduleReportView(report: facade))),
      );
      await tester.pumpAndSettle();

      expect(find.text('数值分析'), findsOneWidget);
      expect(find.text('15:20–16:55'), findsOneWidget);
      expect(find.text('第8-9节'), findsOneWidget);
      expect(find.text('编译原理'), findsOneWidget);
      expect(find.text('19:20–20:55'), findsOneWidget);
      expect(find.text('第12-14节'), findsOneWidget);
      // Cached registrar `event` courses must not be stamped with an extra 活动 badge.
      expect(find.text('活动'), findsNothing);
    },
  );
}

Widget _host(Widget child) => MaterialApp(home: child);

class _FakeRegistrarGateway implements RegistrarRuntimeGateway {
  _FakeRegistrarGateway({
    this.grades,
    this.exams,
    this.schedule,
    this.scheduleError,
  });

  final academic_api.CampusGradeReportDto? grades;
  final runtime_api.CampusExamReportDto? exams;
  final campus_api.CampusOverviewFacadeDto? schedule;
  final Object? scheduleError;
  final overviewDates = <String>[];
  Object? examError;
  var examCalls = 0;

  @override
  Future<RegistrarGradeReport> loadRegistrarGrades() async {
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

campus_api.CampusOverviewFacadeDto _scheduleFacade() {
  return campus_api.CampusOverviewFacadeDto(
    requestedDate: '2026-09-12',
    source: 'live',
    status: 'ready',
    overview: campus_api.CampusOverviewDto(
      date: '2026-09-12',
      generatedAt: '2026-09-12T00:00:00Z',
      semester: '2026-2027-1',
      courseCount: 1,
      pendingTodoCount: 0,
      completedTodoCount: 0,
      todaySchedule: const [
        campus_api.CampusScheduleDto(
          id: 'course-1',
          title: '数据库原理',
          kind: 'course',
          startsAt: '2026-09-12T08:00:00+08:00',
          endsAt: '2026-09-12T09:35:00+08:00',
          allDay: false,
          location: '一教 101',
        ),
      ],
      upcomingTodos: const [],
    ),
  );
}
