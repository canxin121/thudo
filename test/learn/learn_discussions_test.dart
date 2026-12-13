import 'package:material_ui/material_ui.dart';
import 'package:thukit/learn.dart' as sdk;
import 'package:thudo/state/thukit_learn_controller.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:forui/forui.dart';
import 'package:thudo/core/core.dart';
import 'package:thudo/data/campus_runtime.dart';
import 'package:thudo/features/learn_discussions/learn_course_discussions_dialog.dart';

class _Gateway implements LearnDiscussionsRuntimeGateway {
  final calls = <String>[];
  bool empty = false;
  bool fail = false;
  bool expired = false;

  @override
  Future<LearnDiscussionList> loadLearnDiscussions({
    required String courseId,
  }) async {
    calls.add(courseId);
    if (expired) throw StateError('学习平台服务会话已过期，请重新建立');
    if (fail) throw StateError('网络学堂课程讨论请求失败，请稍后重试');
    return LearnDiscussionList(
      courseId: courseId,
      items: empty
          ? const []
          : const [
              LearnDiscussion(
                selector: 'synthetic-selector',
                title: '本周讨论',
                publisherName: '合成教师',
                publishedAt: '2026-09-24 08:00',
                lastReplyAt: null,
                replyCount: 2,
              ),
            ],
      complete: true,
      generatedAt: '2026-09-24T00:00:00Z',
      source: 'live',
      status: 'ready',
      error: null,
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

Widget _host(_Gateway gateway, {VoidCallback? onSessionExpired}) => MaterialApp(
  theme: ThudoTheme.light(),
  home: FTheme(
    data: FTheme.neutral.light.desktop,
    platform: .macOS,
    child: Scaffold(
      body: LearnCourseDiscussionsDialog(
        course: _course,
        gateway: gateway,
        onSessionExpired: onSessionExpired ?? () {},
      ),
    ),
  ),
);

void main() {
  testWidgets('Learn discussion topics show verified live fields and refresh', (
    tester,
  ) async {
    final gateway = _Gateway();
    await tester.pumpWidget(_host(gateway));
    await tester.pumpAndSettle();
    expect(find.text('本周讨论'), findsOneWidget);
    expect(find.text('合成教师 · 2026-09-24 08:00 · 2 条回复'), findsOneWidget);
    expect(gateway.calls, ['synthetic-course']);
    await tester.tap(find.text('刷新讨论'));
    await tester.pumpAndSettle();
    expect(gateway.calls, ['synthetic-course', 'synthetic-course']);
  });

  testWidgets('Learn discussion errors remain visible and retryable', (
    tester,
  ) async {
    final gateway = _Gateway()..fail = true;
    await tester.pumpWidget(_host(gateway));
    await tester.pumpAndSettle();
    expect(find.text('网络学堂课程讨论请求失败，请稍后重试'), findsOneWidget);
    expect(find.text('本课程暂无讨论'), findsNothing);
    gateway.fail = false;
    await tester.tap(find.text('重试'));
    await tester.pumpAndSettle();
    expect(find.text('本周讨论'), findsOneWidget);
  });

  testWidgets('Learn discussion empty state requires a verified list', (
    tester,
  ) async {
    final gateway = _Gateway()..empty = true;
    await tester.pumpWidget(_host(gateway));
    await tester.pumpAndSettle();
    expect(find.text('本课程暂无讨论'), findsOneWidget);
  });

  test(
    'Learn discussion bridge rejects foreign and unproved partial results',
    () {
      final foreign = LearnDiscussionList(
        courseId: 'foreign-course',
        items: const [],
        complete: true,
        generatedAt: '2026-09-24T00:00:00Z',
        source: 'live',
        status: 'ready',
        error: null,
      );
      expect(
        () =>
            validateLearnDiscussionList(foreign, courseId: 'synthetic-course'),
        throwsStateError,
      );
      final partial = LearnDiscussionList(
        courseId: 'synthetic-course',
        items: const [],
        complete: false,
        generatedAt: '2026-09-24T00:00:00Z',
        source: 'live',
        status: 'partial',
        error: '达到上限',
      );
      expect(
        () =>
            validateLearnDiscussionList(partial, courseId: 'synthetic-course'),
        throwsStateError,
      );
    },
  );

  testWidgets('Learn discussion expiry requests session recovery', (
    tester,
  ) async {
    final gateway = _Gateway()..expired = true;
    var recoveryCalls = 0;
    await tester.pumpWidget(
      _host(gateway, onSessionExpired: () => recoveryCalls++),
    );
    await tester.pumpAndSettle();
    expect(recoveryCalls, 1);
    expect(find.text('学习平台服务会话已过期，请重新建立'), findsOneWidget);
  });


  testWidgets('Learn discussions wire createDiscussionPost and replyDiscussion via ThuKitLearnActions', (
    tester,
  ) async {
    final gateway = _Gateway();
    final actions = _FakeDiscussionLearnActions();
    await tester.pumpWidget(
      MaterialApp(
        theme: ThudoTheme.light(),
        home: FTheme(
          data: FTheme.neutral.light.desktop,
          platform: .macOS,
          child: Scaffold(
            body: LearnCourseDiscussionsDialog(
              course: _course,
              gateway: gateway,
              learnActions: actions,
              onSessionExpired: () {},
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Open create post dialog and submit
    await tester.tap(find.text('发起讨论'));
    await tester.pumpAndSettle();
    final fields = find.byType(TextField);
    await tester.enterText(fields.at(fields.evaluate().length - 2), '新讨论标题');
    await tester.enterText(fields.last, '新讨论正文内容');
    await tester.tap(find.text('发布'));
    await tester.pumpAndSettle();
    expect(actions.posts, hasLength(1));
    expect(actions.posts.first.title, '新讨论标题');
    expect(actions.posts.first.content, '新讨论正文内容');

    // Open first discussion detail and submit inline reply
    await tester.tap(find.text('本周讨论'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey<String>('learn-discussion-inline-reply-field')),
      '感谢老师解答',
    );
    await tester.tap(
      find.byKey(const ValueKey<String>('learn-discussion-inline-reply-submit')),
    );
    await tester.pumpAndSettle();
    expect(actions.replies, hasLength(1));
    expect(actions.replies.first.content, '感谢老师解答');
  });
}


class _FakeDiscussionLearnActions implements ThuKitLearnActions {
  final List<({String courseId, String title, String content})> posts = [];
  final List<({String courseId, String topicId, String content})> replies = [];

  @override
  Future<sdk.LearnWriteReceipt> createDiscussionPost({
    required String courseId,
    String? boardId,
    required String title,
    required String content,
  }) async {
    posts.add((courseId: courseId, title: title, content: content));
    return const sdk.LearnWriteReceipt(objectId: 'post-1');
  }

  @override
  Future<sdk.LearnWriteReceipt> replyDiscussion({
    required String courseId,
    required String topicId,
    String? parentReplyId,
    required String content,
  }) async {
    replies.add((courseId: courseId, topicId: topicId, content: content));
    return const sdk.LearnWriteReceipt(objectId: 'reply-1');
  }

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError(invocation.memberName.toString());
}
