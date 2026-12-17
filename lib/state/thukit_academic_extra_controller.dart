import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'swr_async_value.dart';
import 'package:thukit/assessment.dart' hide ReadResult, ThuKitClient;
import 'package:thukit/core.dart' show ThuKitClient, ThuKitException;
import 'package:thukit/course_score.dart' hide ReadResult, ThuKitClient;
import 'package:thukit/physical_exam.dart' hide ReadResult, ThuKitClient;
import 'package:thukit/program.dart' hide ReadResult, ThuKitClient;
import 'package:thukit/read.dart';

import '../core/service_data_sync.dart';
import '../data/thukit_failure.dart';
import 'thukit_client_provider.dart';

void _invalidateOnSyncBusReset(Ref ref) {
  var lastResetGen = ServiceDataSyncBus.instance.resetGeneration;
  void handleReset() {
    if (!ref.mounted) return;
    final nextResetGen = ServiceDataSyncBus.instance.resetGeneration;
    if (nextResetGen == lastResetGen) return;
    lastResetGen = nextResetGen;
    ref.invalidateSelf();
  }

  ServiceDataSyncBus.instance.addListener(handleReset);
  ref.onDispose(() => ServiceDataSyncBus.instance.removeListener(handleReset));
}

/// Gateway wrapping ThuKit's academic progress and evaluation endpoints:
/// degree-program completion, physical exam results, course assessments, and
/// THOS single-course score lookups.
abstract class AcademicExtraGateway {
  Future<ReadResult<ProgramCompletion>> programCompletion();

  Future<ReadResult<PhysicalExamReport>> physicalExamResult();

  Future<ReadResult<AssessmentList>> assessmentList();

  Future<AssessmentForm> assessmentForm({required String referenceId});

  Future<ReadResult<CourseScore>> courseScore({required String courseId});
}

/// Live [AcademicExtraGateway] backed directly by [ThuKitClient].
final class ClientAcademicExtraGateway implements AcademicExtraGateway {
  const ClientAcademicExtraGateway(this._client);

  final ThuKitClient _client;

  @override
  Future<ReadResult<ProgramCompletion>> programCompletion() =>
      ThuKitFailure.guard(_client.program.completion);

  @override
  Future<ReadResult<PhysicalExamReport>> physicalExamResult() =>
      ThuKitFailure.guard(_client.physicalExam.result);

  @override
  Future<ReadResult<AssessmentList>> assessmentList() =>
      ThuKitFailure.guard(_client.assessment.list);

  @override
  Future<AssessmentForm> assessmentForm({required String referenceId}) =>
      ThuKitFailure.guard(
        () => _client.assessment.form(referenceId: referenceId),
      );

  @override
  Future<ReadResult<CourseScore>> courseScore({required String courseId}) =>
      ThuKitFailure.guard(
        () => _client.courseScore.lookup(courseId: courseId),
      );
}

/// Shared gateway provider; offline tests override this with a fake.
final thuKitAcademicExtraGatewayProvider = FutureProvider<AcademicExtraGateway>(
  (ref) async {
    final client = await ref.watch(thuKitClientProvider.future);
    return ClientAcademicExtraGateway(client);
  },
);

/// Degree-program completion report.
final programCompletionProvider = FutureProvider.autoDispose<ProgramCompletion>(
  (ref) async {
    _invalidateOnSyncBusReset(ref);
    final gateway = await ref.watch(thuKitAcademicExtraGatewayProvider.future);
    final result = await gateway.programCompletion();
    return result.data;
  },
  retry: (_, _) => null,
);

/// Physical-education test report.
final physicalExamProvider = FutureProvider.autoDispose<PhysicalExamReport>(
  (ref) async {
    _invalidateOnSyncBusReset(ref);
    final gateway = await ref.watch(thuKitAcademicExtraGatewayProvider.future);
    final result = await gateway.physicalExamResult();
    return result.data;
  },
  retry: (_, _) => null,
);

/// Course teaching-evaluation questionnaire list.
final assessmentListProvider = FutureProvider.autoDispose<AssessmentList>(
  (ref) async {
    _invalidateOnSyncBusReset(ref);
    final gateway = await ref.watch(thuKitAcademicExtraGatewayProvider.future);
    final result = await gateway.assessmentList();
    return result.data;
  },
  retry: (_, _) => null,
);

