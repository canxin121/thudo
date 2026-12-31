import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:thukit/auth.dart';
import 'package:thukit/core.dart' show ThuKit, ThuKitException;
import 'package:thudo/core/service_data_sync.dart';
import 'package:thudo/data/thukit_failure.dart';
import 'package:thudo/state/residence_preferences_controller.dart';
import 'package:thudo/state/session_error_messages.dart';
import 'package:thudo/state/thukit_client_provider.dart';

enum CampusAuthPhase {
  signedOut,
  authenticating,
  requiresSecondFactor,
  authenticated,
  expired,
}

/// Distinguishes primary Identity login 2FA from downstream service-level 2FA
/// so the single unified [SecondFactorPage] dispatches to the right SDK APIs
/// and allows backing out of a service challenge without logging out primary
/// Identity.
enum CampusVerificationScope { none, primary, service }

/// Optional post-login continuation state (e.g. non-blocking login issues or
/// an optional network self-service captcha handoff).
class CampusAuthContinuation {
  const CampusAuthContinuation({
    this.issues = const <String>[],
    this.useregUsername,
    this.useregCaptcha,
  });

  final List<String> issues;
  final String? useregUsername;
  final SelfServiceCaptcha? useregCaptcha;

  bool get needsNetworkLogin => useregCaptcha != null;
}

