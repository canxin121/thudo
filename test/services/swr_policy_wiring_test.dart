import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:thudo/core/refresh_policy.dart';
import 'package:thudo/data/campus_runtime.dart';
import 'package:thudo/data/registrar_repository.dart';
import 'package:thudo/features/learn_announcements/learn_announcements_page.dart';
import 'package:thudo/features/registrar/registrar_read_pages.dart';
import 'package:thudo/features/schedule/semester_schedule_page.dart';
import 'package:thudo/features/services/service_models.dart';
import 'package:thudo/features/services/service_workspace_page.dart';
import 'package:thudo/features/services/widgets/service_action_views.dart';
import 'package:thudo/features/services/widgets/service_feature_frame.dart';
import 'package:thudo/src/rust/api/academic.dart' as academic_api;
import 'package:thudo/src/rust/api/campus.dart' as campus_api;
import 'package:thudo/src/rust/api/runtime.dart' as runtime_api;

Widget _host(Widget child) {
  return MaterialApp(home: Scaffold(body: child));
}

CampusSemesterSchedule _scheduleReport({
  required String title,
  required String source,
  String generatedAt = '2026-02-24T08:00:00+08:00',
  String status = 'ready',
}) {
  return campus_api.CampusSemesterScheduleDto(
    semester: '2025-2026-2',
    stage: 'undergraduate',
    firstDay: '2026-02-23',
    lastDay: '2026-06-28',
    weekCount: 18,
    currentWeek: 1,
    generatedAt: generatedAt,
    source: source,
    status: status,
    events: [
      campus_api.CampusScheduleDto(
        id: 'ev-1',
        title: title,
        kind: 'course',
        startsAt: '2026-02-24T08:00:00+08:00',
        endsAt: '2026-02-24T09:35:00+08:00',
        allDay: false,
        location: '一教 101',
      ),
    ],
  );
}

