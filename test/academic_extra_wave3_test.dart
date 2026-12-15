import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:thudo/core/core.dart';
import 'package:thudo/features/academic_extra/academic_extra_page.dart';
import 'package:thudo/features/campus_life_extra/campus_life_extra_page.dart';
import 'package:thudo/state/thukit_campus_life_extra_controller.dart';
import 'package:thudo/state/thukit_client_provider.dart';
import 'package:thukit/assessment.dart' show AssessmentClient;
import 'package:thukit/classrooms.dart' show ClassroomsClient;
import 'package:thukit/core.dart' show ThuKitClient;
import 'package:thukit/info_portal.dart' show InfoDownloadedFile, InfoPortalClient;

// 1x1 transparent PNG bytes for Image.memory in widget tests.
final Uint8List _kSamplePngBytes = Uint8List.fromList(const <int>[
  0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A,
  0x00, 0x00, 0x00, 0x0D, 0x49, 0x48, 0x44, 0x52,
  0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01,
  0x08, 0x06, 0x00, 0x00, 0x00, 0x1F, 0x15, 0xC4,
  0x89, 0x00, 0x00, 0x00, 0x0A, 0x49, 0x44, 0x41,
  0x54, 0x78, 0x9C, 0x63, 0x00, 0x01, 0x00, 0x00,
  0x05, 0x00, 0x01, 0x0D, 0x0A, 0x2D, 0xB4, 0x00,
  0x00, 0x00, 0x00, 0x49, 0x45, 0x4E, 0x44, 0xAE,
  0x42, 0x60, 0x82,
]);

class _FakeInfoPortalClient implements InfoPortalClient {
  int photoCalls = 0;

  @override
  Future<Map<String, dynamic>> allCompletedGrades() async => {
    'summary_fields': [
      {'label': '已修总学分', 'value': '34.0'},
    ],
    'courses': [
      {
        'semester': '2025-2026-1',
        'course_code': '80240013',
        'course_name': '高等计算机体系结构',
        'credit': 3.0,
        'grade': 'A',
        'grade_point': 4.0,
      },
    ],
  };

  @override
  Future<Map<String, dynamic>> studentStatusInfo() async => {
    'student_id': '2025210001',
    'name': '林清',
    'department': '计算机系',
    'major': '计算机科学与技术',
    'degree_type': '硕士',
    'advisor': '张教授',
    'status': '在籍',
    'fields': [
      {'label': '培养方式', 'value': '全日制'},
    ],
  };

  @override
  Future<InfoDownloadedFile> studentPhotoBytes() async {
    photoCalls++;
    return InfoDownloadedFile(
      filename: 'photo.png',
      contentType: 'image/png',
      bytes: _kSamplePngBytes,
    );
  }

  @override
  Future<Map<String, dynamic>> openOfficeHours() async => {
    'records': [
      {
        'semester': '2025-2026-2',
        'teacher_name': '王老师',
        'department': '计算机系',
        'office_time': '周三 14:00-16:00',
        'location': 'FIT楼 3-102',
        'topic': '科研与选课答疑',
        'status': '开放中',
      },
    ],
  };

  @override
  Future<Map<String, dynamic>> cetTicketInfo() async => {
    'notice': '请携带学生证与准考证入场',
    'fields': [
      {'label': '考点', 'value': '清华大学'},
    ],
    'tickets': [
      {
        'exam_session': '2026年6月',
        'exam_level': '英语六级',
        'ticket_number': '110001261200123',
        'exam_date': '2026-06-13 15:00',
        'exam_room': '六教 6A201',
        'seat_number': '18',
        'status': '正常',
      },
    ],
  };

  @override
  Future<Map<String, dynamic>> majorTrainingPlan() async => {
    'title': '2025级计算机硕士培养方案',
    'metadata': [
      {'label': '最低总学分', 'value': '30'},
    ],
    'sections': [
      {
        'title': '学位基础课',
        'courses': [
          {
            'course_code': '60240013',
            'course_name': '组合数学',
            'credit': 3.0,
            'required': true,
          },
        ],
        'raw_rows': const <List<String>>[],
      },
    ],
  };

  @override
  Future<Map<String, dynamic>> thesisReviewStatus() async => {
    'thesis_title': '面向校园服务的隐私保护同步架构研究',
    'overall_status': '评阅通过',
    'metadata': [
      {'label': '送审批次', 'value': '2026春季第一批'},
    ],
    'reviews': [
      {
        'reviewer_label': '评阅人1',
        'review_type': '双盲评阅',
        'score': '92',
        'conclusion': '同意答辩',
        'sent_date': '2026-04-01',
        'return_date': '2026-04-20',
        'comments': '结构清晰，实验充分。',
      },
    ],
  };

