import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:thudo/core/core.dart';
import 'package:thudo/data/registrar_repository.dart';
import 'package:thudo/features/registrar/registrar_read_pages.dart';
import 'package:thudo/features/services/widgets/service_feature_frame.dart';

class _FakeRegistrarGateway implements RegistrarRuntimeGateway {
  _FakeRegistrarGateway({
    required this.onGrades,
    required this.onExams,
  });

  Future<RegistrarGradeReport> Function() onGrades;
  Future<RegistrarExamReport> Function() onExams;
  int gradeCalls = 0;
  int examCalls = 0;

  @override
  Future<RegistrarGradeReport> loadRegistrarGrades({GradeSource? source}) {
    gradeCalls++;
    return onGrades();
  }

  @override
  Future<RegistrarExamReport> loadRegistrarUndergraduateExams() {
    examCalls++;
    return onExams();
  }
}

Future<void> _pumpRegistrarWidget(
  WidgetTester tester, {
  required Widget child,
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(1100, 900);
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  await tester.pumpWidget(
    ProviderScope(
      key: UniqueKey(),
      child: MaterialApp(
        theme: ThudoTheme.light(),
        home: FTheme(
          data: FTheme.neutral.light.desktop,
          platform: FPlatformVariant.macOS,
          child: Scaffold(body: child),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  group('RegistrarGradeReportView', () {
    testWidgets(
      'renders grades, weighted GPA, total credits, tier breakdown, and cache notice',
      (tester) async {
        const report = RegistrarGradeReportModel(
          stage: 'undergraduate',
          courses: [
            RegistrarGradeModel(
              courseName: '高等微积分(1)',
              credit: 4.0,
              grade: 'A',
              gradePoint: 4.0,
              semester: '2026-2027-1',
            ),
            RegistrarGradeModel(
              courseName: '大学物理(1)',
              credit: 2.0,
              grade: 'B+',
              gradePoint: 3.3,
              semester: '2026-2027-1',
            ),
            RegistrarGradeModel(
              courseName: '体育(1)',
              credit: 1.0,
              grade: 'P',
              semester: '2025-2026-2',
            ),
          ],
          generatedAt: '2026-12-17T08:00:00Z',
          source: 'cache',
          status: 'stale',
          error: '在线刷新失败，已显示缓存',
        );

        await _pumpRegistrarWidget(
          tester,
          child: const SizedBox(
            height: 760,
            child: RegistrarGradeReportView(report: report),
          ),
        );

        // Weighted GPA = (4.0 * 4 + 3.3 * 2) / 6 = 22.6 / 6 = 3.766... -> 3.77
        expect(find.text('3.77'), findsAtLeastNWidgets(1));
        expect(find.text('GPA'), findsOneWidget);
        expect(find.text('课程数'), findsOneWidget);
        expect(find.text('3'), findsOneWidget);
        expect(find.text('学分'), findsOneWidget);
        expect(find.text('7'), findsOneWidget);
        expect(find.text('A档 1'), findsOneWidget);
        expect(find.text('B档 1'), findsOneWidget);
        expect(find.text('P/EX 1'), findsOneWidget);
        expect(find.text('高等微积分(1)'), findsOneWidget);
        expect(find.text('大学物理(1)'), findsOneWidget);
        expect(find.text('体育(1)'), findsOneWidget);
        expect(find.byType(ServiceReadMetadata), findsOneWidget);
      },
    );

    testWidgets(
      'filters visible courses and recalculates GPA for selected semester',
      (tester) async {
        const report = RegistrarGradeReportModel(
          stage: 'undergraduate',
          courses: [
            RegistrarGradeModel(
              courseName: '数据结构',
              credit: 4.0,
              grade: 'A',
              gradePoint: 4.0,
              semester: '2026-2027-1',
            ),
            RegistrarGradeModel(
              courseName: '线性代数',
              credit: 4.0,
              grade: 'B',
              gradePoint: 3.0,
              semester: '2025-2026-2',
            ),
          ],
          generatedAt: '2026-12-17T08:00:00Z',
          source: 'live',
          status: 'ready',
        );

        await _pumpRegistrarWidget(
          tester,
          child: const SizedBox(
            height: 760,
            child: RegistrarGradeReportView(
              report: report,
              initialSemester: '2026-2027-1',
            ),
          ),
        );

        expect(find.text('数据结构'), findsOneWidget);
        expect(find.text('线性代数'), findsNothing);
        expect(find.text('4.00'), findsAtLeastNWidgets(1));
      },
    );

    testWidgets('renders empty state when report has no courses', (
      tester,
    ) async {
      await _pumpRegistrarWidget(
        tester,
        child: const SizedBox(
          height: 600,
          child: RegistrarGradeReportView(
            report: RegistrarGradeReportModel(
              stage: 'undergraduate',
              courses: [],
              source: 'live',
            ),
          ),
        ),
      );
      expect(find.text('当前没有成绩记录'), findsOneWidget);
      expect(find.text('暂无成绩'), findsOneWidget);

      await _pumpRegistrarWidget(
        tester,
        child: const SizedBox(
          height: 600,
          child: RegistrarGradeReportView(
            report: RegistrarGradeReportModel(
              stage: 'undergraduate',
              courses: [],
            ),
          ),
        ),
      );
      expect(find.text('教务页面已确认当前账户没有可显示的成绩'), findsOneWidget);
    });
  });

  group('RegistrarExamReportView', () {
    testWidgets('renders exam cards and quick actions', (tester) async {
      const report = RegistrarExamReportModel(
        stage: 'undergraduate',
        examCount: 1,
        exams: [
          RegistrarExamModel(
            courseCode: '30240184',
            courseSequence: '01',
            courseName: '计算机组成原理',
            examMonth: 12,
            examDay: 22,
            examWeekday: '周二',
            examSession: '08:00-10:00',
            scheduleRaw: '第16周 周二 08:00-10:00',
            location: '六教 6A201',
            department: '计算机系',
            instructor: '张老师',
            headcount: 120,
          ),
        ],
        generatedAt: '2026-12-17T08:00:00Z',
        source: 'live',
        status: 'ready',
      );

      await _pumpRegistrarWidget(
        tester,
        child: const SizedBox(
          height: 760,
          child: RegistrarExamReportView(report: report),
        ),
      );

      expect(find.text('计算机组成原理'), findsOneWidget);
      expect(find.textContaining('六教 6A201'), findsOneWidget);
      expect(find.text('缓考申请'), findsOneWidget);
      expect(find.text('四六级准考证'), findsOneWidget);
      expect(find.text('单课考试查询'), findsOneWidget);
    });

    testWidgets(
      'renders stage-specific empty states for undergraduate and graduate exams',
      (tester) async {
        await _pumpRegistrarWidget(
          tester,
          child: const SizedBox(
            height: 600,
            child: RegistrarExamReportView(
              report: RegistrarExamReportModel(
                stage: 'undergraduate',
                examCount: 0,
                exams: [],
              ),
            ),
          ),
        );
        expect(find.text('当前没有本科考试安排'), findsOneWidget);

        await _pumpRegistrarWidget(
          tester,
          child: const SizedBox(
            height: 600,
            child: RegistrarExamReportView(
              report: RegistrarExamReportModel(
                stage: 'graduate',
                examCount: 0,
                exams: [],
              ),
            ),
          ),
        );
        expect(find.text('当前学期教学日历未列出考试安排'), findsOneWidget);
      },
    );
  });

  group('Registrar action dialogs', () {
    testWidgets(
      'RegistrarGradesActionDialog shows error state and recovers on retry',
      (tester) async {
        var shouldFail = true;
        Object? reportedError;
        final gateway = _FakeRegistrarGateway(
          onGrades: () async {
            if (shouldFail) {
              throw StateError('教务系统连接失败');
            }
            return const RegistrarGradeReportModel(
              stage: 'undergraduate',
              courses: [
                RegistrarGradeModel(
                  courseName: '操作系统',
                  credit: 4.0,
                  grade: 'A-',
                  gradePoint: 3.7,
                  semester: '2026-2027-1',
                ),
              ],
              generatedAt: '2026-12-17T09:00:00Z',
              source: 'live',
              status: 'ready',
            );
          },
          onExams: () async => const RegistrarExamReportModel(
            stage: 'undergraduate',
            examCount: 0,
            exams: [],
          ),
        );
        final repo = RegistrarReadRepository(gateway: gateway);

        await _pumpRegistrarWidget(
          tester,
          child: RegistrarGradesActionDialog(
            repository: repo,
            onError: (err) => reportedError = err,
          ),
        );

        expect(gateway.gradeCalls, 1);
        expect(reportedError, isNotNull);
        expect(find.text('重试'), findsOneWidget);

        shouldFail = false;
        await tester.tap(find.text('重试'));
        await tester.pumpAndSettle();

        expect(gateway.gradeCalls, 2);
        expect(find.text('操作系统'), findsOneWidget);
        expect(find.text('3.70'), findsAtLeastNWidgets(1));
      },
    );

    testWidgets(
      'RegistrarExamsActionDialog loads exams and shows error on failure',
      (tester) async {
        final gateway = _FakeRegistrarGateway(
          onGrades: () async => const RegistrarGradeReportModel(
            stage: 'undergraduate',
            courses: [],
          ),
          onExams: () async => throw StateError('考试安排读取超时'),
        );
        final repo = RegistrarReadRepository(gateway: gateway);

        await _pumpRegistrarWidget(
          tester,
          child: RegistrarExamsActionDialog(repository: repo),
        );

        expect(gateway.examCalls, 1);
        expect(find.text('重试'), findsOneWidget);
      },
    );
  });

  group('RegistrarUnsupportedPage', () {
    testWidgets('renders unavailable notice without login prompt', (
      tester,
    ) async {
      const cap = RegistrarCapability.courses;
      await _pumpRegistrarWidget(
        tester,
        child: const RegistrarUnsupportedPage(capability: cap),
      );

      expect(find.text(cap.title), findsOneWidget);
      expect(find.text('暂未开放'), findsOneWidget);
      expect(find.text('此功能暂未开放'), findsOneWidget);
      expect(find.text(cap.unavailableReason), findsOneWidget);
      expect(
        find.byKey(const ValueKey('registrar-unsupported-open-web')),
        findsOneWidget,
      );
      expect(find.text('登录'), findsNothing);
    });
  });
}
