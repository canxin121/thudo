import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shuimuli/data/tsinghua_kit_auth_gateway.dart';
import 'package:shuimuli/data/tsinghua_kit_failure.dart';
import 'package:shuimuli/state/tsinghua_kit_auth_controller.dart';
import 'package:tsinghua_kit/auth.dart';

AuthStatus _status({
  AccountState identity = AccountState.signedOut,
  String? identityUser,
  AccountState selfService = AccountState.signedOut,
  String? selfServiceUser,
}) => AuthStatus(
  identity: AccountStatus(identity, username: identityUser),
  selfService: AccountStatus(selfService, username: selfServiceUser),
);

IdentityLoginResult _interaction({
  required AuthStatus status,
  bool requiresInteraction = true,
  List<SecondFactorMethod> methods = const [SecondFactorMethod.sms],
  String? maskedPhone,
}) => IdentityLoginResult(
  status: status,
  requiresInteraction: requiresInteraction,
  methods: methods,
  maskedPhone: maskedPhone,
);

class _FakeAuthGateway implements TsinghuaKitAuthGateway {
  _FakeAuthGateway(this.nextStatus);

  AuthStatus nextStatus;
  SelfServiceLoginPhase nextPhase = SelfServiceLoginPhase.captchaReady;
  Object? Function(String operation)? failureFor;

  final logins = <({String username, LoginStage stage, bool trustDevice, bool rememberCredentials})>[];
  final sentCodes = <SecondFactorMethod>[];
  final submittedCodes = <({SecondFactorMethod method, String code})>[];
  final selfServiceStarts = <({String username, bool rememberCredentials})>[];
  int savedStarts = 0;
  int captchaRefreshes = 0;
  final captchaSubmissions = <({String answer, String? smsCode})>[];
  int cancels = 0;
  int revalidations = 0;
  final logouts = <String>[];
  int statusReads = 0;

  Object? _fail(String operation) => failureFor?.call(operation);

  @override
  Future<AuthStatus> status() async {
    statusReads++;
    final failure = _fail('status');
    if (failure != null) throw failure;
    return nextStatus;
  }

  @override
  Future<AuthStatus> revalidateRestoredSession() async {
    revalidations++;
    final failure = _fail('revalidate');
    if (failure != null) throw failure;
    return nextStatus;
  }

  @override
  Future<IdentityLoginResult?> currentInteraction() async => null;

  @override
  Future<LoginStage?> suggestLoginStage(String username) async =>
      username == '2026000000' ? LoginStage.graduate : null;

  @override
  Future<IdentityLoginResult> loginIdentity({
    required String username,
    required String password,
    required LoginStage stage,
    required bool trustDevice,
    required bool rememberCredentials,
  }) async {
    logins.add((
      username: username,
      stage: stage,
      trustDevice: trustDevice,
      rememberCredentials: rememberCredentials,
    ));
    final failure = _fail('login');
    if (failure != null) throw failure;
    final interacting =
        nextStatus.identity.state == AccountState.needsInteraction;
    return _interaction(
      status: nextStatus,
      requiresInteraction: interacting,
      methods: interacting ? const [SecondFactorMethod.sms] : const [],
    );
  }

  @override
  Future<IdentityLoginResult> sendIdentityCode(SecondFactorMethod method) async {
    sentCodes.add(method);
    return _interaction(status: nextStatus);
  }

  @override
  Future<IdentityLoginResult> submitIdentityCode({
    required SecondFactorMethod method,
    required String code,
  }) async {
    submittedCodes.add((method: method, code: code));
    final failure = _fail('submit');
    if (failure != null) throw failure;
    return _interaction(
      status: nextStatus,
      requiresInteraction: false,
      methods: const [],
    );
  }

  @override
  Future<AuthStatus> logoutIdentity() async {
    logouts.add('identity');
    return nextStatus;
  }

