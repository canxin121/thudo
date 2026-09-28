import 'package:tsinghua_kit/core.dart' show TsinghuaKitClient;
import 'package:tsinghua_kit/learn.dart' as sdk;
import 'package:tsinghua_kit/read.dart' as provenance;

import 'tsinghua_kit_failure.dart';

/// Narrow read surface over the SDK's Learn client.
///
/// Production wraps the single app-scope Client, and offline tests provide a
/// deterministic fake. Course-scoped follow-up reads only accept references
/// produced by this Client's latest course directory, and homework/file
/// follow-ups only accept references from the corresponding latest list.
/// Flutter never passes a free course id, homework id, or file URL, and file
/// saving only writes to a destination the user explicitly selected.
abstract interface class TsinghuaKitLearnRead {
  /// Reads the authenticated course directory. A successful new directory
  /// invalidates the selectors returned by the previous one.
  Future<provenance.ReadResult<sdk.LearnCourseCatalog>> courses();

  Future<provenance.ReadResult<sdk.LearnAnnouncements>> announcements(
    sdk.LearnCourseReference course,
  );

  Future<provenance.ReadResult<sdk.LearnHomeworkList>> homework(
    sdk.LearnCourseReference course,
  );

  Future<provenance.ReadResult<sdk.LearnHomeworkDetail>> homeworkDetail(
    sdk.LearnHomeworkReference homework,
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

  /// Saves one file from this Client's current file list to the user-selected
  /// destination. Rust validates the path and refuses to overwrite.
  Future<sdk.SavedLearnCourseFile> saveFile({
    required sdk.LearnCourseFileReference file,
    required String destinationPath,
  });
}

/// Adapts the app-scope client's Learn reader to [TsinghuaKitLearnRead]. It
/// converts SDK errors into [TsinghuaKitFailure] and never caches results
/// itself.
final class ClientLearnRead implements TsinghuaKitLearnRead {
  const ClientLearnRead(this._client);

  final TsinghuaKitClient _client;

  @override
  Future<provenance.ReadResult<sdk.LearnCourseCatalog>> courses() =>
      TsinghuaKitFailure.guard(() => _client.learn.courses());

  @override
  Future<provenance.ReadResult<sdk.LearnAnnouncements>> announcements(
    sdk.LearnCourseReference course,
  ) => TsinghuaKitFailure.guard(() => _client.learn.announcements(course));

  @override
  Future<provenance.ReadResult<sdk.LearnHomeworkList>> homework(
    sdk.LearnCourseReference course,
  ) => TsinghuaKitFailure.guard(() => _client.learn.homework(course));

  @override
  Future<provenance.ReadResult<sdk.LearnHomeworkDetail>> homeworkDetail(
    sdk.LearnHomeworkReference homework,
  ) => TsinghuaKitFailure.guard(() => _client.learn.homeworkDetail(homework));

  @override
  Future<provenance.ReadResult<sdk.LearnCourseFiles>> files(
    sdk.LearnCourseReference course,
  ) => TsinghuaKitFailure.guard(() => _client.learn.files(course));

  @override
  Future<provenance.ReadResult<sdk.LearnCourseFileCategories>> fileCategories(
    sdk.LearnCourseReference course,
  ) => TsinghuaKitFailure.guard(() => _client.learn.fileCategories(course));

  @override
  Future<provenance.ReadResult<sdk.LearnCourseDiscussions>> discussions(
    sdk.LearnCourseReference course,
  ) => TsinghuaKitFailure.guard(() => _client.learn.discussions(course));

  @override
  Future<sdk.SavedLearnCourseFile> saveFile({
    required sdk.LearnCourseFileReference file,
    required String destinationPath,
  }) => TsinghuaKitFailure.guard(
    () => _client.learn.saveFile(file: file, destinationPath: destinationPath),
  );
}
