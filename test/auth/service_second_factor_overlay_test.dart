import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:thudo/app.dart';
import 'package:thudo/core/service_data_sync.dart';
import 'package:thudo/data/experience_preferences.dart';
import 'package:thudo/data/residence_preferences.dart';
import 'package:thudo/features/auth/second_factor_page.dart';
import 'package:thudo/features/overview/overview_data.dart';
import 'package:thudo/features/shell/app_shell.dart';
import 'package:thudo/state/app_settings_controller.dart';
import 'package:thudo/state/campus_auth_controller.dart';
import 'package:thudo/state/experience_controller.dart';
import 'package:thudo/state/overview_controller.dart';
import 'package:thudo/state/residence_preferences_controller.dart';
import 'package:thudo/state/student_capabilities_controller.dart';
import 'package:thudo/state/thukit_client_provider.dart';
import 'package:thukit/thukit.dart' hide AcademicStage;

class _FakeOverlayIdentityAuthClient implements IdentityAuthClient {
  _FakeOverlayIdentityAuthClient(this._owner);

  final _FakeOverlayThuKitClient _owner;

  @override
  Future<IdentityLoginResult?> interaction() async {
    if (!_owner.hasPendingServiceInteraction) return null;
    return IdentityLoginResult(
      status: _owner.buildStatus(),
      requiresInteraction: true,
      methods: const [SecondFactorMethod.wechat, SecondFactorMethod.sms],
      maskedPhone: '138****0000',
    );
  }

  @override
  Future<AuthStatus> establishServiceSession(String service) async {
    _owner.hasPendingServiceInteraction = true;
    return _owner.buildStatus();
  }

  @override
  Future<AuthStatus> completeServiceSecondFactor({
    SecondFactorMethod method = SecondFactorMethod.wechat,
    required String verificationCode,
  }) async {
    _owner.hasPendingServiceInteraction = false;
    return _owner.buildStatus();
  }

