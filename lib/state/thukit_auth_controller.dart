import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:thukit/auth.dart';

import '../core/service_data_sync.dart';
import '../data/thukit_auth_gateway.dart';
import '../data/thukit_failure.dart';
import 'thukit_client_provider.dart';

/// The single app-scope auth surface used by the migrated routes.
///
/// It resolves to the one Client created by [thuKitClientProvider], so
/// both Auth domains and every local profile operation share that runtime.
/// Offline tests override this provider with a deterministic fake gateway and
/// never construct a Rust runtime or open a real session. Until the production
/// route switches, the legacy [campusAuthProvider] remains the only provider
/// that performs real account requests.
final thuKitAuthGatewayProvider =
    FutureProvider<ThuKitAuthGateway>((ref) async {
      final client = await ref.watch(thuKitClientProvider.future);
      return ClientAuthGateway(client);
    });

/// UI projection of one independent Auth domain's state.
///
/// It mirrors the SDK's finite `AccountState` without adding inferred states
/// and without treating a known username as proof of a valid session.
enum ThuKitAccountPhase {
  signedOut,
  restoredUnverified,
  authenticating,
  needsInteraction,
  authenticated,
  expired,
  unknown,
}

class ThuKitAccountView {
  const ThuKitAccountView({required this.phase, this.username});

  final ThuKitAccountPhase phase;

  /// Presentation data only; it never proves that the session is valid.
  final String? username;

  bool get isAuthenticated => phase == ThuKitAccountPhase.authenticated;
}

/// Redacted auth presentation state for both domains.
class ThuKitAuthState {
  const ThuKitAuthState({
    required this.identity,
    required this.selfService,
    this.secondFactorMethods = const <SecondFactorMethod>[],
    this.maskedPhone,
    this.error,
    this.isBusy = false,
    this.selfServiceCaptchaPending = false,
  });

  final ThuKitAccountView identity;
  final ThuKitAccountView selfService;

  /// Methods advertised by the active Identity interaction. A
  /// [SecondFactorMethod.unknown] entry stays visible, and submitting it is
  /// refused before any request is made.
  final List<SecondFactorMethod> secondFactorMethods;

  final String? maskedPhone;

  /// Safe, mapped message for the most recent failed operation.
  final String? error;

  final bool isBusy;

  /// True between an explicit captcha request and its submit or cancel.
  final bool selfServiceCaptchaPending;

  bool get requiresSecondFactorInteraction =>
      identity.phase == ThuKitAccountPhase.needsInteraction;

  ThuKitAuthState copyWith({
    ThuKitAccountView? identity,
    ThuKitAccountView? selfService,
    List<SecondFactorMethod>? secondFactorMethods,
    String? maskedPhone,
    bool clearMaskedPhone = false,
    String? error,
    bool clearError = false,
    bool? isBusy,
    bool? selfServiceCaptchaPending,
  }) {
    return ThuKitAuthState(
      identity: identity ?? this.identity,
      selfService: selfService ?? this.selfService,
      secondFactorMethods: List.unmodifiable(
        secondFactorMethods ?? this.secondFactorMethods,
      ),
      maskedPhone: clearMaskedPhone ? null : (maskedPhone ?? this.maskedPhone),
      error: clearError ? null : (error ?? this.error),
      isBusy: isBusy ?? this.isBusy,
      selfServiceCaptchaPending:
          selfServiceCaptchaPending ?? this.selfServiceCaptchaPending,
    );
  }
}

/// The migrated auth controller. It never inspects raw exception text, never
/// decides retry safety, and never replays a one-shot authentication step.
final thuKitAuthProvider =
    AsyncNotifierProvider<ThuKitAuthController, ThuKitAuthState>(
      ThuKitAuthController.new,
      retry: (_, _) => null,
    );

class ThuKitAuthController extends AsyncNotifier<ThuKitAuthState> {
  int _generation = 0;

