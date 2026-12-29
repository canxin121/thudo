import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'swr_async_value.dart';
import 'package:thukit/read.dart' as provenance;
import 'package:thukit/registrar_calendar.dart' as sdk;

import '../core/service_data_sync.dart';
import '../data/thukit_failure.dart';
import '../data/thukit_registrar_read.dart';
import 'campus_auth_controller.dart';
import 'thukit_client_provider.dart';

/// The app-scope Registrar/Calendar reader. It resolves to the one Client
/// created by [thuKitClientProvider]; offline tests override this
/// provider with a deterministic fake. Until the production route switches,
/// the legacy registrar repositories remain the only live path.
final thuKitRegistrarReadProvider =
    FutureProvider<ThuKitRegistrarRead>((ref) async {
      final client = await ref.watch(thuKitClientProvider.future);
      return ClientRegistrarRead(client);
    }, retry: (_, _) => null);

/// Query key for looking up examination details of a single course.
typedef RegistrarExamCourseQuery = ({
  String courseCode,
  String courseSequence,
  String term,
});

/// Narrow gateway over [sdk.RegistrarClient.examCourse] backed by [sdk.ThuKitClient].
abstract interface class ThuKitExamCourseGateway {
  Future<provenance.ReadResult<sdk.ExamReport>> examCourse({
    required String courseCode,
    required String courseSequence,
    required String term,
  });
}

final class ClientExamCourseGateway implements ThuKitExamCourseGateway {
  const ClientExamCourseGateway(this._client);

  final sdk.ThuKitClient _client;

  @override
  Future<provenance.ReadResult<sdk.ExamReport>> examCourse({
    required String courseCode,
    required String courseSequence,
    required String term,
  }) => ThuKitFailure.guard(
    () => _client.registrar.examCourse(
      courseCode: courseCode,
      courseSequence: courseSequence,
      term: term,
    ),
  );
}

/// App-scope course exam lookup gateway derived from [thuKitClientProvider].
final thuKitExamCourseGatewayProvider =
    FutureProvider<ThuKitExamCourseGateway>((ref) async {
      final client = await ref.watch(thuKitClientProvider.future);
      return ClientExamCourseGateway(client);
    }, retry: (_, _) => null);

