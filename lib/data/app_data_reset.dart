import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';

import '../features/campus_life_extra/campus_life_extra_page.dart'
    show clearCampusLifeExtraPrefsMemoryCache;
import '../features/overview/widgets/campus_todos.dart'
    show customTodosProvider;
import '../features/update/update_controller.dart'
    show appUpdateControllerProvider;
import '../features/widgets/thudo_widget_config_controller.dart'
    show thudoWidgetConfigProvider;
import '../features/widgets/thudo_widget_coordinator.dart'
    show thudoWidgetCoordinatorProvider, thudoWidgetSyncServiceProvider;
import '../features/widgets/widget_snapshot.dart' show ThudoWidgetConfig;
import '../state/app_settings_controller.dart';
import '../state/campus_account_sessions.dart';
import '../state/campus_auth_controller.dart';
import '../state/experience_controller.dart';
import '../state/overview_controller.dart';
import '../state/residence_preferences_controller.dart';
import '../state/student_capabilities_controller.dart';
import '../state/thos_controller.dart';
import '../state/thukit_academic_extra_controller.dart';
import '../state/thukit_campus_life_extra_controller.dart';
import '../state/thukit_client_provider.dart';
import '../state/thukit_finance_controller.dart';
import '../state/thukit_info_portal_controller.dart';
import '../state/thukit_laundry_controller.dart';
import '../state/thukit_registrar_controller.dart';
import '../state/thukit_sports_controller.dart';
import '../core/logging/app_log_service.dart';
import '../core/refresh_policy.dart';
import '../core/service_data_sync.dart';
import '../core/webview/campus_webview_registry.dart';
import 'app_storage_layout.dart';
import 'thukit_workspace_adapter.dart';

/// Resolves the private Rust application-data directory (overridable in tests
/// so offline tests never touch host storage).
final rustApplicationDataDirectoryProvider =
    Provider<Future<Directory?> Function()>(
      (ref) => () async => AppStorageLayout.resolveRustApplicationDataDir(),
    );

/// Resolves the OS temporary directory used by update downloads (overridable
/// in tests).
final appTempDirectoryProvider = Provider<Future<Directory?> Function()>(
  (ref) => () async {
    if (kIsWeb) return null;
    try {
      return await getTemporaryDirectory();
    } on Object {
      return null;
    }
  },
);

/// Outcome of a full local app data reset & recovery operation.
///
/// Intentionally contains only non-sensitive counts and category labels; never
/// exposes file paths, usernames, cookies, tokens, or credential records.
@immutable
class AppDataResetReport {
  const AppDataResetReport({
    required this.clearedDirectoriesCount,
    required this.deletedEntriesCount,
    required this.widgetStorageCleared,
    this.failedTargets = const <String>[],
  });

  final int clearedDirectoriesCount;
  final int deletedEntriesCount;
  final bool widgetStorageCleared;
  final List<String> failedTargets;

  bool get isComplete => failedTargets.isEmpty;

  String get summaryMessage {
    if (isComplete) {
      return '已清除全部本地数据并重新初始化，现在可以重新登录。';
    }
    return '已重置应用状态，但以下目录未完全清理（${failedTargets.join('、')}），请检查应用数据目录权限后重试。';
  }
}

