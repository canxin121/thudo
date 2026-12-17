import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:thudo/core/design_system/thudo_theme.dart';
import 'package:thudo/data/thukit_failure.dart';
import 'package:thudo/features/campus_life_extra/campus_life_extra_page.dart';
import 'package:thudo/state/thukit_campus_life_extra_controller.dart';
import 'package:thudo/state/thukit_client_provider.dart';
import 'package:thukit/core.dart' show ThuKitClient, ThuKitException;
import 'package:thukit/library_room.dart' as library_room;
import 'package:thukit/read.dart' as provenance;
import 'package:thukit/reserves.dart' as reserves;
import 'package:thukit/water.dart' as water;

class _FakeCampusLifeExtraGateway implements CampusLifeExtraGateway {
  int searchCalls = 0;
  int detailCalls = 0;
  int catalogCalls = 0;
  int recordsCalls = 0;
  int waterUserCalls = 0;
  int waterBrandsCalls = 0;

  String? lastSearchQuery;
  int? lastSearchPage;
  String? lastReferenceId;
  String? lastRecordsBegin;
  String? lastRecordsEnd;
  String? lastDeliveryId;

  Object? Function(String operation)? failureFor;

  reserves.ReservesSearch searchResult = reserves.ReservesSearch(
    books: const [
      reserves.ReservesBook(
        title: '微积分（上册）',
        imageUrl: '',
        isbn: '978-7-302-12345-6',
        author: '清华大学数学系',
        publisher: '清华大学出版社',
        referenceId: 'ref-calculus-1',
      ),
    ],
    total: BigInt.one,
    pageCount: BigInt.one,
    page: 1,
  );

  reserves.ReservesBookDetail detailResult = reserves.ReservesBookDetail(
    title: '微积分（上册）',
    imageUrl: '',
    author: '清华大学数学系',
    publisher: '清华大学出版社',
    isbn: '978-7-302-12345-6',
    version: '第 2 版',
    volume: '上册',
    chapters: const [
      reserves.ReservesChapter(title: '第一章 函数与极限', url: 'https://example/c1'),
      reserves.ReservesChapter(title: '第二章 导数与微分', url: 'https://example/c2'),
    ],
  );

  library_room.LibraryRoomCatalog catalogResult =
      library_room.LibraryRoomCatalog(
        roomCount: 2,
        kinds: [
          library_room.LibraryRoomKind(
            kindId: BigInt.from(10),
            kindName: '李文正馆研读间',
            rooms: [
              library_room.LibraryRoom(
                deviceId: BigInt.from(101),
                name: 'G201 研讨间',
                minReserveMinutes: BigInt.from(60),
              ),
              library_room.LibraryRoom(
                deviceId: BigInt.from(102),
                name: 'G202 研讨间',
                minReserveMinutes: BigInt.from(30),
              ),
            ],
          ),
        ],
      );

  List<library_room.LibraryRoomRecord> recordsResult = [
    library_room.LibraryRoomRecord(
      name: '小组讨论',
      deviceName: 'G201 研讨间',
      kindName: '李文正馆研读间',
      date: '2026-10-15',
      beginTime: '14:00',
      endTime: '16:00',
      members: const [
        library_room.LibraryRoomMember(name: '张三'),
        library_room.LibraryRoomMember(name: '李四'),
      ],
    ),
  ];

  water.WaterUser waterUserResult = const water.WaterUser(
    name: '紫荆 1 号楼 321',
    address: '紫荆公寓 1 号楼 321 室',
  );

  List<water.WaterBrandOption> waterBrandsResult = const [
    water.WaterBrandOption(key: 'pure', label: '清紫源泉纯净水'),
    water.WaterBrandOption(key: 'mineral', label: '清紫源泉矿泉水'),
  ];

  @override
  Future<reserves.ReservesSearch> searchReserves({
    required String bookName,
    int page = 1,
  }) async {
    searchCalls++;
    lastSearchQuery = bookName;
    lastSearchPage = page;
    final failure = failureFor?.call('searchReserves');
    if (failure != null) throw failure;
    return searchResult;
  }