  @override
  Future<AuthStatus> logoutAll() async {
    logouts.add('all');
    return nextStatus;
  }

  @override
  Future<SelfServiceLoginPhase> selfServiceLoginPhase() async => nextPhase;

  @override
  Future<SelfServiceCaptcha> startSelfServiceLogin({
    required String username,
    required String password,
    required bool rememberCredentials,
  }) async {
    selfServiceStarts.add((
      username: username,
      rememberCredentials: rememberCredentials,
    ));
    final failure = _fail('selfServiceStart');
    if (failure != null) throw failure;
    return _captcha();
  }

  @override
  Future<SelfServiceCaptcha> startSavedSelfServiceLogin(String username) async {
    savedStarts++;
    return _captcha();
  }

  @override
  Future<void> forgetSavedSelfServiceCredentials(String username) async {}

  @override
  Future<SelfServiceCaptcha> refreshSelfServiceCaptcha() async {
    captchaRefreshes++;
    return _captcha();
  }

  @override
  Future<SelfServiceLoginResult> submitSelfServiceCaptcha({
    required String answer,
    String? smsCode,
  }) async {
    captchaSubmissions.add((answer: answer, smsCode: smsCode));
    final failure = _fail('selfServiceSubmit');
    if (failure != null) throw failure;
    return SelfServiceLoginResult(
      status: nextStatus,
      requiresInteraction: false,
      credentialsSaved: false,
    );
  }

  @override
  Future<void> cancelSelfServiceLogin() async {
    cancels++;
  }

  @override
  Future<AuthStatus> logoutSelfService() async {
    logouts.add('selfService');
    return nextStatus;
  }

  SelfServiceCaptcha _captcha() => SelfServiceCaptcha(
    contentType: 'image/png',
    bytes: Uint8List.fromList(const [1, 2, 3, 4]),
  );
}

ProviderContainer _containerFor(_FakeAuthGateway gateway) {
  final container = ProviderContainer(
    overrides: [
      tsinghuaKitAuthGatewayProvider.overrideWith((ref) async => gateway),
    ],
  );
  addTearDown(container.dispose);
  return container;
}

