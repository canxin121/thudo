import 'package:flutter/services.dart';
import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:thudo/app.dart';
import 'package:thudo/data/campus_runtime.dart';
import 'package:thudo/features/learn_files/learn_course_files_dialog.dart';
import 'package:thudo/features/learn_homework/learn_course_homework_dialog.dart';
import 'package:thudo/features/learn_discussions/learn_course_discussions_dialog.dart';
import 'package:thudo/features/services/widgets/service_card.dart';
import 'package:thudo/state/campus_auth_controller.dart';

import '../functional_pages/functional_pages_test.dart' show FixtureGateway;
import '../support/inspection_rendering.dart';

class _Courses extends FixtureGateway
    implements
        LearnFilesRuntimeGateway,
        LearnHomeworkRuntimeGateway,
        LearnDiscussionsRuntimeGateway {
  _Courses() : super('learn');
  final selected = <String, String>{};

  @override
  Future<List<LearnCourse>> loadLearnCourses() async {
    hit('courses');
    return const [
      LearnCourse(
        courseId: 'fixture-c1',
        title: '工程硕士数学',
        instructor: '教师甲',
        courseCode: '11111111',
        semester: '2026-2027-1',
      ),
      LearnCourse(
        courseId: 'fixture-c2',
        title: '中国式现代化的理论与实践',
        instructor: '教师乙',
        courseCode: '22222222',
        semester: '2026-2027-1',
      ),
      LearnCourse(
        courseId: 'fixture-c3',
        title: '文献检索与论文写作',
        instructor: '教师丙',
        courseCode: '33333333',
        semester: '2026-2027-1',
      ),
    ];
  }

  @override
  Future<LearnFileList> loadLearnFiles({required String courseId}) async {
    hit('files');
    selected['files'] = courseId;
    return LearnFileList(
      courseId: courseId,
      files: const [],
      complete: true,
      generatedAt: '2026-10-04T00:00:00Z',
      source: 'live',
      status: 'ready',
    );
  }

  @override
  Future<LearnHomeworkList> loadLearnHomework({
    required String courseId,
  }) async {
    hit('homework');
    selected['homework'] = courseId;
    return LearnHomeworkList(
      courseId: courseId,
      items: const [],
      generatedAt: '2026-10-04T00:00:00Z',
      source: 'live',
      status: 'ready',
    );
  }

  @override
  Future<LearnDiscussionList> loadLearnDiscussions({
    required String courseId,
  }) async {
    hit('discussions');
    selected['discussions'] = courseId;
    return LearnDiscussionList(
      courseId: courseId,
      items: const [],
      complete: true,
      generatedAt: '2026-10-04T00:00:00Z',
      source: 'live',
      status: 'ready',
    );
  }
}

Future<void> _open(
  WidgetTester tester,
  _Courses gateway,
  GlobalKey capture,
) async {

  await tester.binding.setSurfaceSize(const Size(790, 1000));
  await tester.pumpWidget(
    ProviderScope(
      overrides: [campusRuntimeProvider.overrideWith((ref) async => gateway)],
      child: RepaintBoundary(key: capture, child: const ThudoApp()),
    ),
  );
  await tester.pumpAndSettle();
  final card = find.byWidgetPredicate(
    (widget) => widget is ServiceCard && widget.service.id == 'learn',
  );
  if (card.evaluate().isEmpty) {
    await tester.tap(find.text('全部服务'));
    await tester.pumpAndSettle();
  }
  await tester.ensureVisible(card);
  await tester.tap(card);
  await tester.pumpAndSettle();
}

