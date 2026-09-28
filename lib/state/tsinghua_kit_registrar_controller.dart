import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tsinghua_kit/read.dart' as provenance;
import 'package:tsinghua_kit/registrar_calendar.dart' as sdk;

import '../data/tsinghua_kit_failure.dart';
import '../data/tsinghua_kit_registrar_read.dart';
import 'tsinghua_kit_client_provider.dart';

/// The app-scope Registrar/Calendar reader. It resolves to the one Client
/// created by [tsinghuaKitClientProvider]; offline tests override this
/// provider with a deterministic fake. Until the production route switches,
/// the legacy registrar repositories remain the only live path.
final tsinghuaKitRegistrarReadProvider =
    FutureProvider<TsinghuaKitRegistrarRead>((ref) async {
      final client = await ref.watch(tsinghuaKitClientProvider.future);
      return ClientRegistrarRead(client);
    });

/// Message mapping for Registrar/Calendar failures shown to the user. Only
/// the SDK's structured error or the generic fallback may be rendered.
String registrarFailureMessage(Object error) => switch (error) {
  TsinghuaKitFailure failure => tsinghuaKitErrorMessage(failure),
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

  Future<provenance.ReadResult<T>> load(TsinghuaKitRegistrarRead read);

  @override
  Future<provenance.ReadResult<T>> build() async {
    final generation = ++_generation;
    _refresh = null;
    ref.onDispose(() => _generation++);
    final read = await ref.watch(tsinghuaKitRegistrarReadProvider.future);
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
        final read = await ref.read(tsinghuaKitRegistrarReadProvider.future);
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

final tsinghuaKitGradesProvider =
    AsyncNotifierProvider.autoDispose<
      TsinghuaKitGradesController,
      provenance.ReadResult<sdk.GradeReport>
    >(TsinghuaKitGradesController.new, retry: (_, _) => null);

class TsinghuaKitGradesController
    extends _RegistrarReadController<sdk.GradeReport> {
  @override
  String get changeLabel => '成绩会话已改变';

  @override
  Future<provenance.ReadResult<sdk.GradeReport>> load(
    TsinghuaKitRegistrarRead read,
  ) => read.grades();
}

final tsinghuaKitSemesterScheduleProvider =
    AsyncNotifierProvider.autoDispose<
      TsinghuaKitSemesterScheduleController,
      provenance.ReadResult<sdk.SemesterSchedule>
    >(TsinghuaKitSemesterScheduleController.new, retry: (_, _) => null);

class TsinghuaKitSemesterScheduleController
    extends _RegistrarReadController<sdk.SemesterSchedule> {
  @override
  String get changeLabel => '课表会话已改变';

  @override
  Future<provenance.ReadResult<sdk.SemesterSchedule>> load(
    TsinghuaKitRegistrarRead read,
  ) => read.semesterSchedule();
}

final tsinghuaKitExamsProvider =
    AsyncNotifierProvider.autoDispose<
      TsinghuaKitExamsController,
      provenance.ReadResult<sdk.ExamReport>
    >(TsinghuaKitExamsController.new, retry: (_, _) => null);

class TsinghuaKitExamsController
    extends _RegistrarReadController<sdk.ExamReport> {
  @override
  String get changeLabel => '考试会话已改变';

  @override
  Future<provenance.ReadResult<sdk.ExamReport>> load(
    TsinghuaKitRegistrarRead read,
  ) => read.exams();
}

final tsinghuaKitLearnTermsProvider =
    AsyncNotifierProvider.autoDispose<
      TsinghuaKitLearnTermsController,
      provenance.ReadResult<sdk.LearnTermCalendar>
    >(TsinghuaKitLearnTermsController.new, retry: (_, _) => null);

class TsinghuaKitLearnTermsController
    extends _RegistrarReadController<sdk.LearnTermCalendar> {
  @override
  String get changeLabel => '学习学期会话已改变';

  @override
  Future<provenance.ReadResult<sdk.LearnTermCalendar>> load(
    TsinghuaKitRegistrarRead read,
  ) => read.learnTerms();

  /// Reads one published school-calendar image for the user's explicit
  /// year/semester/language selection. The SDK validates the selection and
  /// returns verified bytes; Flutter never fetches the image itself.
  Future<provenance.ReadResult<sdk.SchoolCalendarImage>> loadSchoolCalendarImage({
    int? year,
    required sdk.SchoolCalendarSemester semester,
    required sdk.SchoolCalendarLanguage language,
  }) async {
    final read = await ref.read(tsinghuaKitRegistrarReadProvider.future);
    return read.schoolCalendarImage(
      year: year,
      semester: semester,
      language: language,
    );
  }
}
