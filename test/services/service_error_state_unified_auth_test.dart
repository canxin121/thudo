import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:thudo/core/core.dart';
import 'package:thudo/core/refresh_policy.dart';
import 'package:thudo/core/service_data_sync.dart';
import 'package:thudo/data/experience_preferences.dart';
import 'package:thudo/data/thukit_failure.dart';
import 'package:thudo/features/overview/widgets/service_glance_preview.dart';
import 'package:thudo/features/services/widgets/service_state_views.dart';
import 'package:thudo/state/campus_auth_controller.dart';

class _SpyCampusAuthController extends CampusAuthController {
  _SpyCampusAuthController({
    this.initialPhase = CampusAuthPhase.authenticated,
    this.phaseAfterSync = CampusAuthPhase.requiresSecondFactor,
  });

  final CampusAuthPhase initialPhase;
  final CampusAuthPhase phaseAfterSync;
  int synchronizeCalls = 0;
  bool? lastRespectCancelCooldown;
  final List<String> promptedServices = <String>[];

  @override
  Future<CampusAuthState> build() async => CampusAuthState(
    phase: initialPhase,
    username: '2024000001',
  );

  @override
  Future<void> synchronizeFromRuntime({
    bool respectCancelCooldown = true,
  }) async {
    synchronizeCalls += 1;
    lastRespectCancelCooldown = respectCancelCooldown;
    state = AsyncData(
      CampusAuthState(
        phase: phaseAfterSync,
        username: '2024000001',
        secondFactorMethods: phaseAfterSync == CampusAuthPhase.requiresSecondFactor
            ? const <String>['wechat', 'sms']
            : const <String>[],
      ),
    );
  }

  @override
  Future<CampusAuthState> ensureServiceSessionOrPrompt(String serviceId) async {
    promptedServices.add(serviceId);
    final next = CampusAuthState(
      phase: CampusAuthPhase.requiresSecondFactor,
      username: '2024000001',
      verificationScope: CampusVerificationScope.service,
      verificationServiceId: serviceId,
      secondFactorMethods: const <String>['wechat', 'sms'],
    );
    state = AsyncData(next);
    return next;
  }
}

Widget _host({
  required _SpyCampusAuthController controller,
  required Widget child,
}) => ProviderScope(
  overrides: [campusAuthProvider.overrideWith(() => controller)],
  child: MaterialApp(
    theme: ThudoTheme.light(),
    home: FTheme(
      data: FTheme.neutral.light.desktop,
      platform: FPlatformVariant.macOS,
      child: Scaffold(body: Center(child: child)),
    ),
  ),
);

