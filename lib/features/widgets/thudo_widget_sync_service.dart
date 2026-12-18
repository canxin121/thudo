import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:widgets_kit/widgets_kit.dart';

import '../../core/logging/app_logger.dart';
import 'widget_snapshot.dart';

const AppLogger _widgetSyncLog = AppLogger('widget_sync');

typedef ThudoWidgetSnapshotFileResolver = Future<File?> Function();

typedef ThudoWidgetRefreshHandler =
    Future<void> Function(ThudoWidgetRefreshScope scope);

ThudoWidgetRefreshHandler? _activeBackgroundRefreshHandler;

/// Top-level background interactivity callback invoked by `widgets_kit` when a
/// user taps an interactive refresh control on a native widget
/// (`thudo://widget/refresh?scope=...`).
///
/// Safe to execute both in the main isolate (where a live coordinator handler
/// may be registered) and in a headless background isolate.
@pragma('vm:entry-point')
Future<void> thudoWidgetInteractivityCallback(Uri? uri) async {
  final link = ThudoWidgetDeepLink.tryParse(uri);
  if (link == null || !link.isRefresh) {
    return;
  }
  final scope = link.refreshScope ?? ThudoWidgetRefreshScope.all;
  final handler = _activeBackgroundRefreshHandler;
  if (handler != null) {
    try {
      await handler(scope);
      return;
    } on Object catch (error) {
      _widgetSyncLog.warn('interactivity callback handler error', error: error);
    }
  }

  // Headless background isolate fallback: ensure App Group is configured and
  // trigger native widget reloads from the latest persisted snapshot without
  // crashing.
  final service = ThudoWidgetSyncService();
  try {
    await service.initialize(registerCallback: false);
    final existing = await service.loadSavedSnapshot();
    if (existing != null) {
      await service.pushSnapshot(existing);
    } else {
      await service.updateAllWidgets();
    }
  } on Object catch (error) {
    _widgetSyncLog.warn('interactivity callback fallback error', error: error);
  }
}

/// Thin platform adapter over [WidgetsKit] so unit tests can verify every
/// storage, update, pin, and scheduling call without platform channels.
abstract interface class ThudoWidgetsKitAdapter {
  Future<bool?> setAppGroupId(String groupId);

  Future<bool?> registerInteractivityCallback(
    FutureOr<void> Function(Uri?) callback,
  );

  Future<bool?> saveWidgetData<T>(String id, T? data, {String? appGroupId});

  Future<T?> getWidgetData<T>(
    String id, {
    T? defaultValue,
    String? appGroupId,
  });

  Future<bool?> updateWidget({
    String? name,
    String? androidName,
    String? iOSName,
    String? qualifiedAndroidName,
  });

  Future<bool?> scheduleWidgetUpdates(
    List<DateTime> updateTimes, {
    String? name,
    String? androidName,
    String? qualifiedAndroidName,
  });

  Future<bool?> cancelScheduledWidgetUpdates({
    String? name,
    String? androidName,
    String? qualifiedAndroidName,
  });

  Future<bool?> isRequestPinWidgetSupported();

  Future<void> requestPinWidget({
    String? name,
    String? androidName,
    String? qualifiedAndroidName,
  });

  Future<List<WidgetsKitInfo>> getInstalledWidgets();

  Stream<Uri?> get widgetClicked;

  Future<Uri?> initiallyLaunchedFromWidgetsKit();
}

/// Default production adapter backed by `package:widgets_kit`.
class WidgetsKitPlatformAdapter implements ThudoWidgetsKitAdapter {
  const WidgetsKitPlatformAdapter();

  @override
  Future<bool?> setAppGroupId(String groupId) =>
      WidgetsKit.setAppGroupId(groupId);

  @override
  Future<bool?> registerInteractivityCallback(
    FutureOr<void> Function(Uri?) callback,
  ) => WidgetsKit.registerInteractivityCallback(callback);

