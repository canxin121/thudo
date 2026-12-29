import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:thukit/learn.dart' as sdk;
import 'package:thukit/read.dart' as provenance;

import 'package:thudo/core/core.dart';
import 'package:thudo/data/thukit_learn_read.dart';
import 'package:thudo/features/learn_announcements/learn_announcements_page.dart';
import 'package:thudo/state/thukit_learn_controller.dart';

class _FakeCourseRef implements sdk.LearnCourseReference {
  const _FakeCourseRef(this.id);
  final String id;
}

provenance.ReadMetadata _meta() => provenance.ReadMetadata(
  source: provenance.ReadSource.live,
  freshness: provenance.CacheFreshness.fresh,
  observedAt: DateTime.utc(2026, 10, 12),
  coverage: provenance.ReadCoverage.complete,
);

const _courseRef = _FakeCourseRef('c-math');
const _course = sdk.LearnCourse(
  reference: _courseRef,
  title: '工程硕士数学',
  code: '60428004',
);

class _FakeLearnRead implements ThuKitLearnRead {
  _FakeLearnRead(this.items);
  final List<sdk.LearnAnnouncement> items;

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
  Future<provenance.ReadResult<sdk.LearnAnnouncements>> announcements(
    sdk.LearnCourseReference course,
  ) async => provenance.ReadResult(
    data: sdk.LearnAnnouncements(items: items),
    metadata: _meta(),
  );

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError(invocation.memberName.toString());
}

Widget _buildHost(
  List<sdk.LearnAnnouncement> items,
  Map<String, dynamic> Function({
    required String courseId,
    required String announcementId,
  }) detailBuilder,
) {
  final read = _FakeLearnRead(items);
  return ProviderScope(
    overrides: [thuKitLearnReadProvider.overrideWith((ref) async => read)],
    child: MaterialApp(
      theme: ThudoTheme.light(),
      home: Scaffold(
        body: LearnAnnouncementsDialog(
          initialCourseId: '60428004',
          onSessionExpired: () {},
          detailLoader: ({
            required String courseId,
            required String announcementId,
            String? fallbackBodyHtml,
            String? fallbackAttachmentName,
          }) async => detailBuilder(
            courseId: courseId,
            announcementId: announcementId,
          ),
        ),
      ),
    ),
  );
}

void main() {
  testWidgets(
    'announcement detail hides attachment card when attachment is null',
    (tester) async {
      await tester.pumpWidget(
        _buildHost(
          [
            sdk.LearnAnnouncement(
              courseId: 'course-1',
              announcementId: 'ann-1',
              title: '上机作业要求',
              publisher: '蒋承哲',
              publishedAt: DateTime.utc(2026, 10, 8, 11, 25),
              content: '请大家提交一份pdf格式的报告。',
              isRead: true,
              expired: false,
            ),
          ],
          ({required courseId, required announcementId}) => {
            'course_id': courseId,
            'announcement_id': announcementId,
            'marked_read': true,
            'blocks': [
              {
                'kind': 'paragraph',
                'spans': [
                  {'kind': 'text', 'text': '请大家提交一份pdf格式的报告。'},
                ],
              },
            ],
            'attachment': null,
          },
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('上机作业要求'));
      await tester.pumpAndSettle();

      expect(find.text('请大家提交一份pdf格式的报告。'), findsOneWidget);
      expect(
        find.byKey(const ValueKey<String>('learn-announcement-attachment-card')),
        findsNothing,
      );
      expect(find.text('下载保存'), findsNothing);
    },
  );

  testWidgets(
    'announcement detail hides attachment card when attachment has placeholder name',
    (tester) async {
      await tester.pumpWidget(
        _buildHost(
          [
            sdk.LearnAnnouncement(
              courseId: 'course-1',
              announcementId: 'ann-2',
              title: '占位附件测试',
              publisher: '助教',
              publishedAt: DateTime.utc(2026, 10, 9, 2),
              isRead: true,
              expired: false,
            ),
          ],
          ({required courseId, required announcementId}) => {
            'course_id': courseId,
            'announcement_id': announcementId,
            'marked_read': true,
            'blocks': [
              {
                'kind': 'paragraph',
                'spans': [
                  {'kind': 'text', 'text': '占位附件正文'},
                ],
              },
            ],
            'attachment': {
              'selector': 'sel-placeholder',
              'name': '下载附件',
              'suggested_filename': '下载附件',
            },
          },
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('占位附件测试'));
      await tester.pumpAndSettle();

      expect(find.text('占位附件正文'), findsOneWidget);
      expect(
        find.byKey(const ValueKey<String>('learn-announcement-attachment-card')),
        findsNothing,
      );
    },
  );

  testWidgets(
    'announcement detail hides attachment card when attachment selector is empty',
    (tester) async {
      await tester.pumpWidget(
        _buildHost(
          [
            sdk.LearnAnnouncement(
              courseId: 'course-1',
              announcementId: 'ann-3',
              title: '空链接附件测试',
              publisher: '助教',
              publishedAt: DateTime.utc(2026, 10, 9, 2),
              isRead: true,
              expired: false,
            ),
          ],
          ({required courseId, required announcementId}) => {
            'course_id': courseId,
            'announcement_id': announcementId,
            'marked_read': true,
            'blocks': [
              {
                'kind': 'paragraph',
                'spans': [
                  {'kind': 'text', 'text': '无有效附件正文'},
                ],
              },
            ],
            'attachment': {
              'selector': '',
              'name': '作业说明.pdf',
              'suggested_filename': '作业说明.pdf',
            },
          },
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('空链接附件测试'));
      await tester.pumpAndSettle();

      expect(find.text('无有效附件正文'), findsOneWidget);
      expect(
        find.byKey(const ValueKey<String>('learn-announcement-attachment-card')),
        findsNothing,
      );
      expect(find.text('下载保存'), findsNothing);
    },
  );

  testWidgets(
    'announcement detail renders attachment card when attachment has valid selector and filename',
    (tester) async {
      await tester.pumpWidget(
        _buildHost(
          [
            sdk.LearnAnnouncement(
              courseId: 'course-1',
              announcementId: 'ann-4',
              title: '关于课程群',
              publisher: '陈俊清',
              publishedAt: DateTime.utc(2026, 10, 12, 8, 54),
              isRead: true,
              expired: false,
            ),
          ],
          ({required courseId, required announcementId}) => {
            'course_id': courseId,
            'announcement_id': announcementId,
            'marked_read': true,
            'blocks': [
              {
                'kind': 'paragraph',
                'spans': [
                  {'kind': 'text', 'text': '请扫码加入课程群。'},
                ],
              },
            ],
            'attachment': {
              'selector': 'valid-selector-1',
              'name': 'mmqrcode1791788351247.png',
              'suggested_filename': 'mmqrcode1791788351247.png',
              'size': '128 KB',
            },
          },
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('关于课程群'));
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey<String>('learn-announcement-attachment-card')),
        findsOneWidget,
      );
      expect(find.text('mmqrcode1791788351247.png'), findsOneWidget);
      expect(find.text('下载保存'), findsOneWidget);
    },
  );
}