class _FakeSwrGateway
    implements
        RegistrarRuntimeGateway,
        SemesterScheduleRuntimeGateway,
        LearnAnnouncementsRuntimeGateway,
        LearnCourseListRuntimeGateway,
        LearnAnnouncementListRuntimeGateway,
        SwrPolicyRuntimeGateway {
  final List<RuntimeReadPolicy> gradePolicies = [];
  final List<RuntimeReadPolicy> examPolicies = [];
  final List<RuntimeReadPolicy> schedulePolicies = [];
  final List<RuntimeReadPolicy> learnCoursePolicies = [];
  final List<RuntimeReadPolicy> learnAnnouncementPolicies = [];

  Completer<CampusGradeReport>? pendingLiveGrades;
  Completer<CampusSemesterSchedule>? pendingLiveSchedule;
  Completer<LearnAnnouncementList>? pendingLiveAnnouncements;

  CampusGradeReport cachedGrades = const academic_api.CampusGradeReportDto(
    stage: 'undergraduate',
    generatedAt: '2026-02-24T08:00:00+08:00',
    source: 'cache',
    status: 'ready',
    courses: [
      academic_api.CampusGradeDto(
        courseName: '缓存课程成绩',
        credit: 3,
        grade: 'A-',
        gradePoint: 3.7,
        semester: '2026-春',
      ),
    ],
  );

  CampusGradeReport liveGrades = const academic_api.CampusGradeReportDto(
    stage: 'undergraduate',
    generatedAt: '2026-02-24T08:01:00+08:00',
    source: 'live',
    status: 'ready',
    courses: [
      academic_api.CampusGradeDto(
        courseName: '最新实时成绩',
        credit: 3,
        grade: 'A',
        gradePoint: 4.0,
        semester: '2026-春',
      ),
    ],
  );

  @override
  Future<RegistrarGradeReport> loadRegistrarGrades() async => liveGrades;

  @override
  Future<RegistrarGradeReport> loadRegistrarGradesWithPolicy(
    RuntimeReadPolicy policy,
  ) async {
    gradePolicies.add(policy);
    if (policy == RuntimeReadPolicy.cacheOnly) {
      return cachedGrades;
    }
    if (policy == RuntimeReadPolicy.refresh && pendingLiveGrades != null) {
      return pendingLiveGrades!.future;
    }
    return liveGrades;
  }

  @override
  Future<RegistrarExamReport> loadRegistrarUndergraduateExams() async =>
      const runtime_api.CampusExamReportDto(
        stage: 'undergraduate',
        source: 'live',
        status: 'ready',
        examCount: 1,
        exams: [
          runtime_api.CampusExamDto(
            courseCode: '30240001',
            courseSequence: '0',
            courseName: '实时考试',
            examMonth: 6,
            examDay: 10,
            examWeekday: '三',
            examSession: '1',
            scheduleRaw: '2026-06-10 08:00-10:00',
            location: '六教 6A101',
          ),
        ],
      );

  @override
  Future<RegistrarExamReport> loadRegistrarExamsWithPolicy(
    RuntimeReadPolicy policy,
  ) async {
    examPolicies.add(policy);
    if (policy == RuntimeReadPolicy.cacheOnly) {
      return const runtime_api.CampusExamReportDto(
        stage: 'undergraduate',
        source: 'cache',
        status: 'ready',
        examCount: 1,
        exams: [
          runtime_api.CampusExamDto(
            courseCode: '30240001',
            courseSequence: '0',
            courseName: '缓存考试',
            examMonth: 6,
            examDay: 10,
            examWeekday: '三',
            examSession: '1',
            scheduleRaw: '2026-06-10 08:00-10:00',
            location: '六教 6A101',
          ),
        ],
      );
    }
    return loadRegistrarUndergraduateExams();
  }

  @override
  Future<CampusSemesterSchedule> loadSemesterSchedule() async =>
      _scheduleReport(title: '实时课表课程', source: 'live');

  String cachedScheduleGeneratedAt = '2026-02-24T08:00:00+08:00';
  String cachedLearnGeneratedAt = '2026-02-24T08:00:00+08:00';

  @override
  Future<CampusSemesterSchedule> loadSemesterScheduleWithPolicy(
    RuntimeReadPolicy policy,
  ) async {
    schedulePolicies.add(policy);
    if (policy == RuntimeReadPolicy.cacheOnly) {
      return _scheduleReport(
        title: '缓存课表课程',
        source: 'cache',
        generatedAt: cachedScheduleGeneratedAt,
      );
    }
    if (policy == RuntimeReadPolicy.refresh && pendingLiveSchedule != null) {
      return pendingLiveSchedule!.future;
    }
    return _scheduleReport(title: '实时课表课程', source: 'live');
  }

  @override
  Future<List<LearnCourse>> loadLearnCourses() async =>
      (await loadLearnCourseList()).courses;

  @override
  Future<LearnCourseList> loadLearnCourseList() async =>
      const runtime_api.LearnCourseListDto(
        semester: '2025-2026-2',
        stage: 'undergraduate',
        generatedAt: '2026-02-24T08:00:00+08:00',
        source: 'live',
        status: 'ready',
        courses: [
          runtime_api.LearnCourseDto(
            courseId: 'c-1',
            title: '编译原理',
            courseCode: 'CS401',
          ),
        ],
      );

  @override
  Future<LearnCourseList> loadLearnCoursesWithPolicy(
    RuntimeReadPolicy policy,
  ) async {
    learnCoursePolicies.add(policy);
    return runtime_api.LearnCourseListDto(
      semester: '2025-2026-2',
      stage: 'undergraduate',
      generatedAt: policy == RuntimeReadPolicy.cacheOnly
          ? cachedLearnGeneratedAt
          : '2026-02-24T08:00:00+08:00',
      source: policy == RuntimeReadPolicy.cacheOnly ? 'cache' : 'live',
      status: 'ready',
      courses: const [
        runtime_api.LearnCourseDto(
          courseId: 'c-1',
          title: '编译原理',
          courseCode: 'CS401',
        ),
      ],
    );
  }

  @override
  Future<List<LearnAnnouncement>> loadLearnAnnouncements({
    required String courseId,
  }) async => (await loadLearnAnnouncementList(courseId: courseId)).announcements;

  @override
  Future<LearnAnnouncementList> loadLearnAnnouncementList({
    required String courseId,
  }) async => runtime_api.LearnAnnouncementListDto(
    courseId: courseId,
    generatedAt: '2026-02-24T08:00:00+08:00',
    source: 'live',
    status: 'ready',
    announcements: const [
      runtime_api.LearnAnnouncementDto(
        announcementId: 'a-live',
        courseId: 'c-1',
        title: '实时公告标题',
        publishedAt: '2026-02-24T08:00:00+08:00',
        expired: false,
      ),
    ],
  );

  @override
  Future<LearnAnnouncementList> loadLearnAnnouncementListWithPolicy({
    required String courseId,
    required RuntimeReadPolicy policy,
  }) async {
    learnAnnouncementPolicies.add(policy);
    if (policy == RuntimeReadPolicy.cacheOnly) {
      return runtime_api.LearnAnnouncementListDto(
        courseId: courseId,
        generatedAt: cachedLearnGeneratedAt,
        source: 'cache',
        status: 'ready',
        announcements: const [
          runtime_api.LearnAnnouncementDto(
            announcementId: 'a-cache',
            courseId: 'c-1',
            title: '缓存公告标题',
            publishedAt: '2026-02-24T08:00:00+08:00',
            expired: false,
          ),
        ],
      );
    }
    if (policy == RuntimeReadPolicy.refresh &&
        pendingLiveAnnouncements != null) {
      return pendingLiveAnnouncements!.future;
    }
    return loadLearnAnnouncementList(courseId: courseId);
  }

  @override
  Future<ScheduleWorkspace> loadScheduleWorkspaceWithPolicy(
    RuntimeReadPolicy policy,
  ) => throw UnimplementedError();

  @override
  Future<InfoNewsPage> loadInfoNewsWithPolicy({
    required int page,
    required int pageSize,
    String? sourceId,
    String? channelId,
    required RuntimeReadPolicy policy,
  }) => throw UnimplementedError();

  @override
  Future<CampusCardAccountResult> loadCampusCardAccountWithPolicy(
    RuntimeReadPolicy policy,
  ) => throw UnimplementedError();

  @override
  Future<CampusCardTransactionsResult> loadCampusCardTransactionsWithPolicy({
    required String startDate,
    required String endDate,
    String transactionType = 'any',
    required RuntimeReadPolicy policy,
  }) => throw UnimplementedError();

  @override
  Future<ElectricityRemainderResult> loadElectricityRemainderWithPolicy(
    RuntimeReadPolicy policy,
  ) => throw UnimplementedError();

  @override
  Future<ElectricityPaymentHistoryResult> loadElectricityHistoryWithPolicy(
    RuntimeReadPolicy policy,
  ) => throw UnimplementedError();

  @override
  Future<LibraryAreaTreeResult> loadLibraryAreaTreeWithPolicy(
    RuntimeReadPolicy policy,
  ) => throw UnimplementedError();

  @override
  Future<ClassroomBuildingsResult> loadClassroomBuildingsWithPolicy(
    RuntimeReadPolicy policy,
  ) => throw UnimplementedError();
}

