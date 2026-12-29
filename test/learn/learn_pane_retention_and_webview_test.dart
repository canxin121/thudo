import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:thukit/core.dart' as core;
import 'package:thukit/learn.dart' as sdk;
import 'package:thukit/read.dart' as provenance;
import 'package:thukit/thukit.dart' show LearnDiscussionDetail;
import 'package:thudo/app.dart' show buildWorkspaceFeatureForTest;
import 'package:thudo/core/core.dart';
import 'package:thudo/data/thukit_failure.dart';
import 'package:thudo/data/thukit_learn_read.dart';
import 'package:thudo/data/thukit_workspace_adapter.dart';
import 'package:thudo/features/learn_homework/learn_course_homework_dialog.dart';
import 'package:thudo/features/services/service_models.dart';
import 'package:thudo/features/services/service_workspace_page.dart';
import 'package:thudo/features/services/widgets/service_feature_frame.dart';
import 'package:thudo/state/thukit_learn_controller.dart';

class _CourseRef implements sdk.LearnCourseReference {
  const _CourseRef(this.id);
  final String id;
}

class _HomeworkRef implements sdk.LearnHomeworkReference {
  const _HomeworkRef(this.id);
  final String id;
}

provenance.ReadMetadata _liveMeta() => provenance.ReadMetadata(
  source: provenance.ReadSource.live,
  freshness: provenance.CacheFreshness.fresh,
  observedAt: DateTime.utc(2026, 12, 21, 13, 50),
  coverage: provenance.ReadCoverage.complete,
);

class _FakeLearnClient implements sdk.LearnClient {
  _FakeLearnClient(this._courses);

  final List<sdk.LearnCourse> _courses;

