import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';

import 'widget_snapshot.dart';

/// Persistence abstraction for [ThudoWidgetConfig] (overridable in tests).
abstract interface class ThudoWidgetConfigStore {
  Future<ThudoWidgetConfig> load();

  Future<void> save(ThudoWidgetConfig config);
}

/// Persists [ThudoWidgetConfig] as JSON at
/// `<ApplicationSupportDirectory>/thudo_widget_config.json`, falling back
/// safely to defaults when `path_provider` is unavailable (e.g. unit tests).
class FileThudoWidgetConfigStore implements ThudoWidgetConfigStore {
  const FileThudoWidgetConfigStore({this.supportDirectoryProvider});

  final Future<Directory> Function()? supportDirectoryProvider;

  static const String fileName = 'thudo_widget_config.json';

  Future<File?> _resolveFile() async {
    try {
      final dir =
          await (supportDirectoryProvider ?? getApplicationSupportDirectory)();
      return File('${dir.path}${Platform.pathSeparator}$fileName');
    } on Object {
      // Non-fatal in unit/widget tests without path_provider registered.
      return null;
    }
  }

  @override
  Future<ThudoWidgetConfig> load() async {
    final file = await _resolveFile();
    if (file == null || !await file.exists()) {
      return const ThudoWidgetConfig();
    }
    try {
      final raw = await file.readAsString();
      final decoded = jsonDecode(raw);
      if (decoded is Map) {
        final map = Map<String, dynamic>.from(decoded);
        final payload = map['data'];
        if (payload is Map) {
          return ThudoWidgetConfig.fromJson(Map<String, dynamic>.from(payload));
        }
        return ThudoWidgetConfig.fromJson(map);
      }
    } on Object {
      // Corrupt or unreadable config file falls back safely to defaults.
    }
    return const ThudoWidgetConfig();
  }

  @override
  Future<void> save(ThudoWidgetConfig config) async {
    final file = await _resolveFile();
    if (file == null) return;
    try {
      await file.parent.create(recursive: true);
      final tmp = File('${file.path}.tmp');
      await tmp.writeAsString(jsonEncode(config.toJson()), flush: true);
      if (await file.exists()) {
        await file.delete();
      }
      await tmp.rename(file.path);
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
