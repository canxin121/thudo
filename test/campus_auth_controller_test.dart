import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:thudo/data/campus_runtime.dart';
import 'package:thudo/src/rust/api/campus.dart' as campus_api;
import 'package:thudo/src/rust/api/runtime.dart' as runtime_api;
import 'package:thudo/src/rust/api/service_catalog.dart' as service_catalog_api;
import 'package:thudo/state/campus_auth_controller.dart';

class _SecondFactorRuntime implements CampusRuntimeGateway {
  var _state = 'signed_out';
  String? lastMethod;
  bool? lastTrustDevice;
  bool? lastGraduate;
  bool? lastStageSelectionExplicit;
  bool? lastRememberCredentials;

  runtime_api.CampusRuntimeStatusDto _status() {
    return runtime_api.CampusRuntimeStatusDto(
      state: _state,
      username: _state == 'signed_out' ? null : 'student',
      secondFactorMethods: _state == 'requires_second_factor'
          ? const ['sms', 'totp']
          : const [],
      maskedPhone: _state == 'requires_second_factor' ? '138****0000' : null,
      overviewAvailable: _state == 'authenticated',
      automaticRecoveryEnabled: false,
      error: null,
    );
  }

  @override
  Future<runtime_api.CampusRuntimeStatusDto> status() async => _status();

  @override
  Future<runtime_api.CampusRuntimeStatusDto> login({
    required String username,
    required String password,
    bool? graduate,
    bool stageSelectionExplicit = false,
    bool trustDevice = false,
    bool rememberCredentials = false,
  }) async {
    lastGraduate = graduate;
    lastStageSelectionExplicit = stageSelectionExplicit;
    lastTrustDevice = trustDevice;
    lastRememberCredentials = rememberCredentials;
    _state = 'requires_second_factor';
    return _status();
  }

  @override
  Future<runtime_api.CampusRuntimeStatusDto> sendSecondFactorCode({
    required String method,
  }) async {
    lastMethod = method;
    return _status();
  }

  @override
  Future<runtime_api.CampusRuntimeStatusDto> completeSecondFactor({
    required String method,
    required String verificationCode,
  }) async {
    lastMethod = method;
    _state = 'authenticated';
    return _status();
  }

  @override
  Future<campus_api.CampusOverviewFacadeDto> loadOverview({
    required String date,
  }) async => throw UnimplementedError();

  @override
  Future<CampusGradeReport> loadGrades() async => throw UnimplementedError();

  @override
  Future<runtime_api.CampusRuntimeStatusDto> logout() async {
    _state = 'signed_out';
    return _status();
  }
}

class _ErrorRuntime implements CampusRuntimeGateway {
  _ErrorRuntime({this.statusError, required this.thrownError});

  final String? statusError;
  final Object thrownError;

  runtime_api.CampusRuntimeStatusDto _status() {
    return runtime_api.CampusRuntimeStatusDto(
      state: 'signed_out',
      secondFactorMethods: const [],
      overviewAvailable: false,
      automaticRecoveryEnabled: false,
      error: statusError,
    );
  }

  @override
  Future<runtime_api.CampusRuntimeStatusDto> status() async => _status();

  @override
  Future<runtime_api.CampusRuntimeStatusDto> login({
    required String username,
    required String password,
    bool? graduate,
    bool stageSelectionExplicit = false,
    bool trustDevice = false,
    bool rememberCredentials = false,
  }) async {
    throw thrownError;
  }

  @override
  Future<runtime_api.CampusRuntimeStatusDto> sendSecondFactorCode({
    required String method,
  }) async => _status();

  @override
  Future<runtime_api.CampusRuntimeStatusDto> completeSecondFactor({
    required String method,
    required String verificationCode,
  }) async => _status();

  @override
  Future<campus_api.CampusOverviewFacadeDto> loadOverview({
    required String date,
  }) async => throw UnimplementedError();

  @override
  Future<CampusGradeReport> loadGrades() async => throw UnimplementedError();

  @override
  Future<runtime_api.CampusRuntimeStatusDto> logout() async => _status();
}

