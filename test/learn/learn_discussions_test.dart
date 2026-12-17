import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:thukit/learn.dart' as sdk;
import 'package:thukit/read.dart' as provenance;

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

  @override
  Future<provenance.ReadResult<sdk.LearnCourseCatalog>> courses() async =>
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
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError(invocation.memberName.toString());
}

Widget _host(_FakeLearnRead read, {VoidCallback? onSessionExpired}) =>
    ProviderScope(
      overrides: [thuKitLearnReadProvider.overrideWith((ref) async => read)],
      child: MaterialApp(
        theme: ThudoTheme.light(),
        home: FTheme(
          data: FTheme.neutral.light.desktop,
          platform: .macOS,
          child: Scaffold(
            body: LearnCourseDiscussionsDialog(
              course: _course,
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
}
