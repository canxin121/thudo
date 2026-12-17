import 'package:material_ui/material_ui.dart';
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


  testWidgets('Learn discussions are read-only and expose WebView shortcut', (
    tester,
  ) async {
    final gateway = _Gateway();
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
              onSessionExpired: () {},
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('发起讨论'), findsNothing);
    expect(find.text('前往网络学堂'), findsOneWidget);
  });
}
