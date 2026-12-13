import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../data/thudo_settings_store.dart';

import 'widget_snapshot.dart';

/// Persistence abstraction for [ThudoWidgetConfig] (overridable in tests).
abstract interface class ThudoWidgetConfigStore {
  Future<ThudoWidgetConfig> load();

  Future<void> save(ThudoWidgetConfig config);
}

/// Persists [ThudoWidgetConfig] across the 4-layer storage layout:
/// - Cross-device widget preferences under `sync/app/preferences.json` (`'widget'`)
/// - Device-local display/refresh preferences under `local/app/device_prefs.json` (`'widget'`)
///
/// Falls back safely to defaults when `path_provider` is unavailable (e.g. unit
/// tests).
class FileThudoWidgetConfigStore implements ThudoWidgetConfigStore {
  const FileThudoWidgetConfigStore({this.supportDirectoryProvider});

  final Future<Directory> Function()? supportDirectoryProvider;

  static const String sectionKey = 'widget';

  ThudoSettingsFileStore get _appStore =>
      ThudoSettingsFileStore.appPreferences(
        supportDirectoryProvider: supportDirectoryProvider,
      );

  ThudoSettingsFileStore get _deviceStore =>
      ThudoSettingsFileStore.devicePrefs(
        supportDirectoryProvider: supportDirectoryProvider,
      );

  @override
  Future<ThudoWidgetConfig> load() async {
    try {
      final results = await Future.wait<Map<String, dynamic>?>([
        _appStore.readSection(sectionKey),
        _deviceStore.readSection(sectionKey),
      ]);
      final synced = results[0];
      final local = results[1];
      if (synced != null || local != null) {
        return ThudoWidgetConfig.fromJson(<String, dynamic>{
          ...?synced,
          ...?local,
        });
      }
    } on Object {
      // Corrupt or unreadable config file falls back safely to defaults.
    }
    return const ThudoWidgetConfig();
  }

  @override
  Future<void> save(ThudoWidgetConfig config) async {
    try {
      await Future.wait([
        _appStore.writeSection(sectionKey, <String, dynamic>{
          'themeStyle': config.themeStyle,
          'accentPreset': config.accentPreset,
          'hideSensitiveAmounts': config.hideSensitiveAmounts,
          'showCourseLocation': config.showCourseLocation,
          'showTomorrowPreview': config.showTomorrowPreview,
          'showSyncTimestamp': config.showSyncTimestamp,
          'showRefreshButton': config.showRefreshButton,
          'ddlUrgentHours': config.ddlUrgentHours,
          'electricityLowThreshold': config.electricityLowThreshold,
          'campusCardLowThreshold': config.campusCardLowThreshold,
          'campusStatusSlots': List<String>.of(config.campusStatusSlots),
          'quickLaunchTargets': List<String>.of(config.quickLaunchTargets),
        }),
        _deviceStore.writeSection(sectionKey, <String, dynamic>{
          'density': config.density,
          'backgroundOpacity': config.backgroundOpacity,
          'desktopRefreshMinutes': config.desktopRefreshMinutes,
        }),
      ]);
    } on Object {
      // Keep in-memory config responsive even if disk write fails.
    }
  }
}

final thudoWidgetConfigStoreProvider = Provider<ThudoWidgetConfigStore>(
  (ref) => const FileThudoWidgetConfigStore(),
);

final thudoWidgetConfigProvider =
    NotifierProvider<ThudoWidgetConfigController, ThudoWidgetConfig>(
      ThudoWidgetConfigController.new,
    );

/// Reactive controller managing user widget customization preferences.
class ThudoWidgetConfigController extends Notifier<ThudoWidgetConfig> {
  int _mutationVersion = 0;

  @override
  ThudoWidgetConfig build() {
    _mutationVersion = 0;
    final store = ref.watch(thudoWidgetConfigStoreProvider);
    unawaited(_hydrate(store, version: _mutationVersion));
    return const ThudoWidgetConfig();
  }

