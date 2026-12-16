import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:thukit/laundry.dart' as sdk;

import '../core/service_data_sync.dart';
import '../data/laundry_read.dart';
import '../data/residence_preferences.dart';
import '../data/residence_catalog.dart';
import 'residence_preferences_controller.dart';
import 'thukit_client_provider.dart';

int _selfNotifiedLaundryRevision = -1;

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
      );
    });

({LaundryBuildingPreference location, sdk.LaundryRoomsReport report})?
peekLaundryForHome(WidgetRef ref) {
  final location =
      ref.read(residencePreferencesProvider).value?.laundryBuilding;
  final report = ref.read(preferredLaundryRoomsProvider).value;
  if (location == null || report == null) return null;
  return (location: location, report: report);
}

Future<({LaundryBuildingPreference location, sdk.LaundryRoomsReport report})>
loadLaundryForHome(WidgetRef ref) async {
  final preferences = await ref.read(residencePreferencesProvider.future);
  final location = preferences.laundryBuilding;
  if (location == null) throw const LaundryLocationNotConfigured();
  final report = await ref.read(preferredLaundryRoomsProvider.future);
  if (report == null) throw const LaundryLocationNotConfigured();
  return (location: location, report: report);
}
