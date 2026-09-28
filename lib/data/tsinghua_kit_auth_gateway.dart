import 'package:tsinghua_kit/auth.dart';
import 'package:tsinghua_kit/core.dart' show TsinghuaKit;

import 'tsinghua_kit_failure.dart';

/// Narrow, application-facing auth surface over the single TsinghuaKitClient.
///
/// The two Auth domains (unified Identity, independent SelfService) and the
/// local login-stage suggestion are exposed through one explicit seam.
/// Production wraps the app-scope client; offline tests provide a
/// deterministic fake. This interface adds no HTTP, caching, throttling, or
/// retry behavior: every decision stays inside the SDK's Rust runtime, and
/// each method maps 1:1 onto a public SDK facade call.
///
/// A one-shot operation must never be replayed by a caller after an ambiguous
/// failure; the SDK reports such outcomes through its structured error codes.
abstract interface class TsinghuaKitAuthGateway {
  /// Reads both account slots from the local runtime state.
  Future<AuthStatus> status();

  /// Explicitly revalidates an Identity snapshot restored from configured
  /// session storage. A no-op when no snapshot was restored. SelfService
  /// state is never promoted by this call.
  Future<AuthStatus> revalidateRestoredSession();

  /// Returns the current Identity login or second-factor interaction, if any.
  /// The read submits nothing and starts no new authentication flow.
  Future<IdentityLoginResult?> currentInteraction();

  /// Suggests a login-stage preference from the SDK's student-id rule.
  /// The caller's explicit choice stays authoritative.
  Future<LoginStage?> suggestLoginStage(String username);

  /// Starts one explicit Identity login attempt.
  Future<IdentityLoginResult> loginIdentity({
    required String username,
    required String password,
    required LoginStage stage,
    required bool trustDevice,
    required bool rememberCredentials,
  });

  /// Requests one code for the active Identity challenge.
  Future<IdentityLoginResult> sendIdentityCode(SecondFactorMethod method);

  /// Submits one user-entered code. The SDK never replays an ambiguous
  /// submission.
  Future<IdentityLoginResult> submitIdentityCode({
    required SecondFactorMethod method,
    required String code,
  });

  /// Logs out Identity and its derived service proofs only.
  Future<AuthStatus> logoutIdentity();

  /// Logs out both Auth domains. Local network profiles are unaffected.
  Future<AuthStatus> logoutAll();

  /// Reads the in-memory SelfService captcha phase without a request.
  Future<SelfServiceLoginPhase> selfServiceLoginPhase();

  /// Begins one SelfService login attempt and returns the validated image.
  /// [rememberCredentials] is a per-attempt explicit opt-in.
  Future<SelfServiceCaptcha> startSelfServiceLogin({
    required String username,
    required String password,
    required bool rememberCredentials,
  });

  /// Starts the captcha flow using this account's saved password. Rust keeps
  /// the password private and still requires explicit captcha completion.
  Future<SelfServiceCaptcha> startSavedSelfServiceLogin(String username);

  /// Deletes this account's saved SelfService password without logging out.
  Future<void> forgetSavedSelfServiceCredentials(String username);

  /// Explicitly refreshes the active image captcha. The password is not
  /// resubmitted.
  Future<SelfServiceCaptcha> refreshSelfServiceCaptcha();

  /// Submits the human-entered captcha and optional SMS code once.
  Future<SelfServiceLoginResult> submitSelfServiceCaptcha({
    required String answer,
    String? smsCode,
  });

  /// Cancels only the unfinished SelfService challenge.
  Future<void> cancelSelfServiceLogin();

  /// Logs out only the SelfService domain.
  Future<AuthStatus> logoutSelfService();
}

/// Adapts one app-scope [TsinghuaKitClient] to [TsinghuaKitAuthGateway].
///
/// The adapter never owns the client's lifetime and never caches results; it
/// only converts the SDK's structured errors into [TsinghuaKitFailure].
final class ClientAuthGateway implements TsinghuaKitAuthGateway {
  const ClientAuthGateway(this._client);

  final TsinghuaKitClient _client;

  @override
  Future<AuthStatus> status() =>
      TsinghuaKitFailure.guard(() => _client.auth.status());

  @override
  Future<AuthStatus> revalidateRestoredSession() => TsinghuaKitFailure.guard(
    () => _client.auth.identity.revalidateRestoredSession(),
  );

  @override
  Future<IdentityLoginResult?> currentInteraction() => TsinghuaKitFailure.guard(
    () => _client.auth.identity.interaction(),
  );

  @override
  Future<LoginStage?> suggestLoginStage(String username) =>
      TsinghuaKitFailure.guard(() => TsinghuaKit.suggestLoginStage(username));

  @override
  Future<IdentityLoginResult> loginIdentity({
    required String username,
    required String password,
    required LoginStage stage,
    required bool trustDevice,
    required bool rememberCredentials,
  }) => TsinghuaKitFailure.guard(
    () => _client.auth.identity.login(
      username: username,
      password: password,
      stage: stage,
      trustDevice: trustDevice,
      rememberCredentials: rememberCredentials,
    ),
  );

  @override
  Future<IdentityLoginResult> sendIdentityCode(SecondFactorMethod method) =>
      TsinghuaKitFailure.guard(
        () => _client.auth.identity.sendCode(method),
      );

  @override
  Future<IdentityLoginResult> submitIdentityCode({
    required SecondFactorMethod method,
    required String code,
  }) => TsinghuaKitFailure.guard(
    () => _client.auth.identity.submitCode(method: method, code: code),
  );

  @override
  Future<AuthStatus> logoutIdentity() =>
      TsinghuaKitFailure.guard(() => _client.auth.identity.logout());

  @override
  Future<AuthStatus> logoutAll() =>
      TsinghuaKitFailure.guard(() => _client.auth.logoutAll());

  @override
  Future<SelfServiceLoginPhase> selfServiceLoginPhase() =>
      TsinghuaKitFailure.guard(() => _client.auth.selfService.phase());

  @override
  Future<SelfServiceCaptcha> startSelfServiceLogin({
    required String username,
    required String password,
    required bool rememberCredentials,
  }) => TsinghuaKitFailure.guard(
    () => _client.auth.selfService.startLogin(
      username: username,
      password: password,
      rememberCredentials: rememberCredentials,
    ),
  );

  @override
  Future<SelfServiceCaptcha> startSavedSelfServiceLogin(String username) =>
      TsinghuaKitFailure.guard(
        () => _client.auth.selfService.startSavedLogin(username: username),
      );

  @override
  Future<void> forgetSavedSelfServiceCredentials(String username) =>
      TsinghuaKitFailure.guard(
        () => _client.auth.selfService.forgetSavedCredentials(
          username: username,
        ),
      );

  @override
  Future<SelfServiceCaptcha> refreshSelfServiceCaptcha() =>
      TsinghuaKitFailure.guard(
        () => _client.auth.selfService.refreshCaptcha(),
      );

  @override
  Future<SelfServiceLoginResult> submitSelfServiceCaptcha({
    required String answer,
    String? smsCode,
  }) => TsinghuaKitFailure.guard(
    () => _client.auth.selfService.submitCaptcha(answer: answer, smsCode: smsCode),
  );

  @override
  Future<void> cancelSelfServiceLogin() =>
      TsinghuaKitFailure.guard(() => _client.auth.selfService.cancelLogin());

  @override
  Future<AuthStatus> logoutSelfService() => TsinghuaKitFailure.guard(
    () => _client.auth.selfService.logout(),
  );
}
