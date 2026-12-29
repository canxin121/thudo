import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:thukit/experience.dart';

import '../data/experience_preferences.dart';
import '../data/thukit_failure.dart';
import 'campus_auth_controller.dart';
import 'thukit_client_provider.dart';

final experiencePreferencesProvider =
    AsyncNotifierProvider<ExperienceController, DashboardPreferences>(
      ExperienceController.new,
      retry: (_, _) => null,
    );

class ExperienceController extends AsyncNotifier<DashboardPreferences> {
  int _generation = 0;
  ExperiencePreferences? _lastLoaded;

  @override
  Future<DashboardPreferences> build() async {
    _generation++;
    _lastLoaded = null;
    ref.onDispose(() {
      _generation++;
      _lastLoaded = null;
    });
    final auth = ref.watch(
      campusAuthProvider.select(
        (state) => (state.value?.username, state.value?.phase),
      ),
    );
    final username = auth.$1;
    final phase = auth.$2;
    if (username == null || phase == CampusAuthPhase.signedOut) {
      return const DashboardPreferences();
    }
    final generation = _generation;
    final client = await ref.watch(thuKitClientProvider.future);
    final loaded = await ThuKitFailure.guard(
      () => client.experience.loadPreferences(),
    );
    if (generation == _generation) {
      _lastLoaded = loaded;
    }
    return _dashboardPreferencesFromSdk(loaded);
  }

  Future<void> save(DashboardPreferences preferences) async {
    final generation = _generation;
    final client = await ref.read(thuKitClientProvider.future);
    ExperiencePreferences existing;
    try {
      existing = await ThuKitFailure.guard(
        () => client.experience.loadPreferences(),
      );
      if (generation == _generation) {
        _lastLoaded = existing;
      }
    } on Object {
      final cached = _lastLoaded;
      if (cached == null) {
        rethrow;
      }
      existing = cached;
    }
    final saved = await ThuKitFailure.guard(
      () => client.experience.savePreferences(
        ExperiencePreferences(
          compact: preferences.compact,
          autoRefresh: preferences.autoRefresh,
          preload: preferences.preload,
          sectionOrder: preferences.sectionOrder,
          hiddenSections: preferences.hiddenSections,
          pinnedServices: preferences.pinnedServices,
          dormitory: existing.dormitory,
          laundryBuilding: existing.laundryBuilding,
        ),
      ),
    );
    if (ref.mounted && generation == _generation) {
      _lastLoaded = saved;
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
