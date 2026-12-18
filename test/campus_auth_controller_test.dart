import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:thudo/core/service_data_sync.dart';
import 'package:thudo/data/thukit_failure.dart';
import 'package:thudo/state/campus_auth_controller.dart';
import 'package:thudo/state/thukit_client_provider.dart';
import 'package:thukit/auth.dart';

class _FakeIdentityAuthClient implements IdentityAuthClient {
  _FakeIdentityAuthClient(this._owner);

  final _FakeThuKitClient _owner;

  @override
  Future<IdentityLoginResult?> interaction() async {
    if (_owner.pendingServiceInteraction != null) {
      return _owner.pendingServiceInteraction;
    }
    if (_owner.identityState != AccountState.needsInteraction) return null;
    return IdentityLoginResult(
      status: _owner.buildStatus(),
      requiresInteraction: true,
      methods: const [SecondFactorMethod.sms, SecondFactorMethod.totp],
      maskedPhone: '138****0000',
    );
  }

  @override
  Future<AuthStatus> sendServiceSecondFactorCode(
    SecondFactorMethod method,
  ) async {
    _owner.lastServiceMethod = method;
    _owner.sendServiceSecondFactorCalls += 1;
    return _owner.buildStatus();
  }

  @override
  Future<AuthStatus> completeServiceSecondFactor({
    SecondFactorMethod method = SecondFactorMethod.wechat,
    required String verificationCode,
  }) async {
    _owner.lastServiceMethod = method;
    _owner.lastServiceCode = verificationCode;
    _owner.completeServiceSecondFactorCalls += 1;
    _owner.pendingServiceInteraction = null;
    return _owner.buildStatus();
  }

  @override
  Future<bool> cancelServiceSecondFactor() async {
    _owner.cancelServiceSecondFactorCalls += 1;
    final had = _owner.pendingServiceInteraction != null;
    _owner.pendingServiceInteraction = null;
    return had;
  }

  @override
  Future<AuthStatus> establishServiceSession(String service) async {
    _owner.establishedServices.add(service);
    final handler = _owner.onEstablishServiceSession;
    if (handler != null) {
      return handler(service);
    }
    return _owner.buildStatus();
  }

  @override
  Future<AuthStatus> revalidateRestoredSession() async {
    if (_owner.identityState == AccountState.restoredUnverified) {
      _owner.identityState = AccountState.authenticated;
    }
    return _owner.buildStatus();
  }

  @override
  Future<IdentityLoginResult> login({
    required String username,
    required String password,
    LoginStage stage = LoginStage.auto,
    bool trustDevice = false,
    bool rememberCredentials = false,
  }) async {
    if (_owner.loginError != null) {
      throw _owner.loginError!;
    }
    _owner.lastStage = stage;
    _owner.lastTrustDevice = trustDevice;
    _owner.lastRememberCredentials = rememberCredentials;
    _owner.identityUsername = username;
    _owner.identityState = AccountState.needsInteraction;
    return IdentityLoginResult(
      status: _owner.buildStatus(),
      requiresInteraction: true,
      methods: const [SecondFactorMethod.sms, SecondFactorMethod.totp],
      maskedPhone: '138****0000',
    );
  }

  @override
  Future<IdentityLoginResult> sendCode(SecondFactorMethod method) async {
    _owner.lastMethod = method;
    return IdentityLoginResult(
      status: _owner.buildStatus(),
      requiresInteraction: true,
      methods: const [SecondFactorMethod.sms, SecondFactorMethod.totp],
      maskedPhone: '138****0000',
    );
  }

  @override
  Future<IdentityLoginResult> submitCode({
    required SecondFactorMethod method,
    required String code,
  }) async {
    _owner.lastMethod = method;
    _owner.identityState = AccountState.authenticated;
    return IdentityLoginResult(
      status: _owner.buildStatus(),
      requiresInteraction: false,
      methods: const [],
    );
  }

