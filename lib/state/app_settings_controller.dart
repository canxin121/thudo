import 'dart:async';
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';

import '../app.dart' show serviceCatalogRepositoryProvider;
import '../core/refresh_policy.dart';
import '../core/service_data_sync.dart';
import '../core/webview/campus_webview_registry.dart';
import '../data/app_data_reset.dart' show rustApplicationDataDirectoryProvider;
import '../data/app_storage_layout.dart';
import '../data/thudo_settings_store.dart';
import '../data/extra_services_repository.dart';
import '../features/campus_life_extra/campus_life_extra_page.dart'
    show clearCampusLifeExtraPrefsMemoryCache;
import '../features/widgets/thudo_widget_coordinator.dart'
    show activeWidgetCoordinatorOrNull;
import 'package:thukit/core.dart' show ThuKitClient;
import 'package:thukit/registrar_calendar.dart' as thukit_registrar
    show AcademicStage;
import 'overview_controller.dart';
import 'student_capabilities_controller.dart';
import 'thos_controller.dart';
import 'thukit_academic_extra_controller.dart';
import 'thukit_campus_card_controller.dart';
import 'thukit_campus_life_extra_controller.dart';
import 'thukit_classrooms_controller.dart';
import 'thukit_client_provider.dart';
import 'thukit_electricity_controller.dart';
import 'thukit_finance_controller.dart';
import 'thukit_info_portal_controller.dart';
import 'thukit_laundry_controller.dart';
import 'thukit_learn_controller.dart';
import 'thukit_library_controller.dart';
import 'thukit_network_controller.dart';
import 'thukit_news_controller.dart';
import 'thukit_registrar_controller.dart';
import 'thukit_sports_controller.dart';
import 'thukit_thos_controller.dart';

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

  thukit_registrar.AcademicStage toSdk() => switch (this) {
    AcademicStage.undergraduate => thukit_registrar.AcademicStage.undergraduate,
    AcademicStage.graduate => thukit_registrar.AcademicStage.graduate,
  };

  static AcademicStage fromSdk(thukit_registrar.AcademicStage stage) =>
      switch (stage) {
        thukit_registrar.AcademicStage.undergraduate =>
          AcademicStage.undergraduate,
        thukit_registrar.AcademicStage.graduate => AcademicStage.graduate,
        thukit_registrar.AcademicStage.unknown => AcademicStage.undergraduate,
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
    // ignore: deprecated_member_use
    if (ref.container.exists(thuKitClientProvider)) {
      await syncAcademicStageToRuntimeWithRef(ref, stage);
    }
    if (!ref.mounted) return;
    invalidateAcademicStageCaches(ref);
  }

  Future<void> setSelectedSemester(String semester) async {
    final normalized = normalizeSelectedSemester(semester);
    if (state.selectedSemester == normalized) return;
    _mutationVersion++;
    final next = state.copyWith(selectedSemester: normalized);
    state = next;
    await ref.read(appSettingsStoreProvider).save(next);
    // ignore: deprecated_member_use
    if (ref.container.exists(thuKitClientProvider)) {
      await syncSemesterToRuntimeWithRef(ref, normalized);
    }
    if (!ref.mounted) return;
    invalidateSemesterCaches(ref);
  }
}

/// Invalidates in-memory providers whose results depend on academic stage.
void invalidateAcademicStageCaches(Ref ref) {
  ref.invalidate(overviewProvider);
  ref.invalidate(thuKitAcademicExtraGatewayProvider);
  ref.invalidate(thuKitCampusLifeExtraGatewayProvider);
  ref.invalidate(thuKitFinanceGatewayProvider);
  ref.invalidate(graduateIncomeProvider);
  ref.invalidate(graduateIncomeSummaryProvider);
  ref.invalidate(thuKitInfoPortalProvider);
  ref.invalidate(studentIdentityProvider);
  ref.invalidate(apiAvailabilityProvider);
}

/// Invalidates in-memory providers whose results depend on the active semester.
void invalidateSemesterCaches(Ref ref) {
  ref.invalidate(overviewProvider);
  ref.invalidate(thuKitSemesterScheduleProvider);
  ref.invalidate(overviewSemesterScheduleProvider);
  ref.invalidate(thuKitGradesProvider);
  ref.invalidate(thuKitExamsProvider);
  ref.invalidate(thuKitLearnCoursesProvider);
}

/// Syncs [stage] to [gateway] if it is a [ThuKitClient].
Future<void> syncAcademicStageToGateway(
  Object? gateway,
  AcademicStage stage,
) async {
  if (gateway is! ThuKitClient) return;
  try {
    await gateway.setAcademicStage(stage.toSdk());
  } on Object {
    // Keep UI responsive in offline or test environments without Rust bridge.
  }
}

/// Syncs [semester] to [gateway] if it is a [ThuKitClient].
Future<void> syncSemesterToGateway(Object? gateway, String semester) async {
  if (gateway is! ThuKitClient) return;
  final normalized = normalizeSelectedSemester(semester);
  try {
    await gateway.setSemester(normalized);
  } on Object {
    // Keep UI responsive in offline or test environments without Rust bridge.
  }
}

