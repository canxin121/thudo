import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:thukit/learn.dart' as sdk;
import 'package:thukit/read.dart' as provenance;

import 'package:thudo/data/thukit_failure.dart';
import 'package:thudo/data/thukit_learn_read.dart';
import 'package:thudo/features/learn_announcements/learn_announcements_page.dart';
import 'package:thudo/state/thukit_learn_controller.dart';

class _FakeCourseRef implements sdk.LearnCourseReference {
  const _FakeCourseRef(this.id);
  final String id;
}

provenance.ReadMetadata _meta({
  provenance.ReadSource source = provenance.ReadSource.live,
}) => provenance.ReadMetadata(
  source: source,
  freshness: provenance.CacheFreshness.fresh,
  observedAt: DateTime.utc(2026, 9, 25),
  coverage: provenance.ReadCoverage.complete,
);

const _courseRef1 = _FakeCourseRef('c1');
const _courseRef2 = _FakeCourseRef('c2');

const _course1 = sdk.LearnCourse(
  reference: _courseRef1,
  title: '高等数学',
  code: '10420001',
);
const _course2 = sdk.LearnCourse(
  reference: _courseRef2,
  title: '线性代数',
  code: '10420002',
);

final _announcement1 = sdk.LearnAnnouncement(
  courseId: '2026-2027-1-10420001-0',
  announcementId: 'ann-1',
  title: '期中考试安排',
  publisher: '张老师',
  content: '请各位同学按时参加期中考试。',
  publishedAt: DateTime.utc(2026, 9, 25, 2),
  isRead: false,
  isImportant: true,
  isFavorited: false,
  expired: false,
);

class _FakeLearnRead implements ThuKitLearnRead {
  _FakeLearnRead({
    this.coursesList = const [],
    this.announcementsByRef = const {},
    this.courseError,
  });

  List<sdk.LearnCourse> coursesList;
  Map<sdk.LearnCourseReference, List<sdk.LearnAnnouncement>> announcementsByRef;
  Object? courseError;
  Completer<provenance.ReadResult<sdk.LearnCourseCatalog>>? courseWaiter;
  int courseCalls = 0;
  int announcementCalls = 0;

  @override
  Future<provenance.ReadResult<sdk.LearnCourseCatalog>> courses({
    provenance.ReadPolicy policy = provenance.ReadPolicy.preferFreshCache,
  }) async {
    courseCalls++;
    if (courseWaiter != null) return courseWaiter!.future;
    if (courseError != null) throw courseError!;
    return provenance.ReadResult(
      data: sdk.LearnCourseCatalog(
        semester: '2026-2027-1',
        courses: coursesList,
      ),
      metadata: _meta(),
    );
  }

