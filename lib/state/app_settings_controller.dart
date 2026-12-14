import 'dart:async';
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';

import '../data/app_storage_layout.dart';
import '../data/service_glance_cache.dart';
import '../data/campus_runtime.dart';
import '../data/thudo_settings_store.dart';
import '../data/thukit_extra_services.dart';
import '../src/rust/protocol.dart' as protocol_api;
import 'campus_auth_controller.dart';
import 'overview_controller.dart';
import 'thos_controller.dart';
import 'thukit_academic_extra_controller.dart';
import 'thukit_campus_life_extra_controller.dart';
import 'thukit_finance_controller.dart';
import 'thukit_sports_controller.dart';

/// Academic stage selection persisted for account/settings switching.
enum AcademicStage {
  undergraduate,
  graduate;

  String get storageValue => switch (this) {
    AcademicStage.undergraduate => 'undergraduate',
    AcademicStage.graduate => 'graduate',
  };

  String get label => switch (this) {
    AcademicStage.undergraduate => '本科生',
    AcademicStage.graduate => '研究生',
  };

  bool get isGraduate => this == AcademicStage.graduate;

  static AcademicStage fromGraduateFlag(bool isGraduate) =>
      isGraduate ? AcademicStage.graduate : AcademicStage.undergraduate;

  protocol_api.AcademicStage toProtocol() => switch (this) {
    AcademicStage.undergraduate => protocol_api.AcademicStage.undergraduate,
    AcademicStage.graduate => protocol_api.AcademicStage.graduate,
  };

  static AcademicStage fromProtocol(protocol_api.AcademicStage stage) =>
      switch (stage) {
        protocol_api.AcademicStage.undergraduate => AcademicStage.undergraduate,
        protocol_api.AcademicStage.graduate => AcademicStage.graduate,
      };

  static AcademicStage? fromStorage(Object? raw) {
    if (raw is! String) return null;
    return switch (raw.trim().toLowerCase()) {
      'undergraduate' => AcademicStage.undergraduate,
      'graduate' => AcademicStage.graduate,
      _ => null,
    };
  }
}

/// Default sentinel semester value meaning "let Rust auto-detect current term".
const defaultSelectedSemester = 'auto';

String normalizeSelectedSemester(String? raw) {
  final trimmed = raw?.trim();
  if (trimmed == null || trimmed.isEmpty) {
    return defaultSelectedSemester;
  }
  return trimmed;
}

class AppSettingsState {
  const AppSettingsState({
    this.themeMode = ThemeMode.system,
    this.academicStage,
    this.selectedSemester = defaultSelectedSemester,
  });

  final ThemeMode themeMode;

  /// Explicitly chosen academic stage. `null` means no manual override yet
  /// (infer from `CampusAuthController.inferAcademicStage` when available).
  final AcademicStage? academicStage;

  /// Active semester identifier (or `'auto'` for automatic detection).
  final String selectedSemester;

  AppSettingsState copyWith({
    ThemeMode? themeMode,
    AcademicStage? academicStage,
    bool clearAcademicStage = false,
    String? selectedSemester,
  }) {
    return AppSettingsState(
      themeMode: themeMode ?? this.themeMode,
      academicStage: clearAcademicStage
          ? null
          : (academicStage ?? this.academicStage),
      selectedSemester: selectedSemester != null
          ? normalizeSelectedSemester(selectedSemester)
          : this.selectedSemester,
    );
  }

  Map<String, Object?> toJson() => <String, Object?>{
    'themeMode': themeMode.name,
    if (academicStage != null) 'academicStage': academicStage!.storageValue,
    'selectedSemester': selectedSemester,
  };

  factory AppSettingsState.fromJson(Map<String, Object?> json) {
    final rawTheme = json['themeMode'];
    final themeMode = switch (rawTheme) {
      'light' => ThemeMode.light,
      'dark' => ThemeMode.dark,
      _ => ThemeMode.system,
    };
    final rawSemester = json['selectedSemester'];
    return AppSettingsState(
      themeMode: themeMode,
      academicStage: AcademicStage.fromStorage(json['academicStage']),
      selectedSemester: normalizeSelectedSemester(
        rawSemester is String ? rawSemester : null,
      ),
    );
  }

  @override
  bool operator ==(Object other) =>
      other is AppSettingsState &&
      other.themeMode == themeMode &&
      other.academicStage == academicStage &&
      other.selectedSemester == selectedSemester;

  @override
  int get hashCode => Object.hash(themeMode, academicStage, selectedSemester);
}

abstract interface class AppSettingsStore {
  Future<AppSettingsState> load();

  Future<void> save(AppSettingsState settings);
}

class FileAppSettingsStore implements AppSettingsStore {
  const FileAppSettingsStore({this.supportDirectoryProvider});

  final Future<Directory> Function()? supportDirectoryProvider;

