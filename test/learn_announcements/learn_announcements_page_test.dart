import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:forui/forui.dart';
import 'package:thudo/data/campus_runtime.dart';
import 'package:thudo/features/learn_announcements/learn_announcements_page.dart';
import 'package:thudo/state/thukit_learn_controller.dart';
import 'package:thukit/learn.dart' as learn_sdk;
import 'package:thudo/src/rust/api/runtime.dart' as runtime_api;

final Uint8List _valid1x1PngBytes = Uint8List.fromList(const <int>[
  0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A,
  0x00, 0x00, 0x00, 0x0D,
  0x49, 0x48, 0x44, 0x52,
  0x00, 0x00, 0x00, 0x01,
  0x00, 0x00, 0x00, 0x01,
  0x08, 0x06, 0x00, 0x00, 0x00,
  0x1F, 0x15, 0xC4, 0x89,
  0x00, 0x00, 0x00, 0x0A,
  0x49, 0x44, 0x41, 0x54,
  0x78, 0x9C, 0x63, 0x00, 0x01, 0x00, 0x00, 0x05, 0x00, 0x01,
  0x0D, 0x0A, 0x2D, 0xB4,
  0x00, 0x00, 0x00, 0x00,
  0x49, 0x45, 0x4E, 0x44,
  0xAE, 0x42, 0x60, 0x82,
]);

class _FakeLearnGateway implements LearnAnnouncementsRuntimeGateway {
  _FakeLearnGateway({
    this.courses = const <runtime_api.LearnCourseDto>[],
    this.announcementsByCourse =
        const <String, List<runtime_api.LearnAnnouncementDto>>{},
    this.courseError,
    this.announcementError,
  });

  List<runtime_api.LearnCourseDto> courses;
  Map<String, List<runtime_api.LearnAnnouncementDto>> announcementsByCourse;
  Object? courseError;
  Object? announcementError;
  Completer<List<runtime_api.LearnCourseDto>>? courseWaiter;
  int courseCalls = 0;
  int announcementCalls = 0;
  final requestedCourseIds = <String>[];

  @override
  Future<List<runtime_api.LearnCourseDto>> loadLearnCourses() async {
    courseCalls += 1;
    final waiter = courseWaiter;
    if (waiter != null) {
      return waiter.future;
    }
    final error = courseError;
    if (error != null) {
      throw error;
    }
    return courses;
  }

  @override
  Future<List<runtime_api.LearnAnnouncementDto>> loadLearnAnnouncements({
    required String courseId,
  }) async {
    announcementCalls += 1;
    requestedCourseIds.add(courseId);
    final error = announcementError;
    if (error != null) {
      throw error;
    }
    return announcementsByCourse[courseId] ?? const [];
  }
}

class _FakeLearnDetailGateway extends _FakeLearnGateway
    implements LearnAnnouncementDetailRuntimeGateway {
  _FakeLearnDetailGateway({
    super.courses,
    super.announcementsByCourse,
    this.detailByAnnouncement = const <String, LearnAnnouncementDetail>{},
    this.imagesBySelector = const <String, LearnAnnouncementImage>{},
    this.detailError,
    this.imageError,
    this.downloadError,
    this.downloadBytesWritten,
  });

  Map<String, LearnAnnouncementDetail> detailByAnnouncement;
  Map<String, LearnAnnouncementImage> imagesBySelector;
  Object? detailError;
  Object? imageError;
  Object? downloadError;
  Object? favoriteError;
  BigInt? downloadBytesWritten;

  final List<
    ({
      String courseId,
      String announcementId,
      String? fallbackBodyHtml,
      String? fallbackAttachmentName,
    })
  >
  detailRequests = [];
  final List<String> imageRequests = <String>[];
  final List<({String selector, String outputPath})> downloadRequests = [];
  final List<({String courseId, String announcementId, bool favorited})>
  favoriteRequests = [];

  @override
  Future<LearnAnnouncementDetail> loadLearnAnnouncementDetail({
    required String courseId,
    required String announcementId,
    String? fallbackBodyHtml,
    String? fallbackAttachmentName,
  }) async {
    detailRequests.add((
      courseId: courseId,
      announcementId: announcementId,
      fallbackBodyHtml: fallbackBodyHtml,
      fallbackAttachmentName: fallbackAttachmentName,
    ));
    final error = detailError;
    if (error != null) {
      throw error;
    }
    return detailByAnnouncement[announcementId] ??
        LearnAnnouncementDetail(
          courseId: courseId,
          announcementId: announcementId,
          blocks: const [],
          attachment: null,
          markedRead: true,
        );
  }

  @override
  Future<LearnAnnouncementImage> loadLearnAnnouncementImage({
    required String selector,
  }) async {
    imageRequests.add(selector);
    final error = imageError;
    if (error != null) {
      throw error;
    }
    return imagesBySelector[selector] ??
        LearnAnnouncementImage(mimeType: 'image/png', bytes: _valid1x1PngBytes);
  }

  @override
  Future<LearnFileDownload> downloadLearnAnnouncementAttachment({
    required String selector,
    required String outputPath,
  }) async {
    downloadRequests.add((selector: selector, outputPath: outputPath));
    final error = downloadError;
    if (error != null) {
      throw error;
    }
    final detail = detailByAnnouncement.values.firstWhere(
      (item) => item.attachment?.selector == selector,
      orElse: () => const LearnAnnouncementDetail(
        courseId: 'course-id-from-rust',
        announcementId: 'announcement-id-from-rust',
        blocks: [],
        attachment: null,
        markedRead: true,
      ),
    );
    return LearnFileDownload(
      courseId: detail.courseId,
      fileId: detail.announcementId,
      bytesWritten: downloadBytesWritten ?? BigInt.from(2048),
      generatedAt: '2026-09-20T00:00:00Z',
      source: 'live',
      status: 'ready',
    );
  }

  @override
  Future<bool> setLearnAnnouncementFavorite({
    required String courseId,
    required String announcementId,
    required bool favorited,
  }) async {
    favoriteRequests.add((
      courseId: courseId,
      announcementId: announcementId,
      favorited: favorited,
    ));
    final error = favoriteError;
    if (error != null) {
      throw error;
    }
    return favorited;
  }
}

