import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:thukit/thukit.dart' hide AcademicStage;

import '../core/core.dart';
import '../data/thukit_failure.dart';
import 'app_settings_controller.dart';
import 'campus_auth_controller.dart';
import 'thukit_client_provider.dart';

/// Gateway wrapping `thukit`'s student identity and API capability endpoints.
///
/// Extracted behind an abstract interface so unit and widget tests can inject
/// deterministic student kinds and capability matrices without touching FFI.
abstract class StudentCapabilitiesGateway {
  Future<StudentIdentitySnapshot> studentIdentitySnapshot();

  Future<StudentIdentitySnapshot> resolveStudentIdentity();

  Future<List<ApiCapabilityStatus>> apiCapabilities({String? domain});

  Future<ApiCapabilityStatus> checkApiAvailability(String apiId);
}

class _SdkStudentCapabilitiesGateway implements StudentCapabilitiesGateway {
  const _SdkStudentCapabilitiesGateway(this._client);

  final ThuKitClient _client;

  @override
  Future<StudentIdentitySnapshot> studentIdentitySnapshot() =>
      ThuKitFailure.guard(() => _client.studentIdentitySnapshot());

  @override
  Future<StudentIdentitySnapshot> resolveStudentIdentity() =>
      ThuKitFailure.guard(() => _client.resolveStudentIdentity());

  @override
  Future<List<ApiCapabilityStatus>> apiCapabilities({String? domain}) =>
      ThuKitFailure.guard(() => _client.apiCapabilities(domain: domain));

  @override
  Future<ApiCapabilityStatus> checkApiAvailability(String apiId) =>
      ThuKitFailure.guard(() => _client.checkApiAvailability(apiId));
}

/// Provides the active [StudentCapabilitiesGateway] backed by [ThuKitClient].
final studentCapabilitiesGatewayProvider =
    FutureProvider<StudentCapabilitiesGateway>((ref) async {
      final client = await ref.watch(thuKitClientProvider.future);
      return _SdkStudentCapabilitiesGateway(client);
    }, retry: (_, _) => null);

/// Maps a local [AcademicStage] setting to [StudentKind].
StudentKind studentKindFromAcademicStage(AcademicStage? stage) {
  return switch (stage) {
    AcademicStage.undergraduate => StudentKind.undergraduate,
    AcademicStage.graduate => StudentKind.graduate,
    null => StudentKind.unknown,
  };
}

/// Maps [StudentKind] back to [AcademicStage] when known.
AcademicStage? academicStageFromStudentKind(StudentKind kind) {
  return switch (kind) {
    StudentKind.undergraduate => AcademicStage.undergraduate,
    StudentKind.graduate => AcademicStage.graduate,
    StudentKind.unknown => null,
  };
}

/// Resolves the course-selection stage wire value (`'undergraduate'` or
/// `'graduate'`) from [kind] with optional [fallbackStage].
String resolveCourseSelectionStage(
  StudentKind kind, {
  AcademicStage? fallbackStage,
}) {
  if (kind == StudentKind.graduate) return 'graduate';
  if (kind == StudentKind.undergraduate) return 'undergraduate';
  return (fallbackStage ?? AcademicStage.undergraduate).storageValue;
}

