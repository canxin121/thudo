import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:thudo/data/campus_runtime.dart';
import 'package:thudo/data/campus_native_bridge.dart';
import 'package:thudo/state/residence_preferences_controller.dart';
import 'package:thudo/state/session_error_messages.dart';
import 'package:thudo/state/thukit_client_provider.dart';

final campusRuntimeProvider = FutureProvider<CampusRuntimeGateway>(
  (ref) async {
    final runtime = await createDefaultCampusRuntime();
    if (runtime is CampusRuntimeStatusSource) {
      ref.onDispose((runtime as CampusRuntimeStatusSource).disposeLifecycle);
    }
    return runtime;
  },
  // A component/storage failure needs an explicit retry, not repeated runtime
  // creation in the background. Session recovery has its own Rust policy.
  retry: (_, _) => null,
);

enum CampusAuthPhase {
  signedOut,
  authenticating,
  requiresSecondFactor,
  authenticated,
  expired,
}

class CampusAuthState {
  const CampusAuthState({
    required this.phase,
    this.username,
    this.secondFactorMethods = const [],
    this.maskedPhone,
    this.trustedDeviceStatus,
    this.automaticRecoveryEnabled = false,
    this.error,
    this.isBusy = false,
    this.isRecoveringSession = false,
    this.sessionRecoveryScheduled = false,
    this.loginContinuation,
    this.needsDormitorySetup = false,
  });

  const CampusAuthState.signedOut({
    String? username,
    String? error,
    bool isBusy = false,
    bool automaticRecoveryEnabled = false,
  }) : this(
         phase: CampusAuthPhase.signedOut,
         username: username,
         automaticRecoveryEnabled: automaticRecoveryEnabled,
         error: error,
         isBusy: isBusy,
       );

  factory CampusAuthState.fromStatus(CampusRuntimeStatus status) {
    final phase = switch (status.state) {
      'authenticating' => CampusAuthPhase.authenticating,
      'requires_second_factor' => CampusAuthPhase.requiresSecondFactor,
      'authenticated' => CampusAuthPhase.authenticated,
      'expired' => CampusAuthPhase.expired,
      _ => CampusAuthPhase.signedOut,
    };
    return CampusAuthState(
      phase: phase,
      username: status.username,
      secondFactorMethods: List.unmodifiable(status.secondFactorMethods),
      maskedPhone: status.maskedPhone,
      trustedDeviceStatus: status.trustedDeviceStatus,
      automaticRecoveryEnabled: status.automaticRecoveryEnabled,
      error: _safeRuntimeStatusError(status.error),
    );
  }

  final CampusAuthPhase phase;
  final String? username;
  final List<String> secondFactorMethods;
  final String? maskedPhone;
  final String? trustedDeviceStatus;

  /// Non-sensitive opt-in state from Rust. It says that a matching THUdo
  /// private-vault credential was explicitly saved; it never contains the
  /// credential.
  final bool automaticRecoveryEnabled;
  final String? error;
  final bool isBusy;
  final bool isRecoveringSession;
  final bool sessionRecoveryScheduled;
  final CampusLoginContinuation? loginContinuation;
  final bool needsDormitorySetup;
  bool get needsNetworkLogin => loginContinuation?.needsNetworkLogin == true;

  bool get isAuthenticated => phase == CampusAuthPhase.authenticated;
  bool get requiresSecondFactor =>
      phase == CampusAuthPhase.requiresSecondFactor;

  CampusAuthState copyWith({
    CampusAuthPhase? phase,
    String? username,
    bool clearUsername = false,
    List<String>? secondFactorMethods,
    String? maskedPhone,
    bool clearMaskedPhone = false,
    String? trustedDeviceStatus,
    bool clearTrustedDeviceStatus = false,
    bool? automaticRecoveryEnabled,
    String? error,
    bool clearError = false,
    bool? isBusy,
    bool? isRecoveringSession,
    bool? sessionRecoveryScheduled,
    CampusLoginContinuation? loginContinuation,
    bool clearLoginContinuation = false,
    bool? needsDormitorySetup,
  }) {
    return CampusAuthState(
      phase: phase ?? this.phase,
      username: clearUsername ? null : (username ?? this.username),
      secondFactorMethods: List.unmodifiable(
        secondFactorMethods ?? this.secondFactorMethods,
      ),
      maskedPhone: clearMaskedPhone ? null : (maskedPhone ?? this.maskedPhone),
      trustedDeviceStatus: clearTrustedDeviceStatus
          ? null
          : (trustedDeviceStatus ?? this.trustedDeviceStatus),
      automaticRecoveryEnabled:
          automaticRecoveryEnabled ?? this.automaticRecoveryEnabled,
      error: clearError ? null : (error ?? this.error),
      isBusy: isBusy ?? this.isBusy,
      isRecoveringSession: isRecoveringSession ?? this.isRecoveringSession,
      sessionRecoveryScheduled:
          sessionRecoveryScheduled ?? this.sessionRecoveryScheduled,
      loginContinuation: clearLoginContinuation
          ? null
          : (loginContinuation ?? this.loginContinuation),
      needsDormitorySetup: needsDormitorySetup ?? this.needsDormitorySetup,
    );
  }
}

final campusAuthProvider =
    AsyncNotifierProvider<CampusAuthController, CampusAuthState>(
      CampusAuthController.new,
      retry: (_, _) => null,
    );

class CampusAuthController extends AsyncNotifier<CampusAuthState> {
  int _generation = 0;
  bool _presentationLoginRequested = false;
  Future<void>? _statusRefresh;
  Future<void>? _recoveryRefresh;
  Timer? _recoveryTimer;
  bool _foreground = true;

  void _cancelRecoveryTimer() {
    _recoveryTimer?.cancel();
    _recoveryTimer = null;
  }

  void pauseSessionRecovery() {
    _foreground = false;
    _cancelRecoveryTimer();
  }

  Future<void> resumeSessionRecovery() async {
    _foreground = true;
    await reconcileSession();
    if (ref.mounted && _currentState().isAuthenticated) {
      await ensureThuKitClientIdentityVerified(ref);
    }
  }

