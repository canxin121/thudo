import 'dart:io';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:forui/forui.dart';
import 'package:thudo/app.dart';
import 'package:thudo/core/core.dart';
import 'package:thudo/data/campus_runtime.dart';
import 'package:thudo/data/residence_preferences.dart';
import 'package:thudo/features/campus_life_extra/campus_life_extra_page.dart';
import 'package:thudo/features/learn_files/learn_course_files_dialog.dart';
import 'package:thudo/features/services/laundry_page.dart';
import 'package:thudo/src/rust/api/runtime.dart' as runtime_api;
import 'package:thudo/src/rust/library_read.dart' show LibrarySeatDto;
import 'package:thudo/state/campus_auth_controller.dart';
import 'package:thudo/state/residence_preferences_controller.dart';
import 'package:thudo/state/thukit_campus_life_extra_controller.dart';
import 'package:thudo/state/thukit_laundry_controller.dart';
import 'package:thukit/laundry.dart' as sdk;
import 'package:thukit/library_room.dart' as library_room;
import 'package:thukit/water.dart' as water;

class _FakeSafeRoomRuntime
    implements CampusRuntimeGateway, SafeCampusActionsRuntimeGateway {
  final List<Map<String, Object?>> reserveCalls = [];

  @override
  Future<runtime_api.LibraryRoomBookResultDto> reserveLibraryRoom({
    required BigInt deviceId,
    required BigInt applicantAccNo,
    required String beginTime,
    required String endTime,
    required String topic,
    String? memo,
    required List<BigInt> memberAccNos,
  }) async {
    reserveCalls.add({
      'deviceId': deviceId,
      'applicantAccNo': applicantAccNo,
      'beginTime': beginTime,
      'endTime': endTime,
      'topic': topic,
      'memo': memo,
      'memberAccNos': memberAccNos,
    });
    return const runtime_api.LibraryRoomBookResultDto(
      uuid: 'new-room-uuid-1',
      generatedAt: '2026-12-13T11:00:00+08:00',
      source: 'live',
      status: 'ready',
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _InMemoryLaundryFavoritesStore extends LaundryFavoriteBuildingsStore {
  List<LaundryBuildingPreference> saved = const [];

  @override
  Future<List<LaundryBuildingPreference>> load() async => saved;

  @override
  Future<void> save(List<LaundryBuildingPreference> favorites) async {
    saved = List<LaundryBuildingPreference>.unmodifiable(favorites);
  }
}

class _FakeResidenceController extends ResidencePreferencesController {
  _FakeResidenceController(this._initial);

  final ResidencePreferences _initial;

  @override
  Future<ResidencePreferences> build() async => _initial;
}

class _FakeClassroomGateway implements ClassroomRuntimeGateway {
  @override
  Future<List<ClassroomBuilding>> loadClassroomBuildings() async => [
    const ClassroomBuilding(name: '第六教学楼', weekNumber: 12),
  ];

  @override
  Future<ClassroomStateResult> loadClassroomState({
    required int buildingIndex,
    required int weekNumber,
  }) async => ClassroomStateResult(
    validWeekNumbers: Uint32List.fromList([12]),
    currentWeekNumber: 12,
    datesOfCurrentWeek: const ['2026-12-14'],
    classroomStates: const [
      // Period 1 occupied, Period 2 free
      ClassroomState(
        name: '六教 6A101',
        statuses: ['occupied', 'free', 'occupied', 'occupied', 'free', 'free'],
      ),
      // Period 1 free, Period 2 occupied
      ClassroomState(
        name: '六教 6A102',
        statuses: ['free', 'occupied', 'free', 'free', 'free', 'free'],
      ),
    ],
  );
}

class _FakeSocketLibraryGateway
    implements CampusReadRuntimeGateway, LibrarySeatActionsRuntimeGateway {
  int socketStatusCalls = 0;

  @override
  Future<LibraryAreaTree> loadLibraryAreaTree() async => LibraryAreaTree(
    areas: [
      LibraryArea(
        id: BigInt.from(101),
        name: '北馆二层',
        isValid: true,
        childAreas: const [],
      ),
    ],
  );

  @override
  Future<LibraryDaySegments> loadLibraryDaySegments({
    required BigInt sectionId,
  }) async => LibraryDaySegments(
    segments: [
      LibraryDaySegment(
        id: BigInt.from(202),
        day: '2026-12-13',
        startTime: '08:00',
        endTime: '22:00',
      ),
    ],
  );

  @override
  Future<LibrarySeatAvailability> loadLibrarySeats({
    required BigInt areaId,
    required BigInt segmentId,
    required String day,
    required String startTime,
    required String endTime,
  }) async => LibrarySeatAvailability(
    seats: [
      LibrarySeatDto(
        id: BigInt.from(301),
        name: 'B-01',
        status: 1,
        areaType: 1,
        isValid: true,
      ),
      LibrarySeatDto(
        id: BigInt.from(302),
        name: 'B-02',
        status: 1,
        areaType: 1,
        isValid: true,
      ),
    ],
  );

  @override
  Future<LibrarySocketStatuses> loadLibrarySocketStatus({
    required BigInt sectionId,
  }) async {
    socketStatusCalls++;
    return LibrarySocketStatuses(
      records: [
        LibrarySocketStatusRecord(
          seatId: BigInt.from(301),
          status: LibrarySocketState.available,
        ),
        LibrarySocketStatusRecord(
          seatId: BigInt.from(302),
          status: LibrarySocketState.unavailable,
        ),
      ],
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeLearnFilesGateway implements LearnFilesRuntimeGateway {
  @override
  Future<LearnFileList> loadLearnFiles({required String courseId}) async =>
      LearnFileList(
        courseId: courseId,
        files: const [
          LearnFile(
            id: 'f-1',
            title: '第一讲讲义',
            suggestedFilename: 'lecture1.pdf',
            description: '课程讲义',
            size: '1.2 MB',
            uploadedAt: '2026-12-10',
            fileType: 'pdf',
            categorySelector: null,
          ),
        ],
        complete: true,
        generatedAt: '2026-12-13T10:00:00Z',
        source: 'live',
        status: 'ready',
      );

  @override
  Future<LearnFileCategoryList> loadLearnFileCategories({
    required String courseId,
  }) async => LearnFileCategoryList(
    courseId: courseId,
    categories: const [],
    generatedAt: '2026-12-13T10:00:00Z',
    source: 'live',
    status: 'ready',
  );

  @override
  Future<LearnFileDownload> downloadLearnFile({
    required String courseId,
    required String fileId,
    required String outputPath,
  }) async => LearnFileDownload(
    courseId: courseId,
    fileId: fileId,
    bytesWritten: BigInt.from(2048),
    generatedAt: '2026-12-13T10:00:00Z',
    source: 'live',
    status: 'ready',
  );
}

void main() {
  group('1. Library Room Native Reserve & Dorm Water Guide', () {
    testWidgets(
      'opens centered AlertDialog, calls reserveLibraryRoom, refreshes records, and retains WebView fallback',
      (tester) async {
        final runtime = _FakeSafeRoomRuntime();
        var recordsFetchCount = 0;

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              campusRuntimeProvider.overrideWith((ref) async => runtime),
              libraryRoomCatalogProvider.overrideWith(
                (ref) async => library_room.LibraryRoomCatalog(
                  roomCount: 1,
                  kinds: [
                    library_room.LibraryRoomKind(
                      kindId: BigInt.from(11),
                      kindName: '多人研讨间',
                      rooms: [
                        library_room.LibraryRoom(
                          deviceId: BigInt.from(9001),
                          name: '北馆 302',
                          minReserveMinutes: BigInt.from(30),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              libraryRoomRecordsProvider.overrideWith((ref) async {
                recordsFetchCount++;
                return const [];
              }),
            ],
            child: MaterialApp(
              theme: ThudoTheme.light(),
              home: const LibraryRoomsPage(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(recordsFetchCount, 1);
        expect(
          find.byKey(ValueKey('library-room-web-reserve-${BigInt.from(11)}')),
          findsOneWidget,
        );

        await tester.tap(
          find.byKey(ValueKey('library-room-native-reserve-${BigInt.from(11)}')),
        );
        await tester.pumpAndSettle();

        expect(find.byType(AlertDialog), findsOneWidget);

        await tester.enterText(
          find.byKey(const ValueKey('library-room-reserve-topic')),
          '编译原理讨论',
        );
        await tester.enterText(
          find.byKey(const ValueKey('library-room-reserve-applicant')),
          '20240001',
        );
        await tester.enterText(
          find.byKey(const ValueKey('library-room-reserve-members')),
          '20240002, 20240003',
        );
        await tester.enterText(
          find.byKey(const ValueKey('library-room-reserve-memo')),
          '需要白板',
        );

        await tester.tap(
          find.byKey(const ValueKey('library-room-reserve-confirm')),
        );
        await tester.pump();
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 50)),
        );
        await tester.pumpAndSettle();

        expect(runtime.reserveCalls, hasLength(1));
        final call = runtime.reserveCalls.single;
        expect(call['deviceId'], BigInt.from(9001));
        expect(call['applicantAccNo'], BigInt.from(20240001));
        expect(call['topic'], '编译原理讨论');
        expect(call['memo'], '需要白板');
        expect(call['memberAccNos'], [
          BigInt.from(20240002),
          BigInt.from(20240003),
        ]);
        expect(call['beginTime'].toString(), endsWith(' 14:00'));
        expect(call['endTime'].toString(), endsWith(' 16:00'));
        expect(recordsFetchCount, 2);
      },
    );

    testWidgets('DormWaterPage displays ordering guide card', (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            waterBrandsProvider.overrideWith(
              (ref) async => const [
                water.WaterBrandOption(key: '1', label: '燕京矿泉水'),
              ],
            ),
          ],
          child: MaterialApp(
            theme: ThudoTheme.light(),
            home: const DormWaterPage(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey('dorm-water-guide-card')),
        findsOneWidget,
      );
      expect(find.text('订水指引'), findsOneWidget);
    });
  });

  group('2. Laundry Favorite Buildings & Idle Filter', () {
    test('persists favorites JSON and pins starred buildings to top', () async {
      final tempDir = await Directory.systemTemp.createTemp(
        'thudo_laundry_fav_test_',
      );
      addTearDown(() async {
        if (await tempDir.exists()) {
          await tempDir.delete(recursive: true);
        }
      });

      final store = LaundryFavoriteBuildingsStore(
        directoryProvider: () async => tempDir,
      );
      const b1 = LaundryBuildingPreference(
        provider: 'jieli',
        buildingId: 'b-1',
        buildingName: '紫荆1号楼',
      );
      const b2 = LaundryBuildingPreference(
        provider: 'jieli',
        buildingId: 'b-2',
        buildingName: '紫荆2号楼',
      );
      const b3 = LaundryBuildingPreference(
        provider: 'jieli',
        buildingId: 'b-3',
        buildingName: '紫荆3号楼',
      );

      await store.save([b3, b1]);
      final reloaded = await store.load();
      expect(reloaded, [b3, b1]);

      final sorted = sortLaundryBuildingsPinnedFavorites([b1, b2, b3], reloaded);
      expect(sorted, [b3, b1, b2]);
    });

    testWidgets(
      'toggles star favorite, shows summary badge, and filters only idle machines',
      (tester) async {
        final store = _InMemoryLaundryFavoritesStore();
        const residence = ResidencePreferences(
          laundryBuilding: LaundryBuildingPreference(
            provider: 'jieli',
            buildingId: 'building-17',
            buildingName: '紫荆1号楼洗衣房',
          ),
        );
        final report = sdk.LaundryRoomsReport(
          provider: 'jieli',
          rooms: [
            sdk.LaundryRoom(
              name: '一层',
              machines: const [
                sdk.LaundryMachine(
                  name: '01 号机',
                  kind: '洗衣机',
                  room: '东侧',
                  status: sdk.LaundryStatus.idle,
                  etaMinutes: null,
                ),
                sdk.LaundryMachine(
                  name: '02 号机',
                  kind: '洗衣机',
                  room: '西侧',
                  status: sdk.LaundryStatus.working,
                  etaMinutes: 20,
                ),
              ],
            ),
          ],
          failedCategories: const [],
          fetchedAt: DateTime.utc(2026, 12, 13, 3, 0),
        );

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              residencePreferencesProvider.overrideWith(
                () => _FakeResidenceController(residence),
              ),
              preferredLaundryRoomsProvider.overrideWith((ref) async => report),
            ],
            child: MaterialApp(
              theme: ThudoTheme.light(),
              home: LaundryPage(favoritesStore: store),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('空闲 1 / 运行中 1 / 总计 2'), findsOneWidget);
        expect(find.text('01 号机'), findsOneWidget);
        expect(find.text('02 号机'), findsOneWidget);

        // Star current building
        await tester.tap(find.byKey(const ValueKey('laundry-favorite-toggle')));
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('laundry-favorites-bar')),
          findsOneWidget,
        );
        expect((await store.load()).length, 1);

        // Filter only idle
        await tester.tap(find.byKey(const ValueKey('laundry-only-idle-filter')));
        await tester.pumpAndSettle();
        expect(find.text('01 号机'), findsOneWidget);
        expect(find.text('02 号机'), findsNothing);
      },
    );
  });

  group('3. Empty Classroom Free-Now Filter & Library Socket Status', () {
    test('maps Tsinghua standard 1-6 periods accurately', () {
      expect(currentTsinghuaClassPeriod(DateTime(2026, 12, 14, 8, 30)), 1);
      expect(currentTsinghuaClassPeriod(DateTime(2026, 12, 14, 10, 30)), 2);
      expect(currentTsinghuaClassPeriod(DateTime(2026, 12, 14, 14, 0)), 3);
      expect(currentTsinghuaClassPeriod(DateTime(2026, 12, 14, 15, 30)), 4);
      expect(currentTsinghuaClassPeriod(DateTime(2026, 12, 14, 17, 30)), 5);
      expect(currentTsinghuaClassPeriod(DateTime(2026, 12, 14, 20, 0)), 6);
      expect(currentTsinghuaClassPeriod(DateTime(2026, 12, 14, 12, 30)), isNull);
      expect(currentTsinghuaClassPeriod(DateTime(2026, 12, 14, 22, 30)), isNull);
    });

    testWidgets(
      'WorkspaceClassroomView filters free-now rooms for current period and toggles back to all',
      (tester) async {
        addTearDown(() => tester.binding.setSurfaceSize(null));
        await tester.binding.setSurfaceSize(const Size(1024, 900));
        await tester.pumpWidget(
          MaterialApp(
            theme: ThudoTheme.light(),
            home: Scaffold(
              body: WorkspaceClassroomView(
                runtimeFuture: Future.value(_FakeClassroomGateway()),
                onSessionChanged: () {},
                onSessionExpired: () {},
                nowProvider: () => DateTime(2026, 12, 14, 10, 30), // Period 2
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('此刻空闲 · 第2大节（1）'), findsOneWidget);
        expect(find.text('六教 6A101'), findsOneWidget);
        final listScrollable = find.descendant(
          of: find.byType(ListView),
          matching: find.byType(Scrollable),
        ).first;
        await tester.scrollUntilVisible(
          find.text('六教 6A102'),
          200,
          scrollable: listScrollable,
        );
        expect(find.text('六教 6A102'), findsOneWidget);

        await tester.scrollUntilVisible(
          find.byKey(const ValueKey('classroom-free-now-chip')),
          -200,
          scrollable: listScrollable,
        );
        await tester.tap(find.byKey(const ValueKey('classroom-free-now-chip')));
        await tester.pumpAndSettle();

        expect(find.text('六教 6A101'), findsOneWidget);
        expect(find.text('六教 6A102'), findsNothing);

        await tester.tap(
          find.byKey(const ValueKey('classroom-show-all-button')),
        );
        await tester.pumpAndSettle();

        expect(find.text('六教 6A101'), findsOneWidget);
        await tester.scrollUntilVisible(
          find.text('六教 6A102'),
          200,
          scrollable: listScrollable,
        );
        expect(find.text('六教 6A102'), findsOneWidget);
      },
    );

    testWidgets(
      'WorkspaceLibrarySeatView loads and refreshes socket statuses via loadLibrarySocketStatus',
      (tester) async {
        final gateway = _FakeSocketLibraryGateway();

        await tester.pumpWidget(
          MaterialApp(
            theme: ThudoTheme.light(),
            home: Scaffold(
              body: WorkspaceLibrarySeatView(
                runtimeFuture: Future.value(gateway),
                onSessionChanged: () {},
                onSessionExpired: () {},
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(gateway.socketStatusCalls, 1);
        expect(find.text('插座状态：可用 1 · 不可用 1（共 2 条记录）'), findsOneWidget);

        await tester.tap(find.byKey(const ValueKey('library-socket-refresh')));
        await tester.pumpAndSettle();

        expect(gateway.socketStatusCalls, 2);
      },
    );
  });

  group('4. Learn Course Files Open & Copy Path After Download', () {
    testWidgets(
      'shows open-file and copy-path buttons after saving and invokes opener',
      (tester) async {
        final openedPaths = <String>[];
        String? copiedClipboardText;
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(SystemChannels.platform, (call) async {
              if (call.method == 'Clipboard.setData') {
                final args = call.arguments as Map<dynamic, dynamic>;
                copiedClipboardText = args['text'] as String?;
              }
              return null;
            });
        addTearDown(() {
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
              .setMockMethodCallHandler(SystemChannels.platform, null);
        });

        await tester.pumpWidget(
          MaterialApp(
            theme: ThudoTheme.light(),
            builder: (context, child) =>
                FTheme(data: FTheme.neutral.light.desktop, child: child!),
            home: Scaffold(
              body: LearnCourseFilesDialog(
                course: const LearnCourse(
                  courseId: 'c-1',
                  title: '软件工程',
                ),
                gateway: _FakeLearnFilesGateway(),
                onSessionExpired: () {},
                savePathPicker: (_) async => '/tmp/lecture1.pdf',
                fileOpener: (path) async {
                  openedPaths.add(path);
                  return true;
                },
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.byTooltip('保存 第一讲讲义'));
        await tester.pumpAndSettle();

        expect(
          find.byKey(const ValueKey<String>('learn-files-open-saved')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey<String>('learn-files-copy-path')),
          findsOneWidget,
        );

        await tester.tap(
          find.byKey(const ValueKey<String>('learn-files-open-saved')),
        );
        await tester.pumpAndSettle();
        expect(openedPaths, ['/tmp/lecture1.pdf']);

        await tester.tap(
          find.byKey(const ValueKey<String>('learn-files-copy-path')),
        );
        await tester.pumpAndSettle();
        expect(copiedClipboardText, '/tmp/lecture1.pdf');
      },
    );
  });
}
