import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:thukit/laundry.dart' as sdk;

import '../core/service_data_sync.dart';
import '../data/laundry_read.dart';
import '../data/residence_preferences.dart';
import '../data/residence_catalog.dart';
import 'residence_preferences_controller.dart';
import 'thukit_client_provider.dart';

int _selfNotifiedLaundryRevision = -1;

final class _LaundryRefreshFlag {
  bool forceNextRefresh = false;
}

final _laundryRefreshFlagProvider = Provider<_LaundryRefreshFlag>(
  (ref) => _LaundryRefreshFlag(),
);

/// Emits a `'laundry'` update on [ServiceDataSyncBus] after
/// [preferredLaundryRoomsProvider] has already produced the fresh value,
/// preventing its own sync listener from triggering an infinite invalidation
/// loop.
void notifyLaundrySyncFromProvider() {
  final bus = ServiceDataSyncBus.instance;
  _selfNotifiedLaundryRevision = bus.revisionOf('laundry') + 1;
  bus.notifyUpdated('laundry');
}

/// Account-independent laundry reads use the same app-owned SDK Client but do
/// not require, inspect, or send either campus account session.
final thuKitLaundryReadProvider = FutureProvider<LaundryReadGateway>((
  ref,
) async {
  final client = await ref.watch(thuKitClientProvider.future);
  return ClientLaundryRead(client);
});

final residenceDirectoryProvider =
    FutureProvider.autoDispose<ResidenceDirectory>((ref) async {
      final gateway = await ref.watch(thuKitLaundryReadProvider.future);
      return loadResidenceDirectory(gateway);
    });

final preferredLaundryRoomsProvider =
    FutureProvider.autoDispose<sdk.LaundryRoomsReport?>((ref) async {
      ref.keepAlive();
      final bus = ServiceDataSyncBus.instance;
      var seenRevision = bus.revisionOf('laundry');
      var seenResetGeneration = bus.resetGeneration;
      void onSync() {
        final currentRevision = bus.revisionOf('laundry');
        final currentResetGen = bus.resetGeneration;
        if (currentResetGen != seenResetGeneration) {
          seenRevision = currentRevision;
          seenResetGeneration = currentResetGen;
          ref.invalidateSelf();
          return;
        }
        if (currentRevision != seenRevision) {
          seenRevision = currentRevision;
          if (currentRevision == _selfNotifiedLaundryRevision) {
            return;
          }
          ref.invalidateSelf();
        }
      }

      bus.addListener(onSync);
      ref.onDispose(() => bus.removeListener(onSync));

      final selection = await ref.watch(
        residencePreferencesProvider.selectAsync(
          (preferences) => (
            preferences.laundryBuilding?.provider,
            preferences.laundryBuilding?.buildingId,
            preferences.laundryBuilding?.catalogId,
          ),
        ),
      );
      final (provider, buildingId, catalogId) = selection;
      if (!ref.mounted) return null;
      if (provider == null || buildingId == null) return null;
      final gateway = await ref.watch(thuKitLaundryReadProvider.future);
      final refreshFlag = ref.read(_laundryRefreshFlagProvider);
      final forceRefresh = refreshFlag.forceNextRefresh;
      refreshFlag.forceNextRefresh = false;
      return readPreferredLaundry(
        gateway,
        ResidencePreferences(
          laundryBuilding: LaundryBuildingPreference(
            provider: provider,
            buildingId: buildingId,
            buildingName: '',
            catalogId: catalogId,
          ),
        ),
        policy: forceRefresh
            ? sdk.ReadPolicy.refresh
            : sdk.ReadPolicy.preferFreshCache,
      );
    });

Future<({LaundryBuildingPreference location, sdk.LaundryRoomsReport report})?>
peekLaundryForHome(WidgetRef ref) async {
  final preferences =
      ref.read(residencePreferencesProvider).value ??
      await ref.read(residencePreferencesProvider.future);
  if (preferences == null) return null;
  final location = preferences.laundryBuilding;
  if (location == null) return null;
  // ignore: deprecated_member_use
  if (ref.exists(preferredLaundryRoomsProvider)) {
    final inMemory = ref.read(preferredLaundryRoomsProvider).value;
    if (inMemory != null) {
      return (location: location, report: inMemory);
    }
  }
  try {
    final gateway = await ref.read(thuKitLaundryReadProvider.future);
    final report = await readPreferredLaundry(
      gateway,
      preferences,
      policy: sdk.ReadPolicy.cacheOnly,
    );
    return (location: location, report: report);
  } on Object {
    return null;
  }
}

Future<({LaundryBuildingPreference location, sdk.LaundryRoomsReport report})>
loadLaundryForHome(
  WidgetRef ref, {
  sdk.ReadPolicy policy = sdk.ReadPolicy.preferFreshCache,
}) async {
  final preferences = await ref.read(residencePreferencesProvider.future);
  final location = preferences.laundryBuilding;
  if (location == null) throw const LaundryLocationNotConfigured();
  if (policy == sdk.ReadPolicy.refresh) {
    final gateway = await ref.read(thuKitLaundryReadProvider.future);
    final report = await readPreferredLaundry(
      gateway,
      preferences,
      policy: sdk.ReadPolicy.refresh,
    );
    return (location: location, report: report);
  }
  final report = await ref.read(preferredLaundryRoomsProvider.future);
  if (report == null) throw const LaundryLocationNotConfigured();
  return (location: location, report: report);
}

/// Forces a live (`ReadPolicy.refresh`) read for [preferredLaundryRoomsProvider]
/// via a [ProviderContainer] (used by [ServiceGlancePreview]) and notifies
/// [ServiceDataSyncBus] on completion.
Future<sdk.LaundryRoomsReport?> refreshPreferredLaundryRoomsForContainer(
  ProviderContainer container,
) async {
  final refreshFlag = container.read(_laundryRefreshFlagProvider);
  refreshFlag.forceNextRefresh = true;
  try {
    container.invalidate(preferredLaundryRoomsProvider);
    final report = await container.read(preferredLaundryRoomsProvider.future);
    notifyLaundrySyncFromProvider();
    return report;
  } finally {
    refreshFlag.forceNextRefresh = false;
  }
}

/// Forces a live (`ReadPolicy.refresh`) read for [preferredLaundryRoomsProvider]
/// from a [WidgetRef] (used by [LaundryPage]) and notifies [ServiceDataSyncBus]
/// on completion.
Future<sdk.LaundryRoomsReport?> refreshPreferredLaundryRooms(
  WidgetRef ref,
) async {
  final refreshFlag = ref.read(_laundryRefreshFlagProvider);
  refreshFlag.forceNextRefresh = true;
  try {
    ref.invalidate(preferredLaundryRoomsProvider);
    final report = await ref.read(preferredLaundryRoomsProvider.future);
    notifyLaundrySyncFromProvider();
    return report;
  } finally {
    refreshFlag.forceNextRefresh = false;
  }
}
