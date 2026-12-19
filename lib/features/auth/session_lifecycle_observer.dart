import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/service_glance_service.dart';
import '../../state/app_settings_controller.dart';
import '../../state/campus_auth_controller.dart';
import '../../state/thukit_client_provider.dart';
import '../../state/thukit_info_portal_controller.dart';

/// Foreground events request Rust-owned session reconciliation. This widget
/// never handles credentials or implements network/authentication retries.
///
/// It also observes authenticated session transitions so that after login
/// completes, the user's profile (real student ID and academic stage) is
/// automatically fetched from the INFO backend and persisted without requiring
/// manual undergraduate/graduate selection during login or onboarding.
class SessionLifecycleObserver extends ConsumerStatefulWidget {
  const SessionLifecycleObserver({
    super.key,
    required this.onResume,
    this.onBackground,
    required this.child,
  });
  final Future<void> Function() onResume;
  final VoidCallback? onBackground;
  final Widget child;
  @override
  ConsumerState<SessionLifecycleObserver> createState() =>
      _SessionLifecycleObserverState();
}

class _SessionLifecycleObserverState
    extends ConsumerState<SessionLifecycleObserver>
    with WidgetsBindingObserver {
  bool _backgrounded = false;
  ProviderSubscription<AsyncValue<CampusAuthState>>? _authSubscription;
  String? _syncedUsername;
  int _profileSyncGeneration = 0;
  DateTime? _lastYuketangKeepAliveAt;
  static const Duration _yuketangKeepAliveInterval = Duration(hours: 6);

  void _clearServiceGlanceCache() {
    // ignore: deprecated_member_use
    if (ref.exists(thuKitServiceGlanceProvider)) {
      ref.read(thuKitServiceGlanceProvider).value?.clearCache();
    }
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _authSubscription = ref.listenManual<AsyncValue<CampusAuthState>>(
      campusAuthProvider,
      (previous, next) {
        final prevAuth = previous?.value;
        final nextAuth = next.value;
        final prevUsername = prevAuth?.username?.trim();
        final nextUsername = nextAuth?.username?.trim();
        final switchedAccount =
            prevUsername != null &&
            prevUsername.isNotEmpty &&
            nextUsername != null &&
            nextUsername.isNotEmpty &&
            prevUsername != nextUsername;
        if (nextAuth == null || !nextAuth.isAuthenticated) {
          if (prevAuth != null &&
              (prevAuth.isAuthenticated ||
                  (prevUsername != null && prevUsername.isNotEmpty))) {
            _clearServiceGlanceCache();
          }
          _syncedUsername = null;
          _profileSyncGeneration++;
          _lastYuketangKeepAliveAt = null;
          return;
        }
        if (switchedAccount) {
          _clearServiceGlanceCache();
        }
        final username = nextUsername;
        if (username == null || username.isEmpty) return;
        final isFreshLoginOrSwitch =
            prevAuth?.isAuthenticated != true ||
            prevUsername != username;
        if (!isFreshLoginOrSwitch && _syncedUsername == username) return;
        _syncedUsername = username;
        unawaited(
          Future<void>.microtask(
            () => _syncAuthenticatedUserProfile(
              username: username,
              forceUpdateStage: isFreshLoginOrSwitch,
            ),
          ),
        );
        _scheduleYuketangKeepAlive();
      },
      fireImmediately: true,
    );
  }

  Future<void> _syncAuthenticatedUserProfile({
    required String username,
    required bool forceUpdateStage,
  }) async {
    final generation = ++_profileSyncGeneration;
    try {
      if (forceUpdateStage) {
        ref.invalidate(infoUserProfileProvider);
      }
      final profile = await ref.read(infoUserProfileProvider.future);
      if (!mounted || generation != _profileSyncGeneration) return;

      AcademicStage? resolvedStage = switch (profile.academicStage
          ?.trim()
          .toLowerCase()) {
        'graduate' => AcademicStage.graduate,
        'undergraduate' => AcademicStage.undergraduate,
        _ => null,
      };

      if (resolvedStage == null) {
        final studentId = profile.userId.trim();
        final candidate = studentId.isNotEmpty ? studentId : username;
        final inferred = await ref
            .read(campusAuthProvider.notifier)
            .inferAcademicStage(candidate);
        if (!mounted || generation != _profileSyncGeneration) return;
        if (inferred != null) {
          resolvedStage = AcademicStage.fromGraduateFlag(inferred);
        }
      }

      if (resolvedStage == null) return;
      final currentStage = ref.read(appSettingsProvider).academicStage;
      if (forceUpdateStage || currentStage == null) {
        await syncAcademicStageToRuntime(ref, resolvedStage);
        if (!mounted || generation != _profileSyncGeneration) return;
        await ref
            .read(appSettingsProvider.notifier)
            .setAcademicStage(resolvedStage);
      }
    } on Object {
      // Best-effort profile enrichment: never block login or onboarding in
      // offline/test environments.
    }
  }

  @override
  void dispose() {
    _authSubscription?.close();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden ||
        state == AppLifecycleState.detached) {
      _backgrounded = true;
      widget.onBackground?.call();
    } else if (state == AppLifecycleState.resumed && _backgrounded) {
      _backgrounded = false;
      // Always report the visibility transition, even if the prior native
      // reconciliation is still pending. The auth controller shares that
      // operation; skipping this callback would leave it marked backgrounded.
      unawaited(widget.onResume().catchError((Object _) {}));
      if (ref.read(campusAuthProvider).value?.isAuthenticated == true) {
        _scheduleYuketangKeepAlive();
      }
    }
  }

  /// Best-effort throttled keep-alive for persisted Hetang Yuketang sessions.
  ///
  /// When the user has no Yuketang cookie in the shared transport jar,
  /// `checkLoginStatus()` returns immediately with zero network requests. When
  /// a persisted `sessionid` exists, touching `/v2/api/web/userinfo` every
  /// 6+ hours extends Django's sliding TTL and persists any rotated
  /// `Set-Cookie: sessionid=...` back to private disk storage.
  void _scheduleYuketangKeepAlive() {
    final now = DateTime.now();
    final last = _lastYuketangKeepAliveAt;
    if (last != null && now.difference(last) < _yuketangKeepAliveInterval) {
      return;
    }
    _lastYuketangKeepAliveAt = now;
    unawaited(
      Future<void>.microtask(() async {
        try {
          // ignore: deprecated_member_use
          if (!mounted || !ref.exists(thuKitClientProvider)) return;
          final client = await ref.read(thuKitClientProvider.future);
          if (!mounted) return;
          await client.yuketang.checkLoginStatus();
        } on Object {
          // Best-effort keep-alive: never surface errors or block foreground UX.
        }
      }),
    );
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