  void _scheduleRecovery(Duration? delay, CampusAuthState next) {
    _cancelRecoveryTimer();
    if (delay == null ||
        !_foreground ||
        _presentationLoginRequested ||
        next.phase == CampusAuthPhase.signedOut ||
        next.requiresSecondFactor ||
        next.needsDormitorySetup ||
        next.isBusy) {
      return;
    }
    final seconds = delay.inSeconds.clamp(1, 300);
    final generation = _generation;
    _recoveryTimer = Timer(Duration(seconds: seconds), () {
      if (ref.mounted && generation == _generation && _foreground) {
        unawaited(reconcileSession());
      }
    });
  }

  /// One high-level Rust reconciliation. It may reuse Cookies or recover a
  /// saved login; Flutter never reads a password or decides auth retry safety.
  Future<void> reconcileSession() {
    if (_recoveryRefresh case final pending?) return pending;
    if (!ref.mounted ||
        !_foreground ||
        _presentationLoginRequested ||
        state.isLoading ||
        _currentState().isBusy ||
        _currentState().requiresSecondFactor ||
        _currentState().needsNetworkLogin ||
        _currentState().needsDormitorySetup ||
        _currentState().phase == CampusAuthPhase.signedOut) {
      return Future.value();
    }
    final generation = _generation;
    final previous = _currentState();
    _cancelRecoveryTimer();
    if (!previous.isAuthenticated || previous.sessionRecoveryScheduled) {
      state = AsyncData(
        previous.copyWith(
          isRecoveringSession: true,
          sessionRecoveryScheduled: false,
        ),
      );
    }
    final task = () async {
      try {
        final runtime = await ref.read(campusRuntimeProvider.future);
        if (!ref.mounted ||
            generation != _generation ||
            !_foreground ||
            _presentationLoginRequested) {
          return;
        }
        if (runtime is! SessionRecoveryRuntimeGateway) {
          await synchronizeFromRuntime();
          if (ref.mounted &&
              generation == _generation &&
              _currentState().isAuthenticated) {
            await ensureThuKitClientIdentityVerified(ref);
          }
          return;
        }
        final result = await (runtime as SessionRecoveryRuntimeGateway)
            .reconcileSession();
        if (!ref.mounted ||
            generation != _generation ||
            _presentationLoginRequested) {
          return;
        }
        final next = CampusAuthState.fromStatus(
          result.status,
        ).copyWith(sessionRecoveryScheduled: result.retryAfter != null);
        if (next.isAuthenticated) {
          if (previous.isAuthenticated) {
            final verified = await ensureThuKitClientIdentityVerified(ref);
            if (!verified) {
              _invalidateThuKitClient();
            }
          } else {
            _invalidateThuKitClient();
          }
        }
        state = AsyncData(next);
        _scheduleRecovery(result.retryAfter, next);
        if (next.phase == CampusAuthPhase.expired &&
            result.requiresLogin &&
            _foreground) {
          // Rust explicitly requires new credentials. A missing deadline
          // alone can also mean an unconfirmed handoff or parser failure.
          requestLogin(preserveError: true);
        }
      } on Object catch (error) {
        if (ref.mounted &&
            generation == _generation &&
            !_presentationLoginRequested) {
          state = AsyncData(
            _currentState().copyWith(
              isRecoveringSession: false,
              sessionRecoveryScheduled: false,
              error: runtimeErrorMessage(error),
            ),
          );
        }
      } finally {
        if (ref.mounted &&
            generation == _generation &&
            _currentState().isRecoveringSession) {
          state = AsyncData(
            _currentState().copyWith(isRecoveringSession: false),
          );
        }
        _recoveryRefresh = null;
      }
    }();
    _recoveryRefresh = task;
    return task;
  }

  void _acceptAutomaticStatus(CampusRuntimeStatus status) {
    if (!ref.mounted ||
        state.isLoading ||
        _presentationLoginRequested ||
        _currentState().isBusy) {
      return;
    }
    final old = _currentState();
    final sameAuthenticated =
        status.username == old.username && status.state == 'authenticated';
    final next = CampusAuthState.fromStatus(status).copyWith(
      isRecoveringSession: old.isRecoveringSession,
      sessionRecoveryScheduled: old.sessionRecoveryScheduled,
      loginContinuation: sameAuthenticated ? old.loginContinuation : null,
      needsDormitorySetup: sameAuthenticated ? old.needsDormitorySetup : false,
    );
    if (old.phase == next.phase &&
        old.username == next.username &&
        old.automaticRecoveryEnabled == next.automaticRecoveryEnabled &&
        old.secondFactorMethods.join('|') ==
            next.secondFactorMethods.join('|') &&
        old.maskedPhone == next.maskedPhone &&
        old.error == next.error &&
        old.trustedDeviceStatus == next.trustedDeviceStatus &&
        old.needsDormitorySetup == next.needsDormitorySetup) {
      if (next.isAuthenticated) {
        unawaited(ensureThuKitClientIdentityVerified(ref));
      }
      return;
    }
    if (next.phase == CampusAuthPhase.signedOut ||
        next.requiresSecondFactor ||
        (next.isAuthenticated && !old.isAuthenticated)) {
      _cancelRecoveryTimer();
      if (next.phase == CampusAuthPhase.signedOut ||
          (next.isAuthenticated && !old.isAuthenticated)) {
        _invalidateThuKitClient();
      }
      state = AsyncData(
        next.copyWith(
          isRecoveringSession: false,
          sessionRecoveryScheduled: false,
        ),
      );
    } else {
      state = AsyncData(next);
      if (old.phase != next.phase &&
          next.phase == CampusAuthPhase.expired &&
          _foreground &&
          _recoveryRefresh == null) {
        scheduleMicrotask(() {
          if (ref.mounted) unawaited(reconcileSession());
        });
      }
    }
  }

