import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:thukit/read.dart' as provenance;
import 'package:thukit/registrar_calendar.dart' as sdk;

import '../data/thukit_failure.dart';
import '../data/thukit_registrar_read.dart';
import 'thukit_client_provider.dart';

/// The app-scope Registrar/Calendar reader. It resolves to the one Client
/// created by [thuKitClientProvider]; offline tests override this
/// provider with a deterministic fake. Until the production route switches,
/// the legacy registrar repositories remain the only live path.
final thuKitRegistrarReadProvider =
    FutureProvider<ThuKitRegistrarRead>((ref) async {
      final client = await ref.watch(thuKitClientProvider.future);
      return ClientRegistrarRead(client);
    });

/// Message mapping for Registrar/Calendar failures shown to the user. Only
/// the SDK's structured error or the generic fallback may be rendered.
String registrarFailureMessage(Object error) => switch (error) {
  ThuKitFailure failure => thuKitErrorMessage(failure),
  _ => '教务数据读取失败，请稍后重试',
};

/// Shared lifecycle for registrar and calendar reads: the first frame and an
/// explicit refresh both delegate to the SDK; a failed refresh surfaces as an
/// error instead of keeping a stale success state silently.
abstract class _RegistrarReadController<T>
    extends AsyncNotifier<provenance.ReadResult<T>> {
  Future<void>? _refresh;
  int _generation = 0;

  /// Fixed Chinese message used when the page's session changed.
  String get changeLabel;

  Future<provenance.ReadResult<T>> load(ThuKitRegistrarRead read);

  @override
  Future<provenance.ReadResult<T>> build() async {
    final generation = ++_generation;
    _refresh = null;
    ref.onDispose(() => _generation++);
    final read = await ref.watch(thuKitRegistrarReadProvider.future);
    final result = await load(read);
    if (!ref.mounted || generation != _generation) {
      throw StateError(changeLabel);
    }
    return result;
  }

  Future<void> refresh() {
    if (_refresh != null) return _refresh!;
    if (state.isLoading) return Future<void>.value();
    final generation = _generation;
    state = const AsyncLoading();
    return _refresh = () async {
      try {
        final read = await ref.read(thuKitRegistrarReadProvider.future);
        if (!ref.mounted || generation != _generation) return;
        final result = await load(read);
        if (ref.mounted && generation == _generation) {
          state = AsyncData(result);
        }
      } on Object catch (error, stack) {
        if (ref.mounted && generation == _generation) {
          state = AsyncError(error, stack);
        }
      } finally {
        if (generation == _generation) _refresh = null;
      }
    }();
  }
}

final thuKitGradesProvider =
    AsyncNotifierProvider.autoDispose<
      ThuKitGradesController,
      provenance.ReadResult<sdk.GradeReport>
    >(ThuKitGradesController.new, retry: (_, _) => null);

class ThuKitGradesController
    extends _RegistrarReadController<sdk.GradeReport> {
  @override
  String get changeLabel => '成绩会话已改变';

  @override
  Future<provenance.ReadResult<sdk.GradeReport>> load(
    ThuKitRegistrarRead read,
  ) => read.grades();
}

final thuKitSemesterScheduleProvider =
    AsyncNotifierProvider.autoDispose<
      ThuKitSemesterScheduleController,
      provenance.ReadResult<sdk.SemesterSchedule>
    >(ThuKitSemesterScheduleController.new, retry: (_, _) => null);

class ThuKitSemesterScheduleController
    extends _RegistrarReadController<sdk.SemesterSchedule> {
  @override
  String get changeLabel => '课表会话已改变';

  @override
  Future<provenance.ReadResult<sdk.SemesterSchedule>> load(
    ThuKitRegistrarRead read,
  ) => read.semesterSchedule();
}

final thuKitExamsProvider =
    AsyncNotifierProvider.autoDispose<
      ThuKitExamsController,
      provenance.ReadResult<sdk.ExamReport>
    >(ThuKitExamsController.new, retry: (_, _) => null);

class ThuKitExamsController
    extends _RegistrarReadController<sdk.ExamReport> {
  @override
  String get changeLabel => '考试会话已改变';

  @override
  Future<provenance.ReadResult<sdk.ExamReport>> load(
    ThuKitRegistrarRead read,
  ) => read.exams();
}

final thuKitLearnTermsProvider =
    AsyncNotifierProvider.autoDispose<
      ThuKitLearnTermsController,
      provenance.ReadResult<sdk.LearnTermCalendar>
    >(ThuKitLearnTermsController.new, retry: (_, _) => null);

class ThuKitLearnTermsController
    extends _RegistrarReadController<sdk.LearnTermCalendar> {
  @override
  String get changeLabel => '学习学期会话已改变';

  @override
  Future<provenance.ReadResult<sdk.LearnTermCalendar>> load(
    ThuKitRegistrarRead read,
  ) => read.learnTerms();

  /// Reads one published school-calendar image for the user's explicit
  /// year/semester/language selection. The SDK validates the selection and
  /// returns verified bytes; Flutter never fetches the image itself.
  Future<provenance.ReadResult<sdk.SchoolCalendarImage>> loadSchoolCalendarImage({
    int? year,
    required sdk.SchoolCalendarSemester semester,
    required sdk.SchoolCalendarLanguage language,
  }) async {
    final read = await ref.read(thuKitRegistrarReadProvider.future);
    return read.schoolCalendarImage(
      year: year,
      semester: semester,
      language: language,
    );
  }
}
