import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:thudo/app.dart';
import 'package:thudo/core/core.dart';
import 'package:thudo/data/campus_runtime.dart';
import 'package:thudo/src/rust/library_read.dart'
    show LibrarySeatWithSocketDto;

class _FakeLibrarySeatHierarchyGateway
    implements
        CampusReadRuntimeGateway,
        LibraryDirectoryResultRuntimeGateway,
        LibrarySeatDirectoryRuntimeGateway,
        LibrarySeatBrowseRuntimeGateway,
        SwrPolicyRuntimeGateway {
  _FakeLibrarySeatHierarchyGateway({this.failFirstSectionRead = false});

  final bool failFirstSectionRead;

  int cacheAreaTreeCalls = 0;
  int liveAreaTreeResultCalls = 0;
  int fallbackAreaTreeCalls = 0;
  int floorCalls = 0;
  int sectionCalls = 0;
  int segmentCalls = 0;
  int seatCalls = 0;
  int socketStatusCalls = 0;
  final List<String> callOrder = <String>[];

  @override
  Future<LibraryAreaTreeResult> loadLibraryAreaTreeWithPolicy(
    RuntimeReadPolicy policy,
  ) async {
    expect(policy, RuntimeReadPolicy.cacheOnly);
    cacheAreaTreeCalls++;
    callOrder.add('area-cache');
    return LibraryAreaTreeResult(
      areas: [
        LibraryArea(
          id: BigInt.from(1),
          name: '北馆',
          isValid: true,
          childAreas: const [],
        ),
        LibraryArea(
          id: BigInt.from(2),
          name: '西馆',
          isValid: true,
          childAreas: const [],
        ),
      ],
      generatedAt: DateTime.now().toUtc().toIso8601String(),
      source: 'cache',
      status: 'ready',
    );
  }

  @override
  Future<LibraryAreaTreeResult> loadLibraryAreaTreeResult() async {
    liveAreaTreeResultCalls++;
    callOrder.add('area-live');
    throw StateError('should not fetch live area tree when cache is fresh');
  }

  @override
  Future<LibraryAreaTree> loadLibraryAreaTree() async {
    fallbackAreaTreeCalls++;
    callOrder.add('area-fallback');
    throw StateError('should not fetch fallback area tree when cache is fresh');
  }

  @override
  Future<LibraryAreaTree> loadLibraryFloors({required BigInt libraryId}) async {
    floorCalls++;
    callOrder.add('floors:$libraryId');
    return LibraryAreaTree(
      areas: [
        LibraryArea(
          id: BigInt.from(11),
          name: '二层',
          isValid: true,
          childAreas: const [],
        ),
      ],
    );
  }

  @override
  Future<LibraryAreaTree> loadLibrarySectionsForDay({
    required BigInt floorId,
    required int dayOffset,
  }) async {
    sectionCalls++;
    callOrder.add('sections:$floorId:$dayOffset');
    if (failFirstSectionRead && sectionCalls == 1) {
      throw StateError('登录恢复权限暂时不可读，已暂停在线请求，请稍后重试');
    }
    return LibraryAreaTree(
      areas: [
        LibraryArea(
          id: BigInt.from(111),
          name: '二层东区',
          isValid: true,
          childAreas: const [],
        ),
      ],
    );
  }

  @override
  Future<LibraryDaySegmentsResult> loadLibraryDaySegmentsForDayResult({
    required BigInt sectionId,
    required int dayOffset,
  }) async {
    segmentCalls++;
    callOrder.add('segments:$sectionId:$dayOffset');
    return LibraryDaySegmentsResult(
      sectionId: sectionId,
      segments: [
        LibraryDaySegment(
          id: BigInt.from(201),
          day: '2026-12-16',
          startTime: '08:00',
          endTime: '22:00',
        ),
      ],
      generatedAt: DateTime.now().toUtc().toIso8601String(),
      source: 'live',
      status: 'ready',
    );
  }

  @override
  Future<LibrarySeatBrowseResult> loadLibrarySeatsWithSockets({
    required BigInt areaId,
    required BigInt segmentId,
    required String day,
    required String startTime,
    required String endTime,
  }) async {
    seatCalls++;
    callOrder.add('seats:$areaId:$segmentId');
    return LibrarySeatBrowseResult(
      seats: [
        LibrarySeatWithSocketDto(
          id: BigInt.from(301),
          name: 'E-01',
          status: 1,
          areaType: 1,
          isValid: true,
          socketStatus: LibrarySocketState.available,
        ),
        LibrarySeatWithSocketDto(
          id: BigInt.from(302),
          name: 'E-02',
          status: 1,
          areaType: 1,
          isValid: true,
          socketStatus: LibrarySocketState.unavailable,
        ),
      ],
    );
  }

  @override
  Future<LibrarySocketStatuses> loadLibrarySocketStatus({
    required BigInt sectionId,
  }) async {
    socketStatusCalls++;
    callOrder.add('sockets:$sectionId');
    return LibrarySocketStatuses(
      records: [
        LibrarySocketStatusRecord(
          seatId: BigInt.from(301),
          status: LibrarySocketState.available,
        ),
      ],
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  testWidgets(
    'WorkspaceLibrarySeatView chains floors -> sections -> segments -> seats when area directory hits fresh cache',
    (tester) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final gateway = _FakeLibrarySeatHierarchyGateway();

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

      expect(gateway.cacheAreaTreeCalls, 1);
      expect(gateway.liveAreaTreeResultCalls, 0);
      expect(gateway.fallbackAreaTreeCalls, 0);
      expect(gateway.floorCalls, 1);
      expect(gateway.sectionCalls, 1);
      expect(gateway.segmentCalls, 1);
      expect(gateway.seatCalls, 1);
      expect(gateway.socketStatusCalls, 1);
      expect(gateway.callOrder, [
        'area-cache',
        'floors:1',
        'sections:11:0',
        'segments:111:0',
        'seats:111:201',
        'sockets:111',
      ]);

      expect(
        find.byWidgetPredicate(
          (widget) =>
              widget is Tooltip &&
              (widget.message?.contains('区域目录：缓存') ?? false),
        ),
        findsOneWidget,
      );
      expect(find.text('E-01'), findsOneWidget);
      expect(find.text('E-02'), findsOneWidget);
    },
  );

  testWidgets(
    'WorkspaceLibrarySeatView preserves selected library/floor on section permission recovery error and retries directly from sections',
    (tester) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final gateway = _FakeLibrarySeatHierarchyGateway(
        failFirstSectionRead: true,
      );
      var sessionChangedCount = 0;

      await tester.pumpWidget(
        MaterialApp(
          theme: ThudoTheme.light(),
          home: Scaffold(
            body: WorkspaceLibrarySeatView(
              runtimeFuture: Future.value(gateway),
              onSessionChanged: () => sessionChangedCount++,
              onSessionExpired: () {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      const expectedError = '登录恢复权限暂时不可读，已暂停在线请求，请稍后重试';
      expect(find.text(expectedError), findsOneWidget);
      expect(find.text('重试'), findsOneWidget);
      expect(find.byKey(const ValueKey('ws-library-1')), findsOneWidget);
      expect(find.byKey(const ValueKey('ws-floor-1-11')), findsOneWidget);
      expect(find.textContaining('北馆 · 二层'), findsOneWidget);
      expect(sessionChangedCount, 1);
      expect(gateway.cacheAreaTreeCalls, 1);
      expect(gateway.floorCalls, 1);
      expect(gateway.sectionCalls, 1);
      expect(gateway.segmentCalls, 0);
      expect(gateway.seatCalls, 0);

      await tester.tap(find.text('重试'));
      await tester.pumpAndSettle();

      expect(find.text(expectedError), findsNothing);
      expect(find.text('E-01'), findsOneWidget);
      expect(find.text('E-02'), findsOneWidget);
      expect(gateway.cacheAreaTreeCalls, 1);
      expect(gateway.floorCalls, 1);
      expect(gateway.sectionCalls, 2);
      expect(gateway.segmentCalls, 1);
      expect(gateway.seatCalls, 1);
      expect(gateway.callOrder, [
        'area-cache',
        'floors:1',
        'sections:11:0',
        'sections:11:0',
        'segments:111:0',
        'seats:111:201',
        'sockets:111',
      ]);
    },
  );
}