void main() {
  test('requiresServiceSecondFactor ignores bare USEREG graphic captcha text', () {
    expect(
      requiresServiceSecondFactor('网络自助登录未通过，请检查账号、密码和图片验证码后重试'),
      isFalse,
    );
    expect(
      requiresServiceSecondFactor('网络自助登录需要人工完成图片验证码'),
      isFalse,
    );
    expect(requiresServiceSecondFactor('请输入图片验证码'), isFalse);

    expect(requiresServiceSecondFactor('second_factor'), isTrue);
    expect(requiresServiceSecondFactor('interaction_required'), isTrue);
    expect(requiresServiceSecondFactor('需要二次验证后继续'), isTrue);
    expect(requiresServiceSecondFactor('请先完成当前服务的二次认证'), isTrue);
    expect(requiresServiceSecondFactor('需要完成当前验证步骤后重试'), isTrue);
    expect(requiresServiceSecondFactor('统一认证需要额外验证'), isTrue);
  });

  testWidgets(
    'tapping 完成二次验证 routes to unified CampusAuthController without opening a per-card dialog',
    (tester) async {
      final controller = _SpyCampusAuthController(
        initialPhase: CampusAuthPhase.authenticated,
        phaseAfterSync: CampusAuthPhase.requiresSecondFactor,
      );
      var verifiedCalls = 0;
      var retryCalls = 0;

      await tester.pumpWidget(
        _host(
          controller: controller,
          child: ServiceErrorState(
            title: '需要二次验证',
            message: '统一认证需要额外验证，请完成当前验证步骤',
            onSecondFactorVerified: () => verifiedCalls += 1,
            onRetry: () => retryCalls += 1,
          ),
        ),
      );
      await tester.pumpAndSettle();

      final button = find.byKey(const ValueKey('service-second-factor-button'));
      expect(button, findsOneWidget);

      await tester.tap(button);
      await tester.pumpAndSettle();

      expect(controller.synchronizeCalls, 1);
      expect(verifiedCalls, 0);
      expect(retryCalls, 0);
      expect(find.byType(ThudoDialog), findsNothing);
      expect(find.byType(Dialog), findsNothing);
      expect(find.byType(AlertDialog), findsNothing);
    },
  );

  testWidgets(
    'falls back to onSecondFactorVerified or onRetry when runtime remains authenticated',
    (tester) async {
      final controller = _SpyCampusAuthController(
        initialPhase: CampusAuthPhase.authenticated,
        phaseAfterSync: CampusAuthPhase.authenticated,
      );
      var verifiedCalls = 0;
      var retryCalls = 0;

      await tester.pumpWidget(
        _host(
          controller: controller,
          child: ServiceErrorState(
            title: '需要二次验证',
            message: '请先完成当前服务的二次认证',
            onSecondFactorVerified: () => verifiedCalls += 1,
            onRetry: () => retryCalls += 1,
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey('service-second-factor-button')));
      await tester.pumpAndSettle();

      expect(controller.synchronizeCalls, 1);
      expect(controller.lastRespectCancelCooldown, isFalse);
      expect(verifiedCalls, 1);
      expect(retryCalls, 0);
      expect(find.byType(ThudoDialog), findsNothing);
    },
  );

  testWidgets(
    'ServiceGlancePreview shows actionable verify button on interaction_required without auto-retry loop and recovers on targeted sync',
    (tester) async {
      final controller = _SpyCampusAuthController(
        initialPhase: CampusAuthPhase.authenticated,
      );
      final now = DateTime.now().toUtc();
      final coordinator = ServiceRefreshCoordinator(clock: () => now);
      var shouldFail = true;
      var loadCalls = 0;

      Widget buildPreview({required String refreshKey}) => _host(
        controller: controller,
        child: ServiceGlancePreview(
          serviceId: 'electricity',
          enabled: true,
          refreshKey: refreshKey,
          refreshCoordinator: coordinator,
          peek: (_) async => null,
          load: (_) async {
            loadCalls += 1;
            if (shouldFail) {
              throw const ThuKitFailure(
                service: 'electricity',
                code: 'interaction_required',
              );
            }
            return ServiceGlanceData(
              headline: '42.50',
              detail: '宿舍剩余电量',
              source: 'live',
              status: 'ok',
              generatedAt: now.toIso8601String(),
            );
          },
        ),
      );

      await tester.pumpWidget(buildPreview(refreshKey: 'r1'));
      await tester.pumpAndSettle();

      expect(loadCalls, 1);
      expect(find.text('需要二次验证'), findsOneWidget);
      expect(find.text('去验证'), findsOneWidget);
      expect(controller.promptedServices, isEmpty);

      // Overview refreshKey changes must NOT auto-retry a 2FA-blocked card.
      await tester.pumpWidget(buildPreview(refreshKey: 'r2'));
      await tester.pumpAndSettle();
      expect(loadCalls, 1);

      // Tapping the actionable card prompts ensureServiceSessionOrPrompt.
      await tester.tap(find.byKey(const ValueKey('glance-verify-electricity')));
      await tester.pumpAndSettle();
      expect(controller.promptedServices, const ['electricity']);

      // Targeted ServiceDataSyncBus notification for electricity recovers the
      // card without requiring a global ServiceDataSyncBus.reset().
      shouldFail = false;
      ServiceDataSyncBus.instance.notifyUpdated('electricity');
      await tester.pumpAndSettle();
      expect(loadCalls, 2);
      expect(find.text('42.50'), findsOneWidget);
      expect(find.text('需要二次验证'), findsNothing);
    },
  );
}