  @override
  Future<bool?> saveWidgetData<T>(String id, T? data, {String? appGroupId}) =>
      WidgetsKit.saveWidgetData<T>(id, data, appGroupId: appGroupId);

  @override
  Future<T?> getWidgetData<T>(
    String id, {
    T? defaultValue,
    String? appGroupId,
  }) => WidgetsKit.getWidgetData<T>(
    id,
    defaultValue: defaultValue,
    appGroupId: appGroupId,
  );

  @override
  Future<bool?> updateWidget({
    String? name,
    String? androidName,
    String? iOSName,
    String? qualifiedAndroidName,
  }) => WidgetsKit.updateWidget(
    name: name,
    androidName: androidName,
    iOSName: iOSName,
    qualifiedAndroidName: qualifiedAndroidName,
  );

  @override
  Future<bool?> scheduleWidgetUpdates(
    List<DateTime> updateTimes, {
    String? name,
    String? androidName,
    String? qualifiedAndroidName,
  }) => WidgetsKit.scheduleWidgetUpdates(
    updateTimes,
    name: name,
    androidName: androidName,
    qualifiedAndroidName: qualifiedAndroidName,
  );

  @override
  Future<bool?> cancelScheduledWidgetUpdates({
    String? name,
    String? androidName,
    String? qualifiedAndroidName,
  }) => WidgetsKit.cancelScheduledWidgetUpdates(
    name: name,
    androidName: androidName,
    qualifiedAndroidName: qualifiedAndroidName,
  );

  @override
  Future<bool?> isRequestPinWidgetSupported() =>
      WidgetsKit.isRequestPinWidgetSupported();

  @override
  Future<void> requestPinWidget({
    String? name,
    String? androidName,
    String? qualifiedAndroidName,
  }) => WidgetsKit.requestPinWidget(
    name: name,
    androidName: androidName,
    qualifiedAndroidName: qualifiedAndroidName,
  );

  @override
  Future<List<WidgetsKitInfo>> getInstalledWidgets() =>
      WidgetsKit.getInstalledWidgets();

  @override
  Stream<Uri?> get widgetClicked => WidgetsKit.widgetClicked;

  @override
  Future<Uri?> initiallyLaunchedFromWidgetsKit() =>
      WidgetsKit.initiallyLaunchedFromWidgetsKit();
}

/// Cross-platform bridge that persists [ThudoWidgetSnapshot] JSON into shared
/// widget storage, triggers native widget reloads, and schedules Android
/// boundary timeline updates.
class ThudoWidgetSyncService {
  ThudoWidgetSyncService({
    ThudoWidgetsKitAdapter? adapter,
    DateTime Function()? clock,
    TargetPlatform Function()? platformResolver,
    bool? isWebOverride,
    ThudoWidgetSnapshotFileResolver? macOsSharedFileResolver,
  }) : _adapter = adapter ?? const WidgetsKitPlatformAdapter(),
       _clock = clock ?? DateTime.now,
       _platformResolver = platformResolver ?? _defaultPlatform,
       _isWeb = isWebOverride ?? kIsWeb,
       _macOsSharedFileResolver =
           macOsSharedFileResolver ??
           (adapter == null
               ? () async => resolveDefaultMacOsSnapshotFile()
               : null);

  final ThudoWidgetsKitAdapter _adapter;
  final DateTime Function() _clock;
  final TargetPlatform Function() _platformResolver;
  final bool _isWeb;
  final ThudoWidgetSnapshotFileResolver? _macOsSharedFileResolver;

  Future<void>? _initFuture;
  bool _callbackRegistered = false;
  int _atomicWriteSeq = 0;
  String? _lastWrittenMacOsPayload;

  static TargetPlatform _defaultPlatform() => defaultTargetPlatform;