/// Controller for on-demand THOS single-course score lookups.
class ThosCourseScoreController extends AsyncNotifier<CourseScore?> {
  String _lastCourseId = '';
  int _generation = 0;

  String get lastCourseId => _lastCourseId;

  @override
  Future<CourseScore?> build() async {
    ++_generation;
    _lastCourseId = '';
    var lastResetGen = ServiceDataSyncBus.instance.resetGeneration;
    void handleReset() {
      if (!ref.mounted) return;
      final nextResetGen = ServiceDataSyncBus.instance.resetGeneration;
      if (nextResetGen == lastResetGen) return;
      lastResetGen = nextResetGen;
      _lastCourseId = '';
      ++_generation;
      ref.invalidateSelf();
    }

    ServiceDataSyncBus.instance.addListener(handleReset);
    ref.onDispose(() {
      ++_generation;
      ServiceDataSyncBus.instance.removeListener(handleReset);
    });
    return null;
  }

  Future<void> lookup(String courseId) async {
    final trimmed = courseId.trim();
    if (trimmed.isEmpty) {
      state = AsyncError(
        const ThuKitFailure(service: 'course_score', code: 'invalid_input'),
        StackTrace.current,
      );
      return;
    }

    _lastCourseId = trimmed;
    final generation = ++_generation;
    state = state.toSwrLoading();

    try {
      final gateway = await ref.read(thuKitAcademicExtraGatewayProvider.future);
      final result = await gateway.courseScore(courseId: trimmed);
      if (ref.mounted && generation == _generation) {
        state = AsyncData(result.data);
      }
    } on Object catch (error, stack) {
      if (ref.mounted && generation == _generation) {
        state = AsyncError(error, stack);
      }
    }
  }

  Future<void> refresh() async {
    if (_lastCourseId.isEmpty) return;
    await lookup(_lastCourseId);
  }

  void clear() {
    _lastCourseId = '';
    _generation++;
    state = const AsyncData(null);
  }
}

/// On-demand THOS single-course score lookup state.
final thosCourseScoreProvider =
    AsyncNotifierProvider.autoDispose<ThosCourseScoreController, CourseScore?>(
      ThosCourseScoreController.new,
      retry: (_, _) => null,
    );

/// Returns true when a physical exam error indicates missing permission or
/// non-undergraduate account (rather than a transient network/server failure).
bool isPhysicalExamPermissionNotice(Object error) {
  final failure = switch (error) {
    ThuKitFailure() => error,
    ThuKitException() => ThuKitFailure.fromSdk(error),
    _ => null,
  };
  if (failure != null && failure.service == 'physical_exam') {
    const noticeCodes = <String>{
      'not_available',
      'forbidden',
      'permission_denied',
      'unsupported',
      'unauthorized',
      'not_found',
    };
    if (noticeCodes.contains(failure.code)) {
      return true;
    }
  }
  final raw = error.toString().toLowerCase();
  const hints = <String>[
    '本科',
    '研究生',
    '无权',
    '权限',
    'permission',
    'forbidden',
    '403',
    'not_available',
    'unsupported',
  ];
  return hints.any(raw.contains);
}

/// Maps structured SDK failures for Academic Extra features to Chinese copy.
String academicExtraErrorMessage(Object error) {
  final failure = switch (error) {
    ThuKitFailure() => error,
    ThuKitException() => ThuKitFailure.fromSdk(error),
    _ => null,
  };
  if (failure == null) {
    return thuKitErrorMessage(error);
  }

  return switch ((failure.service, failure.code)) {
    ('course_score', 'invalid_input') => '请输入有效的课程号',
    ('course_score', 'session_required') => '请先完成统一认证后查询课程成绩',
    ('course_score', 'session_expired') => '会话已失效，请重新登录后查询课程成绩',
    ('course_score', 'network_unavailable') => '课程成绩网络连接失败，请稍后重试',
    ('course_score', _) => '课程成绩查询失败，请稍后重试',
    ('assessment', 'outcome_unconfirmed') => '评教提交结果未确认，请刷新列表核实后再决定是否重试',
    ('assessment', 'context_mismatch') => '评教记录引用已失效，请刷新列表后重试',
    ('assessment', 'invalid_input') => '评教分数或评语格式无效，请检查后重试',
    _ => thuKitErrorMessage(failure),
  };
}