class _IndependentNetworkRuntime extends _SecondFactorRuntime
    implements UseregRuntimeGateway, CampusServiceSessionRuntimeGateway {
  var startUseregCalls = 0;
  var refreshCaptchaCalls = 0;
  String? completedVerifyCode;
  String? completedSmsCode;

  @override
  Future<UseregCaptcha> startUseregLogin({
    required String username,
    required String password,
  }) async {
    startUseregCalls += 1;
    return UseregCaptcha(
      contentType: 'image/png',
      bytes: Uint8List.fromList(const [1, 2, 3]),
    );
  }

  @override
  Future<UseregCaptcha> refreshUseregCaptcha() async {
    refreshCaptchaCalls += 1;
    return UseregCaptcha(
      contentType: 'image/png',
      bytes: Uint8List.fromList(const [4, 5, 6]),
    );
  }

  @override
  Future<runtime_api.CampusRuntimeStatusDto> completeUseregLogin({
    required String verifyCode,
    String? smsCode,
  }) async {
    completedVerifyCode = verifyCode;
    completedSmsCode = smsCode;
    return const runtime_api.CampusRuntimeStatusDto(
      state: 'authenticated',
      username: 'student',
      secondFactorMethods: [],
      overviewAvailable: true,
      automaticRecoveryEnabled: false,
    );
  }

  @override
  Future<service_catalog_api.ServiceCatalogDto> serviceCatalog() async {
    return const service_catalog_api.ServiceCatalogDto(services: []);
  }

  @override
  Future<runtime_api.CampusRuntimeStatusDto> establishServiceSession({
    required String service,
  }) async {
    return const runtime_api.CampusRuntimeStatusDto(
      state: 'authenticated',
      secondFactorMethods: [],
      overviewAvailable: true,
      automaticRecoveryEnabled: false,
    );
  }

  @override
  Future<runtime_api.CampusRuntimeStatusDto> loginTunet({
    required String username,
    required String password,
  }) async {
    return const runtime_api.CampusRuntimeStatusDto(
      state: 'authenticated',
      secondFactorMethods: [],
      overviewAvailable: true,
      automaticRecoveryEnabled: false,
    );
  }
}

