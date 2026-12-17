import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:thudo/core/core.dart';
import 'package:thudo/data/thukit_failure.dart';
import 'package:thudo/features/academic_extra/academic_extra_page.dart';
import 'package:thudo/features/finance/finance_page.dart';
import 'package:thudo/features/services/peer_service_registry.dart';
import 'package:thudo/features/services/service_catalog_page.dart';
import 'package:thudo/features/services/service_models.dart';
import 'package:thudo/state/app_settings_controller.dart';
import 'package:thudo/state/student_capabilities_controller.dart';
import 'package:thukit/thukit.dart' hide AcademicStage, GraduateIncomePage;

class _FakeStudentCapabilitiesGateway implements StudentCapabilitiesGateway {
  _FakeStudentCapabilitiesGateway({
    this.resolvedIdentity,
    this.capabilities = const <ApiCapabilityStatus>[],
    this.capabilitiesCompleter,
  });

  final StudentIdentitySnapshot? resolvedIdentity;
  final StudentIdentitySnapshot? snapshotIdentity = null;
  final bool throwOnResolve = false;
  final List<ApiCapabilityStatus> capabilities;
  final Completer<List<ApiCapabilityStatus>>? capabilitiesCompleter;

  @override
  Future<StudentIdentitySnapshot> resolveStudentIdentity() async {
    if (throwOnResolve) {
      throw StateError('offline');
    }
    return resolvedIdentity ??
        const StudentIdentitySnapshot(
          kind: StudentKind.unknown,
          source: 'fake',
        );
  }

  @override
  Future<StudentIdentitySnapshot> studentIdentitySnapshot() async {
    return snapshotIdentity ??
        const StudentIdentitySnapshot(
          kind: StudentKind.unknown,
          source: 'fake_snapshot',
        );
  }

  @override
  Future<List<ApiCapabilityStatus>> apiCapabilities({String? domain}) async {
    if (capabilitiesCompleter != null) {
      return capabilitiesCompleter!.future;
    }
    return capabilities;
  }

  @override
  Future<ApiCapabilityStatus> checkApiAvailability(String apiId) async {
    return capabilities.firstWhere(
      (item) => item.id == apiId,
      orElse: () => ApiCapabilityStatus(
        id: apiId,
        domain: 'unknown',
        displayName: apiId,
        surface: 'test',
        audience: StudentAudience.allStudents,
        available: true,
      ),
    );
  }
}

class _FixedAppSettingsController extends AppSettingsController {
  _FixedAppSettingsController(this._initial);

  final AppSettingsState _initial;

  @override
  AppSettingsState build() => _initial;
}

Widget _wrapWithScope(Widget child, List<Override> overrides) {
  return ProviderScope(
    overrides: overrides,
    child: MaterialApp(
      theme: ThudoTheme.light(),
      home: FTheme(
        data: FTheme.neutral.light.desktop,
        platform: FPlatformVariant.macOS,
        child: FToaster(child: Scaffold(body: child)),
      ),
    ),
  );
}

