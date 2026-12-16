import 'dart:typed_data';
import 'package:material_ui/material_ui.dart';
import 'package:thudo/core/core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:thudo/data/campus_runtime.dart';
import 'package:thudo/data/experience_preferences.dart';
import 'package:thudo/data/thukit_extra_services.dart';
import 'package:thudo/data/thukit_registrar_read.dart';
import 'package:thudo/features/academic_extra/academic_extra_page.dart';
import 'package:thudo/features/auth/usereg_login_page.dart';
import 'package:thudo/features/overview/overview_data.dart';
import 'package:thudo/features/overview/widgets/campus_todos.dart';
import 'package:thudo/features/public_campus/phonebook_page.dart';
import 'package:thudo/features/services/extra_campus_services_page.dart';
import 'package:thudo/features/services/peer_service_registry.dart';
import 'package:thudo/features/services/service_catalog_page.dart';
import 'package:thudo/features/services/service_models.dart';
import 'package:thudo/features/services/service_workspace_page.dart';
import 'package:thudo/src/rust/api/extra_services.dart' as rust_extra;
import 'package:thudo/state/overview_controller.dart';
import 'package:thudo/state/thos_controller.dart';
import 'package:thudo/state/thukit_registrar_controller.dart';
import 'package:thukit/public_campus.dart';
import 'package:thukit/read.dart' as provenance;
import 'package:thukit/registrar_calendar.dart' as registrar_sdk;

class _FakeRegistrarRead implements ThuKitRegistrarRead {
  _FakeRegistrarRead({
    this.examsList = const <registrar_sdk.Exam>[],
    this.gradesList = const <registrar_sdk.CourseGrade>[],
  });

  final List<registrar_sdk.Exam> examsList;
  final List<registrar_sdk.CourseGrade> gradesList;

  provenance.ReadMetadata _meta() => provenance.ReadMetadata(
    source: provenance.ReadSource.live,
    freshness: provenance.CacheFreshness.notApplicable,
    observedAt: DateTime.utc(2026, 6, 1, 8),
    coverage: provenance.ReadCoverage.complete,
  );

  @override
  Future<provenance.ReadResult<registrar_sdk.ExamReport>> exams() async =>
      provenance.ReadResult(
        data: registrar_sdk.ExamReport(
          stage: registrar_sdk.AcademicStage.undergraduate,
          exams: examsList,
        ),
        metadata: _meta(),
      );

  @override
  Future<provenance.ReadResult<registrar_sdk.GradeReport>> grades() async =>
      provenance.ReadResult(
        data: registrar_sdk.GradeReport(
          stage: registrar_sdk.AcademicStage.undergraduate,
          kind: registrar_sdk.GradeReportKind.firstDegree,
          courses: gradesList,
        ),
        metadata: _meta(),
      );

  @override
  Future<provenance.ReadResult<registrar_sdk.LearnTermCalendar>> learnTerms() =>
      throw UnimplementedError();

  @override
  Future<provenance.ReadResult<registrar_sdk.SchoolCalendarImage>>
  schoolCalendarImage({
    int? year,
    required registrar_sdk.SchoolCalendarSemester semester,
    required registrar_sdk.SchoolCalendarLanguage language,
  }) => throw UnimplementedError();

  @override
  Future<provenance.ReadResult<registrar_sdk.SemesterSchedule>>
  semesterSchedule() => throw UnimplementedError();
}

class _FakeEmptyOverviewNotifier extends OverviewController {
  _FakeEmptyOverviewNotifier(this._data);
  final OverviewData _data;

  @override
  Future<OverviewData> build() async => _data;
}

class _FakeThosPendingNotifier extends ThosPendingController {
  @override
  Future<ThosPending> build() async => const ThosPending(
    items: <ThosTask>[],
    reportedTodoCount: 0,
    source: 'live',
    status: 'ready',
    generatedAt: '2026-06-01T08:00:00Z',
    complete: true,
  );
}

class _FakeExtraRepo extends ThukitExtraServicesRepository {
  const _FakeExtraRepo();

