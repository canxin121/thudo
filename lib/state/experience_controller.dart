import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:thukit/experience.dart';

import '../data/experience_preferences.dart';
import 'campus_auth_controller.dart';
import 'thukit_client_provider.dart';

final experiencePreferencesProvider =
    AsyncNotifierProvider<ExperienceController, DashboardPreferences>(
      ExperienceController.new,
      retry: (_, _) => null,
    );

class ExperienceController extends AsyncNotifier<DashboardPreferences> {
  int _generation = 0;

  @override
  Future<DashboardPreferences> build() async {
    _generation++;
    ref.onDispose(() => _generation++);
    ref.watch(
      campusAuthProvider.select(
        (state) => (state.value?.username, state.value?.phase),
      ),
    );
    final client = await ref.watch(thuKitClientProvider.future);
    final loaded = await client.experience.loadPreferences();
    return _dashboardPreferencesFromSdk(loaded);
  }

  Future<void> save(DashboardPreferences preferences) async {
    final generation = _generation;
    final client = await ref.read(thuKitClientProvider.future);
    ExperiencePreferences? existing;
    try {
      existing = await client.experience.loadPreferences();
    } on Object {
      existing = null;
    }
    final saved = await client.experience.savePreferences(
      ExperiencePreferences(
        compact: preferences.compact,
        autoRefresh: preferences.autoRefresh,
        preload: preferences.preload,
        sectionOrder: preferences.sectionOrder,
        hiddenSections: preferences.hiddenSections,
        pinnedServices: preferences.pinnedServices,
        dormitory: existing?.dormitory,
        laundryBuilding: existing?.laundryBuilding,
      ),
    );
    if (ref.mounted && generation == _generation) {
      state = AsyncData(_dashboardPreferencesFromSdk(saved));
    }
  }
}

DashboardPreferences _dashboardPreferencesFromSdk(
  ExperiencePreferences value,
) => DashboardPreferences(
  compact: value.compact,
  autoRefresh: value.autoRefresh,
  preload: value.preload,
  sectionOrder: value.sectionOrder,
  hiddenSections: value.hiddenSections,
  pinnedServices: value.pinnedServices,
);
