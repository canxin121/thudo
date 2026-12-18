import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:thudo/data/thukit_failure.dart';
import 'package:thudo/state/campus_auth_controller.dart';
import 'package:thudo/state/thukit_client_provider.dart';
import 'package:thukit/auth.dart';
import 'package:thukit/core.dart' show ThuKitException;

class _FakeThuKitException implements ThuKitException {
  const _FakeThuKitException({
    required this.service,
    required this.code,
  }) : retryAfterMs = null,
       diagnosticId = 'test-diag';

  @override
  final String service;

  @override
  final String code;

  @override
  final BigInt? retryAfterMs;

  @override
  final String diagnosticId;

  @override
  String toString() => 'ThuKitException($service:$code)';
}

class _FakeIdentityAuthClient implements IdentityAuthClient {
  _FakeIdentityAuthClient(this._owner);

  final _FakeThuKitClient _owner;

  @override
  Future<IdentityLoginResult?> interaction() async {
    _owner.interactionCalls += 1;
    if (!_owner.hasPendingInteraction) {
      return null;
    }
    return IdentityLoginResult(
      status: AuthStatus(
        identity: AccountStatus(
          AccountState.needsInteraction,
          username: _owner.identityUsername,
        ),
        selfService: AccountStatus(
          _owner.selfServiceState,
          username: _owner.selfServiceUsername,
        ),
      ),
      requiresInteraction: true,
      methods: _owner.pendingMethods,
      maskedPhone: _owner.maskedPhone,
    );
  }

  @override
  Future<AuthStatus> revalidateRestoredSession() async {
    if (_owner.identityState == AccountState.restoredUnverified) {
      _owner.identityState = AccountState.authenticated;
    }
    return _owner.buildStatus();
  }

  @override
  Future<IdentityLoginResult> sendCode(SecondFactorMethod method) async {
    _owner.sendCodeCalls += 1;
    _owner.lastSendCodeMethod = method;
    return IdentityLoginResult(
      status: _owner.buildStatus(),
      requiresInteraction: true,
      methods: _owner.pendingMethods,
      maskedPhone: _owner.maskedPhone,
    );
  }

  @override
  Future<IdentityLoginResult> submitCode({
    required SecondFactorMethod method,
    required String code,
  }) async {
    _owner.submitCodeCalls += 1;
    _owner.lastSubmitCodeMethod = method;
    _owner.lastSubmitCode = code;
    _owner.identityState = AccountState.authenticated;
    _owner.hasPendingInteraction = false;
    return IdentityLoginResult(
      status: _owner.buildStatus(),
      requiresInteraction: false,
      methods: const [],
    );
  }

  @override
  Future<AuthStatus> sendServiceSecondFactorCode(
    SecondFactorMethod method,
  ) async {
    _owner.sendServiceSecondFactorCodeCalls += 1;
    _owner.lastSendServiceMethod = method;
    return _owner.buildStatus();
  }

  @override
  Future<AuthStatus> completeServiceSecondFactor({
    SecondFactorMethod method = SecondFactorMethod.wechat,
    required String verificationCode,
  }) async {
    _owner.completeServiceSecondFactorCalls += 1;
    _owner.lastCompleteServiceMethod = method;
    _owner.lastCompleteServiceCode = verificationCode;
    _owner.hasPendingInteraction = false;
    _owner.identityState = AccountState.authenticated;
    return _owner.buildStatus();
  }

  @override
  Future<AuthStatus> establishServiceSession(String service) async {
    _owner.establishServiceCalls.add(service);
    final started = _owner.establishStarted;
    if (started != null && !started.isCompleted) {
      started.complete();
    }
    final gate = _owner.establishGate;
    if (gate != null) {
      await gate.future;
    }
    if (_owner.establishEntersServiceSecondFactor) {
      _owner.hasPendingInteraction = true;
    }
    return _owner.buildStatus();
  }

  @override
  Future<bool> cancelServiceSecondFactor() async {
    _owner.cancelServiceSecondFactorCalls += 1;
    _owner.hasPendingInteraction = false;
    return true;
  }

