import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:thudo/core/core.dart';
import 'package:thudo/core/service_data_sync.dart';
import 'package:thudo/data/thukit_workspace_models.dart';
import 'package:thudo/features/services/library_booking_records.dart';
import 'package:thudo/state/thukit_campus_life_extra_controller.dart';
import 'package:thukit/library_room.dart' as library_room;

void main() {
  final fixedNow = DateTime(2026, 12, 18, 15, 0);

  group('Personal seat reservation partitioning & cancel state', () {
    test('partitions active/checked-in vs completed/cancelled/expired', () {
      const upcomingCancellable = LibraryReservation(
        selector: 'res-0',
        position: '人文馆二层东区 012',
        time: '2026-12-18 16:00-20:00',
        status: '预约成功',
      );
      const checkedIn = LibraryReservation(
        selector: 'res-1',
        position: '北馆三层 088',
        time: '2026-12-18 14:00-18:00',
        status: '已签到',
      );
      const missingSelector = LibraryReservation(
        selector: null,
        position: '西馆一层 005',
        time: '2026-12-18 17:00-21:00',
        status: '待签到',
      );
      const cancelled = LibraryReservation(
        selector: null,
        position: '人文馆一层 001',
        time: '2026-12-17 09:00-12:00',
        status: '已取消',
      );
      const ended = LibraryReservation(
        selector: null,
        position: '北馆四层 102',
        time: '2026-12-16 14:00-18:00',
        status: '已结束',
      );
      const expiredByTime = LibraryReservation(
        selector: null,
        position: '老馆 009',
        time: '2026-12-18 08:00-11:00',
        status: '',
      );

      final partition = partitionLibrarySeatReservations(
        const [
          upcomingCancellable,
          checkedIn,
          missingSelector,
          cancelled,
          ended,
          expiredByTime,
        ],
        now: fixedNow,
      );

      expect(partition.inProgress, hasLength(3));
      expect(partition.ended, hasLength(3));

      final upcomingState = librarySeatCancelState(
        upcomingCancellable,
        now: fixedNow,
      );
      expect(upcomingState.canCancel, isTrue);

      final checkedInState = librarySeatCancelState(checkedIn, now: fixedNow);
      expect(checkedInState.canCancel, isFalse);
      expect(checkedInState.disabledReason, contains('已签到'));

      final missingSelectorState = librarySeatCancelState(
        missingSelector,
        now: fixedNow,
      );
      expect(missingSelectorState.canCancel, isFalse);
      expect(missingSelectorState.disabledReason, contains('取消凭证'));
    });
  });

  group('Study room reservation partitioning & cancel state', () {
    test('partitions upcoming/in-use vs ended/cancelled and checks cancel capability', () {
      final upcomingCancellable = library_room.LibraryRoomRecord(
        name: '论文讨论',
        deviceName: 'G201 研讨间',
        kindName: '李文正馆研读间',
        date: '2026-12-18',
        beginTime: '17:00',
        endTime: '19:00',
        members: const [library_room.LibraryRoomMember(name: '张三')],
        uuid: '12345678-1234-1234-1234-1234567890ab',
        status: 1027,
      );
      final missingUuid = library_room.LibraryRoomRecord(
        name: '无凭证研讨',
        deviceName: 'G202 研讨间',
        kindName: '李文正馆研读间',
        date: '2026-12-18',
        beginTime: '18:00',
        endTime: '20:00',
        members: const [],
        uuid: null,
        status: 1027,
      );
      final alreadyStarted = library_room.LibraryRoomRecord(
        name: '正在进行',
        deviceName: 'G203 研讨间',
        kindName: '李文正馆研读间',
        date: '2026-12-18',
        beginTime: '14:00',
        endTime: '16:00',
        members: const [],
        uuid: 'aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee',
        status: 1093,
      );
      final pastEnded = library_room.LibraryRoomRecord(
        name: '昨日研讨',
        deviceName: 'G204 研讨间',
        kindName: '李文正馆研读间',
        date: '2026-12-17',
        beginTime: '10:00',
        endTime: '12:00',
        members: const [],
        uuid: 'bbbbbbbb-cccc-dddd-eeee-ffffffffffff',
      );
      final cancelled = library_room.LibraryRoomRecord(
        name: '已取消研讨',
        deviceName: 'G205 研讨间',
        kindName: '李文正馆研读间',
        date: '2026-12-19',
        beginTime: '10:00',
        endTime: '12:00',
        members: const [],
        status: 1057,
      );

      final partition = partitionLibraryRoomRecords(
        [upcomingCancellable, missingUuid, alreadyStarted, pastEnded, cancelled],
        now: fixedNow,
      );

      expect(partition.inProgress, hasLength(3));
      expect(partition.ended, hasLength(2));

      expect(
        libraryRoomCancelState(upcomingCancellable, now: fixedNow).canCancel,
        isTrue,
      );
      expect(
        libraryRoomCancelState(missingUuid, now: fixedNow).canCancel,
        isFalse,
      );
      expect(
        libraryRoomCancelState(alreadyStarted, now: fixedNow).canCancel,
        isFalse,
      );
      expect(
        libraryRoomRecordStatusLabel(cancelled, now: fixedNow),
        '已取消',
      );
      expect(
        libraryRoomRecordStatusLabel(pastEnded, now: fixedNow),
        '已结束',
      );
      expect(
        libraryRoomRecordStatusLabel(alreadyStarted, now: fixedNow),
        '使用中',
      );
    });
  });

  group('LibraryUnifiedBookingRecordsView widget tests', () {
    testWidgets(
      'renders 进行中 vs 已结束 sections with enabled and disabled cancel buttons and cancels with sync notification',
      (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = const Size(900, 1200);
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final seatItems = <LibraryReservation>[
          const LibraryReservation(
            selector: 'res-active',
            position: '人文馆二层 012',
            time: '2026-12-18 16:00-20:00',
            status: '预约成功',
          ),
          const LibraryReservation(
            selector: 'res-checked-in',
            position: '北馆三层 088',
            time: '2026-12-18 14:00-18:00',
            status: '已签到',
          ),
          const LibraryReservation(
            selector: null,
            position: '西馆一层 001',
            time: '2026-12-17 09:00-12:00',
            status: '已结束',
          ),
        ];

        final roomItems = <library_room.LibraryRoomRecord>[
          library_room.LibraryRoomRecord(
            name: '组会讨论',
            deviceName: 'G201 研讨间',
            kindName: '李文正馆研读间',
            date: '2026-12-18',
            beginTime: '17:00',
            endTime: '19:00',
            members: const [library_room.LibraryRoomMember(name: '张三')],
            uuid: '12345678-1234-1234-1234-1234567890ab',
            status: 1027,
          ),
          library_room.LibraryRoomRecord(
            name: '无凭证预约',
            deviceName: 'G202 研讨间',
            kindName: '李文正馆研读间',
            date: '2026-12-18',
            beginTime: '18:00',
            endTime: '20:00',
            members: const [],
            uuid: null,
            status: 1027,
          ),
          library_room.LibraryRoomRecord(
            name: '历史研讨',
            deviceName: 'G204 研讨间',
            kindName: '李文正馆研读间',
            date: '2026-12-17',
            beginTime: '10:00',
            endTime: '12:00',
            members: const [],
          ),
        ];

        final cancelledSeatSelectors = <String>[];
        final cancelledRooms = <String>[];
        var loadCalls = 0;

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              libraryRoomRecordsProvider.overrideWith(
                (ref) async => roomItems,
              ),
            ],
            child: MaterialApp(
              theme: ThudoTheme.light(),
              home: FTheme(
                data: FTheme.neutral.light.desktop,
                platform: FPlatformVariant.macOS,
                child: Scaffold(
                  body: LibraryUnifiedBookingRecordsView(
                    now: fixedNow,
                    loadSeatReservations: () async {
                      loadCalls++;
                      return LibraryReservations(
                        reservations: List<LibraryReservation>.of(seatItems),
                        generatedAt: '2026-12-18T15:00:00Z',
                        source: 'live',
                        status: 'ok',
                      );
                    },
                    cancelSeatReservation: (item) async {
                      cancelledSeatSelectors.add(item.selector!);
                      seatItems.removeWhere((e) => e.selector == item.selector);
                    },
                    onCancelRoom: (context, record) async {
                      cancelledRooms.add(record.deviceName);
                      return true;
                    },
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Section headers and counts (4 in-progress: 2 seats + 2 rooms; 2 ended: 1 seat + 1 room)
        expect(
          find.byKey(const ValueKey('library-unified-section-in-progress')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('library-unified-section-ended')),
          findsOneWidget,
        );
        expect(find.text('进行中'), findsOneWidget);
        expect(find.text('已结束'), findsAtLeastNWidgets(1));
        expect(find.text('4'), findsOneWidget);
        expect(find.text('2'), findsOneWidget);

        // Cancellable seat button is enabled
        final activeSeatBtnFinder = find.byKey(
          const ValueKey('library-reservation-cancel-res-active'),
        );
        expect(activeSeatBtnFinder, findsOneWidget);
        final activeSeatBtn = tester.widget<OutlinedButton>(
          activeSeatBtnFinder,
        );
        expect(activeSeatBtn.onPressed, isNotNull);

        // Checked-in seat button is visibly disabled (onPressed == null) with '不可取消'
        final checkedInSeatBtnFinder = find.byKey(
          const ValueKey('library-reservation-cancel-res-checked-in'),
        );
        expect(checkedInSeatBtnFinder, findsOneWidget);
        final checkedInSeatBtn = tester.widget<OutlinedButton>(
          checkedInSeatBtnFinder,
        );
        expect(checkedInSeatBtn.onPressed, isNull);

        // Cancellable room button is enabled
        final activeRoomBtnFinder = find.byKey(
          const ValueKey('library-room-cancel-G201 研讨间-2026-12-18-17:00'),
        );
        expect(activeRoomBtnFinder, findsOneWidget);
        final activeRoomBtn = tester.widget<OutlinedButton>(
          activeRoomBtnFinder,
        );
        expect(activeRoomBtn.onPressed, isNotNull);

        // Non-cancellable room button (missing uuid) is disabled
        final nonCancellableRoomBtnFinder = find.byKey(
          const ValueKey('library-room-cancel-G202 研讨间-2026-12-18-18:00'),
        );
        expect(nonCancellableRoomBtnFinder, findsOneWidget);
        final nonCancellableRoomBtn = tester.widget<OutlinedButton>(
          nonCancellableRoomBtnFinder,
        );
        expect(nonCancellableRoomBtn.onPressed, isNull);
        expect(find.text('不可取消'), findsNWidgets(2));

        // Ended records have NO cancel button
        expect(
          find.byKey(
            const ValueKey(
              'library-reservation-cancel-西馆一层 001-2026-12-17 09:00-12:00',
            ),
          ),
          findsNothing,
        );
        expect(
          find.byKey(
            const ValueKey('library-room-cancel-G204 研讨间-2026-12-17-10:00'),
          ),
          findsNothing,
        );

        // Trigger seat cancellation -> confirmation dialog -> invokes cancel + sync bus + reload
        final revBeforeSeatCancel = ServiceDataSyncBus.instance.revisionOf(
          'library',
        );
        await tester.tap(activeSeatBtnFinder);
        await tester.pumpAndSettle();
        expect(find.text('确认取消预约'), findsOneWidget);

        await tester.tap(
          find.byKey(const ValueKey('library-reservation-cancel-confirm')),
        );
        await tester.pumpAndSettle();

        expect(cancelledSeatSelectors, ['res-active']);
        expect(loadCalls, greaterThanOrEqualTo(2));
        expect(
          ServiceDataSyncBus.instance.revisionOf('library'),
          greaterThan(revBeforeSeatCancel),
        );

        // Trigger room cancellation -> invokes handler + sync bus
        final revBeforeRoomCancel = ServiceDataSyncBus.instance.revisionOf(
          'campus_library_rooms',
        );
        await tester.tap(activeRoomBtnFinder);
        await tester.pumpAndSettle();

        expect(cancelledRooms, ['G201 研讨间']);
        expect(
          ServiceDataSyncBus.instance.revisionOf('campus_library_rooms'),
          greaterThan(revBeforeRoomCancel),
        );
      },
    );
  });
}
