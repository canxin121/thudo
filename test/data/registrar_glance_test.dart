import 'package:flutter_test/flutter_test.dart';
import 'package:thudo/data/campus_runtime.dart';
import 'package:thudo/src/rust/api/academic.dart' as academic_api;
import 'package:thudo/src/rust/api/runtime.dart' as runtime_api;

void main() {
  test(
    'loads a validated grade summary from the shared runtime once',
    () async {
      final runtime = _GradesRuntime(
        report: const academic_api.CampusGradeReportDto(
          stage: 'undergraduate',
          courses: [
            academic_api.CampusGradeDto(
              courseName: '课程甲',
              credit: 3,
              grade: '90',
              gradePoint: 3.0,
              semester: '2025-2026-1',
            ),
            academic_api.CampusGradeDto(
              courseName: '课程乙',
              credit: 2,
              grade: '95',
              gradePoint: 4.0,
              semester: '2025-2026-1',
            ),
          ],
          generatedAt: '2026-10-03T02:00:00Z',
          source: 'live',
          status: 'ready',
        ),
      );
      final gateway = FrbCampusRuntimeGateway(runtime);
      addTearDown(gateway.disposeLifecycle);

      final summary = await gateway.loadServiceGlance('registrar');

      expect(summary.headline, 'GPA 3.50 · 2 门');
      expect(summary.detail, '本科成绩');
      expect(summary.source, 'live');
      expect(summary.status, 'ready');
      expect(summary.generatedAt, '2026-10-03T02:00:00Z');
      expect(runtime.gradeReads, 1);
      expect(runtime.examReads, 1);
      expect(runtime.statusReads, 2);
    },
  );

  test('shows an explicit empty grade state', () async {
    final runtime = _GradesRuntime(
      report: const academic_api.CampusGradeReportDto(
        stage: 'undergraduate',
        courses: [],
        generatedAt: '2026-10-03T02:00:00Z',
        source: 'cache',
        status: 'stale',
        error: '当前显示已验证缓存',
      ),
    );
    final gateway = FrbCampusRuntimeGateway(runtime);
    addTearDown(gateway.disposeLifecycle);

    final summary = await gateway.loadServiceGlance('registrar');

    expect(summary.headline, '暂无成绩记录');
    expect(summary.detail, '本科成绩');
    expect(summary.source, 'cache');
    expect(summary.status, 'stale');
    expect(runtime.gradeReads, 1);
    expect(runtime.examReads, 1);
    expect(runtime.statusReads, 2);
  });
}

class _GradesRuntime extends Fake implements runtime_api.CampusRuntime {
  _GradesRuntime({required this.report});

  final academic_api.CampusGradeReportDto report;
  int gradeReads = 0;
  int examReads = 0;
  int statusReads = 0;

  @override
  Future<academic_api.CampusGradeReportDto> loadGrades() async {
    gradeReads++;
    return report;
  }

  @override
  Future<academic_api.CampusGradeReportDto> loadGradesWithPolicy({
    required runtime_api.RuntimeReadPolicy policy,
  }) => loadGrades();

  @override
  Future<runtime_api.CampusExamReportDto> loadExamsWithPolicy({
    required String startDate,
    required String endDate,
    required runtime_api.RuntimeReadPolicy policy,
  }) async {
    examReads++;
    return const runtime_api.CampusExamReportDto(
      stage: 'undergraduate',
      examCount: 0,
      exams: [],
      generatedAt: '2026-10-03T02:00:00Z',
      source: 'cache',
      status: 'ready',
    );
  }

  @override
  Future<runtime_api.CampusRuntimeStatusDto> status() async {
    statusReads++;
    return const runtime_api.CampusRuntimeStatusDto(
      state: 'authenticated',
      username: 'student',
      secondFactorMethods: [],
      overviewAvailable: true,
      automaticRecoveryEnabled: false,
    );
  }
}