  @override
  Future<bool> cancelServiceSecondFactor() async {
    _owner.hasPendingServiceInteraction = false;
    return true;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeOverlayAuthClient implements AuthClient {
  _FakeOverlayAuthClient(this._owner)
    : identity = _FakeOverlayIdentityAuthClient(_owner);

  final _FakeOverlayThuKitClient _owner;

  @override
  final _FakeOverlayIdentityAuthClient identity;

  @override
  Future<AuthStatus> status() async => _owner.buildStatus();

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeOverlayThuKitClient implements ThuKitClient {
  _FakeOverlayThuKitClient() {
    auth = _FakeOverlayAuthClient(this);
  }

  @override
  late final AuthClient auth;

  bool hasPendingServiceInteraction = false;

  AuthStatus buildStatus() => const AuthStatus(
    identity: AccountStatus(AccountState.authenticated, username: '2024000001'),
    selfService: AccountStatus(AccountState.signedOut),
  );

  @override
  void dispose() {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _StaticOverviewController extends OverviewController {
  @override
  Future<OverviewData> build() async => const OverviewData();

  @override
  Future<void> refresh({bool force = false}) async {}
}

class _StaticExperienceController extends ExperienceController {
  @override
  Future<DashboardPreferences> build() async =>
      const DashboardPreferences(autoRefresh: false, preload: false);
}

class _StaticResidenceController extends ResidencePreferencesController {
  @override
  Future<ResidencePreferences> build() async => const ResidencePreferences();
}

class _StaticSettingsController extends AppSettingsController {
  @override
  AppSettingsState build() => const AppSettingsState();
}

void main() {
  testWidgets(
    'service-scoped 2FA keeps ThudoAppShell mounted, shows service label, and avoids sync-bus reset or unrelated invalidations',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(1200, 900);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final client = _FakeOverlayThuKitClient();
      var studentIdentityBuilds = 0;

      final container = ProviderContainer(
        overrides: [
          thuKitClientProvider.overrideWith((ref) async => client),
          overviewProvider.overrideWith(_StaticOverviewController.new),
          experiencePreferencesProvider.overrideWith(
            _StaticExperienceController.new,
          ),
          residencePreferencesProvider.overrideWith(
            _StaticResidenceController.new,
          ),
          appSettingsProvider.overrideWith(_StaticSettingsController.new),
          studentIdentityProvider.overrideWith((ref) async {
            studentIdentityBuilds += 1;
            return const StudentIdentitySnapshot(
              kind: StudentKind.undergraduate,
              source: 'test',
              studentId: '2024000001',
              identityTypeLabel: '本科生',
            );
          }),
        ],
      );
      addTearDown(container.dispose);

      // Prime an unrelated provider so we can verify it is not invalidated.
      await container.read(studentIdentityProvider.future);
      expect(studentIdentityBuilds, 1);

      await tester.pumpWidget(
        UncontrolledProviderScope(container: container, child: const ThudoApp()),
      );
      await tester.pumpAndSettle();

      expect(find.byType(ThudoAppShell), findsOneWidget);
      expect(find.byType(SecondFactorPage), findsNothing);
      final shellElementBefore = tester.element(find.byType(ThudoAppShell));

      // Trigger service-scoped 2FA for electricity.
      await container
          .read(campusAuthProvider.notifier)
          .ensureServiceSessionOrPrompt('electricity');
      await tester.pumpAndSettle();

      // ThudoAppShell MUST remain mounted with the exact same Element instance
      // while SecondFactorPage overlays on top with a ModalBarrier.
      expect(find.byType(ThudoAppShell), findsOneWidget);
      expect(
        identical(
          tester.element(find.byType(ThudoAppShell)),
          shellElementBefore,
        ),
        isTrue,
      );
      expect(find.byType(SecondFactorPage), findsOneWidget);
      expect(
        find.byKey(const ValueKey<String>('service-second-factor-barrier')),
        findsOneWidget,
      );
      expect(find.text('触发服务：宿舍电费'), findsOneWidget);
      expect(find.text('取消验证'), findsOneWidget);

      // Completing service-scoped 2FA must NOT reset ServiceDataSyncBus or
      // invalidate unrelated providers, and must keep ThudoAppShell mounted.
      final resetBefore = ServiceDataSyncBus.instance.resetGeneration;
      final electricityRevBefore = ServiceDataSyncBus.instance.revisionOf(
        'electricity',
      );
      await container
          .read(campusAuthProvider.notifier)
          .completeSecondFactor(method: 'wechat', verificationCode: '123456');
      await tester.pumpAndSettle();

      expect(find.byType(SecondFactorPage), findsNothing);
      expect(find.byType(ThudoAppShell), findsOneWidget);
      expect(
        identical(
          tester.element(find.byType(ThudoAppShell)),
          shellElementBefore,
        ),
        isTrue,
      );
      expect(ServiceDataSyncBus.instance.resetGeneration, resetBefore);
      expect(
        ServiceDataSyncBus.instance.revisionOf('electricity'),
        electricityRevBefore + 1,
      );
      expect(studentIdentityBuilds, 1);

      // Trigger again and cancel via cancelPendingVerification: shell stays
      // mounted and no reset or immediate re-trigger occurs.
      await container
          .read(campusAuthProvider.notifier)
          .ensureServiceSessionOrPrompt('electricity');
      await tester.pumpAndSettle();
      expect(find.byType(SecondFactorPage), findsOneWidget);

      await container
          .read(campusAuthProvider.notifier)
          .cancelPendingVerification();
      await tester.pumpAndSettle();

      expect(find.byType(SecondFactorPage), findsNothing);
      expect(find.byType(ThudoAppShell), findsOneWidget);
      expect(
        identical(
          tester.element(find.byType(ThudoAppShell)),
          shellElementBefore,
        ),
        isTrue,
      );
      expect(ServiceDataSyncBus.instance.resetGeneration, resetBefore);
    },
  );
}
