import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:thudo/core/core.dart';
import 'package:thudo/data/campus_runtime.dart';
import 'package:thudo/features/learn_discussions/learn_course_discussions_dialog.dart';
import 'package:thudo/src/rust/api/runtime.dart' as runtime_api;

class _FakeSafeDiscussionsGateway
    implements LearnDiscussionsRuntimeGateway, SafeCampusActionsRuntimeGateway {
  int loadCalls = 0;
  String? createdTitle;
  String? createdContent;
  String? repliedTopicId;
  String? repliedContent;

  @override
  Future<LearnDiscussionList> loadLearnDiscussions({
    required String courseId,
  }) async {
    loadCalls++;
    return LearnDiscussionList(
      courseId: courseId,
      items: const [
        LearnDiscussion(
          selector: 'topic_01',
          title: '期末复习范围答疑',
          publisherName: '助教',
          publishedAt: '2026-12-12T10:00:00+08:00',
          replyCount: 3,
        ),
      ],
      complete: true,
      source: 'live',
      status: 'ready',
      generatedAt: '2026-12-13T10:00:00+08:00',
    );
  }

  @override
  Future<runtime_api.LearnWriteResultDto> createLearnDiscussionPost({
    required String courseId,
    required String title,
    required String content,
    String? boardId,
  }) async {
    createdTitle = title;
    createdContent = content;
    return const runtime_api.LearnWriteResultDto(
      objectId: 'topic_02',
      generatedAt: '2026-12-13T10:01:00+08:00',
      source: 'live',
      status: 'ready',
    );
  }

  @override
  Future<runtime_api.LearnWriteResultDto> replyLearnDiscussion({
    required String courseId,
    required String topicId,
    required String content,
    String? parentReplyId,
  }) async {
    repliedTopicId = topicId;
    repliedContent = content;
    return const runtime_api.LearnWriteResultDto(
      objectId: 'reply_01',
      generatedAt: '2026-12-13T10:02:00+08:00',
      source: 'live',
      status: 'ready',
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  testWidgets(
    'LearnCourseDiscussionsDialog creates a post and replies via centered AlertDialog',
    (tester) async {
      final gateway = _FakeSafeDiscussionsGateway();
      const course = runtime_api.LearnCourseDto(
        courseId: '2026-CS-101',
        title: '高等算法设计',
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: LearnCourseDiscussionsDialog(
              course: course,
              gateway: gateway,
              onSessionExpired: () {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(gateway.loadCalls, 1);
      expect(find.text('发起讨论'), findsOneWidget);
      expect(find.text('回复'), findsOneWidget);

      // Test create post in centered dialog
      await tester.tap(find.text('发起讨论'));
      await tester.pumpAndSettle();
      expect(find.text('发起课程讨论'), findsOneWidget);
      final createInputs = find.descendant(
        of: find.byType(ThudoDialog).last,
        matching: find.byType(ThudoTextField),
      );
      await tester.enterText(createInputs.at(0), '关于动态规划作业');
      await tester.pump();
      await tester.enterText(createInputs.at(1), '请问第2题边界条件如何处理？');
      await tester.pump();
      await tester.ensureVisible(find.text('发布'));
      await tester.tap(find.text('发布'));
      await tester.pumpAndSettle();

      expect(gateway.createdTitle, '关于动态规划作业');
      expect(gateway.createdContent, '请问第2题边界条件如何处理？');
      expect(gateway.loadCalls, 2);

      // Test reply in centered dialog
      await tester.tap(find.text('回复'));
      await tester.pumpAndSettle();
      expect(find.text('回复：期末复习范围答疑'), findsOneWidget);
      final replyInput = find.descendant(
        of: find.byType(ThudoDialog).last,
        matching: find.byType(ThudoTextField),
      );
      await tester.enterText(replyInput.first, '谢谢助教！');
      await tester.pump();
      await tester.ensureVisible(find.text('发送回复'));
      await tester.tap(find.text('发送回复'));
      await tester.pumpAndSettle();

      expect(gateway.repliedTopicId, 'topic_01');
      expect(gateway.repliedContent, '谢谢助教！');
      expect(gateway.loadCalls, 3);
    },
  );
}