  static const String academicSectionKey = 'academic';
  static const String appearanceSectionKey = 'appearance';

  ThudoSettingsFileStore get _campusStore =>
      ThudoSettingsFileStore.campusPreferences(
        supportDirectoryProvider: supportDirectoryProvider,
      );

  ThudoSettingsFileStore get _appStore =>
      ThudoSettingsFileStore.appPreferences(
        supportDirectoryProvider: supportDirectoryProvider,
      );

  @override
  Future<AppSettingsState> load() async {
    try {
      final results = await Future.wait<Map<String, dynamic>?>([
        _campusStore.readSection(academicSectionKey),
        _appStore.readSection(appearanceSectionKey),
      ]);
      final academic = results[0];
      final appearance = results[1];
      if (academic != null || appearance != null) {
        return AppSettingsState.fromJson(<String, Object?>{
          if (appearance != null && appearance.containsKey('themeMode'))
            'themeMode': appearance['themeMode'],
          if (academic != null && academic.containsKey('academicStage'))
            'academicStage': academic['academicStage'],
          if (academic != null && academic.containsKey('selectedSemester'))
            'selectedSemester': academic['selectedSemester'],
        });
      }
    } on Object {
      // Corrupt or unreadable settings file falls back safely to defaults.
    }
    return const AppSettingsState();
  }

  @override
  Future<void> save(AppSettingsState settings) async {
    try {
      await Future.wait([
        _campusStore.writeSection(academicSectionKey, <String, dynamic>{
          if (settings.academicStage != null)
            'academicStage': settings.academicStage!.storageValue,
          'selectedSemester': settings.selectedSemester,
        }),
        _appStore.writeSection(appearanceSectionKey, <String, dynamic>{
          'themeMode': settings.themeMode.name,
        }),
      ]);
    } on Object {
      // Keep in-memory settings responsive even if disk write fails.
    }
  }
}

final appSettingsStoreProvider = Provider<AppSettingsStore>(
  (ref) => const FileAppSettingsStore(),
);

final appSettingsProvider =
    NotifierProvider<AppSettingsController, AppSettingsState>(
      AppSettingsController.new,
    );

class AppSettingsController extends Notifier<AppSettingsState> {
  int _mutationVersion = 0;

  @override
  AppSettingsState build() {
    _mutationVersion = 0;
    final store = ref.watch(appSettingsStoreProvider);
    unawaited(_hydrate(store, version: _mutationVersion));
    return const AppSettingsState();
  }

  Future<void> _hydrate(AppSettingsStore store, {required int version}) async {
    final loaded = await store.load();
    if (!ref.mounted || _mutationVersion != version) return;
    state = loaded;
  }

  /// Explicitly reloads settings from the configured [AppSettingsStore].
  Future<void> reload() async {
    final version = ++_mutationVersion;
    final store = ref.read(appSettingsStoreProvider);
    final loaded = await store.load();
    if (!ref.mounted || _mutationVersion != version) return;
    state = loaded;
  }

  Future<void> setThemeMode(ThemeMode mode) async {
    if (state.themeMode == mode) return;
    _mutationVersion++;
    final next = state.copyWith(themeMode: mode);
    state = next;
    await ref.read(appSettingsStoreProvider).save(next);
  }

  Future<void> setAcademicStage(AcademicStage stage) async {
    if (state.academicStage == stage) return;
    _mutationVersion++;
    final next = state.copyWith(academicStage: stage);
    state = next;
    await ref.read(appSettingsStoreProvider).save(next);
    invalidateAcademicStageCaches(ref);
  }

  Future<void> setSelectedSemester(String semester) async {
    final normalized = normalizeSelectedSemester(semester);
    if (state.selectedSemester == normalized) return;
    _mutationVersion++;
    final next = state.copyWith(selectedSemester: normalized);
    state = next;
    await ref.read(appSettingsStoreProvider).save(next);
    invalidateSemesterCaches(ref);
  }
}

/// Invalidates in-memory providers whose results depend on academic stage.
void invalidateAcademicStageCaches(Ref ref) {
  ref.invalidate(overviewProvider);
  ref.invalidate(thuKitAcademicExtraGatewayProvider);
  ref.invalidate(thuKitCampusLifeExtraGatewayProvider);
}

/// Invalidates in-memory providers whose results depend on the active semester.
void invalidateSemesterCaches(Ref ref) {
  ref.invalidate(overviewProvider);
}

/// Syncs [stage] to [gateway] if it implements [P3CampusRuntimeGateway].
Future<void> syncAcademicStageToGateway(
  Object? gateway,
  AcademicStage stage,
) async {
  if (gateway is! P3CampusRuntimeGateway) return;
  try {
    await gateway.setAcademicStage(stage: stage.toProtocol());
  } on Object {
    // Keep UI responsive in offline or test environments without Rust bridge.
  }
}

