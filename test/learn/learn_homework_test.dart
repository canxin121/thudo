import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:thukit/learn.dart' as sdk;
import 'package:thukit/read.dart' as provenance;

import 'package:thudo/core/core.dart';
import 'package:thudo/data/thukit_learn_read.dart';
import 'package:thudo/features/learn_homework/learn_course_homework_dialog.dart';
import 'package:thudo/state/thukit_learn_controller.dart';

class _FakeCourseRef implements sdk.LearnCourseReference {
  const _FakeCourseRef(this.id);
  final String id;
}

class _FakeHomeworkRef implements sdk.LearnHomeworkReference {
  const _FakeHomeworkRef(this.id);
  final String id;
}

provenance.ReadMetadata _meta() => provenance.ReadMetadata(
  source: provenance.ReadSource.live,
  freshness: provenance.CacheFreshness.fresh,
  observedAt: DateTime.utc(2026, 9, 24),
  coverage: provenance.ReadCoverage.complete,
);

const _courseRef = _FakeCourseRef('synthetic-course');
const _hwDefaultRef = _FakeHomeworkRef('synthetic-selector');
const _hwNumericRef = _FakeHomeworkRef('hw-graded-numeric');
const _hwLevelRef = _FakeHomeworkRef('hw-graded-level');

const _course = sdk.LearnCourse(
  reference: _courseRef,
  title: '合成课程',
);

class _FakeLearnRead implements ThuKitLearnRead {
  _FakeLearnRead({this.items, this.detailByRef = const {}});

  final List<sdk.LearnHomework>? items;
  final Map<sdk.LearnHomeworkReference, sdk.LearnHomeworkDetail> detailByRef;
  int listCalls = 0;
  int detailCalls = 0;
  bool listFails = false;
  bool detailFails = false;

  @override
  Future<provenance.ReadResult<sdk.LearnCourseCatalog>> courses({
    provenance.ReadPolicy policy = provenance.ReadPolicy.preferFreshCache,
  }) async =>
      provenance.ReadResult(
        data: sdk.LearnCourseCatalog(
          semester: '2026-2027-1',
          courses: const [_course],
        ),
        metadata: _meta(),
      );

  @override
  Future<provenance.ReadResult<sdk.LearnHomeworkList>> homework(
    sdk.LearnCourseReference course,
  ) async {
    listCalls++;
    if (listFails) {
      throw StateError('网络学堂课程作业数据格式未确认，请稍后重试');
    }
    return provenance.ReadResult(
      data: sdk.LearnHomeworkList(
        items:
            items ??
            [
              sdk.LearnHomework(
                reference: _hwDefaultRef,
                title: '合成作业',
                state: sdk.LearnHomeworkState.pending,
                dueAt: DateTime.utc(2026, 9, 30, 15, 59, 59),
                detailAvailable: true,
              ),
            ],
      ),
      metadata: _meta(),
    );
  }