  @override
  Future<reserves.ReservesBookDetail> loadReserveBookDetail({
    required String referenceId,
  }) async {
    detailCalls++;
    lastReferenceId = referenceId;
    final failure = failureFor?.call('loadReserveBookDetail');
    if (failure != null) throw failure;
    return detailResult;
  }

  @override
  Future<library_room.LibraryRoomCatalog> loadLibraryRoomCatalog() async {
    catalogCalls++;
    final failure = failureFor?.call('loadLibraryRoomCatalog');
    if (failure != null) throw failure;
    return catalogResult;
  }

  @override
  Future<List<library_room.LibraryRoomRecord>> loadLibraryRoomRecords({
    required String begin,
    required String end,
  }) async {
    recordsCalls++;
    lastRecordsBegin = begin;
    lastRecordsEnd = end;
    final failure = failureFor?.call('loadLibraryRoomRecords');
    if (failure != null) throw failure;
    return recordsResult;
  }

  @override
  Future<library_room.LibraryRoomAccountInfo> loadLibraryRoomAccountInfo() async =>
      library_room.LibraryRoomAccountInfo(
        accNo: BigInt.from(123456),
        email: 'student@mails.tsinghua.edu.cn',
        hasEmail: true,
        hasPhone: false,
      );

  @override
  Future<List<library_room.LibraryRoomAvailability>> loadLibraryRoomAvailability({
    required String resvDate,
    BigInt? kindId,
    BigInt? deviceId,
  }) async => const [];

  @override
  Future<List<library_room.LibraryRoomMemberCandidate>> searchLibraryRoomMembers({
    required String query,
  }) async => const [];

  @override
  Future<water.WaterUser> lookupWaterUser({required String deliveryId}) async {
    waterUserCalls++;
    lastDeliveryId = deliveryId;
    final failure = failureFor?.call('lookupWaterUser');
    if (failure != null) throw failure;
    return waterUserResult;
  }

  @override
  Future<List<water.WaterBrandOption>> loadWaterBrands() async {
    waterBrandsCalls++;
    final failure = failureFor?.call('loadWaterBrands');
    if (failure != null) throw failure;
    return waterBrandsResult;
  }
}

ProviderContainer _containerFor(_FakeCampusLifeExtraGateway gateway) {
  final container = ProviderContainer(
    overrides: [
      thuKitCampusLifeExtraGatewayProvider.overrideWith((ref) async => gateway),
    ],
  );
  addTearDown(container.dispose);
  return container;
}

