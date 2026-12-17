import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:thukit/auth.dart' show AccountState, AccountStatus, AuthStatus;

import '../data/thukit_failure.dart';
import 'campus_auth_controller.dart';
import 'thukit_client_provider.dart';

/// Redacted local session projection for one account domain (Identity or SelfService).
@immutable
class CampusAccountSessionSnapshot {
  const CampusAccountSessionSnapshot({
    required this.state,
    this.username,
    this.requiresIdentity = false,
  });

  factory CampusAccountSessionSnapshot.fromSdk(
    AccountStatus status, {
    bool requiresIdentity = false,
  }) => CampusAccountSessionSnapshot(
    state: switch (status.state) {
      AccountState.signedOut => 'signed_out',
      AccountState.restoredUnverified => 'restored_unverified',
      AccountState.authenticating => 'authenticating',
      AccountState.needsInteraction => 'requires_second_factor',
      AccountState.authenticated => 'authenticated',
      AccountState.expired => 'expired',
      AccountState.unknown => 'unknown',
    },
    username: status.username,
    requiresIdentity: requiresIdentity,
  );

  final String state;
  final String? username;
  final bool requiresIdentity;
}

/// Combined Identity + SelfService session snapshot read from [thuKitClientProvider].
@immutable
class CampusAccountSessionsSnapshot {
  const CampusAccountSessionsSnapshot({
    required this.identity,
    required this.selfService,
  });

  factory CampusAccountSessionsSnapshot.fromAuthStatus(AuthStatus status) =>
      CampusAccountSessionsSnapshot(
        identity: CampusAccountSessionSnapshot.fromSdk(status.identity),
        selfService: CampusAccountSessionSnapshot.fromSdk(status.selfService),
      );

  final CampusAccountSessionSnapshot identity;
  final CampusAccountSessionSnapshot selfService;
}

/// Reads actual local SDK evidence; overview cache freshness is unrelated.
/// Identity changes refresh this projection without starting authentication.
final campusAccountSessionsProvider =
    FutureProvider.autoDispose<CampusAccountSessionsSnapshot>((ref) async {
      ref.watch(
        campusAuthProvider.select(
          (value) => (value.value?.phase, value.value?.username),
        ),
      );
      final client = await ref.watch(thuKitClientProvider.future);
      final status = await ThuKitFailure.guard(() => client.auth.status());
      return CampusAccountSessionsSnapshot.fromAuthStatus(status);
    }, retry: (_, _) => null);