  /// Local Rust status read only, also used by legacy/testing gateways and
  /// foreground events. Several view errors coalesce into one snapshot.
  Future<void> synchronizeFromRuntime() {
    if (_statusRefresh case final pending?) return pending;
    final generation = _generation;
    final task = () async {
      try {
        final runtime = await ref.read(campusRuntimeProvider.future);
        final status = await runtime.status();
        if (ref.mounted && generation == _generation) {
          _acceptAutomaticStatus(status);
        }
      } on Object {
        // A status transport failure cannot invent signed-out or logged-in
        // evidence. The originating operation keeps its explicit error.
      }
    }();
    _statusRefresh = task;
    return task.whenComplete(() {
      _statusRefresh = null;
    });
  }

  @override
  Future<CampusAuthState> build() async {
    final generation = ++_generation;
    ref.onDispose(() {
      _generation++;
      _cancelRecoveryTimer();
    });
    final runtime = await ref.watch(campusRuntimeProvider.future);
    if (runtime is CampusRuntimeStatusSource) {
      final subscription = (runtime as CampusRuntimeStatusSource).statusChanges
          .listen(_acceptAutomaticStatus);
      ref.onDispose(() {
        unawaited(subscription.cancel());
      });
    }
    if (runtime is LocalSessionHydrationRuntimeGateway) {
      final local = CampusAuthState.fromStatus(
        await (runtime as LocalSessionHydrationRuntimeGateway)
            .hydrateLocalSession(),
      );
      final shouldRecover =
          runtime is SessionRecoveryRuntimeGateway &&
          local.username != null &&
          local.phase != CampusAuthPhase.signedOut &&
          !local.requiresSecondFactor;
      if (shouldRecover && ref.mounted && generation == _generation) {
        // Give local overview/preferences reads their first frame before an
        // online operation occupies the shared Rust runtime. Not an HTTP gap.
        _recoveryTimer = Timer(const Duration(milliseconds: 150), () {
          if (ref.mounted &&
              generation == _generation &&
              _foreground &&
              !_presentationLoginRequested) {
            unawaited(reconcileSession());
          }
        });
      }
      return local.copyWith(isRecoveringSession: shouldRecover);
    }
    if (runtime is SessionRecoveryRuntimeGateway) {
      final result = await (runtime as SessionRecoveryRuntimeGateway)
          .reconcileSession();
      final next = CampusAuthState.fromStatus(
        result.status,
      ).copyWith(sessionRecoveryScheduled: result.retryAfter != null);
      if (ref.mounted && generation == _generation) {
        _scheduleRecovery(result.retryAfter, next);
      }
      return next;
    }
    return CampusAuthState.fromStatus(await runtime.status());
  }

  Future<void> login({
    required String username,
    required String password,
    bool? graduate,
    bool stageSelectionExplicit = false,
    bool trustDevice = false,
    bool rememberCredentials = true,
  }) async {
    final generation = ++_generation;
    _cancelRecoveryTimer();
    _presentationLoginRequested = false;
    final normalizedUsername = username.trim();
    state = AsyncData(
      CampusAuthState(
        phase: CampusAuthPhase.authenticating,
        username: normalizedUsername.isEmpty ? null : normalizedUsername,
        isBusy: true,
      ),
    );
    try {
      final runtime = await ref.read(campusRuntimeProvider.future);
      final status = await runtime.login(
        username: normalizedUsername,
        password: password,
        graduate: graduate,
        stageSelectionExplicit: stageSelectionExplicit,
        trustDevice: trustDevice,
        rememberCredentials: true,
      );
      if (!ref.mounted || generation != _generation) return;
      final next = await _explicitLoginResult(runtime, status);
      if (!ref.mounted || generation != _generation) return;
      if (next.isAuthenticated) {
        _invalidateThuKitClient();
      }
      state = AsyncData(next);
    } on Object catch (error) {
      final recovered = await _stateAfterError(error);
      if (!ref.mounted || generation != _generation) return;
      state = AsyncData(recovered);
    }
  }

  Future<CampusAuthState> _explicitLoginResult(
    CampusRuntimeGateway runtime,
    CampusRuntimeStatus status,
  ) async {
    var next = CampusAuthState.fromStatus(status);
    if (!next.isAuthenticated) {
      return next;
    }
    if (runtime is LoginContinuationRuntimeGateway) {
      next = next.copyWith(
        loginContinuation: await (runtime as LoginContinuationRuntimeGateway)
            .takeLoginContinuation(),
      );
    }
    var needsDormitorySetup = false;
    try {
      final prefs = await ref
          .read(residencePreferencesStoreProvider)
          .load(next.username);
      needsDormitorySetup =
          prefs.dormitory == null && !prefs.dormitoryPromptSkipped;
    } on Object {
      needsDormitorySetup = false;
    }
    return next.copyWith(needsDormitorySetup: needsDormitorySetup);
  }

  void finishDormitorySetup() {
    final current = _currentState();
    if (!current.needsDormitorySetup) return;
    state = AsyncData(current.copyWith(needsDormitorySetup: false));
  }

  void finishNetworkLoginFlow(CampusRuntimeStatus? status) {
    final current = _currentState();
    final issues = current.loginContinuation?.issues ?? const <String>[];
    final next = status == null ? current : CampusAuthState.fromStatus(status);
    final preserveDormitorySetup =
        next.isAuthenticated &&
        next.username == current.username &&
        current.needsDormitorySetup;
    if (status != null || next.isAuthenticated) {
      _invalidateThuKitClient();
    }
    state = AsyncData(
      next.copyWith(
        clearLoginContinuation: issues.isEmpty,
        loginContinuation: issues.isEmpty
            ? null
            : CampusLoginContinuation(issues: issues),
        needsDormitorySetup: preserveDormitorySetup,
      ),
    );
  }

  /// Switches only the Flutter presentation to the explicit login flow.  It
  /// does not call Rust logout, so account-bound caches remain available until
  /// the user actually submits a new login or chooses the logout action.
  void requestLogin({bool preserveError = false}) {
    ++_generation;
    _cancelRecoveryTimer();
    _presentationLoginRequested = true;
    final current = _currentState();
    state = AsyncData(
      CampusAuthState.signedOut(
        username: current.username,
        automaticRecoveryEnabled: current.automaticRecoveryEnabled,
        error: preserveError ? current.error : null,
      ),
    );
  }