  @override
  Future<provenance.ReadResult<sdk.LearnCourseCatalog>> courses({
    provenance.ReadPolicy? policy,
  }) async => provenance.ReadResult(
    data: sdk.LearnCourseCatalog(semester: '2026-2027-1', courses: _courses),
    metadata: _liveMeta(),
  );

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeThuKitClient implements core.ThuKitClient {
  _FakeThuKitClient(List<sdk.LearnCourse> courses)
    : learn = _FakeLearnClient(courses);

  @override
  final sdk.LearnClient learn;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _CountingLearnRead implements ThuKitLearnRead {
  _CountingLearnRead(this.catalogCourses);

  final List<sdk.LearnCourse> catalogCourses;
  int coursesCalls = 0;
  int homeworkGradeCalls = 0;
  final List<String> homeworkCoursesRequested = <String>[];

  @override
  Future<provenance.ReadResult<sdk.LearnCourseCatalog>> courses({
    provenance.ReadPolicy policy = provenance.ReadPolicy.preferFreshCache,
  }) async {
    coursesCalls++;
    return provenance.ReadResult(
      data: sdk.LearnCourseCatalog(
        semester: '2026-2027-1',
        courses: catalogCourses,
      ),
      metadata: _liveMeta(),
    );
  }

  @override
  Future<provenance.ReadResult<sdk.LearnHomeworkGradeReport>> homeworkGrades(
    sdk.LearnCourseReference course,
  ) async {
    homeworkGradeCalls++;
    final courseId = (course as _CourseRef).id;
    homeworkCoursesRequested.add(courseId);
    final item = sdk.LearnHomework(
      reference: _HomeworkRef('hw-$courseId'),
      title: '作业-$courseId',
      state: sdk.LearnHomeworkState.pending,
      dueAt: DateTime.utc(2026, 12, 30, 15, 59),
      detailAvailable: true,
    );
    return provenance.ReadResult(
      data: sdk.LearnHomeworkGradeReport(
        totalCount: 1,
        gradedCount: 0,
        numericGradedCount: 0,
        items: [item],
      ),
      metadata: _liveMeta(),
    );
  }

  @override
  Future<provenance.ReadResult<sdk.LearnHomeworkList>> homework(
    sdk.LearnCourseReference course,
  ) async => throw UnimplementedError();

  @override
  Future<provenance.ReadResult<sdk.LearnHomeworkDetail>> homeworkDetail(
    sdk.LearnHomeworkReference homework,
  ) async => provenance.ReadResult(
    data: sdk.LearnHomeworkDetail(
      description: '请提交 PDF 报告',
      attachments: const [],
    ),
    metadata: _liveMeta(),
  );

  @override
  Future<provenance.ReadResult<sdk.LearnAnnouncements>> announcements(
    sdk.LearnCourseReference course,
  ) async => provenance.ReadResult(
    data: sdk.LearnAnnouncements(items: const []),
    metadata: _liveMeta(),
  );

  @override
  Future<provenance.ReadResult<sdk.LearnCourseFiles>> files(
    sdk.LearnCourseReference course,
  ) async => provenance.ReadResult(
    data: sdk.LearnCourseFiles(
      items: const [],
      coverage: provenance.ReadCoverage.complete,
    ),
    metadata: _liveMeta(),
  );

  @override
  Future<provenance.ReadResult<sdk.LearnCourseFileCategories>> fileCategories(
    sdk.LearnCourseReference course,
  ) async => provenance.ReadResult(
    data: sdk.LearnCourseFileCategories(items: const []),
    metadata: _liveMeta(),
  );

  @override
  Future<provenance.ReadResult<sdk.LearnCourseDiscussions>> discussions(
    sdk.LearnCourseReference course,
  ) async => provenance.ReadResult(
    data: sdk.LearnCourseDiscussions(
      items: const [],
      coverage: provenance.ReadCoverage.complete,
    ),
    metadata: _liveMeta(),
  );

  @override
  Future<LearnDiscussionDetail> discussionDetail({
    required String courseId,
    required String discussionSelector,
  }) async => throw UnimplementedError();

  @override
  Future<sdk.SavedLearnCourseFile> saveFile({
    required sdk.LearnCourseFileReference file,
    required String destinationPath,
  }) async => throw UnimplementedError();
}

class _ContextMismatchOnceLearnRead extends _CountingLearnRead {
  _ContextMismatchOnceLearnRead(sdk.LearnCourse freshCourse)
    : super([freshCourse]);

  bool _failedOnce = false;

  @override
  Future<provenance.ReadResult<sdk.LearnHomeworkGradeReport>> homeworkGrades(
    sdk.LearnCourseReference course,
  ) async {
    if (!_failedOnce && (course as _CourseRef).id == 'ref-stale') {
      _failedOnce = true;
      homeworkGradeCalls++;
      throw const ThuKitFailure(service: 'learn', code: 'context_mismatch');
    }
    return super.homeworkGrades(course);
  }
}

void main() {
  tearDown(() {
    AppWebViewBridge.instance.reset();
  });

  testWidgets(
    'visiting more than 12 course panes evicts LRU pane without remounting surviving panes',
    (tester) async {
      tester.view.physicalSize = const Size(1400, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final courses = List<sdk.LearnCourse>.generate(
        14,
        (index) => sdk.LearnCourse(
          reference: _CourseRef('ref-$index'),
          code: '606800${index.toString().padLeft(2, '0')}',
          title: '测试课程 $index',
          instructor: '教师 $index',
          semester: '2026-2027-1',
        ),
      );
      final read = _CountingLearnRead(courses);
      final adapter = ThuKitWorkspaceAdapter(_FakeThuKitClient(courses));
      final service = ServiceItem(
        id: 'learn',
        title: '网络学堂',
        category: ServiceCategory.values.first,
        capabilities: const ['read_courses'],
      );
      const feature = ServiceFeature(
        'read_courses',
        '我的课程',
        Icons.menu_book_outlined,
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [thuKitLearnReadProvider.overrideWith((_) async => read)],
          child: MaterialApp(
            theme: ThudoTheme.dark(),
            home: FTheme(
              data: FTheme.neutral.dark.desktop,
              platform: .macOS,
              child: Scaffold(
                body: ServicePageScope(
                  child: Builder(
                    builder: (context) => buildWorkspaceFeatureForTest(
                    context,
                    adapter,
                    service,
                    feature,
                    () {},
                    () {},
                  ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Course 0 is selected initially.
      expect(read.homeworkGradeCalls, 1);

      // Click through courses 1..13 (14 total > _maxRetainedDetailPanes = 12).
      for (var i = 1; i < courses.length; i++) {
        final callsBefore = read.homeworkGradeCalls;
        final finder = find.text('测试课程 $i').first;
        await tester.ensureVisible(finder);
        await tester.tap(finder);
        await tester.pumpAndSettle();

        // Visiting each new course (including #13 and #14 after eviction)
        // must mount ONLY that 1 newly opened pane — never remount all 12.
        expect(
          read.homeworkGradeCalls - callsBefore,
          1,
          reason: 'Course $i triggered unexpected sibling pane remounts',
        );
      }
      expect(read.homeworkGradeCalls, 14);
      expect(find.text('当前页面上下文已变更，请刷新后重试'), findsNothing);
      expect(find.byType(IndexedStack), findsWidgets);

      // Open a homework detail inside the retained IndexedStack pane and tap
      // 学堂作业页 to verify WebView navigation works cleanly from embedded panes.
      final requestedUrls = <String>[];
      AppWebViewBridge.instance.registerSessionLoader((targetUrl) async {
        requestedUrls.add(targetUrl);
        return CampusWebViewSession(
          targetUrl: targetUrl,
          cookies: const [],
          authenticated: true,
        );
      });
      AppWebViewBridge.instance.configureTestingOverrides(
        webViewBuilder: (context, webViewContext) =>
            Text('webview:${webViewContext.session.targetUrl}'),
      );

      await tester.tap(find.text('作业-ref-13').first);
      await tester.pumpAndSettle();
      expect(find.text('请提交 PDF 报告'), findsOneWidget);

      await tester.tap(find.text('学堂作业页').first);
      await tester.pumpAndSettle();
      expect(requestedUrls, hasLength(1));
      expect(
        requestedUrls.single,
        'https://learn.tsinghua.edu.cn/f/wlxt/kczy/zy/student/beforePageList?wlkcid=60680013',
      );
    },
  );

  testWidgets(
    'LearnCourseHomeworkDialog transparently re-resolves once on learn:context_mismatch',
    (tester) async {
      final course = sdk.LearnCourse(
        reference: const _CourseRef('ref-stale'),
        code: '60680051',
        title: '马克思主义与当代科技',
        instructor: '陈艺文',
        semester: '2026-2027-1',
      );
      final freshCourse = sdk.LearnCourse(
        reference: const _CourseRef('ref-fresh'),
        code: '60680051',
        title: '马克思主义与当代科技',
        instructor: '陈艺文',
        semester: '2026-2027-1',
      );
      final read = _ContextMismatchOnceLearnRead(freshCourse);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [thuKitLearnReadProvider.overrideWith((_) async => read)],
          child: MaterialApp(
            theme: ThudoTheme.dark(),
            home: FTheme(
              data: FTheme.neutral.dark.desktop,
              platform: .macOS,
              child: Scaffold(
                body: LearnCourseHomeworkDialog(
                  course: course,
                  onSessionExpired: () {},
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(read.coursesCalls, 1);
      expect(read.homeworkGradeCalls, 2);
      expect(find.text('当前页面上下文已变更，请刷新后重试'), findsNothing);
      expect(find.text('作业-ref-fresh'), findsOneWidget);
    },
  );

  testWidgets(
    'LearnCourseHomeworkDialog opens course homework list WebView URL',
    (tester) async {
      final requestedUrls = <String>[];
      AppWebViewBridge.instance.registerSessionLoader((targetUrl) async {
        requestedUrls.add(targetUrl);
        return CampusWebViewSession(
          targetUrl: targetUrl,
          cookies: const [],
          authenticated: true,
        );
      });
      AppWebViewBridge.instance.configureTestingOverrides(
        webViewBuilder: (context, webViewContext) =>
            Text('webview:${webViewContext.session.targetUrl}'),
      );

      final course = sdk.LearnCourse(
        reference: const _CourseRef('ref-marx'),
        code: '60680051',
        title: '马克思主义与当代科技',
        instructor: '陈艺文',
        semester: '2026-2027-1',
      );
      final read = _CountingLearnRead([course]);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [thuKitLearnReadProvider.overrideWith((_) async => read)],
          child: MaterialApp(
            theme: ThudoTheme.dark(),
            home: FTheme(
              data: FTheme.neutral.dark.desktop,
              platform: .macOS,
              child: Scaffold(
                body: LearnCourseHomeworkDialog(
                  course: course,
                  onSessionExpired: () {},
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('学堂作业页'));
      await tester.pumpAndSettle();

      expect(requestedUrls, hasLength(1));
      expect(
        requestedUrls.single,
        'https://learn.tsinghua.edu.cn/f/wlxt/kczy/zy/student/beforePageList?wlkcid=60680051',
      );
    },
  );
}
