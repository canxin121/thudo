import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shuimuli/data/campus_runtime.dart';
import 'package:shuimuli/features/learn_announcements/learn_announcements_page.dart';
import 'package:shuimuli/src/rust/api/runtime.dart' as runtime_api;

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
    expect(find.text('网络学堂已确认该课程的公告列表为空'), findsOneWidget);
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
    expect(find.textContaining('重要'), findsOneWidget);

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
    expect(find.text('公告列表：已验证缓存'), findsOneWidget);
    await tester.tap(find.text(_cachedAnnouncement.title));
    await tester.pumpAndSettle();

    expect(find.text('当前为已验证缓存，公告正文未持久化；建立网络学堂会话后刷新可查看正文。'), findsOneWidget);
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
    'states that unproven detail and attachment operations are unavailable',
    (tester) async {
      await _setViewport(tester);
      final gateway = _FakeLearnGateway(
        courses: const [_course],
        announcementsByCourse: <String, List<runtime_api.LearnAnnouncementDto>>{
          _course.courseId: const [_announcement],
        },
      );

      await tester.pumpWidget(_host(gateway));
      await tester.pumpAndSettle();
      await tester.tap(find.text(_announcement.title));
      await tester.pumpAndSettle();

      expect(find.text('当前公告支持阅读；收藏、已读和附件功能暂不可用。'), findsOneWidget);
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
    expect(find.text('网络学堂服务会话已过期，请重新建立'), findsOneWidget);
    expect(find.text('重新建立会话'), findsOneWidget);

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
    await tester.tap(find.text('重新建立会话'));
    await tester.pumpAndSettle();

    expect(recoveryCalls, 1);
    expect(find.byType(AlertDialog), findsNothing);
  });
}

Widget _host(
  LearnAnnouncementsRuntimeGateway gateway, {
  VoidCallback? onSessionExpired,
}) {
  return MaterialApp(
    home: LearnAnnouncementsDialog(
      gatewayFuture: Future<LearnAnnouncementsRuntimeGateway>.value(gateway),
      onSessionExpired: onSessionExpired ?? () {},
    ),
  );
}

Future<void> _setViewport(WidgetTester tester) async {
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.binding.setSurfaceSize(const Size(1100, 900));
}
