import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:thudo/data/experience_preferences.dart';
import 'package:thudo/data/registrar_repository.dart';
import 'package:thudo/data/semester_schedule_repository.dart';
import 'package:thudo/features/widgets/thudo_widget_config_controller.dart';
import 'package:thudo/features/widgets/thudo_widget_coordinator.dart';
import 'package:thudo/features/widgets/thudo_widget_sync_service.dart';
import 'package:thudo/features/widgets/widget_snapshot.dart';
import 'package:thudo/state/campus_auth_controller.dart';
import 'package:thudo/state/thos_controller.dart';
import 'package:widgets_kit/widgets_kit.dart';

class _MemoryConfigStore implements ThudoWidgetConfigStore {
  _MemoryConfigStore([ThudoWidgetConfig? initial])
    : _config = initial ?? const ThudoWidgetConfig();

  ThudoWidgetConfig _config;

  @override
  Future<ThudoWidgetConfig> load() async => _config;

  @override
  Future<void> save(ThudoWidgetConfig config) async {
    _config = config;
  }
}

class _FakeWidgetsKitAdapter implements ThudoWidgetsKitAdapter {
  final Map<String, Object?> storage = <String, Object?>{};
  int setAppGroupIdCalls = 0;
  int saveCalls = 0;
  int getCalls = 0;
  int updateCalls = 0;
  bool saveShouldSucceed = true;

  @override
  Future<bool?> setAppGroupId(String groupId) async {
    setAppGroupIdCalls++;
    return true;
  }

  @override
  Future<bool?> registerInteractivityCallback(
    FutureOr<void> Function(Uri?) callback,
  ) async => true;

  @override
  Future<bool?> saveWidgetData<T>(
    String id,
    T? data, {
    String? appGroupId,
  }) async {
    saveCalls++;
    if (!saveShouldSucceed) {
      return false;
    }
    storage[id] = data;
    return true;
  }

  @override
  Future<T?> getWidgetData<T>(
    String id, {
    T? defaultValue,
    String? appGroupId,
  }) async {
    getCalls++;
    final value = storage[id];
    if (value is T) return value;
    return defaultValue;
  }

  @override
  Future<bool?> updateWidget({
    String? name,
    String? androidName,
    String? iOSName,
    String? qualifiedAndroidName,
  }) async {
    updateCalls++;
    return true;
  }

  @override
  Future<bool?> scheduleWidgetUpdates(
    List<DateTime> schedule, {
    String? name,
    String? androidName,
    String? qualifiedAndroidName,
  }) async => true;

  @override
  Future<bool?> cancelScheduledWidgetUpdates({
    String? name,
    String? androidName,
    String? qualifiedAndroidName,
  }) async => true;

  @override
  Stream<Uri?> get widgetClicked => const Stream<Uri?>.empty();

  @override
  Future<bool?> isRequestPinWidgetSupported() async => false;

  @override
  Future<void> requestPinWidget({
    String? name,
    String? androidName,
    String? qualifiedAndroidName,
  }) async {}

  @override
  Future<List<WidgetsKitInfo>> getInstalledWidgets() async => const [];

  @override
  Future<Uri?> initiallyLaunchedFromWidgetsKit() async => null;
}

class _StubAuthController extends CampusAuthController {
  _StubAuthController(this._initial);

  final CampusAuthState _initial;

  @override
  Future<CampusAuthState> build() async => _initial;
}

class _StubThosPendingController extends ThosPendingController {
  _StubThosPendingController(this._loader);

  final Future<ThosPendingData> Function() _loader;

  @override
  Future<ThosPendingData> build() => _loader();

  void emitData(ThosPendingData data) {
    state = AsyncData<ThosPendingData>(data);
  }
}

