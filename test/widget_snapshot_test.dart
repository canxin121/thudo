import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:thudo/core/design_system/thudo_theme.dart';
import 'package:thudo/core/service_data_sync.dart';
import 'package:thudo/data/campus_runtime.dart';
import 'package:thudo/data/experience_preferences.dart';
import 'package:thudo/data/residence_preferences.dart';
import 'package:thudo/features/overview/overview_data.dart';
import 'package:thudo/features/widgets/thudo_widget_config_controller.dart';
import 'package:thudo/features/widgets/thudo_widget_coordinator.dart';
import 'package:thudo/features/widgets/thudo_widget_sync_service.dart';
import 'package:thudo/features/widgets/widget_center_dialog.dart';
import 'package:thudo/features/widgets/widget_snapshot.dart';
import 'package:thudo/src/rust/api/campus.dart' as campus_api;
import 'package:thudo/src/rust/api/runtime.dart' as runtime_api;
import 'package:thudo/src/rust/api/thos.dart' as thos_api;
import 'package:thudo/state/app_settings_controller.dart';
import 'package:thudo/state/campus_auth_controller.dart';
import 'package:thudo/state/overview_controller.dart';
import 'package:thudo/state/residence_preferences_controller.dart';
import 'package:thudo/state/thos_controller.dart';
import 'package:thukit/laundry.dart' as laundry_sdk;
import 'package:thukit/read.dart' as provenance;
import 'package:thukit/registrar_calendar.dart' as registrar_sdk;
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
  Completer<void>? setAppGroupGate;
  Completer<void>? getWidgetDataGate;

  @override
  Future<bool?> setAppGroupId(String groupId) async {
    if (setAppGroupGate != null) {
      await setAppGroupGate!.future;
    }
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
    if (getWidgetDataGate != null) {
      await getWidgetDataGate!.future;
    }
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

class _FakePeekGlanceRuntime
    implements CampusRuntimeGateway, SwrGlanceRuntimeGateway {
  _FakePeekGlanceRuntime({
    required this.onPeek,
    required this.onLiveLoad,
  });

  final Future<ServiceGlanceData?> Function(String serviceId) onPeek;
  final Future<ServiceGlanceData> Function(String serviceId) onLiveLoad;

  @override
  Future<ServiceGlanceData?> peekServiceGlance(String serviceId) =>
      onPeek(serviceId);

  @override
  Future<ServiceGlanceData> loadServiceGlance(String serviceId) =>
      onLiveLoad(serviceId);

  @override
  Future<ServiceGlanceData> refreshServiceGlance(String serviceId) =>
      onLiveLoad(serviceId);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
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

class _PendingAuthController extends CampusAuthController {
  _PendingAuthController(this._future);

  final Future<CampusAuthState> _future;

  @override
  Future<CampusAuthState> build() => _future;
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

class _PendingOverviewController extends OverviewController {
  _PendingOverviewController(this._future);

  final Future<OverviewData> _future;

  @override
  Future<OverviewData> build() => _future;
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

    test('resolves macOS shared snapshot path for unsandboxed and sandboxed HOME', () {
      final unsandboxed = ThudoWidgetSyncService.resolveDefaultMacOsSnapshotFile(
        environment: const {'HOME': '/Users/tester'},
        operatingSystem: 'macos',
      );
      expect(
        unsandboxed?.path,
        '/Users/tester/$kThudoMacOsWidgetSnapshotRelativePath',
      );

      final sandboxed = ThudoWidgetSyncService.resolveDefaultMacOsSnapshotFile(
        environment: const {
          'HOME': '/Users/tester/Library/Containers/io.github.canxin121.thudo/Data',
        },
        operatingSystem: 'macos',
      );
      expect(
        sandboxed?.path,
        '/Users/tester/$kThudoMacOsWidgetSnapshotRelativePath',
      );

      final linux = ThudoWidgetSyncService.resolveDefaultMacOsSnapshotFile(
        environment: const {'HOME': '/home/tester'},
        operatingSystem: 'linux',
      );
      expect(linux, isNull);
    });

    test('mirrors snapshot atomically to macOS shared file and reads back even when UserDefaults fails', () async {
      final tempDir = await Directory.systemTemp.createTemp('thudo_widget_macos_');
      addTearDown(() => tempDir.delete(recursive: true));
      final sharedFile = File(
        '${tempDir.path}/widget/$kThudoMacOsWidgetSnapshotFileName',
      );

      final adapter = _FakeWidgetsKitAdapter()
        ..throwOnSave = PlatformException(code: 'cfprefsd_denied');
      final now = DateTime.utc(2026, 12, 14, 3, 30);
      final service = ThudoWidgetSyncService(
        adapter: adapter,
        clock: () => now,
        platformResolver: () => TargetPlatform.macOS,
        isWebOverride: false,
        macOsSharedFileResolver: () async => sharedFile,
      );

      final snapshot = _sampleSnapshot(now);
      final saved = await service.pushSnapshot(snapshot);
      expect(saved, true);
      expect(await sharedFile.exists(), true);
      expect(adapter.updatedWidgets.length, 10);

      // Verify WidgetKit-compatible JSON was written without stray temp files.
      final siblings = await sharedFile.parent.list().toList();
      expect(siblings.length, 1);
      final loaded = await service.loadSavedSnapshot();
      expect(loaded, isNotNull);
      expect(loaded!.authState, ThudoWidgetAuthState.authenticated);
      expect(loaded.schedule.events.length, snapshot.schedule.events.length);

      // Newer adapter snapshot wins when both sources exist.
      final newerAdapterSnapshot = snapshot.copyWith(
        generatedAtMs: now.add(const Duration(minutes: 5)).millisecondsSinceEpoch,
        semesterLabel: '2026-2027-2',
      );
      adapter.storage[kThudoWidgetSnapshotKey] = newerAdapterSnapshot.encode();
      final preferred = await service.loadSavedSnapshot();
      expect(preferred?.semesterLabel, '2026-2027-2');

      // Sign-out scrubs the shared file while preserving config.
      const keptConfig = ThudoWidgetConfig(themeStyle: 'tsinghua_purple');
      adapter.storage.clear();
      final cleared = await service.clearForSignedOut(
        now: now.add(const Duration(minutes: 10)),
        config: keptConfig,
      );
      expect(cleared, true);
      final afterClear = ThudoWidgetSnapshot.tryDecode(
        await sharedFile.readAsString(),
      );
      expect(afterClear?.authState, ThudoWidgetAuthState.signedOut);
      expect(afterClear?.schedule.events, isEmpty);
      expect(afterClear?.config, keptConfig);

      await adapter.dispose();
    });

    test('concurrent initialize calls await setAppGroupId before saving', () async {
      final gate = Completer<void>();
      final adapter = _FakeWidgetsKitAdapter()..setAppGroupGate = gate;
      final now = DateTime.utc(2026, 12, 14, 3, 30);
      final service = ThudoWidgetSyncService(
        adapter: adapter,
        clock: () => now,
        platformResolver: () => TargetPlatform.macOS,
        isWebOverride: false,
      );

      final firstInit = service.initialize();
      var saveFinishedBeforeGroupId = false;
      final concurrentPush = service.pushSnapshot(_sampleSnapshot(now)).then((_) {
        if (adapter.appGroupIds.isEmpty) {
          saveFinishedBeforeGroupId = true;
        }
      });

      await Future<void>.delayed(const Duration(milliseconds: 10));
      expect(adapter.storage, isEmpty);

      gate.complete();
      await Future.wait([firstInit, concurrentPush]);
      expect(saveFinishedBeforeGroupId, false);
      expect(adapter.appGroupIds, [kThudoWidgetAppGroupId]);
      expect(adapter.storage[kThudoWidgetSnapshotKey], isNotNull);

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
            campus_api.CampusScheduleDto(
              id: 'deadline-skip',
              title: '不应进入课表小组件的截止提醒',
              kind: 'deadline',
              startsAt: '2026-12-13T18:00:00+08:00',
              endsAt: '2026-12-13T18:30:00+08:00',
              allDay: false,
            ),
            campus_api.CampusScheduleDto(
              id: 'reminder-skip',
              title: '不应进入课表小组件的普通提醒',
              kind: 'reminder',
              startsAt: '2026-12-13T19:00:00+08:00',
              endsAt: '2026-12-13T19:30:00+08:00',
              allDay: false,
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

    test('pushes immediately when already authenticated on startup and writes macOS shared file', () async {
      final tempDir = await Directory.systemTemp.createTemp('thudo_coord_init_');
      addTearDown(() => tempDir.delete(recursive: true));
      final sharedFile = File(
        '${tempDir.path}/widget/$kThudoMacOsWidgetSnapshotFileName',
      );
      final adapter = _FakeWidgetsKitAdapter();
      final configStore = _MemoryWidgetConfigStore();
      final appSettingsStore = _MemoryAppSettingsStore();
      final residenceStore = _MemoryResidenceStore();
      final now = DateTime.utc(2026, 12, 14, 2, 0);

      final fakeAuth = _FakeAuthController(
        const CampusAuthState(
          phase: CampusAuthPhase.authenticated,
          username: '2024010001',
        ),
      );
      final fakeOverview = _FakeOverviewController(
        OverviewData(
          source: OverviewSource.live,
          generatedAt: now,
          date: '2026-12-14',
          semesterLabel: '2026-2027-1',
          currentWeek: 14,
          weekCount: 16,
          courses: const [
            Course(
              startTime: '09:50',
              endTime: '11:25',
              title: '编译原理',
              location: '六教 6A101',
              accent: Color(0xFF6A1B7A),
            ),
          ],
          todos: [
            TodoItem(
              title: '实验报告',
              dueLabel: '今天 23:59',
              dueAtUtc: now.add(const Duration(hours: 6)),
            ),
          ],
          pendingTodoCount: 1,
        ),
      );
      final fakeThos = _FakeThosPendingController(
        thos_api.ThosPendingDto(
          items: const [],
          reportedTodoCount: 0,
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
              platformResolver: () => TargetPlatform.macOS,
              isWebOverride: false,
              macOsSharedFileResolver: () async => sharedFile,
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
      await container.read(overviewProvider.future);
      await container.read(thosPendingProvider.future);
      // Reading coordinator when auth is already authenticated must flush right away.
      container.read(thudoWidgetCoordinatorProvider);
      for (var i = 0; i < 40 && !await sharedFile.exists(); i++) {
        await Future<void>.delayed(const Duration(milliseconds: 25));
      }

      expect(await sharedFile.exists(), true);
      final diskSnapshot = ThudoWidgetSnapshot.tryDecode(
        await sharedFile.readAsString(),
      );
      expect(diskSnapshot?.authState, ThudoWidgetAuthState.authenticated);
      expect(diskSnapshot?.schedule.events.length, 1);
      expect(diskSnapshot?.schedule.events.first.title, '编译原理');
      expect(diskSnapshot?.todos.pendingCount, 1);

      // Hydrating tomorrowCourses on OverviewData must project tomorrow's
      // courses into the widget snapshot immediately, even before
      // recordSemesterSchedule runs.
      fakeOverview.emit(
        fakeOverview.state.value!.withTomorrowCourses(
          [
            Course(
              startTime: '08:00',
              endTime: '09:35',
              title: '计算机网络',
              location: '三教 1101',
              accent: const Color(0xFF3C6EA8),
              courseId: 'shared-course-id',
              endsAt: DateTime.utc(2026, 12, 15, 9, 35),
            ),
          ],
        ),
      );
      await Future<void>.delayed(const Duration(milliseconds: 20));
      final withTomorrow = container.read(thudoWidgetCoordinatorProvider);
      expect(
        withTomorrow.snapshot.schedule.events.map((e) => e.title),
        ['编译原理', '计算机网络'],
      );
    });

    test('slow bootstrap loadSavedSnapshot does not clobber authenticated state or live overview', () async {
      final getGate = Completer<void>();
      final adapter = _FakeWidgetsKitAdapter()..getWidgetDataGate = getGate;
      final now = DateTime.utc(2026, 12, 14, 2, 0);
      // Disk holds a stale signed_out snapshot from before login.
      adapter.storage[kThudoWidgetSnapshotKey] = ThudoWidgetSnapshot.empty(
        now: now.subtract(const Duration(minutes: 10)),
        authState: ThudoWidgetAuthState.signedOut,
      ).encode();

      final authCompleter = Completer<CampusAuthState>();
      final fakeOverview = _FakeOverviewController(const OverviewData());
      final fakeThos = _FakeThosPendingController(
        thos_api.ThosPendingDto(
          items: const [],
          reportedTodoCount: 0,
          complete: true,
          generatedAt: now.toIso8601String(),
          source: 'live',
          status: 'ready',
        ),
      );

      final container = ProviderContainer(
        overrides: [
          thudoWidgetClockProvider.overrideWithValue(() => now),
          thudoWidgetConfigStoreProvider.overrideWithValue(
            _MemoryWidgetConfigStore(),
          ),
          appSettingsStoreProvider.overrideWithValue(_MemoryAppSettingsStore()),
          residencePreferencesStoreProvider.overrideWithValue(
            _MemoryResidenceStore(),
          ),
          thudoWidgetSyncServiceProvider.overrideWithValue(
            ThudoWidgetSyncService(
              adapter: adapter,
              clock: () => now,
              platformResolver: () => TargetPlatform.macOS,
              isWebOverride: false,
            ),
          ),
          campusAuthProvider.overrideWith(
            () => _PendingAuthController(authCompleter.future),
          ),
          overviewProvider.overrideWith(() => fakeOverview),
          thosPendingProvider.overrideWith(() => fakeThos),
        ],
      );
      addTearDown(() async {
        container.dispose();
        await adapter.dispose();
      });

      // Start coordinator while campusAuthProvider is still AsyncLoading.
      container.read(thudoWidgetCoordinatorProvider);
      await Future<void>.delayed(const Duration(milliseconds: 10));

      // Auth finishes and overview arrives BEFORE loadSavedSnapshot returns.
      authCompleter.complete(
        const CampusAuthState(
          phase: CampusAuthPhase.authenticated,
          username: '2024010001',
        ),
      );
      await container.read(campusAuthProvider.future);
      fakeOverview.emit(
        OverviewData(
          source: OverviewSource.live,
          generatedAt: now,
          date: '2026-12-14',
          semesterLabel: '2026-2027-1',
          currentWeek: 14,
          weekCount: 16,
          courses: const [
            Course(
              startTime: '13:30',
              endTime: '15:05',
              title: '计算机系统结构',
              location: '三教 3102',
              accent: Color(0xFF187A55),
            ),
          ],
          todos: [
            TodoItem(
              title: '体系结构作业',
              dueLabel: '明天 23:59',
              dueAtUtc: now.add(const Duration(hours: 20)),
            ),
          ],
          pendingTodoCount: 1,
        ),
      );

      // Now unblock loadSavedSnapshot (which resolves to the stale signed_out snapshot).
      getGate.complete();
      await Future<void>.delayed(const Duration(milliseconds: 30));

      final state = container.read(thudoWidgetCoordinatorProvider);
      expect(state.snapshot.authState, ThudoWidgetAuthState.authenticated);
      expect(state.snapshot.accountLabel, '2024010001');
      expect(state.snapshot.schedule.events.length, 1);
      expect(state.snapshot.schedule.events.first.title, '计算机系统结构');
      expect(state.snapshot.todos.pendingCount, 1);
    });

    test('coalesces empty startup auth push while overview is loading and flushes once when overview arrives', () async {
      final adapter = _FakeWidgetsKitAdapter();
      final now = DateTime.utc(2026, 12, 14, 4, 0); // 12:00 UTC+8
      final overviewCompleter = Completer<OverviewData>();
      final fakeAuth = _FakeAuthController(
        const CampusAuthState(
          phase: CampusAuthPhase.authenticated,
          username: '2024010001',
        ),
      );
      final fakeThos = _FakeThosPendingController(
        thos_api.ThosPendingDto(
          items: const [],
          reportedTodoCount: 0,
          complete: true,
          generatedAt: now.toIso8601String(),
          source: 'live',
          status: 'ready',
        ),
      );

      final container = ProviderContainer(
        overrides: [
          thudoWidgetClockProvider.overrideWithValue(() => now),
          thudoWidgetConfigStoreProvider.overrideWithValue(
            _MemoryWidgetConfigStore(),
          ),
          appSettingsStoreProvider.overrideWithValue(_MemoryAppSettingsStore()),
          residencePreferencesStoreProvider.overrideWithValue(
            _MemoryResidenceStore(),
          ),
          thudoWidgetSyncServiceProvider.overrideWithValue(
            ThudoWidgetSyncService(
              adapter: adapter,
              clock: () => now,
              platformResolver: () => TargetPlatform.macOS,
              isWebOverride: false,
            ),
          ),
          campusAuthProvider.overrideWith(() => fakeAuth),
          overviewProvider.overrideWith(
            () => _PendingOverviewController(overviewCompleter.future),
          ),
          thosPendingProvider.overrideWith(() => fakeThos),
        ],
      );
      addTearDown(() async {
        container.dispose();
        await adapter.dispose();
      });

      await container.read(campusAuthProvider.future);
      container.read(thudoWidgetCoordinatorProvider);
      await Future<void>.delayed(const Duration(milliseconds: 40));

      // Must NOT have burned a premature empty-schedule reload while overview is still loading.
      expect(adapter.updatedWidgets, isEmpty);

      // As soon as overview resolves, coordinator pushes IMMEDIATELY in one reload.
      overviewCompleter.complete(
        OverviewData(
          source: OverviewSource.live,
          generatedAt: now,
          date: '2026-12-14',
          semesterLabel: '2026-2027-1',
          courses: const [
            Course(
              startTime: '15:20',
              endTime: '16:55',
              title: '中国式现代化的理论与实践',
              location: '一教205',
              accent: Color(0xFF8D5524),
            ),
          ],
          todos: [
            TodoItem(
              title: '第四次作业',
              dueLabel: '12月17日 23:59',
              dueAtUtc: now.add(const Duration(days: 3)),
            ),
          ],
          pendingTodoCount: 1,
        ),
      );
      await container.read(overviewProvider.future);
      await Future<void>.delayed(const Duration(milliseconds: 30));

      expect(adapter.updatedWidgets.length, 10); // Exactly 1 push * 10 widgets
      final pushed = ThudoWidgetSnapshot.tryDecode(
        adapter.storage[kThudoWidgetSnapshotKey] as String?,
      );
      expect(pushed?.authState, ThudoWidgetAuthState.authenticated);
      expect(pushed?.schedule.source, ThudoWidgetDataSource.live);
      expect(pushed?.schedule.events.length, 1);
      expect(pushed?.schedule.events.first.title, '中国式现代化的理论与实践');

      // Redundant flushNow without content change is deduplicated; syncNow forces a push.
      await container.read(thudoWidgetCoordinatorProvider.notifier).flushNow();
      expect(adapter.updatedWidgets.length, 10);
      await container.read(thudoWidgetCoordinatorProvider.notifier).syncNow();
      expect(adapter.updatedWidgets.length, 20);
    });

    test('ingests SDK semester schedule, exam reports, laundry, service glances, and learn announcements', () async {
      final adapter = _FakeWidgetsKitAdapter();
      final now = DateTime.utc(2026, 12, 14, 4, 0); // 2026-12-14 12:00 UTC+8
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
          reportedTodoCount: 0,
          complete: true,
          generatedAt: now.toIso8601String(),
          source: 'live',
          status: 'ready',
        ),
      );

      final container = ProviderContainer(
        overrides: [
          thudoWidgetClockProvider.overrideWithValue(() => now),
          thudoWidgetConfigStoreProvider.overrideWithValue(
            _MemoryWidgetConfigStore(),
          ),
          appSettingsStoreProvider.overrideWithValue(_MemoryAppSettingsStore()),
          residencePreferencesStoreProvider.overrideWithValue(
            _MemoryResidenceStore(),
          ),
          thudoWidgetSyncServiceProvider.overrideWithValue(
            ThudoWidgetSyncService(
              adapter: adapter,
              clock: () => now,
              platformResolver: () => TargetPlatform.macOS,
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
      final notifier = container.read(thudoWidgetCoordinatorProvider.notifier);
      await Future<void>.delayed(const Duration(milliseconds: 20));

      // 1. SDK SemesterSchedule populates today + tomorrow + week progress.
      notifier.recordSdkSemesterSchedule(
        provenance.ReadResult<registrar_sdk.SemesterSchedule>(
          data: registrar_sdk.SemesterSchedule(
            semester: '2026-2027-1',
            stage: registrar_sdk.AcademicStage.undergraduate,
            firstDay: '2026-09-14',
            lastDay: '2027-01-03',
            weekCount: 16,
            currentWeek: 14,
            events: [
              registrar_sdk.ScheduleEvent(
                title: '中国式现代化的理论与实践',
                kind: registrar_sdk.ScheduleEventKind.course,
                startsAtUtc: DateTime.utc(2026, 12, 14, 7, 20), // 15:20 +08
                endsAtUtc: DateTime.utc(2026, 12, 14, 8, 55), // 16:55 +08
                isAllDay: false,
                location: '一教205',
                description: null,
              ),
              registrar_sdk.ScheduleEvent(
                title: '软件需求工程',
                kind: registrar_sdk.ScheduleEventKind.course,
                startsAtUtc: DateTime.utc(2026, 12, 15, 1, 50), // tomorrow 09:50 +08
                endsAtUtc: DateTime.utc(2026, 12, 15, 3, 25),
                isAllDay: false,
                location: '六教 6A301',
                description: null,
              ),
            ],
          ),
          metadata: provenance.ReadMetadata(
            source: provenance.ReadSource.live,
            freshness: provenance.CacheFreshness.notApplicable,
            coverage: provenance.ReadCoverage.complete,
            observedAt: now,
          ),
        ),
      );

      // 2. Exam report merges January next-year exam without wiping courses.
      notifier.recordExamReport(
        runtime_api.CampusExamReportDto(
          stage: 'undergraduate',
          examCount: 1,
          generatedAt: now.toIso8601String(),
          source: 'live',
          status: 'ready',
          exams: const [
            runtime_api.CampusExamDto(
              courseCode: '30240013',
              courseSequence: '0',
              courseName: '软件需求工程',
              examMonth: 1,
              examDay: 5,
              examWeekday: '二',
              examSession: '上午 08:30-10:30',
              scheduleRaw: '1月5日 上午 08:30-10:30',
              location: '六教 6C300',
            ),
          ],
        ),
      );

      // 3. Laundry report classifies washers vs dryers & computes soonest ETA.
      notifier.recordLaundryReport(
        buildingName: '南区24号楼',
        report: laundry_sdk.LaundryRoomsReport(
          provider: 'combined',
          failedCategories: const [],
          fetchedAt: now,
          rooms: [
            laundry_sdk.LaundryRoom(
              name: '1层',
              machines: [
                laundry_sdk.LaundryMachine(
                  name: '1号波轮洗衣机',
                  kind: '洗衣机',
                  room: '1层',
                  status: laundry_sdk.LaundryStatus.working,
                  etaMinutes: 14,
                ),
                laundry_sdk.LaundryMachine(
                  name: '2号滚筒烘干机',
                  kind: '烘干机',
                  room: '1层',
                  status: laundry_sdk.LaundryStatus.idle,
                  etaMinutes: null,
                ),
                laundry_sdk.LaundryMachine(
                  name: '3号洗鞋机',
                  kind: '洗鞋机',
                  room: '1层',
                  status: laundry_sdk.LaundryStatus.idle,
                  etaMinutes: null,
                ),
              ],
            ),
          ],
        ),
      );

      // 4. Service glance cards feed campus card, electricity, and TUNet balance.
      notifier.recordServiceGlance(
        'campus_card',
        ServiceGlanceData(
          headline: '¥142.80',
          detail: '校园卡余额',
          source: 'live',
          status: 'ready',
          generatedAt: now.toIso8601String(),
          visualSpec: const GlanceThresholdBarSpec(
            value: 142.8,
            maxValue: 100.0,
            warningThreshold: 20.0,
            isWarning: false,
          ),
        ),
      );
      notifier.recordServiceGlance(
        'electricity',
        ServiceGlanceData(
          headline: '18.50元',
          detail: '电费偏低',
          source: 'live',
          status: 'ready',
          generatedAt: now.toIso8601String(),
          visualSpec: const GlanceThresholdBarSpec(
            value: 18.5,
            maxValue: 100.0,
            warningThreshold: 20.0,
            isWarning: true,
          ),
        ),
      );
      notifier.recordServiceGlance(
        'usereg',
        ServiceGlanceData(
          headline: '余额 48.20 元',
          detail: '已用 26.4 GB · 2 台在线',
          source: 'live',
          status: 'ready',
          generatedAt: now.toIso8601String(),
          visualSpec: const GlanceThresholdBarSpec(
            value: 48.2,
            maxValue: 50.0,
            warningThreshold: 10.0,
            isWarning: false,
          ),
        ),
      );

      // 5. Learn announcements feed unread count and items.
      notifier.recordLearnAnnouncements(
        courseName: '软件需求工程',
        announcements: [
          runtime_api.LearnAnnouncementDto(
            courseId: 'c-1',
            announcementId: 'a-1',
            title: '期末答辩分组安排',
            publishedAt: now.toIso8601String(),
            read: false,
            expired: false,
          ),
        ],
      );

      final snap = container.read(thudoWidgetCoordinatorProvider).snapshot;
      expect(snap.currentWeek, 14);
      expect(snap.weekCount, 16);
      expect(snap.semesterFirstDayMs, isNotNull);
      expect(snap.semesterLastDayMs, isNotNull);
      expect(snap.schedule.events.length, 3); // 2 courses + 1 exam
      expect(snap.schedule.events.where((e) => e.kind == 'exam').single.title, '软件需求工程');
      expect(snap.laundry.buildingName, '南区24号楼');
      expect(snap.laundry.freeWashers, 0);
      expect(snap.laundry.totalWashers, 1);
      expect(snap.laundry.freeDryers, 1);
      expect(snap.laundry.totalDryers, 1);
      expect(snap.laundry.soonestFreeMinutes, 14);
      expect(snap.campusStatus.campusCardBalanceNum, 142.8);
      expect(snap.campusStatus.electricityRemainNum, 18.5);
      expect(snap.campusStatus.electricityLow, true);
      expect(snap.tunet.balanceYuan, 48.2);
      expect(snap.tunet.usedGb, 26.4);
      expect(snap.tunet.onlineDevices, 2);
      expect(snap.learnUpdates.unreadCount, 1);
      expect(snap.learnUpdates.items.single.title, '期末答辩分组安排');
    });

    test('excludes overdue and completed todos from widget snapshot and pendingCount', () async {
      final adapter = _FakeWidgetsKitAdapter();
      final configStore = _MemoryWidgetConfigStore();
      final appSettingsStore = _MemoryAppSettingsStore();
      final residenceStore = _MemoryResidenceStore();
      final now = DateTime.utc(2026, 12, 14, 7, 30); // 15:30 Beijing time

      final fakeAuth = _FakeAuthController(
        const CampusAuthState(
          phase: CampusAuthPhase.authenticated,
          username: '2024010001',
        ),
      );
      final fakeOverview = _FakeOverviewController(
        OverviewData(
          source: OverviewSource.live,
          generatedAt: now,
          date: '2026-12-14',
          pendingTodoCount: 5, // Raw backend count includes 2 overdue items.
          todos: [
            TodoItem(
              title: '过期作业 A',
              dueLabel: '10月20日 23:59',
              dueAtUtc: DateTime.utc(2026, 10, 20, 15, 59),
              description: '历史课程',
            ),
            TodoItem(
              title: '期中报告',
              dueLabel: '12月20日 23:59',
              dueAtUtc: DateTime.utc(2026, 12, 20, 15, 59),
              description: '中国式现代化',
            ),
            TodoItem(
              title: '过期作业 B',
              dueLabel: '11月15日 23:59',
              dueAtUtc: DateTime.utc(2026, 11, 15, 15, 59),
              description: '历史课程',
            ),
            TodoItem(
              title: '第四次作业',
              dueLabel: '12月17日 23:59',
              dueAtUtc: DateTime.utc(2026, 12, 17, 15, 59),
              description: '课程: 三维空间计算基础',
            ),
            const TodoItem(
              title: '未设截止日期自定义待办',
              dueLabel: '待确认',
              dueAtUtc: null,
              description: '自定义',
            ),
            TodoItem(
              title: '已完成作业',
              dueLabel: '12月18日 23:59',
              dueAtUtc: DateTime.utc(2026, 12, 18, 15, 59),
              isCompleted: true,
            ),
          ],
        ),
      );
      final fakeThos = _FakeThosPendingController(
        thos_api.ThosPendingDto(
          items: const [],
          reportedTodoCount: 0,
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
              platformResolver: () => TargetPlatform.macOS,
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
      container.read(thudoWidgetCoordinatorProvider);
      await Future<void>.delayed(const Duration(milliseconds: 20));

      final snap = container.read(thudoWidgetCoordinatorProvider).snapshot;
      expect(snap.todos.source, ThudoWidgetDataSource.live);
      expect(snap.todos.pendingCount, 3);
      expect(
        snap.todos.items.map((e) => e.title).toList(),
        ['第四次作业', '期中报告', '未设截止日期自定义待办'],
      );
      expect(snap.todos.items.first.description, '三维空间计算基础');

      // When only overdue todos remain, widget snapshot reports 0 active todos.
      fakeOverview.emit(
        OverviewData(
          source: OverviewSource.live,
          generatedAt: now.add(const Duration(minutes: 5)),
          date: '2026-12-14',
          pendingTodoCount: 2,
          todos: [
            TodoItem(
              title: '过期作业 A',
              dueLabel: '10月20日 23:59',
              dueAtUtc: DateTime.utc(2026, 10, 20, 15, 59),
            ),
            TodoItem(
              title: '过期作业 B',
              dueLabel: '11月15日 23:59',
              dueAtUtc: DateTime.utc(2026, 11, 15, 15, 59),
            ),
          ],
        ),
      );
      await Future<void>.delayed(const Duration(milliseconds: 20));

      final afterOverdueOnly =
          container.read(thudoWidgetCoordinatorProvider).snapshot;
      expect(afterOverdueOnly.todos.source, ThudoWidgetDataSource.live);
      expect(afterOverdueOnly.todos.fetchedAtMs, greaterThan(0));
      expect(afterOverdueOnly.todos.pendingCount, 0);
      expect(afterOverdueOnly.todos.items, isEmpty);
    });

    test(
      'subscribes to ServiceDataSyncBus for cache-only peeks and clears cached campus data without signing out',
      () async {
        final adapter = _FakeWidgetsKitAdapter();
        final configStore = _MemoryWidgetConfigStore()
          ..stored = const ThudoWidgetConfig(
            showCourseLocation: false,
            electricityLowThreshold: 15.0,
          );
        final appSettingsStore = _MemoryAppSettingsStore();
        final residenceStore = _MemoryResidenceStore();
        final now = DateTime.utc(2026, 12, 13, 2, 0);
        final peekedServices = <String>[];
        var liveLoadCalls = 0;

        final fakeRuntime = _FakePeekGlanceRuntime(
          onPeek: (serviceId) async {
            peekedServices.add(serviceId);
            if (serviceId == 'campus_card') {
              return const ServiceGlanceData(
                headline: '余额 88.50 元',
                detail: '校园卡',
                source: 'cache',
                status: 'ok',
                generatedAt: '2026-12-13T10:00:00+08:00',
                visualSpec: GlanceThresholdBarSpec(
                  value: 88.5,
                  maxValue: 200.0,
                  warningThreshold: 30.0,
                  isWarning: false,
                ),
              );
            }
            return null;
          },
          onLiveLoad: (_) async {
            liveLoadCalls++;
            throw StateError('Live load must not be called by sync bus');
          },
        );

        final fakeAuth = _FakeAuthController(
          const CampusAuthState(
            phase: CampusAuthPhase.authenticated,
            username: '2024010001',
          ),
        );
        final fakeOverview = _FakeOverviewController(
          OverviewData(
            source: OverviewSource.live,
            generatedAt: now,
            date: '2026-12-13',
            semesterLabel: '2026-2027-1',
            currentWeek: 13,
            weekCount: 16,
          ),
        );
        final fakeThos = _FakeThosPendingController(
          const ThosPending(
            source: 'live',
            status: 'ok',
            generatedAt: '2026-12-13T10:00:00+08:00',
            reportedTodoCount: 1,
            complete: true,
            items: [],
          ),
        );

        ServiceDataSyncBus.instance.reset();
        addTearDown(ServiceDataSyncBus.instance.reset);

        final container = ProviderContainer(
          overrides: [
            campusRuntimeProvider.overrideWith((ref) async => fakeRuntime),
            thudoWidgetClockProvider.overrideWithValue(() => now),
            thudoWidgetSyncServiceProvider.overrideWithValue(
              ThudoWidgetSyncService(
                adapter: adapter,
                clock: () => now,
                platformResolver: () => TargetPlatform.macOS,
                isWebOverride: false,
              ),
            ),
            thudoWidgetConfigStoreProvider.overrideWithValue(configStore),
            appSettingsStoreProvider.overrideWithValue(appSettingsStore),
            residencePreferencesStoreProvider.overrideWithValue(residenceStore),
            campusAuthProvider.overrideWith(() => fakeAuth),
            overviewProvider.overrideWith(() => fakeOverview),
            thosPendingProvider.overrideWith(() => fakeThos),
          ],
        );

        await container.read(campusRuntimeProvider.future);
        await container.read(campusAuthProvider.future);
        await container.read(overviewProvider.future);
        await container.read(thosPendingProvider.future);
        container.read(thudoWidgetConfigProvider);
        container.read(thudoWidgetCoordinatorProvider);
        await Future<void>.delayed(const Duration(milliseconds: 20));

        // Notify ServiceDataSyncBus and verify cache-only peek updates snapshot.
        ServiceDataSyncBus.instance.notifyUpdated('campus_card');
        await Future<void>.delayed(const Duration(milliseconds: 20));

        expect(peekedServices, contains('campus_card'));
        expect(liveLoadCalls, 0);
        final afterPeek =
            container.read(thudoWidgetCoordinatorProvider).snapshot;
        expect(afterPeek.campusStatus.campusCardBalance, 88.5);

        // Clear cached campus data while staying signed in and preserving config.
        await container
            .read(thudoWidgetCoordinatorProvider.notifier)
            .clearCachedCampusData();
        final afterClear =
            container.read(thudoWidgetCoordinatorProvider).snapshot;
        expect(afterClear.authState, ThudoWidgetAuthState.authenticated);
        expect(afterClear.accountLabel, '2024010001');
        expect(afterClear.config.showCourseLocation, isFalse);
        expect(afterClear.config.electricityLowThreshold, 15.0);
        expect(afterClear.campusStatus.campusCardBalance, isNull);
        expect(afterClear.schedule.events, isEmpty);
        expect(afterClear.todos.items, isEmpty);

        // Verify persisted widget snapshot was also wiped without signing out.
        final savedRaw = adapter.storage[kThudoWidgetSnapshotKey] as String?;
        final saved = ThudoWidgetSnapshot.tryDecode(savedRaw);
        expect(saved, isNotNull);
        expect(saved!.authState, ThudoWidgetAuthState.authenticated);
        expect(saved.accountLabel, '2024010001');
        expect(saved.campusStatus.campusCardBalance, isNull);

        // Disposing container must remove the ServiceDataSyncBus listener.
        final peekCountBeforeDispose = peekedServices.length;
        container.dispose();
        ServiceDataSyncBus.instance.notifyUpdated('campus_card');
        await Future<void>.delayed(const Duration(milliseconds: 20));
        expect(peekedServices.length, peekCountBeforeDispose);
      },
    );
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