  @override
  Future<ThuKitAuthState> build() async {
    final generation = ++_generation;
    ref.onDispose(() => _generation++);
    final gateway = await ref.watch(thuKitAuthGatewayProvider.future);
    final status = await gateway.status();
    if (!ref.mounted || generation != _generation) {
      throw StateError('认证会话已改变');
    }
    return _fromStatus(status);
  }

  /// Explicitly revalidates an Identity snapshot restored from session
  /// storage. The Rust runtime performs the check; Flutter only displays the
  /// resulting state and never promotes a restored snapshot on its own.
  Future<void> revalidateRestoredSession() async {
    final generation = _generation;
    final previous = _current();
    state = AsyncData(previous.copyWith(isBusy: true, clearError: true));
    try {
      final gateway = await ref.read(thuKitAuthGatewayProvider.future);
      final status = await gateway.revalidateRestoredSession();
      if (!ref.mounted || generation != _generation) return;
      state = AsyncData(_fromStatus(status, preserveFrom: previous));
    } on Object catch (error) {
      if (!ref.mounted || generation != _generation) return;
      state = AsyncData(await _afterFailure(error, fallback: previous));
    }
  }

  /// Reads the current Identity interaction without submitting anything.
  /// Used when a page regains the foreground while a challenge is open.
  Future<void> refreshInteraction() async {
    final generation = _generation;
    final previous = _current();
    state = AsyncData(previous.copyWith(isBusy: true, clearError: true));
    try {
      final gateway = await ref.read(thuKitAuthGatewayProvider.future);
      final interaction = await gateway.currentInteraction();
      if (!ref.mounted || generation != _generation) return;
      if (interaction != null) {
        state = AsyncData(_fromIdentityLogin(interaction));
        return;
      }
      final status = await gateway.status();
      if (!ref.mounted || generation != _generation) return;
      state = AsyncData(_fromStatus(status, preserveFrom: previous));
    } on Object catch (error) {
      if (!ref.mounted || generation != _generation) return;
      state = AsyncData(await _afterFailure(error, fallback: previous));
    }
  }

  /// Explicit Identity login. The stage choice is passed for this attempt
  /// only; it is never persisted by the caller.
  Future<void> login({
    required String username,
    required String password,
    LoginStage stage = LoginStage.auto,
    bool trustDevice = false,
    bool rememberCredentials = false,
  }) async {
    final generation = ++_generation;
    final normalized = username.trim();
    final previous = _current();
    state = AsyncData(
      previous.copyWith(
        identity: ThuKitAccountView(
          phase: ThuKitAccountPhase.authenticating,
          username: normalized.isEmpty ? null : normalized,
        ),
        isBusy: true,
        clearError: true,
      ),
    );
    try {
      final gateway = await ref.read(thuKitAuthGatewayProvider.future);
      final result = await gateway.loginIdentity(
        username: normalized,
        password: password,
        stage: stage,
        trustDevice: trustDevice,
        rememberCredentials: rememberCredentials,
      );
      if (!ref.mounted || generation != _generation) return;
      state = AsyncData(_fromIdentityLogin(result));
    } on Object catch (error) {
      if (!ref.mounted || generation != _generation) return;
      state = AsyncData(await _afterFailure(error));
    }
  }

  /// Requests one code for the active Identity challenge. An unknown server
  /// method is refused locally and never mapped onto a supported method.
  Future<void> sendSecondFactorCode(SecondFactorMethod method) async {
    final previous = _current();
    if (method == SecondFactorMethod.unknown) {
      state = AsyncData(
        previous.copyWith(error: '未知的验证方式，已停止发送验证码'),
      );
      return;
    }
    final generation = _generation;
    state = AsyncData(previous.copyWith(isBusy: true, clearError: true));
    try {
      final gateway = await ref.read(thuKitAuthGatewayProvider.future);
      final result = await gateway.sendIdentityCode(method);
      if (!ref.mounted || generation != _generation) return;
      state = AsyncData(_fromIdentityLogin(result));
    } on Object catch (error) {
      if (!ref.mounted || generation != _generation) return;
      state = AsyncData(await _afterFailure(error, fallback: previous));
    }
  }

