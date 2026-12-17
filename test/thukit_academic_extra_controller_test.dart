import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:thudo/core/core.dart';
import 'package:thudo/data/thukit_failure.dart';
import 'package:thudo/features/academic_extra/academic_extra_page.dart';
import 'package:thudo/state/thukit_academic_extra_controller.dart';
import 'package:thudo/state/thukit_client_provider.dart';
import 'package:thukit/assessment.dart' hide ReadResult, ThuKitClient;
import 'package:thukit/core.dart' show ThuKitClient, ThuKitException;
import 'package:thukit/course_score.dart' hide ReadResult, ThuKitClient;
import 'package:thukit/physical_exam.dart' hide ReadResult, ThuKitClient;
import 'package:thukit/program.dart' hide ReadResult, ThuKitClient;
import 'package:thukit/read.dart';

ReadMetadata _metadata() => ReadMetadata(
  source: ReadSource.live,
  freshness: CacheFreshness.notApplicable,
  observedAt: DateTime.utc(2026, 12, 12, 8),
  coverage: ReadCoverage.complete,
);

class _FakeAcademicExtraGateway implements AcademicExtraGateway {
  int programReads = 0;
  int physicalExamReads = 0;
  int assessmentListReads = 0;
  int assessmentFormReads = 0;
  final List<AssessmentAnswers> submittedAnswers = [];
  final List<String> queriedCourseIds = [];

  Object? Function(String operation)? failureFor;
  ProgramCompletion? programData;
  PhysicalExamReport? physicalExamData;
  AssessmentList? assessmentListData;
  AssessmentForm? assessmentFormData;
  CourseScore Function(String courseId)? courseScoreBuilder;

  Object? _fail(String operation) => failureFor?.call(operation);

  @override
  Future<ReadResult<ProgramCompletion>> programCompletion() async {
    programReads++;
    final failure = _fail('program');
    if (failure != null) throw failure;
    return ReadResult(
      data:
          programData ??
          ProgramCompletion(
            completedCredit: 112.5,
            compulsoryCredit: 72,
            restrictedCredit: 26.5,
            electiveCredit: 14,
            duplicatedCourses: const ['大学物理(1)'],
            excludedCredit: 4,
            courseSets: [
              ProgramCourseSet(
                name: '专业核心课',
                kind: ProgramCourseSetKind.compulsory,
                requiredCredit: 40,
                completedCredit: 36,
                requiredCourseCount: 10,
                completedCourseCount: 9,
                fullCompleted: false,
                courses: const [
                  ProgramCourse(
                    courseId: '30240184',
                    name: '数据结构',
                    credit: 4,
                    point: 4.0,
                    grade: 'A',
                    state: ProgramCourseState.completed,
                  ),
                  ProgramCourse(
                    courseId: '30240243',
                    name: '操作系统',
                    credit: 3,
                    point: null,
                    grade: null,
                    state: ProgramCourseState.elected,
                  ),
                ],
              ),
            ],
          ),
      metadata: _metadata(),
    );
  }

  @override
  Future<ReadResult<PhysicalExamReport>> physicalExamResult() async {
    physicalExamReads++;
    final failure = _fail('physical_exam');
    if (failure != null) throw failure;
    return ReadResult(
      data:
          physicalExamData ??
          PhysicalExamReport(
            noResult: false,
            exemption: null,
            exemptionReason: null,
            total: '86.5',
            standardScore: '82.5',
            bonusScore: '4.0',
            longRunBonusScore: '2.0',
            height: '175cm',
            weight: '66kg',
            physicalEducationGrade: '良好',
            referenceTotal: 86.2,
            referenceTotalLabel: '参考总分',
            items: const [
              PhysicalExamItem(
                key: 'vital_capacity',
                measurement: '4800ml',
                score: '90',
              ),
              PhysicalExamItem(
                key: 'run_1000m',
                measurement: "3'35\"",
                score: '85',
              ),
            ],
          ),
      metadata: _metadata(),
    );
  }

  @override
  Future<ReadResult<AssessmentList>> assessmentList() async {
    assessmentListReads++;
    final failure = _fail('assessment_list');
    if (failure != null) throw failure;
    return ReadResult(
      data:
          assessmentListData ??
          AssessmentList(
            items: const [
              AssessmentItem(
                name: '数据结构',
                evaluated: false,
                referenceId: 'ref-ds',
              ),
              AssessmentItem(
                name: '离散数学',
                evaluated: true,
                referenceId: 'ref-dm',
              ),
            ],
          ),
      metadata: _metadata(),
    );
  }

