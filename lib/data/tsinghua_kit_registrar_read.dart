import 'package:tsinghua_kit/core.dart' show TsinghuaKitClient;
import 'package:tsinghua_kit/read.dart' as provenance;
import 'package:tsinghua_kit/registrar_calendar.dart' as sdk;

import 'tsinghua_kit_failure.dart';

/// Narrow read surface over the SDK's Registrar and Calendar clients.
///
/// Production wraps the single app-scope Client, and offline tests provide a
/// deterministic fake. The registrar domain reads (grades, semester
/// schedule, exams) currently take no cache policy: the Rust runtime owns
/// their cache behavior until the SDK exposes an explicit policy parameter.
/// The App must not emulate or reimplement that policy.
abstract interface class TsinghuaKitRegistrarRead {
  Future<provenance.ReadResult<sdk.SemesterSchedule>> semesterSchedule();

  Future<provenance.ReadResult<sdk.GradeReport>> grades();

  Future<provenance.ReadResult<sdk.ExamReport>> exams();

  Future<provenance.ReadResult<sdk.LearnTermCalendar>> learnTerms();

  Future<provenance.ReadResult<sdk.SchoolCalendarImage>> schoolCalendarImage({
    int? year,
    required sdk.SchoolCalendarSemester semester,
    required sdk.SchoolCalendarLanguage language,
  });
}

/// Adapts the app-scope client's Registrar and Calendar clients to
/// [TsinghuaKitRegistrarRead]. It converts SDK errors into
/// [TsinghuaKitFailure] and never caches results itself.
final class ClientRegistrarRead implements TsinghuaKitRegistrarRead {
  const ClientRegistrarRead(this._client);

  final TsinghuaKitClient _client;

  @override
  Future<provenance.ReadResult<sdk.SemesterSchedule>> semesterSchedule() =>
      TsinghuaKitFailure.guard(() => _client.registrar.semesterSchedule());

  @override
  Future<provenance.ReadResult<sdk.GradeReport>> grades() =>
      TsinghuaKitFailure.guard(() => _client.registrar.grades());

  @override
  Future<provenance.ReadResult<sdk.ExamReport>> exams() =>
      TsinghuaKitFailure.guard(() => _client.registrar.exams());

  @override
  Future<provenance.ReadResult<sdk.LearnTermCalendar>> learnTerms() =>
      TsinghuaKitFailure.guard(() => _client.calendar.learnTerms());

  @override
  Future<provenance.ReadResult<sdk.SchoolCalendarImage>> schoolCalendarImage({
    int? year,
    required sdk.SchoolCalendarSemester semester,
    required sdk.SchoolCalendarLanguage language,
  }) => TsinghuaKitFailure.guard(
    () => _client.calendar.schoolCalendarImage(
      year: year,
      semester: semester,
      language: language,
    ),
  );
}