  /// Submits one user-entered code exactly once. The SDK owns non-replay of
  /// ambiguous outcomes; this controller only displays the classification.
  Future<void> completeSecondFactor({
    required SecondFactorMethod method,
    required String code,
  }) async {
    final previous = _current();
    if (method == SecondFactorMethod.unknown) {
      state = AsyncData(previous.copyWith(error: '未知的验证方式，已停止提交'));
      return;
    }
    final trimmed = code.trim();
    if (trimmed.isEmpty) {
      state = AsyncData(previous.copyWith(error: '请输入验证码'));
      return;
    }
    final generation = _generation;
    state = AsyncData(previous.copyWith(isBusy: true, clearError: true));
    try {
      final gateway = await ref.read(thuKitAuthGatewayProvider.future);
      final result = await gateway.submitIdentityCode(
        method: method,
        code: trimmed,
      );
      if (!ref.mounted || generation != _generation) return;
      state = AsyncData(_fromIdentityLogin(result));
    } on Object catch (error) {
      if (!ref.mounted || generation != _generation) return;
      state = AsyncData(await _afterFailure(error, fallback: previous));
    }
  }

  /// Logs out Identity and its derived service proofs only.
  Future<void> logout() => _logout((gateway) => gateway.logoutIdentity());

  /// Logs out both Auth domains. Local network profiles are unaffected.
  Future<void> logoutAll() => _logout(
    (gateway) => gateway.logoutAll(),
    clearSelfServiceCaptcha: true,
  );

  /// Logs out only the SelfService domain.
  Future<void> logoutSelfService() => _logout(
    (gateway) => gateway.logoutSelfService(),
    clearSelfServiceCaptcha: true,
  );

  Future<void> _logout(
    Future<AuthStatus> Function(ThuKitAuthGateway gateway) action, {
    bool clearSelfServiceCaptcha = false,
  }) async {
    final generation = ++_generation;
    final previous = _current();
    state = AsyncData(previous.copyWith(isBusy: true, clearError: true));
    try {
      final gateway = await ref.read(thuKitAuthGatewayProvider.future);
      final status = await action(gateway);
      ServiceDataSyncBus.instance.reset();
      if (!ref.mounted || generation != _generation) return;
      final next = _fromStatus(status, preserveFrom: previous);
      state = AsyncData(
        clearSelfServiceCaptcha
            ? next.copyWith(selfServiceCaptchaPending: false)
            : next,
      );
    } on Object catch (error) {
      if (!ref.mounted || generation != _generation) return;
      state = AsyncData(await _afterFailure(error, fallback: previous));
    }
  }

  /// Suggests a login-stage preference from the SDK's student-id rule.
  /// Returns null when the input cannot be classified; the caller must then
  /// require an explicit user choice.
  Future<LoginStage?> suggestLoginStage(String username) async {
    final gateway = await ref.read(thuKitAuthGatewayProvider.future);
    return gateway.suggestLoginStage(username.trim());
  }

  /// Starts one SelfService captcha login. The password is only passed to the
  /// SDK for this attempt; [rememberCredentials] is a per-attempt explicit
  /// opt-in, and the image must still be answered by a human.
  Future<SelfServiceCaptcha?> startSelfServiceLogin({
    required String username,
    required String password,
    bool rememberCredentials = false,
  }) async {
    final normalized = username.trim();
    final previous = _current();
    if (normalized.isEmpty) {
      state = AsyncData(previous.copyWith(error: '请输入网络自助账号'));
      return null;
    }
    if (password.isEmpty) {
      state = AsyncData(previous.copyWith(error: '请输入网络自助密码'));
      return null;
    }
    return _requestSelfServiceCaptcha(
      previous,
      (gateway) => gateway.startSelfServiceLogin(
        username: normalized,
        password: password,
        rememberCredentials: rememberCredentials,
      ),
    );
  }

