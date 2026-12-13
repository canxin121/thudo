import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:thudo/core/design_system/thudo_theme.dart';
import 'package:thudo/data/campus_runtime.dart';
import 'package:thudo/data/residence_preferences.dart';
import 'package:thudo/features/overview/overview_data.dart';
import 'package:thudo/features/widgets/thudo_widget_config_controller.dart';
import 'package:thudo/features/widgets/thudo_widget_coordinator.dart';
import 'package:thudo/features/widgets/thudo_widget_sync_service.dart';
import 'package:thudo/features/widgets/widget_center_dialog.dart';
import 'package:thudo/features/widgets/widget_snapshot.dart';
import 'package:thudo/src/rust/api/campus.dart' as campus_api;
import 'package:thudo/src/rust/api/thos.dart' as thos_api;
import 'package:thudo/state/app_settings_controller.dart';
import 'package:thudo/state/campus_auth_controller.dart';
import 'package:thudo/state/overview_controller.dart';
import 'package:thudo/state/residence_preferences_controller.dart';
import 'package:thudo/state/thos_controller.dart';
import 'package:widgets_kit/widgets_kit.dart';

class _FakeWidgetsKitAdapter implements ThudoWidgetsKitAdapter {
  final Map<String, Object?> storage = {};
  final List<String> appGroupIds = [];
  final List<String> updatedWidgets = [];
  final Map<String, List<DateTime>> scheduledUpdates = {};
  final List<String> canceledUpdates = [];
  final List<String> pinRequests = [];
  final StreamController<Uri?> clickController =
      StreamController<Uri?>.broadcast();

  bool interactivityRegistered = false;
  bool pinSupported = false;
  List<WidgetsKitInfo> installedWidgets = const [];
  Uri? initialLaunchUri;
  Object? throwOnSave;
  Object? throwOnUpdate;

  @override
  Future<bool?> setAppGroupId(String groupId) async {
    appGroupIds.add(groupId);
    return true;
  }

  @override
  Future<bool?> registerInteractivityCallback(
    FutureOr<void> Function(Uri?) callback,
  ) async {
    interactivityRegistered = true;
    return true;
  }

  @override
  Future<bool?> saveWidgetData<T>(
    String id,
    T? data, {
    String? appGroupId,
  }) async {
    if (throwOnSave != null) throw throwOnSave!;
    storage[id] = data;
    return true;
  }

  @override
  Future<T?> getWidgetData<T>(
    String id, {
    T? defaultValue,
    String? appGroupId,
  }) async {
    final value = storage[id];
    if (value == null) return defaultValue;
    return value as T?;
  }

  @override
  Future<bool?> updateWidget({
    String? name,
    String? androidName,
    String? iOSName,
    String? qualifiedAndroidName,
  }) async {
    if (throwOnUpdate != null) throw throwOnUpdate!;
    updatedWidgets.add('${qualifiedAndroidName ?? ''}|${iOSName ?? name ?? ''}');
    return true;
  }

  @override
  Future<bool?> scheduleWidgetUpdates(
    List<DateTime> updateTimes, {
    String? name,
    String? androidName,
    String? qualifiedAndroidName,
  }) async {
    scheduledUpdates[qualifiedAndroidName ?? name ?? ''] = List.of(updateTimes);
    return true;
  }

  @override
  Future<bool?> cancelScheduledWidgetUpdates({
    String? name,
    String? androidName,
    String? qualifiedAndroidName,
  }) async {
    canceledUpdates.add(qualifiedAndroidName ?? name ?? '');
    return true;
  }

  @override
  Future<bool?> isRequestPinWidgetSupported() async => pinSupported;

  @override
  Future<void> requestPinWidget({
    String? name,
    String? androidName,
    String? qualifiedAndroidName,
  }) async {
    pinRequests.add(qualifiedAndroidName ?? name ?? '');
  }

  @override
  Future<List<WidgetsKitInfo>> getInstalledWidgets() async => installedWidgets;

  @override
  Stream<Uri?> get widgetClicked => clickController.stream;

  @override
  Future<Uri?> initiallyLaunchedFromWidgetsKit() async => initialLaunchUri;

  Future<void> dispose() => clickController.close();
}

class _MemoryWidgetConfigStore implements ThudoWidgetConfigStore {
  ThudoWidgetConfig stored = const ThudoWidgetConfig();
  int saveCalls = 0;

  @override
  Future<ThudoWidgetConfig> load() async => stored;

  @override
  Future<void> save(ThudoWidgetConfig config) async {
    stored = config;
    saveCalls++;
  }
}

class _MemoryAppSettingsStore implements AppSettingsStore {
  AppSettingsState stored = const AppSettingsState();

  @override
  Future<AppSettingsState> load() async => stored;

  @override
  Future<void> save(AppSettingsState settings) async {
    stored = settings;
  }
}

