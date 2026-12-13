import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:thudo/core/core.dart';
import 'package:thudo/data/campus_runtime.dart';
import 'package:thudo/features/schedule/semester_schedule_page.dart';
import 'package:thudo/src/rust/api/campus.dart' as campus_api;

class _FakeScheduleGateway implements SemesterScheduleRuntimeGateway {
  _FakeScheduleGateway(this.dto);

  final campus_api.CampusSemesterScheduleDto dto;

  @override
  Future<campus_api.CampusSemesterScheduleDto> loadSemesterSchedule() async =>
      dto;
}

void main() {
  group('Deterministic course colors and exam metadata', () {
    test('same course always maps to the exact same color regardless of event id', () {
      final c1 = courseAccentColor(title: '工程硕士数学', courseId: '60420013');
      final c2 = courseAccentColor(title: '工程硕士数学', courseId: '60420013');
      final c3 = courseAccentColor(title: '工程硕士数学');
      final c4 = courseAccentColor(title: '工程硕士数学（单周）');
      expect(c1, equals(c2));
      expect(c3, equals(c4));
    });

    test('exam detection catches explicit exam kind and exam titles', () {
      expect(isExamScheduleEvent(kind: 'exam', title: '工程硕士数学'), isTrue);
      expect(
        isExamScheduleEvent(kind: 'course', title: '工程硕士数学期末考试'),
        isTrue,
      );
      expect(
        isExamScheduleEvent(kind: 'event', title: 'Algorithms Final Exam'),
        isTrue,
      );
      expect(isExamScheduleEvent(kind: 'course', title: '工程硕士数学'), isFalse);
    });

    test('parseScheduleDetailInfo extracts room, seat, instructor, and notes', () {
      final info = parseScheduleDetailInfo(
        location: '六教6C300',
        description: '教师：张老师\n座位号：A18\n闭卷考试，请带学生证',
      );
      expect(info.room, '六教6C300');
      expect(info.seat, 'A18');
      expect(info.instructor, '张老师');
      expect(info.notes, ['闭卷考试，请带学生证']);
    });

    test('extractCourseTitleFromTodoDescription strips prefix', () {
      expect(
        extractCourseTitleFromTodoDescription('课程：工程硕士数学'),
        '工程硕士数学',
      );
      expect(extractCourseTitleFromTodoDescription(null), isNull);
    });
  });

  group('Tab history and mouse/keyboard navigation', () {
    test('AppTabHistoryController tracks back and forward stacks', () {
      final history = AppTabHistoryController();
      history.recordNavigation(from: 0, to: 1);
      history.recordNavigation(from: 1, to: 2);
      expect(history.canGoBack, isTrue);
      expect(history.canGoForward, isFalse);

      expect(history.popBack(2), 1);
      expect(history.canGoForward, isTrue);
      expect(history.popBack(1), 0);
      expect(history.canGoBack, isFalse);

      expect(history.popForward(0), 1);
      // Branching clears forward history
      history.recordNavigation(from: 1, to: 3);
      expect(history.canGoForward, isFalse);
      expect(history.popBack(3), 1);
    });

    testWidgets('AppInputNavigationScope handles mouse back/forward and Escape', (
      tester,
    ) async {
      final navKey = GlobalKey<NavigatorState>();
      var currentTab = 0;
      final history = AppTabHistoryController();

      void selectTab(int index, {bool record = true}) {
        if (record) history.recordNavigation(from: currentTab, to: index);
        currentTab = index;
      }

      AppNavigationBus.instance.registerShell(
        selectTab: (i) => selectTab(i),
        goBackTab: () {
          final prev = history.popBack(currentTab);
          if (prev == null) return false;
          selectTab(prev, record: false);
          return true;
        },
        goForwardTab: () {
          final next = history.popForward(currentTab);
          if (next == null) return false;
          selectTab(next, record: false);
          return true;
        },
      );
      addTearDown(
        () => AppNavigationBus.instance.unregisterShell(
          selectTab: (i) => selectTab(i),
        ),
      );

      await tester.pumpWidget(
        MaterialApp(
          navigatorKey: navKey,
          builder: (context, child) => AppInputNavigationScope(
            navigatorKey: navKey,
            child: child!,
          ),
          home: const Scaffold(body: Center(child: Text('Home'))),
        ),
      );

      selectTab(2);
      expect(currentTab, 2);

      // Mouse back button navigates back to tab 0
      tester.binding.handlePointerEvent(
        const PointerDownEvent(
          pointer: 1,
          kind: PointerDeviceKind.mouse,
          buttons: kBackMouseButton,
          position: Offset(100, 100),
        ),
      );
      tester.binding.handlePointerEvent(
        const PointerUpEvent(
          pointer: 1,
          kind: PointerDeviceKind.mouse,
          position: Offset(100, 100),
        ),
      );
      await tester.pump();
      expect(currentTab, 0);

      // Mouse forward button navigates forward to tab 2
      tester.binding.handlePointerEvent(
        const PointerDownEvent(
          pointer: 2,
          kind: PointerDeviceKind.mouse,
          buttons: kForwardMouseButton,
          position: Offset(100, 100),
        ),
      );
      tester.binding.handlePointerEvent(
        const PointerUpEvent(
          pointer: 2,
          kind: PointerDeviceKind.mouse,
          position: Offset(100, 100),
        ),
      );
      await tester.pump();
      expect(currentTab, 2);

      // Open a dialog, press Escape to dismiss it
      showDialog<void>(
        context: navKey.currentContext!,
        builder: (_) => const AlertDialog(title: Text('TestDialog')),
      );
      await tester.pumpAndSettle();
      expect(find.text('TestDialog'), findsOneWidget);

      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.text('TestDialog'), findsNothing);
    });
  });

  group('SemesterSchedulePage exam distinction, centered dialog, and linkage', () {
    testWidgets(
      'shows centered dialog with Learn actions for course and exam details with room/seat',
      (tester) async {
        addTearDown(() => tester.binding.setSurfaceSize(null));
        await tester.binding.setSurfaceSize(const Size(1200, 900));

        final learnCalls = <(String, String)>[];
        var examOpened = false;

        final gateway = _FakeScheduleGateway(
          campus_api.CampusSemesterScheduleDto(
            semester: '2026-2027-1',
            stage: 'graduate',
            firstDay: '2026-10-12',
            lastDay: '2026-10-25',
            weekCount: 2,
            currentWeek: 1,
            generatedAt: '2026-10-12T00:00:00Z',
            source: 'live',
            status: 'ready',
            events: [
              campus_api.CampusScheduleDto(
                id: 'course-mon',
                title: '工程硕士数学',
                kind: 'course',
                startsAt: '2026-10-12T08:00:00+08:00',
                endsAt: '2026-10-12T09:35:00+08:00',
                allDay: false,
                location: '六教6A201',
                courseId: '60420013',
                description: '教师：王老师',
              ),
              campus_api.CampusScheduleDto(
                id: 'exam-wed',
                title: '工程硕士数学期末考试',
                kind: 'exam',
                startsAt: '2026-10-14T08:00:00+08:00',
                endsAt: '2026-10-14T10:00:00+08:00',
                allDay: false,
                location: '六教6C300',
                courseId: '60420013',
                description: '座位号：A18\n闭卷考试',
              ),
            ],
          ),
        );

        await tester.pumpWidget(
          MaterialApp(
            theme: ThudoTheme.light(),
            home: Scaffold(
              body: SemesterSchedulePage(
                gateway: gateway,
                onOpenLearnCourse: (event, section) {
                  learnCalls.add((event.title, section));
                },
                onOpenExams: () => examOpened = true,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Course and exam titles render on the board
        expect(find.text('工程硕士数学'), findsOneWidget);
        expect(find.text('工程硕士数学期末考试'), findsOneWidget);
        // Exam badge renders directly on the board
        expect(find.text('考试'), findsOneWidget);

        // Tap course block -> centered Dialog (not BottomSheet) with Learn linkage
        await tester.tap(find.text('工程硕士数学').first);
        await tester.pumpAndSettle();
        expect(find.byType(Dialog), findsOneWidget);
        expect(find.text('网络学堂公告'), findsOneWidget);
        expect(find.text('课程作业'), findsOneWidget);
        expect(find.text('课程课件'), findsOneWidget);

        await tester.tap(find.text('课程作业'));
        await tester.pumpAndSettle();
        expect(learnCalls, [('工程硕士数学', 'homework')]);

        // Tap exam block -> centered Dialog with room, seat, and exam action
        await tester.tap(find.text('工程硕士数学期末考试').first);
        await tester.pumpAndSettle();
        expect(find.byType(Dialog), findsOneWidget);
        expect(find.text('考场：六教6C300'), findsOneWidget);
        expect(find.text('座位号：A18'), findsOneWidget);
        expect(find.text('教务考试安排'), findsOneWidget);

        await tester.tap(find.text('教务考试安排'));
        await tester.pumpAndSettle();
        expect(examOpened, isTrue);
      },
    );
  });
}