  /// Starts the captcha flow from this account's saved password. The captcha
  /// still requires a human answer; nothing is submitted automatically.
  Future<SelfServiceCaptcha?> startSavedSelfServiceLogin(String username) async {
    final normalized = username.trim();
    final previous = _current();
    if (normalized.isEmpty) {
      state = AsyncData(previous.copyWith(error: '请输入网络自助账号'));
      return null;
    }
    return _requestSelfServiceCaptcha(
      previous,
      (gateway) => gateway.startSavedSelfServiceLogin(normalized),
    );
  }

  /// Explicitly refreshes the active captcha image. The password is never
  /// resubmitted by this call.
  Future<SelfServiceCaptcha?> refreshSelfServiceCaptcha() =>
      _requestSelfServiceCaptcha(
        _current(),
        (gateway) => gateway.refreshSelfServiceCaptcha(),
      );

  Future<SelfServiceCaptcha?> _requestSelfServiceCaptcha(
    ThuKitAuthState previous,
    Future<SelfServiceCaptcha> Function(ThuKitAuthGateway gateway) action,
  ) async {
    final generation = _generation;
    state = AsyncData(previous.copyWith(isBusy: true, clearError: true));
    try {
      final gateway = await ref.read(thuKitAuthGatewayProvider.future);
      final captcha = await action(gateway);
      if (!ref.mounted || generation != _generation) return null;
      state = AsyncData(
        previous.copyWith(isBusy: false, selfServiceCaptchaPending: true),
      );
      return captcha;
    } on Object catch (error) {
      if (!ref.mounted || generation != _generation) return null;
      final next = await _afterFailure(error, fallback: previous);
      state = AsyncData(next.copyWith(selfServiceCaptchaPending: false));
      return null;
    }
  }

  /// Submits the human-entered captcha once and returns the verified result
  /// so the page can distinguish a completed login from a follow-up SMS step.
  Future<SelfServiceLoginResult?> submitSelfServiceCaptcha({
    required String answer,
    String? smsCode,
  }) async {
    final trimmed = answer.trim();
    final previous = _current();
    if (trimmed.isEmpty) {
      state = AsyncData(previous.copyWith(error: '请输入图片验证码'));
      return null;
    }
    final normalizedSms = smsCode?.trim();
    final generation = _generation;
    state = AsyncData(previous.copyWith(isBusy: true, clearError: true));
    try {
      final gateway = await ref.read(thuKitAuthGatewayProvider.future);
      final result = await gateway.submitSelfServiceCaptcha(
        answer: trimmed,
        smsCode: normalizedSms == null || normalizedSms.isEmpty
            ? null
            : normalizedSms,
      );
      if (!ref.mounted || generation != _generation) return null;
      state = AsyncData(
        _fromStatus(
          result.status,
          preserveFrom: previous,
        ).copyWith(selfServiceCaptchaPending: false),
      );
      return result;
    } on Object catch (error) {
      if (!ref.mounted || generation != _generation) return null;
      state = AsyncData(await _afterFailure(error, fallback: previous));
      return null;
    }
  }

  /// Reads the in-memory SelfService captcha phase without a request.
  Future<SelfServiceLoginPhase> selfServiceLoginPhase() async {
    try {
      final gateway = await ref.read(thuKitAuthGatewayProvider.future);
      return await gateway.selfServiceLoginPhase();
    } on Object {
      return SelfServiceLoginPhase.unknown;
    }
  }

  /// Cancels only the unfinished SelfService challenge.
  Future<void> cancelSelfServiceLogin() async {
    final generation = _generation;
    final previous = _current();
    state = AsyncData(previous.copyWith(isBusy: true, clearError: true));
    try {
      final gateway = await ref.read(thuKitAuthGatewayProvider.future);
      await gateway.cancelSelfServiceLogin();
      if (!ref.mounted || generation != _generation) return;
      state = AsyncData(
        previous.copyWith(isBusy: false, selfServiceCaptchaPending: false),
      );
    } on Object catch (error) {
      if (!ref.mounted || generation != _generation) return;
      final next = await _afterFailure(error, fallback: previous);
      state = AsyncData(next.copyWith(selfServiceCaptchaPending: false));
    }
  }

