import 'package:thukit/core.dart' show ThuKitClient;
import 'package:thukit/read.dart' as provenance;
import 'package:thukit/registrar_calendar.dart' as sdk;

import 'thukit_failure.dart';

/// Narrow read surface over the SDK's Registrar and Calendar clients.
///
/// Production wraps the single app-scope Client, and offline tests provide a
/// deterministic fake. The registrar domain reads (grades, semester
/// schedule, exams) currently take no cache policy: the Rust runtime owns
/// their cache behavior until the SDK exposes an explicit policy parameter.
/// The App must not emulate or reimplement that policy.
abstract interface class ThuKitRegistrarRead {
  Future<provenance.ReadResult<sdk.SemesterSchedule>> semesterSchedule();

  Future<provenance.ReadResult<sdk.GradeReport>> grades({
    sdk.GradeSource? source,
  });

  Future<provenance.ReadResult<sdk.ExamReport>> exams();

  Future<provenance.ReadResult<sdk.LearnTermCalendar>> learnTerms();

  Future<provenance.ReadResult<sdk.SchoolCalendarImage>> schoolCalendarImage({
    int? year,
    required sdk.SchoolCalendarSemester semester,
    required sdk.SchoolCalendarLanguage language,
  });
}

/// Adapts the app-scope client's Registrar and Calendar clients to
/// [ThuKitRegistrarRead]. It converts SDK errors into
/// [ThuKitFailure] and never caches results itself.
final class ClientRegistrarRead implements ThuKitRegistrarRead {
  const ClientRegistrarRead(this._client);

  final ThuKitClient _client;

  @override
  Future<provenance.ReadResult<sdk.SemesterSchedule>> semesterSchedule() =>
      ThuKitFailure.guard(() => _client.registrar.semesterSchedule());

  @override
  Future<provenance.ReadResult<sdk.GradeReport>> grades({
    sdk.GradeSource? source,
  }) => ThuKitFailure.guard(() => _client.registrar.grades(source: source));

  @override
  Future<provenance.ReadResult<sdk.ExamReport>> exams() =>
      ThuKitFailure.guard(() => _client.registrar.exams());

  @override
  Future<provenance.ReadResult<sdk.LearnTermCalendar>> learnTerms() =>
      ThuKitFailure.guard(() => _client.calendar.learnTerms());

  @override
  Future<provenance.ReadResult<sdk.SchoolCalendarImage>> schoolCalendarImage({
    int? year,
    required sdk.SchoolCalendarSemester semester,
    required sdk.SchoolCalendarLanguage language,
  }) => ThuKitFailure.guard(
    () => _client.calendar.schoolCalendarImage(
      year: year,
      semester: semester,
      language: language,
    ),
  );
}