void main() {
  test('keeps the Rust session available across second-factor steps', () async {
    final runtime = _SecondFactorRuntime();
    final container = ProviderContainer(
      overrides: [campusRuntimeProvider.overrideWith((ref) async => runtime)],
    );
    addTearDown(container.dispose);

    final initial = await container.read(campusAuthProvider.future);
    expect(initial.phase, CampusAuthPhase.signedOut);

    final controller = container.read(campusAuthProvider.notifier);
    await controller.login(username: 'student', password: 'password');
    expect(runtime.lastTrustDevice, isFalse);
    expect(
      container.read(campusAuthProvider).value?.phase,
      CampusAuthPhase.requiresSecondFactor,
    );

    await controller.sendSecondFactorCode('sms');
    expect(runtime.lastMethod, 'sms');
    await controller.completeSecondFactor(
      method: 'sms',
      verificationCode: '123456',
    );

    final authenticated = container.read(campusAuthProvider).value;
    expect(authenticated?.phase, CampusAuthPhase.authenticated);
    expect(authenticated?.username, 'student');
  });

  test(
    'routes independent USEREG login controls through the same runtime',
    () async {
      final runtime = _IndependentNetworkRuntime();
      final container = ProviderContainer(
        overrides: [campusRuntimeProvider.overrideWith((ref) async => runtime)],
      );
      addTearDown(container.dispose);

      final controller = container.read(campusAuthProvider.notifier);
      final captcha = await controller.startUseregLogin(
        username: 'student',
        password: 'network-password',
      );
      expect(runtime.startUseregCalls, 1);
      expect(captcha.contentType, 'image/png');
      expect(captcha.bytes, [1, 2, 3]);

      await controller.refreshUseregCaptcha();
      expect(runtime.refreshCaptchaCalls, 1);

      final status = await controller.completeUseregLogin(
        verifyCode: 'captcha-code',
        smsCode: ' sms-code ',
      );
      expect(status.state, 'authenticated');
      expect(runtime.completedVerifyCode, 'captcha-code');
      expect(runtime.completedSmsCode, 'sms-code');
    },
  );

  test(
    'keeps stage and trust choices while always saving local login credentials',
    () async {
      final runtime = _SecondFactorRuntime();
      final container = ProviderContainer(
        overrides: [campusRuntimeProvider.overrideWith((ref) async => runtime)],
      );
      addTearDown(container.dispose);

      await container.read(campusAuthProvider.future);
      await container
          .read(campusAuthProvider.notifier)
          .login(
            username: 'student',
            password: 'password',
            graduate: true,
            stageSelectionExplicit: true,
            trustDevice: true,
            rememberCredentials: false,
          );

      expect(runtime.lastGraduate, isTrue);
      expect(runtime.lastStageSelectionExplicit, isTrue);
      expect(runtime.lastTrustDevice, isTrue);
      expect(runtime.lastRememberCredentials, isTrue);
    },
  );

  test(
    'passes the explicit automatic-recovery choice through the gateway',
    () async {
      final runtime = _SecondFactorRuntime();
      final container = ProviderContainer(
        overrides: [campusRuntimeProvider.overrideWith((ref) async => runtime)],
      );
      addTearDown(container.dispose);

      await container.read(campusAuthProvider.future);
      await container
          .read(campusAuthProvider.notifier)
          .login(
            username: 'student',
            password: 'password',
            rememberCredentials: true,
          );

      expect(runtime.lastRememberCredentials, isTrue);
      expect(runtime.lastStageSelectionExplicit, isFalse);
    },
  );

  test('maps runtime failures to stable UI messages', () {
    expect(
      runtimeErrorMessage(
        Exception('https://id.example.test/check?ticket=secret-token'),
      ),
      '请求未完成，原因尚未确认，请重试',
    );
    expect(
      runtimeErrorMessage(Exception('用户名或密码错误，请检查后重试')),
      '用户名或密码错误，请检查后重试',
    );
    expect(
      runtimeErrorMessage(Exception('统一认证暂时不可用，请稍后重试')),
      '统一认证暂时不可用，请稍后重试',
    );
    expect(
      runtimeErrorMessage(Exception('统一认证未通过，具体原因待确认，请查看认证诊断')),
      '统一认证未通过，具体原因待确认，请稍后重试',
    );
    expect(
      runtimeErrorMessage(Exception('terminal_device_metadata_unavailable')),
      'THUdo 本地设备标识不可用，请重启应用或清除本地数据并恢复后重试',
    );
    expect(
      runtimeErrorMessage(Exception('统一认证成功页未找到服务票据，请稍后重试')),
      '统一认证登录未完成，请重新登录',
    );
    expect(
      runtimeErrorMessage(Exception('校园数据服务暂时不可用，请稍后重试')),
      '校园数据服务暂时不可用，请稍后重试',
    );
    expect(
      runtimeErrorMessage(Exception('THUdo 私有凭证库暂时不可用，无法确认已取消自动续接')),
      'THUdo 私有凭证库暂时不可用，无法确认已取消自动续接',
    );
  });

  test('prefers a safe status error over a generic FFI exception', () async {
    final runtime = _ErrorRuntime(
      statusError: '统一认证暂时不可用，请稍后重试',
      thrownError: Exception('request failed: https://id.example.test/check'),
    );
    final container = ProviderContainer(
      overrides: [campusRuntimeProvider.overrideWith((ref) async => runtime)],
    );
    addTearDown(container.dispose);

    await container.read(campusAuthProvider.future);
    await container
        .read(campusAuthProvider.notifier)
        .login(username: 'student', password: 'password');

    expect(container.read(campusAuthProvider).value?.error, '统一认证暂时不可用，请稍后重试');
  });

  test(
    'prefers a safe data-service status error over another category',
    () async {
      final runtime = _ErrorRuntime(
        statusError: '校园数据服务暂时不可用，请稍后重试',
        thrownError: Exception('统一认证暂时不可用，请稍后重试'),
      );
      final container = ProviderContainer(
        overrides: [campusRuntimeProvider.overrideWith((ref) async => runtime)],
      );
      addTearDown(container.dispose);

      await container.read(campusAuthProvider.future);
      await container
          .read(campusAuthProvider.notifier)
          .login(username: 'student', password: 'password');

      expect(
        container.read(campusAuthProvider).value?.error,
        '校园数据服务暂时不可用，请稍后重试',
      );
    },
  );

  test('rejects unsafe status errors without exposing URL or ticket', () async {
    const secretUrl = 'https://id.example.test/check?ticket=secret-ticket';
    final runtime = _ErrorRuntime(
      statusError: secretUrl,
      thrownError: Exception('request failed: $secretUrl'),
    );
    final container = ProviderContainer(
      overrides: [campusRuntimeProvider.overrideWith((ref) async => runtime)],
    );
    addTearDown(container.dispose);

    await container.read(campusAuthProvider.future);
    await container
        .read(campusAuthProvider.notifier)
        .login(username: 'student', password: 'password');

    final message = container.read(campusAuthProvider).value?.error;
    expect(message, '请求未完成，原因尚未确认，请重试');
    expect(message, isNot(contains('https://')));
    expect(message, isNot(contains('secret-ticket')));
  });

  test('maps private app data directory failure to actionable message', () {
    expect(
      runtimeErrorMessage(StateError('应用私有数据目录不可用')),
      'THUdo 应用私有数据目录不可用，请检查应用数据目录权限后重试',
    );
  });

  test('filters unsafe errors from an initial status snapshot', () {
    final state = CampusAuthState.fromStatus(
      const runtime_api.CampusRuntimeStatusDto(
        state: 'signed_out',
        secondFactorMethods: [],
        overviewAvailable: false,
        automaticRecoveryEnabled: false,
        error: 'https://id.example.test/check?ticket=secret-ticket',
      ),
    );

    expect(state.error, isNull);
  });

  test('keeps the non-sensitive automatic-recovery opt-in in auth state', () {
    final state = CampusAuthState.fromStatus(
      const runtime_api.CampusRuntimeStatusDto(
        state: 'expired',
        username: 'student',
        secondFactorMethods: [],
        overviewAvailable: false,
        automaticRecoveryEnabled: true,
      ),
    );

    expect(state.automaticRecoveryEnabled, isTrue);
  });

  test('preserves safe Rust recovery status errors for the login surface', () {
    for (final message in [
      '登录状态已恢复，但门户续接未通过验证',
      'WebVPN 门户需要交互认证，已保留其他会话',
      'THUdo 私有凭证记录不可用，请重新登录确认自动续接',
      '本地会话已过期，请重新登录',
    ]) {
      final state = CampusAuthState.fromStatus(
        runtime_api.CampusRuntimeStatusDto(
          state: 'expired',
          username: 'student',
          secondFactorMethods: const [],
          overviewAvailable: false,
          automaticRecoveryEnabled: true,
          error: message,
        ),
      );
      expect(state.error, message);
    }
  });

  test(
    'updates to an already fetched expired status without another request',
    () async {
      final runtime = _SecondFactorRuntime();
      final container = ProviderContainer(
        overrides: [campusRuntimeProvider.overrideWith((ref) async => runtime)],
      );
      addTearDown(container.dispose);

      await container.read(campusAuthProvider.future);
      container
          .read(campusAuthProvider.notifier)
          .updateFromStatus(
            const runtime_api.CampusRuntimeStatusDto(
              state: 'expired',
              username: 'student',
              secondFactorMethods: [],
              overviewAvailable: false,
              automaticRecoveryEnabled: true,
            ),
          );

      final state = container.read(campusAuthProvider).requireValue;
      expect(state.phase, CampusAuthPhase.expired);
      expect(state.username, 'student');
      expect(state.automaticRecoveryEnabled, isTrue);
    },
  );
}
