import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:thudo/data/thukit_failure.dart';
import 'package:thudo/data/thukit_learn_read.dart';
import 'package:thudo/data/thukit_read.dart';
import 'package:thudo/state/thukit_learn_controller.dart';
import 'package:thukit/learn.dart' as sdk;
import 'package:thukit/read.dart' as provenance;
import 'package:thukit/thukit.dart' show LearnDiscussionDetail;

provenance.ReadMetadata _metadata() => provenance.ReadMetadata(
  source: provenance.ReadSource.live,
  freshness: provenance.CacheFreshness.notApplicable,
  observedAt: DateTime.utc(2026, 9, 26, 8),
  coverage: provenance.ReadCoverage.complete,
);

class _FakeLearnRead implements ThuKitLearnRead {
  int courseReads = 0;
  Object? Function(String operation)? failureFor;

  @override
  Future<provenance.ReadResult<sdk.LearnCourseCatalog>> courses({
    provenance.ReadPolicy policy = provenance.ReadPolicy.preferFreshCache,
  }) async {
    courseReads++;
    final failure = failureFor?.call('courses');
    if (failure != null) throw failure;
    return provenance.ReadResult(
      data: sdk.LearnCourseCatalog(semester: '2026-2027-1', courses: const []),
      metadata: _metadata(),
    );
  }

  @override
  Future<provenance.ReadResult<sdk.LearnAnnouncements>> announcements(
    sdk.LearnCourseReference course,
  ) =>
      throw UnimplementedError('course references come from a real read');

  @override
  Future<provenance.ReadResult<sdk.LearnHomeworkList>> homework(
    sdk.LearnCourseReference course,
  ) =>
      throw UnimplementedError('course references come from a real read');

  @override
  Future<provenance.ReadResult<sdk.LearnHomeworkDetail>> homeworkDetail(
    sdk.LearnHomeworkReference homework,
  ) =>
      throw UnimplementedError('homework references come from a real read');

  @override
  Future<provenance.ReadResult<sdk.LearnHomeworkGradeReport>> homeworkGrades(
    sdk.LearnCourseReference course,
  ) =>
      throw UnimplementedError('course references come from a real read');

  @override
  Future<provenance.ReadResult<sdk.LearnCourseFiles>> files(
    sdk.LearnCourseReference course,
  ) =>
      throw UnimplementedError('course references come from a real read');

  @override
  Future<provenance.ReadResult<sdk.LearnCourseFileCategories>> fileCategories(
    sdk.LearnCourseReference course,
  ) =>
      throw UnimplementedError('course references come from a real read');

  @override
  Future<provenance.ReadResult<sdk.LearnCourseDiscussions>> discussions(
    sdk.LearnCourseReference course,
  ) =>
      throw UnimplementedError('course references come from a real read');

  @override
  Future<LearnDiscussionDetail> discussionDetail({
    required String courseId,
    required String discussionSelector,
  }) =>
      throw UnimplementedError('discussion detail comes from a real read');

  @override
  Future<sdk.SavedLearnCourseFile> saveFile({
    required sdk.LearnCourseFileReference file,
    required String destinationPath,
  }) =>
      throw UnimplementedError('file references come from a real read');
}

ProviderContainer _containerFor(_FakeLearnRead read) {
  final container = ProviderContainer(
    overrides: [
      thuKitLearnReadProvider.overrideWith((ref) async => read),
    ],
  );
  addTearDown(container.dispose);
  return container;
}

void main() {
  test('the course directory loads once and refreshes explicitly', () async {
    final read = _FakeLearnRead();
    final container = _containerFor(read);

    final loaded = await container.read(thuKitLearnCoursesProvider.future);
    expect(loaded.data.semester, '2026-2027-1');
    expect(loaded.data.courses, isEmpty);
    expect(loaded.isComplete, isTrue);
    expect(read.courseReads, 1);

    await container.read(thuKitLearnCoursesProvider.notifier).refresh();
    expect(read.courseReads, 2);
  });

  test('a Learn session failure maps through the shared code table', () async {
    final read = _FakeLearnRead();
    read.failureFor = (operation) => operation == 'courses'
        ? const ThuKitFailure(service: 'learn', code: 'session_expired')
        : null;
    final container = _containerFor(read);

    Object? thrown;
    try {
      await container.read(thuKitLearnCoursesProvider.future);
    } on Object catch (error) {
      thrown = error;
    }
    expect(thrown, isA<ThuKitFailure>());
    expect(learnFailureMessage(thrown!), '登录会话已过期，请重新登录');
  });

  test('a non-structured Learn failure keeps the generic message', () {
    expect(learnFailureMessage(StateError('raw detail')), '网络学堂读取失败，请稍后重试');
  });
}
