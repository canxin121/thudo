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
    this.capabilitiesCompleter,
  });

  final StudentIdentitySnapshot? resolvedIdentity;
  final StudentIdentitySnapshot? snapshotIdentity = null;
  final bool throwOnResolve = false;
  final List<ApiCapabilityStatus> capabilities = const <ApiCapabilityStatus>[];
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
  });
}