void main() {
  group('student_capabilities_controller', () {
    test(
      'studentIdentityProvider returns authoritative SDK identity when resolved',
      () async {
        final gateway = _FakeStudentCapabilitiesGateway(
          resolvedIdentity: const StudentIdentitySnapshot(
            kind: StudentKind.graduate,
            source: 'info_profile',
            studentId: '2024210001',
            identityTypeLabel: '硕士研究生',
          ),
        );
        final container = ProviderContainer(
          overrides: [
            studentCapabilitiesGatewayProvider.overrideWith(
              (_) async => gateway,
            ),
            appSettingsProvider.overrideWith(
              () => _FixedAppSettingsController(
                const AppSettingsState(
                  academicStage: AcademicStage.undergraduate,
                ),
              ),
            ),
          ],
        );
        addTearDown(container.dispose);

        final snapshot = await container.read(studentIdentityProvider.future);
        expect(snapshot.kind, StudentKind.graduate);
        expect(snapshot.source, 'info_profile');
        expect(snapshot.studentId, '2024210001');
      },
    );

    test(
      'studentIdentityProvider falls back to appSettingsProvider when SDK returns unknown',
      () async {
        final gateway = _FakeStudentCapabilitiesGateway(
          resolvedIdentity: const StudentIdentitySnapshot(
            kind: StudentKind.unknown,
            source: 'none',
          ),
        );
        final container = ProviderContainer(
          overrides: [
            studentCapabilitiesGatewayProvider.overrideWith(
              (_) async => gateway,
            ),
            appSettingsProvider.overrideWith(
              () => _FixedAppSettingsController(
                const AppSettingsState(academicStage: AcademicStage.graduate),
              ),
            ),
          ],
        );
        addTearDown(container.dispose);

        final snapshot = await container.read(studentIdentityProvider.future);
        expect(snapshot.kind, StudentKind.graduate);
        expect(snapshot.source, 'app_settings');
      },
    );

    test(
      'featureAvailabilityProvider conservatively allows while loading and blocks on conflict',
      () async {
        final completer = Completer<List<ApiCapabilityStatus>>();
        final gateway = _FakeStudentCapabilitiesGateway(
          resolvedIdentity: const StudentIdentitySnapshot(
            kind: StudentKind.undergraduate,
            source: 'info_profile',
          ),
          capabilitiesCompleter: completer,
        );
        final container = ProviderContainer(
          overrides: [
            studentCapabilitiesGatewayProvider.overrideWith(
              (_) async => gateway,
            ),
          ],
        );
        addTearDown(container.dispose);

        // Pending state: conservatively allow.
        final pending = container.read(
          featureAvailabilityProvider('graduate_income_result'),
        );
        expect(pending.available, isTrue);
        expect(pending.isPending, isTrue);

        // Resolve capability list marking graduate_income_result unavailable.
        completer.complete(const <ApiCapabilityStatus>[
          ApiCapabilityStatus(
            id: 'graduate_income_result',
            domain: 'bank',
            displayName: '研究生补助',
            surface: 'bank',
            audience: StudentAudience.graduateOnly,
            available: false,
            reason: '该接口仅面向研究生开放',
          ),
        ]);
        await container.read(apiAvailabilityProvider.future);

        final blocked = container.read(
          featureAvailabilityProvider('graduate_income_result'),
        );
        expect(blocked.available, isFalse);
        expect(blocked.isPending, isFalse);
        expect(blocked.reason, '该接口仅面向研究生开放');
      },
    );

    test('thuKitErrorMessage maps audience_not_supported with priority', () {
      const failure = ThuKitFailure(
        service: 'graduate_income',
        code: 'audience_not_supported',
      );
      expect(failure.isAudienceNotSupported, isTrue);
      expect(
        thuKitErrorMessage(failure),
        '当前账号身份不支持访问该专属功能',
      );
    });
  });

  group('ThudoCapabilityGate & 本/研 UI visibility', () {
    testWidgets(
      'ThudoCapabilityGate blocks child build and renders notice when unavailable',
      (tester) async {
        await tester.pumpWidget(
          _wrapWithScope(
            const ThudoCapabilityGate(
              apiId: 'graduate_income_result',
              featureName: '研究生补助',
              child: Text('SHOULD_NOT_RENDER'),
            ),
            [
              apiAvailabilityProvider.overrideWith(
                (_) async => buildApiAvailabilityMap(const [
                  ApiCapabilityStatus(
                    id: 'graduate_income_result',
                    domain: 'bank',
                    displayName: '研究生补助',
                    surface: 'bank',
                    audience: StudentAudience.graduateOnly,
                    available: false,
                    reason: '研究生补助仅面向研究生账号开放',
                  ),
                ]),
              ),
            ],
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('SHOULD_NOT_RENDER'), findsNothing);
        expect(
          find.byKey(
            const ValueKey('capability-gate-blocked-graduate_income_result'),
          ),
          findsOneWidget,
        );
        expect(find.text('研究生补助仅面向研究生账号开放'), findsOneWidget);
      },
    );

    testWidgets(
      'GraduateIncomePage shows capability gate notice for undergraduates',
      (tester) async {
        await tester.pumpWidget(
          _wrapWithScope(
            const GraduateIncomePage(),
            [
              apiAvailabilityProvider.overrideWith(
                (_) async => buildApiAvailabilityMap(const [
                  ApiCapabilityStatus(
                    id: 'graduate_income_result',
                    domain: 'bank',
                    displayName: '研究生补助',
                    surface: 'bank',
                    audience: StudentAudience.graduateOnly,
                    available: false,
                  ),
                ]),
              ),
            ],
          ),
        );
        await tester.pumpAndSettle();

        expect(
          find.byKey(
            const ValueKey('capability-gate-blocked-graduate_income_result'),
          ),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'PhysicalExamPage shows capability gate notice for graduates without querying',
      (tester) async {
        await tester.pumpWidget(
          _wrapWithScope(
            const PhysicalExamPage(),
            [
              apiAvailabilityProvider.overrideWith(
                (_) async => buildApiAvailabilityMap(const [
                  ApiCapabilityStatus(
                    id: 'physical_exam_result',
                    domain: 'physical_exam',
                    displayName: '体测成绩',
                    surface: 'physical_exam',
                    audience: StudentAudience.undergraduateOnly,
                    available: false,
                    reason: '体测成绩仅面向本科生开放',
                  ),
                ]),
              ),
            ],
          ),
        );
        await tester.pumpAndSettle();

        expect(
          find.byKey(
            const ValueKey('capability-gate-blocked-physical_exam_result'),
          ),
          findsOneWidget,
        );
        expect(find.text('体测成绩仅面向本科生开放'), findsOneWidget);
      },
    );

    testWidgets(
      'ServiceCatalogPage filters peer and portal entries by capabilityId',
      (tester) async {
        addTearDown(() => tester.binding.setSurfaceSize(null));
        await tester.binding.setSurfaceSize(const Size(1280, 960));

        await tester.pumpWidget(
          _wrapWithScope(
            ServiceCatalogPage(
              state: const ServiceCatalogReadyState(<ServiceItem>[]),
              peerServices: allPeerServices
                  .map((spec) => spec.toServiceItem())
                  .toList(growable: false),
            ),
            [
              studentIdentityProvider.overrideWith(
                (_) async => const StudentIdentitySnapshot(
                  kind: StudentKind.undergraduate,
                  source: 'test',
                ),
              ),
              apiAvailabilityProvider.overrideWith(
                (_) async => buildApiAvailabilityMap(const [
                  ApiCapabilityStatus(
                    id: 'graduate_income_result',
                    domain: 'bank',
                    displayName: '研究生补助',
                    surface: 'bank',
                    audience: StudentAudience.graduateOnly,
                    available: false,
                  ),
                  ApiCapabilityStatus(
                    id: 'physical_exam_result',
                    domain: 'physical_exam',
                    displayName: '体测成绩',
                    surface: 'physical_exam',
                    audience: StudentAudience.undergraduateOnly,
                    available: true,
                  ),
                  ApiCapabilityStatus(
                    id: 'graduate_course_selection',
                    domain: 'course_selection',
                    displayName: '研究生选课',
                    surface: 'course_selection',
                    audience: StudentAudience.graduateOnly,
                    available: false,
                  ),
                  ApiCapabilityStatus(
                    id: 'undergraduate_course_selection',
                    domain: 'course_selection',
                    displayName: '本科生选课',
                    surface: 'course_selection',
                    audience: StudentAudience.undergraduateOnly,
                    available: true,
                  ),
                ]),
              ),
            ],
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('体测成绩'), findsWidgets);
        expect(find.text('研究生补助'), findsNothing);
        expect(find.text('研究生选课'), findsNothing);
      },
    );

    test(
      'knownStudentApiAudiences and infoPortalServices use WebView-scoped IDs with zero stale removed IDs',
      () {
        const staleIds = <String>{
          'info_graduate_personal_plan_json',
          'info_major_training_plan_json',
          'info_thesis_review_status_json',
          'info_thesis_defense_info_json',
          'info_graduation_pre_apply_status_json',
          'info_degree_application_checklist_json',
        };
        for (final stale in staleIds) {
          expect(knownStudentApiAudiences.containsKey(stale), isFalse);
        }
        expect(
          knownStudentApiAudiences['major_curriculum_plan'],
          StudentAudience.undergraduateOnly,
        );
        expect(
          knownStudentApiAudiences['personal_study_plan'],
          StudentAudience.graduateOnly,
        );
        expect(
          knownStudentApiAudiences['grad_pre_graduation'],
          StudentAudience.graduateOnly,
        );
        expect(
          infoPortalServiceById['major_curriculum_plan']?.capabilityId,
          'major_curriculum_plan',
        );
        expect(
          infoPortalServiceById['personal_study_plan']?.capabilityId,
          'personal_study_plan',
        );
        expect(
          infoPortalServiceById['grad_pre_graduation']?.capabilityId,
          'grad_pre_graduation',
        );
        for (final spec in allInfoPortalServices) {
          expect(staleIds.contains(spec.capabilityId), isFalse);
        }
      },
    );

    test(
      'featureAvailabilityProvider localizes Rust machine reason codes, enforces retired APIs, maps aliases, and honors local identity on student_kind_unknown',
      () async {
        final gateway = _FakeStudentCapabilitiesGateway(
          resolvedIdentity: const StudentIdentitySnapshot(
            kind: StudentKind.unknown,
            source: 'unknown',
          ),
          capabilities: const [
            ApiCapabilityStatus(
              id: 'physical_exam_result',
              domain: 'sports',
              displayName: '体测成绩',
              surface: 'physical_exam',
              audience: StudentAudience.undergraduateOnly,
              available: false,
              reason: 'requires_undergraduate',
            ),
            ApiCapabilityStatus(
              id: 'bank_graduate_income_summary_json',
              domain: 'finance',
              displayName: '研究生补助',
              surface: 'finance',
              audience: StudentAudience.graduateOnly,
              available: false,
              reason: 'requires_graduate',
            ),
            ApiCapabilityStatus(
              id: 'graduate_course_selection',
              domain: 'course_selection',
              displayName: '研究生选课',
              surface: 'course_selection',
              audience: StudentAudience.graduateOnly,
              available: true,
              reason: 'student_kind_unknown',
            ),
            ApiCapabilityStatus(
              id: 'self_print_applications_json',
              domain: 'academic',
              displayName: '自助打印',
              surface: 'self_print',
              audience: StudentAudience.allStudents,
              available: true,
            ),
          ],
        );

        final container = ProviderContainer(
          overrides: [
            studentCapabilitiesGatewayProvider.overrideWith(
              (ref) async => gateway,
            ),
            appSettingsProvider.overrideWith(
              () => _FixedAppSettingsController(
                const AppSettingsState(
                  academicStage: AcademicStage.undergraduate,
                ),
              ),
            ),
          ],
        );
        addTearDown(container.dispose);

        await container.read(apiAvailabilityProvider.future);

        // 1. Raw Rust machine reason codes are localized to friendly Chinese.
        final phys = container.read(
          featureAvailabilityProvider('physical_exam_result'),
        );
        expect(phys.available, isFalse);
        expect(
          phys.reason,
          friendlyAudienceUnavailableReason(StudentAudience.undergraduateOnly),
        );

        // 2. Frontend alias maps to canonical Rust ID and localizes reason.
        final aliasIncome = container.read(
          featureAvailabilityProvider('bank_graduate_income_summary'),
        );
        expect(aliasIncome.available, isFalse);
        expect(
          aliasIncome.reason,
          friendlyAudienceUnavailableReason(StudentAudience.graduateOnly),
        );

        // 3. student_kind_unknown from Rust still respects local undergraduate identity.
        final gradCourse = container.read(
          featureAvailabilityProvider('graduate_course_selection'),
        );
        expect(gradCourse.available, isFalse);
        expect(
          gradCourse.reason,
          friendlyAudienceUnavailableReason(StudentAudience.graduateOnly),
        );

        // 4. Retired native APIs removed in thukit 3219a86/7cc48e8 are always blocked.
        for (final retiredId in retiredNativeStudentApiIds) {
          final retired = container.read(
            featureAvailabilityProvider(retiredId),
          );
          expect(retired.available, isFalse, reason: 'Expected $retiredId blocked');
          expect(retired.reason, contains('已下线'));
        }

        // 5. Missing graduate-only native IDs are blocked offline via knownStudentApiAudiences.
        final gradGrades = container.read(
          featureAvailabilityProvider('info_all_completed_grades_json'),
        );
        expect(gradGrades.available, isFalse);
        final gradStatus = container.read(
          featureAvailabilityProvider('info_student_status_info_json'),
        );
        expect(gradStatus.available, isFalse);
      },
    );
  });
}