/// Resolves [thuKitClientProvider] via [WidgetRef] and syncs [stage] to SDK.
Future<void> syncAcademicStageToRuntime(
  WidgetRef ref,
  AcademicStage stage,
) async {
  try {
    final client = await ref.read(thuKitClientProvider.future);
    await syncAcademicStageToGateway(client, stage);
  } on Object {
    // Ignore client lookup/sync failures in offline or test environments.
  }
}

/// Resolves [thuKitClientProvider] via [Ref] and syncs [stage] to SDK.
Future<void> syncAcademicStageToRuntimeWithRef(
  Ref ref,
  AcademicStage stage,
) async {
  try {
    final client = await ref.read(thuKitClientProvider.future);
    await syncAcademicStageToGateway(client, stage);
  } on Object {
    // Ignore client lookup/sync failures in offline or test environments.
  }
}

/// Resolves [thuKitClientProvider] via [ProviderContainer] and syncs [stage].
Future<void> syncAcademicStageToRuntimeWithContainer(
  ProviderContainer container,
  AcademicStage stage,
) async {
  try {
    final client = await container.read(thuKitClientProvider.future);
    await syncAcademicStageToGateway(client, stage);
  } on Object {
    // Ignore client lookup/sync failures in offline or test environments.
  }
}

/// Resolves [thuKitClientProvider] via [WidgetRef] and syncs [semester] to SDK.
Future<void> syncSemesterToRuntime(WidgetRef ref, String semester) async {
  try {
    final client = await ref.read(thuKitClientProvider.future);
    await syncSemesterToGateway(client, semester);
  } on Object {
    // Ignore client lookup/sync failures in offline or test environments.
  }
}

/// Resolves [thuKitClientProvider] via [Ref] and syncs [semester] to SDK.
Future<void> syncSemesterToRuntimeWithRef(Ref ref, String semester) async {
  try {
    final client = await ref.read(thuKitClientProvider.future);
    await syncSemesterToGateway(client, semester);
  } on Object {
    // Ignore client lookup/sync failures in offline or test environments.
  }
}

