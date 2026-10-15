import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tsinghua_kit/laundry.dart' as sdk;

import '../data/laundry_read.dart';
import '../data/residence_preferences.dart';
import '../data/residence_catalog.dart';
import 'residence_preferences_controller.dart';
import 'tsinghua_kit_client_provider.dart';

/// Account-independent laundry reads use the same app-owned SDK Client but do
/// not require, inspect, or send either campus account session.
final tsinghuaKitLaundryReadProvider = FutureProvider<LaundryReadGateway>((
  ref,
) async {
  final client = await ref.watch(tsinghuaKitClientProvider.future);
  return ClientLaundryRead(client);
});

final residenceDirectoryProvider =
    FutureProvider.autoDispose<ResidenceDirectory>((ref) async {
      final gateway = await ref.watch(tsinghuaKitLaundryReadProvider.future);
      return loadResidenceDirectory(gateway);
    });

final preferredLaundryRoomsProvider =
    FutureProvider.autoDispose<sdk.LaundryRoomsReport?>((ref) async {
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
      final gateway = await ref.watch(tsinghuaKitLaundryReadProvider.future);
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

Future<({LaundryBuildingPreference location, sdk.LaundryRoomsReport report})>
loadLaundryForHome(WidgetRef ref) async {
  final preferences = await ref.read(residencePreferencesProvider.future);
  final location = preferences.laundryBuilding;
  if (location == null) throw const LaundryLocationNotConfigured();
  final gateway = await ref.read(tsinghuaKitLaundryReadProvider.future);
  final report = await readPreferredLaundry(gateway, preferences);
  return (location: location, report: report);
}