  @override
  Future<provenance.ReadResult<sdk.LearnAnnouncements>> announcements(
    sdk.LearnCourseReference course,
  ) async {
    announcementCalls++;
    return provenance.ReadResult(
      data: sdk.LearnAnnouncements(
        items: announcementsByRef[course] ?? const [],
      ),
      metadata: _meta(),
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError(invocation.memberName.toString());
}

class _FakeAnnouncementLearnActions implements ThuKitLearnActions {
  final List<({String courseId, String announcementId})> readCalls = [];
  final List<({String announcementId, bool favorited})> favoriteCalls = [];

  @override
  Future<sdk.LearnAnnouncementReadReceipt> markAnnouncementRead({
    required String courseId,
    required String announcementId,
  }) async {
    readCalls.add((courseId: courseId, announcementId: announcementId));
    return sdk.LearnAnnouncementReadReceipt(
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

Widget _host(
  _FakeLearnRead read, {
  VoidCallback? onSessionExpired,
  ThuKitLearnActions? learnActions,
  LearnAnnouncementDetailLoader? detailLoader,
  LearnAnnouncementAttachmentDownloader? attachmentDownloader,
  Future<String?> Function(String suggestedName)? savePathPicker,
}) {
  return ProviderScope(
    overrides: [thuKitLearnReadProvider.overrideWith((ref) async => read)],
    child: MaterialApp(
      builder: (context, child) => FTheme(
        data: FTheme.neutral.light.desktop,
        child: FToaster(child: child!),
      ),
      home: LearnAnnouncementsDialog(
        onSessionExpired: onSessionExpired ?? () {},
        learnActions: learnActions,
        detailLoader: detailLoader,
        attachmentDownloader: attachmentDownloader,
        savePathPicker: savePathPicker,
      ),
    ),
  );
}

Future<void> _setViewport(WidgetTester tester) async {
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.binding.setSurfaceSize(const Size(1100, 900));
}

void main() {
  test('maps SDK and protocol failures to safe actionable messages', () {
    expect(
      learnAnnouncementsErrorMessage(
        const ThuKitFailure(service: 'learn', code: 'session_expired'),
      ),
      '网络学堂服务会话已过期，请重新建立',
    );
    expect(
      learnAnnouncementsErrorMessage(
        const ThuKitFailure(service: 'learn', code: 'unauthenticated'),
      ),
      '网络学堂服务会话未建立，请重新建立',
    );
    expect(
      learnAnnouncementsErrorMessage(StateError('learn course list failed')),
      '网络学堂课程暂时无法显示，请稍后重试',
    );
    expect(
      learnAnnouncementsErrorMessage(StateError('network transport failed')),
      '网络学堂网络连接失败，请稍后重试',
    );
  });

  testWidgets('keeps loading visible until SDK courses arrive', (tester) async {
    await _setViewport(tester);
    final waiter = Completer<provenance.ReadResult<sdk.LearnCourseCatalog>>();
    final read = _FakeLearnRead()..courseWaiter = waiter;
    await tester.pumpWidget(_host(read));
    await tester.pump();
    expect(
      find.byKey(const ValueKey<String>('learn-announcements-loading')),
      findsOneWidget,
    );

    waiter.complete(
      provenance.ReadResult(
        data: sdk.LearnCourseCatalog(semester: '2026-2027-1', courses: const []),
        metadata: _meta(),
      ),
    );
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey<String>('learn-announcements-empty-courses')),
      findsOneWidget,
    );
  });

  testWidgets('confirms an authenticated empty announcement list', (
    tester,
  ) async {
    await _setViewport(tester);
    final read = _FakeLearnRead(
      coursesList: const [_course1],
      announcementsByRef: const {_courseRef1: []},
    );
    await tester.pumpWidget(_host(read));
    await tester.pumpAndSettle();
    expect(
      find.byKey(
        const ValueKey<String>('learn-announcements-empty'),
      ),
      findsOneWidget,
    );
  });

  testWidgets('renders announcements and opens detail with attachment download', (
    tester,
  ) async {
    await _setViewport(tester);
    final read = _FakeLearnRead(
      coursesList: const [_course1, _course2],
      announcementsByRef: {
        _courseRef1: [_announcement1],
        _courseRef2: const [],
      },
    );
    final actions = _FakeAnnouncementLearnActions();
    final downloads = <(String, String, String)>[];

    await tester.pumpWidget(
      _host(
        read,
        learnActions: actions,
        savePathPicker: (_) async => '/tmp/exam_guide.pdf',
        detailLoader: ({
          required String courseId,
          required String announcementId,
          String? fallbackBodyHtml,
          String? fallbackAttachmentName,
        }) async => {
          'course_id': courseId,
          'announcement_id': announcementId,
          'marked_read': true,
          'blocks': [
            {
              'kind': 'paragraph',
              'spans': [
                {'kind': 'text', 'text': '期中考试时间为下周三上午。'},
              ],
            },
          ],
          'attachment': {
            'selector': 'att-sel-1',
            'name': 'exam_guide.pdf',
            'suggested_filename': 'exam_guide.pdf',
            'size': '256 KB',
          },
        },
        attachmentDownloader: ({
          required String courseId,
          required String announcementId,
          required String savePath,
        }) async {
          downloads.add((courseId, announcementId, savePath));
          return sdk.LearnAttachmentDownload(
            courseId: courseId,
            announcementId: announcementId,
            fileName: 'exam_guide.pdf',
            savePath: savePath,
            bytesWritten: BigInt.from(2048),
            generatedAt: '2026-09-25T02:00:00Z',
            source: 'live',
            status: 'ready',
          );
        },
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('期中考试安排'), findsOneWidget);
    await tester.tap(find.text('期中考试安排'));
    await tester.pumpAndSettle();

    expect(find.text('期中考试时间为下周三上午。'), findsOneWidget);
    expect(find.text('exam_guide.pdf'), findsOneWidget);

    await tester.tap(
      find.byKey(const ValueKey<String>('learn-announcement-attachment-download')),
    );
    await tester.pumpAndSettle();

    expect(downloads, hasLength(1));
    expect(downloads.first.$3, '/tmp/exam_guide.pdf');
    expect(find.textContaining('已保存附件'), findsAtLeastNWidgets(1));
  });

  testWidgets('offers session recovery and retries after failure', (
    tester,
  ) async {
    await _setViewport(tester);
    final read = _FakeLearnRead(
      coursesList: const [_course1],
      announcementsByRef: {
        _courseRef1: [_announcement1],
      },
      courseError: const ThuKitFailure(
        service: 'learn',
        code: 'session_expired',
      ),
    );
    var recoveryCalls = 0;

    await tester.pumpWidget(
      _host(read, onSessionExpired: () => recoveryCalls++),
    );
    await tester.pumpAndSettle();

    expect(
      find.byKey(const ValueKey<String>('learn-announcements-error')),
      findsOneWidget,
    );
    expect(find.text('登录后继续查看'), findsOneWidget);
    read.courseError = null;
    await tester.tap(find.text('重试'));
    await tester.pumpAndSettle();
    expect(find.text('期中考试安排'), findsOneWidget);
    expect(recoveryCalls, 0);
  });

  testWidgets(
    'LearnAnnouncementDetailDialog wires markAnnouncementRead and setAnnouncementFavorite via ThuKitLearnActions',
    (tester) async {
      final actions = _FakeAnnouncementLearnActions();
      bool? lastRead;
      bool? lastFavorited;
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            theme: ThemeData.light(),
            home: Scaffold(
              body: LearnAnnouncementDetailDialog(
                announcement: const LearnAnnouncementView(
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
                detailLoader: ({
                  required String courseId,
                  required String announcementId,
                  String? fallbackBodyHtml,
                  String? fallbackAttachmentName,
                }) async => {
                  'course_id': courseId,
                  'announcement_id': announcementId,
                  'marked_read': false,
                  'blocks': [
                    {
                      'kind': 'paragraph',
                      'spans': [
                        {'kind': 'text', 'text': '正文内容'},
                      ],
                    },
                  ],
                },
                onStateChanged: ({bool? read, bool? favorited}) {
                  if (read != null) lastRead = read;
                  if (favorited != null) lastFavorited = favorited;
                },
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(actions.readCalls, [
        (courseId: 'course-sdk-1', announcementId: 'ann-sdk-1'),
      ]);
      expect(lastRead, isTrue);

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
