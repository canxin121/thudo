import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:thudo/core/core.dart';
import 'package:thudo/data/campus_runtime.dart';
import 'package:thudo/features/learn_announcements/learn_announcements_page.dart';

class _AttachmentTestGateway
    implements
        LearnAnnouncementsRuntimeGateway,
        LearnAnnouncementDetailRuntimeGateway {
  _AttachmentTestGateway({
    required this.announcements,
    required this.detailsById,
  });

  final List<LearnAnnouncement> announcements;
  final Map<String, LearnAnnouncementDetail> detailsById;

  static const course = LearnCourse(
    courseId: 'c-math',
    title: '工程硕士数学',
    courseCode: '60428004',
  );

  @override
  Future<List<LearnCourse>> loadLearnCourses() async => const [course];

  @override
  Future<List<LearnAnnouncement>> loadLearnAnnouncements({
    required String courseId,
  }) async => announcements;

  @override
  Future<LearnAnnouncementDetail> loadLearnAnnouncementDetail({
    required String courseId,
    required String announcementId,
    String? fallbackAttachmentName,
    String? fallbackBodyHtml,
  }) async => detailsById[announcementId]!;

  @override
  Future<LearnAnnouncementImage> loadLearnAnnouncementImage({
    required String selector,
  }) async => throw UnimplementedError();

  @override
  Future<LearnFileDownload> downloadLearnAnnouncementAttachment({
    required String selector,
    required String outputPath,
  }) async => throw UnimplementedError();

  @override
  Future<bool> setLearnAnnouncementFavorite({
    required String courseId,
    required String announcementId,
    required bool favorited,
  }) async => favorited;
}

Widget _buildHost(_AttachmentTestGateway gateway) {
  return MaterialApp(
    theme: ThudoTheme.light(),
    home: Scaffold(
      body: LearnAnnouncementsDialog(
        gatewayFuture: Future.value(gateway),
        initialCourseId: _AttachmentTestGateway.course.courseId,
        onSessionExpired: () {},
      ),
    ),
  );
}

void main() {
  testWidgets(
    'announcement detail hides attachment card when attachment is null',
    (tester) async {
      final gateway = _AttachmentTestGateway(
        announcements: const [
          LearnAnnouncement(
            announcementId: 'ann-no-attach',
            courseId: 'c-math',
            title: '上机作业要求',
            publisher: '蒋承哲',
            publishedAt: '2026-10-08 19:25',
            content: '请大家提交一份pdf格式的报告。',
            read: true,
            expired: false,
          ),
        ],
        detailsById: const {
          'ann-no-attach': LearnAnnouncementDetail(
            courseId: 'c-math',
            announcementId: 'ann-no-attach',
            markedRead: true,
            blocks: [
              LearnAnnouncementBlock(
                kind: 'paragraph',
                spans: [
                  LearnAnnouncementSpan(
                    kind: 'text',
                    text: '请大家提交一份pdf格式的报告。',
                  ),
                ],
              ),
            ],
            attachment: null,
          ),
        },
      );

      await tester.pumpWidget(_buildHost(gateway));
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
    'announcement detail hides attachment card for generic placeholder "下载" attachment',
    (tester) async {
      final gateway = _AttachmentTestGateway(
        announcements: const [
          LearnAnnouncement(
            announcementId: 'ann-placeholder',
            courseId: 'c-math',
            title: '上机作业要求',
            publisher: '蒋承哲',
            publishedAt: '2026-10-08 19:25',
            attachmentName: '下载',
            read: true,
            expired: false,
          ),
        ],
        detailsById: const {
          'ann-placeholder': LearnAnnouncementDetail(
            courseId: 'c-math',
            announcementId: 'ann-placeholder',
            markedRead: true,
            blocks: [
              LearnAnnouncementBlock(
                kind: 'paragraph',
                spans: [
                  LearnAnnouncementSpan(
                    kind: 'text',
                    text: '报告需要包含具体代码。',
                  ),
                ],
              ),
            ],
            attachment: LearnAnnouncementAttachment(
              selector: 'opaque-placeholder-selector',
              name: '下载',
              suggestedFilename: '下载',
            ),
          ),
        },
      );

      await tester.pumpWidget(_buildHost(gateway));
      await tester.pumpAndSettle();

      // List card should also ignore placeholder attachment name.
      expect(
        find.byKey(
          const ValueKey<String>(
            'learn-announcement-attachment-ann-placeholder',
          ),
        ),
        findsNothing,
      );

      await tester.tap(find.text('上机作业要求'));
      await tester.pumpAndSettle();

      expect(find.text('报告需要包含具体代码。'), findsOneWidget);
      expect(
        find.byKey(const ValueKey<String>('learn-announcement-attachment-card')),
        findsNothing,
      );
      expect(find.text('下载保存'), findsNothing);
    },
  );

  testWidgets(
    'announcement detail hides attachment card when selector is empty or invalid',
    (tester) async {
      final gateway = _AttachmentTestGateway(
        announcements: const [
          LearnAnnouncement(
            announcementId: 'ann-empty-selector',
            courseId: 'c-math',
            title: '空链接附件测试',
            publisher: '助教',
            publishedAt: '2026-10-09 10:00',
            read: true,
            expired: false,
          ),
        ],
        detailsById: const {
          'ann-empty-selector': LearnAnnouncementDetail(
            courseId: 'c-math',
            announcementId: 'ann-empty-selector',
            markedRead: true,
            blocks: [
              LearnAnnouncementBlock(
                kind: 'paragraph',
                spans: [
                  LearnAnnouncementSpan(kind: 'text', text: '无有效附件正文'),
                ],
              ),
            ],
            attachment: LearnAnnouncementAttachment(
              selector: '',
              name: '作业说明.pdf',
              suggestedFilename: '作业说明.pdf',
            ),
          ),
        },
      );

      await tester.pumpWidget(_buildHost(gateway));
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
      final gateway = _AttachmentTestGateway(
        announcements: const [
          LearnAnnouncement(
            announcementId: 'ann-valid',
            courseId: 'c-math',
            title: '关于课程群',
            publisher: '陈俊清',
            publishedAt: '2026-10-12 16:54',
            attachmentName: 'mmqrcode1791788351247.png',
            read: true,
            expired: false,
          ),
        ],
        detailsById: const {
          'ann-valid': LearnAnnouncementDetail(
            courseId: 'c-math',
            announcementId: 'ann-valid',
            markedRead: true,
            blocks: [
              LearnAnnouncementBlock(
                kind: 'paragraph',
                spans: [
                  LearnAnnouncementSpan(kind: 'text', text: '请扫码加入课程群。'),
                ],
              ),
            ],
            attachment: LearnAnnouncementAttachment(
              selector: 'valid-selector-1',
              name: 'mmqrcode1791788351247.png',
              suggestedFilename: 'mmqrcode1791788351247.png',
              size: '128 KB',
            ),
          ),
        },
      );

      await tester.pumpWidget(_buildHost(gateway));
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