class _FakeSourceAwareLearnGateway
    implements
        LearnAnnouncementsRuntimeGateway,
        LearnCourseListRuntimeGateway,
        LearnAnnouncementListRuntimeGateway {
  @override
  Future<List<runtime_api.LearnCourseDto>> loadLearnCourses() async => const [
    _course,
  ];

  @override
  Future<List<runtime_api.LearnAnnouncementDto>> loadLearnAnnouncements({
    required String courseId,
  }) async => const [_cachedAnnouncement];

  @override
  Future<runtime_api.LearnCourseListDto> loadLearnCourseList() async =>
      runtime_api.LearnCourseListDto(
        semester: _course.semester!,
        stage: 'graduate',
        generatedAt: '2026-09-20T00:00:00Z',
        source: 'live',
        status: 'ready',
        error: null,
        courses: const [_course],
      );

  @override
  Future<runtime_api.LearnAnnouncementListDto> loadLearnAnnouncementList({
    required String courseId,
  }) async => runtime_api.LearnAnnouncementListDto(
    courseId: courseId,
    generatedAt: '2026-09-19T00:00:00Z',
    source: 'cache',
    status: 'ready',
    error: null,
    announcements: const [_cachedAnnouncement],
  );
}

const _course = runtime_api.LearnCourseDto(
  courseId: 'course-id-from-rust',
  courseCode: 'course-code-from-rust',
  title: '来自 Rust 的真实课程',
  instructor: '课程教师',
  semester: '2026-2027-1',
);

const _announcement = runtime_api.LearnAnnouncementDto(
  courseId: 'course-id-from-rust',
  announcementId: 'announcement-id-from-rust',
  title: '来自 Learn 的公告标题',
  publisher: '课程教师',
  content: '公告正文第一行\n公告正文第二行',
  publishedAt: '2026-09-10T08:00:00Z',
  expiresAt: null,
  read: false,
  important: true,
  favorited: false,
  expired: false,
);

const _cachedAnnouncement = runtime_api.LearnAnnouncementDto(
  courseId: 'course-id-from-rust',
  announcementId: 'cached-announcement',
  title: '缓存中的公告',
  publisher: '课程教师',
  content: null,
  publishedAt: '2026-09-10T08:00:00Z',
  expiresAt: null,
  read: true,
  important: false,
  favorited: false,
  expired: false,
);

