import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';
import 'package:thukit/auth.dart' show AccountState;
import 'package:thukit/core.dart';

import '../core/logging/app_log_service.dart';
import '../core/webview/campus_webview_models.dart';
import '../data/app_storage_layout.dart';
import '../data/extra_services_repository.dart';
import '../data/stable_device_identity.dart';
import '../data/thukit_failure.dart';
import '../data/webview_bridge.dart';
import 'cache_ttl_settings_provider.dart';

typedef ThuKitClientCreator =
    Future<ThuKitClient> Function({
      required ClientCachePersistence cache,
      required AuthCredentialPersistence authCredentials,
      required IdentitySessionPersistence identitySession,
      required NetworkProfilePersistence networkProfiles,
      String? deviceIdentitySeed,
    });

/// Resolves the Identity session persistence policy for [thuKitClientProvider].
///
/// `CampusRuntime` (which owns the login/2FA/session-restore lifecycle in
/// `campusAuthProvider`) persists `campus-session-v1.json`,
/// `campus-account-v1.json`, and `campus-auth-authority-v1.json` directly into
/// [AppStorageLayout.resolveRustApplicationDataDir]. Sharing that exact directory
/// lets [ThuKitClient] reuse the active authenticated Identity session instead
/// of starting signed-out in an isolated empty directory.
IdentitySessionPersistence resolveSharedIdentitySessionPersistence(
  AppStorageLayout layout, {
  Directory? rustSessionDirectory,
}) {
  final sharedDir =
      rustSessionDirectory ?? AppStorageLayout.resolveRustApplicationDataDir();
  if (sharedDir != null) {
    return IdentitySessionPersistence.sharedDirectory(root: sharedDir.path);
  }
  return IdentitySessionPersistence.jsonDirectory(
    root: layout.vaultSessionDir.path,
    namespace: 'io.github.canxin121.thudo',
  );
}

/// Resolves the disk service cache persistence policy for [thuKitClientProvider].
///
/// `CampusRuntime` stores its Rust service caches directly inside
/// [AppStorageLayout.resolveRustApplicationDataDir]. Sharing that exact
/// directory lets [ThuKitClient] and [CampusRuntime] read and write the same
/// Rust disk cache root instead of maintaining two disconnected cache folders.
ClientCachePersistence resolveSharedServiceCachePersistence(
  AppStorageLayout layout, {
  Directory? rustSessionDirectory,
}) {
  final sharedDir =
      rustSessionDirectory ?? AppStorageLayout.resolveRustApplicationDataDir();
  if (sharedDir != null) {
    return ClientCachePersistence.directory(root: sharedDir.path);
  }
  return ClientCachePersistence.directory(
    root: layout.thukitClientCacheDir.path,
  );
}

/// Promotes a restored-unverified Identity session on [client] once during
/// cold startup before returning the shared [ThuKitClient] to any consumer.
///
/// Runtime session reconciliation after startup is exclusively owned by
/// [CampusAuthController.reconcileSession] so there is a single lock and
/// cooldown across all domains. Failures here are swallowed so offline mode or
/// expired sessions never break account-independent domains (e.g. laundry) or
/// crash the provider.
Future<void> revalidateThuKitClientIdentityIfNeeded(ThuKitClient client) async {
  try {
    final status = await ThuKitFailure.guard(
      () => client.auth.status(),
      notifyAuthObserver: false,
    );
    if (status.identity.state == AccountState.restoredUnverified) {
      await ThuKitFailure.guard(
        () => client.auth.identity.revalidateRestoredSession(),
        notifyAuthObserver: false,
      );
    }
  } on Object {
    // Best-effort: offline or expired sessions must not crash the provider.
  }
}

/// Injectable factory for [thuKitClientProvider] so unit tests can verify
/// shared session wiring and revalidation without loading native libraries.
@visibleForTesting
final thuKitClientCreatorProvider = Provider<ThuKitClientCreator>(
  (ref) => ({
    required ClientCachePersistence cache,
    required AuthCredentialPersistence authCredentials,
    required IdentitySessionPersistence identitySession,
    required NetworkProfilePersistence networkProfiles,
    String? deviceIdentitySeed,
  }) => ThuKit.createClient(
    cache: cache,
    authCredentials: authCredentials,
    identitySession: identitySession,
    networkProfiles: networkProfiles,
    deviceIdentitySeed: deviceIdentitySeed,
  ),
);