void main() {
  const widgetsChannel = MethodChannel('widgets_kit/updates');

  setUpAll(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(widgetsChannel, (_) async => null);
  });

  tearDownAll(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(widgetsChannel, null);
  });
  testWidgets(
    'course cards fit their content and omit the inner navigation at all window widths',
    (tester) async {
      addTearDown(() => tester.binding.setSurfaceSize(null));
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
      await loadInspectionFonts(tester);
      final gateway = _Courses();
      final capture = GlobalKey();
      await _open(tester, gateway, capture);
      final reads = gateway.calls['courses'];
      for (final width in [1280.0, 790.0, 390.0, 320.0]) {
        for (final dark in [false, true]) {
          for (final scale in [1.0, if (width >= 390) 1.4]) {
            tester.platformDispatcher.platformBrightnessTestValue = dark
                ? Brightness.dark
                : Brightness.light;
            tester.platformDispatcher.textScaleFactorTestValue = scale;
            await tester.binding.setSurfaceSize(Size(width, 1000));
            await tester.pumpAndSettle();
            expect(
              find.byKey(const ValueKey('workspace-tab-read_courses')),
              findsNothing,
            );
            expect(find.textContaining('点击课程查看公告'), findsNothing);
            if (width >= 920) {
              expect(
                find.byKey(const ValueKey('course-master-fixture-c1')),
                findsOneWidget,
              );
              expect(
                find.byKey(const ValueKey('course-master-fixture-c2')),
                findsOneWidget,
              );
              expect(
                find.byKey(const ValueKey('course-detail-tab-homework')),
                findsOneWidget,
              );
            } else {
              final first = tester.getRect(
                find.byKey(const ValueKey('course-card-fixture-c1')),
              );
              final second = tester.getRect(
                find.byKey(const ValueKey('course-card-fixture-c2')),
              );
              expect(first.width, closeTo(second.width, 0.01));
              expect(first.height, closeTo(second.height, 0.01));
              expect(first.height, lessThan(scale == 1 ? 210 : 330));
              final title = tester.getRect(find.text('工程硕士数学'));
              final instructor = tester.getRect(find.text('教师甲'));
              expect(instructor.top - title.bottom, lessThan(20));
            }
            expect(gateway.calls['courses'], reads);
            expect(
              tester.takeException(),
              isNull,
              reason: '$width dark=$dark scale=$scale',
            );
            if ((width == 790 || width == 390) && scale == 1) {
              await captureInspection(
                tester,
                capture,
                'compact-courses-${width.toInt()}-${dark ? 'dark' : 'light'}',
              );
            }
          }
        }
      }
    },
  );

  testWidgets(
    'compact course actions preserve the course id and other views remain in the menu',
    (tester) async {
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final gateway = _Courses();
      await _open(tester, gateway, GlobalKey());
      for (final action in [
        ('资料', 'files', LearnCourseFilesDialog),
        ('作业', 'homework', LearnCourseHomeworkDialog),
        ('讨论', 'discussions', LearnCourseDiscussionsDialog),
      ]) {
        final card = find.byKey(const ValueKey('course-card-fixture-c1'));
        await tester.tap(
          find.descendant(
            of: card,
            matching: find.widgetWithText(FButton, action.$1),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.byType(action.$3), findsOneWidget);
        expect(gateway.calls[action.$2], 1);
        expect(gateway.selected[action.$2], 'fixture-c1');
        expect(tester.takeException(), isNull);
        await tester.tap(find.byType(FHeaderAction).first);
        await tester.pumpAndSettle();
      }
      expect(gateway.calls['semester-schedule'], isNull);
      expect(
        find.byKey(const ValueKey('workspace-tab-read_schedule')),
        findsNothing,
      );
      expect(find.text('学校校历'), findsNothing);
      expect(find.text('学期时间线'), findsNothing);
      await tester.tap(find.byType(FHeaderAction).first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('课表').first);
      await tester.pumpAndSettle();
      expect(gateway.calls['semester-schedule'], 1);
      expect(find.byKey(const ValueKey('schedule-week-strip')), findsOneWidget);
      expect(gateway.calls['connect'], isNull);
      expect(tester.takeException(), isNull);
    },
  );
}
