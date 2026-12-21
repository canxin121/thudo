import 'package:thudo/features/services/service_catalog_page.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:thudo/app.dart';
import 'package:thudo/core/core.dart';
import 'package:thudo/data/registrar_repository.dart';
import 'package:thudo/data/service_catalog_repository.dart';
import 'package:thudo/data/thukit_workspace_adapter.dart';
import 'package:thudo/features/services/service_models.dart';
import 'package:thudo/features/services/service_workspace_page.dart';
import 'package:thudo/features/services/widgets/service_action_views.dart';
import 'package:thukit/thukit.dart' as sdk;

final _t0 = DateTime.utc(2026, 12, 19, 3, 0, 0);

sdk.ReadMetadata _liveMeta() => sdk.ReadMetadata(
  source: sdk.ReadSource.live,
  freshness: sdk.CacheFreshness.fresh,
  observedAt: _t0,
  coverage: sdk.ReadCoverage.complete,
);

class _FakeRegistrarApi implements sdk.RegistrarClient {
  _FakeRegistrarApi({required this.gradeReport, required this.examReport});

  final sdk.GradeReport gradeReport;
  final sdk.ExamReport examReport;

  int gradeCalls = 0;
  int examCalls = 0;
  sdk.GradeSource? lastGradeSource;

  @override
  Future<sdk.ReadResult<sdk.GradeReport>> grades({
    sdk.GradeSource? source,
    sdk.ReadPolicy? policy,
  }) async {
    gradeCalls++;
    lastGradeSource = source;
    return sdk.ReadResult(data: gradeReport, metadata: _liveMeta());
  }

