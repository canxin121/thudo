import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:forui/forui.dart';
import 'package:shuimuli/core/core.dart';
import 'package:shuimuli/data/campus_runtime.dart';
import 'package:shuimuli/features/learn_homework/learn_course_homework_dialog.dart';

class _Gateway implements LearnHomeworkRuntimeGateway {
  int listCalls = 0;
  int detailCalls = 0;
  bool listFails = false;
  bool detailFails = false;

  @override
  Future<LearnHomeworkList> loadLearnHomework({
    required String courseId,
  }) async {
    listCalls++;
    if (listFails) {
      throw StateError('网络学堂课程作业数据格式未确认，请稍后重试');
    }
    return LearnHomeworkList(
      courseId: courseId,
      items: const [
        LearnHomework(
          selector: 'synthetic-selector',
          title: '合成作业',
          state: 'pending',
          dueAt: '2026-09-30T15:59:59Z',
          lateDueAt: null,
          submittedAt: null,
          gradedAt: null,
          detailAvailable: true,
        ),
      ],
      generatedAt: '2026-09-24T00:00:00Z',
      source: 'live',
      status: 'ready',
    );
  }

  @override
  Future<LearnHomeworkDetail> loadLearnHomeworkDetail({
    required String selector,
  }) async {
    detailCalls++;
    if (detailFails) {
      throw StateError('网络学堂作业详情数据格式未确认，请稍后重试');
    }
    return LearnHomeworkDetail(
      selector: selector,
      description: '完成习题',
      answerContent: null,
      submittedContent: null,
      attachments: const [
        LearnHomeworkAttachment(
          kind: 'assignment',
          name: '题目.pdf',
          size: '2 MB',
        ),
      ],
      generatedAt: '2026-09-24T00:00:00Z',
      source: 'live',
      status: 'ready',
    );
  }
}

const _course = LearnCourse(
  courseId: 'synthetic-course',
  courseCode: null,
  title: '合成课程',
  instructor: null,
  semester: null,
);

Widget _host(_Gateway gateway) => MaterialApp(
  theme: ShuimuliTheme.light(),
  home: FTheme(
    data: FTheme.neutral.light.desktop,
    platform: .macOS,
    child: Scaffold(
      body: LearnCourseHomeworkDialog(
        course: _course,
        gateway: gateway,
        onSessionExpired: () {},
      ),
    ),
  ),
);

void main() {
  testWidgets('course homework opens its verified detail and returns to list', (
    tester,
  ) async {
    final gateway = _Gateway();
    await tester.pumpWidget(_host(gateway));
    await tester.pumpAndSettle();
    expect(find.text('课程作业 1 项 · 实时读取'), findsOneWidget);
    expect(find.text('合成作业'), findsOneWidget);
    expect(gateway.listCalls, 1);
    await tester.tap(find.text('合成作业'));
    await tester.pumpAndSettle();
    expect(find.text('完成习题'), findsOneWidget);
    expect(find.text('题目.pdf'), findsOneWidget);
    expect(gateway.detailCalls, 1);
    await tester.tap(find.text('返回作业列表'));
    await tester.pumpAndSettle();
    expect(find.text('课程作业 1 项 · 实时读取'), findsOneWidget);
    expect(gateway.listCalls, 1);
  });

  testWidgets('list and detail failures stay visible with explicit retry', (
    tester,
  ) async {
    final gateway = _Gateway()..listFails = true;
    await tester.pumpWidget(_host(gateway));
    await tester.pumpAndSettle();
    expect(find.text('网络学堂课程作业数据格式未确认'), findsOneWidget);
    expect(find.text('本课程暂无作业'), findsNothing);
    gateway.listFails = false;
    await tester.tap(find.text('重试'));
    await tester.pumpAndSettle();
    gateway.detailFails = true;
    await tester.tap(find.text('合成作业'));
    await tester.pumpAndSettle();
    expect(find.text('网络学堂作业详情数据格式未确认'), findsOneWidget);
    gateway.detailFails = false;
    await tester.tap(find.text('重试'));
    await tester.pumpAndSettle();
    expect(find.text('完成习题'), findsOneWidget);
  });

  test('homework bridge rejects a foreign list and forged detail', () {
    const foreign = LearnHomeworkList(
      courseId: 'another-course',
      items: [],
      generatedAt: '2026-09-24T00:00:00Z',
      source: 'live',
      status: 'ready',
    );
    expect(
      () => validateLearnHomeworkList(foreign, courseId: 'synthetic-course'),
      throwsStateError,
    );
    const forged = LearnHomeworkDetail(
      selector: 'another-selector',
      description: '伪造',
      answerContent: null,
      submittedContent: null,
      attachments: [],
      generatedAt: '2026-09-24T00:00:00Z',
      source: 'live',
      status: 'ready',
    );
    expect(
      () => validateLearnHomeworkDetail(forged, selector: 'synthetic-selector'),
      throwsStateError,
    );
  });
}
