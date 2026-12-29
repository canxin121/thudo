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
  Future<provenance.ReadResult<sdk.SemesterSchedule>> semesterSchedule({
    provenance.ReadPolicy policy = provenance.ReadPolicy.preferFreshCache,
  });

  Future<provenance.ReadResult<sdk.GradeReport>> grades({
    sdk.GradeSource? source,
    provenance.ReadPolicy policy = provenance.ReadPolicy.preferFreshCache,
  });

  Future<provenance.ReadResult<sdk.ExamReport>> exams({
    provenance.ReadPolicy policy = provenance.ReadPolicy.preferFreshCache,
  });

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
  Future<provenance.ReadResult<sdk.SemesterSchedule>> semesterSchedule({
    provenance.ReadPolicy policy = provenance.ReadPolicy.preferFreshCache,
  }) => ThuKitFailure.guard(
    () => _client.registrar.semesterSchedule(policy: policy),
  );

  @override
  Future<provenance.ReadResult<sdk.GradeReport>> grades({
    sdk.GradeSource? source,
    provenance.ReadPolicy policy = provenance.ReadPolicy.preferFreshCache,
  }) => ThuKitFailure.guard(
    () => _client.registrar.grades(source: source, policy: policy),
  );

  @override
  Future<provenance.ReadResult<sdk.ExamReport>> exams({
    provenance.ReadPolicy policy = provenance.ReadPolicy.preferFreshCache,
  }) => ThuKitFailure.guard(() => _client.registrar.exams(policy: policy));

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
