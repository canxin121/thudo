import 'package:flutter_test/flutter_test.dart';
import 'package:thudo/app.dart';
import 'package:thudo/data/campus_runtime.dart';
import 'package:thudo/features/services/service_workspace_page.dart';
import 'package:thudo/state/campus_auth_controller.dart';

void main() {
  test(
    'reference audit all advertised workspace destinations have explicit application routes',
    () {
      expect(serviceWorkspaceFeatures.length, 9);
      var destinationCount = 0;
      var capabilityCount = 0;
      for (final service in serviceWorkspaceFeatures.entries) {
        expect(
          service.value.map((f) => f.key).toSet().length,
          service.value.length,
        );
        for (final feature in service.value) {
          expect(
            serviceActionRouteFor(service.key, feature.key),
            isNot(CampusServiceActionRoute.unsupported),
            reason: '${service.key}/${feature.key}',
          );
          destinationCount++;
          for (final capability in feature.capabilityKeys) {
            expect(
              serviceActionRouteFor(service.key, capability),
              isNot(CampusServiceActionRoute.unsupported),
              reason: '${service.key}/$capability',
            );
            capabilityCount++;
          }
        }
      }
      expect(destinationCount, 10);
      expect(capabilityCount, 17);
      expect(
        serviceWorkspaceFeatureKey('learn', 'read_announcements'),
        'read_courses',
      );
      expect(
        serviceWorkspaceFeatureKey('electricity', 'read_electricity_history'),
        'read_electricity_remainder',
      );
      expect(
        serviceWorkspaceFeatureKey('campus_card', 'read_card_transactions'),
        'read_card_balance',
      );
      expect(
        serviceWorkspaceFeatureKey('usereg', 'read_network_balance'),
        'manage_online_devices',
      );
      expect(
        serviceWorkspaceFeatureKey('usereg', 'read_network_account'),
        'manage_online_devices',
      );
      expect(
        serviceWorkspaceFeatureKey('registrar', 'read_exams'),
        'read_grades',
      );
      expect(
        serviceActionRouteFor('usereg', 'login_service'),
        CampusServiceActionRoute.useregLogin,
      );
      // Separate reference products are not silently advertised as implemented.
      for (final key in [
        'search_library',
        'read_library_loans',
        'book_library_seat',
        'recharge_card',
      ]) {
        expect(
          serviceWorkspaceFeatures.values
              .expand((items) => items)
              .any((f) => f.key == key),
          isFalse,
        );
      }
    },
  );

  test(
    'reference audit backend captcha phase errors survive status publication without leaking arbitrary text',
    () {
      for (final message in [
        '网络自助验证码已失效，请手动刷新图片后重试',
        '网络自助登录页面已过期，请重新输入账号密码获取验证码',
        '统一认证需要图形验证码，App 暂未支持该验证流程，登录未完成',
      ]) {
        final state = CampusAuthState.fromStatus(
          CampusRuntimeStatus(
            state: 'authenticated',
            secondFactorMethods: [],
            overviewAvailable: true,
            automaticRecoveryEnabled: false,
            error: message,
          ),
        );
        expect(state.error, message);
        expect(runtimeErrorMessage(StateError(message)), message);
      }
      expect(
        CampusAuthState.fromStatus(
          const CampusRuntimeStatus(
            state: 'signed_out',
            secondFactorMethods: [],
            overviewAvailable: false,
            automaticRecoveryEnabled: false,
            error: 'arbitrary-server-body-secret',
          ),
        ).error,
        isNull,
      );
    },
  );
}
