import 'package:thukit/core.dart' show ThuKitClient;
import 'package:thukit/learn.dart' as sdk;
import 'package:thukit/read.dart' as provenance;
import 'package:thukit/thukit.dart' show LearnDiscussionDetail;

import 'thukit_failure.dart';

/// Narrow read surface over the SDK's Learn client.
///
/// Production wraps the single app-scope Client, and offline tests provide a
/// deterministic fake. Course-scoped follow-up reads only accept references
/// produced by this Client's latest course directory, and homework/file
/// follow-ups only accept references from the corresponding latest list.
/// Flutter never passes a free course id, homework id, or file URL, and file
/// saving only writes to a destination the user explicitly selected.
abstract interface class ThuKitLearnRead {
  /// Reads the authenticated course directory. A successful new directory
  /// invalidates the selectors returned by the previous one.
  Future<provenance.ReadResult<sdk.LearnCourseCatalog>> courses({
    provenance.ReadPolicy policy = provenance.ReadPolicy.preferFreshCache,
  });

  Future<provenance.ReadResult<sdk.LearnAnnouncements>> announcements(
    sdk.LearnCourseReference course,
  );

  Future<provenance.ReadResult<sdk.LearnHomeworkList>> homework(
    sdk.LearnCourseReference course,
  );

  Future<provenance.ReadResult<sdk.LearnHomeworkDetail>> homeworkDetail(
    sdk.LearnHomeworkReference homework,
  );

  Future<provenance.ReadResult<sdk.LearnHomeworkGradeReport>> homeworkGrades(
    sdk.LearnCourseReference course,
  );

  Future<provenance.ReadResult<sdk.LearnCourseFiles>> files(
    sdk.LearnCourseReference course,
  );

  Future<provenance.ReadResult<sdk.LearnCourseFileCategories>> fileCategories(
    sdk.LearnCourseReference course,
  );

  Future<provenance.ReadResult<sdk.LearnCourseDiscussions>> discussions(
    sdk.LearnCourseReference course,
  );

  /// Reads one course discussion topic and its replies.
  ///
  /// [discussionSelector] matches [sdk.LearnCourseDiscussion.selector].
  Future<LearnDiscussionDetail> discussionDetail({
    required String courseId,
    required String discussionSelector,
  });

  /// Saves one file from this Client's current file list to the user-selected
  /// destination. Rust validates the path and refuses to overwrite.
  Future<sdk.SavedLearnCourseFile> saveFile({
    required sdk.LearnCourseFileReference file,
    required String destinationPath,
  });
}

/// Adapts the app-scope client's Learn reader to [ThuKitLearnRead]. It
/// converts SDK errors into [ThuKitFailure] and never caches results
/// itself.
final class ClientLearnRead implements ThuKitLearnRead {
  const ClientLearnRead(this._client);

  final ThuKitClient _client;

  @override
  Future<provenance.ReadResult<sdk.LearnCourseCatalog>> courses({
    provenance.ReadPolicy policy = provenance.ReadPolicy.preferFreshCache,
  }) => ThuKitFailure.guard(() => _client.learn.courses(policy: policy));

  @override
  Future<provenance.ReadResult<sdk.LearnAnnouncements>> announcements(
    sdk.LearnCourseReference course,
  ) => ThuKitFailure.guard(() => _client.learn.announcements(course));

  @override
  Future<provenance.ReadResult<sdk.LearnHomeworkList>> homework(
    sdk.LearnCourseReference course,
  ) => ThuKitFailure.guard(() => _client.learn.homework(course));

  @override
  Future<provenance.ReadResult<sdk.LearnHomeworkDetail>> homeworkDetail(
    sdk.LearnHomeworkReference homework,
  ) => ThuKitFailure.guard(() => _client.learn.homeworkDetail(homework));

  @override
  Future<provenance.ReadResult<sdk.LearnHomeworkGradeReport>> homeworkGrades(
    sdk.LearnCourseReference course,
  ) => ThuKitFailure.guard(() => _client.learn.homeworkGrades(course));

  @override
  Future<provenance.ReadResult<sdk.LearnCourseFiles>> files(
    sdk.LearnCourseReference course,
  ) => ThuKitFailure.guard(() => _client.learn.files(course));

  @override
  Future<provenance.ReadResult<sdk.LearnCourseFileCategories>> fileCategories(
    sdk.LearnCourseReference course,
  ) => ThuKitFailure.guard(() => _client.learn.fileCategories(course));

  @override
  Future<provenance.ReadResult<sdk.LearnCourseDiscussions>> discussions(
    sdk.LearnCourseReference course,
  ) => ThuKitFailure.guard(() => _client.learn.discussions(course));

  @override
  Future<LearnDiscussionDetail> discussionDetail({
    required String courseId,
    required String discussionSelector,
  }) => ThuKitFailure.guard(
    () => _client.learn.discussionDetail(
      courseId: courseId,
      discussionSelector: discussionSelector,
    ),
  );

  @override
  Future<sdk.SavedLearnCourseFile> saveFile({
    required sdk.LearnCourseFileReference file,
    required String destinationPath,
  }) => ThuKitFailure.guard(
    () => _client.learn.saveFile(file: file, destinationPath: destinationPath),
  );
}