class CampusAuthState {
  const CampusAuthState({
    required this.phase,
    this.username,
    this.secondFactorMethods = const [],
    this.maskedPhone,
    this.verificationScope = CampusVerificationScope.none,
    this.verificationServiceId,
    this.trustedDeviceStatus,
    this.automaticRecoveryEnabled = false,
    this.loginRequired = false,
    this.recoveryRetryAfterSeconds,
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
         verificationScope: CampusVerificationScope.none,
         automaticRecoveryEnabled: automaticRecoveryEnabled,
         loginRequired: true,
         error: error,
         isBusy: isBusy,
       );

  factory CampusAuthState.fromAuthStatus(
    AuthStatus status, {
    List<String> secondFactorMethods = const <String>[],
    String? maskedPhone,
    CampusVerificationScope? verificationScope,
    String? verificationServiceId,
    String? error,
  }) {
    final identity = status.identity;
    final phase = switch (identity.state) {
      AccountState.authenticating => CampusAuthPhase.authenticating,
      AccountState.needsInteraction => CampusAuthPhase.requiresSecondFactor,
      AccountState.authenticated => CampusAuthPhase.authenticated,
      AccountState.expired => CampusAuthPhase.expired,
      AccountState.restoredUnverified =>
        identity.username != null
            ? CampusAuthPhase.expired
            : CampusAuthPhase.signedOut,
      AccountState.signedOut || AccountState.unknown =>
        CampusAuthPhase.signedOut,
    };
    final resolvedScope =
        verificationScope ??
        (phase == CampusAuthPhase.requiresSecondFactor
            ? CampusVerificationScope.primary
            : CampusVerificationScope.none);
    final isPendingAutoRestore =
        identity.state == AccountState.restoredUnverified &&
        identity.username != null &&
        !status.loginRequired;
    return CampusAuthState(
      phase: phase,
      username: identity.username,
      secondFactorMethods: List.unmodifiable(secondFactorMethods),
      maskedPhone: maskedPhone,
      verificationScope: resolvedScope,
      verificationServiceId: resolvedScope == CampusVerificationScope.service
          ? verificationServiceId
          : null,
      trustedDeviceStatus: status.trustedDeviceStatus,
      automaticRecoveryEnabled: status.automaticRecoveryEnabled,
      loginRequired: status.loginRequired,
      recoveryRetryAfterSeconds: status.recoveryRetryAfterSeconds,
      isRecoveringSession: isPendingAutoRestore,
      sessionRecoveryScheduled:
          !isPendingAutoRestore &&
          phase == CampusAuthPhase.expired &&
          !status.loginRequired &&
          status.automaticRecoveryEnabled &&
          status.recoveryRetryAfterSeconds != null,
      error: _safeRuntimeStatusError(error),
    );
  }

  factory CampusAuthState.fromIdentityResult(
    IdentityLoginResult result, {
    CampusVerificationScope? verificationScope,
    String? verificationServiceId,
  }) {
    final methods = result.methods
        .where((m) => m != SecondFactorMethod.unknown)
        .map(_secondFactorMethodWireName)
        .where((m) => m.isNotEmpty)
        .toList(growable: false);
    final inferredScope =
        verificationScope ??
        (result.requiresInteraction
            ? (result.status.identity.state == AccountState.authenticated
                  ? CampusVerificationScope.service
                  : CampusVerificationScope.primary)
            : (result.status.identity.state == AccountState.needsInteraction
                  ? CampusVerificationScope.primary
                  : CampusVerificationScope.none));
    final base = CampusAuthState.fromAuthStatus(
      result.status,
      secondFactorMethods: methods,
      maskedPhone: result.maskedPhone,
      verificationScope: inferredScope,
      verificationServiceId: verificationServiceId,
    );
    if (result.requiresInteraction &&
        base.phase != CampusAuthPhase.requiresSecondFactor) {
      return base.copyWith(
        phase: CampusAuthPhase.requiresSecondFactor,
        verificationScope: inferredScope,
        verificationServiceId: verificationServiceId,
      );
    }
    return base;
  }

  /// Accepts [AuthStatus], [IdentityLoginResult], or a legacy status object
  /// from unmigrated callers.
  factory CampusAuthState.fromStatus(dynamic status) {
    if (status is AuthStatus) {
      return CampusAuthState.fromAuthStatus(status);
    }
    if (status is IdentityLoginResult) {
      return CampusAuthState.fromIdentityResult(status);
    }
    final stateStr = status.state as String?;
    final phase = switch (stateStr) {
      'authenticating' => CampusAuthPhase.authenticating,
      'requires_second_factor' => CampusAuthPhase.requiresSecondFactor,
      'authenticated' => CampusAuthPhase.authenticated,
      'expired' => CampusAuthPhase.expired,
      _ => CampusAuthPhase.signedOut,
    };
    final methods = (status.secondFactorMethods as List?)
            ?.map((e) => e.toString())
            .toList(growable: false) ??
        const <String>[];
    return CampusAuthState(
      phase: phase,
      username: status.username as String?,
      secondFactorMethods: List.unmodifiable(methods),
      maskedPhone: status.maskedPhone as String?,
      verificationScope: phase == CampusAuthPhase.requiresSecondFactor
          ? CampusVerificationScope.primary
          : CampusVerificationScope.none,
      trustedDeviceStatus: status.trustedDeviceStatus as String?,
      automaticRecoveryEnabled:
          (status.automaticRecoveryEnabled as bool?) ?? false,
      error: _safeRuntimeStatusError(status.error as String?),
    );
  }

  final CampusAuthPhase phase;
  final String? username;
  final List<String> secondFactorMethods;
  final String? maskedPhone;
  final CampusVerificationScope verificationScope;
  final String? verificationServiceId;
  final String? trustedDeviceStatus;

  /// Non-sensitive opt-in state. It says that a matching THUdo private-vault
  /// credential was explicitly saved; it never contains the credential.
  final bool automaticRecoveryEnabled;

  /// Authoritative Rust signal indicating that interactive login is required.
  final bool loginRequired;

  /// Optional Rust-scheduled backoff delay in seconds when automatic recovery
  /// paused on a retryable transient failure.
  final int? recoveryRetryAfterSeconds;
  final String? error;
  final bool isBusy;
  final bool isRecoveringSession;
  final bool sessionRecoveryScheduled;
  final CampusAuthContinuation? loginContinuation;
  final bool needsDormitorySetup;
  bool get needsNetworkLogin => loginContinuation?.needsNetworkLogin == true;

  bool get isAuthenticated => phase == CampusAuthPhase.authenticated;
  bool get requiresSecondFactor =>
      phase == CampusAuthPhase.requiresSecondFactor;

  /// True when the root router must navigate directly to [LoginPage].
  ///
  /// When the device is trusted with saved credentials, Rust auto-recovers
  /// silently in the background (`isRecoveringSession` /
  /// `sessionRecoveryScheduled` / `automaticRecoveryEnabled && !loginRequired`).
  /// Only when interactive login is genuinely required do we show [LoginPage].
  bool get requiresInteractiveLogin =>
      phase == CampusAuthPhase.signedOut ||
      (phase == CampusAuthPhase.expired &&
          !isRecoveringSession &&
          !sessionRecoveryScheduled &&
          (loginRequired || !automaticRecoveryEnabled));

  CampusAuthState copyWith({
    CampusAuthPhase? phase,
    String? username,
    bool clearUsername = false,
    List<String>? secondFactorMethods,
    String? maskedPhone,
    bool clearMaskedPhone = false,
    CampusVerificationScope? verificationScope,
    String? verificationServiceId,
    bool clearVerificationServiceId = false,
    String? trustedDeviceStatus,
    bool clearTrustedDeviceStatus = false,
    bool? automaticRecoveryEnabled,
    bool? loginRequired,
    int? recoveryRetryAfterSeconds,
    bool clearRecoveryRetryAfterSeconds = false,
    String? error,
    bool clearError = false,
    bool? isBusy,
    bool? isRecoveringSession,
    bool? sessionRecoveryScheduled,
    CampusAuthContinuation? loginContinuation,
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
      verificationScope: verificationScope ?? this.verificationScope,
      verificationServiceId: clearVerificationServiceId
          ? null
          : (verificationServiceId ?? this.verificationServiceId),
      trustedDeviceStatus: clearTrustedDeviceStatus
          ? null
          : (trustedDeviceStatus ?? this.trustedDeviceStatus),
      automaticRecoveryEnabled:
          automaticRecoveryEnabled ?? this.automaticRecoveryEnabled,
      loginRequired: loginRequired ?? this.loginRequired,
      recoveryRetryAfterSeconds: clearRecoveryRetryAfterSeconds
          ? null
          : (recoveryRetryAfterSeconds ?? this.recoveryRetryAfterSeconds),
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

typedef LoginStageSuggester = Future<LoginStage?> Function(String username);

/// Injectable login-stage suggester defaulting to [ThuKit.suggestLoginStage],
/// overridable in offline unit tests that do not load native FFI libraries.
final loginStageSuggesterProvider = Provider<LoginStageSuggester>(
  (ref) => ThuKit.suggestLoginStage,
);

final campusAuthProvider =
    AsyncNotifierProvider<CampusAuthController, CampusAuthState>(
      CampusAuthController.new,
      retry: (_, _) => null,
    );

class CampusAuthController extends AsyncNotifier<CampusAuthState> {
  static const Set<String> _directServiceSessionIds = <String>{
    'learn',
    'registrar',
    'info',
    'library',
    'classroom',
    'electricity',
    'campus_card',
  };

  int _generation = 0;
  bool _presentationLoginRequested = false;
  Future<void>? _statusRefresh;
  Future<void>? _recoveryRefresh;
  Future<CampusAuthState>? _serviceSessionEstablish;
  Timer? _recoveryTimer;
  bool _foreground = true;
  DateTime? _lastAutoReconcileAt;
  DateTime? _lastFailedReconcileAt;
  final Map<String, DateTime> _cancelledServiceVerificationAt =
      <String, DateTime>{};
  DateTime? _lastCancelledServiceVerificationAt;
  String? _pendingVerificationServiceId;

  static const Duration _autoReconcileCooldown = Duration(seconds: 30);
  static const Duration serviceVerificationCancelCooldown = Duration(
    minutes: 5,
  );

  static String? _normalizeServiceKey(String? serviceId) {
    final normalized = serviceId?.trim().toLowerCase();
    if (normalized == null || normalized.isEmpty) return null;
    return normalized;
  }

  /// Returns whether service-scoped 2FA for [serviceId] was recently
  /// cancelled by the user and should not be automatically re-triggered.
  bool isServiceVerificationDismissed(String? serviceId, {DateTime? now}) {
    final current = now ?? DateTime.now();
    final key = _normalizeServiceKey(serviceId);
    if (key != null) {
      final cancelledAt = _cancelledServiceVerificationAt[key];
      if (cancelledAt != null) {
        if (current.difference(cancelledAt) <
            serviceVerificationCancelCooldown) {
          return true;
        }
        _cancelledServiceVerificationAt.remove(key);
      }
    }
    final lastCancelled = _lastCancelledServiceVerificationAt;
    if (key == null && lastCancelled != null) {
      if (current.difference(lastCancelled) <
          serviceVerificationCancelCooldown) {
        return true;
      }
      _lastCancelledServiceVerificationAt = null;
    }
    return false;
  }

  /// Clears the dismissal cooldown for [serviceId] (or all services when null).
  void clearServiceVerificationDismissal([String? serviceId]) {
    final key = _normalizeServiceKey(serviceId);
    if (key == null) {
      _cancelledServiceVerificationAt.clear();
      _lastCancelledServiceVerificationAt = null;
    } else {
      _cancelledServiceVerificationAt.remove(key);
    }
  }

  void _cancelRecoveryTimer() {
    _recoveryTimer?.cancel();
    _recoveryTimer = null;
  }

  void _scheduleRecoveryTimer(int seconds) {
    _cancelRecoveryTimer();
    if (!_foreground || seconds <= 0) return;
    final clamped = seconds.clamp(1, 300);
    final capturedGeneration = _generation;
    _recoveryTimer = Timer(Duration(seconds: clamped), () {
      if (!ref.mounted ||
          capturedGeneration != _generation ||
          !_foreground ||
          _presentationLoginRequested) {
        return;
      }
      unawaited(reconcileSession(respectCooldown: false));
    });
  }

  void pauseSessionRecovery() {
    _foreground = false;
    _cancelRecoveryTimer();
  }

  Future<void> resumeSessionRecovery() async {
    _foreground = true;
    _lastAutoReconcileAt = null;
    _lastFailedReconcileAt = null;
    await reconcileSession();
  }

  void _onIdentityAuthFailure(ThuKitFailure failure) {
    if (!ref.mounted) return;
    if (!ThuKitFailure.isPrimaryIdentityAuthFailure(failure)) {
      return;
    }
    // Never directly log out or mutate auth phase from a domain error; always
    // coalesce onto Rust's authoritative status + interaction snapshot.
    unawaited(synchronizeFromRuntime());
  }

  Future<CampusAuthState> _readClientAuthState(
    ThuKitClient client, {
    String? serviceId,
    bool respectCancelCooldown = false,
  }) async {
    final status = await ThuKitFailure.guard(
      () => client.auth.status(),
      notifyAuthObserver: false,
    );
    if (status.identity.state == AccountState.needsInteraction) {
      try {
        final interaction = await ThuKitFailure.guard(
          () => client.auth.identity.interaction(),
          notifyAuthObserver: false,
        );
        if (interaction != null) {
          return CampusAuthState.fromIdentityResult(
            interaction,
            verificationScope: CampusVerificationScope.primary,
          );
        }
      } on Object {
        // Fall back to base status if interaction metadata is unavailable.
      }
      return CampusAuthState.fromAuthStatus(
        status,
        verificationScope: CampusVerificationScope.primary,
      );
    }
    if (status.identity.state == AccountState.authenticated) {
      try {
        final interaction = await ThuKitFailure.guard(
          () => client.auth.identity.interaction(),
          notifyAuthObserver: false,
        );
        if (interaction != null && interaction.requiresInteraction) {
          final resolvedServiceId =
              _normalizeServiceKey(serviceId) ?? _pendingVerificationServiceId;
          if (respectCancelCooldown &&
              isServiceVerificationDismissed(resolvedServiceId)) {
            return CampusAuthState.fromAuthStatus(
              status,
              verificationScope: CampusVerificationScope.none,
            );
          }
          final methods = interaction.methods
              .where((m) => m != SecondFactorMethod.unknown)
              .map(_secondFactorMethodWireName)
              .where((m) => m.isNotEmpty)
              .toList(growable: false);
          return CampusAuthState.fromAuthStatus(
            status,
            secondFactorMethods: methods,
            maskedPhone: interaction.maskedPhone,
            verificationScope: CampusVerificationScope.service,
            verificationServiceId: resolvedServiceId,
          ).copyWith(phase: CampusAuthPhase.requiresSecondFactor);
        }
      } on Object {
        // Best-effort: keep authenticated state if interaction metadata fails.
      }
    }
    return CampusAuthState.fromAuthStatus(
      status,
      verificationScope: CampusVerificationScope.none,
    );
  }

  /// Revalidates a restored Identity session on [thuKitClientProvider].
  ///
  /// When [respectCooldown] is true (used by automatic background callers such
  /// as registrar retry), recent failed attempts are suppressed for
  /// [_autoReconcileCooldown] to prevent offline spin loops.
  Future<void> reconcileSession({bool respectCooldown = false}) {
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
    if (respectCooldown) {
      final lastFailed = _lastFailedReconcileAt;
      if (lastFailed != null &&
          DateTime.now().difference(lastFailed) < _autoReconcileCooldown) {
        return Future.value();
      }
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
        final client = await ref.read(thuKitClientProvider.future);
        if (!ref.mounted ||
            generation != _generation ||
            !_foreground ||
            _presentationLoginRequested) {
          return;
        }
        final updated = await ThuKitFailure.guard(
          () => client.auth.identity.revalidateRestoredSession(),
          notifyAuthObserver: false,
        );
        if (!ref.mounted ||
            generation != _generation ||
            _presentationLoginRequested) {
          return;
        }
        final rawNext =
            updated.identity.state == AccountState.needsInteraction ||
                updated.identity.state == AccountState.authenticated
            ? await _readClientAuthState(client)
            : CampusAuthState.fromAuthStatus(updated);
        if (!ref.mounted ||
            generation != _generation ||
            _presentationLoginRequested) {
          return;
        }
        CampusAuthState next;
        if (rawNext.isAuthenticated) {
          _lastFailedReconcileAt = null;
          _cancelRecoveryTimer();
          next = rawNext.copyWith(
            isRecoveringSession: false,
            sessionRecoveryScheduled: false,
            clearRecoveryRetryAfterSeconds: true,
          );
        } else if (rawNext.requiresSecondFactor ||
            rawNext.phase == CampusAuthPhase.signedOut ||
            rawNext.loginRequired ||
            !rawNext.automaticRecoveryEnabled) {
          _lastFailedReconcileAt = DateTime.now();
          _cancelRecoveryTimer();
          next = rawNext.copyWith(
            isRecoveringSession: false,
            sessionRecoveryScheduled: false,
            clearRecoveryRetryAfterSeconds: true,
          );
        } else {
          _lastFailedReconcileAt = DateTime.now();
          final retrySeconds = rawNext.recoveryRetryAfterSeconds;
          if (retrySeconds != null && retrySeconds > 0) {
            _scheduleRecoveryTimer(retrySeconds);
            next = rawNext.copyWith(
              isRecoveringSession: false,
              sessionRecoveryScheduled: true,
            );
          } else {
            next = rawNext.copyWith(
              isRecoveringSession: false,
              sessionRecoveryScheduled: false,
            );
          }
        }
        state = AsyncData(next);
      } on Object catch (error) {
        _lastFailedReconcileAt = DateTime.now();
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

  void _acceptAutomaticState(CampusAuthState incoming) {
    if (!ref.mounted ||
        state.isLoading ||
        _presentationLoginRequested ||
        _currentState().isBusy) {
      return;
    }
    final old = _currentState();
    final sameAuthenticated =
        incoming.username == old.username && incoming.isAuthenticated;
    final next = incoming.copyWith(
      isRecoveringSession: old.isRecoveringSession,
      sessionRecoveryScheduled: old.sessionRecoveryScheduled,
      loginContinuation: sameAuthenticated ? old.loginContinuation : null,
      clearLoginContinuation: !sameAuthenticated,
      needsDormitorySetup: sameAuthenticated ? old.needsDormitorySetup : false,
    );
    if (old.phase == next.phase &&
        old.username == next.username &&
        old.verificationScope == next.verificationScope &&
        old.verificationServiceId == next.verificationServiceId &&
        old.automaticRecoveryEnabled == next.automaticRecoveryEnabled &&
        old.loginRequired == next.loginRequired &&
        old.recoveryRetryAfterSeconds == next.recoveryRetryAfterSeconds &&
        old.secondFactorMethods.join('|') ==
            next.secondFactorMethods.join('|') &&
        old.maskedPhone == next.maskedPhone &&
        old.error == next.error &&
        old.trustedDeviceStatus == next.trustedDeviceStatus &&
        old.needsDormitorySetup == next.needsDormitorySetup) {
      return;
    }
    final incomingNeedsLogin =
        incoming.phase == CampusAuthPhase.signedOut ||
        (incoming.phase == CampusAuthPhase.expired &&
            (incoming.loginRequired || !incoming.automaticRecoveryEnabled));
    if (incomingNeedsLogin ||
        next.requiresSecondFactor ||
        (next.isAuthenticated && !old.isAuthenticated)) {
      _cancelRecoveryTimer();
      state = AsyncData(
        next.copyWith(
          isRecoveringSession: false,
          sessionRecoveryScheduled: false,
        ),
      );
    } else {
      final canAutoReconcile =
          next.phase == CampusAuthPhase.expired &&
          !next.loginRequired &&
          next.automaticRecoveryEnabled &&
          _foreground &&
          _recoveryRefresh == null;
      if (canAutoReconcile) {
        final now = DateTime.now();
        final lastAuto = _lastAutoReconcileAt;
        if (lastAuto == null ||
            now.difference(lastAuto) >= _autoReconcileCooldown) {
          _lastAutoReconcileAt = now;
          state = AsyncData(
            next.copyWith(
              isRecoveringSession: true,
              sessionRecoveryScheduled: false,
            ),
          );
          Future<void>.delayed(Duration.zero, () {
            if (ref.mounted) {
              unawaited(reconcileSession(respectCooldown: true));
            }
          });
          return;
        }
      }
      state = AsyncData(next);
    }
  }

  /// Local SDK auth status read only. Several view errors coalesce into one
  /// snapshot.
  Future<void> synchronizeFromRuntime({bool respectCancelCooldown = true}) {
    if (_statusRefresh case final pending?) return pending;
    final generation = _generation;
    final task = () async {
      try {
        final client = await ref.read(thuKitClientProvider.future);
        final next = await _readClientAuthState(
          client,
          respectCancelCooldown: respectCancelCooldown,
        );
        if (ref.mounted && generation == _generation) {
          _acceptAutomaticState(next);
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
    ++_generation;
    final observerToken = ThuKitFailure.registerIdentityAuthObserver(
      _onIdentityAuthFailure,
    );
    ref.onDispose(() {
      ThuKitFailure.unregisterIdentityAuthObserver(observerToken);
      _generation++;
      _cancelRecoveryTimer();
    });
    final client = await ref.watch(thuKitClientProvider.future);
    final rawStatus = await ThuKitFailure.guard(
      () => client.auth.status(),
      notifyAuthObserver: false,
    );
    final initial = await _readClientAuthState(client);
    final shouldAutoRecover =
        initial.username != null &&
        !initial.isAuthenticated &&
        !initial.requiresSecondFactor &&
        initial.phase != CampusAuthPhase.signedOut &&
        !initial.loginRequired &&
        (rawStatus.identity.state == AccountState.restoredUnverified ||
            (rawStatus.identity.state == AccountState.expired &&
                initial.automaticRecoveryEnabled));
    if (shouldAutoRecover) {
      // Cold-start fast path: return isRecoveringSession: true immediately so
      // the shell mounts and displays L2 disk cache with zero login prompts,
      // then run trusted-device silent recovery on the next macrotask after
      // Riverpod commits AsyncData (avoiding any `state.isLoading` drop race).
      final capturedGeneration = _generation;
      Future<void>.delayed(Duration.zero, () {
        if (!ref.mounted || capturedGeneration != _generation) return;
        unawaited(reconcileSession(respectCooldown: false));
      });
      return initial.copyWith(
        isRecoveringSession: true,
        sessionRecoveryScheduled: false,
      );
    }
    if (initial.phase == CampusAuthPhase.expired &&
        !initial.loginRequired &&
        initial.automaticRecoveryEnabled &&
        initial.recoveryRetryAfterSeconds != null &&
        initial.recoveryRetryAfterSeconds! > 0) {
      _scheduleRecoveryTimer(initial.recoveryRetryAfterSeconds!);
      return initial.copyWith(
        isRecoveringSession: false,
        sessionRecoveryScheduled: true,
      );
    }
    if (initial.phase == CampusAuthPhase.expired) {
      _lastFailedReconcileAt = DateTime.now();
    }
    return initial.copyWith(
      isRecoveringSession: false,
      sessionRecoveryScheduled: false,
    );
  }

  Future<void> login({
    required String username,
    required String password,
    bool? graduate,
    bool stageSelectionExplicit = false,
    bool trustDevice = true,
    bool rememberCredentials = true,
  }) async {
    final generation = ++_generation;
    _cancelRecoveryTimer();
    _lastAutoReconcileAt = null;
    _lastFailedReconcileAt = null;
    _presentationLoginRequested = false;
    _pendingVerificationServiceId = null;
    _cancelledServiceVerificationAt.clear();
    _lastCancelledServiceVerificationAt = null;
    final normalizedUsername = username.trim();
    state = AsyncData(
      CampusAuthState(
        phase: CampusAuthPhase.authenticating,
        username: normalizedUsername.isEmpty ? null : normalizedUsername,
        isBusy: true,
      ),
    );
    try {
      final client = await ref.read(thuKitClientProvider.future);
      final stage = switch (graduate) {
        true => LoginStage.graduate,
        false => LoginStage.undergraduate,
        null => LoginStage.auto,
      };
      final result = await ThuKitFailure.guard(
        () => client.auth.identity.login(
          username: normalizedUsername,
          password: password,
          stage: stage,
          trustDevice: trustDevice,
          rememberCredentials: rememberCredentials,
        ),
        notifyAuthObserver: false,
      );
      if (!ref.mounted || generation != _generation) return;
      final next = await _explicitLoginResult(
        CampusAuthState.fromIdentityResult(
          result,
          verificationScope: result.requiresInteraction
              ? CampusVerificationScope.primary
              : CampusVerificationScope.none,
        ),
      );
      if (!ref.mounted || generation != _generation) return;
      final attemptedUsername = normalizedUsername.isEmpty
          ? null
          : normalizedUsername;
      final resolvedNext =
          !next.isAuthenticated &&
              !next.requiresSecondFactor &&
              (next.error == null || next.error!.trim().isEmpty)
          ? next.copyWith(
              username:
                  (next.username != null && next.username!.trim().isNotEmpty)
                  ? next.username
                  : attemptedUsername,
              error: '统一认证未完成，请稍后重试',
              isBusy: false,
            )
          : next;
      state = AsyncData(resolvedNext);
    } on Object catch (error) {
      final recovered = await _stateAfterError(
        error,
        fallbackUsername: normalizedUsername.isEmpty
            ? null
            : normalizedUsername,
      );
      if (!ref.mounted || generation != _generation) return;
      state = AsyncData(recovered);
    }
  }

  Future<CampusAuthState> _explicitLoginResult(CampusAuthState next) async {
    if (!next.isAuthenticated) {
      return next;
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

  void finishNetworkLoginFlow(dynamic status) {
    final current = _currentState();
    final issues = current.loginContinuation?.issues ?? const <String>[];
    final next = status == null ? current : CampusAuthState.fromStatus(status);
    final preserveDormitorySetup =
        next.isAuthenticated &&
        next.username == current.username &&
        current.needsDormitorySetup;
    state = AsyncData(
      next.copyWith(
        clearLoginContinuation: issues.isEmpty,
        loginContinuation: issues.isEmpty
            ? null
            : CampusAuthContinuation(issues: issues),
        needsDormitorySetup: preserveDormitorySetup,
      ),
    );
  }

  /// Switches only the Flutter presentation to the explicit login flow. It
  /// does not call SDK logout, so account-bound caches remain available until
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
  /// saved-session recovery with a password form. Join the recovery in flight
  /// before asking for input.
  Future<void> recoverSessionForService(dynamic status) async {
    if (!ref.mounted || _presentationLoginRequested || _currentState().isBusy) {
      return;
    }
    final generation = _generation;
    final parsed = CampusAuthState.fromStatus(status);
    if (parsed.phase == CampusAuthPhase.expired &&
        parsed.username != null &&
        !parsed.loginRequired &&
        parsed.automaticRecoveryEnabled) {
      if (_currentState().sessionRecoveryScheduled) return;
      if (_recoveryRefresh == null) _acceptAutomaticState(parsed);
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
      if (current.requiresInteractiveLogin) {
        requestLogin(preserveError: true);
      }
      return;
    }
    _acceptAutomaticState(parsed);
    if (parsed.isAuthenticated ||
        parsed.requiresSecondFactor ||
        parsed.phase == CampusAuthPhase.authenticating) {
      return;
    }
    requestLogin(preserveError: true);
  }

  /// Synchronizes a status that was already obtained without issuing another
  /// status request.
  void updateFromStatus(dynamic status) {
    final current = _currentState();
    final parsed = CampusAuthState.fromStatus(status);
    final explicitSignOutActive =
        _presentationLoginRequested &&
        current.phase == CampusAuthPhase.signedOut;
    if (explicitSignOutActive &&
        !parsed.requiresSecondFactor &&
        !parsed.isAuthenticated) {
      return;
    }
    ++_generation;
    _cancelRecoveryTimer();
    _presentationLoginRequested = false;
    final scope = parsed.requiresSecondFactor
        ? (current.isAuthenticated ||
                  current.verificationScope == CampusVerificationScope.service
              ? CampusVerificationScope.service
              : CampusVerificationScope.primary)
        : CampusVerificationScope.none;
    state = AsyncData(parsed.copyWith(verificationScope: scope));
  }

  /// Infers academic stage using the SDK's canonical student-id rule.
  Future<bool?> inferAcademicStage(String username) async {
    final suggest = ref.read(loginStageSuggesterProvider);
    final stage = await ThuKitFailure.guard(
      () => suggest(username.trim()),
      notifyAuthObserver: false,
    );
    return switch (stage) {
      LoginStage.graduate => true,
      LoginStage.undergraduate => false,
      LoginStage.auto || null => null,
    };
  }

  Future<void> sendSecondFactorCode(String method) async {
    final current = _currentState();
    final parsedMethod = _parseSecondFactorMethod(method);
    if (parsedMethod == SecondFactorMethod.unknown) {
      state = AsyncData(
        current.copyWith(error: '未知的验证方式，已停止发送验证码', isBusy: false),
      );
      return;
    }
    final generation = _generation;
    final scope = current.verificationScope;
    state = AsyncData(current.copyWith(isBusy: true, clearError: true));
    try {
      final client = await ref.read(thuKitClientProvider.future);
      if (scope == CampusVerificationScope.service) {
        await ThuKitFailure.guard(
          () => client.auth.identity.sendServiceSecondFactorCode(parsedMethod),
          notifyAuthObserver: false,
        );
        if (!ref.mounted || generation != _generation) return;
        final next = await _readClientAuthState(client);
        if (!ref.mounted || generation != _generation) return;
        state = AsyncData(next);
      } else {
        final result = await ThuKitFailure.guard(
          () => client.auth.identity.sendCode(parsedMethod),
          notifyAuthObserver: false,
        );
        if (!ref.mounted || generation != _generation) return;
        state = AsyncData(
          CampusAuthState.fromIdentityResult(
            result,
            verificationScope: result.requiresInteraction
                ? CampusVerificationScope.primary
                : CampusVerificationScope.none,
          ),
        );
      }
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
    final current = _currentState();
    final parsedMethod = _parseSecondFactorMethod(method);
    if (parsedMethod == SecondFactorMethod.unknown) {
      state = AsyncData(
        current.copyWith(error: '未知的验证方式，已停止提交', isBusy: false),
      );
      return;
    }
    final generation = _generation;
    final scope = current.verificationScope;
    final targetService =
        current.verificationServiceId ?? _pendingVerificationServiceId;
    state = AsyncData(current.copyWith(isBusy: true, clearError: true));
    try {
      final client = await ref.read(thuKitClientProvider.future);
      if (scope == CampusVerificationScope.service) {
        final status = await ThuKitFailure.guard(
          () => client.auth.identity.completeServiceSecondFactor(
            method: parsedMethod,
            verificationCode: verificationCode.trim(),
          ),
          notifyAuthObserver: false,
        );
        if (!ref.mounted || generation != _generation) return;
        _pendingVerificationServiceId = null;
        final next = await _readClientAuthState(client);
        if (!ref.mounted || generation != _generation) return;
        state = AsyncData(next);
        if (status.identity.state == AccountState.authenticated &&
            next.isAuthenticated) {
          clearServiceVerificationDismissal(targetService);
          _lastCancelledServiceVerificationAt = null;
          // Notify only the verified service instead of resetting the entire
          // sync bus, preventing a reload storm across unrelated cards.
          final normalizedTarget = _normalizeServiceKey(targetService);
          if (normalizedTarget != null) {
            ServiceDataSyncBus.instance.notifyUpdated(normalizedTarget);
          }
        }
      } else {
        final result = await ThuKitFailure.guard(
          () => client.auth.identity.submitCode(
            method: parsedMethod,
            code: verificationCode.trim(),
          ),
          notifyAuthObserver: false,
        );
        if (!ref.mounted || generation != _generation) return;
        final next = await _explicitLoginResult(
          CampusAuthState.fromIdentityResult(
            result,
            verificationScope: result.requiresInteraction
                ? CampusVerificationScope.primary
                : CampusVerificationScope.none,
          ),
        );
        if (!ref.mounted || generation != _generation) return;
        state = AsyncData(next);
      }
    } on Object catch (error) {
      final recovered = await _stateAfterError(error, fallback: current);
      if (!ref.mounted || generation != _generation) return;
      state = AsyncData(recovered);
    }
  }

  /// Cancels a pending service-level second-factor challenge without logging
  /// out the authenticated primary Identity session.
  Future<void> cancelPendingVerification() async {
    final current = _currentState();
    if (current.verificationScope != CampusVerificationScope.service) {
      return;
    }
    final generation = _generation;
    final cancelledService =
        current.verificationServiceId ?? _pendingVerificationServiceId;
    final now = DateTime.now();
    _lastCancelledServiceVerificationAt = now;
    final normalizedCancelled = _normalizeServiceKey(cancelledService);
    if (normalizedCancelled != null) {
      _cancelledServiceVerificationAt[normalizedCancelled] = now;
    }
    _pendingVerificationServiceId = null;
    state = AsyncData(current.copyWith(isBusy: true, clearError: true));
    try {
      final client = await ref.read(thuKitClientProvider.future);
      await ThuKitFailure.guard(
        () => client.auth.identity.cancelServiceSecondFactor(),
        notifyAuthObserver: false,
      );
      if (!ref.mounted || generation != _generation) return;
      final next = await _readClientAuthState(
        client,
        respectCancelCooldown: true,
      );
      if (!ref.mounted || generation != _generation) return;
      state = AsyncData(next);
    } on Object catch (error) {
      final recovered = await _stateAfterError(error, fallback: current);
      if (!ref.mounted || generation != _generation) return;
      state = AsyncData(recovered);
    }
  }

  /// Explicit interactive entry point to establish a downstream service
  /// session and prompt service-scoped 2FA if required.
  Future<CampusAuthState> ensureServiceSessionOrPrompt(String serviceId) =>
      ensureServiceSession(serviceId);

  /// Single-flight orchestration to establish a downstream service session
  /// through the single authoritative Identity client.
  ///
  /// Concurrent button taps or card actions share the in-flight future so they
  /// never race on `id.tsinghua.edu.cn`. Any pending primary or service-level
  /// 2FA challenge is surfaced directly through [campusAuthProvider] so the
  /// root shell presents the single unified [SecondFactorPage].
  Future<CampusAuthState> ensureServiceSession(String serviceId) {
    if (_serviceSessionEstablish case final pending?) return pending;
    final generation = _generation;
    final normalized = serviceId.trim();
    final normalizedKey = _normalizeServiceKey(normalized);
    if (normalizedKey != null) {
      _cancelledServiceVerificationAt.remove(normalizedKey);
    }
    _lastCancelledServiceVerificationAt = null;
    _pendingVerificationServiceId = normalizedKey;
    final task = () async {
      final client = await ref.read(thuKitClientProvider.future);
      if (!ref.mounted || generation != _generation) {
        return _currentState();
      }
      var status = await ThuKitFailure.guard(
        () => client.auth.status(),
        notifyAuthObserver: false,
      );
      if (!ref.mounted || generation != _generation) {
        return _currentState();
      }
      if (status.identity.state == AccountState.signedOut ||
          status.identity.state == AccountState.unknown) {
        requestLogin();
        return _currentState();
      }
      if (status.identity.state == AccountState.expired ||
          status.identity.state == AccountState.restoredUnverified) {
        if (_currentState().phase == CampusAuthPhase.signedOut &&
            !_presentationLoginRequested) {
          _acceptAutomaticState(CampusAuthState.fromAuthStatus(status));
        }
        await reconcileSession();
        if (!ref.mounted || generation != _generation) {
          return _currentState();
        }
        status = await ThuKitFailure.guard(
          () => client.auth.status(),
          notifyAuthObserver: false,
        );
        if (!ref.mounted || generation != _generation) {
          return _currentState();
        }
        if (status.identity.state != AccountState.authenticated) {
          return _currentState();
        }
      }
      if (status.identity.state == AccountState.needsInteraction) {
        await synchronizeFromRuntime(respectCancelCooldown: false);
        return _currentState();
      }
      // Check if a service-level 2FA interaction is already pending before
      // starting a redundant establish call.
      final existing = await _readClientAuthState(
        client,
        serviceId: normalizedKey,
        respectCancelCooldown: false,
      );
      if (!ref.mounted || generation != _generation) {
        return _currentState();
      }
      if (existing.requiresSecondFactor) {
        _cancelRecoveryTimer();
        _presentationLoginRequested = false;
        state = AsyncData(existing);
        return existing;
      }
      Object? establishError;
      if (_directServiceSessionIds.contains(normalized)) {
        try {
          await ThuKitFailure.guard(
            () => client.auth.identity.establishServiceSession(normalized),
            notifyAuthObserver: false,
          );
        } on Object catch (error) {
          establishError = error;
        }
      }
      if (!ref.mounted || generation != _generation) {
        return _currentState();
      }
      final next = await _readClientAuthState(
        client,
        serviceId: normalizedKey,
        respectCancelCooldown: false,
      );
      if (!ref.mounted || generation != _generation) {
        return _currentState();
      }
      if (next.requiresSecondFactor) {
        _cancelRecoveryTimer();
        _presentationLoginRequested = false;
        state = AsyncData(next);
        return next;
      }
      if (next.isAuthenticated) {
        _pendingVerificationServiceId = null;
        final previous = _currentState();
        final sameUser = previous.username == next.username;
        final updated = next.copyWith(
          loginContinuation: sameUser ? previous.loginContinuation : null,
          clearLoginContinuation: !sameUser,
          needsDormitorySetup: sameUser ? previous.needsDormitorySetup : false,
        );
        state = AsyncData(updated);
        if (establishError == null) {
          if (normalizedKey != null) {
            ServiceDataSyncBus.instance.notifyUpdated(normalizedKey);
          }
          return updated;
        }
        return updated.copyWith(error: runtimeErrorMessage(establishError));
      }
      _acceptAutomaticState(next);
      return _currentState();
    }();
    _serviceSessionEstablish = task;
    return task.whenComplete(() {
      if (identical(_serviceSessionEstablish, task)) {
        _serviceSessionEstablish = null;
      }
    });
  }

  /// Starts the independent network self-service login without changing the
  /// primary identity state.
  Future<SelfServiceCaptcha> startUseregLogin({
    required String username,
    required String password,
    bool rememberCredentials = false,
  }) async {
    final client = await ref.read(thuKitClientProvider.future);
    final trimmed = username.trim();
    if (password.isEmpty) {
      return ThuKitFailure.guard(
        () => client.auth.selfService.startSavedLogin(username: trimmed),
        notifyAuthObserver: false,
      );
    }
    return ThuKitFailure.guard(
      () => client.auth.selfService.startLogin(
        username: trimmed,
        password: password,
        rememberCredentials: rememberCredentials,
      ),
      notifyAuthObserver: false,
    );
  }

  /// Refreshes the captcha for the pending network self-service login.
  Future<SelfServiceCaptcha> refreshUseregCaptcha() async {
    final client = await ref.read(thuKitClientProvider.future);
    return ThuKitFailure.guard(
      () => client.auth.selfService.refreshCaptcha(),
      notifyAuthObserver: false,
    );
  }

  /// Completes the pending network self-service login.
  Future<AuthStatus> completeUseregLogin({
    required String verifyCode,
    String? smsCode,
  }) async {
    final client = await ref.read(thuKitClientProvider.future);
    final normalizedSms = smsCode?.trim();
    final result = await ThuKitFailure.guard(
      () => client.auth.selfService.submitCaptcha(
        answer: verifyCode.trim(),
        smsCode: normalizedSms == null || normalizedSms.isEmpty
            ? null
            : normalizedSms,
      ),
      notifyAuthObserver: false,
    );
    return result.status;
  }

  Future<void> logout() async {
    final generation = ++_generation;
    _cancelRecoveryTimer();
    _lastAutoReconcileAt = null;
    _lastFailedReconcileAt = null;
    _pendingVerificationServiceId = null;
    _cancelledServiceVerificationAt.clear();
    _lastCancelledServiceVerificationAt = null;
    // Explicit logout owns presentation until a new explicit login.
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
      final client = await ref.read(thuKitClientProvider.future);
      final status = await ThuKitFailure.guard(
        () => client.auth.identity.logout(),
        notifyAuthObserver: false,
      );
      ServiceDataSyncBus.instance.reset();
      if (!ref.mounted || generation != _generation) return;
      state = AsyncData(CampusAuthState.fromAuthStatus(status));
    } on Object catch (error) {
      final recovered = await _stateAfterError(
        error,
        fallback: current.copyWith(needsDormitorySetup: false),
      );
      if (!ref.mounted || generation != _generation) return;
      state = AsyncData(recovered);
    }
  }

  CampusAuthState _currentState() {
    return state.value ?? const CampusAuthState.signedOut();
  }

  Future<CampusAuthState> _stateAfterError(
    Object error, {
    CampusAuthState? fallback,
    String? fallbackUsername,
  }) async {
    CampusAuthState refreshed = fallback ?? const CampusAuthState.signedOut();
    try {
      final client = await ref.read(thuKitClientProvider.future);
      refreshed = await _readClientAuthState(client);
    } on Object {
      // The stable local message below is still useful when client creation
      // or status retrieval fails before Rust can return a status snapshot.
    }
    final statusError = _safeRuntimeStatusError(refreshed.error);
    final resolvedUsername =
        (refreshed.username != null && refreshed.username!.trim().isNotEmpty)
        ? refreshed.username
        : fallbackUsername;
    return refreshed.copyWith(
      username: resolvedUsername,
      error: statusError ?? runtimeErrorMessage(error),
      isBusy: false,
    );
  }
}

SecondFactorMethod _parseSecondFactorMethod(String method) =>
    switch (method.trim().toLowerCase()) {
      'sms' => SecondFactorMethod.sms,
      'wechat' => SecondFactorMethod.wechat,
      'mobile' => SecondFactorMethod.mobile,
      'totp' || 'token' => SecondFactorMethod.totp,
      _ => SecondFactorMethod.unknown,
    };

String _secondFactorMethodWireName(SecondFactorMethod method) =>
    switch (method) {
      SecondFactorMethod.sms => 'sms',
      SecondFactorMethod.wechat => 'wechat',
      SecondFactorMethod.mobile => 'mobile',
      SecondFactorMethod.totp => 'totp',
      SecondFactorMethod.unknown => 'unknown',
    };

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
  if (error is ThuKitException || error is ThuKitFailure) {
    return thuKitErrorMessage(error);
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
