import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';
import 'package:thukit/core.dart';

import '../data/app_storage_layout.dart';

/// One app-scoped SDK Client shared by the new domain controllers.
///
/// During the route migration, campus-account-bound authentication and reads
/// still use only the legacy CampusRuntime. Account-independent domains such as
/// laundry may use this Client without opening or duplicating a campus session.
/// Reading this provider creates one Rust runtime; callers must share it and
/// must never invalidate it to retry a routine service read. Auth lifecycle
/// transitions (login, 2FA completion, session recovery, logout) invalidate it
/// so the shared SDK client reloads the persisted identity session.
final thuKitClientProvider = FutureProvider<ThuKitClient>((
  ref,
) async {
  ThuKitClient? client;
  ref.onDispose(() => client?.dispose());

  final appDirectory = await getApplicationSupportDirectory();
  if (!ref.mounted) throw StateError('ThuKit client owner was released');
  final layout = AppStorageLayout(appDirectory);
  await AppStorageLayout.migrateLegacyMacOsNonSecretDataIfNeeded(layout);
  if (!ref.mounted) throw StateError('ThuKit client owner was released');

  final created = await ThuKit.createClient(
    cache: ClientCachePersistence.directory(
      root: layout.thukitClientCacheDir.path,
    ),
    authCredentials: AuthCredentialPersistence.jsonDirectory(
      root: layout.vaultCredentialsDir.path,
      namespace: 'io.github.canxin121.thudo',
    ),
    identitySession: IdentitySessionPersistence.jsonDirectory(
      root: layout.vaultSessionDir.path,
      namespace: 'io.github.canxin121.thudo',
    ),
    networkProfiles: NetworkProfilePersistence.jsonDirectory(
      root: layout.vaultNetworkDir.path,
      namespace: 'io.github.canxin121.thudo',
    ),
  );
  client = created;
  if (!ref.mounted) {
    created.dispose();
    throw StateError('ThuKit client owner was released');
  }
  return created;
});