  /// A reader reporting expiry is not an explicit request to replace the
  /// saved-session recovery with a password form. Join the native recovery
  /// already in flight, or retain its backoff timer, before asking for input.
  Future<void> recoverSessionForService(CampusRuntimeStatus status) async {
    if (!ref.mounted || _presentationLoginRequested || _currentState().isBusy) {
      return;
    }
    final generation = _generation;
    final runtime = await ref.read(campusRuntimeProvider.future);
    if (!ref.mounted ||
        generation != _generation ||
        _presentationLoginRequested) {
      return;
    }
    if (status.state == 'expired' &&
        status.username != null &&
        runtime is SessionRecoveryRuntimeGateway) {
      if (_currentState().sessionRecoveryScheduled) return;
      // Do not invalidate the generation of a recovery started by the
      // Runtime status stream just before the reader's error callback.
      if (_recoveryRefresh == null) _acceptAutomaticStatus(status);
      await reconcileSession();
      if (!ref.mounted ||
          generation != _generation ||
          _presentationLoginRequested) {
        return;
      }
      final current = _currentState();
      if (current.isAuthenticated ||
          current.requiresSecondFactor ||
          current.isRecoveringSession ||
          current.sessionRecoveryScheduled ||
          !_foreground) {
        return;
      }
      // Reconciliation owns the decision to show a password form. Preserve
      // an unconfirmed native recovery so later status/foreground events can
      // still finish it; never convert "no retry" into an explicit logout.
      return;
    } else {
      _acceptAutomaticStatus(status);
      if (status.state == 'authenticated' ||
          status.state == 'requires_second_factor' ||
          status.state == 'authenticating') {
        return;
      }
    }
    requestLogin(preserveError: true);
  }

  /// Synchronizes a status that was already obtained from Rust without
  /// issuing another status request. Service readers use this when a live
  /// session expires during a page operation so the app can return to the
  /// account-bound cache shell instead of losing the account context.
  void updateFromStatus(CampusRuntimeStatus status) {
    ++_generation;
    _presentationLoginRequested = false;
    final next = CampusAuthState.fromStatus(status);
    if (next.isAuthenticated || next.phase == CampusAuthPhase.signedOut) {
      _invalidateThuKitClient();
    }
    state = AsyncData(next);
  }

  /// Uses the Rust-owned Reference student-id rule without duplicating it in
  /// Flutter. A null result is deliberate: the username is not a safely
  /// classifiable numeric student id, so the login page must ask the user.
  Future<bool?> inferAcademicStage(String username) async {
    final runtime = await ref.read(campusRuntimeProvider.future);
    if (runtime case final AcademicStageInferenceRuntimeGateway inference) {
      return inference.inferAcademicStage(username: username.trim());
    }
    return null;
  }

  Future<void> sendSecondFactorCode(String method) async {
    final generation = _generation;
    final current = _currentState();
    state = AsyncData(current.copyWith(isBusy: true, clearError: true));
    try {
      final runtime = await ref.read(campusRuntimeProvider.future);
      final status = await runtime.sendSecondFactorCode(method: method);
      if (!ref.mounted || generation != _generation) return;
      state = AsyncData(CampusAuthState.fromStatus(status));
    } on Object catch (error) {
      final recovered = await _stateAfterError(error, fallback: current);
      if (!ref.mounted || generation != _generation) return;
      state = AsyncData(recovered);
    }
  }

  Future<void> completeSecondFactor({
    required String method,
    required String verificationCode,
  }) async {
    final generation = _generation;
    final current = _currentState();
    state = AsyncData(current.copyWith(isBusy: true, clearError: true));
    try {
      final runtime = await ref.read(campusRuntimeProvider.future);
      final status = await runtime.completeSecondFactor(
        method: method,
        verificationCode: verificationCode,
      );
      if (!ref.mounted || generation != _generation) return;
      final next = await _explicitLoginResult(runtime, status);
      if (!ref.mounted || generation != _generation) return;
      if (next.isAuthenticated) {
        _invalidateThuKitClient();
      }
      state = AsyncData(next);
    } on Object catch (error) {
      final recovered = await _stateAfterError(error, fallback: current);
      if (!ref.mounted || generation != _generation) return;
      state = AsyncData(recovered);
    }
  }

  /// Starts the independent network self-service login without changing the
  /// primary identity state. The Rust runtime retains the page CSRF, RSA key,
  /// credentials, and Cookie session; Flutter receives only the captcha image.
  Future<UseregCaptcha> startUseregLogin({
    required String username,
    required String password,
  }) async {
    final runtime = await ref.read(campusRuntimeProvider.future);
    final usereg = _useregRuntime(runtime);
    return usereg.startUseregLogin(
      username: username.trim(),
      password: password,
    );
  }

  /// Refreshes the captcha for the pending network self-service login.
  Future<UseregCaptcha> refreshUseregCaptcha() async {
    final runtime = await ref.read(campusRuntimeProvider.future);
    return _useregRuntime(runtime).refreshUseregCaptcha();
  }

  /// Completes the pending network self-service login. The primary identity
  /// state remains owned by the existing runtime status; callers use the
  /// returned status only to confirm the operation completed.
  Future<CampusRuntimeStatus> completeUseregLogin({
    required String verifyCode,
    String? smsCode,
  }) async {
    final runtime = await ref.read(campusRuntimeProvider.future);
    final normalizedSms = smsCode?.trim();
    final status = await _useregRuntime(runtime).completeUseregLogin(
      verifyCode: verifyCode.trim(),
      smsCode: normalizedSms == null || normalizedSms.isEmpty
          ? null
          : normalizedSms,
    );
    _invalidateThuKitClient();
    return status;
  }