  @override
  Future<AuthStatus> logout() async {
    _owner.logoutCalls += 1;
    _owner.identityState = AccountState.signedOut;
    _owner.identityUsername = null;
    _owner.hasPendingInteraction = false;
    return _owner.buildStatus();
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeAuthClient implements AuthClient {
  _FakeAuthClient(this._owner) : identity = _FakeIdentityAuthClient(_owner);

  final _FakeThuKitClient _owner;

  @override
  final _FakeIdentityAuthClient identity;

  @override
  Future<AuthStatus> status() async {
    _owner.statusCalls += 1;
    final delay = _owner.statusDelay;
    if (delay != null) {
      await Future<void>.delayed(delay);
    }
    return _owner.buildStatus();
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeThuKitClient implements ThuKitClient {
  _FakeThuKitClient({
    this.identityState = AccountState.authenticated,
    this.identityUsername = 'student',
    this.hasPendingInteraction = false,
    this.establishStarted,
    this.establishGate,
    this.establishEntersServiceSecondFactor = false,
  }) {
    auth = _FakeAuthClient(this);
  }

  @override
  late final AuthClient auth;

  AccountState identityState;
  String? identityUsername;
  AccountState selfServiceState = AccountState.signedOut;
  String? selfServiceUsername;
  bool hasPendingInteraction;
  List<SecondFactorMethod> pendingMethods = const [
    SecondFactorMethod.sms,
    SecondFactorMethod.wechat,
    SecondFactorMethod.totp,
  ];
  String? maskedPhone = '138****0000';

  Duration? statusDelay;
  Completer<void>? establishStarted;
  Completer<void>? establishGate;
  bool establishEntersServiceSecondFactor;

  int statusCalls = 0;
  int interactionCalls = 0;
  int sendCodeCalls = 0;
  SecondFactorMethod? lastSendCodeMethod;
  int submitCodeCalls = 0;
  SecondFactorMethod? lastSubmitCodeMethod;
  String? lastSubmitCode;
  int sendServiceSecondFactorCodeCalls = 0;
  SecondFactorMethod? lastSendServiceMethod;
  int completeServiceSecondFactorCalls = 0;
  SecondFactorMethod? lastCompleteServiceMethod;
  String? lastCompleteServiceCode;
  int cancelServiceSecondFactorCalls = 0;
  int logoutCalls = 0;
  final List<String> establishServiceCalls = <String>[];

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
  test(
    'lifecycle concurrent identity auth errors coalesce into a single runtime sync',
    () async {
      final client = _FakeThuKitClient(
        identityState: AccountState.authenticated,
        identityUsername: 'student',
      );
      final container = ProviderContainer(
        overrides: [thuKitClientProvider.overrideWith((ref) async => client)],
      );
      addTearDown(container.dispose);
      container.listen(campusAuthProvider, (_, _) {});

      final initial = await container.read(campusAuthProvider.future);
      expect(initial.phase, CampusAuthPhase.authenticated);

      final statusCallsBefore = client.statusCalls;
      client.statusDelay = const Duration(milliseconds: 20);

      const services = <String>[
        'electricity',
        'campus_card',
        'learn',
        'service_hall',
        'overview',
        'info_portal',
      ];
      final failures = await Future.wait(
        services.map((service) async {
          try {
            await ThuKitFailure.guard<void>(() async {
              throw _FakeThuKitException(
                service: service,
                code: 'session_expired',
              );
            });
            fail('Expected ThuKitFailure for $service');
          } on ThuKitFailure catch (failure) {
            return failure;
          }
        }),
      );

      // Allow the coalesced runtime sync triggered by the observer to complete.
      await Future<void>.delayed(const Duration(milliseconds: 60));

      expect(failures, hasLength(services.length));
      for (var i = 0; i < services.length; i++) {
        expect(failures[i].service, services[i]);
        expect(failures[i].code, 'session_expired');
      }

      final deltaStatusCalls = client.statusCalls - statusCallsBefore;
      expect(deltaStatusCalls, 1);
      expect(client.logoutCalls, 0);

      final current = container.read(campusAuthProvider).requireValue;
      expect(current.phase, CampusAuthPhase.authenticated);
      expect(current.username, 'student');
    },
  );

  test(
    'lifecycle independent service errors never poke campus identity auth',
    () async {
      final client = _FakeThuKitClient(
        identityState: AccountState.authenticated,
        identityUsername: 'student',
      );
      final container = ProviderContainer(
        overrides: [thuKitClientProvider.overrideWith((ref) async => client)],
      );
      addTearDown(container.dispose);
      container.listen(campusAuthProvider, (_, _) {});

      final initial = await container.read(campusAuthProvider.future);
      expect(initial.phase, CampusAuthPhase.authenticated);

      final statusCallsBefore = client.statusCalls;

      const independentServices = <String>[
        'yuketang',
        'self_service',
        'self_service_auth',
        'network',
        'laundry',
        'public_campus',
      ];
      const authErrorCodes = <String>[
        'session_expired',
        'interaction_required',
      ];

      for (final service in independentServices) {
        for (final code in authErrorCodes) {
          await expectLater(
            ThuKitFailure.guard<void>(() async {
              throw _FakeThuKitException(service: service, code: code);
            }),
            throwsA(
              isA<ThuKitFailure>()
                  .having((f) => f.service, 'service', service)
                  .having((f) => f.code, 'code', code),
            ),
          );
        }
      }

      await Future<void>.delayed(const Duration(milliseconds: 30));

      expect(client.statusCalls, statusCallsBefore);
      expect(client.logoutCalls, 0);

      final current = container.read(campusAuthProvider).requireValue;
      expect(current.phase, CampusAuthPhase.authenticated);
      expect(current.username, 'student');
    },
  );

  test(
    'lifecycle primary vs service second factor routes to exact matching SDK endpoint',
    () async {
      // 1. Primary second factor: identity state itself is needsInteraction.
      final primaryClient = _FakeThuKitClient(
        identityState: AccountState.needsInteraction,
        identityUsername: 'student',
        hasPendingInteraction: true,
      );
      final primaryContainer = ProviderContainer(
        overrides: [
          thuKitClientProvider.overrideWith((ref) async => primaryClient),
        ],
      );
      try {
        primaryContainer.listen(campusAuthProvider, (_, _) {});

        final primaryInitial = await primaryContainer.read(
          campusAuthProvider.future,
        );
        expect(primaryInitial.phase, CampusAuthPhase.requiresSecondFactor);
        expect(
          primaryInitial.verificationScope,
          CampusVerificationScope.primary,
        );

        final primaryController = primaryContainer.read(
          campusAuthProvider.notifier,
        );
        await primaryController.sendSecondFactorCode('sms');
        expect(primaryClient.sendCodeCalls, 1);
        expect(primaryClient.lastSendCodeMethod, SecondFactorMethod.sms);
        expect(primaryClient.sendServiceSecondFactorCodeCalls, 0);
        expect(
          primaryContainer
              .read(campusAuthProvider)
              .requireValue
              .verificationScope,
          CampusVerificationScope.primary,
        );

        await primaryController.completeSecondFactor(
          method: 'sms',
          verificationCode: '123456',
        );
        expect(primaryClient.submitCodeCalls, 1);
        expect(primaryClient.lastSubmitCodeMethod, SecondFactorMethod.sms);
        expect(primaryClient.lastSubmitCode, '123456');
        expect(primaryClient.completeServiceSecondFactorCalls, 0);
        final primaryDone =
            primaryContainer.read(campusAuthProvider).requireValue;
        expect(primaryDone.phase, CampusAuthPhase.authenticated);
        expect(primaryDone.verificationScope, CampusVerificationScope.none);
      } finally {
        primaryContainer.dispose();
      }

      // 2. Service second factor: identity is authenticated while interaction()
      // reports a pending needsInteraction challenge.
      final serviceClient = _FakeThuKitClient(
        identityState: AccountState.authenticated,
        identityUsername: 'student',
        hasPendingInteraction: true,
      );
      final serviceContainer = ProviderContainer(
        overrides: [
          thuKitClientProvider.overrideWith((ref) async => serviceClient),
        ],
      );
      try {
        serviceContainer.listen(campusAuthProvider, (_, _) {});

        final serviceInitial = await serviceContainer.read(
          campusAuthProvider.future,
        );
        expect(serviceInitial.phase, CampusAuthPhase.requiresSecondFactor);
        expect(
          serviceInitial.verificationScope,
          CampusVerificationScope.service,
        );

        final serviceController = serviceContainer.read(
          campusAuthProvider.notifier,
        );
        await serviceController.sendSecondFactorCode('sms');
        expect(serviceClient.sendServiceSecondFactorCodeCalls, 1);
        expect(serviceClient.lastSendServiceMethod, SecondFactorMethod.sms);
        expect(serviceClient.sendCodeCalls, 0);
        final serviceAfterSend =
            serviceContainer.read(campusAuthProvider).requireValue;
        expect(serviceAfterSend.phase, CampusAuthPhase.requiresSecondFactor);
        expect(
          serviceAfterSend.verificationScope,
          CampusVerificationScope.service,
        );

        await serviceController.completeSecondFactor(
          method: 'sms',
          verificationCode: '654321',
        );
        expect(serviceClient.completeServiceSecondFactorCalls, 1);
        expect(serviceClient.lastCompleteServiceMethod, SecondFactorMethod.sms);
        expect(serviceClient.lastCompleteServiceCode, '654321');
        expect(serviceClient.submitCodeCalls, 0);
        final serviceDone =
            serviceContainer.read(campusAuthProvider).requireValue;
        expect(serviceDone.phase, CampusAuthPhase.authenticated);
        expect(serviceDone.verificationScope, CampusVerificationScope.none);
      } finally {
        serviceContainer.dispose();
      }

      // 3. Cancelling a pending service verification returns cleanly to
      // authenticated without logging out the primary session.
      final cancelClient = _FakeThuKitClient(
        identityState: AccountState.authenticated,
        identityUsername: 'student',
        hasPendingInteraction: true,
      );
      final cancelContainer = ProviderContainer(
        overrides: [
          thuKitClientProvider.overrideWith((ref) async => cancelClient),
        ],
      );
      addTearDown(cancelContainer.dispose);
      cancelContainer.listen(campusAuthProvider, (_, _) {});

      final cancelInitial = await cancelContainer.read(
        campusAuthProvider.future,
      );
      expect(cancelInitial.phase, CampusAuthPhase.requiresSecondFactor);
      expect(cancelInitial.verificationScope, CampusVerificationScope.service);

      await cancelContainer
          .read(campusAuthProvider.notifier)
          .cancelPendingVerification();
      expect(cancelClient.cancelServiceSecondFactorCalls, 1);
      expect(cancelClient.logoutCalls, 0);
      final cancelDone = cancelContainer.read(campusAuthProvider).requireValue;
      expect(cancelDone.phase, CampusAuthPhase.authenticated);
      expect(cancelDone.verificationScope, CampusVerificationScope.none);
    },
  );

  test(
    'lifecycle ensureServiceSession coalesces concurrent requests and transitions unified auth',
    () async {
      final establishStarted = Completer<void>();
      final establishGate = Completer<void>();
      final client = _FakeThuKitClient(
        identityState: AccountState.authenticated,
        identityUsername: 'student',
        hasPendingInteraction: false,
        establishStarted: establishStarted,
        establishGate: establishGate,
        establishEntersServiceSecondFactor: true,
      );
      final container = ProviderContainer(
        overrides: [thuKitClientProvider.overrideWith((ref) async => client)],
      );
      addTearDown(container.dispose);
      container.listen(campusAuthProvider, (_, _) {});

      final initial = await container.read(campusAuthProvider.future);
      expect(initial.phase, CampusAuthPhase.authenticated);
      expect(initial.verificationScope, CampusVerificationScope.none);

      final controller = container.read(campusAuthProvider.notifier);
      final pending = Future.wait([
        controller.ensureServiceSession('electricity'),
        controller.ensureServiceSession('electricity'),
        controller.ensureServiceSession('electricity'),
      ]);

      await establishStarted.future;
      await Future<void>.delayed(Duration.zero);
      expect(client.establishServiceCalls, const ['electricity']);

      establishGate.complete();
      await pending;

      expect(client.establishServiceCalls, const ['electricity']);
      final updated = container.read(campusAuthProvider).requireValue;
      expect(updated.phase, CampusAuthPhase.requiresSecondFactor);
      expect(updated.verificationScope, CampusVerificationScope.service);
      expect(updated.verificationServiceId, 'electricity');
      expect(updated.secondFactorMethods, isNotEmpty);
    },
  );

  test(
    'lifecycle passive downstream interaction_required does not hijack root auth phase',
    () async {
      final client = _FakeThuKitClient(
        identityState: AccountState.authenticated,
        identityUsername: 'student',
        hasPendingInteraction: false,
      );
      final container = ProviderContainer(
        overrides: [thuKitClientProvider.overrideWith((ref) async => client)],
      );
      addTearDown(container.dispose);
      container.listen(campusAuthProvider, (_, _) {});

      final initial = await container.read(campusAuthProvider.future);
      expect(initial.phase, CampusAuthPhase.authenticated);

      // Simulate a downstream service entering a pending service 2FA state.
      client.hasPendingInteraction = true;
      final statusCallsBefore = client.statusCalls;

      // 1. Passive background glance call (notifyAuthObserver: false) must not
      // trigger root auth synchronization or yank the shell into 2FA.
      await expectLater(
        ThuKitFailure.guard<void>(
          () async {
            throw const _FakeThuKitException(
              service: 'electricity',
              code: 'interaction_required',
            );
          },
          notifyAuthObserver: false,
        ),
        throwsA(isA<ThuKitFailure>()),
      );

      // 2. Even with default guard options, a downstream service-scoped
      // interaction_required must NOT hijack the root auth shell passively.
      await expectLater(
        ThuKitFailure.guard<void>(() async {
          throw const _FakeThuKitException(
            service: 'campus_card',
            code: 'interaction_required',
          );
        }),
        throwsA(isA<ThuKitFailure>()),
      );

      await Future<void>.delayed(const Duration(milliseconds: 30));
      expect(client.statusCalls, statusCallsBefore);
      expect(
        container.read(campusAuthProvider).requireValue.phase,
        CampusAuthPhase.authenticated,
      );

      // 3. Primary identity interaction_required DOES notify the auth observer.
      await expectLater(
        ThuKitFailure.guard<void>(() async {
          throw const _FakeThuKitException(
            service: 'identity',
            code: 'interaction_required',
          );
        }),
        throwsA(isA<ThuKitFailure>()),
      );
      await Future<void>.delayed(const Duration(milliseconds: 30));
      expect(client.statusCalls, greaterThan(statusCallsBefore));
    },
  );

  test(
    'lifecycle cancelling service second factor records cooldown and prevents immediate re-trigger',
    () async {
      final client = _FakeThuKitClient(
        identityState: AccountState.authenticated,
        identityUsername: 'student',
        hasPendingInteraction: false,
        establishEntersServiceSecondFactor: true,
      );
      final container = ProviderContainer(
        overrides: [thuKitClientProvider.overrideWith((ref) async => client)],
      );
      addTearDown(container.dispose);
      container.listen(campusAuthProvider, (_, _) {});

      await container.read(campusAuthProvider.future);
      final controller = container.read(campusAuthProvider.notifier);

      await controller.ensureServiceSessionOrPrompt('electricity');
      final prompting = container.read(campusAuthProvider).requireValue;
      expect(prompting.phase, CampusAuthPhase.requiresSecondFactor);
      expect(prompting.verificationScope, CampusVerificationScope.service);
      expect(prompting.verificationServiceId, 'electricity');

      await controller.cancelPendingVerification();
      expect(client.cancelServiceSecondFactorCalls, 1);
      expect(controller.isServiceVerificationDismissed('electricity'), isTrue);
      expect(
        container.read(campusAuthProvider).requireValue.phase,
        CampusAuthPhase.authenticated,
      );

      // Even if a passive runtime sync sees a pending interaction during the
      // cooldown window, it must NOT immediately re-trigger 2FA.
      client.hasPendingInteraction = true;
      await controller.synchronizeFromRuntime();
      expect(
        container.read(campusAuthProvider).requireValue.phase,
        CampusAuthPhase.authenticated,
      );

      // An explicit interactive prompt clears the dismissal cooldown.
      await controller.ensureServiceSessionOrPrompt('electricity');
      expect(controller.isServiceVerificationDismissed('electricity'), isFalse);
      expect(
        container.read(campusAuthProvider).requireValue.phase,
        CampusAuthPhase.requiresSecondFactor,
      );
    },
  );
}