  /// Resolves the shared macOS widget snapshot file under the user's real home
  /// directory (`~/Library/Application Support/io.github.canxin121.thudo/widget/thudo_widget_snapshot_v1.json`).
  ///
  /// When running inside a macOS App Sandbox (e.g. Debug builds), `HOME` points
  /// to `/Users/<user>/Library/Containers/<bundle-id>/Data`; strip the
  /// container suffix so both the app and `ThudoWidgets.appex` access the exact
  /// same home-relative path declared in their entitlements.
  static File? resolveDefaultMacOsSnapshotFile({
    Map<String, String>? environment,
    String? operatingSystem,
  }) {
    if (kIsWeb) return null;
    final os = operatingSystem ?? Platform.operatingSystem;
    if (os != 'macos') return null;
    final env = environment ?? Platform.environment;
    final rawHome = env['HOME']?.trim();
    if (rawHome == null || rawHome.isEmpty) return null;
    const containerMarker = '/Library/Containers/';
    final markerIdx = rawHome.indexOf(containerMarker);
    final realHome = markerIdx > 0 ? rawHome.substring(0, markerIdx) : rawHome;
    final normalizedHome = realHome.endsWith('/')
        ? realHome.substring(0, realHome.length - 1)
        : realHome;
    if (normalizedHome.isEmpty) return null;
    return File('$normalizedHome/$kThudoMacOsWidgetSnapshotRelativePath');
  }

  TargetPlatform get currentPlatform => _platformResolver();

  bool get isAndroid => !_isWeb && currentPlatform == TargetPlatform.android;

  bool get isMacOs => !_isWeb && currentPlatform == TargetPlatform.macOS;

  /// On macOS, widget snapshots are exchanged exclusively via the shared JSON
  /// file under `~/Library/Application Support/io.github.canxin121.thudo/widget/`.
  /// Never touch `UserDefaults(suiteName: "group....")` via `widgets_kit` on
  /// macOS: non-TeamID-prefixed App Groups under ad-hoc signing trigger
  /// containermanagerd/sandboxd/tccd denials and an unthrottled `chronod`
  /// `appAuthChanged-immediate-free` reload storm.
  bool get _usesMacOsSharedFileOnly =>
      isMacOs && _macOsSharedFileResolver != null;

  bool get isAppleWidgetPlatform =>
      !_isWeb &&
      (currentPlatform == TargetPlatform.iOS ||
          currentPlatform == TargetPlatform.macOS);

  bool get isDesktopPlatform =>
      !_isWeb &&
      (currentPlatform == TargetPlatform.macOS ||
          currentPlatform == TargetPlatform.windows ||
          currentPlatform == TargetPlatform.linux);

  /// Registers a live in-isolate handler for `thudo://widget/refresh` requests.
  static void registerBackgroundRefreshHandler(
    ThudoWidgetRefreshHandler? handler,
  ) {
    _activeBackgroundRefreshHandler = handler;
  }

  /// Initializes App Group sharing and interactive widget callbacks.
  /// Safe to call repeatedly, concurrently, and on platforms without native
  /// widgets.
  Future<void> initialize({bool registerCallback = true}) async {
    if (_isWeb) return;
    final existing = _initFuture;
    if (existing != null) {
      await existing;
      if (registerCallback && !_callbackRegistered) {
        _callbackRegistered = true;
        await _runSafe<void>(() async {
          await _adapter.registerInteractivityCallback(
            thudoWidgetInteractivityCallback,
          );
        });
      }
      return;
    }
    final work = () async {
      if (!_usesMacOsSharedFileOnly) {
        await _runSafe<void>(() async {
          await _adapter.setAppGroupId(kThudoWidgetAppGroupId);
        });
      }
      if (registerCallback && !_callbackRegistered) {
        _callbackRegistered = true;
        await _runSafe<void>(() async {
          await _adapter.registerInteractivityCallback(
            thudoWidgetInteractivityCallback,
          );
        });
      }
    }();
    _initFuture = work;
    await work;
  }