void main() {
  test('build projects both Auth domains from the local status', () async {
    final gateway = _FakeAuthGateway(
      _status(
        identity: AccountState.authenticated,
        identityUser: 'student',
        selfService: AccountState.expired,
        selfServiceUser: 'net-user',
      ),
    );
    final container = _containerFor(gateway);

    final state = await container.read(tsinghuaKitAuthProvider.future);

    expect(state.identity.phase, TsinghuaKitAccountPhase.authenticated);
    expect(state.identity.username, 'student');
    expect(state.selfService.phase, TsinghuaKitAccountPhase.expired);
    expect(state.selfService.username, 'net-user');
    expect(gateway.logins, isEmpty);
    expect(gateway.logouts, isEmpty);
  });

  test('login passes an explicit stage choice through once', () async {
    final gateway = _FakeAuthGateway(
      _status(identity: AccountState.authenticated, identityUser: 'student'),
    );
    final container = _containerFor(gateway);
    await container.read(tsinghuaKitAuthProvider.future);

    await container.read(tsinghuaKitAuthProvider.notifier).login(
      username: ' 2026000000 ',
      password: 'secret',
      stage: LoginStage.graduate,
      trustDevice: true,
      rememberCredentials: true,
    );

    expect(gateway.logins, hasLength(1));
    expect(gateway.logins.single.username, '2026000000');
    expect(gateway.logins.single.stage, LoginStage.graduate);
    expect(gateway.logins.single.trustDevice, isTrue);
    expect(gateway.logins.single.rememberCredentials, isTrue);
    final state = container.read(tsinghuaKitAuthProvider).requireValue;
    expect(state.identity.phase, TsinghuaKitAccountPhase.authenticated);
    expect(state.isBusy, isFalse);
    expect(state.error, isNull);
  });

  test('an unknown second-factor method is refused before any request', () async {
    final gateway = _FakeAuthGateway(
      _status(
        identity: AccountState.needsInteraction,
        identityUser: 'student',
      ),
    );
    final container = _containerFor(gateway);
    await container.read(tsinghuaKitAuthProvider.future);
    final notifier = container.read(tsinghuaKitAuthProvider.notifier);

    gateway.nextStatus = _status(
      identity: AccountState.needsInteraction,
      identityUser: 'student',
    );
    await notifier.login(username: 'student', password: 'secret');

    final interacting = container.read(tsinghuaKitAuthProvider).requireValue;
    expect(interacting.secondFactorMethods, [SecondFactorMethod.sms]);

    await notifier.sendSecondFactorCode(SecondFactorMethod.unknown);
    expect(gateway.sentCodes, isEmpty);
    expect(
      container.read(tsinghuaKitAuthProvider).requireValue.error,
      '未知的验证方式，已停止发送验证码',
    );

    await notifier.completeSecondFactor(
      method: SecondFactorMethod.unknown,
      code: '123456',
    );
    expect(gateway.submittedCodes, isEmpty);
    expect(
      container.read(tsinghuaKitAuthProvider).requireValue.error,
      '未知的验证方式，已停止提交',
    );

    await notifier.completeSecondFactor(
      method: SecondFactorMethod.sms,
      code: ' 654321 ',
    );
    expect(gateway.submittedCodes, hasLength(1));
    expect(gateway.submittedCodes.single.method, SecondFactorMethod.sms);
    expect(gateway.submittedCodes.single.code, '654321');
  });

  test('a failed login keeps the mapped error and re-reads the status', () async {
    final gateway = _FakeAuthGateway(_status());
    final container = _containerFor(gateway);
    await container.read(tsinghuaKitAuthProvider.future);
    gateway.nextStatus = _status();
    gateway.failureFor = (operation) => operation == 'login'
        ? const TsinghuaKitFailure(
            service: 'identity',
            code: 'authentication_rejected',
          )
        : null;

    await container.read(tsinghuaKitAuthProvider.notifier).login(
      username: 'student',
      password: 'wrong',
    );

    final state = container.read(tsinghuaKitAuthProvider).requireValue;
    expect(state.error, '用户名或密码错误，请检查后重试');
    expect(state.identity.phase, TsinghuaKitAccountPhase.signedOut);
    expect(state.isBusy, isFalse);
    expect(gateway.statusReads, greaterThanOrEqualTo(2));
  });

  test('a restored Identity snapshot needs an explicit revalidation', () async {
    final gateway = _FakeAuthGateway(
      _status(
        identity: AccountState.restoredUnverified,
        identityUser: 'student',
      ),
    );
    final container = _containerFor(gateway);
    final initial = await container.read(tsinghuaKitAuthProvider.future);
    expect(initial.identity.phase, TsinghuaKitAccountPhase.restoredUnverified);
    expect(gateway.revalidations, 0);

    gateway.nextStatus = _status(
      identity: AccountState.authenticated,
      identityUser: 'student',
    );
    await container.read(tsinghuaKitAuthProvider.notifier).revalidateRestoredSession();
    expect(gateway.revalidations, 1);
    expect(
      container.read(tsinghuaKitAuthProvider).requireValue.identity.phase,
      TsinghuaKitAccountPhase.authenticated,
    );

    gateway.nextStatus = _status(
      identity: AccountState.restoredUnverified,
      identityUser: 'student',
    );
    gateway.failureFor = (operation) => operation == 'revalidate'
        ? const TsinghuaKitFailure(
            service: 'identity',
            code: 'network_unavailable',
          )
        : null;
    await container.read(tsinghuaKitAuthProvider.notifier).revalidateRestoredSession();
    final failed = container.read(tsinghuaKitAuthProvider).requireValue;
    expect(failed.error, '统一认证网络连接失败，请稍后重试');
    expect(failed.identity.phase, TsinghuaKitAccountPhase.restoredUnverified);
  });

  test('SelfService captcha flow stays separate and never auto-submits', () async {
    final gateway = _FakeAuthGateway(_status());
    final container = _containerFor(gateway);
    await container.read(tsinghuaKitAuthProvider.future);
    final notifier = container.read(tsinghuaKitAuthProvider.notifier);

    final captcha = await notifier.startSelfServiceLogin(
      username: ' net-user ',
      password: 'secret',
      rememberCredentials: true,
    );
    expect(captcha, isNotNull);
    expect(gateway.selfServiceStarts.single.username, 'net-user');
    expect(gateway.selfServiceStarts.single.rememberCredentials, isTrue);
    var state = container.read(tsinghuaKitAuthProvider).requireValue;
    expect(state.selfServiceCaptchaPending, isTrue);
    expect(gateway.captchaSubmissions, isEmpty);

    await notifier.refreshSelfServiceCaptcha();
    expect(gateway.captchaRefreshes, 1);
    expect(gateway.selfServiceStarts, hasLength(1));

    gateway.nextStatus = _status(
      identity: AccountState.signedOut,
      selfService: AccountState.authenticated,
      selfServiceUser: 'net-user',
    );
    final result = await notifier.submitSelfServiceCaptcha(answer: ' abcd ');
    expect(result, isNotNull);
    expect(gateway.captchaSubmissions.single.answer, 'abcd');
    expect(gateway.captchaSubmissions.single.smsCode, isNull);
    state = container.read(tsinghuaKitAuthProvider).requireValue;
    expect(state.selfService.phase, TsinghuaKitAccountPhase.authenticated);
    expect(state.selfService.username, 'net-user');
    expect(state.identity.phase, TsinghuaKitAccountPhase.signedOut);
    expect(state.selfServiceCaptchaPending, isFalse);
  });

  test('a saved SelfService login still returns a captcha to answer', () async {
    final gateway = _FakeAuthGateway(_status());
    final container = _containerFor(gateway);
    await container.read(tsinghuaKitAuthProvider.future);

    final captcha = await container
        .read(tsinghuaKitAuthProvider.notifier)
        .startSavedSelfServiceLogin('net-user');

    expect(captcha, isNotNull);
    expect(gateway.savedStarts, 1);
    expect(gateway.captchaSubmissions, isEmpty);
    expect(
      container.read(tsinghuaKitAuthProvider).requireValue.selfServiceCaptchaPending,
      isTrue,
    );

    await container.read(tsinghuaKitAuthProvider.notifier).cancelSelfServiceLogin();
    expect(gateway.cancels, 1);
    expect(
      container.read(tsinghuaKitAuthProvider).requireValue.selfServiceCaptchaPending,
      isFalse,
    );
  });

  test('logout targets only the requested domain', () async {
    final gateway = _FakeAuthGateway(_status());
    final container = _containerFor(gateway);
    await container.read(tsinghuaKitAuthProvider.future);
    final notifier = container.read(tsinghuaKitAuthProvider.notifier);

    await notifier.logout();
    expect(gateway.logouts, ['identity']);
    await notifier.logoutSelfService();
    expect(gateway.logouts, ['identity', 'selfService']);
    await notifier.logoutAll();
    expect(gateway.logouts, ['identity', 'selfService', 'all']);
  });

  test('stage suggestion passes through the SDK rule without a client login',
      () async {
    final gateway = _FakeAuthGateway(_status());
    final container = _containerFor(gateway);
    await container.read(tsinghuaKitAuthProvider.future);

    final notifier = container.read(tsinghuaKitAuthProvider.notifier);
    expect(await notifier.suggestLoginStage('2026000000'), LoginStage.graduate);
    expect(await notifier.suggestLoginStage('other'), isNull);
    expect(gateway.logins, isEmpty);
  });
}