  @override
  Future<SwrPayload<List<rust_extra.CareerTalkDto>>?>
  fetchCareerTalksWithPolicy({
    required String dateYyyymmdd,
    rust_extra.ExtraReadPolicy policy =
        rust_extra.ExtraReadPolicy.preferFreshCache,
  }) async => SwrPayload(
    data: const <rust_extra.CareerTalkDto>[
      rust_extra.CareerTalkDto(
        title: '清华大学校园春季宣讲会',
        date: '2026-06-01',
        time: '14:00',
        location: '职业发展中心',
        detailUrl: 'https://career.tsinghua.edu.cn/talk/1',
      ),
    ],
    metadata: SwrMetadata(
      source: SwrDataSource.live,
      observedAt: DateTime(2026, 6, 1, 8),
      isStale: false,
    ),
  );
}

class _FakeUseregGateway implements UseregRuntimeGateway {
  @override
  Future<UseregCaptcha> startUseregLogin({
    required String username,
    required String password,
  }) async => UseregCaptcha(bytes: Uint8List(0), contentType: 'image/png');

  @override
  Future<UseregCaptcha> refreshUseregCaptcha() async =>
      UseregCaptcha(bytes: Uint8List(0), contentType: 'image/png');

  @override
  Future<CampusRuntimeStatus> completeUseregLogin({
    required String verifyCode,
    String? smsCode,
  }) async => const CampusRuntimeStatus(
    state: 'authenticated',
    username: 'tester',
    overviewAvailable: true,
    automaticRecoveryEnabled: false,
    secondFactorMethods: <String>[],
  );
}