  @override
  Future<sdk.ReadResult<sdk.ExamReport>> exams({
    sdk.ReadPolicy? policy,
  }) async {
    examCalls++;
    return sdk.ReadResult(data: examReport, metadata: _liveMeta());
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeThuKitClient implements sdk.ThuKitClient {
  _FakeThuKitClient({required this.registrar});

  @override
  final sdk.RegistrarClient registrar;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Widget _host(Widget child) {
  return ProviderScope(
    child: MaterialApp(
      theme: ThudoTheme.light(),
      home: FTheme(
        data: FTheme.neutral.light.desktop,
        platform: FPlatformVariant.macOS,
        child: child,
      ),
    ),
  );
}

ServiceItem _registrarService({
  List<String> capabilities = const ['refresh', 'read_grades', 'read_exams'],
}) => ServiceItem(
  id: 'registrar',
  title: '教务与成绩',
  category: ServiceCategory.administration,
  icon: ServiceIcon.grade,
  status: ServiceStatus.available,
  availability: 'available',
  capabilities: capabilities,
);

void main() {
  test(
    'ThuKitWorkspaceAdapter implements RegistrarRuntimeGateway and delegates',
    () async {
      final registrarApi = _FakeRegistrarApi(
        gradeReport: sdk.GradeReport(
          stage: sdk.AcademicStage.graduate,
          kind: null,
          courses: [
            sdk.CourseGrade(
              courseName: '高等数值分析',
              credit: 3.0,
              grade: 'A',
              gradePoint: 4.0,
              oldGradePoint: 4.0,
              semester: '2025-2026-1',
            ),
          ],
        ),
        examReport: sdk.ExamReport(
          stage: sdk.AcademicStage.graduate,
          exams: [
            sdk.Exam(
              courseCode: '60420013',
              courseSequence: '01',
              courseName: '矩阵论',
              month: 1,
              day: 8,
              weekday: sdk.ExamWeekday.thursday,
              scheduleLabel: '1月8日 14:00',
              location: '六教 6A101',
              department: '数学系',
              category: '期末考试',
              instructor: '张老师',
              headcount: 80,
            ),
          ],
        ),
      );
      final adapter = ThuKitWorkspaceAdapter(
        _FakeThuKitClient(registrar: registrarApi),
      );

      expect(adapter, isA<RegistrarRuntimeGateway>());

      final grades = await adapter.loadRegistrarGrades(
        source: sdk.GradeSource.allCourses,
      );
      expect(registrarApi.gradeCalls, 1);
      expect(registrarApi.lastGradeSource, sdk.GradeSource.allCourses);
      expect(grades.stage, 'graduate');
      expect(grades.courses.single.courseName, '高等数值分析');

      final exams = await adapter.loadRegistrarUndergraduateExams();
      expect(registrarApi.examCalls, 1);
      expect(exams.stage, 'graduate');
      expect(exams.exams.single.courseName, '矩阵论');
    },
  );

  testWidgets(
    'ServiceWorkspacePage routes registrar via ThuKitWorkspaceAdapter for graduate accounts with grades and exams',
    (tester) async {
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.binding.setSurfaceSize(const Size(1200, 900));

      final registrarApi = _FakeRegistrarApi(
        gradeReport: sdk.GradeReport(
          stage: sdk.AcademicStage.graduate,
          kind: null,
          courses: [
            sdk.CourseGrade(
              courseName: '高等数值分析',
              credit: 3.0,
              grade: 'A',
              gradePoint: 4.0,
              oldGradePoint: 4.0,
              semester: '2025-2026-1',
            ),
          ],
        ),
        examReport: sdk.ExamReport(
          stage: sdk.AcademicStage.graduate,
          exams: [
            sdk.Exam(
              courseCode: '60420013',
              courseSequence: '01',
              courseName: '矩阵论',
              month: 1,
              day: 8,
              weekday: sdk.ExamWeekday.thursday,
              scheduleLabel: '1月8日 14:00',
              location: '六教 6A101',
              department: '数学系',
              category: '期末考试',
              instructor: '张老师',
              headcount: 80,
            ),
          ],
        ),
      );
      final adapter = ThuKitWorkspaceAdapter(
        _FakeThuKitClient(registrar: registrarApi),
      );
      final service = _registrarService();

      await tester.pumpWidget(
        _host(
          ServiceWorkspacePage(
            serviceId: 'registrar',
            initialService: service,
            loadCatalog: () async => [service],
            connect: (_) async {},
            buildFeature: (context, svc, feature, recover, changed) =>
                buildWorkspaceFeatureForTest(
                  context,
                  adapter,
                  svc,
                  feature,
                  recover,
                  changed,
                ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('此功能暂未开放'), findsNothing);
      expect(find.text('当前没有可用的数据入口，请稍后再试。'), findsNothing);
      expect(find.text('高等数值分析'), findsOneWidget);
      expect(registrarApi.gradeCalls, greaterThanOrEqualTo(1));
      await tester.tap(find.text('考试安排'));
      await tester.pumpAndSettle();
      expect(find.text('矩阵论'), findsOneWidget);
      expect(registrarApi.examCalls, greaterThanOrEqualTo(1));
    },
  );

  testWidgets(
    'ServiceWorkspacePage renders graduate registrar grades when only read_grades is advertised',
    (tester) async {
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.binding.setSurfaceSize(const Size(1200, 900));

      final registrarApi = _FakeRegistrarApi(
        gradeReport: sdk.GradeReport(
          stage: sdk.AcademicStage.graduate,
          kind: null,
          courses: [
            sdk.CourseGrade(
              courseName: '随机过程',
              credit: 4.0,
              grade: 'A-',
              gradePoint: 3.7,
              oldGradePoint: 3.7,
              semester: '2025-2026-1',
            ),
          ],
        ),
        examReport: sdk.ExamReport(
          stage: sdk.AcademicStage.graduate,
          exams: [],
        ),
      );
      final adapter = ThuKitWorkspaceAdapter(
        _FakeThuKitClient(registrar: registrarApi),
      );
      final service = _registrarService(
        capabilities: const ['refresh', 'read_grades'],
      );

      await tester.pumpWidget(
        _host(
          ServiceWorkspacePage(
            serviceId: 'registrar',
            initialService: service,
            loadCatalog: () async => [service],
            connect: (_) async {},
            buildFeature: (context, svc, feature, recover, changed) =>
                buildWorkspaceFeatureForTest(
                  context,
                  adapter,
                  svc,
                  feature,
                  recover,
                  changed,
                ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('此功能暂未开放'), findsNothing);
      expect(find.text('随机过程'), findsOneWidget);
      expect(registrarApi.gradeCalls, greaterThanOrEqualTo(1));
      expect(registrarApi.examCalls, 0);
    },
  );

  testWidgets(
    'every workspace service in serviceWorkspaceFeatures routes with ThuKitWorkspaceAdapter without falling back to unavailable',
    (tester) async {
      final adapter = ThuKitWorkspaceAdapter(
        _FakeThuKitClient(
          registrar: _FakeRegistrarApi(
            gradeReport: sdk.GradeReport(
              stage: sdk.AcademicStage.graduate,
              kind: null,
              courses: [],
            ),
            examReport: sdk.ExamReport(
              stage: sdk.AcademicStage.graduate,
              exams: [],
            ),
          ),
        ),
      );

      late BuildContext capturedContext;
      await tester.pumpWidget(
        _host(
          Builder(
            builder: (context) {
              capturedContext = context;
              return const SizedBox.shrink();
            },
          ),
        ),
      );

      for (final entry in serviceWorkspaceFeatures.entries) {
        final serviceId = entry.key;
        final advertised =
            serviceCatalogAdvertisedCapabilityMatrix[serviceId] ?? const [];
        final service = ServiceItem(
          id: serviceId,
          title: serviceId,
          category: ServiceCategory.campus,
          status: ServiceStatus.available,
          availability: 'available',
          capabilities: advertised,
        );
        for (final feature in entry.value) {
          final widget = buildWorkspaceFeatureForTest(
            capturedContext,
            adapter,
            service,
            feature,
            () {},
            () {},
          );
          expect(
            widget,
            isNot(isA<ServiceActionEmptyView>()),
            reason:
                'serviceId=$serviceId feature=${feature.key} fell through to ServiceActionEmptyView',
          );
        }
      }
    },
  );


  group('Split grades and exams cards & routes (#1)', () {
    test('serviceWorkspaceFeatures defines separate grades and exams workspaces', () {
      expect(serviceWorkspaceFeatures.containsKey('grades'), isTrue);
      expect(serviceWorkspaceFeatures.containsKey('exams'), isTrue);
      expect(serviceWorkspaceFeatures['grades']!.single.key, 'read_grades');
      expect(serviceWorkspaceFeatures['exams']!.single.key, 'read_exams');
    });

    test('serviceActionRouteFor and serviceRefreshRouteFor route grades and exams independently', () {
      expect(
        serviceActionRouteFor('grades', 'read_grades'),
        CampusServiceActionRoute.grades,
      );
      expect(
        serviceActionRouteFor('exams', 'read_exams'),
        CampusServiceActionRoute.exams,
      );
      expect(serviceRefreshRouteFor('grades'), CampusServiceActionRoute.grades);
      expect(serviceRefreshRouteFor('exams'), CampusServiceActionRoute.exams);
    });

    testWidgets('ServiceCatalogPage splits registrar into 考试成绩 and 考试安排 cards', (tester) async {
      final registrar = const ServiceItem(
        id: 'registrar',
        title: '教务',
        category: ServiceCategory.academics,
        icon: ServiceIcon.grade,
        status: ServiceStatus.available,
        availability: 'available',
        capabilities: ['refresh', 'read_grades', 'read_exams'],
      );
      await tester.pumpWidget(
        _host(
          ServiceCatalogPage(
            state: ServiceCatalogState.ready([registrar]),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('考试成绩'), findsOneWidget);
      expect(find.text('考试安排'), findsOneWidget);
    });
  });
}
