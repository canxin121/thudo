import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shuimuli/data/registrar_repository.dart';
import 'package:shuimuli/features/registrar/registrar_read_pages.dart';
import 'package:shuimuli/src/rust/api/runtime.dart';

const _graduate = CampusExamReportDto(
  stage: 'graduate',
  examCount: 1,
  source: 'live',
  status: 'ready',
  generatedAt: '2026-09-22T06:00:00Z',
  exams: [
    CampusExamDto(
      courseCode: '',
      courseSequence: '',
      courseName: '研究生考试甲',
      examMonth: 9,
      examDay: 22,
      examWeekday: 'tuesday',
      examSession: '09:00–11:00',
      scheduleRaw: '2026-09-22 09:00–11:00',
      category: '考试',
      location: '',
    ),
  ],
);

void main() {
  test('graduate optional metadata rejects malformed nonempty values', () {
    for (final field in ['courseCode', 'courseSequence', 'location']) {
      for (final invalid in [' ', 'bad\u0000value', 'bad\nvalue']) {
        final exam = CampusExamDto(
          courseCode: field == 'courseCode' ? invalid : '',
          courseSequence: field == 'courseSequence' ? invalid : '',
          courseName: '研究生考试甲',
          examMonth: 9,
          examDay: 22,
          examWeekday: 'tuesday',
          examSession: '09:00–11:00',
          scheduleRaw: '2026-09-22 09:00–11:00',
          category: '考试',
          location: field == 'location' ? invalid : '',
        );
        expect(
          () => validateRegistrarExamReport(
            CampusExamReportDto(
              stage: 'graduate',
              examCount: 1,
              exams: [exam],
              source: 'live',
              status: 'ready',
              generatedAt: '2026-09-22T06:00:00Z',
            ),
          ),
          throwsA(isA<RegistrarRepositoryException>()),
          reason: field,
        );
      }
    }
  });

  test(
    'graduate calendar report preserves genuinely absent undergraduate fields',
    () {
      final report = validateRegistrarExamReport(_graduate);
      expect(report.stage, 'graduate');
      expect(report.exams.single.courseSequence, isEmpty);
      expect(RegistrarCapability.graduateExams.isVerifiedRead, isTrue);
      expect(RegistrarCapability.graduateExams.unavailableReason, isEmpty);
    },
  );

  test(
    'graduate response still requires a confirmed envelope and provenance',
    () {
      expect(
        () => validateRegistrarExamReport(
          const CampusExamReportDto(stage: 'graduate', examCount: 1, exams: []),
        ),
        throwsA(isA<RegistrarRepositoryException>()),
      );
      expect(
        () => validateRegistrarExamReport(
          const CampusExamReportDto(
            stage: 'graduate',
            examCount: 0,
            exams: [],
            source: 'live',
            status: 'failed',
            generatedAt: '2026-09-22T06:00:00Z',
          ),
        ),
        throwsA(isA<RegistrarRepositoryException>()),
      );
    },
  );

  testWidgets(
    'graduate exams display server times without fabricated course identifiers',
    (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(body: RegistrarExamReportView(report: _graduate)),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('研究生考试甲'), findsOneWidget);
      expect(find.textContaining('2026-09-22 09:00–11:00'), findsOneWidget);
      expect(find.textContaining('地点未提供'), findsOneWidget);
      expect(find.text('-'), findsNothing);
      expect(find.textContaining('暂未开放'), findsNothing);
    },
  );

  testWidgets('graduate empty result states the actual calendar scope', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: RegistrarExamReportView(
            report: CampusExamReportDto(
              stage: 'graduate',
              examCount: 0,
              exams: [],
              source: 'live',
              status: 'ready',
              generatedAt: '2026-09-22T06:00:00Z',
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('当前学期教学日历未列出考试安排'), findsOneWidget);
    expect(find.textContaining('本科'), findsNothing);
  });
}
