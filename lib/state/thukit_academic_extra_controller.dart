import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'swr_async_value.dart';
import 'package:thukit/assessment.dart' hide ReadResult, ThuKitClient;
import 'package:thukit/core.dart' show ThuKitException;
import 'package:thukit/course_score.dart' hide ReadResult, ThuKitClient;
import 'package:thukit/physical_exam.dart' hide ReadResult, ThuKitClient;
import 'package:thukit/program.dart' hide ReadResult, ThuKitClient;
import 'package:thukit/read.dart';

import '../data/campus_native_bridge.dart';
import '../data/campus_runtime.dart';
import '../data/thukit_failure.dart';
import '../src/rust/api/runtime.dart' as runtime_api;
import '../src/rust/physical_exam_read.dart' as rust_physical_exam;
import '../src/rust/program_read.dart' as rust_program;
import 'campus_auth_controller.dart';

const String _physicalExamReferenceTotalLabel = '参考成绩（APP自动结算，仅供参考）';

/// Gateway wrapping ThuKit's academic progress and evaluation endpoints:
/// degree-program completion, physical exam results, course assessments, and
/// THOS single-course score lookups.
abstract class AcademicExtraGateway {
  Future<ReadResult<ProgramCompletion>> programCompletion();

  Future<ReadResult<PhysicalExamReport>> physicalExamResult();

  Future<ReadResult<AssessmentList>> assessmentList();

  Future<AssessmentForm> assessmentForm({required String referenceId});

  Future<void> submitAssessment({required AssessmentAnswers answers});

  Future<ReadResult<CourseScore>> courseScore({required String courseId});
}

/// Live [AcademicExtraGateway] backed by the app's single authenticated
/// `CampusRuntime` session ([ExtraCampusModulesRuntimeGateway]).
class RuntimeAcademicExtraGateway implements AcademicExtraGateway {
  RuntimeAcademicExtraGateway(this._runtime);

  final ExtraCampusModulesRuntimeGateway _runtime;
  int _assessmentGeneration = 0;
  final Map<String, AssessmentRef> _assessmentRefs = {};

  @override
  Future<ReadResult<ProgramCompletion>> programCompletion() =>
      _guardRuntime('program', () async {
        final dto = await _runtime.loadProgramCompletionResult();
        return ReadResult(
          data: _mapProgramCompletion(dto.report),
          metadata: _readMetadataFromEnvelope(
            generatedAt: dto.generatedAt,
            source: dto.source,
            status: dto.status,
          ),
        );
      });

  @override
  Future<ReadResult<PhysicalExamReport>> physicalExamResult() =>
      _guardRuntime('physical_exam', () async {
        final dto = await _runtime.loadPhysicalExamResult();
        return ReadResult(
          data: _mapPhysicalExamReport(dto.report),
          metadata: _readMetadataFromEnvelope(
            generatedAt: dto.generatedAt,
            source: dto.source,
            status: dto.status,
          ),
        );
      });

  @override
  Future<ReadResult<AssessmentList>> assessmentList() =>
      _guardRuntime('assessment', () async {
        final dto = await _runtime.loadAssessmentListResult();
        final generation = ++_assessmentGeneration;
        _assessmentRefs.clear();
        final items = <AssessmentItem>[];
        for (var i = 0; i < dto.items.length; i++) {
          final item = dto.items[i];
          final refId = 'assessment:$generation:$i';
          _assessmentRefs[refId] = item.reference;
          items.add(
            AssessmentItem(
              name: item.name,
              evaluated: item.evaluated,
              referenceId: refId,
            ),
          );
        }
        return ReadResult(
          data: AssessmentList(items: items),
          metadata: _readMetadataFromEnvelope(
            generatedAt: dto.generatedAt,
            source: dto.source,
            status: dto.status,
          ),
        );
      });