/// Family provider for looking up examination details of one specific course.
final thuKitExamCourseProvider = FutureProvider.autoDispose
    .family<provenance.ReadResult<sdk.ExamReport>, RegistrarExamCourseQuery>(
  (ref, query) async {
    var lastRevision = ServiceDataSyncBus.instance.revisionOf('registrar');
    var lastResetGen = ServiceDataSyncBus.instance.resetGeneration;
    void handleSync() {
      if (!ref.mounted) return;
      final nextRevision = ServiceDataSyncBus.instance.revisionOf('registrar');
      final nextResetGen = ServiceDataSyncBus.instance.resetGeneration;
      if (nextRevision == lastRevision && nextResetGen == lastResetGen) return;
      lastRevision = nextRevision;
      lastResetGen = nextResetGen;
      ref.invalidateSelf();
    }

    ServiceDataSyncBus.instance.addListener(handleSync);
    ref.onDispose(() => ServiceDataSyncBus.instance.removeListener(handleSync));

    final gateway = await ref.watch(thuKitExamCourseGatewayProvider.future);
    return gateway.examCourse(
      courseCode: query.courseCode,
      courseSequence: query.courseSequence,
      term: query.term,
    );
  },
  retry: (_, _) => null,
);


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
  static const _syncServiceId = 'registrar';

  Future<void>? _refresh;
  int _generation = 0;
  int _lastSyncRevision = 0;
  bool _notifyingSync = false;

  /// Fixed Chinese message used when the page's session changed.
  String get changeLabel;

  Future<provenance.ReadResult<T>> load(
    ThuKitRegistrarRead read, {
    required provenance.ReadPolicy policy,
  });

  @override
  Future<provenance.ReadResult<T>> build() async {
    final generation = ++_generation;
    _refresh = null;
    _lastSyncRevision = ServiceDataSyncBus.instance.revisionOf(_syncServiceId);
    var lastResetGen = ServiceDataSyncBus.instance.resetGeneration;
    void handleSync() {
      if (!ref.mounted || generation != _generation || _notifyingSync) return;
      final nextRevision = ServiceDataSyncBus.instance.revisionOf(
        _syncServiceId,
      );
      final nextResetGen = ServiceDataSyncBus.instance.resetGeneration;
      if (nextRevision == _lastSyncRevision && nextResetGen == lastResetGen) {
        return;
      }
      _lastSyncRevision = nextRevision;
      lastResetGen = nextResetGen;
      ref.invalidateSelf();
    }

    ServiceDataSyncBus.instance.addListener(handleSync);
    ref.onDispose(() {
      _generation++;
      ServiceDataSyncBus.instance.removeListener(handleSync);
    });
    final read = await ref.watch(thuKitRegistrarReadProvider.future);
    provenance.ReadResult<T> result;
    try {
      result = await loadSwrReadResult(
        readCacheOnly: () => load(read, policy: provenance.ReadPolicy.cacheOnly),
        readPreferFresh: () =>
            load(read, policy: provenance.ReadPolicy.preferFreshCache),
        scheduleBackgroundRefresh: () => scheduleSwrBackgroundRefresh(
          ref,
          isCurrent: () => generation == _generation,
          run: refresh,
        ),
      );
    } on ThuKitFailure catch (failure) {
      if ((failure.code == 'session_required' ||
              failure.code == 'session_expired') &&
          // ignore: deprecated_member_use
          ref.exists(campusAuthProvider)) {
        await ref
            .read(campusAuthProvider.notifier)
            .reconcileSession(respectCooldown: true);
        if (ref.mounted &&
            generation == _generation &&
            ref.read(campusAuthProvider).value?.isAuthenticated == true) {
          final refreshedRead = await ref.read(
            thuKitRegistrarReadProvider.future,
          );
          result = await load(
            refreshedRead,
            policy: provenance.ReadPolicy.preferFreshCache,
          );
        } else {
          rethrow;
        }
      } else {
        rethrow;
      }
    }
    if (!ref.mounted || generation != _generation) {
      throw StateError(changeLabel);
    }
    return result;
  }

  void _notifySyncUpdated() {
    _notifyingSync = true;
    try {
      ServiceDataSyncBus.instance.notifyUpdated(_syncServiceId);
    } finally {
      _lastSyncRevision = ServiceDataSyncBus.instance.revisionOf(
        _syncServiceId,
      );
      _notifyingSync = false;
    }
  }

  Future<void> refresh() {
    if (_refresh != null) return _refresh!;
    if (state.isLoading) return Future<void>.value();
    final generation = _generation;
    state = state.toSwrLoading();
    return _refresh = () async {
      try {
        final read = await ref.read(thuKitRegistrarReadProvider.future);
        if (!ref.mounted || generation != _generation) return;
        final result = await load(read, policy: provenance.ReadPolicy.refresh);
        if (ref.mounted && generation == _generation) {
          state = AsyncData(result);
          _notifySyncUpdated();
        }
      } on Object catch (error, stack) {
        if (ref.mounted && generation == _generation) {
          state = state.toSwrError(error, stack);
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
  sdk.GradeSource? _source;

  sdk.GradeSource? get source => _source;

  @override
  String get changeLabel => '成绩会话已改变';

  @override
  Future<provenance.ReadResult<sdk.GradeReport>> load(
    ThuKitRegistrarRead read, {
    required provenance.ReadPolicy policy,
  }) => read.grades(source: _source, policy: policy);

  Future<void> setSource(sdk.GradeSource? source) async {
    if (_source == source) return;
    _source = source;
    await refresh();
  }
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
    ThuKitRegistrarRead read, {
    required provenance.ReadPolicy policy,
  }) => read.semesterSchedule(policy: policy);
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
    ThuKitRegistrarRead read, {
    required provenance.ReadPolicy policy,
  }) => read.exams(policy: policy);

  /// Looks up examination details for one specific course via
  /// [sdk.RegistrarClient.examCourse].
  Future<provenance.ReadResult<sdk.ExamReport>> lookupExamCourse({
    required String courseCode,
    required String courseSequence,
    required String term,
  }) async {
    final gateway = await ref.read(thuKitExamCourseGatewayProvider.future);
    return gateway.examCourse(
      courseCode: courseCode,
      courseSequence: courseSequence,
      term: term,
    );
  }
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
    ThuKitRegistrarRead read, {
    required provenance.ReadPolicy policy,
  }) => read.learnTerms();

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