  @override
  Future<provenance.ReadResult<sdk.LearnHomeworkDetail>> homeworkDetail(
    sdk.LearnHomeworkReference homework,
  ) async {
    detailCalls++;
    if (detailFails) {
      throw StateError('网络学堂作业详情数据格式未确认，请稍后重试');
    }
    final custom = detailByRef[homework];
    if (custom != null) {
      return provenance.ReadResult(data: custom, metadata: _meta());
    }
    return provenance.ReadResult(
      data: sdk.LearnHomeworkDetail(
        description: '完成习题',
        attachments: const [
          sdk.LearnHomeworkAttachment(
            kind: sdk.LearnHomeworkAttachmentKind.assignment,
            name: '题目.pdf',
            size: '2 MB',
          ),
        ],
      ),
      metadata: _meta(),
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError(invocation.memberName.toString());
}

Widget _host(_FakeLearnRead read) => ProviderScope(
  overrides: [thuKitLearnReadProvider.overrideWith((ref) async => read)],
  child: MaterialApp(
    theme: ThudoTheme.light(),
    home: FTheme(
      data: FTheme.neutral.light.desktop,
      platform: .macOS,
      child: Scaffold(
        body: LearnCourseHomeworkDialog(
          course: _course,
          onSessionExpired: () {},
        ),
      ),
    ),
  ),
);

void main() {
  testWidgets('course homework opens its verified detail and returns to list', (
    tester,
  ) async {
    final read = _FakeLearnRead();
    await tester.pumpWidget(_host(read));
    await tester.pumpAndSettle();
    expect(find.text('课程作业 1 项 · 实时读取'), findsOneWidget);
    expect(find.text('合成作业'), findsOneWidget);
    expect(read.listCalls, 1);
    await tester.tap(find.text('合成作业'));
    await tester.pumpAndSettle();
    expect(find.text('完成习题'), findsOneWidget);
    expect(find.text('题目.pdf'), findsOneWidget);
    expect(read.detailCalls, 1);
    await tester.tap(find.text('返回作业列表'));
    await tester.pumpAndSettle();
    expect(find.text('课程作业 1 项 · 实时读取'), findsOneWidget);
    expect(read.listCalls, 1);
  });

  testWidgets('list and detail failures stay visible with explicit retry', (
    tester,
  ) async {
    final read = _FakeLearnRead()..listFails = true;
    await tester.pumpWidget(_host(read));
    await tester.pumpAndSettle();
    expect(find.text('网络学堂课程作业数据格式未确认'), findsOneWidget);
    expect(find.text('本课程暂无作业'), findsNothing);
    read.listFails = false;
    await tester.tap(find.text('重试'));
    await tester.pumpAndSettle();
    read.detailFails = true;
    await tester.tap(find.text('合成作业'));
    await tester.pumpAndSettle();
    expect(find.text('网络学堂作业详情数据格式未确认'), findsOneWidget);
    read.detailFails = false;
    await tester.tap(find.text('重试'));
    await tester.pumpAndSettle();
    expect(find.text('完成习题'), findsOneWidget);
  });

  testWidgets(
    'graded homework displays score directly on each list item and detail',
    (tester) async {
      final read = _FakeLearnRead(
        items: [
          sdk.LearnHomework(
            reference: _hwNumericRef,
            title: '第一次实验报告',
            state: sdk.LearnHomeworkState.graded,
            dueAt: DateTime.utc(2026, 9, 20, 15, 59, 59),
            submittedAt: DateTime.utc(2026, 9, 19, 10),
            gradedAt: DateTime.utc(2026, 9, 22, 8, 30),
            detailAvailable: true,
            grade: 95.0,
            gradeDisplay: '95',
            graderName: '王老师',
            gradeContent: '推导严谨，图表清晰。',
          ),
          sdk.LearnHomework(
            reference: _hwLevelRef,
            title: '课程阅读笔记',
            state: sdk.LearnHomeworkState.graded,
            dueAt: DateTime.utc(2026, 9, 21, 15, 59, 59),
            submittedAt: DateTime.utc(2026, 9, 21, 18),
            gradedAt: DateTime.utc(2026, 9, 23, 9),
            detailAvailable: true,
            gradeLevel: '已阅',
            gradeDisplay: '已阅',
            graderName: '李助教',
            isLateSubmission: true,
          ),
        ],
        detailByRef: {
          _hwNumericRef: sdk.LearnHomeworkDetail(
            description: '完成实验并撰写报告',
            submittedContent: '已提交 PDF 报告',
            attachments: const [],
            grade: 95.0,
            gradeDisplay: '95',
            graderName: '王老师',
            gradeContent: '推导严谨，图表清晰。',
            gradedAt: DateTime.utc(2026, 9, 22, 8, 30),
          ),
        },
      );

      await tester.pumpWidget(_host(read));
      await tester.pumpAndSettle();

      expect(
        find.text('课程作业 2 项 · 已评分 1 项 · 均分 95 · 实时读取'),
        findsOneWidget,
      );
      expect(find.text('95 分'), findsOneWidget);
      expect(find.text('已阅'), findsOneWidget);
      expect(find.text('补交'), findsOneWidget);

      await tester.tap(find.text('第一次实验报告'));
      await tester.pumpAndSettle();

      expect(find.text('批阅与成绩'), findsOneWidget);
      expect(find.text('批阅人：王老师'), findsOneWidget);
      expect(find.text('推导严谨，图表清晰。'), findsOneWidget);
    },
  );
}