  /// Writes [snapshot] JSON to `thudo_widget_snapshot_v1`, refreshes all 10
  /// native widgets, and on Android schedules exact/inexact boundary updates.
  Future<bool> pushSnapshot(ThudoWidgetSnapshot snapshot) async {
    if (_isWeb) return false;
    await initialize();

    final encoded = snapshot.encode();
    final isSignedOut = snapshot.authState == ThudoWidgetAuthState.signedOut;
    final macOsSharedFileOnly = _usesMacOsSharedFileOnly;

    var saved = false;
    if (macOsSharedFileOnly) {
      saved = await _writeMacOsSharedSnapshot(encoded);
      if (!saved && isSignedOut) {
        saved = await _deleteMacOsSharedSnapshot();
      }
    } else {
      saved =
          await _runSafe<bool?>(
            () => _adapter.saveWidgetData<String>(
              kThudoWidgetSnapshotKey,
              encoded,
              appGroupId: kThudoWidgetAppGroupId,
            ),
          ) ??
          false;
      if (!saved && isSignedOut) {
        saved =
            await _runSafe<bool?>(
              () => _adapter.saveWidgetData<String>(
                kThudoWidgetSnapshotKey,
                null,
                appGroupId: kThudoWidgetAppGroupId,
              ),
            ) ??
            false;
      }
    }

    if (saved) {
      await updateAllWidgets();
    }

    if (saved && isAndroid) {
      final updateTimes = snapshot.computeScheduledUpdateTimes(_clock());
      for (final kind in ThudoWidgetKind.values) {
        if (updateTimes.isEmpty) {
          await _runSafe<void>(
            () => _adapter.cancelScheduledWidgetUpdates(
              name: kind.appleKindName,
              qualifiedAndroidName: kind.androidProviderName,
            ),
          );
        } else {
          await _runSafe<void>(
            () => _adapter.scheduleWidgetUpdates(
              updateTimes,
              name: kind.appleKindName,
              qualifiedAndroidName: kind.androidProviderName,
            ),
          );
        }
      }
    }

    return saved;
  }

  /// Triggers an immediate reload on all 10 registered widget providers/kinds.
  Future<void> updateAllWidgets() async {
    if (_isWeb) return;
    for (final kind in ThudoWidgetKind.values) {
      await _runSafe<void>(
        () => _adapter.updateWidget(
          name: kind.appleKindName,
          iOSName: kind.appleKindName,
          qualifiedAndroidName: kind.androidProviderName,
        ),
      );
    }
  }

  /// Reads and decodes the last persisted snapshot from widget storage.
  Future<ThudoWidgetSnapshot?> loadSavedSnapshot() async {
    if (_isWeb) return null;
    await initialize();
    if (_usesMacOsSharedFileOnly) {
      final fileRaw = await _readMacOsSharedSnapshot();
      return ThudoWidgetSnapshot.tryDecode(fileRaw);
    }
    final adapterRaw = await _runSafe<String?>(
      () => _adapter.getWidgetData<String>(
        kThudoWidgetSnapshotKey,
        appGroupId: kThudoWidgetAppGroupId,
      ),
    );
    return ThudoWidgetSnapshot.tryDecode(adapterRaw);
  }

  Future<File?> _resolveMacOsSharedFile() async {
    if (!isMacOs) return null;
    final resolver = _macOsSharedFileResolver;
    if (resolver == null) return null;
    try {
      return await resolver();
    } on Object {
      return null;
    }
  }

  Future<bool> _writeMacOsSharedSnapshot(String encoded) async {
    final file = await _resolveMacOsSharedFile();
    if (file == null) return false;
    if (_lastWrittenMacOsPayload == encoded && await file.exists()) {
      return true;
    }
    File? tempFile;
    try {
      final parent = file.parent;
      if (!await parent.exists()) {
        await parent.create(recursive: true);
      }
      final seq = ++_atomicWriteSeq;
      tempFile = File('${file.path}.tmp.$pid.$seq');
      await tempFile.writeAsString(encoded, flush: true);
      await tempFile.rename(file.path);
      _lastWrittenMacOsPayload = encoded;
      return true;
    } on Object catch (error) {
      _widgetSyncLog.warn('macOS shared snapshot write error', error: error);
      if (tempFile != null) {
        try {
          if (await tempFile.exists()) {
            await tempFile.delete();
          }
        } on Object {
          // Best-effort cleanup of temp file.
        }
      }
      return false;
    }
  }