class _MemoryResidenceStore implements ResidencePreferencesStore {
  ResidencePreferences stored = const ResidencePreferences();

  @override
  Future<ResidencePreferences> load(String? account) async => stored;

  @override
  Future<ResidencePreferences> save(
    String? account,
    ResidencePreferences value,
  ) async {
    stored = value;
    return value;
  }
}

class _FakeAuthController extends CampusAuthController {
  _FakeAuthController(this._initial);

  final CampusAuthState _initial;

  @override
  Future<CampusAuthState> build() async => _initial;

  void emit(CampusAuthState next) {
    state = AsyncData(next);
  }
}

class _FakeOverviewController extends OverviewController {
  _FakeOverviewController(this._initial);

  final OverviewData _initial;
  int refreshCalls = 0;

  @override
  FutureOr<OverviewData> build() => _initial;

  void emit(OverviewData next) {
    state = AsyncData(next);
  }

  @override
  Future<void> refresh({bool force = true}) async {
    refreshCalls++;
  }
}

class _FakeThosPendingController extends ThosPendingController {
  _FakeThosPendingController(this._initial);

  final ThosPending _initial;

  @override
  Future<ThosPending> build() async => _initial;

  void emit(ThosPending next) {
    state = AsyncData(next);
  }
}

ThudoWidgetSnapshot _sampleSnapshot(
  DateTime now, {
  ThudoWidgetConfig config = const ThudoWidgetConfig(),
}) {
  final start1 = now.toUtc().add(const Duration(hours: 1));
  final end1 = start1.add(const Duration(minutes: 95));
  final examStart = now.toUtc().add(const Duration(days: 3));
  final examEnd = examStart.add(const Duration(hours: 2));
  final dueSoon = now.toUtc().add(const Duration(hours: 6));
  final dueLater = now.toUtc().add(const Duration(hours: 30));
  final bookingStart = now.toUtc().add(const Duration(hours: 2));
  final bookingEnd = now.toUtc().add(const Duration(hours: 5));
  final checkInDeadline = bookingStart.add(const Duration(minutes: 15));

  return ThudoWidgetSnapshot(
    generatedAtMs: now.millisecondsSinceEpoch,
    authState: ThudoWidgetAuthState.authenticated,
    accountLabel: '2024010001',
    semesterLabel: '2026-2027-1',
    currentWeek: 14,
    weekCount: 16,
    semesterFirstDayMs: DateTime.utc(2026, 9, 13, 16).millisecondsSinceEpoch,
    semesterLastDayMs: DateTime.utc(2027, 1, 2, 16).millisecondsSinceEpoch,
    config: config,
    schedule: ThudoWidgetScheduleSection(
      fetchedAtMs: now.millisecondsSinceEpoch,
      staleAfterSec: kThudoScheduleStaleAfterSec,
      source: ThudoWidgetDataSource.live,
      events: [
        ThudoWidgetScheduleEvent(
          id: 'course-1',
          title: '数据结构',
          location: '六教 6A201',
          kind: 'course',
          startsAtMs: start1.millisecondsSinceEpoch,
          endsAtMs: end1.millisecondsSinceEpoch,
          startLabel: '08:00',
          endLabel: '09:35',
          accentHex: '#6A1B7A',
        ),
        ThudoWidgetScheduleEvent(
          id: 'exam-1',
          title: '算法设计期末考试',
          location: '四教 4102',
          kind: 'exam',
          startsAtMs: examStart.millisecondsSinceEpoch,
          endsAtMs: examEnd.millisecondsSinceEpoch,
          startLabel: '09:00',
          endLabel: '11:00',
          accentHex: '#C62828',
        ),
      ],
    ),
    todos: ThudoWidgetTodosSection(
      fetchedAtMs: now.millisecondsSinceEpoch,
      staleAfterSec: kThudoTodosStaleAfterSec,
      source: ThudoWidgetDataSource.live,
      pendingCount: 2,
      items: [
        ThudoWidgetTodoItem(
          title: '编译原理实验三',
          dueLabel: '今天 23:59',
          dueAtMs: dueSoon.millisecondsSinceEpoch,
          description: '提交代码与报告',
        ),
        ThudoWidgetTodoItem(
          title: '机器学习作业四',
          dueLabel: '明天 23:59',
          dueAtMs: dueLater.millisecondsSinceEpoch,
          description: 'Notebook',
        ),
      ],
    ),
    campusStatus: ThudoWidgetCampusStatusSection(
      fetchedAtMs: now.millisecondsSinceEpoch,
      staleAfterSec: kThudoCampusStatusStaleAfterSec,
      campusCardBalance: 128.5,
      campusCardUpdatedAtMs: now.millisecondsSinceEpoch,
      electricityRemain: 15.2,
      electricityLow: true,
      electricityUpdatedAtMs: now.millisecondsSinceEpoch,
      libraryBooking: ThudoWidgetLibraryBooking(
        title: '北馆 3F-042',
        status: '待签到',
        startsAtMs: bookingStart.millisecondsSinceEpoch,
        endsAtMs: bookingEnd.millisecondsSinceEpoch,
        checkInDeadlineMs: checkInDeadline.millisecondsSinceEpoch,
      ),
      thosPendingCount: 3,
      thosUpdatedAtMs: now.millisecondsSinceEpoch,
    ),
    laundry: ThudoWidgetLaundrySection(
      fetchedAtMs: now.millisecondsSinceEpoch,
      staleAfterSec: kThudoLaundryStaleAfterSec,
      source: ThudoWidgetDataSource.live,
      buildingName: '紫荆 4 号楼',
      freeWashers: 3,
      totalWashers: 8,
      freeDryers: 2,
      totalDryers: 4,
      soonestFreeMinutes: 12,
    ),
    tunet: ThudoWidgetTunetSection(
      fetchedAtMs: now.millisecondsSinceEpoch,
      staleAfterSec: kThudoTunetStaleAfterSec,
      source: ThudoWidgetDataSource.live,
      usedGb: 42.6,
      freeQuotaGb: 100.0,
      balanceYuan: 25.0,
      onlineDevices: 2,
    ),
    learnUpdates: ThudoWidgetLearnUpdatesSection(
      fetchedAtMs: now.millisecondsSinceEpoch,
      staleAfterSec: kThudoLearnUpdatesStaleAfterSec,
      source: ThudoWidgetDataSource.live,
      unreadCount: 2,
      items: [
        ThudoWidgetLearnUpdateItem(
          id: 'lu-1',
          courseName: '计算机网络',
          title: '实验四指导书已发布',
          kind: 'file',
          publishedAtMs: now.millisecondsSinceEpoch,
        ),
      ],
    ),
  );
}