/// Clears all local THUdo application data across Flutter 4-layer storage
/// (`sync/`, `local/`, `vault/`, `cache/`, and legacy files), Rust private
/// runtime storage (sessions, credentials vault, device fingerprint, cache),
/// update temporary files, and shared widget storage, then re-initializes all
/// in-memory Riverpod providers so the app recovers to a clean login state.
///
/// Never performs network requests, never reads or logs credential contents,
/// and never deletes user-exported files in Documents.
Future<AppDataResetReport> resetAllLocalAppData(
  WidgetRef ref, {
  void Function()? onAfterInvalidate,
}) async {
  ServiceDataSyncBus.instance.reset();
  // 1. Clear native/Dart in-memory caches before disposing the active SDK
  // client so extra-service cache clearing never touches a disposed handle.
  try {
    await ref.read(extraServiceCacheClearerProvider)();
  } on Object {
    // Allow recovery even when the native bridge is unavailable.
  }
  clearCampusLifeExtraPrefsMemoryCache();
  CampusWebViewRegistry.clearCanonicalUrlCache();
  ServiceRefreshCoordinator.instance.resetAll();

  // 2. Quiesce any currently live SDK client handle without issuing HTTP
  // requests so files/locks are released before wiping disk storage.
  final activeSdkClient = ref.read(thuKitClientProvider).value;
  if (activeSdkClient != null) {
    try {
      activeSdkClient.dispose();
    } on Object {
      // Ignore client disposal errors during recovery.
    }
  }

  // 3. Scrub shared widget storage (App Group / SharedPreferences).
  var widgetCleared = false;
  try {
    widgetCleared = await ref
        .read(thudoWidgetSyncServiceProvider)
        .clearForSignedOut(config: const ThudoWidgetConfig());
  } on Object {
    widgetCleared = false;
  }

  // 3.5 Suspend and close active log file handles so disk deletion never fails,
  // and always resume the file sink once directory cleanup finishes so
  // `local/app/logs/thudo.current.log` is recreated for subsequent logs.
  await AppLogService.instance.suspendAndResetFileSink();

  // 4. Wipe all app-owned disk directories (deduplicated by canonical path).
  final failedTargets = <String>[];
  final seenRoots = <String>{};
  var clearedDirs = 0;
  var deletedEntries = 0;

  Future<void> clearRoot(
    Directory? dir, {
    required String label,
    bool deleteDirectoryItself = false,
  }) async {
    if (dir == null) return;
    final identity = _canonicalDirectoryKey(dir);
    if (!seenRoots.add(identity)) return;

    try {
      final entityType = await FileSystemEntity.type(
        dir.path,
        followLinks: false,
      );
      if (entityType == FileSystemEntityType.notFound) {
        return;
      }
      if (entityType != FileSystemEntityType.directory) {
        failedTargets.add(label);
        return;
      }
      if (deleteDirectoryItself) {
        await dir.delete(recursive: true);
        clearedDirs++;
        deletedEntries++;
        return;
      }
      var targetHadFailure = false;
      await for (final entity in dir.list(followLinks: false)) {
        try {
          await entity.delete(recursive: true);
          deletedEntries++;
        } on Object {
          targetHadFailure = true;
        }
      }
      if (targetHadFailure) {
        failedTargets.add(label);
      } else {
        clearedDirs++;
      }
    } on Object {
      failedTargets.add(label);
    }
  }

  try {
    Directory? supportDir;
    try {
      supportDir = await ref.read(appSupportDirectoryProvider)();
    } on Object {
      supportDir = null;
    }
    await clearRoot(supportDir, label: '应用本地数据目录');

    Directory? rustDir;
    try {
      rustDir = await ref.read(rustApplicationDataDirectoryProvider)();
    } on Object {
      rustDir = null;
    }
    await clearRoot(rustDir, label: '运行时数据目录');

    Directory? tempDir;
    try {
      tempDir = await ref.read(appTempDirectoryProvider)();
    } on Object {
      tempDir = null;
    }
    if (tempDir != null) {
      final updatesTempDir = Directory(
        '${tempDir.path}${Platform.pathSeparator}thudo_updates',
      );
      await clearRoot(
        updatesTempDir,
        label: '更新临时目录',
        deleteDirectoryItself: true,
      );
    }
  } finally {
    await AppLogService.instance.resumeFileSink();
  }

  // 5. Synchronously invalidate all stateful providers AFTER disk cleanup so
  // fresh rebuilds start from a completely clean storage layout.
  ref.invalidate(thuKitClientProvider);
  ref.invalidate(thuKitWorkspaceAdapterProvider);
  ref.invalidate(campusAuthProvider);
  ref.invalidate(campusAccountSessionsProvider);
  ref.invalidate(studentCapabilitiesGatewayProvider);
  ref.invalidate(studentIdentityProvider);
  ref.invalidate(apiAvailabilityProvider);
  ref.invalidate(infoUserProfileProvider);
  ref.invalidate(appSettingsProvider);
  ref.invalidate(experiencePreferencesProvider);
  ref.invalidate(residencePreferencesProvider);
  ref.invalidate(thudoWidgetConfigProvider);
  ref.invalidate(thudoWidgetCoordinatorProvider);
  ref.invalidate(overviewProvider);
  ref.invalidate(overviewSemesterScheduleProvider);
  ref.invalidate(thuKitExamsProvider);
  ref.invalidate(thosPendingProvider);
  ref.invalidate(thuKitAcademicExtraGatewayProvider);
  ref.invalidate(thuKitFinanceGatewayProvider);
  ref.invalidate(thuKitSportsGatewayProvider);
  ref.invalidate(thuKitCampusLifeExtraGatewayProvider);
  ref.invalidate(preferredLaundryRoomsProvider);
  ref.invalidate(customTodosProvider);
  ref.invalidate(appUpdateControllerProvider);
  onAfterInvalidate?.call();

  return AppDataResetReport(
    clearedDirectoriesCount: clearedDirs,
    deletedEntriesCount: deletedEntries,
    widgetStorageCleared: widgetCleared,
    failedTargets: List<String>.unmodifiable(failedTargets),
  );
}

String _canonicalDirectoryKey(Directory dir) {
  try {
    return dir.resolveSymbolicLinksSync();
  } on Object {
    return dir.absolute.path;
  }
}