  Future<String?> _readMacOsSharedSnapshot() async {
    final file = await _resolveMacOsSharedFile();
    if (file == null) return null;
    try {
      if (!await file.exists()) return null;
      return await file.readAsString();
    } on Object {
      return null;
    }
  }

  Future<bool> _deleteMacOsSharedSnapshot() async {
    final file = await _resolveMacOsSharedFile();
    if (file == null) return false;
    try {
      if (!await file.exists()) return false;
      await file.delete();
        _lastWrittenMacOsPayload = null;
      return true;
    } on Object catch (error) {
      _widgetSyncLog.warn('macOS shared snapshot delete error', error: error);
      return false;
    }
  }

  /// Scrubs all personal data from shared widget storage while preserving
  /// [config], refreshes all 10 widgets immediately, and cancels pending
  /// Android scheduled updates.
  Future<bool> clearForSignedOut({
    DateTime? now,
    ThudoWidgetConfig config = const ThudoWidgetConfig(),
  }) async {
    final scrubbed = ThudoWidgetSnapshot.empty(
      now: now ?? _clock(),
      authState: ThudoWidgetAuthState.signedOut,
      config: config,
    );
    return pushSnapshot(scrubbed);
  }

  /// Returns `true` when the current Android launcher supports pinning widgets.
  Future<bool> isPinSupported() async {
    if (!isAndroid) return false;
    return await _runSafe<bool?>(
          () => _adapter.isRequestPinWidgetSupported(),
        ) ??
        false;
  }

  /// Requests the Android launcher to pin [kind] to the home screen.
  Future<bool> requestPinWidget(ThudoWidgetKind kind) async {
    if (!isAndroid) return false;
    final ok = await _runSafe<bool>(() async {
      await _adapter.requestPinWidget(
        name: kind.appleKindName,
        qualifiedAndroidName: kind.androidProviderName,
      );
      return true;
    });
    return ok ?? false;
  }

  /// Returns the list of currently installed widgets (empty on unsupported
  /// platforms or when none are installed).
  Future<List<WidgetsKitInfo>> getInstalledWidgets() async {
    if (_isWeb) return const <WidgetsKitInfo>[];
    return await _runSafe<List<WidgetsKitInfo>>(
          () => _adapter.getInstalledWidgets(),
        ) ??
        const <WidgetsKitInfo>[];
  }

  /// Broadcast stream of widget tap deep-link URIs.
  Stream<Uri?> get widgetClicked {
    if (!isAndroid && !isAppleWidgetPlatform) return const Stream<Uri?>.empty();
    try {
      return _adapter.widgetClicked.handleError((Object _) {});
    } on PlatformException {
      return const Stream<Uri?>.empty();
    } on MissingPluginException {
      return const Stream<Uri?>.empty();
    } on UnsupportedError {
      return const Stream<Uri?>.empty();
    }
  }

  /// Returns the initial widget deep-link URI if the app was cold-launched
  /// from a widget tap.
  Future<Uri?> initiallyLaunchedFromWidgetsKit() async {
    if (_isWeb) return null;
    return _runSafe<Uri?>(() => _adapter.initiallyLaunchedFromWidgetsKit());
  }

  Future<T?> _runSafe<T>(Future<T> Function() action) async {
    try {
      return await action();
    } on PlatformException catch (error) {
      _widgetSyncLog.warn(
        'platform error',
        fields: <String, Object?>{'code': error.code},
      );
      return null;
    } on MissingPluginException {
      return null;
    } on UnsupportedError {
      return null;
    } on ArgumentError catch (error) {
      _widgetSyncLog.warn('argument error', error: error);
      return null;
    }
  }
}