  @override
  Future<Map<String, dynamic>> thesisDefenseInfo() async => {
    'thesis_title': '面向校园服务的隐私保护同步架构研究',
    'english_title': 'Privacy-Preserving Sync Architecture for Campus Services',
    'defense_status': '已安排',
    'defense_date': '2026-05-22 09:30',
    'defense_location': '东主楼 10-310',
    'committee_chair': '李教授',
    'secretary': '周老师',
    'result': '答辩通过',
    'metadata': const <Map<String, dynamic>>[],
    'sections': const <Map<String, dynamic>>[],
  };

  @override
  Future<Map<String, dynamic>> graduationPreApplyStatus() async => {
    'apply_status': '已提交',
    'expected_graduation_date': '2026-06-30',
    'degree_type': '工学硕士',
    'verified': true,
    'fields': const <Map<String, dynamic>>[],
    'checks': [
      {
        'item': '学分核对',
        'status': '通过',
        'detail': '已满足最低学分要求',
      },
    ],
  };

  @override
  Future<Map<String, dynamic>> graduationClearanceStatus() async => {
    'student_info': [
      {'label': '学号', 'value': '2025210001'},
    ],
    'completed_count': 1,
    'total_count': 2,
    'steps': [
      {
        'step_name': '图书馆还书',
        'department': '图书馆',
        'status': '已办理',
        'completed': true,
        'handled_at': '2026-06-18',
        'location_or_note': '北馆一层总服务台',
      },
      {
        'step_name': '宿舍退宿',
        'department': '学生社区中心',
        'status': '待办理',
        'completed': false,
        'location_or_note': '紫荆公寓楼长室',
      },
    ],
  };

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeClassroomsClient implements ClassroomsClient {
  @override
  Future<Map<String, dynamic>> myApplications() async => {
    'applications': [
      {
        'application_id': 'APP-101',
        'building': '第六教学楼',
        'classroom': '6A301',
        'date': '2026-12-18',
        'time_slot': '19:00-21:00',
        'purpose': '学术讨论班',
        'applicant': '林清',
        'status': '审核通过',
        'applied_at': '2026-12-14 10:00',
        'remarks': '请保持教室整洁',
      },
    ],
  };

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeAssessmentClient implements AssessmentClient {
  @override
  Future<Map<String, dynamic>> historyEvaluations() async => {
    'items': [
      {
        'semester': '2025-2026-1',
        'course_code': '80240013',
        'course_sequence': '0',
        'course_name': '高等计算机体系结构',
        'teacher': '陈教授',
        'evaluation_type': '期末评教',
        'status': '已完成',
        'evaluated_at': '2026-01-08 16:30',
        'score': '98',
      },
    ],
  };

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeThuKitClient implements ThuKitClient {
  _FakeThuKitClient({
    required this.infoPortal,
    required this.classrooms,
    required this.assessment,
  });

  @override
  final _FakeInfoPortalClient infoPortal;

  @override
  final _FakeClassroomsClient classrooms;

  @override
  final _FakeAssessmentClient assessment;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  group('Wave 3 ThuKitClient provider wiring', () {
    test(
      'wires all 10 ZHJW/BYLX infoPortal providers plus classrooms and assessment providers',
      () async {
        final fakeInfo = _FakeInfoPortalClient();
        final fakeClient = _FakeThuKitClient(
          infoPortal: fakeInfo,
          classrooms: _FakeClassroomsClient(),
          assessment: _FakeAssessmentClient(),
        );
        final container = ProviderContainer(
          overrides: [thuKitClientProvider.overrideWith((ref) async => fakeClient)],
        );
        addTearDown(container.dispose);

        final grades = await container.read(
          zhjwAllCompletedGradesProvider.future,
        );
        expect((grades['courses'] as List).length, 1);

        final status = await container.read(
          zhjwStudentStatusInfoProvider.future,
        );
        expect(status['student_id'], '2025210001');

        final photo = await container.read(
          zhjwStudentPhotoBytesProvider.future,
        );
        expect(photo.bytes, isNotEmpty);
        expect(fakeInfo.photoCalls, 1);

        final officeHours = await container.read(
          zhjwOpenOfficeHoursProvider.future,
        );
        expect((officeHours['records'] as List).length, 1);

        final cet = await container.read(zhjwCetTicketInfoProvider.future);
        expect((cet['tickets'] as List).length, 1);

        final plan = await container.read(zhjwMajorTrainingPlanProvider.future);
        expect(plan['title'], '2025级计算机硕士培养方案');

        final review = await container.read(
          zhjwThesisReviewStatusProvider.future,
        );
        expect(review['overall_status'], '评阅通过');

        final defense = await container.read(
          zhjwThesisDefenseInfoProvider.future,
        );
        expect(defense['defense_location'], '东主楼 10-310');

        final preApply = await container.read(
          zhjwGraduationPreApplyStatusProvider.future,
        );
        expect(preApply['verified'], isTrue);

        final clearance = await container.read(
          zhjwGraduationClearanceStatusProvider.future,
        );
        expect(clearance['completed_count'], 1);
        expect(clearance['total_count'], 2);

        final classroomApps = await container.read(
          classroomMyApplicationsProvider.future,
        );
        expect((classroomApps['applications'] as List).length, 1);

        final historyEvals = await container.read(
          assessmentHistoryEvaluationsProvider.future,
        );
        expect((historyEvals['items'] as List).length, 1);
      },
    );
  });

  group('AcademicExtraPage Wave 3 UI', () {
    testWidgets(
      'renders 学籍与教务 cards and loads student photo strictly on demand',
      (tester) async {
        final fakeInfo = _FakeInfoPortalClient();
        final fakeClient = _FakeThuKitClient(
          infoPortal: fakeInfo,
          classrooms: _FakeClassroomsClient(),
          assessment: _FakeAssessmentClient(),
        );

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              thuKitClientProvider.overrideWith((ref) async => fakeClient),
            ],
            child: MaterialApp(
              theme: ThudoTheme.light(),
              home: const AcademicExtraPage(initialTabIndex: 4),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('全部已修成绩'), findsOneWidget);
        expect(find.text('学籍基本信息'), findsOneWidget);
        expect(find.text('学籍证件照'), findsOneWidget);
        expect(find.text('教师开放交流时间'), findsOneWidget);
        expect(find.text('四六级准考证'), findsOneWidget);
        expect(find.text('本专业培养方案'), findsOneWidget);

        // Expand 全部已修成绩
        await tester.tap(
          find.byKey(const ValueKey('zhjw-card-all-completed-grades')),
        );
        await tester.pumpAndSettle();
        expect(find.text('高等计算机体系结构'), findsOneWidget);
        expect(find.text('A'), findsOneWidget);

        // Expand 学籍基本信息
        await tester.tap(
          find.byKey(const ValueKey('zhjw-card-student-status-info')),
        );
        await tester.pumpAndSettle();
        expect(find.textContaining('2025210001'), findsOneWidget);

        // Expand 学籍证件照 — must NOT fetch photo until button tapped
        await tester.tap(find.byKey(const ValueKey('zhjw-card-student-photo')));
        await tester.pumpAndSettle();
        expect(fakeInfo.photoCalls, 0);
        expect(find.byKey(const ValueKey('zhjw-photo-load-button')), findsOneWidget);
        expect(find.byKey(const ValueKey('zhjw-photo-image')), findsNothing);

        await tester.ensureVisible(
          find.byKey(const ValueKey('zhjw-photo-load-button')),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('zhjw-photo-load-button')));
        await tester.pumpAndSettle();
        expect(fakeInfo.photoCalls, 1);
        expect(find.byKey(const ValueKey('zhjw-photo-image')), findsOneWidget);

        await tester.ensureVisible(
          find.byKey(const ValueKey('zhjw-photo-hide-button')),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('zhjw-photo-hide-button')));
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('zhjw-photo-image')), findsNothing);

        // Scroll and expand remaining cards on 学籍与教务
        final listScrollable = find.descendant(
          of: find.byKey(const ValueKey('zhjw-academic-services-list')),
          matching: find.byType(Scrollable),
        );
        await tester.scrollUntilVisible(
          find.byKey(const ValueKey('zhjw-card-open-office-hours')),
          200,
          scrollable: listScrollable,
        );
        await tester.tap(
          find.byKey(const ValueKey('zhjw-card-open-office-hours')),
        );
        await tester.pumpAndSettle();
        expect(find.textContaining('王老师'), findsOneWidget);

        await tester.scrollUntilVisible(
          find.byKey(const ValueKey('zhjw-card-cet-ticket-info')),
          200,
          scrollable: listScrollable,
        );
        await tester.tap(
          find.byKey(const ValueKey('zhjw-card-cet-ticket-info')),
        );
        await tester.pumpAndSettle();
        expect(find.textContaining('110001261200123'), findsOneWidget);

        await tester.scrollUntilVisible(
          find.byKey(const ValueKey('zhjw-card-major-training-plan')),
          200,
          scrollable: listScrollable,
        );
        await tester.ensureVisible(
          find.byKey(const ValueKey('zhjw-card-major-training-plan')),
        );
        await tester.pumpAndSettle();
        await tester.tap(
          find.byKey(const ValueKey('zhjw-card-major-training-plan')),
        );
        await tester.pumpAndSettle();
        await tester.scrollUntilVisible(
          find.text('2025级计算机硕士培养方案'),
          200,
          scrollable: listScrollable,
        );
        expect(find.text('2025级计算机硕士培养方案'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets('renders 论文与毕业 tab with all 4 expandable cards', (
      tester,
    ) async {
      final fakeClient = _FakeThuKitClient(
        infoPortal: _FakeInfoPortalClient(),
        classrooms: _FakeClassroomsClient(),
        assessment: _FakeAssessmentClient(),
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            thuKitClientProvider.overrideWith((ref) async => fakeClient),
          ],
          child: MaterialApp(
            theme: ThudoTheme.light(),
            home: const AcademicExtraPage(initialTabIndex: 5),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(
        find.byKey(const ValueKey('zhjw-card-thesis-review-status')),
      );
      await tester.pumpAndSettle();
      expect(find.text('评阅通过'), findsOneWidget);
      expect(find.text('同意答辩'), findsOneWidget);

      await tester.tap(
        find.byKey(const ValueKey('zhjw-card-thesis-defense-info')),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('东主楼 10-310'), findsOneWidget);

      final thesisScrollable = find.descendant(
        of: find.byKey(const ValueKey('zhjw-thesis-graduation-list')),
        matching: find.byType(Scrollable),
      );
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('zhjw-card-graduation-pre-apply')),
        200,
        scrollable: thesisScrollable,
      );
      await tester.tap(
        find.byKey(const ValueKey('zhjw-card-graduation-pre-apply')),
      );
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('学分核对'),
        200,
        scrollable: thesisScrollable,
      );
      expect(find.text('学分核对'), findsOneWidget);

      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('zhjw-card-graduation-clearance')),
        200,
        scrollable: thesisScrollable,
      );
      await tester.tap(
        find.byKey(const ValueKey('zhjw-card-graduation-clearance')),
      );
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.textContaining('图书馆还书'),
        200,
        scrollable: thesisScrollable,
      );
      expect(find.text('已完成 1 / 2 项'), findsOneWidget);
      expect(find.textContaining('图书馆还书'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('CampusLifeExtraPage Wave 3 UI', () {
    testWidgets('renders 教室借用 tab with myApplications data', (tester) async {
      final fakeClient = _FakeThuKitClient(
        infoPortal: _FakeInfoPortalClient(),
        classrooms: _FakeClassroomsClient(),
        assessment: _FakeAssessmentClient(),
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            thuKitClientProvider.overrideWith((ref) async => fakeClient),
          ],
          child: MaterialApp(
            theme: ThudoTheme.light(),
            home: const CampusLifeExtraPage(initialTabIndex: 3),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('我的教室借用申请'), findsOneWidget);
      expect(find.text('第六教学楼 · 6A301'), findsOneWidget);
      expect(find.text('审核通过'), findsOneWidget);
      expect(find.text('申请用途：学术讨论班'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('renders 历史评教 tab with historyEvaluations data', (
      tester,
    ) async {
      final fakeClient = _FakeThuKitClient(
        infoPortal: _FakeInfoPortalClient(),
        classrooms: _FakeClassroomsClient(),
        assessment: _FakeAssessmentClient(),
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            thuKitClientProvider.overrideWith((ref) async => fakeClient),
          ],
          child: MaterialApp(
            theme: ThudoTheme.light(),
            home: const CampusLifeExtraPage(initialTabIndex: 4),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('历史评教记录'), findsOneWidget);
      expect(find.text('高等计算机体系结构'), findsOneWidget);
      expect(find.text('评分 98'), findsOneWidget);
      expect(find.text('已完成'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
