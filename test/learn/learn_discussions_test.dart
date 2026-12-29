import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:thukit/learn.dart' as sdk;
import 'package:thukit/read.dart' as provenance;
import 'package:thukit/thukit.dart'
    show LearnDiscussionDetail, LearnDiscussionReply;

import 'package:thudo/core/core.dart';
import 'package:thudo/data/thukit_learn_read.dart';
import 'package:thudo/features/learn_discussions/learn_course_discussions_dialog.dart';
import 'package:thudo/state/thukit_learn_controller.dart';

class _FakeCourseRef implements sdk.LearnCourseReference {
  const _FakeCourseRef(this.id);
  final String id;
}

provenance.ReadMetadata _meta() => provenance.ReadMetadata(
  source: provenance.ReadSource.live,
  freshness: provenance.CacheFreshness.fresh,
  observedAt: DateTime.utc(2026, 9, 24),
  coverage: provenance.ReadCoverage.complete,
);

const _courseRef = _FakeCourseRef('synthetic-course');
const _course = sdk.LearnCourse(
  reference: _courseRef,
  title: '合成课程',
);

class _FakeLearnRead implements ThuKitLearnRead {
  final calls = <sdk.LearnCourseReference>[];
  bool empty = false;
  bool fail = false;
  bool expired = false;
  bool partial = false;
  bool unknownCoverage = false;
  bool detailFail = false;
  bool emptyReplies = false;
  Completer<LearnDiscussionDetail>? detailCompleter;
  final List<({String courseId, String selector})> detailCalls = [];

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
  Future<provenance.ReadResult<sdk.LearnCourseDiscussions>> discussions(
    sdk.LearnCourseReference course,
  ) async {
    calls.add(course);
    if (expired) throw StateError('学习平台服务会话已过期，请重新建立');
    if (fail) throw StateError('网络学堂课程讨论请求失败，请稍后重试');
    return provenance.ReadResult(
      data: sdk.LearnCourseDiscussions(
        items: empty
            ? const []
            : const [
                sdk.LearnCourseDiscussion(
                  selector: 'topic-1',
                  title: '本周讨论',
                  publisher: '合成教师',
                  publishedAtLabel: '2026-09-24 08:00',
                  lastReplyAtLabel: null,
                  replyCount: 2,
                ),
              ],
        coverage: unknownCoverage
            ? provenance.ReadCoverage.unknown
            : partial
            ? provenance.ReadCoverage.partialReadLimitReached
            : provenance.ReadCoverage.complete,
      ),
      metadata: _meta(),
    );
  }