/// Authoritative student identity snapshot for the signed-in account.
///
/// Queries `thukit` via `resolveStudentIdentity()` (falling back to
/// `studentIdentitySnapshot()`), and when offline or `StudentKind.unknown`,
/// falls back to `appSettingsProvider.academicStage` and then
/// `CampusAuthController.inferAcademicStage(username)`.
final studentIdentityProvider = FutureProvider<StudentIdentitySnapshot>((
  ref,
) async {
  final settingsStage = ref.watch(
    appSettingsProvider.select((state) => state.academicStage),
  );
  final authKey = ref.watch(
    campusAuthProvider.select(
      (state) => (state.asData?.value.phase, state.asData?.value.username),
    ),
  );
  final username = authKey.$2;

  StudentIdentitySnapshot? sdkSnapshot;
  try {
    final gateway = await ref.watch(studentCapabilitiesGatewayProvider.future);
    try {
      sdkSnapshot = await gateway.resolveStudentIdentity();
    } on Object {
      sdkSnapshot = await gateway.studentIdentitySnapshot();
    }
  } on Object {
    sdkSnapshot = null;
  }

  if (sdkSnapshot != null && sdkSnapshot.kind != StudentKind.unknown) {
    return sdkSnapshot;
  }

  final fallbackStudentId =
      sdkSnapshot?.studentId ??
      (username != null && username.trim().isNotEmpty ? username.trim() : null);

  if (settingsStage != null) {
    return StudentIdentitySnapshot(
      kind: studentKindFromAcademicStage(settingsStage),
      source: 'app_settings',
      studentId: fallbackStudentId,
      identityTypeLabel: settingsStage.label,
    );
  }

  if (fallbackStudentId != null && fallbackStudentId.isNotEmpty) {
    try {
      final inferredGraduate = await ref
          .read(campusAuthProvider.notifier)
          .inferAcademicStage(fallbackStudentId);
      if (inferredGraduate != null) {
        final inferredStage = AcademicStage.fromGraduateFlag(inferredGraduate);
        return StudentIdentitySnapshot(
          kind: studentKindFromAcademicStage(inferredStage),
          source: 'inferred_student_id',
          studentId: fallbackStudentId,
          identityTypeLabel: inferredStage.label,
        );
      }
    } on Object {
      // Offline or test environments may not expose Rust stage inference.
    }
  }

  return sdkSnapshot ??
      StudentIdentitySnapshot(
        kind: StudentKind.unknown,
        source: 'unknown',
        studentId: fallbackStudentId,
        identityTypeLabel: null,
      );
}, retry: (_, _) => null);

/// Helper for converting a list of [ApiCapabilityStatus] into the lookup map
/// cached by [apiAvailabilityProvider] (also convenient for test overrides).
Map<String, ApiCapabilityStatus> buildApiAvailabilityMap(
  Iterable<ApiCapabilityStatus> statuses,
) {
  return <String, ApiCapabilityStatus>{
    for (final status in statuses) status.id: status,
  };
}

/// Cached `apiId -> ApiCapabilityStatus` capability map for the current account.
final apiAvailabilityProvider =
    FutureProvider<Map<String, ApiCapabilityStatus>>((ref) async {
      // Re-evaluate capabilities whenever the resolved student identity changes.
      await ref.watch(studentIdentityProvider.future);
      try {
        final gateway = await ref.watch(
          studentCapabilitiesGatewayProvider.future,
        );
        final list = await gateway.apiCapabilities();
        return buildApiAvailabilityMap(list);
      } on Object {
        return const <String, ApiCapabilityStatus>{};
      }
    }, retry: (_, _) => null);

/// Native API IDs removed from `thukit` in recent releases (`3219a86` &
/// `7cc48e8`) whose static metadata may still be reported by older capability
/// tables. These must never be treated as available native APIs in Flutter.
const Set<String> retiredNativeStudentApiIds = <String>{
  'info_student_photo_bytes',
  'info_major_training_plan_json',
  'info_thesis_review_status_json',
  'info_thesis_defense_info_json',
  'info_graduation_pre_apply_status_json',
  'info_degree_application_checklist_json',
  'info_graduate_personal_plan_json',
  'self_print_applications_json',
  'download_self_print_transcript_pdf',
};

/// Maps frontend capability aliases to their canonical Rust `thukit` API IDs
/// so `capabilities[apiId]` resolves against the authoritative SDK matrix.
const Map<String, String> _studentApiAliases = <String, String>{
  'bank_graduate_income_summary': 'bank_graduate_income_summary_json',
  'undergraduate_course_wishlist': 'course_selection_wish_list_json',
  'graduate_progress_overview': 'graduate_progress_overview_json',
};