  Future<void> _hydrate(
    ThudoWidgetConfigStore store, {
    required int version,
  }) async {
    final loaded = await store.load();
    if (!ref.mounted || _mutationVersion != version) return;
    state = loaded;
  }

  Future<void> _commit(ThudoWidgetConfig next) async {
    if (state == next) return;
    _mutationVersion++;
    state = next;
    await ref.read(thudoWidgetConfigStoreProvider).save(next);
  }

  Future<void> setThemeStyle(String value) async {
    if (!ThudoWidgetConfig.allowedThemeStyles.contains(value)) return;
    await _commit(state.copyWith(themeStyle: value));
  }

  Future<void> setAccentPreset(String value) async {
    if (!ThudoWidgetConfig.allowedAccentPresets.contains(value)) return;
    await _commit(state.copyWith(accentPreset: value));
  }

  Future<void> setDensity(String value) async {
    if (!ThudoWidgetConfig.allowedDensities.contains(value)) return;
    await _commit(state.copyWith(density: value));
  }

  Future<void> setBackgroundOpacity(int value) async {
    if (!ThudoWidgetConfig.allowedBackgroundOpacities.contains(value)) return;
    await _commit(state.copyWith(backgroundOpacity: value));
  }

  Future<void> setHideSensitiveAmounts(bool value) async {
    await _commit(state.copyWith(hideSensitiveAmounts: value));
  }

  Future<void> setShowCourseLocation(bool value) async {
    await _commit(state.copyWith(showCourseLocation: value));
  }

  Future<void> setShowTomorrowPreview(bool value) async {
    await _commit(state.copyWith(showTomorrowPreview: value));
  }

  Future<void> setShowSyncTimestamp(bool value) async {
    await _commit(state.copyWith(showSyncTimestamp: value));
  }

  Future<void> setShowRefreshButton(bool value) async {
    await _commit(state.copyWith(showRefreshButton: value));
  }

  Future<void> setDdlUrgentHours(int value) async {
    if (!ThudoWidgetConfig.allowedDdlUrgentHours.contains(value)) return;
    await _commit(state.copyWith(ddlUrgentHours: value));
  }

  Future<void> setElectricityLowThreshold(double value) async {
    if (value < 0) return;
    await _commit(state.copyWith(electricityLowThreshold: value));
  }

  Future<void> setCampusCardLowThreshold(double value) async {
    if (value < 0) return;
    await _commit(state.copyWith(campusCardLowThreshold: value));
  }

  Future<void> setDesktopRefreshMinutes(int value) async {
    if (!ThudoWidgetConfig.allowedDesktopRefreshMinutes.contains(value)) return;
    await _commit(state.copyWith(desktopRefreshMinutes: value));
  }

  /// Toggles [slot] in `campusStatusSlots`, keeping between 2 and 4 items.
  Future<void> toggleCampusStatusSlot(String slot) async {
    if (!ThudoWidgetConfig.allowedCampusStatusSlots.contains(slot)) return;
    final next = List<String>.of(state.campusStatusSlots);
    if (next.contains(slot)) {
      if (next.length <= 2) return;
      next.remove(slot);
    } else {
      if (next.length >= 4) return;
      next.add(slot);
    }
    await _commit(state.copyWith(campusStatusSlots: next));
  }

  /// Toggles [target] in `quickLaunchTargets`, keeping between 1 and 4 items.
  Future<void> toggleQuickLaunchTarget(String target) async {
    if (!ThudoWidgetConfig.allowedQuickLaunchTargets.contains(target)) return;
    final next = List<String>.of(state.quickLaunchTargets);
    if (next.contains(target)) {
      if (next.length <= 1) return;
      next.remove(target);
    } else {
      if (next.length >= 4) return;
      next.add(target);
    }
    await _commit(state.copyWith(quickLaunchTargets: next));
  }

  Future<void> resetToDefaults() async {
    await _commit(const ThudoWidgetConfig());
  }
}