  /// Deletes this account's saved SelfService password without logging out.
  Future<void> forgetSavedSelfServiceCredentials(String username) async {
    final normalized = username.trim();
    if (normalized.isEmpty) return;
    try {
      final gateway = await ref.read(thuKitAuthGatewayProvider.future);
      await gateway.forgetSavedSelfServiceCredentials(normalized);
    } on Object catch (error) {
      if (!ref.mounted) return;
      state = AsyncData(_current().copyWith(error: thuKitErrorMessage(error)));
    }
  }

  /// Synchronizes an [AuthStatus] that Rust already produced, without issuing
  /// another request. Used when a service read reports an explicit session
  /// failure and the app must return to the account-bound state.
  void synchronizeFromStatus(AuthStatus status) {
    ++_generation;
    state = AsyncData(_fromStatus(status));
  }

  ThuKitAuthState _current() => state.value ?? _signedOutState();

  static ThuKitAuthState _signedOutState() => const ThuKitAuthState(
    identity: ThuKitAccountView(phase: ThuKitAccountPhase.signedOut),
    selfService: ThuKitAccountView(
      phase: ThuKitAccountPhase.signedOut,
    ),
  );

  ThuKitAuthState _fromIdentityLogin(IdentityLoginResult result) {
    return ThuKitAuthState(
      identity: _account(result.status.identity),
      selfService: _account(result.status.selfService),
      secondFactorMethods: List.unmodifiable(result.methods),
      maskedPhone: result.maskedPhone,
      selfServiceCaptchaPending: _current().selfServiceCaptchaPending,
    );
  }

  ThuKitAuthState _fromStatus(
    AuthStatus status, {
    ThuKitAuthState? preserveFrom,
  }) {
    final interaction = status.identity.state == AccountState.needsInteraction
        ? preserveFrom
        : null;
    return ThuKitAuthState(
      identity: _account(status.identity),
      selfService: _account(status.selfService),
      secondFactorMethods:
          interaction?.secondFactorMethods ?? const <SecondFactorMethod>[],
      maskedPhone: interaction?.maskedPhone,
      selfServiceCaptchaPending:
          preserveFrom?.selfServiceCaptchaPending ?? false,
    );
  }

  ThuKitAccountView _account(AccountStatus status) =>
      ThuKitAccountView(
        phase: _phase(status.state),
        username: status.username,
      );

  ThuKitAccountPhase _phase(AccountState state) => switch (state) {
    AccountState.signedOut => ThuKitAccountPhase.signedOut,
    AccountState.restoredUnverified => ThuKitAccountPhase.restoredUnverified,
    AccountState.authenticating => ThuKitAccountPhase.authenticating,
    AccountState.needsInteraction => ThuKitAccountPhase.needsInteraction,
    AccountState.authenticated => ThuKitAccountPhase.authenticated,
    AccountState.expired => ThuKitAccountPhase.expired,
    AccountState.unknown => ThuKitAccountPhase.unknown,
  };

  /// Re-reads the local status after a failed operation so the display cannot
  /// keep a stale phase. When the status read itself fails, [fallback] or the
  /// signed-out shell is kept and only the mapped error is added.
  Future<ThuKitAuthState> _afterFailure(
    Object error, {
    ThuKitAuthState? fallback,
  }) async {
    var next = fallback ?? _signedOutState();
    try {
      final gateway = await ref.read(thuKitAuthGatewayProvider.future);
      final status = await gateway.status();
      next = _fromStatus(status, preserveFrom: fallback);
    } on Object {
      // A status transport failure cannot invent signed-out or logged-in
      // evidence; the stable message below still explains the action result.
    }
    return next.copyWith(error: thuKitErrorMessage(error), isBusy: false);
  }
}