  @override
  Future<AssessmentForm> assessmentForm({required String referenceId}) =>
      _guardRuntime('assessment', () async {
        final reference = _assessmentRefs[referenceId];
        if (reference == null) {
          throw const ThuKitFailure(
            service: 'assessment',
            code: 'context_mismatch',
          );
        }
        final form = await _runtime.loadAssessmentFormResult(
          reference: reference,
        );
        _assessmentRefs[referenceId] = form.reference;
        return AssessmentForm(
          course: form.course,
          referenceId: referenceId,
          score: form.score,
          comment: form.comment,
          commentEditable: form.commentEditable,
          teachers: form.teachers
              .map(_mapAssessmentPerson)
              .toList(growable: false),
          assistants: form.assistants
              .map(_mapAssessmentPerson)
              .toList(growable: false),
          fieldCount: form.fieldCount.toInt(),
        );
      });

  @override
  Future<void> submitAssessment({required AssessmentAnswers answers}) =>
      _guardRuntime('assessment', () async {
        final reference = _assessmentRefs[answers.referenceId];
        if (reference == null) {
          throw const ThuKitFailure(
            service: 'assessment',
            code: 'context_mismatch',
          );
        }
        final dto = AssessmentAnswersDto(
          score: answers.score,
          comment: answers.comment,
          teachers: answers.teachers
              .map(
                (person) => AssessmentPersonAnswersDto(
                  questions: person.questions
                      .map(
                        (question) => AssessmentQuestionAnswerDto(
                          score: question.score,
                          comment: question.comment,
                        ),
                      )
                      .toList(growable: false),
                ),
              )
              .toList(growable: false),
          assistants: answers.assistants
              .map(
                (person) => AssessmentPersonAnswersDto(
                  questions: person.questions
                      .map(
                        (question) => AssessmentQuestionAnswerDto(
                          score: question.score,
                          comment: question.comment,
                        ),
                      )
                      .toList(growable: false),
                ),
              )
              .toList(growable: false),
        );
        await _runtime.submitAssessmentFormDto(
          reference: reference,
          answers: dto,
        );
      });

  @override
  Future<ReadResult<CourseScore>> courseScore({required String courseId}) =>
      _guardRuntime('course_score', () async {
        final dto = await _runtime.loadCourseScoreResult(courseId: courseId);
        return ReadResult(
          data: CourseScore(
            name: dto.name,
            credit: dto.credit,
            grade: dto.grade,
            empty: dto.empty,
          ),
          metadata: _readMetadataFromEnvelope(
            generatedAt: dto.generatedAt,
            source: dto.source,
            status: dto.status,
          ),
        );
      });
}

/// Shared gateway provider; offline tests override this with a fake.
final thuKitAcademicExtraGatewayProvider = FutureProvider<AcademicExtraGateway>(
  (ref) async {
    final runtime = await ref.watch(campusRuntimeProvider.future);
    if (runtime case final ExtraCampusModulesRuntimeGateway extra) {
      return RuntimeAcademicExtraGateway(extra);
    }
    throw const ThuKitFailure(service: 'program', code: 'unsupported');
  },
);

/// Degree-program completion report.
final programCompletionProvider = FutureProvider.autoDispose<ProgramCompletion>(
  (ref) async {
    final gateway = await ref.watch(thuKitAcademicExtraGatewayProvider.future);
    final result = await gateway.programCompletion();
    return result.data;
  },
  retry: (_, _) => null,
);

/// Physical-education test report.
final physicalExamProvider = FutureProvider.autoDispose<PhysicalExamReport>(
  (ref) async {
    final gateway = await ref.watch(thuKitAcademicExtraGatewayProvider.future);
    final result = await gateway.physicalExamResult();
    return result.data;
  },
  retry: (_, _) => null,
);

