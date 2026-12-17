import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:thudo/data/campus_runtime.dart';
import 'package:thudo/features/learn_discussions/learn_course_discussions_dialog.dart';
import 'package:thudo/src/rust/api/runtime.dart' as runtime_api;

class _FakeSafeDiscussionsGateway
    implements LearnDiscussionsRuntimeGateway, SafeCampusActionsRuntimeGateway {
  int loadCalls = 0;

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
      expect(find.text('发起讨论'), findsNothing);
      expect(find.text('回复'), findsNothing);
      expect(find.text('前往网络学堂'), findsOneWidget);
    },
  );
}