void main() {
  testWidgets(
    'ServiceActionDialog renders cached data immediately then refreshes live',
    (tester) async {
      final liveCompleter = Completer<String>();
      var loadCalls = 0;
      var refreshCalls = 0;

      await tester.pumpWidget(
        _host(
          ServiceActionDialog<String>(
            title: '测试服务',
            load: () async {
              loadCalls++;
              return 'fallback-load';
            },
            peekCached: () async => 'cached-value',
            refresh: () {
              refreshCalls++;
              return liveCompleter.future;
            },
            contentBuilder: (_, value) => Text(value),
          ),
        ),
      );

      await tester.pump();
      await tester.pump();

      // Cached value is shown immediately while refresh is in flight.
      expect(find.text('cached-value'), findsOneWidget);
      expect(loadCalls, 0);
      expect(refreshCalls, 1);

      liveCompleter.complete('live-value');
      await tester.pumpAndSettle();

      expect(find.text('live-value'), findsOneWidget);
      expect(find.text('cached-value'), findsNothing);
    },
  );

  testWidgets(
    'RegistrarGradesActionDialog peeks cache first and refreshes live on open and manual tap',
    (tester) async {
      final gateway = _FakeSwrGateway();
      gateway.pendingLiveGrades = Completer<CampusGradeReport>();
      final repo = RegistrarReadRepository(gateway: gateway);

      await tester.pumpWidget(
        _host(RegistrarGradesActionDialog(repository: repo)),
      );
      await tester.pump();
      await tester.pump();

      expect(find.text('缓存课程成绩'), findsOneWidget);
      expect(gateway.gradePolicies, [
        RuntimeReadPolicy.cacheOnly,
        RuntimeReadPolicy.refresh,
      ]);

      gateway.pendingLiveGrades!.complete(gateway.liveGrades);
      gateway.pendingLiveGrades = null;
      await tester.pumpAndSettle();

      expect(find.text('最新实时成绩'), findsOneWidget);

      await tester.tap(find.text('刷新'));
      await tester.pumpAndSettle();

      expect(gateway.gradePolicies, [
        RuntimeReadPolicy.cacheOnly,
        RuntimeReadPolicy.refresh,
        RuntimeReadPolicy.refresh,
      ]);
    },
  );

  testWidgets(
    'SemesterSchedulePage shows cached timetable immediately and forces live refresh on manual refresh',
    (tester) async {
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.binding.setSurfaceSize(const Size(1200, 900));

      final gateway = _FakeSwrGateway();
      gateway.pendingLiveSchedule = Completer<CampusSemesterSchedule>();

      final toolbar = ServicePageToolbar();
      await tester.pumpWidget(
        MaterialApp(
          home: ServicePageScope(
            toolbar: toolbar,
            child: Scaffold(
              appBar: AppBar(
                actions: [
                  AnimatedBuilder(
                    animation: toolbar,
                    builder: (_, _) => Row(
                      mainAxisSize: MainAxisSize.min,
                      children: toolbar.actions,
                    ),
                  ),
                ],
              ),
              body: SemesterSchedulePage(gateway: gateway),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump();

      expect(find.text('缓存课表课程'), findsOneWidget);
      expect(gateway.schedulePolicies, [
        RuntimeReadPolicy.cacheOnly,
        RuntimeReadPolicy.refresh,
      ]);

      gateway.pendingLiveSchedule!.complete(
        _scheduleReport(title: '实时课表课程', source: 'live'),
      );
      gateway.pendingLiveSchedule = null;
      await tester.pumpAndSettle();

      expect(find.text('实时课表课程'), findsOneWidget);

      await tester.tap(find.byTooltip('刷新课表'));
      await tester.pumpAndSettle();

      expect(gateway.schedulePolicies, [
        RuntimeReadPolicy.cacheOnly,
        RuntimeReadPolicy.refresh,
        RuntimeReadPolicy.refresh,
      ]);
    },
  );

  testWidgets(
    'LearnAnnouncementsDialog renders cached announcements immediately then refreshes live',
    (tester) async {
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.binding.setSurfaceSize(const Size(1200, 900));

      final gateway = _FakeSwrGateway();
      gateway.pendingLiveAnnouncements = Completer<LearnAnnouncementList>();

      await tester.pumpWidget(
        _host(
          LearnAnnouncementsDialog(
            gatewayFuture: Future.value(gateway),
            onSessionExpired: () {},
          ),
        ),
      );
      await tester.pump();
      await tester.pump();

      expect(find.text('缓存公告标题'), findsOneWidget);
      expect(gateway.learnCoursePolicies, [
        RuntimeReadPolicy.cacheOnly,
        RuntimeReadPolicy.refresh,
      ]);
      expect(gateway.learnAnnouncementPolicies, [
        RuntimeReadPolicy.cacheOnly,
        RuntimeReadPolicy.refresh,
      ]);

      gateway.pendingLiveAnnouncements!.complete(
        await gateway.loadLearnAnnouncementList(courseId: 'c-1'),
      );
      gateway.pendingLiveAnnouncements = null;
      await tester.pumpAndSettle();

      expect(find.text('实时公告标题'), findsOneWidget);
      expect(find.byType(RefreshIndicator), findsOneWidget);

      await tester.tap(find.text('刷新'));
      await tester.pumpAndSettle();

      expect(gateway.learnAnnouncementPolicies.last, RuntimeReadPolicy.refresh);
    },
  );

  testWidgets(
    'SemesterSchedulePage keeps fresh cached timetable without redundant live reload until manual refresh',
    (tester) async {
      addTearDown(() {
        tester.binding.setSurfaceSize(null);
        ServiceRefreshCoordinator.instance.resetAll();
      });
      ServiceRefreshCoordinator.instance.resetAll();
      await tester.binding.setSurfaceSize(const Size(1200, 900));

      final gateway = _FakeSwrGateway()
        ..cachedScheduleGeneratedAt = DateTime.now().toUtc().toIso8601String();
      final toolbar = ServicePageToolbar();

      await tester.pumpWidget(
        MaterialApp(
          home: ServicePageScope(
            toolbar: toolbar,
            child: Scaffold(
              appBar: AppBar(
                actions: [
                  AnimatedBuilder(
                    animation: toolbar,
                    builder: (_, _) => Row(
                      mainAxisSize: MainAxisSize.min,
                      children: toolbar.actions,
                    ),
                  ),
                ],
              ),
              body: SemesterSchedulePage(gateway: gateway),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('缓存课表课程'), findsOneWidget);
      expect(gateway.schedulePolicies, [RuntimeReadPolicy.cacheOnly]);

      await tester.tap(find.byTooltip('刷新课表'));
      await tester.pumpAndSettle();

      expect(find.text('实时课表课程'), findsOneWidget);
      expect(gateway.schedulePolicies, [
        RuntimeReadPolicy.cacheOnly,
        RuntimeReadPolicy.refresh,
      ]);
    },
  );

  testWidgets(
    'RegistrarGradesActionDialog skips automatic live refresh when cached grades are fresh',
    (tester) async {
      addTearDown(ServiceRefreshCoordinator.instance.resetAll);
      ServiceRefreshCoordinator.instance.resetAll();
      final gateway = _FakeSwrGateway()
        ..cachedGrades = academic_api.CampusGradeReportDto(
          stage: 'undergraduate',
          generatedAt: DateTime.now().toUtc().toIso8601String(),
          source: 'cache',
          status: 'ready',
          courses: const [
            academic_api.CampusGradeDto(
              courseName: '新鲜缓存成绩',
              credit: 3,
              grade: 'A',
              gradePoint: 4.0,
              semester: '2026-秋',
            ),
          ],
        );
      final repo = RegistrarReadRepository(gateway: gateway);

      await tester.pumpWidget(
        _host(RegistrarGradesActionDialog(repository: repo)),
      );
      await tester.pumpAndSettle();

      expect(find.text('新鲜缓存成绩'), findsOneWidget);
      expect(gateway.gradePolicies, [RuntimeReadPolicy.cacheOnly]);

      await tester.tap(find.text('刷新'));
      await tester.pumpAndSettle();

      expect(find.text('最新实时成绩'), findsOneWidget);
      expect(gateway.gradePolicies, [
        RuntimeReadPolicy.cacheOnly,
        RuntimeReadPolicy.refresh,
      ]);
    },
  );

  testWidgets(
    'LearnAnnouncementsDialog skips automatic live refresh when cached courses and announcements are fresh',
    (tester) async {
      addTearDown(() {
        tester.binding.setSurfaceSize(null);
        ServiceRefreshCoordinator.instance.resetAll();
      });
      ServiceRefreshCoordinator.instance.resetAll();
      await tester.binding.setSurfaceSize(const Size(1200, 900));

      final gateway = _FakeSwrGateway()
        ..cachedLearnGeneratedAt = DateTime.now().toUtc().toIso8601String();

      await tester.pumpWidget(
        _host(
          LearnAnnouncementsDialog(
            gatewayFuture: Future.value(gateway),
            onSessionExpired: () {},
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('缓存公告标题'), findsOneWidget);
      expect(gateway.learnCoursePolicies, [RuntimeReadPolicy.cacheOnly]);
      expect(gateway.learnAnnouncementPolicies, [RuntimeReadPolicy.cacheOnly]);

      await tester.tap(find.text('刷新'));
      await tester.pumpAndSettle();

      expect(find.text('实时公告标题'), findsOneWidget);
      expect(gateway.learnAnnouncementPolicies.last, RuntimeReadPolicy.refresh);
    },
  );

  testWidgets(
    'ServiceWorkspacePage renders readable initialService immediately and foreground resume uses cache-aware load',
    (tester) async {
      final catalogCompleter = Completer<List<ServiceItem>>();
      var loadCalls = 0;
      var refreshCalls = 0;
      const learnService = ServiceItem(
        id: 'learn',
        title: '网络学堂',
        category: ServiceCategory.academics,
        status: ServiceStatus.available,
        availability: 'available',
        capabilities: ['read_courses'],
      );

      await tester.pumpWidget(
        _host(
          ServiceWorkspacePage(
            serviceId: 'learn',
            embedded: true,
            initialService: learnService,
            loadCatalog: () => catalogCompleter.future,
            connect: (_) async {},
            buildFeature: (_, _, _, _, _) => ServiceActionDialog<String>(
              title: '我的课程',
              peekCached: () async => 'cached-courses',
              shouldRefreshCached: (_) => false,
              load: () async {
                loadCalls++;
                return 'cache-aware-load-$loadCalls';
              },
              refresh: () async {
                refreshCalls++;
                return 'forced-live-$refreshCalls';
              },
              contentBuilder: (_, value) => Text(value),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump();

      // Immediately visible even before loadCatalog() completes!
      expect(find.text('cached-courses'), findsOneWidget);
      expect(loadCalls, 0);
      expect(refreshCalls, 0);

      catalogCompleter.complete([learnService]);
      await tester.pumpAndSettle();

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();

      // Foreground resume uses cache-aware `load`, never forcing `refresh`.
      expect(loadCalls, 1);
      expect(refreshCalls, 0);
      expect(find.text('cache-aware-load-1'), findsOneWidget);
    },
  );
}