void main() {
  group('CampusLifeExtra controller unit tests', () {
    test('defaultLibraryRoomRecordWindow stays within maxWindowDays', () {
      final window = defaultLibraryRoomRecordWindow(DateTime(2026, 10, 15));
      expect(window.begin, '2026-10-08');
      expect(window.end, '2026-10-29');
      final diffDays = DateTime.parse(
        window.end,
      ).difference(DateTime.parse(window.begin)).inDays;
      expect(diffDays, lessThanOrEqualTo(library_room.LibraryRoomClient.maxWindowDays));
    });

    test('reserves search, retry, clear, and book detail loading', () async {
      final gateway = _FakeCampusLifeExtraGateway();
      final container = _containerFor(gateway);

      // Initial state is null.
      expect(await container.read(reservesSearchProvider.future), isNull);

      // Search succeeds.
      final notifier = container.read(reservesSearchProvider.notifier);
      await notifier.search('  微积分  ', page: 2);
      expect(gateway.searchCalls, 1);
      expect(gateway.lastSearchQuery, '微积分');
      expect(gateway.lastSearchPage, 2);
      expect(container.read(reservesSearchProvider).value?.books.length, 1);

      // Book detail resolves chapters.
      final detail = await container.read(
        reserveBookDetailProvider('ref-calculus-1').future,
      );
      expect(gateway.detailCalls, 1);
      expect(gateway.lastReferenceId, 'ref-calculus-1');
      expect(detail.chapters.length, 2);

      // Failure surfaces ThuKitFailure and retry recovers.
      gateway.failureFor = (op) => op == 'searchReserves'
          ? const ThuKitFailure(service: 'reserves', code: 'session_expired')
          : null;
      await notifier.search('线性代数');
      final failedState = container.read(reservesSearchProvider);
      expect(failedState.hasError, isTrue);
      expect(
        campusLifeExtraErrorMessage(failedState.error!),
        '教参检索会话已过期，请重新登录',
      );

      gateway.failureFor = null;
      await notifier.retry();
      expect(container.read(reservesSearchProvider).hasValue, isTrue);

      // Clearing resets state to null.
      notifier.clear();
      expect(container.read(reservesSearchProvider).value, isNull);
    });

    test('library room catalog and records providers delegate to gateway', () async {
      final gateway = _FakeCampusLifeExtraGateway();
      final container = _containerFor(gateway);

      final catalog = await container.read(libraryRoomCatalogProvider.future);
      final records = await container.read(libraryRoomRecordsProvider.future);

      expect(gateway.catalogCalls, 1);
      expect(catalog.roomCount, 2);
      expect(catalog.kinds.single.kindName, '李文正馆研读间');

      expect(gateway.recordsCalls, 1);
      expect(gateway.lastRecordsBegin, isNotNull);
      expect(gateway.lastRecordsEnd, isNotNull);
      expect(records.single.deviceName, 'G201 研讨间');
    });

    test('water brands and delivery ID lookup handle success and errors', () async {
      final gateway = _FakeCampusLifeExtraGateway();
      final container = _containerFor(gateway);

      final brands = await container.read(waterBrandsProvider.future);
      expect(gateway.waterBrandsCalls, 1);
      expect(brands.map((b) => b.label), ['清紫源泉纯净水', '清紫源泉矿泉水']);

      final notifier = container.read(waterUserLookupProvider.notifier);
      await notifier.lookup(' 10086 ');
      expect(gateway.waterUserCalls, 1);
      expect(gateway.lastDeliveryId, '10086');
      expect(container.read(waterUserLookupProvider).value?.name, '紫荆 1 号楼 321');

      gateway.failureFor = (op) => op == 'lookupWaterUser'
          ? const ThuKitFailure(service: 'water', code: 'invalid_input')
          : null;
      await notifier.lookup('bad');
      final errorState = container.read(waterUserLookupProvider);
      expect(errorState.hasError, isTrue);
      expect(
        campusLifeExtraErrorMessage(errorState.error!),
        '配送号格式无效，请检查后重试',
      );
    });
  });

  group('CampusLifeExtraPage widget tests', () {
    Widget buildPage(_FakeCampusLifeExtraGateway gateway) => ProviderScope(
      overrides: [
        thuKitCampusLifeExtraGatewayProvider.overrideWith((ref) async => gateway),
      ],
      child: MaterialApp(
        theme: ThudoTheme.light(),
        home: const CampusLifeExtraPage(),
      ),
    );

    testWidgets('reserves tab searches books and opens chapter detail modal', (
      tester,
    ) async {
      final gateway = _FakeCampusLifeExtraGateway();
      await tester.pumpWidget(buildPage(gateway));
      await tester.pumpAndSettle();

      expect(find.text('教参与生活拓展'), findsOneWidget);
      expect(find.text('馆藏教参检索'), findsOneWidget);

      await tester.enterText(find.byKey(const Key('reserves_search_field')), '微积分');
      await tester.tap(find.byKey(const Key('reserves_search_button')));
      await tester.pumpAndSettle();

      expect(find.text('微积分（上册）'), findsOneWidget);
      expect(find.text('查看章节'), findsOneWidget);

      await tester.tap(find.text('微积分（上册）'));
      await tester.pumpAndSettle();

      expect(find.text('章节目录（2）'), findsOneWidget);
      expect(find.text('第一章 函数与极限'), findsOneWidget);
      expect(find.text('第二章 导数与微分'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('library room tab renders records and room catalog and handles errors', (
      tester,
    ) async {
      final gateway = _FakeCampusLifeExtraGateway();
      await tester.pumpWidget(buildPage(gateway));
      await tester.pumpAndSettle();

      await tester.tap(find.text('研讨间'));
      await tester.pumpAndSettle();

      expect(find.text('我的预约记录'), findsOneWidget);
      expect(find.text('可预约研讨间目录'), findsOneWidget);
      expect(find.text('G201 研讨间'), findsNWidgets(2));
      expect(find.text('参与成员：张三、李四'), findsOneWidget);
      expect(find.text('李文正馆研读间'), findsAtLeastNWidgets(1));
      expect(find.text('最短预约 60 分钟'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('water tab displays water brands and looks up delivery ID', (
      tester,
    ) async {
      final gateway = _FakeCampusLifeExtraGateway();
      await tester.pumpWidget(buildPage(gateway));
      await tester.pumpAndSettle();

      await tester.tap(find.text('宿舍订水'));
      await tester.pumpAndSettle();

      expect(find.text('可选水品'), findsOneWidget);
      expect(find.text('清紫源泉纯净水'), findsOneWidget);
      expect(find.text('清紫源泉矿泉水'), findsOneWidget);

      await tester.enterText(find.byKey(const Key('water_delivery_field')), '10086');
      await tester.tap(find.byKey(const Key('water_lookup_button')));
      await tester.pumpAndSettle();

      expect(find.text('户名：紫荆 1 号楼 321'), findsOneWidget);
      expect(find.text('配送地址：紫荆公寓 1 号楼 321 室'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('ClientCampusLifeExtraGateway thuKitClientProvider binding', () {
    test(
      'routes reserves, library rooms, and water directly through thuKitClientProvider',
      () async {
        final fakeClient = _FakeCampusLifeThuKitClient();
        final container = ProviderContainer(
          overrides: [
            thuKitClientProvider.overrideWith((ref) async => fakeClient),
          ],
        );
        addTearDown(container.dispose);

        final gateway = await container.read(
          thuKitCampusLifeExtraGatewayProvider.future,
        );
        expect(gateway, isA<ClientCampusLifeExtraGateway>());

        final search = await gateway.searchReserves(bookName: '高等代数', page: 1);
        expect(search.books, hasLength(1));
        expect(search.books.single.title, '高等代数');
        final refId = search.books.single.referenceId!;

        final detail = await gateway.loadReserveBookDetail(referenceId: refId);
        expect(detail.chapters.single.title, '第一章 多项式');
        expect(fakeClient.reserves.lastReferenceId, refId);

        final catalog = await gateway.loadLibraryRoomCatalog();
        expect(catalog.roomCount, 1);
        expect(catalog.kinds.single.rooms.single.name, 'G301 研讨间');

        final records = await gateway.loadLibraryRoomRecords(
          begin: '2026-10-01',
          end: '2026-10-15',
        );
        expect(records.single.deviceName, 'G301 研讨间');
        expect(records.single.members.single.name, '王五');

        final user = await gateway.lookupWaterUser(deliveryId: '10086');
        expect(user.name, '紫荆 1 号楼 321');

        final writeGateway = await container.read(
          libraryRoomWriteGatewayProvider.future,
        );
        expect(writeGateway, isA<ClientLibraryRoomWriteGateway>());
      },
    );

    test(
      'maps ThuKitException errors into structured ThuKitFailure messages',
      () async {
        final fakeClient = _FakeCampusLifeThuKitClient();
        final container = ProviderContainer(
          overrides: [
            thuKitClientProvider.overrideWith((ref) async => fakeClient),
          ],
        );
        addTearDown(container.dispose);

        final gateway = await container.read(
          thuKitCampusLifeExtraGatewayProvider.future,
        );

        fakeClient.reserves.errorToThrow = const _FakeThuKitException(
          service: 'reserves',
          code: 'session_required',
        );
        await expectLater(
          gateway.searchReserves(bookName: '微积分'),
          throwsA(
            isA<ThuKitFailure>()
                .having((e) => e.service, 'service', 'reserves')
                .having((e) => e.code, 'code', 'session_required')
                .having(
                  campusLifeExtraErrorMessage,
                  'message',
                  '请先完成统一认证后再检索馆藏教参',
                ),
          ),
        );

        fakeClient.libraryRoom.errorToThrow = const _FakeThuKitException(
          service: 'library_room',
          code: 'session_expired',
        );
        await expectLater(
          gateway.loadLibraryRoomCatalog(),
          throwsA(
            isA<ThuKitFailure>()
                .having((e) => e.service, 'service', 'library_room')
                .having((e) => e.code, 'code', 'session_expired')
                .having(
                  campusLifeExtraErrorMessage,
                  'message',
                  '研讨间会话已过期，请重新登录',
                ),
          ),
        );
      },
    );
  });
}

provenance.ReadMetadata _liveMeta() => provenance.ReadMetadata(
  source: provenance.ReadSource.live,
  freshness: provenance.CacheFreshness.notApplicable,
  observedAt: DateTime.utc(2026, 10, 15, 8),
  coverage: provenance.ReadCoverage.complete,
);

class _FakeThuKitException implements ThuKitException {
  const _FakeThuKitException({
    required this.service,
    required this.code,
  });

  @override
  final String service;
  @override
  final String code;
  @override
  BigInt? get retryAfterMs => null;
  @override
  String get diagnosticId => 'diag-1';
}

class _FakeReservesClient implements reserves.ReservesClient {
  Object? errorToThrow;
  String? lastReferenceId;

  @override
  Future<provenance.ReadResult<reserves.ReservesSearch>> search({
    required String bookName,
    required int page,
  }) async {
    if (errorToThrow != null) throw errorToThrow!;
    return provenance.ReadResult(
      data: reserves.ReservesSearch(
        books: const [
          reserves.ReservesBook(
            title: '高等代数',
            imageUrl: '',
            isbn: '978-7-04-000001-1',
            author: '丘维声',
            publisher: '清华大学出版社',
            referenceId: 'sdk-reserves-1',
          ),
        ],
        total: BigInt.one,
        pageCount: BigInt.one,
        page: page,
      ),
      metadata: _liveMeta(),
    );
  }

  @override
  Future<provenance.ReadResult<reserves.ReservesBookDetail>> detail({
    required String referenceId,
  }) async {
    if (errorToThrow != null) throw errorToThrow!;
    lastReferenceId = referenceId;
    return provenance.ReadResult(
      data: reserves.ReservesBookDetail(
        title: '高等代数',
        imageUrl: '',
        author: '丘维声',
        publisher: '清华大学出版社',
        isbn: '978-7-04-000001-1',
        version: '第 2 版',
        volume: '上册',
        chapters: const [
          reserves.ReservesChapter(title: '第一章 多项式', url: 'https://example/1'),
        ],
      ),
      metadata: _liveMeta(),
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeLibraryRoomClient implements library_room.LibraryRoomClient {
  Object? errorToThrow;

  @override
  Future<provenance.ReadResult<library_room.LibraryRoomCatalog>> catalog() async {
    if (errorToThrow != null) throw errorToThrow!;
    return provenance.ReadResult(
      data: library_room.LibraryRoomCatalog(
        roomCount: 1,
        kinds: [
          library_room.LibraryRoomKind(
            kindId: BigInt.from(20),
            kindName: '李文正馆研读间',
            rooms: [
              library_room.LibraryRoom(
                deviceId: BigInt.from(301),
                name: 'G301 研讨间',
                minReserveMinutes: BigInt.from(60),
              ),
            ],
          ),
        ],
      ),
      metadata: _liveMeta(),
    );
  }

  @override
  Future<provenance.ReadResult<List<library_room.LibraryRoomRecord>>> records({
    required String begin,
    required String end,
  }) async {
    if (errorToThrow != null) throw errorToThrow!;
    return provenance.ReadResult(
      data: [
        library_room.LibraryRoomRecord(
          name: '研讨会',
          deviceName: 'G301 研讨间',
          kindName: '李文正馆研读间',
          date: begin,
          beginTime: '09:00',
          endTime: '11:00',
          members: const [library_room.LibraryRoomMember(name: '王五')],
        ),
      ],
      metadata: _liveMeta(),
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeWaterClient implements water.WaterClient {
  @override
  Future<water.WaterUser> user({required String deliveryId}) async =>
      const water.WaterUser(
        name: '紫荆 1 号楼 321',
        address: '紫荆公寓 1 号楼 321 室',
      );

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeCampusLifeThuKitClient implements ThuKitClient {
  @override
  final _FakeReservesClient reserves = _FakeReservesClient();

  @override
  final _FakeLibraryRoomClient libraryRoom = _FakeLibraryRoomClient();

  @override
  final _FakeWaterClient water = _FakeWaterClient();

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