ProviderContainer _createContainer({
  required DateTime now,
  required _FakeWidgetsKitAdapter adapter,
  CampusAuthPhase authPhase = CampusAuthPhase.authenticated,
  _StubThosPendingController? thosController,
}) {
  final syncService = ThudoWidgetSyncService(
    adapter: adapter,
    clock: () => now,
    platformResolver: () => TargetPlatform.android,
    isWebOverride: false,
  );
  final authCtrl = _StubAuthController(
    CampusAuthState(phase: authPhase, username: '2024000001'),
  );
  return ProviderContainer(
    overrides: [
      thudoWidgetClockProvider.overrideWithValue(() => now),
      thudoWidgetSyncServiceProvider.overrideWithValue(syncService),
      thudoWidgetConfigStoreProvider.overrideWithValue(_MemoryConfigStore()),
      campusAuthProvider.overrideWith(() => authCtrl),
      if (thosController != null)
        thosPendingProvider.overrideWith(() => thosController),
    ],
  );
}

void main() {
  // 2026-12-17 10:00 CST = 2026-12-17T02:00:00Z
  final fixedNow = DateTime.utc(2026, 12, 17, 2, 0);

  test(
    'assembles ThosPendingData into snapshot campusStatus and registers active container',
    () async {
      final adapter = _FakeWidgetsKitAdapter();
      final thosCtrl = _StubThosPendingController(
        () async => const ThosPendingData(
          items: [
            ThosTaskData(
              id: 't1',
              title: '学籍异动审批',
              status: '待审批',
              node: '院系审核',
              date: '2026-12-17',
            ),
          ],
          reportedTodoCount: 3,
          complete: true,
          generatedAt: '2026-12-17T01:30:00Z',
          source: 'live',
          status: 'ok',
        ),
      );

      final container = _createContainer(
        now: fixedNow,
        adapter: adapter,
        thosController: thosCtrl,
      );
      addTearDown(container.dispose);

      // Before mounting coordinator, activeWidgetCoordinatorOrNull returns null
      expect(activeWidgetCoordinatorOrNull(container), isNull);

      final sub = container.listen(
        thudoWidgetCoordinatorProvider,
        (_, _) {},
        fireImmediately: true,
      );
      addTearDown(sub.close);

      // Let initial thosPendingProvider future resolve
      await container.read(thosPendingProvider.future);
      await Future<void>.delayed(Duration.zero);

      expect(activeWidgetCoordinatorOrNull(container), isNotNull);

      final status = container
          .read(thudoWidgetCoordinatorProvider)
          .snapshot
          .campusStatus;
      // Uses max(items.length=1, reportedTodoCount=3) => 3
      expect(status.thosPendingCount, 3);
      expect(
        status.thosUpdatedAtMs,
        DateTime.utc(2026, 12, 17, 1, 30).millisecondsSinceEpoch,
      );

      // Live update with 4 items overrides reportedTodoCount=2 -> 4
      thosCtrl.emitData(
        const ThosPendingData(
          items: [
            ThosTaskData(
              id: 'a',
              title: 'A',
              status: '待办',
              node: 'N',
              date: '2026-12-17',
            ),
            ThosTaskData(
              id: 'b',
              title: 'B',
              status: '待办',
              node: 'N',
              date: '2026-12-17',
            ),
            ThosTaskData(
              id: 'c',
              title: 'C',
              status: '待办',
              node: 'N',
              date: '2026-12-17',
            ),
            ThosTaskData(
              id: 'd',
              title: 'D',
              status: '待办',
              node: 'N',
              date: '2026-12-17',
            ),
          ],
          reportedTodoCount: 2,
          complete: true,
          generatedAt: '2026-12-17T01:45:00Z',
          source: 'live',
          status: 'ok',
        ),
      );
      await Future<void>.delayed(Duration.zero);

      expect(
        container
            .read(thudoWidgetCoordinatorProvider)
            .snapshot
            .campusStatus
            .thosPendingCount,
        4,
      );
    },
  );

  test(
    'assembles RegistrarExamReportModel and SemesterScheduleReport into schedule section',
    () async {
      final adapter = _FakeWidgetsKitAdapter();
      final container = _createContainer(now: fixedNow, adapter: adapter);
      addTearDown(container.dispose);

      final sub = container.listen(
        thudoWidgetCoordinatorProvider,
        (_, _) {},
        fireImmediately: true,
      );
      addTearDown(sub.close);

      await container.read(campusAuthProvider.future);
      await Future<void>.delayed(Duration.zero);
      final coordinator = container.read(
        thudoWidgetCoordinatorProvider.notifier,
      );

      // 1. Record semester schedule with a course today (2026-12-17 13:30-15:05 CST)
      coordinator.recordSemesterSchedule(
        const SemesterScheduleModel(
          semester: '2026-2027-1',
          stage: 'undergraduate',
          firstDay: '2026-09-14',
          lastDay: '2027-01-17',
          weekCount: 18,
          currentWeek: 14,
          generatedAt: '2026-12-17T01:50:00Z',
          source: 'live',
          status: 'ready',
          events: [
            ScheduleEventModel(
              id: 'course-1',
              title: '编译原理',
              kind: 'course',
              startsAt: '2026-12-17T05:30:00Z',
              endsAt: '2026-12-17T07:05:00Z',
              allDay: false,
              location: '六教 6A301',
            ),
          ],
        ),
      );

      var schedule = container
          .read(thudoWidgetCoordinatorProvider)
          .snapshot
          .schedule;
      expect(schedule.events.length, 1);
      expect(schedule.events.first.title, '编译原理');
      expect(schedule.events.first.location, '六教 6A301');

      // 2. Record RegistrarExamReportModel with valid upcoming exam (Dec 22),
      //    next-year Jan 5 exam (year rollover), and invalid date (Feb 30 skipped).
      coordinator.recordExamReport(
        const RegistrarExamReportModel(
          stage: 'undergraduate',
          examCount: 3,
          exams: [
            RegistrarExamModel(
              courseCode: '30240184',
              courseSequence: '01',
              courseName: '计算机组成原理',
              examMonth: 12,
              examDay: 22,
              examWeekday: '周二',
              examSession: '08:00-10:00',
              scheduleRaw: '第15周 周二 08:00-10:00',
              location: '六教 6A201',
            ),
            RegistrarExamModel(
              courseCode: '30240200',
              courseSequence: '01',
              courseName: '操作系统',
              examMonth: 1,
              examDay: 5,
              examWeekday: '周二',
              examSession: '14:30-16:30',
              scheduleRaw: '第17周 周二 14:30-16:30',
              location: '三教 3101',
            ),
            RegistrarExamModel(
              courseCode: 'INVALID',
              courseSequence: '01',
              courseName: '无效日期课程',
              examMonth: 2,
              examDay: 30,
              examWeekday: '周一',
              examSession: '08:00-10:00',
              scheduleRaw: '08:00-10:00',
              location: '未知',
            ),
          ],
          generatedAt: '2026-12-17T02:00:00Z',
          source: 'live',
          status: 'ready',
        ),
      );

      schedule = container
          .read(thudoWidgetCoordinatorProvider)
          .snapshot
          .schedule;
      // Preserves course-1 + adds 2 valid exams (invalid Feb 30 skipped)
      expect(schedule.events.length, 3);
      final examTitles = schedule.events
          .where((e) => e.kind == 'exam')
          .map((e) => e.title)
          .toList();
      expect(examTitles, containsAll(['计算机组成原理', '操作系统']));
      expect(examTitles, isNot(contains('无效日期课程')));

      final osExam = schedule.events.firstWhere((e) => e.title == '操作系统');
      expect(osExam.startLabel, '14:30');
      expect(osExam.endLabel, '16:30');
      expect(osExam.location, '三教 3101');
    },
  );

  test(
    'assembles ServiceGlanceData for campus_card, electricity, and usereg/tunet, and flushes to adapter',
    () async {
      final adapter = _FakeWidgetsKitAdapter();
      final container = _createContainer(now: fixedNow, adapter: adapter);
      addTearDown(container.dispose);

      final sub = container.listen(
        thudoWidgetCoordinatorProvider,
        (_, _) {},
        fireImmediately: true,
      );
      addTearDown(sub.close);

      await container.read(campusAuthProvider.future);
      await Future<void>.delayed(Duration.zero);
      final coordinator = container.read(
        thudoWidgetCoordinatorProvider.notifier,
      );

      coordinator.recordServiceGlance(
        'campus_card',
        const ServiceGlanceData(
          headline: '¥ 128.50',
          detail: '校园卡余额',
          source: 'live',
          status: 'ready',
          generatedAt: '2026-12-17T01:55:00Z',
        ),
      );
      coordinator.recordServiceGlance(
        'electricity',
        const ServiceGlanceData(
          headline: '64.2 度',
          detail: '紫荆 1 号楼 101',
          source: 'live',
          status: 'ready',
          generatedAt: '2026-12-17T01:56:00Z',
        ),
      );
      coordinator.recordServiceGlance(
        'usereg',
        const ServiceGlanceData(
          headline: '¥ 45.00',
          detail: '已用 18.5 GB · 2 台在线',
          source: 'live',
          status: 'ready',
          generatedAt: '2026-12-17T01:57:00Z',
        ),
      );

      final snapshot = container.read(thudoWidgetCoordinatorProvider).snapshot;
      expect(snapshot.campusStatus.campusCardBalance, 128.50);
      expect(snapshot.campusStatus.electricityRemain, 64.2);
      expect(snapshot.tunet.balanceYuan, 45.00);
      expect(snapshot.tunet.usedGb, 18.5);
      expect(snapshot.tunet.onlineDevices, 2);

      // Flush writes snapshot to adapter and updates lastSyncedAt
      await coordinator.flushNow(force: true);
      final syncedState = container.read(thudoWidgetCoordinatorProvider);
      expect(syncedState.isSyncing, isFalse);
      expect(syncedState.lastSyncedAt, isNotNull);
      expect(adapter.updateCalls, greaterThan(0));
    },
  );

  test(
    'ignores data updates while signed out and scrubs snapshot on clearCachedCampusData',
    () async {
      final adapter = _FakeWidgetsKitAdapter();
      final signedOutContainer = _createContainer(
        now: fixedNow,
        adapter: adapter,
        authPhase: CampusAuthPhase.signedOut,
      );
      addTearDown(signedOutContainer.dispose);

      final sub1 = signedOutContainer.listen(
        thudoWidgetCoordinatorProvider,
        (_, _) {},
        fireImmediately: true,
      );
      addTearDown(sub1.close);

      await signedOutContainer.read(campusAuthProvider.future);
      await Future<void>.delayed(Duration.zero);
      final signedOutCoordinator = signedOutContainer.read(
        thudoWidgetCoordinatorProvider.notifier,
      );
      signedOutCoordinator.recordServiceGlance(
        'campus_card',
        const ServiceGlanceData(
          headline: '¥ 99.00',
          detail: '校园卡余额',
          source: 'live',
          status: 'ready',
          generatedAt: '2026-12-17T01:55:00Z',
        ),
      );
      expect(
        signedOutContainer
            .read(thudoWidgetCoordinatorProvider)
            .snapshot
            .campusStatus
            .campusCardBalance,
        isNull,
      );

      // Authenticated coordinator -> record data -> clearCachedCampusData scrubs it
      final authAdapter = _FakeWidgetsKitAdapter();
      final authContainer = _createContainer(
        now: fixedNow,
        adapter: authAdapter,
        authPhase: CampusAuthPhase.authenticated,
      );
      addTearDown(authContainer.dispose);

      final sub2 = authContainer.listen(
        thudoWidgetCoordinatorProvider,
        (_, _) {},
        fireImmediately: true,
      );
      addTearDown(sub2.close);

      await authContainer.read(campusAuthProvider.future);
      await Future<void>.delayed(Duration.zero);
      final authCoordinator = authContainer.read(
        thudoWidgetCoordinatorProvider.notifier,
      );
      authCoordinator.recordCampusCard(balance: 88.8, updatedAt: fixedNow);
      expect(
        authContainer
            .read(thudoWidgetCoordinatorProvider)
            .snapshot
            .campusStatus
            .campusCardBalance,
        88.8,
      );

      await authCoordinator.clearCachedCampusData();
      expect(
        authContainer
            .read(thudoWidgetCoordinatorProvider)
            .snapshot
            .campusStatus
            .campusCardBalance,
        isNull,
      );
    },
  );

  test(
    'sets lastError and does not advance lastSyncedAt or contentKey when pushSnapshot returns false',
    () async {
      final adapter = _FakeWidgetsKitAdapter()..saveShouldSucceed = false;
      final container = _createContainer(now: fixedNow, adapter: adapter);
      addTearDown(container.dispose);

      final sub = container.listen(
        thudoWidgetCoordinatorProvider,
        (_, _) {},
        fireImmediately: true,
      );
      addTearDown(sub.close);

      await container.read(campusAuthProvider.future);
      await Future<void>.delayed(Duration.zero);
      final coordinator = container.read(
        thudoWidgetCoordinatorProvider.notifier,
      );

      await coordinator.flushNow(force: true);
      final failedState = container.read(thudoWidgetCoordinatorProvider);
      expect(failedState.isSyncing, isFalse);
      expect(failedState.lastError, '小组件数据写入失败，请稍后重试');
      expect(failedState.lastSyncedAt, isNull);

      // Re-enabling save allows a non-forced flush of the same snapshot to succeed.
      adapter.saveShouldSucceed = true;
      await coordinator.flushNow();
      final recoveredState = container.read(thudoWidgetCoordinatorProvider);
      expect(recoveredState.isSyncing, isFalse);
      expect(recoveredState.lastError, isNull);
      expect(recoveredState.lastSyncedAt, isNotNull);
    },
  );

  group('ThudoWidgetSyncService macOS shared-file-only safety (no TCC App Group loop)', () {
    late Directory tempDir;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('thudo_macos_widget_');
    });

    tearDown(() async {
      if (await tempDir.exists()) {
        await tempDir.delete(recursive: true);
      }
    });

    test(
      'macOS uses only the shared snapshot file, never touches App Group UserDefaults, and skips WidgetCenter reloads on write failure',
      () async {
        final sharedFile = File('${tempDir.path}/thudo_widget_snapshot_v1.json');
        final adapter = _FakeWidgetsKitAdapter();
        final service = ThudoWidgetSyncService(
          adapter: adapter,
          clock: () => fixedNow,
          platformResolver: () => TargetPlatform.macOS,
          isWebOverride: false,
          macOsSharedFileResolver: () async => sharedFile,
        );

        final personal = ThudoWidgetSnapshot(
          generatedAtMs: fixedNow.millisecondsSinceEpoch,
          authState: ThudoWidgetAuthState.authenticated,
          accountLabel: '2024000001',
          campusStatus: const ThudoWidgetCampusStatusSection(
            campusCardBalance: 120.0,
          ),
        );
        expect(await service.pushSnapshot(personal), isTrue);
        expect(adapter.setAppGroupIdCalls, 0);
        expect(adapter.saveCalls, 0);
        expect(adapter.getCalls, 0);
        expect(adapter.storage, isEmpty);
        expect(adapter.updateCalls, ThudoWidgetKind.values.length);

        final loadedPersonal = await service.loadSavedSnapshot();
        expect(loadedPersonal?.authState, ThudoWidgetAuthState.authenticated);
        expect(loadedPersonal?.campusStatus.campusCardBalance, 120.0);
        expect(adapter.getCalls, 0);

        // Shared file write/delete failure (path is a directory) -> false and no reload storm.
        final updatesBeforeFailure = adapter.updateCalls;
        final blockingDir = Directory('${tempDir.path}/blocking_dir');
        await blockingDir.create();
        final blockedService = ThudoWidgetSyncService(
          adapter: adapter,
          clock: () => fixedNow,
          platformResolver: () => TargetPlatform.macOS,
          isWebOverride: false,
          macOsSharedFileResolver: () async => File(blockingDir.path),
        );
        expect(await blockedService.clearForSignedOut(now: fixedNow), isFalse);
        expect(adapter.updateCalls, updatesBeforeFailure);
        expect(adapter.setAppGroupIdCalls, 0);
        expect(adapter.saveCalls, 0);

        // Clearing the shared file succeeds cleanly and scrubs personal data.
        expect(await service.clearForSignedOut(now: fixedNow), isTrue);
        final loaded = await service.loadSavedSnapshot();
        expect(loaded?.authState, ThudoWidgetAuthState.signedOut);
        expect(loaded?.campusStatus.campusCardBalance, isNull);
        expect(adapter.setAppGroupIdCalls, 0);
        expect(adapter.saveCalls, 0);
        expect(adapter.getCalls, 0);
      },
    );

    test(
      'loadSavedSnapshot on macOS ignores any stale legacy App Group storage',
      () async {
        final sharedFile = File('${tempDir.path}/thudo_widget_snapshot_v1.json');
        final adapter = _FakeWidgetsKitAdapter();
        final service = ThudoWidgetSyncService(
          adapter: adapter,
          clock: () => fixedNow,
          platformResolver: () => TargetPlatform.macOS,
          isWebOverride: false,
          macOsSharedFileResolver: () async => sharedFile,
        );

        final newerPersonal = ThudoWidgetSnapshot(
          generatedAtMs: fixedNow.millisecondsSinceEpoch + 60000,
          authState: ThudoWidgetAuthState.authenticated,
          accountLabel: '2024000001',
          campusStatus: const ThudoWidgetCampusStatusSection(
            campusCardBalance: 99.5,
          ),
        );
        final olderSignedOut = ThudoWidgetSnapshot.empty(
          now: fixedNow,
          authState: ThudoWidgetAuthState.signedOut,
        );

        // Even if adapter storage has a stale personal snapshot, macOS reads only shared file.
        await sharedFile.writeAsString(olderSignedOut.encode(), flush: true);
        adapter.storage[kThudoWidgetSnapshotKey] = newerPersonal.encode();
        final loadedA = await service.loadSavedSnapshot();
        expect(loadedA?.authState, ThudoWidgetAuthState.signedOut);
        expect(loadedA?.campusStatus.campusCardBalance, isNull);
        expect(adapter.getCalls, 0);

        // And a stale signedOut in adapter storage never shadows an authenticated macOS shared file.
        await sharedFile.writeAsString(newerPersonal.encode(), flush: true);
        adapter.storage[kThudoWidgetSnapshotKey] = olderSignedOut.encode();
        final loadedB = await service.loadSavedSnapshot();
        expect(loadedB?.authState, ThudoWidgetAuthState.authenticated);
        expect(loadedB?.campusStatus.campusCardBalance, 99.5);
        expect(adapter.getCalls, 0);
      },
    );

    test(
      'macOS entitlements and WidgetKit Swift snapshot loader forbid non-TeamID App Groups',
      () async {
        final entitlementsPaths = <String>[
          'macos/ThudoWidgets/ThudoWidgets.entitlements',
          'macos/Runner/Release.entitlements',
          'macos/Runner/DebugProfile.entitlements',
        ];
        for (final relPath in entitlementsPaths) {
          final file = File(relPath);
          expect(file.existsSync(), isTrue, reason: 'Missing $relPath');
          final content = await file.readAsString();
          expect(
            content.contains('com.apple.security.application-groups'),
            isFalse,
            reason:
                '$relPath must not declare com.apple.security.application-groups for ad-hoc macOS builds',
          );
          expect(
            content.contains('group.io.github.canxin121.thudo'),
            isFalse,
            reason: '$relPath must not reference iOS-style group.* App Group',
          );
        }

        final macSnapshot = await File(
          'macos/ThudoWidgets/ThudoWidgetSnapshot.swift',
        ).readAsString();
        final iosSnapshot = await File(
          'ios/ThudoWidgets/ThudoWidgetSnapshot.swift',
        ).readAsString();
        expect(
          macSnapshot,
          iosSnapshot,
          reason: 'macOS and iOS ThudoWidgetSnapshot.swift must stay in sync',
        );
        expect(
          macSnapshot.contains('#if !os(macOS)\n    private static func loadFromAppGroupDefaults()'),
          isTrue,
          reason: 'loadFromAppGroupDefaults must be compiled out on macOS',
        );
      },
    );
  });
}