/// Static audience fallback table used when the SDK capability list is offline
/// or does not contain a specific frontend-only capability id.
const Map<String, StudentAudience> knownStudentApiAudiences =
    <String, StudentAudience>{
      // Finance
      'graduate_income_result': StudentAudience.graduateOnly,
      'bank_graduate_income_summary': StudentAudience.graduateOnly,
      'bank_graduate_income_summary_json': StudentAudience.graduateOnly,
      'graduate_off_campus_subsidy': StudentAudience.graduateOnly,
      // Physical exam
      'physical_exam_result': StudentAudience.undergraduateOnly,
      // Course selection & exams
      'undergraduate_course_selection': StudentAudience.undergraduateOnly,
      'undergraduate_course_wishlist': StudentAudience.undergraduateOnly,
      'course_selection_wish_list_json': StudentAudience.undergraduateOnly,
      'registrar_exam_course': StudentAudience.undergraduateOnly,
      'graduate_course_selection': StudentAudience.graduateOnly,
      // Academic / ZHJW / BYLX (WebView-scoped & active native capabilities)
      'major_curriculum_plan': StudentAudience.undergraduateOnly,
      'program_full_plan': StudentAudience.undergraduateOnly,
      'student_social_practice': StudentAudience.undergraduateOnly,
      'personal_study_plan': StudentAudience.graduateOnly,
      'graduate_full_plan': StudentAudience.graduateOnly,
      'grad_pre_graduation': StudentAudience.graduateOnly,
      'degree_application': StudentAudience.graduateOnly,
      'graduate_status_change': StudentAudience.graduateOnly,
      'transcript_print_apply': StudentAudience.graduateOnly,
      'enrollment_cert_print_apply': StudentAudience.graduateOnly,
      'info_open_office_hours_json': StudentAudience.undergraduateOnly,
      'info_cet_ticket_info_json': StudentAudience.undergraduateOnly,
      'info_all_completed_grades_json': StudentAudience.graduateOnly,
      'info_student_status_info_json': StudentAudience.graduateOnly,
      'graduate_progress_overview': StudentAudience.graduateOnly,
      'graduate_progress_overview_json': StudentAudience.graduateOnly,
      'graduate_english_transcript_json': StudentAudience.graduateOnly,
    };

/// Friendly default Chinese reason for an audience restriction.
String friendlyAudienceUnavailableReason(StudentAudience audience) {
  return switch (audience) {
    StudentAudience.undergraduateOnly => '该功能仅面向本科生开放，当前研究生账号暂不支持访问',
    StudentAudience.graduateOnly => '该功能仅面向研究生开放，当前本科生账号暂不支持访问',
    StudentAudience.allStudents => '当前账号身份暂不支持访问该功能',
  };
}

String _resolveCapabilityUnavailableReason(ApiCapabilityStatus status) {
  final raw = status.reason?.trim();
  if (raw == null || raw.isEmpty) {
    return friendlyAudienceUnavailableReason(status.audience);
  }
  return switch (raw) {
    'requires_undergraduate' => friendlyAudienceUnavailableReason(
      StudentAudience.undergraduateOnly,
    ),
    'requires_graduate' => friendlyAudienceUnavailableReason(
      StudentAudience.graduateOnly,
    ),
    'student_kind_unknown' => friendlyAudienceUnavailableReason(status.audience),
    _ => raw,
  };
}

/// Synchronous availability decision for a single capability `apiId`.
class FeatureAvailability {
  const FeatureAvailability({
    required this.apiId,
    required this.available,
    this.isPending = false,
    this.reason,
    this.status,
  });

  final String apiId;
  final bool available;

  /// `true` while the remote capability matrix is still loading and this
  /// decision is conservatively allowing access.
  final bool isPending;

  /// Human-readable Chinese explanation when [available] is `false`.
  final String? reason;

  /// Raw [ApiCapabilityStatus] returned by `thukit`, when available.
  final ApiCapabilityStatus? status;
}

bool _audienceConflictsWithKind(StudentAudience audience, StudentKind kind) {
  return switch ((audience, kind)) {
    (StudentAudience.undergraduateOnly, StudentKind.graduate) => true,
    (StudentAudience.graduateOnly, StudentKind.undergraduate) => true,
    _ => false,
  };
}