  UseregRuntimeGateway _useregRuntime(CampusRuntimeGateway runtime) {
    if (runtime case final UseregRuntimeGateway usereg) {
      return usereg;
    }
    throw UnsupportedError('当前 runtime 没有网络自助登录能力');
  }

  Future<void> logout() async {
    final generation = ++_generation;
    _cancelRecoveryTimer();
    // Explicit logout owns presentation until a new explicit login. A late
    // local status read from a disposed feature cannot resurrect the session.
    _presentationLoginRequested = true;
    final current = _currentState();
    state = AsyncData(
      current.copyWith(
        isBusy: true,
        clearError: true,
        needsDormitorySetup: false,
      ),
    );
    try {
      final runtime = await ref.read(campusRuntimeProvider.future);
      final status = runtime is CampusAccountManagementRuntimeGateway
          ? await (runtime as CampusAccountManagementRuntimeGateway)
                .logoutIdentity()
          : await runtime.logout();
      if (!ref.mounted || generation != _generation) return;
      _invalidateThuKitClient();
      state = AsyncData(CampusAuthState.fromStatus(status));
    } on Object catch (error) {
      final recovered = await _stateAfterError(
        error,
        fallback: current.copyWith(needsDormitorySetup: false),
      );
      if (!ref.mounted || generation != _generation) return;
      state = AsyncData(recovered);
    }
  }

  void _invalidateThuKitClient() {
    if (ref.mounted) {
      ref.invalidate(thuKitClientProvider);
    }
  }

  CampusAuthState _currentState() {
    return state.value ?? const CampusAuthState.signedOut();
  }

  Future<CampusAuthState> _stateAfterError(
    Object error, {
    CampusAuthState? fallback,
  }) async {
    CampusAuthState refreshed = fallback ?? const CampusAuthState.signedOut();
    try {
      final runtime = await ref.read(campusRuntimeProvider.future);
      refreshed = CampusAuthState.fromStatus(await runtime.status());
    } on Object {
      // The stable local message below is still useful when runtime creation
      // or status retrieval fails before Rust can return a status snapshot.
    }
    final statusError = _safeRuntimeStatusError(refreshed.error);
    return refreshed.copyWith(
      // Rust has already classified this status error for the user when it
      // matches the allowlist below. Preserve that category instead of
      // replacing it with the less specific FFI exception fallback.
      error: statusError ?? runtimeErrorMessage(error),
      isBusy: false,
    );
  }
}