  @override
  Future<AuthStatus> logout() async {
    _owner.identityState = AccountState.signedOut;
    _owner.identityUsername = null;
    return _owner.buildStatus();
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeSelfServiceAuthClient implements SelfServiceAuthClient {
  _FakeSelfServiceAuthClient(this._owner);

  final _FakeThuKitClient _owner;

  @override
  Future<SelfServiceCaptcha> startLogin({
    required String username,
    required String password,
    bool rememberCredentials = false,
  }) async {
    _owner.startUseregCalls += 1;
    _owner.lastUseregRememberCredentials = rememberCredentials;
    return SelfServiceCaptcha(
      contentType: 'image/png',
      bytes: Uint8List.fromList(const [1, 2, 3]),
    );
  }

  @override
  Future<SelfServiceCaptcha> refreshCaptcha() async {
    _owner.refreshCaptchaCalls += 1;
    return SelfServiceCaptcha(
      contentType: 'image/png',
      bytes: Uint8List.fromList(const [4, 5, 6]),
    );
  }

  @override
  Future<SelfServiceLoginResult> submitCaptcha({
    required String answer,
    String? smsCode,
  }) async {
    _owner.completedVerifyCode = answer;
    _owner.completedSmsCode = smsCode;
    _owner.selfServiceState = AccountState.authenticated;
    _owner.selfServiceUsername = 'student';
    return SelfServiceLoginResult(
      status: _owner.buildStatus(),
      requiresInteraction: false,
      credentialsSaved: false,
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeAuthClient implements AuthClient {
  _FakeAuthClient(this._owner)
    : identity = _FakeIdentityAuthClient(_owner),
      selfService = _FakeSelfServiceAuthClient(_owner);

  final _FakeThuKitClient _owner;

  @override
  final _FakeIdentityAuthClient identity;

  @override
  final _FakeSelfServiceAuthClient selfService;

  @override
  Future<AuthStatus> status() async => _owner.buildStatus();

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeThuKitClient implements ThuKitClient {
  _FakeThuKitClient({this.loginError}) {
    auth = _FakeAuthClient(this);
  }

  @override
  late final AuthClient auth;

  AccountState identityState = AccountState.signedOut;
  String? identityUsername;
  AccountState selfServiceState = AccountState.signedOut;
  String? selfServiceUsername;

  SecondFactorMethod? lastMethod;
  SecondFactorMethod? lastServiceMethod;
  String? lastServiceCode;
  int sendServiceSecondFactorCalls = 0;
  int completeServiceSecondFactorCalls = 0;
  int cancelServiceSecondFactorCalls = 0;
  IdentityLoginResult? pendingServiceInteraction;
  final List<String> establishedServices = <String>[];
  Future<AuthStatus> Function(String service)? onEstablishServiceSession;
  bool? lastTrustDevice;
  LoginStage? lastStage;
  bool? lastRememberCredentials;
  final Object? loginError;

  int startUseregCalls = 0;
  bool? lastUseregRememberCredentials;
  int refreshCaptchaCalls = 0;
  String? completedVerifyCode;
  String? completedSmsCode;

  AuthStatus buildStatus() => AuthStatus(
    identity: AccountStatus(identityState, username: identityUsername),
    selfService: AccountStatus(selfServiceState, username: selfServiceUsername),
  );

  @override
  void dispose() {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  test('keeps the SDK session available across second-factor steps', () async {
    final client = _FakeThuKitClient();
    final container = ProviderContainer(
      overrides: [thuKitClientProvider.overrideWith((ref) async => client)],
    );
    addTearDown(container.dispose);

    final initial = await container.read(campusAuthProvider.future);
    expect(initial.phase, CampusAuthPhase.signedOut);

    final controller = container.read(campusAuthProvider.notifier);
    await controller.login(username: 'student', password: 'password');
    expect(client.lastTrustDevice, isTrue);
    expect(
      container.read(campusAuthProvider).value?.phase,
      CampusAuthPhase.requiresSecondFactor,
    );

    await controller.sendSecondFactorCode('sms');
    expect(client.lastMethod, SecondFactorMethod.sms);
    await controller.completeSecondFactor(
      method: 'sms',
      verificationCode: '123456',
    );

    final authenticated = container.read(campusAuthProvider).value;
    expect(authenticated?.phase, CampusAuthPhase.authenticated);
    expect(authenticated?.username, 'student');
  });

  test(
    'routes independent USEREG login controls through the same SDK client',
    () async {
      final client = _FakeThuKitClient();
      final container = ProviderContainer(
        overrides: [thuKitClientProvider.overrideWith((ref) async => client)],
      );
      addTearDown(container.dispose);

      final controller = container.read(campusAuthProvider.notifier);
      final captcha = await controller.startUseregLogin(
        username: 'student',
        password: 'network-password',
        rememberCredentials: true,
      );
      expect(client.startUseregCalls, 1);
      expect(client.lastUseregRememberCredentials, isTrue);
      expect(captcha.contentType, 'image/png');
      expect(captcha.bytes, [1, 2, 3]);

      await controller.refreshUseregCaptcha();
      expect(client.refreshCaptchaCalls, 1);

      final status = await controller.completeUseregLogin(
        verifyCode: 'captcha-code',
        smsCode: ' sms-code ',
      );
      expect(status.selfService.state, AccountState.authenticated);
      expect(client.completedVerifyCode, 'captcha-code');
      expect(client.completedSmsCode, 'sms-code');
    },
  );

  test(
    'passes stage, trust, and rememberCredentials choices through SDK login',
    () async {
      final client = _FakeThuKitClient();
      final container = ProviderContainer(
        overrides: [thuKitClientProvider.overrideWith((ref) async => client)],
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

      expect(client.lastStage, LoginStage.graduate);
      expect(client.lastTrustDevice, isTrue);
      expect(client.lastRememberCredentials, isFalse);
    },
  );

  test(
    'passes the explicit automatic-recovery choice through SDK login',
    () async {
      final client = _FakeThuKitClient();
      final container = ProviderContainer(
        overrides: [thuKitClientProvider.overrideWith((ref) async => client)],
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

      expect(client.lastRememberCredentials, isTrue);
      expect(client.lastStage, LoginStage.auto);
    },
  );

  test('infers academic stage via SDK loginStageSuggesterProvider', () async {
    final client = _FakeThuKitClient();
    final queried = <String>[];
    final container = ProviderContainer(
      overrides: [
        thuKitClientProvider.overrideWith((ref) async => client),
        loginStageSuggesterProvider.overrideWithValue((username) async {
          queried.add(username);
          return switch (username) {
            '2021010123' => LoginStage.undergraduate,
            '2023210123' || '2023310456' => LoginStage.graduate,
            _ => null,
          };
        }),
      ],
    );
    addTearDown(container.dispose);

    final controller = container.read(campusAuthProvider.notifier);
    expect(await controller.inferAcademicStage(' 2021010123 '), isFalse);
    expect(await controller.inferAcademicStage('2023210123'), isTrue);
    expect(await controller.inferAcademicStage('2023310456'), isTrue);
    expect(await controller.inferAcademicStage('faculty'), isNull);
    expect(queried, ['2021010123', '2023210123', '2023310456', 'faculty']);
  });

  test('rejects unknown second-factor methods without calling SDK', () async {
    final client = _FakeThuKitClient()
      ..identityState = AccountState.needsInteraction;
    final container = ProviderContainer(
      overrides: [thuKitClientProvider.overrideWith((ref) async => client)],
    );
    addTearDown(container.dispose);

    await container.read(campusAuthProvider.future);
    final controller = container.read(campusAuthProvider.notifier);

    await controller.sendSecondFactorCode('unsupported_method');
    expect(client.lastMethod, isNull);
    expect(
      container.read(campusAuthProvider).value?.error,
      '未知的验证方式，已停止发送验证码',
    );

    await controller.completeSecondFactor(
      method: 'unknown',
      verificationCode: '123456',
    );
    expect(client.lastMethod, isNull);
    expect(
      container.read(campusAuthProvider).value?.error,
      '未知的验证方式，已停止提交',
    );
  });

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

  test('rejects unsafe errors without exposing URL or ticket', () async {
    const secretUrl = 'https://id.example.test/check?ticket=secret-ticket';
    final client = _FakeThuKitClient(
      loginError: Exception('request failed: $secretUrl'),
    );
    final container = ProviderContainer(
      overrides: [thuKitClientProvider.overrideWith((ref) async => client)],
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

  test('filters unsafe errors from an AuthStatus snapshot', () {
    final state = CampusAuthState.fromAuthStatus(
      const AuthStatus(
        identity: AccountStatus(AccountState.signedOut),
        selfService: AccountStatus(AccountState.signedOut),
      ),
      error: 'https://id.example.test/check?ticket=secret-ticket',
    );

    expect(state.error, isNull);
  });

  test('preserves safe recovery status errors for the login surface', () {
    for (final message in [
      '登录状态已恢复，但门户续接未通过验证',
      'WebVPN 门户需要交互认证，已保留其他会话',
      'THUdo 私有凭证记录不可用，请重新登录确认自动续接',
      '本地会话已过期，请重新登录',
    ]) {
      final state = CampusAuthState.fromAuthStatus(
        const AuthStatus(
          identity: AccountStatus(AccountState.expired, username: 'student'),
          selfService: AccountStatus(AccountState.signedOut),
        ),
        error: message,
      );
      expect(state.error, message);
    }
  });

  test(
    'updates to an already fetched expired status without another request',
    () async {
      final client = _FakeThuKitClient();
      final container = ProviderContainer(
        overrides: [thuKitClientProvider.overrideWith((ref) async => client)],
      );
      addTearDown(container.dispose);

      await container.read(campusAuthProvider.future);
      container
          .read(campusAuthProvider.notifier)
          .updateFromStatus(
            const AuthStatus(
              identity: AccountStatus(
                AccountState.expired,
                username: 'student',
              ),
              selfService: AccountStatus(AccountState.signedOut),
            ),
          );

      final state = container.read(campusAuthProvider).requireValue;
      expect(state.phase, CampusAuthPhase.expired);
      expect(state.username, 'student');
    },
  );

  test(
    'global ThuKitFailure.guard observer synchronizes from Rust for Identity-backed errors only',
    () async {
      final client = _FakeThuKitClient()
        ..identityState = AccountState.authenticated
        ..identityUsername = 'student';
      final container = ProviderContainer(
        overrides: [thuKitClientProvider.overrideWith((ref) async => client)],
      );
      addTearDown(container.dispose);

      final initial = await container.read(campusAuthProvider.future);
      expect(initial.isAuthenticated, isTrue);

      // Non-identity service error must NOT disturb Campus Identity state.
      client.identityState = AccountState.expired;
      await expectLater(
        ThuKitFailure.guard<void>(
          () async => throw const ThuKitFailure(
            service: 'self_service',
            code: 'session_expired',
          ),
        ),
        throwsA(isA<ThuKitFailure>()),
      );
      await Future<void>.delayed(Duration.zero);
      expect(
        container.read(campusAuthProvider).requireValue.phase,
        CampusAuthPhase.authenticated,
      );

      // Identity-backed error triggers synchronizeFromRuntime() and reads Rust's
      // authoritative status without directly logging out.
      await expectLater(
        ThuKitFailure.guard<void>(
          () async => throw const ThuKitFailure(
            service: 'electricity',
            code: 'session_expired',
          ),
        ),
        throwsA(isA<ThuKitFailure>()),
      );
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(
        container.read(campusAuthProvider).requireValue.phase,
        CampusAuthPhase.expired,
      );
      expect(
        container.read(campusAuthProvider).requireValue.username,
        'student',
      );
    },
  );

  test(
    'handles service-scoped second factor, completion, cancellation, and single-flight ensureServiceSession',
    () async {
      final client = _FakeThuKitClient()
        ..identityState = AccountState.authenticated
        ..identityUsername = 'alice';
      final gate = Completer<void>();
      client.onEstablishServiceSession = (service) async {
        await gate.future;
        client.pendingServiceInteraction = IdentityLoginResult(
          status: client.buildStatus(),
          requiresInteraction: true,
          methods: const [SecondFactorMethod.wechat, SecondFactorMethod.sms],
          maskedPhone: '138****9999',
        );
        return client.buildStatus();
      };
      final container = ProviderContainer(
        overrides: [thuKitClientProvider.overrideWith((ref) async => client)],
      );
      addTearDown(container.dispose);

      await container.read(campusAuthProvider.future);
      final controller = container.read(campusAuthProvider.notifier);

      // Two concurrent ensureServiceSession calls coalesce onto one SDK call.
      final f1 = controller.ensureServiceSession('electricity');
      final f2 = controller.ensureServiceSession('electricity');
      gate.complete();
      final results = await Future.wait([f1, f2]);
      expect(client.establishedServices, ['electricity']);
      expect(results[0].requiresSecondFactor, isTrue);
      expect(results[0].verificationScope, CampusVerificationScope.service);
      expect(results[1].verificationScope, CampusVerificationScope.service);

      final current = container.read(campusAuthProvider).requireValue;
      expect(current.requiresSecondFactor, isTrue);
      expect(current.verificationScope, CampusVerificationScope.service);
      expect(current.verificationServiceId, 'electricity');
      expect(current.secondFactorMethods, ['wechat', 'sms']);
      expect(current.maskedPhone, '138****9999');

      // sendSecondFactorCode dispatches to service-level API when scope == service.
      await controller.sendSecondFactorCode('wechat');
      expect(client.sendServiceSecondFactorCalls, 1);
      expect(client.lastServiceMethod, SecondFactorMethod.wechat);
      expect(client.lastMethod, isNull);

      // completeSecondFactor dispatches to completeServiceSecondFactor and
      // notifies ONLY the verified service without globally resetting
      // ServiceDataSyncBus (preventing a reload storm across unrelated cards).
      final resetBefore = ServiceDataSyncBus.instance.resetGeneration;
      final electricityRevBefore = ServiceDataSyncBus.instance.revisionOf(
        'electricity',
      );
      final campusCardRevBefore = ServiceDataSyncBus.instance.revisionOf(
        'campus_card',
      );
      await controller.completeSecondFactor(
        method: 'wechat',
        verificationCode: '654321',
      );
      expect(client.completeServiceSecondFactorCalls, 1);
      expect(client.lastServiceCode, '654321');
      expect(ServiceDataSyncBus.instance.resetGeneration, resetBefore);
      expect(
        ServiceDataSyncBus.instance.revisionOf('electricity'),
        electricityRevBefore + 1,
      );
      expect(
        ServiceDataSyncBus.instance.revisionOf('campus_card'),
        campusCardRevBefore,
      );
      final afterComplete = container.read(campusAuthProvider).requireValue;
      expect(afterComplete.isAuthenticated, isTrue);
      expect(afterComplete.verificationScope, CampusVerificationScope.none);
      expect(afterComplete.verificationServiceId, isNull);

      // Cancelling a pending service 2FA returns to authenticated without
      // logging out primary Identity, records a cooldown, and does not
      // immediately re-trigger on a passive runtime sync.
      client.pendingServiceInteraction = IdentityLoginResult(
        status: client.buildStatus(),
        requiresInteraction: true,
        methods: const [SecondFactorMethod.sms],
        maskedPhone: '138****9999',
      );
      await controller.synchronizeFromRuntime(respectCancelCooldown: false);
      expect(
        container.read(campusAuthProvider).requireValue.verificationScope,
        CampusVerificationScope.service,
      );
      await controller.cancelPendingVerification();
      expect(client.cancelServiceSecondFactorCalls, 1);
      final afterCancel = container.read(campusAuthProvider).requireValue;
      expect(afterCancel.isAuthenticated, isTrue);
      expect(afterCancel.verificationScope, CampusVerificationScope.none);

      // A passive sync during cooldown must not immediately re-trigger 2FA.
      client.pendingServiceInteraction = IdentityLoginResult(
        status: client.buildStatus(),
        requiresInteraction: true,
        methods: const [SecondFactorMethod.sms],
        maskedPhone: '138****9999',
      );
      await controller.synchronizeFromRuntime();
      expect(
        container.read(campusAuthProvider).requireValue.phase,
        CampusAuthPhase.authenticated,
      );
    },
  );

  test(
    'updateFromStatus does not clobber explicit requestLogin with stale expired status',
    () async {
      final client = _FakeThuKitClient()
        ..identityState = AccountState.authenticated
        ..identityUsername = 'alice';
      final container = ProviderContainer(
        overrides: [thuKitClientProvider.overrideWith((ref) async => client)],
      );
      addTearDown(container.dispose);

      await container.read(campusAuthProvider.future);
      final controller = container.read(campusAuthProvider.notifier);
      controller.requestLogin();
      expect(
        container.read(campusAuthProvider).requireValue.phase,
        CampusAuthPhase.signedOut,
      );

      controller.updateFromStatus(
        const AuthStatus(
          identity: AccountStatus(AccountState.expired, username: 'alice'),
          selfService: AccountStatus(AccountState.signedOut),
        ),
      );
      expect(
        container.read(campusAuthProvider).requireValue.phase,
        CampusAuthPhase.signedOut,
      );
    },
  );

  test(
    'fromAuthStatus propagates trustedDeviceStatus for limit_reached and saved',
    () {
      final limitState = CampusAuthState.fromAuthStatus(
        const AuthStatus(
          identity: AccountStatus(AccountState.signedOut),
          selfService: AccountStatus(AccountState.signedOut),
          trustedDeviceStatus: 'limit_reached',
        ),
      );
      expect(limitState.phase, CampusAuthPhase.signedOut);
      expect(limitState.trustedDeviceStatus, 'limit_reached');

      final savedState = CampusAuthState.fromAuthStatus(
        const AuthStatus(
          identity: AccountStatus(AccountState.authenticated, username: 'alice'),
          selfService: AccountStatus(AccountState.signedOut),
          trustedDeviceStatus: 'saved',
        ),
      );
      expect(savedState.isAuthenticated, isTrue);
      expect(savedState.trustedDeviceStatus, 'saved');
    },
  );
}