/// Synchronously resolves whether [apiId] is available for the current student.
///
/// - Retired native APIs removed from `thukit` are always marked unavailable.
/// - While [apiAvailabilityProvider] is loading with no cached data yet,
///   conservatively returns `available: true` (`isPending: true`).
/// - Once loaded, uses the authoritative [ApiCapabilityStatus] from `thukit`
///   when present (including canonical aliases), localizing raw Rust reason
///   codes and checking resolved local identity when Rust reports
///   `student_kind_unknown`.
/// - If an entry is absent (e.g. offline or frontend-only alias), checks
///   [knownStudentApiAudiences] against the resolved student identity and
///   blocks with a friendly reason on conflict.
final featureAvailabilityProvider =
    Provider.family<FeatureAvailability, String>((ref, apiId) {
      if (retiredNativeStudentApiIds.contains(apiId)) {
        return FeatureAvailability(
          apiId: apiId,
          available: false,
          reason: '该原生接口已下线，请通过对应校园网页入口访问',
        );
      }

      final capabilitiesAsync = ref.watch(apiAvailabilityProvider);
      final identityAsync = ref.watch(studentIdentityProvider);
      final settingsStage = ref.watch(
        appSettingsProvider.select((state) => state.academicStage),
      );
      final identityKind = identityAsync.asData?.value.kind;
      final resolvedKind =
          (identityKind != null && identityKind != StudentKind.unknown)
          ? identityKind
          : studentKindFromAcademicStage(settingsStage);

      final capabilities = capabilitiesAsync.asData?.value;
      if (capabilities != null) {
        final canonicalId = _studentApiAliases[apiId];
        final status =
            capabilities[apiId] ??
            (canonicalId != null ? capabilities[canonicalId] : null);
        if (status != null) {
          if (status.available) {
            if (status.reason?.trim() == 'student_kind_unknown' &&
                _audienceConflictsWithKind(status.audience, resolvedKind)) {
              return FeatureAvailability(
                apiId: apiId,
                available: false,
                reason: friendlyAudienceUnavailableReason(status.audience),
                status: status,
              );
            }
            return FeatureAvailability(
              apiId: apiId,
              available: true,
              status: status,
            );
          }
          return FeatureAvailability(
            apiId: apiId,
            available: false,
            reason: _resolveCapabilityUnavailableReason(status),
            status: status,
          );
        }
      }

      if (capabilitiesAsync.isLoading && !capabilitiesAsync.hasValue) {
        return FeatureAvailability(
          apiId: apiId,
          available: true,
          isPending: true,
        );
      }

      final knownAudience = knownStudentApiAudiences[apiId];
      if (knownAudience != null) {
        if (_audienceConflictsWithKind(knownAudience, resolvedKind)) {
          return FeatureAvailability(
            apiId: apiId,
            available: false,
            reason: friendlyAudienceUnavailableReason(knownAudience),
          );
        }
      }

      return FeatureAvailability(apiId: apiId, available: true);
    });

/// Synchronous convenience provider returning the best known [StudentKind]
/// without awaiting async resolution.
final currentStudentKindProvider = Provider<StudentKind>((ref) {
  final snapshot = ref.watch(studentIdentityProvider).asData?.value;
  if (snapshot != null && snapshot.kind != StudentKind.unknown) {
    return snapshot.kind;
  }
  final settingsStage = ref.watch(
    appSettingsProvider.select((state) => state.academicStage),
  );
  return studentKindFromAcademicStage(settingsStage);
});

/// Guard widget wrapping a standalone feature page or section.
///
/// When [apiId] is unavailable for the current student identity, [child] is
/// never built (avoiding wasted network requests) and a clear notice card is
/// displayed instead.
class ThudoCapabilityGate extends ConsumerWidget {
  const ThudoCapabilityGate({
    super.key,
    required this.apiId,
    required this.child,
    this.featureName,
    this.fallbackBuilder,
    this.hideWhenUnavailable = false,
  });

  final String apiId;
  final Widget child;
  final String? featureName;
  final Widget Function(BuildContext context, FeatureAvailability availability)?
  fallbackBuilder;
  final bool hideWhenUnavailable;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final availability = ref.watch(featureAvailabilityProvider(apiId));
    if (availability.available) {
      return child;
    }
    if (hideWhenUnavailable) {
      return const SizedBox.shrink();
    }
    if (fallbackBuilder != null) {
      return fallbackBuilder!(context, availability);
    }
    final title = featureName != null && featureName!.trim().isNotEmpty
        ? '当前账号不支持「${featureName!.trim()}」'
        : '当前账号暂不支持该功能';
    final subtitle =
        availability.reason ?? '当前账号身份不支持访问该专属功能';
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560),
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: ThudoEmptyStateCard(
            key: ValueKey('capability-gate-blocked-$apiId'),
            icon: Icons.lock_person_outlined,
            title: title,
            subtitle: subtitle,
          ),
        ),
      ),
    );
  }
}