String? _safeRuntimeStatusError(String? error) {
  final recoveryMessage = sessionErrorMessage(error);
  if (recoveryMessage != null) return recoveryMessage;
  return switch (error) {
    '当前会话已退出，但本地凭证清理未完整完成，请检查应用数据目录权限' => '当前会话已退出，但本地凭证清理未完整完成，请检查应用数据目录权限',
    '登录会话已退出或被其他窗口替换，请重新登录' => '登录会话已退出或被其他窗口替换，请重新登录',
    '登录会话已改变，请重新打开页面' => '登录会话已改变，请重新打开页面',
    '登录恢复权限暂时不可读，已暂停在线请求，请稍后重试' => '登录恢复权限暂时不可读，已暂停在线请求，请稍后重试',
    '登录恢复权限暂时无法更新，请检查应用数据目录权限' => '登录恢复权限暂时无法更新，请检查应用数据目录权限',
    '应用私有数据目录不可用' => 'THUdo 应用私有数据目录不可用，请检查应用数据目录权限后重试',
    '统一认证会话已过期，请重新登录' => '统一认证会话已过期，请重新登录',
    '统一认证凭证已失效，请重新登录' => '统一认证凭证已失效，请重新登录',
    '服务会话自动续接未完成，请重新建立服务会话' => '服务会话自动续接未完成，请重新建立服务会话',
    'THUdo 私有凭证库暂时不可用，请稍后重试' => 'THUdo 私有凭证库暂时不可用，请稍后重试',
    '请输入用户名' => '请输入用户名',
    '请输入密码' => '请输入密码',
    '请输入验证码' => '请输入验证码',
    '请输入校园网账号' => '请输入校园网账号',
    '请输入校园网密码' => '请输入校园网密码',
    '请输入网络自助账号' => '请输入网络自助账号',
    '请输入网络自助密码' => '请输入网络自助密码',
    '请输入网络自助验证码' => '请输入网络自助验证码',
    '请先开始网络自助登录' => '请先开始网络自助登录',
    '校园网账号或密码错误，请检查后重试' => '校园网账号或密码错误，请检查后重试',
    '校园网登录状态未确认，请稍后重试' => '校园网登录状态未确认，请稍后重试',
    '网络自助验证码错误，请刷新后重试' => '网络自助验证码错误，请刷新后重试',
    '网络自助用户名或密码错误，请检查后重试' => '网络自助用户名或密码错误，请检查后重试',
    '网络自助登录页面已过期，请刷新验证码' => '网络自助登录页面已过期，请重新输入账号密码获取验证码',
    '网络自助登录页面已过期，请重新输入账号密码获取验证码' => '网络自助登录页面已过期，请重新输入账号密码获取验证码',
    '网络自助验证码已失效，请手动刷新图片后重试' => '网络自助验证码已失效，请手动刷新图片后重试',
    '网络自助账号验证未通过，请检查输入后重试' => '网络自助账号验证未通过，请检查输入后重试',
    '网络自助登录未完成，请检查验证码后重试' => '网络自助登录未完成，请检查验证码后重试',
    '网络自助登录状态未确认，请稍后重试' => '网络自助登录状态未确认，请稍后重试',
    '网络自助服务会话未建立，请重试' => '网络自助服务会话未建立，请重试',
    '网络自助验证码响应格式异常' => '网络自助验证码暂时无法显示，请稍后重试',
    '图书馆服务会话未建立' => '图书馆服务会话未建立，请先建立服务会话',
    '图书馆服务会话已过期，请重新建立' => '图书馆服务会话已过期，请重新建立',
    '图书馆网络连接失败，请稍后重试' => '图书馆网络连接失败，请稍后重试',
    '图书馆服务暂时不可用，请稍后重试' => '图书馆服务暂时不可用，请稍后重试',
    '校园卡服务会话未建立' => '校园卡服务会话未建立，请先完成校园卡认证',
    '校园卡服务会话已过期，请重新建立' => '校园卡服务会话已过期，请重新建立',
    '校园卡网络连接失败，请稍后重试' => '校园卡网络连接失败，请稍后重试',
    '校园卡服务暂时不可用，请稍后重试' => '校园卡服务暂时不可用，请稍后重试',
    '用户名或密码错误，请检查后重试' => '用户名或密码错误，请检查后重试',
    '验证码错误，请重试' => '验证码错误，请重试',
    '二次验证暂时无法完成，请稍后重试' => '二次验证暂时无法完成，请稍后重试',
    '学习平台暂时不可用，请稍后重试' => '学习平台暂时不可用，请稍后重试',
    '教务服务暂时不可用，请稍后重试' => '教务服务暂时不可用，请稍后重试',
    '学习平台网络连接失败，请稍后重试' => '学习平台网络连接失败，请稍后重试',
    '学习平台响应格式异常，请稍后重试' => '学习平台暂时无法使用，请稍后重试',
    '学习平台登录状态未确认，请稍后重试' => '学习平台登录状态未确认，请稍后重试',
    '学习平台缺少 CSRF 信息，请稍后重试' => '学习平台登录信息不完整，请重新登录',
    '教务平台网络连接失败，请稍后重试' => '教务平台网络连接失败，请稍后重试',
    '统一认证成功页未找到服务票据，请稍后重试' => '统一认证登录未完成，请重新登录',
    '统一认证成功页票据格式异常，请稍后重试' => '统一认证登录未完成，请重新登录',
    '统一认证返回登录页，请检查账号或登录方式' => '统一认证返回登录页，请检查账号或登录方式',
    '统一认证页面格式已更新，请稍后重试' => '统一认证暂时不可用，请稍后重试',
    '统一认证跳转被拒绝，请稍后重试' => '统一认证跳转被拒绝，请稍后重试',
    '统一认证服务响应异常，请稍后重试' => '统一认证暂时不可用，请稍后重试',
    '统一认证网络连接失败，请稍后重试' => '统一认证网络连接失败，请稍后重试',
    '统一认证请求格式无效，请稍后重试' => '登录信息格式无效，请稍后重试',
    '统一认证暂时不可用，请稍后重试' => '统一认证暂时不可用，请稍后重试',
    '统一认证需要图形验证码，当前密码登录未完成' => '统一认证需要图形验证码，当前密码登录未完成',
    '统一认证需要图形验证码，App 暂未支持该验证流程，登录未完成' => '统一认证需要图形验证码，App 暂未支持该验证流程，登录未完成',
    '统一认证登录会话已失效，请重新发起登录' => '统一认证登录会话已失效，请重新发起登录',
    '统一认证未通过，具体原因待确认，请查看认证诊断' => '统一认证未通过，具体原因待确认，请稍后重试',
    '该服务的统一认证会话适配器尚未接入' => '该服务暂时不可用，请稍后重试',
    '请先完成统一认证' => '请先完成统一认证',
    '统一认证会话缺少用户信息' => '统一认证会话信息不完整，请重新登录',
    '统一认证会话缺少服务票据' => '统一认证会话信息不完整，请重新登录',
    '统一认证自动续接需要交互认证，请在登录页完成验证' => '统一认证自动续接需要交互认证，请完成当前验证',
    '登录状态已恢复，但门户续接未通过验证' => '登录状态已恢复，但门户续接未通过验证',
    '连接暂时不可用，稍后自动重试' => '连接暂时不可用，稍后自动重试',
    'WebVPN 门户免密码续接网络失败，请稍后重试' => 'WebVPN 门户免密码续接网络失败，请稍后重试',
    'WebVPN 门户免密码续接未确认，已保留其他会话' => 'WebVPN 门户免密码续接未确认，已保留其他会话',
    'WebVPN 门户需要交互认证，已保留其他会话' => 'WebVPN 门户需要交互认证，已保留其他会话',
    'WebVPN 门户需要重新完成统一认证' => 'WebVPN 门户需要重新完成统一认证',
    'WebVPN 门户网络连接失败，请稍后重试' => 'WebVPN 门户网络连接失败，请稍后重试',
    'WebVPN 门户登录页响应异常，请稍后重试' => 'WebVPN 门户登录页响应异常，请稍后重试',
    'WebVPN 门户登录页格式异常，请稍后重试' => 'WebVPN 门户登录页格式异常，请稍后重试',
    'WebVPN 门户登录加密失败，请稍后重试' => 'WebVPN 门户登录加密失败，请稍后重试',
    'WebVPN 门户登录响应异常，请稍后重试' => 'WebVPN 门户登录响应异常，请稍后重试',
    'WebVPN 门户需要二次认证，请在登录页完成验证' => 'WebVPN 门户需要二次认证，请在登录页完成验证',
    'WebVPN 门户登录状态未确认，请稍后重试' => 'WebVPN 门户登录状态未确认，请稍后重试',
    'WebVPN 门户未返回目标服务跳转' => 'WebVPN 门户未返回目标服务跳转',
    'WebVPN 门户目标跳转被拒绝，请稍后重试' => 'WebVPN 门户目标跳转被拒绝，请稍后重试',
    'WebVPN 门户目标页状态未确认，请稍后重试' => 'WebVPN 门户目标页状态未确认，请稍后重试',
    'WebVPN 门户目标页跳转未确认，请稍后重试' => 'WebVPN 门户目标页跳转未确认，请稍后重试',
    'WebVPN 门户 OAuth 跳转未确认，请稍后重试' => 'WebVPN 门户 OAuth 跳转未确认，请稍后重试',
    'WebVPN 门户 OAuth 跳转被拒绝，请稍后重试' => 'WebVPN 门户 OAuth 跳转被拒绝，请稍后重试',
    'WebVPN 门户配置无效' => 'WebVPN 门户配置无效',
    'THUdo 私有凭证记录不可用，请重新登录确认自动续接' => 'THUdo 私有凭证记录不可用，请重新登录确认自动续接',
    '本地会话缺少账号信息，请重新登录' => '本地会话缺少账号信息，请重新登录',
    '本地会话已过期，请重新登录' => '本地会话已过期，请重新登录',
    '账号恢复元数据无法保存到本地，请检查应用数据目录权限' => '账号恢复元数据无法保存到本地，请检查应用数据目录权限',
    '登录状态无法保存到本地会话文件，请检查应用数据目录权限' => '登录状态无法保存到本地会话文件，请检查应用数据目录权限',
    '登录状态无法完整保存到本地，请检查应用数据目录权限' => '登录状态无法完整保存到本地，请检查应用数据目录权限',
    '校园数据服务暂时不可用，请稍后重试' => '校园数据服务暂时不可用，请稍后重试',
    '校园服务暂时不可用，请稍后重试' => '校园服务暂时不可用，请稍后重试',
    'THUdo 私有凭证库暂时不可用，跨进程自动续接需要重新登录' => 'THUdo 私有凭证库暂时不可用，跨进程自动续接需要重新登录',
    'THUdo 私有凭证库暂时不可用，退出后无法自动续接' => 'THUdo 私有凭证库暂时不可用，退出后无法自动续接',
    'THUdo 私有凭证库暂时不可用，无法确认已取消自动续接' => 'THUdo 私有凭证库暂时不可用，无法确认已取消自动续接',
    '自动续接凭证未保留，请重新登录' => '自动续接凭证未保留，请重新登录',
    // Older native runtimes may still return the retired checkbox wording.
    '自动续接凭证未保留，请重新登录并重新选择自动续接' => '自动续接凭证未保留，请重新登录',
    '自动续接凭证无法保存到 THUdo 私有凭证库，退出后需要重新登录' => '自动续接凭证无法保存到 THUdo 私有凭证库，退出后需要重新登录',
    _ => extractSafeDomainErrorMessage(error),
  };
}