void main() {
  group('Item #7: Aggregated todos count + exams integration', () {
    test(
      'upcomingExamTodos deduplicates, filters past exams, and sorts chronologically',
      () {
        final now = DateTime.utc(2026, 6, 10, 4, 0); // 2026-06-10 12:00 CST
        const exams = <registrar_sdk.Exam>[
          registrar_sdk.Exam(
            courseCode: '00000001',
            courseSequence: '01',
            courseName: '已结束考试',
            month: 6,
            day: 9,
            weekday: registrar_sdk.ExamWeekday.tuesday,
            scheduleLabel: '6月9日 08:00-10:00',
            location: '六教',
            department: null,
            category: null,
            instructor: null,
            headcount: null,
          ),
          registrar_sdk.Exam(
            courseCode: '00000003',
            courseSequence: '01',
            courseName: '计算机网络',
            month: 6,
            day: 20,
            weekday: registrar_sdk.ExamWeekday.saturday,
            scheduleLabel: '6月20日 14:30-16:30',
            location: '三教 2101',
            department: null,
            category: null,
            instructor: null,
            headcount: null,
          ),
          registrar_sdk.Exam(
            courseCode: '00000002',
            courseSequence: '01',
            courseName: '数据结构',
            month: 6,
            day: 12,
            weekday: registrar_sdk.ExamWeekday.friday,
            scheduleLabel: '6月12日 09:00-11:00',
            location: '六教 6A101',
            department: null,
            category: null,
            instructor: null,
            headcount: null,
          ),
          // Duplicate of 数据结构
          registrar_sdk.Exam(
            courseCode: '00000002',
            courseSequence: '01',
            courseName: '数据结构',
            month: 6,
            day: 12,
            weekday: registrar_sdk.ExamWeekday.friday,
            scheduleLabel: '6月12日 09:00-11:00',
            location: '六教 6A101',
            department: null,
            category: null,
            instructor: null,
            headcount: null,
          ),
        ];

        final result = upcomingExamTodos(exams, now: now);
        expect(result.length, 2);
        expect(result[0].courseName, '数据结构');
        expect(result[1].courseName, '计算机网络');
      },
    );

    test(
      'buildAggregatedTodosGlance aggregates homework, exams, THOS, and custom todos',
      () {
        final now = DateTime.utc(2026, 6, 10, 4, 0);
        final overview = OverviewData(
          source: OverviewSource.live,
          todos: <TodoItem>[
            TodoItem(
              title: '作业一',
              dueLabel: '明天',
              dueAtUtc: DateTime.utc(2026, 6, 11, 15, 0),
            ),
            TodoItem(
              title: '作业二',
              dueLabel: '后天',
              dueAtUtc: DateTime.utc(2026, 6, 12, 15, 0),
            ),
          ],
          pendingTodoCount: 2,
        );
        const exams = <registrar_sdk.Exam>[
          registrar_sdk.Exam(
            courseCode: '00000002',
            courseSequence: '01',
            courseName: '数据结构',
            month: 6,
            day: 12,
            weekday: registrar_sdk.ExamWeekday.friday,
            scheduleLabel: '6月12日 09:00-11:00',
            location: '六教 6A101',
            department: null,
            category: null,
            instructor: null,
            headcount: null,
          ),
        ];
        final customTodos = <CustomTodoItem>[
          CustomTodoItem(
            id: 'c1',
            title: '提交材料',
            completed: false,
            createdAt: now,
          ),
          CustomTodoItem(
            id: 'c2',
            title: '已完成项',
            completed: true,
            createdAt: now,
          ),
        ];

        final glance = buildAggregatedTodosGlance(
          overview: overview,
          thosCount: 0,
          customTodos: customTodos,
          exams: exams,
          now: now,
        );
        expect(glance.headline, '4 项待办');
        expect(glance.detail, contains('作业 2'));
        expect(glance.detail, contains('考试 1'));
        expect(glance.detail, contains('自定义 1'));
        final spec = glance.visualSpec as GlanceEventBadgeSpec;
        expect(spec.mainLabel, '4');
        expect(spec.chipLabel, '含 1 场考试');
      },
    );

    testWidgets('CampusTodoCard renders exam filter chip and exam rows', (
      tester,
    ) async {
      final now = DateTime.utc(2026, 6, 10, 4, 0);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            overviewProvider.overrideWith(
              () => _FakeEmptyOverviewNotifier(
                const OverviewData(source: OverviewSource.live),
              ),
            ),
            thosPendingProvider.overrideWith(_FakeThosPendingNotifier.new),
            thuKitRegistrarReadProvider.overrideWith(
              (_) async => _FakeRegistrarRead(
                examsList: const <registrar_sdk.Exam>[
                  registrar_sdk.Exam(
                    courseCode: '00000002',
                    courseSequence: '01',
                    courseName: '数据结构期末',
                    month: 6,
                    day: 12,
                    weekday: registrar_sdk.ExamWeekday.friday,
                    scheduleLabel: '6月12日 09:00-11:00',
                    location: '六教 6A101',
                    department: null,
                    category: null,
                    instructor: null,
                    headcount: null,
                  ),
                ],
              ),
            ),
          ],
          child: MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(
                child: CampusTodoCard(preview: false, now: now),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.byKey(CampusTodoCard.filterChipKey(CampusTodoSourceFilter.exam)),
        findsOneWidget,
      );
      expect(find.text('数据结构期末'), findsOneWidget);
      expect(find.textContaining('六教 6A101'), findsOneWidget);
    });
  });

  group('Item #9: Career page unified categories & date switcher', () {
    testWidgets('shows 宣讲会 category filter and day switcher pills', (
      tester,
    ) async {
      await tester.pumpWidget(
        const ProviderScope(
          child: MaterialApp(
            home: PublicCampusServicePage(
              kind: PublicCampusServiceKind.career,
              repository: _FakeExtraRepo(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('就业宣讲与招聘'), findsOneWidget);
      expect(
        find.byKey(const ValueKey<String>('career-filter-talks')),
        findsOneWidget,
      );
      expect(find.byKey(const ValueKey<String>('career-day-0')), findsOneWidget);
      expect(find.byKey(const ValueKey<String>('career-day-1')), findsOneWidget);
      expect(find.text('清华大学校园春季宣讲会'), findsOneWidget);
    });
  });

  group('Item #10: Usereg embedded login form', () {
    testWidgets('UseregLoginPage(embedded: true) renders form directly without Scaffold wrapper', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: UseregLoginPage(
              embedded: true,
              autoFetchCaptcha: false,
              runtime: Future<UseregRuntimeGateway>.value(_FakeUseregGateway()),
              initialUsername: 'alice',
              onSessionChanged: () {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('网络自助账号'), findsOneWidget);
      expect(find.text('网络自助密码'), findsOneWidget);
      expect(find.text('登录网络自助'), findsOneWidget);
      expect(find.text('点击获取验证码'), findsOneWidget);
    });
  });

  group('Item #14: Grades page directly shows all published grades with search', () {
    testWidgets('CourseScoreLookupPage opens directly to all grades with search filter', (
      tester,
    ) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            thuKitRegistrarReadProvider.overrideWith(
              (_) async => _FakeRegistrarRead(
                gradesList: const <registrar_sdk.CourseGrade>[
                  registrar_sdk.CourseGrade(
                    courseName: '微积分A(1)',
                    semester: '2025-2026-1',
                    credit: 5.0,
                    grade: 'A',
                    gradePoint: 4.0,
                    oldGradePoint: 4.0,
                  ),
                  registrar_sdk.CourseGrade(
                    courseName: '线性代数',
                    semester: '2025-2026-1',
                    credit: 4.0,
                    grade: 'A-',
                    gradePoint: 3.7,
                    oldGradePoint: 3.7,
                  ),
                ],
              ),
            ),
          ],
          child: const MaterialApp(home: CourseScoreLookupPage()),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('成绩查询'), findsOneWidget);
      expect(find.text('微积分A(1)'), findsOneWidget);
      expect(find.text('线性代数'), findsOneWidget);

      await tester.enterText(
        find.byKey(const ValueKey<String>('grades-search-input')),
        '微积分',
      );
      await tester.pumpAndSettle();
      expect(find.text('微积分A(1)'), findsOneWidget);
      expect(find.text('线性代数'), findsNothing);
    });
  });

  group('Item #16 & #20: Yuketang integrated into learn & Department page removed', () {
    test('learn workspace includes both 网络学堂 and 荷塘雨课堂', () {
      final features = serviceWorkspaceFeatures['learn']!;
      expect(features.map((f) => f.key), ['read_courses', 'read_yuketang']);
      expect(features.map((f) => f.title), ['网络学堂', '荷塘雨课堂']);
    });

    testWidgets('ServiceCatalogPage hides duplicate academic_yuketang and omits 院系与单位主页', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          home: ServiceCatalogPage(
            state: ServiceCatalogState.ready(const <ServiceItem>[]),
            peerServices: buildPeerServiceItems(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('院系与单位主页'), findsNothing);
      expect(find.byKey(const ValueKey<String>('academic_yuketang')), findsNothing);
      expect(find.text('成绩查询'), findsOneWidget);
    });
  });

  group('Item #21: Flattened PhonebookPage', () {
    testWidgets('shows quick hotlines and expands top unit inline in 1 tap', (
      tester,
    ) async {
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            home: PhonebookPage(
              loadTopUnits: () async => const <PhonebookTopUnit>[
                PhonebookTopUnit(
                  name: '教务处',
                  companyType: 'department',
                  companyTypeCode: '1',
                ),
              ],
              loadSubUnits: (_) async => const <PhonebookSubUnit>[
                PhonebookSubUnit(name: '注册中心', parentUnit: '教务处'),
              ],
              loadEntriesByUnit: (one, {twoCompanyName}) async =>
                  const <PhonebookEntry>[
                    PhonebookEntry(
                      oneCompanyName: '教务处',
                      twoCompanyName: '注册中心',
                      companyAlias: '本科生注册中心',
                      phone1: '010-62781111',
                    ),
                  ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey<String>('phonebook-quick-hotlines')),
        findsOneWidget,
      );
      // 1 tap on 教务处 expands inline and immediately shows phone number + sub-unit pill!
      await tester.tap(find.text('教务处'));
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey<String>('phonebook-expanded-教务处')),
        findsOneWidget,
      );
      expect(find.text('注册中心'), findsOneWidget);
      expect(find.text('010-62781111'), findsOneWidget);
    });
  });
}
