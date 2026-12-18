import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:thudo/core/core.dart';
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

  @override
  Future<CampusAuthState> build() async => CampusAuthState(
    phase: initialPhase,
    username: '2024000001',
  );

  @override
  Future<void> synchronizeFromRuntime() async {
    synchronizeCalls += 1;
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
      expect(verifiedCalls, 1);
      expect(retryCalls, 0);
      expect(find.byType(ThudoDialog), findsNothing);
    },
  );
}
