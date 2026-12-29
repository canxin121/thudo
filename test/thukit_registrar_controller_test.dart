import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:thudo/data/thukit_failure.dart';
import 'package:thudo/data/thukit_read.dart';
import 'package:thudo/data/thukit_registrar_read.dart';
import 'package:thudo/state/thukit_registrar_controller.dart';
import 'package:thukit/read.dart' as provenance;
import 'package:thukit/registrar_calendar.dart' as sdk;

provenance.ReadMetadata _metadata() => provenance.ReadMetadata(
  source: provenance.ReadSource.live,
  freshness: provenance.CacheFreshness.notApplicable,
  observedAt: DateTime.utc(2026, 9, 26, 8),
  coverage: provenance.ReadCoverage.complete,
);

class _FakeRegistrarRead implements ThuKitRegistrarRead {
  int gradeReads = 0;
  int scheduleReads = 0;
  int examReads = 0;
  int termReads = 0;
  final calendarImageCalls =
      <({int? year, sdk.SchoolCalendarSemester semester, sdk.SchoolCalendarLanguage language})>[];
  Object? Function(String operation)? failureFor;

  Object? _fail(String operation) => failureFor?.call(operation);

  sdk.GradeSource? lastGradeSource;

  @override
  Future<provenance.ReadResult<sdk.GradeReport>> grades({
    sdk.GradeSource? source,
    provenance.ReadPolicy policy = provenance.ReadPolicy.preferFreshCache,
  }) async {
    gradeReads++;
    lastGradeSource = source;
    final failure = _fail('grades');
    if (failure != null) throw failure;
    return provenance.ReadResult(
      data: sdk.GradeReport(
        stage: sdk.AcademicStage.undergraduate,
        kind: sdk.GradeReportKind.firstDegree,
        courses: const [
          sdk.CourseGrade(
            courseName: '线性代数',
            credit: 4,
            grade: 'A',
            gradePoint: 4,
            oldGradePoint: 4,
            semester: '2025-2026-1',
          ),
        ],
      ),
      metadata: _metadata(),
    );
  }

  @override
  Future<provenance.ReadResult<sdk.SemesterSchedule>> semesterSchedule({
    provenance.ReadPolicy policy = provenance.ReadPolicy.preferFreshCache,
  }) async {
    scheduleReads++;
    return provenance.ReadResult(
      data: sdk.SemesterSchedule(
        semester: '2026-2027-1',
        stage: sdk.AcademicStage.undergraduate,
        firstDay: '2026-09-14',
        lastDay: '2027-01-17',
        weekCount: 16,
        currentWeek: 2,
        events: [
          sdk.ScheduleEvent(
            title: '高等数学',
            kind: sdk.ScheduleEventKind.course,
            startsAtUtc: DateTime.utc(2026, 9, 21, 0),
            endsAtUtc: DateTime.utc(2026, 9, 21, 1, 40),
            isAllDay: false,
            location: '六教 315',
            description: null,
          ),
        ],
      ),
      metadata: _metadata(),
    );
  }

  @override
  Future<provenance.ReadResult<sdk.ExamReport>> exams({
    provenance.ReadPolicy policy = provenance.ReadPolicy.preferFreshCache,
  }) async {
    examReads++;
    return provenance.ReadResult(
      data: sdk.ExamReport(
        stage: sdk.AcademicStage.graduate,
        exams: const [
          sdk.Exam(
            courseCode: '00000011',
            courseSequence: '01',
            courseName: '矩阵论',
            month: 1,
            day: 5,
            weekday: sdk.ExamWeekday.tuesday,
            scheduleLabel: '1月5日 14:00',
            location: '三教',
            department: null,
            category: null,
            instructor: null,
            headcount: null,
          ),
        ],
      ),
      metadata: _metadata(),
    );
  }

  @override
  Future<provenance.ReadResult<sdk.LearnTermCalendar>> learnTerms() async {
    termReads++;
    return provenance.ReadResult(
      data: sdk.LearnTermCalendar(
        current: const sdk.AcademicTerm(
          label: '2026-2027秋',
          startsOn: '2026-09-14',
          endsOn: '2027-01-17',
          teachingWeekOne: '2026-09-21',
          weekCount: 16,
        ),
        upcoming: const [],
      ),
      metadata: _metadata(),
    );
  }

  @override
  Future<provenance.ReadResult<sdk.SchoolCalendarImage>> schoolCalendarImage({
    int? year,
    required sdk.SchoolCalendarSemester semester,
    required sdk.SchoolCalendarLanguage language,
  }) async {
    calendarImageCalls.add((
      year: year,
      semester: semester,
      language: language,
    ));
    return provenance.ReadResult(
      data: sdk.SchoolCalendarImage(
        latestYear: 2026,
        year: year ?? 2026,
        semester: semester,
        language: language,
        bytes: Uint8List.fromList(const [1, 2, 3, 4]),
      ),
      metadata: _metadata(),
    );
  }
}

