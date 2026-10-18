import 'package:flutter_test/flutter_test.dart';
import 'package:shuimuli/app.dart';
import 'package:shuimuli/data/campus_runtime.dart';
import 'package:shuimuli/features/services/service_workspace_page.dart';
import 'package:shuimuli/state/campus_auth_controller.dart';

void main() {
  test(
    'reference audit all advertised workspace destinations have explicit application routes',
    () {
      expect(serviceWorkspaceFeatures.length, 9);
      var count = 0;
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
          count++;
        }
      }
      expect(count, 20);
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