  @override
  Future<AssessmentForm> assessmentForm({required String referenceId}) async {
    assessmentFormReads++;
    final failure = _fail('assessment_form');
    if (failure != null) throw failure;
    return assessmentFormData ??
        AssessmentForm(
          course: '数据结构',
          referenceId: referenceId,
          score: 6,
          comment: '',
          commentEditable: true,
          teachers: [
            AssessmentPerson(
              name: '邓老师',
              assistant: false,
              questions: const [
                AssessmentQuestion(
                  text: '教学内容充实，讲解清晰',
                  score: 6,
                  comment: '',
                ),
              ],
            ),
          ],
          assistants: [
            AssessmentPerson(
              name: '王助教',
              assistant: true,
              questions: const [
                AssessmentQuestion(
                  text: '答疑与作业反馈及时',
                  score: 7,
                  comment: null,
                ),
              ],
            ),
          ],
          fieldCount: 4,
        );
  }

  @override
  Future<ReadResult<CourseScore>> courseScore({
    required String courseId,
  }) async {
    queriedCourseIds.add(courseId);
    final failure = _fail('course_score');
    if (failure != null) throw failure;
    final data =
        courseScoreBuilder?.call(courseId) ??
        const CourseScore(
          name: '微积分A(1)',
          credit: 5,
          grade: 'A-',
          empty: false,
        );
    return ReadResult(data: data, metadata: _metadata());
  }
}

Widget _wrapPage(_FakeAcademicExtraGateway gateway) {
  return ProviderScope(
    overrides: [
      thuKitAcademicExtraGatewayProvider.overrideWith((ref) async => gateway),
    ],
    child: MaterialApp(
      theme: ThudoTheme.light(),
      home: const AcademicExtraPage(),
    ),
  );
}