ProviderContainer _containerFor(_FakeRegistrarRead read) {
  final container = ProviderContainer(
    overrides: [
      thuKitRegistrarReadProvider.overrideWith((ref) async => read),
    ],
  );
  addTearDown(container.dispose);
  return container;
}

void main() {
  test('grades load once and an explicit refresh asks again', () async {
    final read = _FakeRegistrarRead();
    final container = _containerFor(read);

    final loaded = await container.read(thuKitGradesProvider.future);
    expect(loaded.data.courses.single.courseName, '线性代数');
    expect(loaded.data.kind, sdk.GradeReportKind.firstDegree);
    expect(loaded.isComplete, isTrue);
    expect(read.gradeReads, 1);

    await container.read(thuKitGradesProvider.notifier).refresh();
    expect(read.gradeReads, 2);
  });

  test('a registrar session failure maps through the shared code table',
      () async {
    final read = _FakeRegistrarRead();
    read.failureFor = (operation) => operation == 'grades'
        ? const ThuKitFailure(
            service: 'registrar',
            code: 'session_expired',
          )
        : null;
    final container = _containerFor(read);

    Object? thrown;
    try {
      await container.read(thuKitGradesProvider.future);
    } on Object catch (error) {
      thrown = error;
    }
    expect(thrown, isA<ThuKitFailure>());
    expect(registrarFailureMessage(thrown!), '登录会话已过期，请重新登录');
  });

  test('schedule and exams load through the same read surface', () async {
    final read = _FakeRegistrarRead();
    final container = _containerFor(read);

    final schedule = await container.read(
      thuKitSemesterScheduleProvider.future,
    );
    expect(schedule.data.semester, '2026-2027-1');
    expect(schedule.data.events.single.title, '高等数学');
    expect(schedule.data.events.single.startsAtUtc.isUtc, isTrue);

    final exams = await container.read(thuKitExamsProvider.future);
    expect(exams.data.stage, sdk.AcademicStage.graduate);
    expect(exams.data.exams.single.courseName, '矩阵论');
    expect(read.scheduleReads, 1);
    expect(read.examReads, 1);
  });

  test('learn terms load and a school-calendar image passes the selection',
      () async {
    final read = _FakeRegistrarRead();
    final container = _containerFor(read);

    final terms = await container.read(thuKitLearnTermsProvider.future);
    expect(terms.data.current.label, '2026-2027秋');
    expect(terms.data.current.weekCount, 16);
    expect(read.termReads, 1);

    final image = await container
        .read(thuKitLearnTermsProvider.notifier)
        .loadSchoolCalendarImage(
          year: 2026,
          semester: sdk.SchoolCalendarSemester.autumn,
          language: sdk.SchoolCalendarLanguage.chinese,
        );
    expect(image.data.bytes, [1, 2, 3, 4]);
    expect(read.calendarImageCalls.single.year, 2026);
    expect(
      read.calendarImageCalls.single.semester,
      sdk.SchoolCalendarSemester.autumn,
    );
    expect(
      read.calendarImageCalls.single.language,
      sdk.SchoolCalendarLanguage.chinese,
    );
  });

  test('a failed refresh becomes an AsyncError with the mapped message',
      () async {
    final read = _FakeRegistrarRead();
    final container = _containerFor(read);
    await container.read(thuKitGradesProvider.future);

    read.failureFor = (operation) => operation == 'grades'
        ? const ThuKitFailure(
            service: 'registrar',
            code: 'network_unavailable',
          )
        : null;
    await container.read(thuKitGradesProvider.notifier).refresh();

    final value = container.read(thuKitGradesProvider);
    expect(value.hasError, isTrue);
    expect(registrarFailureMessage(value.error!), '网络连接失败，请稍后重试');
  });

  test('ThuKitGradesController forwards selected GradeSource on setSource',
      () async {
    final read = _FakeRegistrarRead();
    final container = _containerFor(read);
    await container.read(thuKitGradesProvider.future);
    expect(read.lastGradeSource, isNull);

    await container
        .read(thuKitGradesProvider.notifier)
        .setSource(sdk.GradeSource.chineseTranscript);
    expect(read.lastGradeSource, sdk.GradeSource.chineseTranscript);

    await container
        .read(thuKitGradesProvider.notifier)
        .setSource(sdk.GradeSource.englishTranscript);
    expect(read.lastGradeSource, sdk.GradeSource.englishTranscript);

    await container
        .read(thuKitGradesProvider.notifier)
        .setSource(sdk.GradeSource.allCourses);
    expect(read.lastGradeSource, sdk.GradeSource.allCourses);
  });
}