/// Injectable application support directory resolver shared by
/// [thuKitClientProvider] and sibling SDK persistence providers.
final thuKitSupportDirectoryProvider = Provider<Future<Directory> Function()>(
  (ref) => getApplicationSupportDirectory,
);

/// Injectable Rust session directory resolver for [thuKitClientProvider].
@visibleForTesting
final thuKitRustSessionDirectoryProvider = Provider<Directory? Function()>(
  (ref) => AppStorageLayout.resolveRustApplicationDataDir,
);

/// One app-scoped SDK Client shared by [campusAuthProvider] and all domain
/// controllers.
///
/// Reading this provider creates one Rust SDK client whose Identity session
/// directory is shared with persisted session storage. When a persisted session
/// is present (`restoredUnverified`), this provider immediately revalidates it
/// so authenticated SDK domains (sports credit, venue history, INFO portal,
/// finance, academic extras, etc.) share the live login state. Auth lifecycle
/// transitions (login, 2FA completion, session recovery, logout) mutate this
/// client in place instead of invalidating the provider; invalidation is
/// reserved for full local data reset or failed in-place revalidation.
final thuKitClientProvider = FutureProvider<ThuKitClient>((ref) async {
  ThuKitClient? client;
  ref.onDispose(() {
    AppWebViewBridge.instance.clearSessionLoader();
    ThukitExtraServicesRepository.registerDefaultClientLoader(
      () => Future<ThuKitClient>.error(
        StateError('ThuKitClient has been disposed'),
      ),
    );
    client?.dispose();
  });

  final resolveSupportDir = ref.read(thuKitSupportDirectoryProvider);
  final appDirectory = await resolveSupportDir();
  if (!ref.mounted) throw StateError('ThuKit client owner was released');
  final layout = AppStorageLayout(appDirectory);
  await AppStorageLayout.migrateLegacyMacOsNonSecretDataIfNeeded(layout);
  if (!ref.mounted) throw StateError('ThuKit client owner was released');
  await AppLogService.instance.ensureFileSinkAttached(layout);
  if (!ref.mounted) throw StateError('ThuKit client owner was released');

  final rustSessionDir = ref.read(thuKitRustSessionDirectoryProvider)();
  final identitySession = resolveSharedIdentitySessionPersistence(
    layout,
    rustSessionDirectory: rustSessionDir,
  );
  final cache = resolveSharedServiceCachePersistence(
    layout,
    rustSessionDirectory: rustSessionDir,
  );
  final resolveDeviceIdentitySeed = ref.read(
    deviceIdentitySeedResolverProvider,
  );
  final deviceIdentitySeed = await resolveDeviceIdentitySeed();
  if (!ref.mounted) throw StateError('ThuKit client owner was released');

  final createClient = ref.read(thuKitClientCreatorProvider);
  final created = await createClient(
    cache: cache,
    authCredentials: AuthCredentialPersistence.jsonDirectory(
      root: layout.vaultCredentialsDir.path,
      namespace: 'io.github.canxin121.thudo',
    ),
    identitySession: identitySession,
    networkProfiles: NetworkProfilePersistence.jsonDirectory(
      root: layout.vaultNetworkDir.path,
      namespace: 'io.github.canxin121.thudo',
    ),
    deviceIdentitySeed: deviceIdentitySeed,
  );
  client = created;
  if (!ref.mounted) {
    created.dispose();
    throw StateError('ThuKit client owner was released');
  }
  await applyPersistedCacheTtlConfigIfPresent(created, layout);
  if (!ref.mounted) {
    created.dispose();
    throw StateError('ThuKit client owner was released');
  }
  // Do NOT block client creation on network session revalidation.
  // Returning the client immediately allows all local L2 disk caches (overview,
  // timetable, glance cards, etc.) to render instantaneously at cold start while
  // CampusAuthController reconciles restored sessions in the background.
  AppWebViewBridge.instance.registerSessionLoader(
    (targetUrl) =>
        prepareWebviewSessionWithClient(created, targetUrl: targetUrl),
  );
  ThukitExtraServicesRepository.registerDefaultClientLoader(
    () async => created,
  );
  return created;
}, retry: (_, _) => null);