/// Resolves [thuKitClientProvider] via [ProviderContainer] and syncs [semester].
Future<void> syncSemesterToRuntimeWithContainer(
  ProviderContainer container,
  String semester,
) async {
  try {
    final client = await container.read(thuKitClientProvider.future);
    await syncSemesterToGateway(client, semester);
  } on Object {
    // Ignore client lookup/sync failures in offline or test environments.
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

/// Returns `true` iff [name] is a disposable root-level Rust cache file (or
/// its sibling `.lock` file) that is safe to delete without affecting sessions,
/// credentials, cookies, device fingerprint, experience prefs, or personal
/// schedule edits.
bool _isDisposableRustCacheFileName(String name) {
  final base = name.endsWith('.lock')
      ? name.substring(0, name.length - 5)
      : name;
  if (base.startsWith('cache-') &&
      (base.endsWith('.json') || name.endsWith('.lock'))) {
    return true;
  }
  if (base.startsWith('thudo-overview-') &&
      (base.endsWith('.json') || name.endsWith('.lock'))) {
    return true;
  }
  if (base.endsWith('-semester-schedule.json') ||
      (name.endsWith('.lock') && base.endsWith('-semester-schedule'))) {
    return true;
  }
  return false;
}

Future<void> _clearDisposableRustCaches(Directory rustDir) async {
  try {
    final rootType = FileSystemEntity.typeSync(
      rustDir.path,
      followLinks: false,
    );
    if (rootType != FileSystemEntityType.directory) {
      return;
    }
    for (final entity in rustDir.listSync(followLinks: false)) {
      if (entity is Link) continue;
      final name = entity.uri.pathSegments
          .where((segment) => segment.isNotEmpty)
          .lastOrNull;
      if (name == null || name.isEmpty) continue;

      if (entity is Directory) {
        if (name == 'cache' || name == 'service_cache') {
          try {
            entity.deleteSync(recursive: true);
          } on Object {
            // Ignore partial filesystem errors for disposable cache folders.
          }
        }
        continue;
      }

      if (entity is File && _isDisposableRustCacheFileName(name)) {
        try {
          entity.deleteSync();
        } on Object {
          // Ignore partial filesystem errors for disposable cache files.
        }
      }
    }
  } on Object {
    // Ignore unreadable or missing Rust application data directory.
  }
}

/// Clears Rust extra-service cache, safe on-disk service cache files (both
/// Flutter `<supportDir>/cache` and disposable Rust cache files), widget cached
/// campus snapshots, and in-memory Riverpod/Rust caches without touching user
/// settings, custom todos, residence preferences, personal schedule edits, or
/// saved credentials/sessions.
Future<void> clearLocalCampusCaches(WidgetRef ref) async {
  ProviderContainer? container;
  try {
    container = ProviderScope.containerOf(ref.context, listen: false);
  } on Object {
    container = null;
  }

  // a) Clear extra service cache.
  try {
    await ref.read(extraServiceCacheClearerProvider)();
  } on Object {
    // Allow clearing local disk/in-memory caches even if native bridge is
    // unavailable (for example in widget tests without Rust dynamic library).
  }

  // b) Delete Flutter `<supportDir>/cache` entries.
  Directory? supportDir;
  try {
    supportDir = await ref.read(appSupportDirectoryProvider)();
  } on Object {
    supportDir = null;
  }
  if (supportDir != null) {
    final cacheDir = AppStorageLayout(supportDir).cacheDir;
    try {
      if (await cacheDir.exists()) {
        await for (final entity in cacheDir.list(followLinks: false)) {
          try {
            await entity.delete(recursive: true);
          } on Object {
            // Ignore partial filesystem errors for non-critical cache files.
          }
        }
      }
    } on Object {
      // Ignore partial filesystem errors for non-critical cache files.
    }
  }

  // c) Safely delete ONLY disposable Rust cache files/subdirectories while
  // strictly preserving session, credential, cookie, fingerprint, experience,
  // personal schedule, schedule edits, and sync data.
  Directory? rustDir;
  try {
    rustDir = await ref.read(rustApplicationDataDirectoryProvider)();
  } on Object {
    rustDir = null;
  }
  if (rustDir != null) {
    await _clearDisposableRustCaches(rustDir);
  }

  // d) Clear in-memory Dart caches and refresh policy backoff/observation state.
  CampusWebViewRegistry.clearCanonicalUrlCache();
  clearCampusLifeExtraPrefsMemoryCache();
  ServiceRefreshCoordinator.instance.resetAll();

  // e) Wipe cached campus widget snapshots while keeping signed-in state/config.
  if (container != null) {
    try {
      final coordinator = activeWidgetCoordinatorOrNull(container);
      if (coordinator != null) {
        await coordinator.clearCachedCampusData();
      }
    } on Object {
      // Best-effort widget cache wipe must never block cache clearing.
    }
  }

  // f) Invalidate Rust runtime, SDK client, and service Riverpod providers so
  // all in-memory caches are dropped while keeping auth/preferences intact.
  ref.invalidate(thuKitClientProvider);
  ref.invalidate(overviewProvider);
  ref.invalidate(overviewSemesterScheduleProvider);
  ref.invalidate(serviceCatalogRepositoryProvider);
  ref.invalidate(thosPendingProvider);
  ref.invalidate(thosServicesProvider);
  ref.invalidate(thosCompletedProvider);
  ref.invalidate(thosDraftsProvider);
  ref.invalidate(thosUnreadProvider);
  ref.invalidate(thosPhasesProvider);
  ref.invalidate(thuKitLaundryReadProvider);
  ref.invalidate(residenceDirectoryProvider);
  ref.invalidate(preferredLaundryRoomsProvider);
  ref.invalidate(thuKitAcademicExtraGatewayProvider);
  ref.invalidate(thuKitFinanceGatewayProvider);
  ref.invalidate(thuKitBankExtendedGatewayProvider);
  ref.invalidate(thuKitSportsGatewayProvider);
  ref.invalidate(thuKitSportsV2GatewayProvider);
  ref.invalidate(thuKitCampusLifeExtraGatewayProvider);
  ref.invalidate(thuKitCampusCardReadProvider);
  ref.invalidate(thuKitCampusCardAccountProvider);
  ref.invalidate(thuKitClassroomsReadProvider);
  ref.invalidate(thuKitClassroomBuildingsProvider);
  ref.invalidate(thuKitElectricityReadProvider);
  ref.invalidate(thuKitInfoPortalProvider);
  ref.invalidate(thuKitLearnReadProvider);
  ref.invalidate(thuKitLearnCoursesProvider);
  ref.invalidate(thuKitLibraryReadProvider);
  ref.invalidate(thuKitLibraryDirectoryProvider);
  ref.invalidate(thuKitNetworkGatewayProvider);
  ref.invalidate(thuKitNetworkProfilesProvider);
  ref.invalidate(thuKitNewsReadProvider);
  ref.invalidate(thuKitNewsFeedProvider);
  ref.invalidate(thuKitRegistrarReadProvider);
  ref.invalidate(thuKitExamCourseGatewayProvider);
  ref.invalidate(thuKitGradesProvider);
  ref.invalidate(thuKitSemesterScheduleProvider);
  ref.invalidate(thuKitExamsProvider);
  ref.invalidate(thuKitLearnTermsProvider);
  ref.invalidate(thuKitServiceHallReadProvider);
  ref.invalidate(thuKitThosPendingProvider);
  ref.invalidate(thuKitThosServicesProvider);

  // g) Reset the sync bus LAST so mounted ServiceGlancePreview cards re-peek
  // empty cache and clear any stale UI.
  ServiceDataSyncBus.instance.reset();
}