/// Syncs [semester] to [gateway] if it implements [P3CampusRuntimeGateway].
Future<void> syncSemesterToGateway(Object? gateway, String semester) async {
  if (gateway is! P3CampusRuntimeGateway) return;
  final normalized = normalizeSelectedSemester(semester);
  try {
    await gateway.setSemester(semester: normalized);
  } on Object {
    // Keep UI responsive in offline or test environments without Rust bridge.
  }
}

/// Resolves [campusRuntimeProvider] via [WidgetRef] and syncs [stage] to Rust.
Future<void> syncAcademicStageToRuntime(
  WidgetRef ref,
  AcademicStage stage,
) async {
  try {
    final gateway = await ref.read(campusRuntimeProvider.future);
    await syncAcademicStageToGateway(gateway, stage);
  } on Object {
    // Ignore runtime lookup/sync failures in offline or test environments.
  }
}

/// Resolves [campusRuntimeProvider] via [Ref] and syncs [stage] to Rust.
Future<void> syncAcademicStageToRuntimeWithRef(
  Ref ref,
  AcademicStage stage,
) async {
  try {
    final gateway = await ref.read(campusRuntimeProvider.future);
    await syncAcademicStageToGateway(gateway, stage);
  } on Object {
    // Ignore runtime lookup/sync failures in offline or test environments.
  }
}

/// Resolves [campusRuntimeProvider] via [ProviderContainer] and syncs [stage].
Future<void> syncAcademicStageToRuntimeWithContainer(
  ProviderContainer container,
  AcademicStage stage,
) async {
  try {
    final gateway = await container.read(campusRuntimeProvider.future);
    await syncAcademicStageToGateway(gateway, stage);
  } on Object {
    // Ignore runtime lookup/sync failures in offline or test environments.
  }
}

/// Resolves [campusRuntimeProvider] via [WidgetRef] and syncs [semester] to Rust.
Future<void> syncSemesterToRuntime(WidgetRef ref, String semester) async {
  try {
    final gateway = await ref.read(campusRuntimeProvider.future);
    await syncSemesterToGateway(gateway, semester);
  } on Object {
    // Ignore runtime lookup/sync failures in offline or test environments.
  }
}

/// Resolves [campusRuntimeProvider] via [Ref] and syncs [semester] to Rust.
Future<void> syncSemesterToRuntimeWithRef(Ref ref, String semester) async {
  try {
    final gateway = await ref.read(campusRuntimeProvider.future);
    await syncSemesterToGateway(gateway, semester);
  } on Object {
    // Ignore runtime lookup/sync failures in offline or test environments.
  }
}

/// Resolves [campusRuntimeProvider] via [ProviderContainer] and syncs [semester].
Future<void> syncSemesterToRuntimeWithContainer(
  ProviderContainer container,
  String semester,
) async {
  try {
    final gateway = await container.read(campusRuntimeProvider.future);
    await syncSemesterToGateway(gateway, semester);
  } on Object {
    // Ignore runtime lookup/sync failures in offline or test environments.
  }
}

typedef ExtraServiceCacheClearer = Future<void> Function();

final extraServiceCacheClearerProvider = Provider<ExtraServiceCacheClearer>(
  (ref) => () => const ThukitExtraServicesRepository().clearCache(),
);

final appSupportDirectoryProvider = Provider<Future<Directory?> Function()>(
  (ref) => () async {
    try {
      return await getApplicationSupportDirectory();
    } on Object {
      return null;
    }
  },
);

/// Clears Rust extra-service cache, safe on-disk service cache files, and
/// in-memory Riverpod service caches without touching user settings, custom
/// todos, residence preferences, or saved credentials.
Future<void> clearLocalCampusCaches(WidgetRef ref) async {
  ServiceGlanceCacheStore.instance.clearMemory();
  try {
    await ref.read(extraServiceCacheClearerProvider)();
  } on Object {
    // Allow clearing local disk/in-memory caches even if native bridge is
    // unavailable (for example in widget tests without Rust dynamic library).
  }

  final supportDir = await ref.read(appSupportDirectoryProvider)();
  if (supportDir != null) {
    final cacheDir = AppStorageLayout(supportDir).cacheDir;
    try {
      if (await cacheDir.exists()) {
        await for (final entity in cacheDir.list(followLinks: false)) {
          await entity.delete(recursive: true);
        }
      }
    } on Object {
      // Ignore partial filesystem errors for non-critical cache files.
    }
  }

  ref.invalidate(overviewProvider);
  ref.invalidate(thosPendingProvider);
  ref.invalidate(thuKitAcademicExtraGatewayProvider);
  ref.invalidate(thuKitFinanceGatewayProvider);
  ref.invalidate(thuKitSportsGatewayProvider);
  ref.invalidate(thuKitCampusLifeExtraGatewayProvider);
}
