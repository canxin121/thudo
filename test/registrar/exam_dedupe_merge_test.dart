import 'package:flutter_test/flutter_test.dart';
import 'package:thudo/data/registrar_repository.dart';
import 'package:thudo/features/registrar/all_exams_page.dart';
import 'package:thukit/thukit.dart' as sdk;

void main() {
  group('Multi-room exam deduplication & merging', () {
    test('mergeDuplicateRegistrarExams merges same course and slot into one row', () {
      const first = RegistrarExamModel(
        courseCode: '60420013',
        courseSequence: '0',
        courseName: '工程硕士数学',
        examMonth: 1,
        examDay: 7,
        examWeekday: '周四',
        examSession: '2027-01-07 14:30-16:30',
        scheduleRaw: '2027-01-07 14:30-16:30',
        location: '一教 201',
        instructor: '张老师',
      );
      const second = RegistrarExamModel(
        courseCode: '60420013',
        courseSequence: '0',
        courseName: '工程硕士数学',
        examMonth: 1,
        examDay: 7,
        examWeekday: '周四',
        examSession: '2027-01-07 14:30-16:30',
        scheduleRaw: '2027-01-07 14:30-16:30',
        location: '一教 104',
        instructor: '李老师',
      );
      const differentSlot = RegistrarExamModel(
        courseCode: '60420013',
        courseSequence: '0',
        courseName: '工程硕士数学',
        examMonth: 1,
        examDay: 9,
        examWeekday: '周六',
        examSession: '2027-01-09 08:30-10:30',
        scheduleRaw: '2027-01-09 08:30-10:30',
        location: '六教 6A201',
      );

      final merged = mergeDuplicateRegistrarExams(const [
        first,
        second,
        differentSlot,
      ]);
      expect(merged, hasLength(2));
      expect(merged.first.courseName, '工程硕士数学');
      expect(merged.first.location, '一教 104 / 一教 201');
      expect(merged.first.instructor, '张老师 / 李老师');
      expect(merged.last.location, '六教 6A201');
    });

    test('aggregateUnifiedExams combines multi-room locations from registrar', () {
      final metadata = sdk.ReadMetadata(
        source: sdk.ReadSource.live,
        freshness: sdk.CacheFreshness.fresh,
        observedAt: DateTime.utc(2026, 12, 19),
        coverage: sdk.ReadCoverage.complete,
      );
      final examReport = sdk.ReadResult<sdk.ExamReport>(
        data: sdk.ExamReport(
          stage: sdk.AcademicStage.graduate,
          exams: const [
            sdk.Exam(
              courseCode: '60420013',
              courseSequence: '0',
              courseName: '工程硕士数学',
              month: 1,
              day: 7,
              weekday: sdk.ExamWeekday.thursday,
              scheduleLabel: '2027-01-07 14:30-16:30',
              location: '一教 104',
              department: '数学系',
              category: '期末考试',
              instructor: '张老师',
              headcount: 120,
            ),
            sdk.Exam(
              courseCode: '60420013',
              courseSequence: '0',
              courseName: '工程硕士数学',
              month: 1,
              day: 7,
              weekday: sdk.ExamWeekday.thursday,
              scheduleLabel: '2027-01-07 14:30-16:30',
              location: '一教 201',
              department: '数学系',
              category: '期末考试',
              instructor: '张老师',
              headcount: 120,
            ),
          ],
        ),
        metadata: metadata,
      );

      final unified = aggregateUnifiedExams(
        examReport: examReport,
        semesterSchedule: null,
        now: DateTime.utc(2026, 12, 19),
      );
      expect(unified, hasLength(1));
      expect(unified.single.courseName, '工程硕士数学');
      expect(unified.single.location, '一教 104 / 一教 201');
    });
  });
}