  @override
  Future<LearnDiscussionDetail> discussionDetail({
    required String courseId,
    required String discussionSelector,
  }) async {
    detailCalls.add((courseId: courseId, selector: discussionSelector));
    if (detailCompleter != null) {
      return detailCompleter!.future;
    }
    if (detailFail) {
      throw StateError('网络学堂课程讨论请求失败，请稍后重试');
    }
    return LearnDiscussionDetail(
      courseId: courseId,
      selector: discussionSelector,
      title: '本周讨论',
      boardName: '课程答疑区',
      authorName: '合成教师',
      publishedAt: '2026-09-24 08:00',
      content: '请各位同学在周五前提交数字几何处理第一次实验思路。',
      replyCount: emptyReplies ? 0 : 2,
      viewCount: 42,
      replies: emptyReplies
          ? const []
          : const [
              LearnDiscussionReply(
                selector: 'reply-1',
                floor: 1,
                authorName: '张三',
                publishedAt: '2026-09-24 09:15',
                content: '请问半边数据结构需要自己实现还是可以用库？',
              ),
              LearnDiscussionReply(
                selector: 'reply-2',
                floor: 2,
                authorName: '合成教师',
                publishedAt: '2026-09-24 10:00',
                content: '建议自己实现半边数据结构，便于后续网格简化实验。',
              ),
            ],
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError(invocation.memberName.toString());
}

Widget _host(
  _FakeLearnRead read, {
  Object? course,
  VoidCallback? onSessionExpired,
}) =>
    ProviderScope(
      overrides: [thuKitLearnReadProvider.overrideWith((ref) async => read)],
      child: MaterialApp(
        theme: ThudoTheme.light(),
        home: FTheme(
          data: FTheme.neutral.light.desktop,
          platform: .macOS,
          child: Scaffold(
            body: LearnCourseDiscussionsDialog(
              course: course ?? _course,
              onSessionExpired: onSessionExpired ?? () {},
            ),
          ),
        ),
      ),
    );

void main() {
  testWidgets('Learn discussion topics show verified live fields and refresh', (
    tester,
  ) async {
    final read = _FakeLearnRead();
    await tester.pumpWidget(_host(read));
    await tester.pumpAndSettle();
    expect(find.text('本周讨论'), findsOneWidget);
    expect(find.text('合成教师 · 2026-09-24 08:00 · 2 条回复'), findsOneWidget);
    expect(read.calls, [_courseRef]);
    await tester.tap(find.text('刷新讨论'));
    await tester.pumpAndSettle();
    expect(read.calls, [_courseRef, _courseRef]);
  });

  testWidgets('Learn discussion errors remain visible and retryable', (
    tester,
  ) async {
    final read = _FakeLearnRead()..fail = true;
    await tester.pumpWidget(_host(read));
    await tester.pumpAndSettle();
    expect(find.text('网络学堂课程讨论请求失败，请稍后重试'), findsOneWidget);
    expect(find.text('本课程暂无讨论'), findsNothing);
    read.fail = false;
    await tester.tap(find.text('重试'));
    await tester.pumpAndSettle();
    expect(find.text('本周讨论'), findsOneWidget);
  });

  testWidgets('Learn discussion empty state requires a verified list', (
    tester,
  ) async {
    final read = _FakeLearnRead()..empty = true;
    await tester.pumpWidget(_host(read));
    await tester.pumpAndSettle();
    expect(find.text('本课程暂无讨论'), findsOneWidget);
  });

  testWidgets('Learn discussion renders partial coverage with banner', (
    tester,
  ) async {
    final read = _FakeLearnRead()..partial = true;
    await tester.pumpWidget(_host(read));
    await tester.pumpAndSettle();
    expect(find.text('本周讨论'), findsOneWidget);
    expect(find.text('已读取 1 项 · 结果可能未完整'), findsOneWidget);
  });

  testWidgets('Learn discussion rejects unknown coverage', (
    tester,
  ) async {
    final read = _FakeLearnRead()..unknownCoverage = true;
    await tester.pumpWidget(_host(read));
    await tester.pumpAndSettle();
    expect(find.text('网络学堂课程讨论数据格式未确认，请稍后重试'), findsOneWidget);
  });

  testWidgets('Learn discussion expiry requests session recovery', (
    tester,
  ) async {
    final read = _FakeLearnRead()..expired = true;
    var recoveryCalls = 0;
    await tester.pumpWidget(
      _host(read, onSessionExpired: () => recoveryCalls++),
    );
    await tester.pumpAndSettle();
    expect(recoveryCalls, 1);
    expect(find.text('学习平台服务会话已过期，请重新建立'), findsOneWidget);
  });

  testWidgets('Learn discussions are read-only and expose WebView shortcut', (
    tester,
  ) async {
    final read = _FakeLearnRead();
    await tester.pumpWidget(_host(read));
    await tester.pumpAndSettle();

    expect(find.text('发起讨论'), findsNothing);
    expect(find.text('前往网络学堂'), findsOneWidget);
  });

  testWidgets('Tapping a discussion loads native detail, metadata, and replies', (
    tester,
  ) async {
    final completer = Completer<LearnDiscussionDetail>();
    final read = _FakeLearnRead()..detailCompleter = completer;
    await tester.pumpWidget(_host(read));
    await tester.pumpAndSettle();

    await tester.tap(find.text('本周讨论'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(
      find.byKey(const ValueKey<String>('learn-discussion-detail-view')),
      findsOneWidget,
    );
    expect(find.text('正在加载讨论详情与回复…'), findsOneWidget);
    expect(read.detailCalls, hasLength(1));
    expect(read.detailCalls.single.selector, 'topic-1');

    completer.complete(
      LearnDiscussionDetail(
        courseId: read.detailCalls.single.courseId,
        selector: 'topic-1',
        title: '本周讨论',
        boardName: '课程答疑区',
        authorName: '合成教师',
        publishedAt: '2026-09-24 08:00',
        content: '请各位同学在周五前提交数字几何处理第一次实验思路。',
        replyCount: 2,
        viewCount: 42,
        replies: const [
          LearnDiscussionReply(
            selector: 'reply-1',
            floor: 1,
            authorName: '张三',
            publishedAt: '2026-09-24 09:15',
            content: '请问半边数据结构需要自己实现还是可以用库？',
          ),
          LearnDiscussionReply(
            selector: 'reply-2',
            floor: 2,
            authorName: '合成教师',
            publishedAt: '2026-09-24 10:00',
            content: '建议自己实现半边数据结构，便于后续网格简化实验。',
          ),
        ],
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('课程答疑区'), findsOneWidget);
    expect(find.text('42 次浏览'), findsOneWidget);
    expect(find.text('2 条回复'), findsOneWidget);
    expect(
      find.text('请各位同学在周五前提交数字几何处理第一次实验思路。'),
      findsOneWidget,
    );
    expect(find.text('回复列表（共 2 条）'), findsOneWidget);
    expect(find.text('1楼'), findsOneWidget);
    expect(find.text('张三'), findsOneWidget);
    expect(find.text('2026-09-24 09:15'), findsOneWidget);
    expect(find.text('请问半边数据结构需要自己实现还是可以用库？'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('建议自己实现半边数据结构，便于后续网格简化实验。'),
      200,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.pumpAndSettle();
    expect(find.text('2楼'), findsOneWidget);
    expect(find.text('建议自己实现半边数据结构，便于后续网格简化实验。'), findsOneWidget);

    await tester.tap(find.text('返回讨论列表'));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey<String>('learn-discussion-detail-view')),
      findsNothing,
    );
    expect(find.text('本周讨论'), findsOneWidget);
  });

  testWidgets('Discussion detail handles empty replies cleanly', (
    tester,
  ) async {
    final read = _FakeLearnRead()..emptyReplies = true;
    await tester.pumpWidget(_host(read));
    await tester.pumpAndSettle();

    await tester.tap(find.text('本周讨论'));
    await tester.pumpAndSettle();

    expect(find.text('回复列表（共 0 条）'), findsOneWidget);
    expect(
      find.byKey(const ValueKey<String>('learn-discussion-empty-replies')),
      findsOneWidget,
    );
    expect(find.text('暂无回复'), findsOneWidget);
  });

  testWidgets('Discussion detail error shows retry and recovers on retry', (
    tester,
  ) async {
    final read = _FakeLearnRead()..detailFail = true;
    await tester.pumpWidget(_host(read));
    await tester.pumpAndSettle();

    await tester.tap(find.text('本周讨论'));
    await tester.pumpAndSettle();

    expect(find.text('网络学堂课程讨论请求失败，请稍后重试'), findsOneWidget);
    expect(
      find.byKey(const ValueKey<String>('learn-discussion-detail-retry')),
      findsOneWidget,
    );
    expect(read.detailCalls, hasLength(1));

    read.detailFail = false;
    await tester.tap(
      find.byKey(const ValueKey<String>('learn-discussion-detail-retry')),
    );
    await tester.pumpAndSettle();

    expect(read.detailCalls, hasLength(2));
    expect(
      find.text('请各位同学在周五前提交数字几何处理第一次实验思路。'),
      findsOneWidget,
    );
    expect(find.text('请问半边数据结构需要自己实现还是可以用库？'), findsOneWidget);
  });

  testWidgets(
    'Discussion detail falls back to course title when sdk.LearnCourse code is blank',
    (tester) async {
      final read = _FakeLearnRead();
      const blankCodeCourse = sdk.LearnCourse(
        reference: _courseRef,
        title: '数字几何处理',
        code: '   ',
      );
      await tester.pumpWidget(_host(read, course: blankCodeCourse));
      await tester.pumpAndSettle();

      await tester.tap(find.text('本周讨论'));
      await tester.pumpAndSettle();

      expect(read.detailCalls, hasLength(1));
      expect(read.detailCalls.single.courseId, '数字几何处理');
      expect(read.detailCalls.single.selector, 'topic-1');
      expect(
        find.text('请各位同学在周五前提交数字几何处理第一次实验思路。'),
        findsOneWidget,
      );
    },
  );
}