String runtimeErrorMessage(Object error) {
  if (error is CampusNativeBridgeException) {
    return CampusNativeBridgeException.message;
  }
  final message = error.toString();
  final recoveryMessage = sessionErrorMessage(message);
  if (recoveryMessage != null) return recoveryMessage;
  for (final safe in const [
    '当前会话已退出，但本地凭证清理未完整完成，请检查应用数据目录权限',
    '登录会话已退出或被其他窗口替换，请重新登录',
    '登录会话已改变，请重新打开页面',
    '登录恢复权限暂时不可读，已暂停在线请求，请稍后重试',
    '登录恢复权限暂时无法更新，请检查应用数据目录权限',
    '统一认证会话已过期，请重新登录',
    '统一认证凭证已失效，请重新登录',
    '服务会话自动续接未完成，请重新建立服务会话',
    'THUdo 私有凭证库暂时不可用，请稍后重试',
    '网络自助验证码已失效，请手动刷新图片后重试',
    '网络自助登录页面已过期，请重新输入账号密码获取验证码',
  ]) {
    if (message.contains(safe)) return safe;
  }
  if (message.contains('请输入用户名')) {
    return '请输入用户名';
  }
  if (message.contains('请输入密码')) {
    return '请输入密码';
  }
  if (message.contains('请输入验证码')) {
    return '请输入验证码';
  }
  if (message.contains('请输入校园网账号')) {
    return '请输入校园网账号';
  }
  if (message.contains('请输入校园网密码')) {
    return '请输入校园网密码';
  }
  if (message.contains('请输入网络自助账号')) {
    return '请输入网络自助账号';
  }
  if (message.contains('请输入网络自助密码')) {
    return '请输入网络自助密码';
  }
  if (message.contains('请输入网络自助验证码')) {
    return '请输入网络自助验证码';
  }
  if (message.contains('请先开始网络自助登录')) {
    return '请先开始网络自助登录';
  }
  if (message.contains('校园网账号或密码错误')) {
    return '校园网账号或密码错误，请检查后重试';
  }
  if (message.contains('校园网登录状态未确认')) {
    return '校园网登录状态未确认，请稍后重试';
  }
  if (message.contains('网络自助验证码错误')) {
    return '网络自助验证码错误，请刷新后重试';
  }
  if (message.contains('网络自助用户名或密码错误')) {
    return '网络自助用户名或密码错误，请检查后重试';
  }
  if (message.contains('网络自助登录页面已过期')) {
    return '网络自助登录页面已过期，请重新输入账号密码获取验证码';
  }
  if (message.contains('网络自助账号验证未通过')) {
    return '网络自助账号验证未通过，请检查输入后重试';
  }
  if (message.contains('网络自助登录未完成')) {
    return '网络自助登录未完成，请检查验证码后重试';
  }
  if (message.contains('网络自助登录状态未确认')) {
    return '网络自助登录状态未确认，请稍后重试';
  }
  if (message.contains('网络自助服务会话未建立')) {
    return '网络自助服务会话未建立，请重试';
  }
  if (message.contains('校园网服务会话未建立')) {
    return '校园网服务会话未建立，请先登录校园网';
  }
  if (message.contains('校园网本机地址未建立')) {
    return '校园网本机地址未建立，请重新登录校园网';
  }
  if (message.contains('校园网账号状态未建立')) {
    return '校园网账号状态未建立，请重新登录校园网';
  }
  if (message.contains('网络自助验证码响应格式异常')) {
    return '网络自助验证码暂时无法显示，请稍后重试';
  }
  if (message.contains('图书馆服务会话未建立')) {
    return '图书馆服务会话未建立，请先建立服务会话';
  }
  if (message.contains('图书馆服务会话已过期')) {
    return '图书馆服务会话已过期，请重新建立';
  }
  if (message.contains('图书馆网络连接失败')) {
    return '图书馆网络连接失败，请稍后重试';
  }
  if (message.contains('图书馆服务暂时不可用')) {
    return '图书馆服务暂时不可用，请稍后重试';
  }
  if (message.contains('校园卡服务会话未建立')) {
    return '校园卡服务会话未建立，请先完成校园卡认证';
  }
  if (message.contains('校园卡服务会话已过期')) {
    return '校园卡服务会话已过期，请重新建立';
  }
  if (message.contains('校园卡网络连接失败')) {
    return '校园卡网络连接失败，请稍后重试';
  }
  if (message.contains('校园卡服务暂时不可用')) {
    return '校园卡服务暂时不可用，请稍后重试';
  }
  if (message.contains('校园网')) {
    return '校园网暂时不可用，请稍后重试';
  }
  if (message.contains('用户名或密码错误')) {
    return '用户名或密码错误，请检查后重试';
  }
  if (message.contains('验证码错误')) {
    return '验证码错误，请重试';
  }
  if (message.contains('二次验证')) {
    return '二次验证暂时无法完成，请稍后重试';
  }
  if (message.contains('学习平台暂时不可用')) {
    return '学习平台暂时不可用，请稍后重试';
  }
  if (message.contains('学习平台网络连接失败')) {
    return '学习平台网络连接失败，请稍后重试';
  }
  if (message.contains('学习平台响应格式异常')) {
    return '学习平台暂时无法使用，请稍后重试';
  }
  if (message.contains('学习平台登录状态未确认')) {
    return '学习平台登录状态未确认，请稍后重试';
  }
  if (message.contains('学习平台缺少 CSRF 信息')) {
    return '学习平台登录信息不完整，请重新登录';
  }
  if (message.contains('教务服务暂时不可用')) {
    return '教务服务暂时不可用，请稍后重试';
  }
  if (message.contains('教务平台网络连接失败')) {
    return '教务平台网络连接失败，请稍后重试';
  }
  if (message.contains('教务服务会话未建立')) {
    return '教务服务会话未建立，请先建立服务会话';
  }
  if (message.contains('服务会话建立状态未确认')) {
    return '服务会话建立状态未确认，请重试';
  }
  if (message.contains('成功页未找到服务票据')) {
    return '统一认证登录未完成，请重新登录';
  }
  if (message.contains('成功页票据格式异常')) {
    return '统一认证登录未完成，请重新登录';
  }
  if (message.contains('统一认证返回登录页')) {
    return '统一认证返回登录页，请检查账号或登录方式';
  }
  if (message.contains('统一认证页面格式已更新')) {
    return '统一认证暂时不可用，请稍后重试';
  }
  if (message.contains('统一认证跳转被拒绝')) {
    return '统一认证跳转被拒绝，请稍后重试';
  }
  if (message.contains('统一认证服务响应异常')) {
    return '统一认证暂时不可用，请稍后重试';
  }
  if (message.contains('统一认证网络连接失败')) {
    return '统一认证网络连接失败，请稍后重试';
  }
  if (message.contains('统一认证请求格式无效')) {
    return '登录信息格式无效，请稍后重试';
  }
  if (message.contains('统一认证需要图形验证码')) {
    if (message.contains('App 暂未支持该验证流程')) {
      return '统一认证需要图形验证码，App 暂未支持该验证流程，登录未完成';
    }
    return '统一认证需要图形验证码，当前密码登录未完成';
  }
  if (message.contains('统一认证登录会话已失效')) {
    return '统一认证登录会话已失效，请重新发起登录';
  }
  if (message.contains('统一认证未通过')) {
    return '统一认证未通过，具体原因待确认，请稍后重试';
  }
  if (message.contains('统一认证会话适配器尚未接入')) {
    return '该服务暂时不可用，请稍后重试';
  }
  if (message.contains('统一认证会话缺少用户信息')) {
    return '统一认证会话信息不完整，请重新登录';
  }
  if (message.contains('统一认证会话缺少服务票据')) {
    return '统一认证会话信息不完整，请重新登录';
  }
  if (message.contains('统一认证自动续接需要交互认证')) {
    return '统一认证自动续接需要交互认证，请完成当前验证';
  }
  if (message.contains('THUdo 私有凭证库暂时不可用，跨进程自动续接')) {
    return 'THUdo 私有凭证库暂时不可用，跨进程自动续接需要重新登录';
  }
  if (message.contains('THUdo 私有凭证库暂时不可用，退出后无法自动续接')) {
    return 'THUdo 私有凭证库暂时不可用，退出后无法自动续接';
  }
  if (message.contains('THUdo 私有凭证库暂时不可用，无法确认已取消自动续接')) {
    return 'THUdo 私有凭证库暂时不可用，无法确认已取消自动续接';
  }
  if (message.contains('自动续接凭证未保留')) {
    return '自动续接凭证未保留，请重新登录';
  }
  if (message.contains('自动续接凭证无法保存到 THUdo 私有凭证库')) {
    return '自动续接凭证无法保存到 THUdo 私有凭证库，退出后需要重新登录';
  }
  if (message.contains('应用私有数据目录不可用')) {
    return 'THUdo 应用私有数据目录不可用，请检查应用数据目录权限后重试';
  }
  if (message.contains('缓存路径必须位于应用私有数据目录') ||
      message.contains('缓存路径的父目录不可用') ||
      message.contains('缓存路径必须是绝对路径')) {
    return 'THUdo 本地缓存目录配置异常，可尝试清除本地数据并恢复后重试';
  }
  if (message.contains('terminal_device_metadata_unavailable')) {
    return 'THUdo 本地设备标识不可用，请重启应用或清除本地数据并恢复后重试';
  }
  if (message.contains('请先完成统一认证')) {
    return '请先完成统一认证';
  }
  if (message.contains('统一认证')) {
    return '统一认证暂时不可用，请稍后重试';
  }
  if (message.contains('校园数据服务')) {
    return '校园数据服务暂时不可用，请稍后重试';
  }
  final domainMessage = extractSafeDomainErrorMessage(message);
  if (domainMessage != null) {
    return domainMessage;
  }
  return '请求未完成，原因尚未确认，请重试';
}