void main() {
  test('maps Rust Learn protocol failures to safe actionable messages', () {
    expect(
      learnAnnouncementsErrorMessage(
        StateError('learning announcement response is invalid'),
      ),
      '网络学堂公告暂时无法显示，请稍后重试',
    );
    expect(
      learnAnnouncementsErrorMessage(
        StateError('learning session has expired'),
      ),
      '网络学堂服务会话已过期，请重新建立',
    );
    expect(
      learnAnnouncementsErrorMessage(
        StateError('网络学堂公告: learn announcement session has expired'),
      ),
      '网络学堂服务会话已过期，请重新建立',
    );
    expect(
      learnAnnouncementsErrorMessage(
        StateError('learning course response is invalid'),
      ),
      '网络学堂课程暂时无法显示，请稍后重试',
    );
    expect(
      learnAnnouncementsErrorMessage(StateError('transport request failed')),
      '网络学堂网络连接失败，请稍后重试',
    );
    expect(
      learnAnnouncementsErrorMessage(
        StateError('private ticket and raw HTML must not be shown'),
      ),
      '网络学堂公告加载失败，请稍后重试',
    );
  });

  testWidgets('keeps loading visible until the real course DTO arrives', (
    tester,
  ) async {
    await _setViewport(tester);
    final gateway = _FakeLearnGateway(
      courses: const [_course],
      announcementsByCourse: <String, List<runtime_api.LearnAnnouncementDto>>{
        _course.courseId: const [_announcement],
      },
    );
    gateway.courseWaiter = Completer<List<runtime_api.LearnCourseDto>>();

    await tester.pumpWidget(_host(gateway));
    await tester.pump();

    expect(
      find.byKey(const ValueKey<String>('learn-announcements-loading')),
      findsOneWidget,
    );
    expect(gateway.courseCalls, 1);
    expect(gateway.announcementCalls, 0);

    gateway.courseWaiter!.complete(const [_course]);
    await tester.pumpAndSettle();

    expect(gateway.requestedCourseIds, [_course.courseId]);
    expect(
      find.byKey(const ValueKey<String>('learn-announcements-ready')),
      findsOneWidget,
    );
    expect(find.text(_announcement.title), findsOneWidget);
  });

  testWidgets(
    'confirms an authenticated empty course list without an announcement request',
    (tester) async {
      await _setViewport(tester);
      final gateway = _FakeLearnGateway();

      await tester.pumpWidget(_host(gateway));
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey<String>('learn-announcements-empty-courses')),
        findsOneWidget,
      );
      expect(find.text('当前账户没有可读取公告的课程'), findsOneWidget);
      expect(gateway.announcementCalls, 0);
    },
  );

  testWidgets('confirms an authenticated empty announcement list', (
    tester,
  ) async {
    await _setViewport(tester);
    final gateway = _FakeLearnGateway(courses: const [_course]);

    await tester.pumpWidget(_host(gateway));
    await tester.pumpAndSettle();

    expect(
      find.byKey(const ValueKey<String>('learn-announcements-empty')),
      findsOneWidget,
    );
    expect(find.text('当前课程暂无公告'), findsOneWidget);
    expect(find.text('该课程暂无公告'), findsOneWidget);
    expect(gateway.requestedCourseIds, [_course.courseId]);
  });

  testWidgets('uses the Rust course ID and renders the announcement detail', (
    tester,
  ) async {
    await _setViewport(tester);
    final gateway = _FakeLearnGateway(
      courses: const [_course],
      announcementsByCourse: <String, List<runtime_api.LearnAnnouncementDto>>{
        _course.courseId: const [_announcement],
      },
    );

    await tester.pumpWidget(_host(gateway));
    await tester.pumpAndSettle();

    expect(gateway.requestedCourseIds, [_course.courseId]);
    expect(find.textContaining(_course.courseCode!), findsOneWidget);
    expect(find.text('重要'), findsOneWidget);

    await tester.tap(
      find.byKey(
        const ValueKey<String>('learn-announcement-announcement-id-from-rust'),
      ),
    );
    await tester.pumpAndSettle();

    expect(
      find.byKey(const ValueKey<String>('learn-announcement-detail')),
      findsOneWidget,
    );
    expect(find.text(_announcement.content!), findsOneWidget);
    expect(find.text('发布者：课程教师'), findsOneWidget);
  });

  testWidgets('explains when Learn provides no announcement body', (
    tester,
  ) async {
    await _setViewport(tester);
    final withoutContent = runtime_api.LearnAnnouncementDto(
      courseId: _course.courseId,
      announcementId: 'announcement-without-content',
      title: '没有正文的公告',
      publisher: null,
      content: null,
      publishedAt: '2026-09-10T08:00:00Z',
      expiresAt: null,
      read: true,
      important: false,
      favorited: false,
      expired: false,
    );
    final gateway = _FakeLearnGateway(
      courses: const [_course],
      announcementsByCourse: <String, List<runtime_api.LearnAnnouncementDto>>{
        _course.courseId: [withoutContent],
      },
    );

    await tester.pumpWidget(_host(gateway));
    await tester.pumpAndSettle();
    await tester.tap(find.text(withoutContent.title));
    await tester.pumpAndSettle();

    expect(find.text('网络学堂没有提供这条公告的正文'), findsOneWidget);
  });

  testWidgets('explains that cached announcement bodies are not persisted', (
    tester,
  ) async {
    await _setViewport(tester);
    final gateway = _FakeSourceAwareLearnGateway();

    await tester.pumpWidget(_host(gateway));
    await tester.pumpAndSettle();
    final provenanceTooltip = tester.widget<Tooltip>(
      find.descendant(
        of: find.byKey(
          const ValueKey<String>('learn-announcements-cache-provenance'),
        ),
        matching: find.byType(Tooltip),
      ),
    );
    expect(provenanceTooltip.message, '公告列表：已验证缓存');
    await tester.tap(find.text(_cachedAnnouncement.title));
    await tester.pumpAndSettle();

    expect(find.text('联网后刷新以查看公告正文。'), findsOneWidget);
    expect(find.text('网络学堂没有提供这条公告的正文'), findsNothing);
  });

  testWidgets('does not render an announcement from the wrong course', (
    tester,
  ) async {
    await _setViewport(tester);
    final mismatched = runtime_api.LearnAnnouncementDto(
      courseId: 'another-course',
      announcementId: 'mismatched-announcement',
      title: '不应显示的公告',
      publisher: null,
      content: '不应被当作成功结果',
      publishedAt: '2026-09-10T08:00:00Z',
      expiresAt: null,
      read: false,
      important: false,
      favorited: false,
      expired: false,
    );
    final gateway = _FakeLearnGateway(
      courses: const [_course],
      announcementsByCourse: <String, List<runtime_api.LearnAnnouncementDto>>{
        _course.courseId: [mismatched],
      },
    );

    await tester.pumpWidget(_host(gateway));
    await tester.pumpAndSettle();

    expect(
      find.byKey(const ValueKey<String>('learn-announcements-error')),
      findsOneWidget,
    );
    expect(find.text('网络学堂公告暂时无法显示，请稍后重试'), findsOneWidget);
    expect(find.text(mismatched.title), findsNothing);
  });

  testWidgets(
    'does not show legacy unavailable capabilities placeholder in detail view',
    (tester) async {
      await _setViewport(tester);
      await tester.pumpWidget(
        const MaterialApp(
          home: LearnAnnouncementDetailDialog(announcement: _announcement),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey<String>('learn-announcement-detail')),
        findsOneWidget,
      );
      expect(find.text(_announcement.content!), findsOneWidget);
      expect(find.text('当前公告支持阅读；收藏、已读和附件功能暂不可用。'), findsNothing);
    },
  );

  testWidgets('list card displays attachment badge, favorite star, and unread dot', (
    tester,
  ) async {
    await _setViewport(tester);
    const richItem = runtime_api.LearnAnnouncementDto(
      courseId: 'course-id-from-rust',
      announcementId: 'rich-announcement',
      title: '带附件和收藏的公告',
      publisher: '助教',
      content: '正文',
      publishedAt: '2026-09-10T08:00:00Z',
      expiresAt: null,
      read: false,
      important: false,
      favorited: true,
      expired: false,
      attachmentName: '课程提纲.pdf',
    );
    final gateway = _FakeLearnGateway(
      courses: const [_course],
      announcementsByCourse: <String, List<runtime_api.LearnAnnouncementDto>>{
        _course.courseId: const [richItem, _cachedAnnouncement],
      },
    );

    await tester.pumpWidget(_host(gateway));
    await tester.pumpAndSettle();

    expect(find.byIcon(Icons.attach_file_rounded), findsOneWidget);
    expect(find.text('课程提纲.pdf'), findsOneWidget);
    expect(find.byIcon(Icons.star_rounded), findsOneWidget);
    expect(
      find.byKey(
        const ValueKey<String>('learn-announcement-unread-rich-announcement'),
      ),
      findsOneWidget,
    );
    expect(
      find.byKey(
        const ValueKey<String>(
          'learn-announcement-unread-cached-announcement',
        ),
      ),
      findsNothing,
    );
  });

  testWidgets(
    'loads live detail with blocks, link copy, inline image zoom, attachment save, and marks read',
    (tester) async {
      await _setViewport(tester);
      final copiedTexts = <String>[];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, (call) async {
            if (call.method == 'Clipboard.setData') {
              final args = call.arguments as Map<Object?, Object?>?;
              final text = args?['text'];
              if (text is String) {
                copiedTexts.add(text);
              }
            }
            return null;
          });
      addTearDown(
        () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(SystemChannels.platform, null),
      );

      const announcementWithAttachment = runtime_api.LearnAnnouncementDto(
        courseId: 'course-id-from-rust',
        announcementId: 'detail-announcement',
        title: '期中安排与课程群二维码',
        publisher: '课程教师',
        content: '<p>摘要</p>',
        publishedAt: '2026-09-10T08:00:00Z',
        expiresAt: null,
        read: false,
        important: true,
        favorited: false,
        expired: false,
        attachmentName: '期中复习提纲.pdf',
      );
      const imageSelector = 'img-selector-qr-1';
      const attachmentSelector = 'att-selector-1';
      final gateway = _FakeLearnDetailGateway(
        courses: const [_course],
        announcementsByCourse: <String, List<runtime_api.LearnAnnouncementDto>>{
          _course.courseId: const [announcementWithAttachment],
        },
        detailByAnnouncement: <String, LearnAnnouncementDetail>{
          announcementWithAttachment.announcementId: LearnAnnouncementDetail(
            courseId: _course.courseId,
            announcementId: announcementWithAttachment.announcementId,
            markedRead: true,
            blocks: const [
              LearnAnnouncementBlock(
                kind: 'paragraph',
                spans: [
                  LearnAnnouncementSpan(kind: 'text', text: '请访问 '),
                  LearnAnnouncementSpan(
                    kind: 'link',
                    text: '课程主页',
                    url: 'https://learn.tsinghua.edu.cn/course/guide',
                  ),
                ],
              ),
              LearnAnnouncementBlock(
                kind: 'list_item',
                spans: [
                  LearnAnnouncementSpan(kind: 'text', text: '扫码加入课程群'),
                ],
              ),
              LearnAnnouncementBlock(
                kind: 'image',
                spans: [],
                imageSelector: imageSelector,
                imageAlt: '课程群二维码',
              ),
            ],
            attachment: const LearnAnnouncementAttachment(
              selector: attachmentSelector,
              name: '期中复习提纲.pdf',
              suggestedFilename: '期中复习提纲.pdf',
              size: '2.4 MB',
            ),
          ),
        },
        imagesBySelector: <String, LearnAnnouncementImage>{
          imageSelector: LearnAnnouncementImage(
            mimeType: 'image/png',
            bytes: _valid1x1PngBytes,
          ),
        },
        downloadBytesWritten: BigInt.from(2457600),
      );

      final pickedSuggestedNames = <String>[];
      await tester.pumpWidget(
        _host(
          gateway,
          savePathPicker: (suggestedName) async {
            pickedSuggestedNames.add(suggestedName);
            return '/tmp/saved-review.pdf';
          },
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.byKey(
          const ValueKey<String>(
            'learn-announcement-unread-detail-announcement',
          ),
        ),
        findsOneWidget,
      );

      await tester.tap(
        find.byKey(
          const ValueKey<String>('learn-announcement-detail-announcement'),
        ),
      );
      await tester.pumpAndSettle();

      expect(gateway.detailRequests, hasLength(1));
      expect(gateway.detailRequests.single.courseId, _course.courseId);
      expect(
        gateway.detailRequests.single.announcementId,
        announcementWithAttachment.announcementId,
      );
      expect(
        gateway.detailRequests.single.fallbackBodyHtml,
        announcementWithAttachment.content,
      );
      expect(
        gateway.detailRequests.single.fallbackAttachmentName,
        announcementWithAttachment.attachmentName,
      );

      // Read badge updated and structured blocks rendered.
      expect(find.text('已读'), findsOneWidget);
      expect(find.textContaining('请访问 课程主页'), findsOneWidget);
      expect(find.text('•'), findsOneWidget);
      expect(find.text('扫码加入课程群'), findsOneWidget);

      // Copy safe link via link chip.
      await tester.tap(find.text('https://learn.tsinghua.edu.cn/course/guide'));
      await tester.pumpAndSettle();
      expect(copiedTexts, ['https://learn.tsinghua.edu.cn/course/guide']);
      expect(find.text('已复制链接'), findsOneWidget);

      // Inline image fetched via opaque selector and rendered with Image.memory.
      expect(gateway.imageRequests, [imageSelector]);
      expect(find.byType(Image), findsOneWidget);
      expect(find.text('课程群二维码'), findsOneWidget);

      // Tap inline image to open InteractiveViewer zoom dialog.
      await tester.tap(find.text('课程群二维码'));
      await tester.pumpAndSettle();
      expect(
        find.byKey(
          const ValueKey<String>('learn-announcement-image-zoom-dialog'),
        ),
        findsOneWidget,
      );
      expect(find.byType(InteractiveViewer), findsOneWidget);
      await tester.tap(find.byTooltip('关闭预览'));
      await tester.pumpAndSettle();

      // Attachment card renders name, size, and download action.
      final attachmentCard = find.byKey(
        const ValueKey<String>('learn-announcement-attachment-card'),
      );
      expect(attachmentCard, findsOneWidget);
      expect(
        find.descendant(of: attachmentCard, matching: find.text('期中复习提纲.pdf')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: attachmentCard, matching: find.text('2.4 MB')),
        findsOneWidget,
      );
      expect(find.text('下载保存'), findsOneWidget);

      await tester.ensureVisible(find.text('下载保存'));
      await tester.tap(find.text('下载保存'));
      await tester.pumpAndSettle();

      expect(pickedSuggestedNames, ['期中复习提纲.pdf']);
      expect(gateway.downloadRequests, [
        (selector: attachmentSelector, outputPath: '/tmp/saved-review.pdf'),
      ]);
      expect(find.textContaining('已保存附件（期中复习提纲.pdf'), findsWidgets);

      // Returning to list reflects auto-marked read state immediately.
      await tester.tap(find.byType(FHeaderAction).first);
      await tester.pumpAndSettle();
      expect(
        find.byKey(
          const ValueKey<String>(
            'learn-announcement-unread-detail-announcement',
          ),
        ),
        findsNothing,
      );
    },
  );

  testWidgets(
    'tapping favorite button updates state from Rust and reports server rejection',
    (tester) async {
      await _setViewport(tester);
      final gateway = _FakeLearnDetailGateway(
        courses: const [_course],
        announcementsByCourse: <String, List<runtime_api.LearnAnnouncementDto>>{
          _course.courseId: const [_announcement],
        },
        detailByAnnouncement: <String, LearnAnnouncementDetail>{
          _announcement.announcementId: LearnAnnouncementDetail(
            courseId: _course.courseId,
            announcementId: _announcement.announcementId,
            markedRead: true,
            blocks: const [
              LearnAnnouncementBlock(
                kind: 'paragraph',
                spans: [LearnAnnouncementSpan(kind: 'text', text: '正文内容')],
              ),
            ],
            attachment: null,
          ),
        },
      );

      await tester.pumpWidget(_host(gateway));
      await tester.pumpAndSettle();

      expect(find.byIcon(Icons.star_rounded), findsNothing);

      await tester.tap(
        find.byKey(
          const ValueKey<String>('learn-announcement-announcement-id-from-rust'),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byIcon(Icons.star_outline_rounded), findsOneWidget);
      expect(find.byTooltip('收藏公告'), findsOneWidget);

      await tester.tap(find.byTooltip('收藏公告'));
      await tester.pumpAndSettle();

      expect(gateway.favoriteRequests, [
        (
          courseId: _course.courseId,
          announcementId: _announcement.announcementId,
          favorited: true,
        ),
      ]);
      expect(find.byIcon(Icons.star_rounded), findsOneWidget);
      expect(find.byTooltip('取消收藏'), findsOneWidget);

      // Server rejection keeps state unchanged and surfaces actionable message.
      gateway.favoriteError = StateError('仅学生角色支持收藏或取消收藏课程公告');
      await tester.tap(find.byTooltip('取消收藏'));
      await tester.pumpAndSettle();

      expect(find.byIcon(Icons.star_rounded), findsOneWidget);
      expect(find.text('仅学生角色支持收藏或取消收藏课程公告'), findsWidgets);

      // Navigating back reflects the confirmed favorite star on the list card.
      await tester.tap(find.byType(FHeaderAction).first);
      await tester.pumpAndSettle();
      expect(
        find.byKey(
          const ValueKey<String>(
            'learn-announcement-favorite-announcement-id-from-rust',
          ),
        ),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'detail failure shows explicit error and retry button without fake empty state',
    (tester) async {
      await _setViewport(tester);
      final gateway = _FakeLearnDetailGateway(
        courses: const [_course],
        announcementsByCourse: <String, List<runtime_api.LearnAnnouncementDto>>{
          _course.courseId: const [_cachedAnnouncement],
        },
        detailByAnnouncement: <String, LearnAnnouncementDetail>{
          _cachedAnnouncement.announcementId: LearnAnnouncementDetail(
            courseId: _course.courseId,
            announcementId: _cachedAnnouncement.announcementId,
            markedRead: true,
            blocks: const [
              LearnAnnouncementBlock(
                kind: 'paragraph',
                spans: [LearnAnnouncementSpan(kind: 'text', text: '重试后的真实正文')],
              ),
            ],
            attachment: null,
          ),
        },
        detailError: StateError('网络学堂公告网络连接失败，请稍后重试'),
      );

      await tester.pumpWidget(_host(gateway));
      await tester.pumpAndSettle();
      await tester.tap(find.text(_cachedAnnouncement.title));
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey<String>('learn-announcement-detail-error')),
        findsOneWidget,
      );
      expect(find.text('网络学堂公告网络连接失败，请稍后重试'), findsOneWidget);
      expect(find.text('重试'), findsOneWidget);
      expect(find.text('网络学堂没有提供这条公告的正文'), findsNothing);

      gateway.detailError = null;
      await tester.tap(find.text('重试'));
      await tester.pumpAndSettle();

      expect(gateway.detailRequests, hasLength(2));
      expect(
        find.byKey(const ValueKey<String>('learn-announcement-detail-error')),
        findsNothing,
      );
      expect(find.text('重试后的真实正文'), findsOneWidget);
    },
  );

  testWidgets(
    'inline image failure supports retry and attachment download surfaces errors',
    (tester) async {
      await _setViewport(tester);
      const imageSelector = 'img-retry-selector';
      const attachmentSelector = 'att-error-selector';
      final gateway = _FakeLearnDetailGateway(
        courses: const [_course],
        announcementsByCourse: <String, List<runtime_api.LearnAnnouncementDto>>{
          _course.courseId: const [_announcement],
        },
        detailByAnnouncement: <String, LearnAnnouncementDetail>{
          _announcement.announcementId: LearnAnnouncementDetail(
            courseId: _course.courseId,
            announcementId: _announcement.announcementId,
            markedRead: true,
            blocks: const [
              LearnAnnouncementBlock(
                kind: 'image',
                spans: [],
                imageSelector: imageSelector,
                imageAlt: '课程二维码',
              ),
            ],
            attachment: const LearnAnnouncementAttachment(
              selector: attachmentSelector,
              name: '讲义.pdf',
              suggestedFilename: '讲义.pdf',
              size: '512 KB',
            ),
          ),
        },
        imageError: StateError('公告内嵌图片内容未确认，无法显示'),
        downloadError: StateError('目标文件已存在，请另选保存位置'),
      );

      await tester.pumpWidget(
        _host(gateway, savePathPicker: (_) async => '/tmp/existing.pdf'),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text(_announcement.title));
      await tester.pumpAndSettle();

      expect(find.text('公告内嵌图片内容未确认，无法显示'), findsOneWidget);
      expect(find.byType(Image), findsNothing);

      gateway.imageError = null;
      await tester.tap(find.text('重试'));
      await tester.pumpAndSettle();

      expect(gateway.imageRequests, [imageSelector, imageSelector]);
      expect(find.byType(Image), findsOneWidget);

      await tester.ensureVisible(find.text('下载保存'));
      await tester.tap(find.text('下载保存'));
      await tester.pumpAndSettle();

      expect(find.text('目标文件已存在，请另选保存位置'), findsWidgets);
    },
  );

  testWidgets('rejects a course DTO without a real course ID', (tester) async {
    await _setViewport(tester);
    final invalidCourse = runtime_api.LearnCourseDto(
      courseId: ' ',
      courseCode: null,
      title: '没有真实 ID 的课程',
      instructor: null,
      semester: null,
    );

    await tester.pumpWidget(_host(_FakeLearnGateway(courses: [invalidCourse])));
    await tester.pumpAndSettle();

    expect(
      find.byKey(const ValueKey<String>('learn-announcements-error')),
      findsOneWidget,
    );
    expect(find.text('网络学堂课程暂时无法显示，请稍后重试'), findsOneWidget);
  });

  testWidgets('offers session recovery and can retry a failed real request', (
    tester,
  ) async {
    await _setViewport(tester);
    final gateway = _FakeLearnGateway(
      courses: const [_course],
      announcementsByCourse: <String, List<runtime_api.LearnAnnouncementDto>>{
        _course.courseId: const [_announcement],
      },
      announcementError: StateError('学习平台服务会话已过期，请重新建立'),
    );
    var recoveryCalls = 0;

    await tester.pumpWidget(
      _host(gateway, onSessionExpired: () => recoveryCalls += 1),
    );
    await tester.pumpAndSettle();

    expect(
      find.byKey(const ValueKey<String>('learn-announcements-error')),
      findsOneWidget,
    );
    expect(find.text('登录后继续查看'), findsOneWidget);
    expect(find.text('登录'), findsWidgets);

    gateway.announcementError = null;
    await tester.tap(find.text('重试').first);
    await tester.pumpAndSettle();

    expect(gateway.courseCalls, 1);
    expect(gateway.announcementCalls, 2);
    expect(
      find.byKey(const ValueKey<String>('learn-announcements-ready')),
      findsOneWidget,
    );

    await tester.tap(find.text('关闭'));
    await tester.pumpAndSettle();
    expect(recoveryCalls, 0);
  });

  testWidgets('recovery action closes the dialog and invokes the callback', (
    tester,
  ) async {
    await _setViewport(tester);
    final gateway = _FakeLearnGateway(
      courseError: StateError('学习平台服务会话未建立，请重新建立'),
    );
    var recoveryCalls = 0;

    await tester.pumpWidget(
      _host(gateway, onSessionExpired: () => recoveryCalls += 1),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('登录').first);
    await tester.pumpAndSettle();

    expect(recoveryCalls, 1);
    expect(find.byType(AlertDialog), findsNothing);
  });

  testWidgets(
    'LearnAnnouncementDetailDialog wires markAnnouncementRead and setAnnouncementFavorite via ThuKitLearnActions',
    (tester) async {
      final actions = _FakeAnnouncementLearnActions();
      bool? lastRead;
      bool? lastFavorited;
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData.light(),
          home: Scaffold(
            body: LearnAnnouncementDetailDialog(
              announcement: const LearnAnnouncement(
                announcementId: 'ann-sdk-1',
                courseId: 'course-sdk-1',
                title: 'SDK 公告测试',
                publisher: '教务老师',
                publishedAt: '2026-10-01 09:00',
                content: '正文内容',
                read: false,
                important: false,
                favorited: false,
                expired: false,
              ),
              learnActions: actions,
              onStateChanged: ({bool? read, bool? favorited}) {
                if (read != null) lastRead = read;
                if (favorited != null) lastFavorited = favorited;
              },
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Auto-marked as read on open
      expect(actions.readCalls, [
        (courseId: 'course-sdk-1', announcementId: 'ann-sdk-1'),
      ]);
      expect(lastRead, isTrue);

      // Toggle favorite star
      await tester.tap(
        find.byKey(const ValueKey<String>('learn-announcement-favorite-button')),
      );
      await tester.pumpAndSettle();
      expect(actions.favoriteCalls, [
        (announcementId: 'ann-sdk-1', favorited: true),
      ]);
      expect(lastFavorited, isTrue);
    },
  );
}

Widget _host(
  LearnAnnouncementsRuntimeGateway gateway, {
  VoidCallback? onSessionExpired,
  Future<String?> Function(String suggestedName)? savePathPicker,
}) {
  return MaterialApp(
    builder: (context, child) => FTheme(
      data: FTheme.neutral.light.desktop,
      child: FToaster(child: child!),
    ),
    home: LearnAnnouncementsDialog(
      gatewayFuture: Future<LearnAnnouncementsRuntimeGateway>.value(gateway),
      onSessionExpired: onSessionExpired ?? () {},
      savePathPicker: savePathPicker,
    ),
  );
}

Future<void> _setViewport(WidgetTester tester) async {
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.binding.setSurfaceSize(const Size(1100, 900));
}


class _FakeAnnouncementLearnActions implements ThuKitLearnActions {
  final List<({String courseId, String announcementId})> readCalls = [];
  final List<({String announcementId, bool favorited})> favoriteCalls = [];

  @override
  Future<learn_sdk.LearnAnnouncementReadReceipt> markAnnouncementRead({
    required String courseId,
    required String announcementId,
  }) async {
    readCalls.add((courseId: courseId, announcementId: announcementId));
    return learn_sdk.LearnAnnouncementReadReceipt(
      courseId: courseId,
      announcementId: announcementId,
    );
  }

  @override
  Future<bool> setAnnouncementFavorite({
    required String announcementId,
    required bool favorited,
  }) async {
    favoriteCalls.add((announcementId: announcementId, favorited: favorited));
    return favorited;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError(invocation.memberName.toString());
}