/// Course teaching-evaluation questionnaire list.
final assessmentListProvider = FutureProvider.autoDispose<AssessmentList>(
  (ref) async {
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
  Future<CourseScore?> build() async => null;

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
  if (error is CampusNativeBridgeException) {
    return CampusNativeBridgeException.message;
  }
  final failure = switch (error) {
    ThuKitFailure() => error,
    ThuKitException() => ThuKitFailure.fromSdk(error),
    _ => null,
  };
  if (failure == null) {
    final runtimeMsg = runtimeErrorMessage(error);
    if (runtimeMsg != '请求未完成，原因尚未确认，请重试') {
      return runtimeMsg;
    }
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

ProgramCompletion _mapProgramCompletion(rust_program.ProgramCompletion report) {
  return ProgramCompletion(
    completedCredit: report.completedCredit,
    compulsoryCredit: report.compulsoryCredit,
    restrictedCredit: report.restrictedCredit,
    electiveCredit: report.electiveCredit,
    duplicatedCourses: report.duplicatedCourses,
    excludedCredit: report.excludedCredit,
    courseSets: report.courseSets
        .map(
          (set) => ProgramCourseSet(
            name: set.name,
            kind: switch (set.kind) {
              rust_program.CourseSetKind.compulsory =>
                ProgramCourseSetKind.compulsory,
              rust_program.CourseSetKind.restricted =>
                ProgramCourseSetKind.restricted,
              rust_program.CourseSetKind.elective =>
                ProgramCourseSetKind.elective,
              rust_program.CourseSetKind.excluded =>
                ProgramCourseSetKind.excluded,
            },
            requiredCredit: set.requiredCredit,
            completedCredit: set.completedCredit,
            requiredCourseCount: set.requiredCourseCount,
            completedCourseCount: set.completedCourseCount,
            fullCompleted: set.fullCompleted,
            courses: set.courses
                .map(
                  (course) => ProgramCourse(
                    courseId: course.courseId,
                    name: course.name,
                    credit: course.credit,
                    point: course.point,
                    grade: course.grade,
                    state: switch (course.state) {
                      rust_program.CourseState.completed =>
                        ProgramCourseState.completed,
                      rust_program.CourseState.elected =>
                        ProgramCourseState.elected,
                      rust_program.CourseState.notCompleted =>
                        ProgramCourseState.notCompleted,
                    },
                  ),
                )
                .toList(growable: false),
          ),
        )
        .toList(growable: false),
  );
}

PhysicalExamReport _mapPhysicalExamReport(
  rust_physical_exam.PhysicalExamReport report,
) {
  final rawItems = <(String, rust_physical_exam.PhysicalExamItem)>[
    ('bmi', report.items.heightWeight),
    ('vital_capacity', report.items.vitalCapacity),
    ('sprint_50m', report.items.fiftyMeter),
    ('standing_long_jump', report.items.standingLongJump),
    ('sit_and_reach', report.items.sitAndReach),
    ('sit_up', report.items.sitUp),
    ('pull_up', report.items.pullUp),
    ('run_800m', report.items.eightHundredMeter),
    ('run_1000m', report.items.oneThousandMeter),
  ];
  final items = <PhysicalExamItem>[
    for (final (key, item) in rawItems)
      if (item.measurement != null || item.score != null)
        PhysicalExamItem(
          key: key,
          measurement: item.measurement,
          score: item.score,
        ),
  ];
  return PhysicalExamReport(
    noResult: report.noResult,
    exemption: report.exemption,
    exemptionReason: report.exemptionReason,
    total: report.total,
    standardScore: report.standardScore,
    bonusScore: report.bonusScore,
    longRunBonusScore: report.longRunBonusScore,
    height: report.height,
    weight: report.weight,
    physicalEducationGrade: report.physicalEducationGrade,
    referenceTotal: report.referenceTotal,
    referenceTotalLabel: _physicalExamReferenceTotalLabel,
    items: items,
  );
}

AssessmentPerson _mapAssessmentPerson(runtime_api.AssessmentPersonDto person) {
  return AssessmentPerson(
    name: person.name,
    assistant: person.assistant,
    questions: person.questions
        .map(
          (question) => AssessmentQuestion(
            text: question.text,
            score: question.score,
            comment: question.comment,
          ),
        )
        .toList(growable: false),
  );
}

ReadMetadata _readMetadataFromEnvelope({
  required String generatedAt,
  required String source,
  required String status,
}) {
  return ReadMetadata(
    source: switch (source) {
      'live' => ReadSource.live,
      'cache' => ReadSource.persistentCache,
      _ => ReadSource.unknown,
    },
    freshness: switch ((source, status)) {
      ('live', _) => CacheFreshness.notApplicable,
      ('cache', 'ready') => CacheFreshness.fresh,
      ('cache', 'stale') => CacheFreshness.stale,
      _ => CacheFreshness.unknown,
    },
    observedAt:
        DateTime.tryParse(generatedAt)?.toUtc() ?? DateTime.now().toUtc(),
    coverage: switch (status) {
      'ready' || 'stale' => ReadCoverage.complete,
      'partial' => ReadCoverage.partialCompletionUnconfirmed,
      _ => ReadCoverage.unknown,
    },
  );
}

Future<T> _guardRuntime<T>(
  String service,
  Future<T> Function() operation,
) async {
  try {
    return await operation();
  } on ThuKitFailure {
    rethrow;
  } on ThuKitException catch (error) {
    throw ThuKitFailure.fromSdk(error);
  } on CampusNativeBridgeException {
    rethrow;
  } on Object catch (error) {
    throw _mapAcademicRuntimeError(service, error);
  }
}

ThuKitFailure _mapAcademicRuntimeError(String service, Object error) {
  final message = error.toString();
  final diagnostic = RegExp(r'（([a-z0-9_]+)）').firstMatch(message)?.group(1);
  if (diagnostic != null) {
    final mapped = switch (service) {
      'assessment' => switch (diagnostic) {
        'assessment_not_open' || 'assessment_form_missing' => 'not_available',
        'assessment_auth_required' => 'session_expired',
        'assessment_network' => 'network_unavailable',
        'assessment_origin' || 'assessment_path' => 'redirect_refused',
        'assessment_http' => 'service_unavailable',
        'assessment_form_stale' ||
        'assessment_form_foreign' ||
        'assessment_form_unknown' ||
        'assessment_submit_replayed' => 'context_mismatch',
        'assessment_input_score' ||
        'assessment_input_value' ||
        'assessment_input_comment' ||
        'assessment_input_question' ||
        'assessment_submit_size' => 'invalid_input',
        'assessment_submit_unconfirmed' => 'outcome_unconfirmed',
        _ => 'invalid_response',
      },
      'course_score' => switch (diagnostic) {
        'course_score_input' => 'invalid_input',
        'course_score_auth_required' => 'session_expired',
        'course_score_network' => 'network_unavailable',
        'course_score_route' => 'redirect_refused',
        'course_score_http' => 'service_unavailable',
        _ => 'invalid_response',
      },
      'program' => switch (diagnostic) {
        'program_auth_required' => 'session_expired',
        'program_network' => 'network_unavailable',
        'program_origin' || 'program_path' => 'redirect_refused',
        'program_http' => 'service_unavailable',
        'program_size' => 'incomplete_result',
        _ => 'invalid_response',
      },
      'physical_exam' => switch (diagnostic) {
        'physical_exam_auth_required' => 'session_expired',
        'physical_exam_network' => 'network_unavailable',
        'physical_exam_origin' || 'physical_exam_path' => 'redirect_refused',
        'physical_exam_http' || 'physical_exam_template' =>
          'service_unavailable',
        'physical_exam_config' => 'invalid_input',
        _ => 'invalid_response',
      },
      _ => null,
    };
    if (mapped != null) {
      return ThuKitFailure(service: service, code: mapped);
    }
  }
  return ThuKitFailure(
    service: service,
    code: _classifyGeneralRuntimeErrorCode(message),
  );
}

String _classifyGeneralRuntimeErrorCode(String message) {
  if (message.contains('请先完成统一认证')) {
    return 'session_required';
  }
  if (message.contains('请先刷新教学评估列表')) {
    return 'context_mismatch';
  }
  if (message.contains('需要交互认证') || message.contains('需要二次认证')) {
    return 'interaction_required';
  }
  if (message.contains('会话已过期') ||
      message.contains('会话已失效') ||
      message.contains('凭证已失效') ||
      message.contains('需要重新完成统一认证') ||
      message.contains('已过期')) {
    return 'session_expired';
  }
  if (message.contains('服务会话未建立') || message.contains('服务会话尚未建立')) {
    return 'session_required';
  }
  if (message.contains('请求过于频繁') || message.contains('429')) {
    return 'rate_limited';
  }
  if (message.contains('网络连接失败') || message.contains('连接暂时不可用')) {
    return 'network_unavailable';
  }
  return 'service_unavailable';
}