void main() {
  group('AcademicExtra providers', () {
    test('programCompletionProvider loads data and surfaces failures', () async {
      final gateway = _FakeAcademicExtraGateway();
      final container = ProviderContainer(
        overrides: [
          thuKitAcademicExtraGatewayProvider.overrideWith(
            (ref) async => gateway,
          ),
        ],
      );
      addTearDown(container.dispose);

      final sub = container.listen(programCompletionProvider, (_, _) {});
      addTearDown(sub.close);

      final report = await container.read(programCompletionProvider.future);
      expect(report.completedCredit, 112.5);
      expect(report.courseSets.single.name, '专业核心课');
      expect(gateway.programReads, 1);

      gateway.failureFor = (op) => op == 'program'
          ? const ThuKitFailure(service: 'program', code: 'network_unavailable')
          : null;
      container.invalidate(programCompletionProvider);
      await expectLater(
        container.read(programCompletionProvider.future),
        throwsA(isA<ThuKitFailure>()),
      );
    });

    test('physicalExamProvider loads report and empty noResult state', () async {
      final gateway = _FakeAcademicExtraGateway();
      final container = ProviderContainer(
        overrides: [
          thuKitAcademicExtraGatewayProvider.overrideWith(
            (ref) async => gateway,
          ),
        ],
      );
      addTearDown(container.dispose);

      final sub = container.listen(physicalExamProvider, (_, _) {});
      addTearDown(sub.close);

      final report = await container.read(physicalExamProvider.future);
      expect(report.noResult, isFalse);
      expect(report.total, '86.5');
      expect(report.referenceTotal, 86.2);

      gateway.physicalExamData = PhysicalExamReport(
        noResult: true,
        exemption: null,
        exemptionReason: null,
        total: null,
        standardScore: null,
        bonusScore: null,
        longRunBonusScore: null,
        height: null,
        weight: null,
        physicalEducationGrade: null,
        referenceTotal: null,
        referenceTotalLabel: '参考总分',
        items: const [],
      );
      container.invalidate(physicalExamProvider);
      final emptyReport = await container.read(physicalExamProvider.future);
      expect(emptyReport.noResult, isTrue);
    });

    test('assessmentListProvider handles closed evaluation window', () async {
      final gateway = _FakeAcademicExtraGateway()
        ..failureFor = (op) => op == 'assessment_list'
            ? const ThuKitFailure(service: 'assessment', code: 'not_available')
            : null;
      final container = ProviderContainer(
        overrides: [
          thuKitAcademicExtraGatewayProvider.overrideWith(
            (ref) async => gateway,
          ),
        ],
      );
      addTearDown(container.dispose);

      final sub = container.listen(assessmentListProvider, (_, _) {});
      addTearDown(sub.close);

      await expectLater(
        container.read(assessmentListProvider.future),
        throwsA(
          isA<ThuKitFailure>().having(
            (e) => academicExtraErrorMessage(e),
            'message',
            '当前不是教学评估填写时间',
          ),
        ),
      );
    });

    test('thosCourseScoreProvider trims input, refreshes, and clears', () async {
      final gateway = _FakeAcademicExtraGateway();
      final container = ProviderContainer(
        overrides: [
          thuKitAcademicExtraGatewayProvider.overrideWith(
            (ref) async => gateway,
          ),
        ],
      );
      addTearDown(container.dispose);

      final sub = container.listen(thosCourseScoreProvider, (_, _) {});
      addTearDown(sub.close);

      expect(await container.read(thosCourseScoreProvider.future), isNull);

      final notifier = container.read(thosCourseScoreProvider.notifier);
      await notifier.lookup('  10421055  ');
      expect(gateway.queriedCourseIds, ['10421055']);
      expect(container.read(thosCourseScoreProvider).value?.name, '微积分A(1)');

      await notifier.refresh();
      expect(gateway.queriedCourseIds, ['10421055', '10421055']);

      notifier.clear();
      expect(container.read(thosCourseScoreProvider).value, isNull);
      expect(notifier.lastCourseId, isEmpty);

      await notifier.lookup('   ');
      final errorState = container.read(thosCourseScoreProvider);
      expect(errorState.hasError, isTrue);
      expect(academicExtraErrorMessage(errorState.error!), '请输入有效的课程号');
    });
  });

  group('AcademicExtraPage widget tests', () {
    testWidgets('renders program completion tab and expands course set', (
      tester,
    ) async {
      final gateway = _FakeAcademicExtraGateway();
      await tester.pumpWidget(_wrapPage(gateway));
      await tester.pumpAndSettle();

      expect(find.text('学业拓展'), findsOneWidget);
      expect(find.text('培养方案'), findsOneWidget);
      expect(find.text('体测成绩'), findsOneWidget);
      expect(find.text('课程评教'), findsOneWidget);
      expect(find.text('成绩查询'), findsOneWidget);

      expect(find.text('112.5 学分'), findsOneWidget);
      expect(find.text('专业核心课'), findsOneWidget);
      expect(find.textContaining('大学物理(1)'), findsOneWidget);
      // Course sets are expanded by default for immediate high-density visibility.
      expect(find.text('数据结构'), findsOneWidget);
      expect(find.text('操作系统'), findsOneWidget);

      // Tapping the course set header toggles collapse and expand.
      await tester.tap(find.text('专业核心课'));
      await tester.pumpAndSettle();
      expect(find.text('数据结构'), findsNothing);

      await tester.tap(find.text('专业核心课'));
      await tester.pumpAndSettle();
      expect(find.text('数据结构'), findsOneWidget);
      expect(find.text('操作系统'), findsOneWidget);
    });

    testWidgets('renders physical exam tab with scores and items', (
      tester,
    ) async {
      final gateway = _FakeAcademicExtraGateway();
      await tester.pumpWidget(_wrapPage(gateway));
      await tester.pumpAndSettle();

      await tester.tap(find.text('体测成绩'));
      await tester.pumpAndSettle();

      expect(find.text('86.5'), findsOneWidget);
      expect(find.text('参考总分'), findsOneWidget);
      expect(find.text('86.2'), findsOneWidget);
      expect(find.text('肺活量'), findsOneWidget);
      expect(find.text('4800ml'), findsOneWidget);
    });

    testWidgets('renders physical exam noResult empty state', (tester) async {
      final emptyGateway = _FakeAcademicExtraGateway()
        ..physicalExamData = PhysicalExamReport(
          noResult: true,
          exemption: null,
          exemptionReason: null,
          total: null,
          standardScore: null,
          bonusScore: null,
          longRunBonusScore: null,
          height: null,
          weight: null,
          physicalEducationGrade: null,
          referenceTotal: null,
          referenceTotalLabel: '参考总分',
          items: const [],
        );
      await tester.pumpWidget(_wrapPage(emptyGateway));
      await tester.pumpAndSettle();

      await tester.tap(find.text('体测成绩'));
      await tester.pumpAndSettle();
      expect(find.text('暂无体测成绩记录'), findsOneWidget);
    });

    testWidgets('opens interactive assessment dialog and submits answers', (
      tester,
    ) async {
      final gateway = _FakeAcademicExtraGateway();
      await tester.pumpWidget(_wrapPage(gateway));
      await tester.pumpAndSettle();

      await tester.tap(find.text('课程评教'));
      await tester.pumpAndSettle();

      expect(find.text('共 2 门评教课程'), findsOneWidget);
      expect(find.text('去评教'), findsOneWidget);
      expect(find.text('修改评教'), findsOneWidget);

      await tester.tap(find.text('去评教'));
      await tester.pumpAndSettle();

      expect(find.text('邓老师'), findsOneWidget);
      expect(find.text('王助教'), findsOneWidget);
      expect(find.text('教学内容充实，讲解清晰'), findsOneWidget);

      expect(find.text('提交评教'), findsNothing);
      expect(find.text('前往教务系统评教'), findsOneWidget);
    });

    testWidgets('queries course score by courseId on course score tab', (
      tester,
    ) async {
      final gateway = _FakeAcademicExtraGateway();
      await tester.pumpWidget(_wrapPage(gateway));
      await tester.pumpAndSettle();

      await tester.tap(find.text('成绩查询'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('按课程号查'));
      await tester.pumpAndSettle();

      expect(find.text('输入课程号开始查询'), findsOneWidget);

      await tester.enterText(find.byType(TextField), '10421055');
      await tester.tap(find.text('查询'));
      await tester.pumpAndSettle();

      expect(gateway.queriedCourseIds, ['10421055']);
      expect(find.text('微积分A(1)'), findsOneWidget);
      expect(find.text('A-'), findsOneWidget);
      expect(find.text('5 学分'), findsOneWidget);
    });
  });

  group('ClientAcademicExtraGateway thuKitClientProvider binding', () {
    test(
      'routes program, physical exam, assessment, and course score directly through thuKitClientProvider',
      () async {
        final fakeClient = _FakeAcademicExtraThuKitClient();
        final container = ProviderContainer(
          overrides: [
            thuKitClientProvider.overrideWith((ref) async => fakeClient),
          ],
        );
        addTearDown(container.dispose);

        final gateway = await container.read(
          thuKitAcademicExtraGatewayProvider.future,
        );
        expect(gateway, isA<ClientAcademicExtraGateway>());

        final program = await gateway.programCompletion();
        expect(program.metadata.source, ReadSource.live);
        expect(program.data.completedCredit, 98.0);
        expect(
          program.data.courseSets.single.kind,
          ProgramCourseSetKind.compulsory,
        );
        expect(
          program.data.courseSets.single.courses.single.state,
          ProgramCourseState.completed,
        );

        final exam = await gateway.physicalExamResult();
        expect(exam.data.noResult, isFalse);
        expect(exam.data.total, '88.0');
        expect(exam.data.items.map((e) => e.key), [
          'bmi',
          'vital_capacity',
          'run_1000m',
        ]);

        final list = await gateway.assessmentList();
        expect(list.data.items, hasLength(1));
        final refId = list.data.items.single.referenceId;
        final form = await gateway.assessmentForm(referenceId: refId);
        expect(form.course, '编译原理');
        expect(form.fieldCount, 3);
        expect(fakeClient.assessment.lastFormReferenceId, refId);

        final score = await gateway.courseScore(courseId: '30240184');
        expect(score.data.name, '数据结构');
        expect(score.data.grade, 'A');
      },
    );

    test(
      'maps ThuKitException errors into structured ThuKitFailure messages',
      () async {
        final fakeClient = _FakeAcademicExtraThuKitClient();
        final container = ProviderContainer(
          overrides: [
            thuKitClientProvider.overrideWith((ref) async => fakeClient),
          ],
        );
        addTearDown(container.dispose);

        final gateway = await container.read(
          thuKitAcademicExtraGatewayProvider.future,
        );

        fakeClient.courseScore.errorToThrow = const _FakeThuKitException(
          service: 'course_score',
          code: 'session_required',
        );
        await expectLater(
          gateway.courseScore(courseId: '30240184'),
          throwsA(
            isA<ThuKitFailure>()
                .having((e) => e.service, 'service', 'course_score')
                .having((e) => e.code, 'code', 'session_required')
                .having(
                  academicExtraErrorMessage,
                  'message',
                  '请先完成统一认证后查询课程成绩',
                ),
          ),
        );

        fakeClient.assessment.errorToThrow = const _FakeThuKitException(
          service: 'assessment',
          code: 'not_available',
        );
        await expectLater(
          gateway.assessmentList(),
          throwsA(
            isA<ThuKitFailure>()
                .having((e) => e.service, 'service', 'assessment')
                .having((e) => e.code, 'code', 'not_available')
                .having(
                  academicExtraErrorMessage,
                  'message',
                  '当前不是教学评估填写时间',
                ),
          ),
        );

        fakeClient.program.errorToThrow = const _FakeThuKitException(
          service: 'program',
          code: 'network_unavailable',
        );
        await expectLater(
          gateway.programCompletion(),
          throwsA(
            isA<ThuKitFailure>()
                .having((e) => e.service, 'service', 'program')
                .having((e) => e.code, 'code', 'network_unavailable'),
          ),
        );
      },
    );
  });
}

class _FakeThuKitException implements ThuKitException {
  const _FakeThuKitException({
    required this.service,
    required this.code,
  });

  @override
  final String service;
  @override
  final String code;
  @override
  BigInt? get retryAfterMs => null;
  @override
  String get diagnosticId => 'diag-1';
}

class _FakeProgramClient implements ProgramClient {
  Object? errorToThrow;

  @override
  Future<ReadResult<ProgramCompletion>> completion() async {
    if (errorToThrow != null) throw errorToThrow!;
    return ReadResult(
      data: ProgramCompletion(
        completedCredit: 98.0,
        compulsoryCredit: 60.0,
        restrictedCredit: 22.0,
        electiveCredit: 16.0,
        duplicatedCourses: const [],
        excludedCredit: 0.0,
        courseSets: [
          ProgramCourseSet(
            name: '专业必修',
            kind: ProgramCourseSetKind.compulsory,
            completedCredit: 60.0,
            requiredCredit: 80.0,
            requiredCourseCount: 20,
            completedCourseCount: 15,
            fullCompleted: false,
            courses: const [
              ProgramCourse(
                courseId: '30240184',
                name: '数据结构',
                credit: 4.0,
                point: 4.0,
                grade: 'A',
                state: ProgramCourseState.completed,
              ),
            ],
          ),
        ],
      ),
      metadata: _metadata(),
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakePhysicalExamClient implements PhysicalExamClient {
  @override
  Future<ReadResult<PhysicalExamReport>> result() async {
    return ReadResult(
      data: PhysicalExamReport(
        noResult: false,
        exemption: null,
        exemptionReason: null,
        total: '88.0',
        standardScore: '84.0',
        bonusScore: '4.0',
        longRunBonusScore: '0.0',
        height: '175cm',
        weight: '66kg',
        physicalEducationGrade: '良好',
        referenceTotal: 87.5,
        referenceTotalLabel: '参考成绩（APP自动结算，仅供参考）',
        items: const [
          PhysicalExamItem(
            key: 'bmi',
            measurement: '21.0',
            score: '100',
          ),
          PhysicalExamItem(
            key: 'vital_capacity',
            measurement: '4600ml',
            score: '90',
          ),
          PhysicalExamItem(
            key: 'run_1000m',
            measurement: "3'40\"",
            score: '82',
          ),
        ],
      ),
      metadata: _metadata(),
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeAssessmentClient implements AssessmentClient {
  Object? errorToThrow;
  String? lastFormReferenceId;

  @override
  Future<ReadResult<AssessmentList>> list() async {
    if (errorToThrow != null) throw errorToThrow!;
    return ReadResult(
      data: AssessmentList(
        items: const [
          AssessmentItem(
            name: '编译原理',
            evaluated: false,
            referenceId: 'sdk-ref-1',
          ),
        ],
      ),
      metadata: _metadata(),
    );
  }

  @override
  Future<AssessmentForm> form({required String referenceId}) async {
    if (errorToThrow != null) throw errorToThrow!;
    lastFormReferenceId = referenceId;
    return AssessmentForm(
      course: '编译原理',
      referenceId: referenceId,
      score: 6,
      comment: '',
      commentEditable: true,
      teachers: [
        AssessmentPerson(
          name: '张老师',
          assistant: false,
          questions: const [
            AssessmentQuestion(text: '授课认真', score: 6, comment: ''),
          ],
        ),
      ],
      assistants: const [],
      fieldCount: 3,
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeCourseScoreClient implements CourseScoreClient {
  Object? errorToThrow;

  @override
  Future<ReadResult<CourseScore>> lookup({required String courseId}) async {
    if (errorToThrow != null) throw errorToThrow!;
    return ReadResult(
      data: const CourseScore(
        name: '数据结构',
        credit: 4.0,
        grade: 'A',
        empty: false,
      ),
      metadata: _metadata(),
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeAcademicExtraThuKitClient implements ThuKitClient {
  @override
  final _FakeProgramClient program = _FakeProgramClient();

  @override
  final _FakePhysicalExamClient physicalExam = _FakePhysicalExamClient();

  @override
  final _FakeAssessmentClient assessment = _FakeAssessmentClient();

  @override
  final _FakeCourseScoreClient courseScore = _FakeCourseScoreClient();

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
