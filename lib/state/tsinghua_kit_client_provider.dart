import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';
import 'package:tsinghua_kit/core.dart';

/// One app-scoped SDK Client shared by the new domain controllers.
///
/// During the route migration, campus-account-bound authentication and reads
/// still use only the legacy CampusRuntime. Account-independent domains such as
/// laundry may use this Client without opening or duplicating a campus session.
/// Reading this provider creates one Rust runtime; callers must share it and
/// must never invalidate it to retry a service read or an authentication step.
final tsinghuaKitClientProvider = FutureProvider<TsinghuaKitClient>((
  ref,
) async {
  TsinghuaKitClient? client;
  ref.onDispose(() => client?.dispose());

  final appDirectory = await getApplicationSupportDirectory();
  if (!ref.mounted) throw StateError('TsinghuaKit client owner was released');
  final privateRoot = appDirectory.uri.resolve('TsinghuaKit/');
  String directory(String segment) =>
      privateRoot.resolve('$segment/').toFilePath();

  final created = await TsinghuaKit.createClient(
    cache: ClientCachePersistence.directory(root: directory('cache')),
    authCredentials: AuthCredentialPersistence.jsonDirectory(
      root: directory('auth-credentials'),
      namespace: 'com.shuimuli.shuimuli',
    ),
    identitySession: IdentitySessionPersistence.jsonDirectory(
      root: directory('identity-session'),
      namespace: 'com.shuimuli.shuimuli',
    ),
    networkProfiles: NetworkProfilePersistence.jsonDirectory(
      root: directory('network-profiles'),
      namespace: 'com.shuimuli.shuimuli',
    ),
  );
  client = created;
  if (!ref.mounted) {
    created.dispose();
    throw StateError('TsinghuaKit client owner was released');
  }
  return created;
});