void main() {
  group('ThudoWidgetSnapshot v1 JSON & contract', () {
    test('roundtrips full v1 JSON schema with exact wire keys', () {
      final now = DateTime.utc(2026, 12, 13, 2, 0); // 10:00 Beijing time
      final customConfig = const ThudoWidgetConfig(
        themeStyle: 'tsinghua_purple',
        accentPreset: 'cyan',
        density: 'compact',
        backgroundOpacity: 90,
        hideSensitiveAmounts: true,
        ddlUrgentHours: 48,
        electricityLowThreshold: 30.0,
        campusCardLowThreshold: 50.0,
        desktopRefreshMinutes: 30,
        campusStatusSlots: ['electricity', 'campus_card', 'thos'],
        quickLaunchTargets: ['schedule', 'todos', 'laundry', 'tunet'],
      );
      final snapshot = _sampleSnapshot(now, config: customConfig);
      final encoded = snapshot.encode();
      final decodedMap = jsonDecode(encoded) as Map<String, dynamic>;

      expect(decodedMap['version'], 1);
      expect(decodedMap['generatedAtMs'], now.millisecondsSinceEpoch);
      expect(decodedMap['authState'], 'authenticated');
      expect(decodedMap['accountLabel'], '2024010001');
      expect(decodedMap['semesterLabel'], '2026-2027-1');
      expect(decodedMap['currentWeek'], 14);
      expect(decodedMap['weekCount'], 16);
      expect(decodedMap['semesterFirstDayMs'], snapshot.semesterFirstDayMs);
      expect(decodedMap['semesterLastDayMs'], snapshot.semesterLastDayMs);

      final configMap = decodedMap['config'] as Map<String, dynamic>;
      expect(configMap['themeStyle'], 'tsinghua_purple');
      expect(configMap['accentPreset'], 'cyan');
      expect(configMap['density'], 'compact');
      expect(configMap['backgroundOpacity'], 90);
      expect(configMap['hideSensitiveAmounts'], true);
      expect(configMap['ddlUrgentHours'], 48);
      expect(configMap['electricityLowThreshold'], 30.0);
      expect(configMap['campusCardLowThreshold'], 50.0);
      expect(configMap['desktopRefreshMinutes'], 30);
      expect(configMap['campusStatusSlots'], ['electricity', 'campus_card', 'thos']);
      expect(configMap['quickLaunchTargets'], ['schedule', 'todos', 'laundry', 'tunet']);

      final campusStatus = decodedMap['campusStatus'] as Map<String, dynamic>;
      expect(campusStatus['campusCardBalance'], 128.5);
      expect(campusStatus['campusCardBalanceNum'], 128.5);
      expect(campusStatus['electricityRemain'], 15.2);
      expect(campusStatus['electricityRemainNum'], 15.2);
      expect(campusStatus['electricityLow'], true);
      expect(campusStatus['thosPendingCount'], 3);
      expect(campusStatus['thosUpdatedAtMs'], now.millisecondsSinceEpoch);

      final laundry = decodedMap['laundry'] as Map<String, dynamic>;
      expect(laundry['staleAfterSec'], 900);
      expect(laundry['buildingName'], '紫荆 4 号楼');
      expect(laundry['freeWashers'], 3);
      expect(laundry['totalWashers'], 8);
      expect(laundry['freeDryers'], 2);
      expect(laundry['totalDryers'], 4);
      expect(laundry['soonestFreeMinutes'], 12);

      final tunet = decodedMap['tunet'] as Map<String, dynamic>;
      expect(tunet['staleAfterSec'], 3600);
      expect(tunet['usedGb'], 42.6);
      expect(tunet['freeQuotaGb'], 100.0);
      expect(tunet['balanceYuan'], 25.0);
      expect(tunet['onlineDevices'], 2);

      final learn = decodedMap['learnUpdates'] as Map<String, dynamic>;
      expect(learn['staleAfterSec'], 7200);
      expect(learn['unreadCount'], 2);
      expect((learn['items'] as List).length, 1);

      final roundtrip = ThudoWidgetSnapshot.tryDecode(encoded);
      expect(roundtrip, snapshot);
    });

    test('tryDecode accepts v1 payloads with defaults and rejects invalid versions', () {
      final v1Json = jsonEncode({
        'version': 1,
        'generatedAtMs': 1700000000000,
        'authState': 'authenticated',
        'accountLabel': '2024010001',
        'semesterLabel': '2026-2027-1',
        'currentWeek': 5,
        'weekCount': 16,
        'schedule': {'fetchedAtMs': 0, 'staleAfterSec': 604800, 'source': 'unavailable', 'events': []},
        'todos': {'fetchedAtMs': 0, 'staleAfterSec': 14400, 'source': 'unavailable', 'pendingCount': 0, 'items': []},
        'campusStatus': {
          'fetchedAtMs': 1700000000000,
          'staleAfterSec': 43200,
          'campusCardBalance': 66.5,
          'electricityRemain': 40.0,
          'electricityLow': false,
        },
      });

      final decoded = ThudoWidgetSnapshot.tryDecode(v1Json);
      expect(decoded, isNotNull);
      expect(decoded!.version, 1);
      expect(decoded.config, const ThudoWidgetConfig());
      expect(decoded.campusStatus.campusCardBalanceNum, 66.5);
      expect(decoded.campusStatus.electricityRemainNum, 40.0);
      expect(decoded.laundry, const ThudoWidgetLaundrySection());
      expect(decoded.tunet, const ThudoWidgetTunetSection());
      expect(decoded.learnUpdates, const ThudoWidgetLearnUpdatesSection());

      expect(ThudoWidgetSnapshot.tryDecode(null), isNull);
      expect(ThudoWidgetSnapshot.tryDecode(''), isNull);
      expect(ThudoWidgetSnapshot.tryDecode('{bad json'), isNull);
      expect(ThudoWidgetSnapshot.tryDecode('[]'), isNull);
      expect(ThudoWidgetSnapshot.tryDecode('{"version": 2}'), isNull);
      expect(ThudoWidgetSnapshot.tryDecode('{"version": 99}'), isNull);
    });

    test('all 10 widget kinds and expanded deep-link targets/scopes match contract', () {
      expect(kThudoWidgetAppGroupId, 'group.io.github.canxin121.thudo');
      expect(kThudoWidgetSnapshotKey, 'thudo_widget_snapshot_v1');
      expect(ThudoWidgetKind.values.length, 10);

      final expectedKinds = <ThudoWidgetKind, (String, String, String, String)>{
        ThudoWidgetKind.schedule: (
          'io.github.canxin121.thudo.widget.ThudoScheduleWidgetProvider',
          'ThudoScheduleWidget',
          'schedule',
          '今日课表',
        ),
        ThudoWidgetKind.todos: (
          'io.github.canxin121.thudo.widget.ThudoTodoWidgetProvider',
          'ThudoTodoWidget',
          'todos',
          '待办与 DDL',
        ),
        ThudoWidgetKind.campusStatus: (
          'io.github.canxin121.thudo.widget.ThudoCampusStatusWidgetProvider',
          'ThudoCampusStatusWidget',
          'campus_status',
          '校园状态',
        ),
        ThudoWidgetKind.overview: (
          'io.github.canxin121.thudo.widget.ThudoOverviewWidgetProvider',
          'ThudoOverviewWidget',
          'overview',
          '校园概览',
        ),
        ThudoWidgetKind.exam: (
          'io.github.canxin121.thudo.widget.ThudoExamWidgetProvider',
          'ThudoExamWidget',
          'exam',
          '考试倒计时',
        ),
        ThudoWidgetKind.termProgress: (
          'io.github.canxin121.thudo.widget.ThudoTermProgressWidgetProvider',
          'ThudoTermProgressWidget',
          'calendar',
          '学期进度',
        ),
        ThudoWidgetKind.laundry: (
          'io.github.canxin121.thudo.widget.ThudoLaundryWidgetProvider',
          'ThudoLaundryWidget',
          'laundry',
          '宿舍洗衣机',
        ),
        ThudoWidgetKind.tunet: (
          'io.github.canxin121.thudo.widget.ThudoTunetWidgetProvider',
          'ThudoTunetWidget',
          'tunet',
          '校园网流量',
        ),
        ThudoWidgetKind.learnUpdates: (
          'io.github.canxin121.thudo.widget.ThudoLearnUpdatesWidgetProvider',
          'ThudoLearnUpdatesWidget',
          'learn',
          '学堂新动态',
        ),
        ThudoWidgetKind.quickLaunch: (
          'io.github.canxin121.thudo.widget.ThudoQuickLaunchWidgetProvider',
          'ThudoQuickLaunchWidget',
          'overview',
          '快捷启动栏',
        ),
      };

      for (final entry in expectedKinds.entries) {
        expect(entry.key.androidProviderName, entry.value.$1);
        expect(entry.key.appleKindName, entry.value.$2);
        expect(entry.key.deepLinkTarget, entry.value.$3);
        expect(entry.key.title, entry.value.$4);
      }

      expect(ThudoWidgetOpenTarget.values.length, 14);
      for (final target in ThudoWidgetOpenTarget.values) {
        final uri = ThudoWidgetDeepLink.openUri(target);
        final parsed = ThudoWidgetDeepLink.tryParse(uri);
        expect(parsed?.isOpen, true);
        expect(parsed?.openTarget, target);
      }

      expect(ThudoWidgetRefreshScope.values.length, 8);
      for (final scope in ThudoWidgetRefreshScope.values) {
        final uri = ThudoWidgetDeepLink.refreshUri(scope: scope);
        final parsed = ThudoWidgetDeepLink.tryParse(uri);
        expect(parsed?.isRefresh, true);
        expect(parsed?.refreshScope, scope);
      }
    });

    test('scrubForSignedOut clears all personal sections while preserving config', () {
      final now = DateTime.utc(2026, 12, 13, 8, 0);
      const customConfig = ThudoWidgetConfig(
        themeStyle: 'dark',
        hideSensitiveAmounts: true,
        ddlUrgentHours: 12,
      );
      final snapshot = _sampleSnapshot(now, config: customConfig);

      final scrubbed = snapshot.scrubForSignedOut(now: now);
      expect(scrubbed.authState, ThudoWidgetAuthState.signedOut);
      expect(scrubbed.accountLabel, isEmpty);
      expect(scrubbed.schedule.events, isEmpty);
      expect(scrubbed.todos.items, isEmpty);
      expect(scrubbed.campusStatus.campusCardBalance, isNull);
      expect(scrubbed.campusStatus.electricityRemain, isNull);
      expect(scrubbed.campusStatus.libraryBooking, isNull);
      expect(scrubbed.campusStatus.thosPendingCount, isNull);
      expect(scrubbed.laundry, const ThudoWidgetLaundrySection());
      expect(scrubbed.tunet, const ThudoWidgetTunetSection());
      expect(scrubbed.learnUpdates, const ThudoWidgetLearnUpdatesSection());
      expect(scrubbed.config, customConfig);

      final viaWithAuth = snapshot.withAuthState(
        ThudoWidgetAuthState.signedOut,
        now: now,
      );
      expect(viaWithAuth, scrubbed);
    });

    test('computeScheduledUpdateTimes includes ddlUrgentHours crossings and laundry 15m TTL', () {
      final now = DateTime.utc(2026, 12, 13, 2, 0); // 10:00 Beijing time
      const customConfig = ThudoWidgetConfig(ddlUrgentHours: 12);
      final snapshot = _sampleSnapshot(now, config: customConfig);
      final times = snapshot.computeScheduledUpdateTimes(now, maxEntries: 24);

      expect(times, isNotEmpty);
      expect(times.length, lessThanOrEqualTo(24));

      // Campus midnight rollover: 2026-12-14 00:00:05 UTC+8 == 2026-12-13 16:00:05 UTC
      expect(times, contains(DateTime.utc(2026, 12, 13, 16, 0, 5)));

      // Laundry 15-minute TTL expiry: now + 900s
      expect(times, contains(now.add(const Duration(seconds: 900))));

      // DDL urgent warning crossing for dueLater (now+30h - 12h == now+18h)
      expect(times, contains(now.add(const Duration(hours: 18))));

      // Course start & end
      expect(
        times,
        contains(
          DateTime.fromMillisecondsSinceEpoch(
            snapshot.schedule.events.first.startsAtMs,
            isUtc: true,
          ),
        ),
      );

      // Signed-out schedules nothing
      expect(
        snapshot.scrubForSignedOut(now: now).computeScheduledUpdateTimes(now),
        isEmpty,
      );
    });
  });

  group('ThudoWidgetConfigController', () {
    test('persists config across sync/app/preferences.json and local/app/device_prefs.json and enforces constraints', () async {
      final tempDir = await Directory.systemTemp.createTemp('thudo_widget_cfg_');
      addTearDown(() async {
        if (await tempDir.exists()) {
          await tempDir.delete(recursive: true);
        }
      });

      final store = FileThudoWidgetConfigStore(
        supportDirectoryProvider: () async => tempDir,
      );
      final container = ProviderContainer(
        overrides: [thudoWidgetConfigStoreProvider.overrideWithValue(store)],
      );
      addTearDown(container.dispose);

      final notifier = container.read(thudoWidgetConfigProvider.notifier);
      await notifier.setThemeStyle('tsinghua_purple');
      await notifier.setAccentPreset('green');
      await notifier.setDensity('compact');
      await notifier.setBackgroundOpacity(80);
      await notifier.setHideSensitiveAmounts(true);
      await notifier.setDdlUrgentHours(48);
      await notifier.setElectricityLowThreshold(30.0);
      await notifier.setCampusCardLowThreshold(50.0);
      await notifier.setDesktopRefreshMinutes(60);

      // Default has 4 campusStatusSlots; removing 2 keeps 2, removing 3rd is ignored.
      await notifier.toggleCampusStatusSlot('tunet');
      await notifier.toggleCampusStatusSlot('library');
      expect(container.read(thudoWidgetConfigProvider).campusStatusSlots.length, 2);
      await notifier.toggleCampusStatusSlot('electricity');
      expect(container.read(thudoWidgetConfigProvider).campusStatusSlots.length, 2);

      // Adding back works up to 4.
      await notifier.toggleCampusStatusSlot('thos');
      expect(
        container.read(thudoWidgetConfigProvider).campusStatusSlots,
        contains('thos'),
      );

      // Verify split persistence files exist.
      final appPrefsFile = File(
        '${tempDir.path}${Platform.pathSeparator}sync${Platform.pathSeparator}app${Platform.pathSeparator}preferences.json',
      );
      final devicePrefsFile = File(
        '${tempDir.path}${Platform.pathSeparator}local${Platform.pathSeparator}app${Platform.pathSeparator}device_prefs.json',
      );
      expect(await appPrefsFile.exists(), isTrue);
      expect(await devicePrefsFile.exists(), isTrue);

      // Reload from disk verifies JSON persistence.
      final reloaded = await store.load();
      expect(reloaded, container.read(thudoWidgetConfigProvider));

      await notifier.resetToDefaults();
      expect(container.read(thudoWidgetConfigProvider), const ThudoWidgetConfig());
    });
  });

  group('ThudoWidgetSyncService', () {
    test('pushes v1 snapshot, updates all 10 widgets, and schedules on Android', () async {
      final adapter = _FakeWidgetsKitAdapter()..pinSupported = true;
      final now = DateTime.utc(2026, 12, 13, 2, 0);
      final service = ThudoWidgetSyncService(
        adapter: adapter,
        clock: () => now,
        platformResolver: () => TargetPlatform.android,
        isWebOverride: false,
      );

      final snapshot = _sampleSnapshot(now);
      final saved = await service.pushSnapshot(snapshot);

      expect(saved, true);
      expect(adapter.appGroupIds, [kThudoWidgetAppGroupId]);
      expect(adapter.interactivityRegistered, true);
      expect(adapter.updatedWidgets.length, 10);
      expect(adapter.scheduledUpdates.length, 10);

      expect(await service.requestPinWidget(ThudoWidgetKind.laundry), true);
      expect(
        adapter.pinRequests,
        [ThudoWidgetKind.laundry.androidProviderName],
      );

      const keptConfig = ThudoWidgetConfig(themeStyle: 'dark');
      await service.clearForSignedOut(now: now, config: keptConfig);
      expect(adapter.canceledUpdates.length, 10);
      final afterClear = await service.loadSavedSnapshot();
      expect(afterClear?.authState, ThudoWidgetAuthState.signedOut);
      expect(afterClear?.config, keptConfig);

      await adapter.dispose();
    });

    test('skips Android scheduling on macOS/iOS and handles platform exceptions safely', () async {
      final adapter = _FakeWidgetsKitAdapter()
        ..throwOnSave = MissingPluginException('missing');
      final now = DateTime.utc(2026, 12, 13, 2, 0);
      final service = ThudoWidgetSyncService(
        adapter: adapter,
        clock: () => now,
        platformResolver: () => TargetPlatform.macOS,
        isWebOverride: false,
      );

      final saved = await service.pushSnapshot(_sampleSnapshot(now));
      expect(saved, false);
      expect(adapter.scheduledUpdates, isEmpty);
      expect(await service.isPinSupported(), false);

      await adapter.dispose();
    });
  });

  group('ThudoWidgetCoordinator', () {
    test('syncs all snapshot sources, reacts to config/THOS/residence, and preserves config on sign-out', () async {
      final adapter = _FakeWidgetsKitAdapter();
      final configStore = _MemoryWidgetConfigStore();
      final appSettingsStore = _MemoryAppSettingsStore();
      final residenceStore = _MemoryResidenceStore();
      final now = DateTime.utc(2026, 12, 13, 2, 0);

      final fakeAuth = _FakeAuthController(
        const CampusAuthState(
          phase: CampusAuthPhase.authenticated,
          username: '2024010001',
        ),
      );
      final fakeOverview = _FakeOverviewController(const OverviewData());
      final fakeThos = _FakeThosPendingController(
        thos_api.ThosPendingDto(
          items: const [],
          reportedTodoCount: 4,
          complete: true,
          generatedAt: now.toIso8601String(),
          source: 'live',
          status: 'ready',
        ),
      );

      final container = ProviderContainer(
        overrides: [
          thudoWidgetClockProvider.overrideWithValue(() => now),
          thudoWidgetConfigStoreProvider.overrideWithValue(configStore),
          appSettingsStoreProvider.overrideWithValue(appSettingsStore),
          residencePreferencesStoreProvider.overrideWithValue(residenceStore),
          thudoWidgetSyncServiceProvider.overrideWithValue(
            ThudoWidgetSyncService(
              adapter: adapter,
              clock: () => now,
              platformResolver: () => TargetPlatform.android,
              isWebOverride: false,
            ),
          ),
          campusAuthProvider.overrideWith(() => fakeAuth),
          overviewProvider.overrideWith(() => fakeOverview),
          thosPendingProvider.overrideWith(() => fakeThos),
        ],
      );
      addTearDown(() async {
        container.dispose();
        await adapter.dispose();
      });

      await container.read(campusAuthProvider.future);
      await container.read(thosPendingProvider.future);
      final notifier = container.read(thudoWidgetCoordinatorProvider.notifier);
      await Future<void>.delayed(const Duration(milliseconds: 20));
      adapter.updatedWidgets.clear();

      // Record all snapshot data sources.
      notifier.recordCampusCard(balance: 88.4, updatedAt: now);
      notifier.recordElectricity(remain: 25.0, updatedAt: now);
      notifier.recordLaundry(
        buildingName: '紫荆 4 号楼',
        freeWashers: 4,
        totalWashers: 8,
        freeDryers: 1,
        totalDryers: 4,
        soonestFreeMinutes: 8,
        updatedAt: now,
      );
      notifier.recordTunet(
        usedGb: 51.2,
        freeQuotaGb: 100.0,
        balanceYuan: 32.5,
        onlineDevices: 3,
        updatedAt: now,
      );
      notifier.recordLearnUpdates(
        unreadCount: 2,
        items: [
          ThudoWidgetLearnUpdateItem(
            id: 'l1',
            courseName: '操作系统',
            title: 'Lab 3 截止延期通知',
            kind: 'notice',
            publishedAtMs: now.millisecondsSinceEpoch,
          ),
        ],
        updatedAt: now,
      );
      notifier.recordSemesterSchedule(
        campus_api.CampusSemesterScheduleDto(
          semester: '2026-2027-1',
          stage: 'undergraduate',
          firstDay: '2026-09-14',
          lastDay: '2027-01-03',
          weekCount: 16,
          currentWeek: 14,
          generatedAt: now.toIso8601String(),
          source: 'live',
          status: 'ready',
          events: [
            campus_api.CampusScheduleDto(
              id: 'sem-1',
              title: '计算机网络',
              kind: 'course',
              startsAt: '2026-12-13T14:00:00+08:00',
              endsAt: '2026-12-13T15:35:00+08:00',
              allDay: false,
              location: '三教 3102',
            ),
            campus_api.CampusScheduleDto(
              id: 'exam-far',
              title: '操作系统期末考试',
              kind: 'exam',
              startsAt: '2026-12-25T09:00:00+08:00',
              endsAt: '2026-12-25T11:00:00+08:00',
              allDay: false,
              location: '六教 6C300',
            ),
          ],
        ),
      );

      // Config change updates snapshot config & recomputes electricityLow.
      await container
          .read(thudoWidgetConfigProvider.notifier)
          .setElectricityLowThreshold(30.0);
      await container
          .read(thudoWidgetConfigProvider.notifier)
          .setThemeStyle('dark');

      await notifier.onAppBackgrounded();
      expect(adapter.updatedWidgets.length, 10); // 1 push * 10 widgets

      final state = container.read(thudoWidgetCoordinatorProvider);
      expect(state.snapshot.campusStatus.campusCardBalanceNum, 88.4);
      expect(state.snapshot.campusStatus.electricityRemainNum, 25.0);
      expect(state.snapshot.campusStatus.electricityLow, true); // 25 < 30
      expect(state.snapshot.campusStatus.thosPendingCount, 4);
      expect(state.snapshot.laundry.buildingName, '紫荆 4 号楼');
      expect(state.snapshot.tunet.usedGb, 51.2);
      expect(state.snapshot.learnUpdates.unreadCount, 2);
      expect(state.snapshot.semesterFirstDayMs, isNotNull);
      expect(state.snapshot.semesterLastDayMs, isNotNull);
      expect(state.snapshot.schedule.events.length, 2);

      // Sign-out scrubs all personal data while preserving config.
      fakeAuth.emit(const CampusAuthState.signedOut());
      await Future<void>.delayed(const Duration(milliseconds: 20));
      final signedOutState = container.read(thudoWidgetCoordinatorProvider);
      expect(signedOutState.snapshot.authState, ThudoWidgetAuthState.signedOut);
      expect(signedOutState.snapshot.schedule.events, isEmpty);
      expect(signedOutState.snapshot.laundry.buildingName, isEmpty);
      expect(signedOutState.snapshot.tunet.usedGb, isNull);
      expect(signedOutState.snapshot.learnUpdates.items, isEmpty);
      expect(signedOutState.snapshot.campusStatus.thosPendingCount, isNull);
      expect(signedOutState.snapshot.config.themeStyle, 'dark');
      expect(signedOutState.snapshot.config.electricityLowThreshold, 30.0);
    });
  });

  group('ThudoWidgetCenterDialog UI', () {
    testWidgets('renders 3 tabs, all 10 widget preview cards, and live customization', (
      tester,
    ) async {
      final adapter = _FakeWidgetsKitAdapter()..pinSupported = true;
      final configStore = _MemoryWidgetConfigStore();
      final appSettingsStore = _MemoryAppSettingsStore();
      final residenceStore = _MemoryResidenceStore();
      final now = DateTime.utc(2026, 12, 13, 2, 0);
      final snapshot = _sampleSnapshot(now);
      adapter.storage[kThudoWidgetSnapshotKey] = snapshot.encode();

      final fakeAuth = _FakeAuthController(
        const CampusAuthState(
          phase: CampusAuthPhase.authenticated,
          username: '2024010001',
        ),
      );
      final fakeOverview = _FakeOverviewController(const OverviewData());
      final fakeThos = _FakeThosPendingController(
        thos_api.ThosPendingDto(
          items: const [],
          reportedTodoCount: 3,
          complete: true,
          generatedAt: now.toIso8601String(),
          source: 'live',
          status: 'ready',
        ),
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            thudoWidgetClockProvider.overrideWithValue(() => now),
            thudoWidgetConfigStoreProvider.overrideWithValue(configStore),
            appSettingsStoreProvider.overrideWithValue(appSettingsStore),
            residencePreferencesStoreProvider.overrideWithValue(residenceStore),
            thudoWidgetSyncServiceProvider.overrideWithValue(
              ThudoWidgetSyncService(
                adapter: adapter,
                clock: () => now,
                platformResolver: () => TargetPlatform.android,
                isWebOverride: false,
              ),
            ),
            campusAuthProvider.overrideWith(() => fakeAuth),
            overviewProvider.overrideWith(() => fakeOverview),
            thosPendingProvider.overrideWith(() => fakeThos),
          ],
          child: MaterialApp(
            theme: ThudoTheme.light(),
            darkTheme: ThudoTheme.dark(),
            home: const Scaffold(body: ThudoWidgetCenterDialog()),
          ),
        ),
      );

      await tester.pumpAndSettle();

      expect(find.text('桌面小组件'), findsOneWidget);
      expect(find.text('组件预览'), findsOneWidget);
      expect(find.text('外观与隐私'), findsOneWidget);
      expect(find.text('内容与刷新'), findsOneWidget);

      for (final kind in ThudoWidgetKind.values) {
        expect(find.text(kind.title), findsWidgets);
      }
      expect(find.text('添加到桌面'), findsNWidgets(10));
      expect(find.text('立即同步'), findsOneWidget);

      // Switch to 外观与隐私 tab and toggle privacy mask.
      await tester.tap(find.text('外观与隐私'));
      await tester.pumpAndSettle();
      expect(find.text('主题风格'), findsOneWidget);
      expect(find.text('隐藏敏感金额'), findsOneWidget);

      // Switch to 内容与刷新 tab.
      await tester.tap(find.text('内容与刷新'));
      await tester.pumpAndSettle();
      expect(find.text('恢复默认设置'), findsOneWidget);

      await adapter.dispose();
    });
  });
}
