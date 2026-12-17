import 'package:thudo/state/student_capabilities_controller.dart';
import 'package:thukit/thukit.dart' show StudentIdentitySnapshot, StudentKind;
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:thudo/app.dart';
import 'package:thudo/core/webview/campus_webview_models.dart';
import 'package:thudo/core/webview/campus_webview_registry.dart';
import 'package:thudo/data/campus_runtime.dart';
import 'package:thudo/features/academic_extra/academic_extra_page.dart';
import 'package:thudo/features/campus_life_extra/campus_life_extra_page.dart';
import 'package:thudo/features/services/library_seat_browser.dart';
import 'package:thudo/src/rust/api/runtime.dart' as runtime_api;
import 'package:thudo/src/rust/library_read.dart' hide LibrarySocketState;
import 'package:thudo/src/rust/program_read.dart' as rust_program;
import 'package:thudo/state/campus_auth_controller.dart';
import 'package:thudo/state/thukit_academic_extra_controller.dart';
import 'package:thudo/state/thukit_campus_life_extra_controller.dart';
import 'package:thukit/library_room.dart' as library_room;
import 'package:thukit/program.dart' as thukit_program;

CampusRuntimeStatus _okStatus() => const CampusRuntimeStatus(
  state: 'authenticated',
  username: 'tester',
  secondFactorMethods: <String>[],
  overviewAvailable: true,
  automaticRecoveryEnabled: false,
);

class _FakeLibrarySeatGateway
    implements
        CampusReadRuntimeGateway,
        LibrarySeatBrowseRuntimeGateway,
        LibrarySeatActionsRuntimeGateway {
  final List<(BigInt, BigInt, BigInt)> bookedCalls = [];
  final List<(BigInt, BigInt, bool)> socketCalls = [];
  final List<String> cancelledSelectors = [];
  int reservationsLoadCount = 0;

  @override
  Future<LibraryAreaTree> loadLibraryAreaTree() async => LibraryAreaTree(
    areas: [
      LibraryArea(
        id: BigInt.from(101),
        name: '人文社科图书馆一层',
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
        id: BigInt.from(303),
        name: 'A-01',
        status: 1,
        areaType: 1,
        isValid: true,
      ),
    ],
  );

  @override
  Future<LibrarySeatBrowseResult> loadLibrarySeatsWithSockets({
    required BigInt areaId,
    required BigInt segmentId,
    required String day,
    required String startTime,
    required String endTime,
  }) async => LibrarySeatBrowseResult(
    seats: [
      LibrarySeatWithSocketDto(
        id: BigInt.from(303),
        name: 'A-01',
        status: 1,
        areaType: 1,
        isValid: true,
        socketStatus: LibrarySocketState.available,
      ),
    ],
  );

  @override
  Future<CampusRuntimeStatus> bookLibrarySeat({
    required BigInt sectionId,
    required BigInt segmentId,
    required BigInt seatId,
  }) async {
    bookedCalls.add((sectionId, segmentId, seatId));
    return _okStatus();
  }

  @override
  Future<CampusRuntimeStatus> setLibrarySocketState({
    required BigInt sectionId,
    required BigInt seatId,
    required bool isAvailable,
  }) async {
    socketCalls.add((sectionId, seatId, isAvailable));
    return _okStatus();
  }

  @override
  Future<LibraryReservations> loadLibraryReservations() async {
    reservationsLoadCount++;
    return LibraryReservations(
      reservations: cancelledSelectors.contains('sel-1')
          ? const []
          : const [
              LibraryReservation(
                selector: 'sel-1',
                position: '人文社科图书馆一层 A-01',
                time: '2026-12-13 08:00-22:00',
                status: '已预约',
              ),
            ],
      generatedAt: '2026-12-13T10:00:00+08:00',
      source: 'live',
      status: 'ready',
    );
  }

  @override
  Future<CampusRuntimeStatus> cancelLibraryBooking({
    required String selector,
  }) async {
    cancelledSelectors.add(selector);
    return _okStatus();
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeSafeCampusRuntime
    implements CampusRuntimeGateway, SafeCampusActionsRuntimeGateway {
  final List<String> cancelledRoomUuids = [];
  int graduatePlanLoadCount = 0;

  @override
  Future<runtime_api.LibraryRoomCancelResultDto> cancelLibraryRoomReservation({
    required String uuid,
    BigInt? resvId,
  }) async {
    cancelledRoomUuids.add(uuid);
    return runtime_api.LibraryRoomCancelResultDto(
      uuid: uuid,
      generatedAt: '2026-12-13T10:00:00+08:00',
      source: 'live',
      status: 'ready',
    );
  }

  @override
  Future<runtime_api.FullProgramResultDto> loadGraduateFullPlan() async {
    graduatePlanLoadCount++;
    return const runtime_api.FullProgramResultDto(
      plan: rust_program.FullProgram(
        courseSets: [
          rust_program.CourseSetFull(
            name: '公共必修课',
            kind: rust_program.CourseSetKind.compulsory,
            courses: [
              rust_program.CourseFull(
                courseId: '60610012',
                name: '新时代中国特色社会主义理论与实践',
                credit: 2.0,
              ),
            ],
          ),
        ],
      ),
      generatedAt: '2026-12-13T10:00:00+08:00',
      source: 'live',
      status: 'ready',
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeInfoNewsGateway
    implements
        InfoNewsRuntimeGateway,
        InfoNewsCatalogRuntimeGateway,
        InfoNewsPersonalRuntimeGateway,
        InfoNewsMutationRuntimeGateway {
  final List<(BigInt, String)> addedFavorites = [];
  final List<(BigInt, String)> removedFavorites = [];
  final List<(String?, String?, String?)> addedSubscriptions = [];
  final List<String> removedSubscriptions = [];

  @override
  Future<InfoNewsPage> loadInfoNews({
    required int page,
    int pageSize = 30,
    String? sourceId,
    String? channelId,
  }) async => const InfoNewsPage(
    feed: 'list',
    empty: false,
    generatedAt: '2026-12-13T10:00:00+08:00',
    source: 'live',
    status: 'ready',
    items: [
      InfoNewsItem(
        id: 'art-1',
        title: '清华大学校园测试通知',
        link: '/info/art-1',
        publishedAt: '2026-12-13',
        source: '教务处',
        topped: false,
        channel: '通知公告',
        favorited: false,
      ),
    ],
  );

  @override
  Future<InfoNewsDetail> loadInfoNewsDetail({required String articleId}) async =>
      InfoNewsDetail(
        id: articleId,
        title: '清华大学校园测试通知',
        contentHtml: '<p>这是测试通知正文内容。</p>',
        summary: '测试摘要',
        attachments: const [],
      );

  @override
  Future<InfoNewsPage> searchInfoNews({
    required int page,
    required String keyword,
    bool exactMatch = false,
    String? channelFilterLabel,
  }) => loadInfoNews(page: page);

  @override
  Future<InfoNewsCatalog> loadInfoNewsCatalog() async => const InfoNewsCatalog(
    sources: [InfoNewsFilter(id: 'src-jwc', label: '教务处')],
    channels: [InfoNewsFilter(id: 'ch-notice', label: '通知公告')],
    generatedAt: '2026-12-13T10:00:00+08:00',
    source: 'live',
    status: 'ready',
  );

  @override
  Future<InfoNewsFavorites> loadInfoNewsFavorites() async =>
      const InfoNewsFavorites(
        items: [],
        empty: true,
        generatedAt: '2026-12-13T10:00:00+08:00',
        source: 'live',
        status: 'ready',
      );

  @override
  Future<InfoNewsSubscriptions> loadInfoNewsSubscriptions() async =>
      InfoNewsSubscriptions(
        rules: removedSubscriptions.contains('0123456789abcdef0123456789abcdef')
            ? const []
            : const [
                InfoNewsSubscription(
                  selector: '0123456789abcdef0123456789abcdef',
                  title: '教务处通知',
                  order: 1,
                  sources: ['教务处'],
                  channels: ['通知公告'],
                  keyword: '选课',
                ),
              ],
        generatedAt: '2026-12-13T10:00:00+08:00',
        source: 'live',
        status: 'ready',
      );

  @override
  Future<InfoNewsPage> loadInfoNewsSubscriptionPage({
    required String selector,
    required int page,
  }) => loadInfoNews(page: page);

  @override
  Future<CampusRuntimeStatus> addInfoNewsFavorite({
    required BigInt generation,
    required String articleId,
  }) async {
    addedFavorites.add((generation, articleId));
    return _okStatus();
  }

  @override
  Future<CampusRuntimeStatus> removeInfoNewsFavorite({
    required BigInt generation,
    required String articleId,
  }) async {
    removedFavorites.add((generation, articleId));
    return _okStatus();
  }

  @override
  Future<CampusRuntimeStatus> addInfoNewsSubscription({
    String? channelId,
    String? sourceId,
    String? keyword,
  }) async {
    addedSubscriptions.add((channelId, sourceId, keyword));
    return _okStatus();
  }

  @override
  Future<CampusRuntimeStatus> removeInfoNewsSubscription({
    required String selector,
  }) async {
    removedSubscriptions.add(selector);
    return _okStatus();
  }
}

void main() {
  tearDown(() {
    AppWebViewBridge.instance.reset();
  });

  group('LibrarySeatBrowser & WorkspaceLibrarySeatView', () {
    testWidgets(
      'LibrarySeatBrowser opens centered AlertDialog for booking/socket and invokes header My Reservations',
      (tester) async {
        BigInt? bookedSeat;
        (BigInt, bool)? reportedSocket;
        var openedReservations = false;

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: LibrarySeatBrowser(
                summary: '人文社科图书馆一层',
                filters: const [],
                availability: null,
                loading: false,
                result: LibrarySeatBrowseResult(
                  seats: [
                    LibrarySeatWithSocketDto(
                      id: BigInt.from(42),
                      name: 'B-12',
                      status: 1,
                      areaType: 1,
                      isValid: true,
                      socketStatus: LibrarySocketState.unknown,
                    ),
                  ],
                ),
                onBookSeat: (seatId, _) async => bookedSeat = seatId,
                onReportSocket: (seatId, _, isAvailable) async =>
                    reportedSocket = (seatId, isAvailable),
                onOpenMyReservations: () => openedReservations = true,
              ),
            ),
          ),
        );

        await tester.tap(find.byKey(const ValueKey('library-my-reservations')));
        await tester.pumpAndSettle();
        expect(openedReservations, isTrue);

        await tester.tap(find.text('B-12'));
        await tester.pumpAndSettle();
        expect(find.byType(AlertDialog), findsOneWidget);
        expect(find.text('确认预约'), findsOneWidget);
        expect(find.text('插座可用'), findsOneWidget);

        await tester.tap(find.byKey(const ValueKey('library-seat-book-confirm')));
        await tester.pumpAndSettle();
        expect(bookedSeat, BigInt.from(42));

        await tester.tap(find.text('B-12'));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('library-socket-unavailable')));
        await tester.pumpAndSettle();
        expect(reportedSocket, (BigInt.from(42), false));
      },
    );

    testWidgets(
      'WorkspaceLibrarySeatView wires bookLibrarySeat, setLibrarySocketState, loadLibraryReservations, and cancelLibraryBooking',
      (tester) async {
        final gateway = _FakeLibrarySeatGateway();

        await tester.pumpWidget(
          MaterialApp(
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

        expect(find.text('A-01'), findsOneWidget);

        // Book seat
        await tester.tap(find.text('A-01'));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('library-seat-book-confirm')));
        await tester.pumpAndSettle();
        expect(gateway.bookedCalls, [
          (BigInt.from(101), BigInt.from(202), BigInt.from(303)),
        ]);

        // Report socket
        await tester.tap(find.text('A-01'));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('library-socket-available')));
        await tester.pumpAndSettle();
        expect(gateway.socketCalls, [
          (BigInt.from(101), BigInt.from(303), true),
        ]);

        // Open My Reservations dialog and cancel
        await tester.tap(find.byKey(const ValueKey('library-my-reservations')));
        await tester.pumpAndSettle();
        expect(find.text('我的座位预约'), findsOneWidget);
        expect(find.text('人文社科图书馆一层 A-01'), findsOneWidget);
        expect(gateway.reservationsLoadCount, 1);

        await tester.tap(
          find.byKey(const ValueKey('library-reservation-cancel-sel-1')),
        );
        await tester.pumpAndSettle();
        expect(find.text('确认取消预约'), findsOneWidget);
        await tester.tap(
          find.byKey(const ValueKey('library-reservation-cancel-confirm')),
        );
        await tester.pumpAndSettle();
        expect(gateway.cancelledSelectors, ['sel-1']);
        expect(gateway.reservationsLoadCount, 2);
      },
    );
  });

  group('Library Room Native Cancel', () {
    testWidgets(
      'cancelling a room record calls SafeCampusActionsRuntimeGateway.cancelLibraryRoomReservation and invalidates provider',
      (tester) async {
        final runtime = _FakeSafeCampusRuntime();
        var recordsFetchCount = 0;

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              campusRuntimeProvider.overrideWith((ref) async => runtime),
              libraryRoomCatalogProvider.overrideWith(
                (ref) async => library_room.LibraryRoomCatalog(roomCount: 0, kinds: const []),
              ),
              libraryRoomRecordsProvider.overrideWith((ref) async {
                recordsFetchCount++;
                return [
                  library_room.LibraryRoomRecord(
                    name: 'room-uuid-99',
                    deviceName: '北馆 302 研读间',
                    kindName: '多人研读间',
                    date: '2026-12-13',
                    beginTime: '14:00',
                    endTime: '16:00',
                    members: const [],
                  ),
                ];
              }),
            ],
            child: const MaterialApp(home: LibraryRoomsPage()),
          ),
        );
        await tester.pumpAndSettle();

        expect(recordsFetchCount, 1);
        expect(find.text('北馆 302 研读间'), findsOneWidget);

        await tester.tap(find.text('取消预约'));
        await tester.pumpAndSettle();
        expect(find.byType(AlertDialog), findsOneWidget);

        await tester.tap(
          find.byKey(const ValueKey('library-room-cancel-confirm')),
        );
        await tester.pumpAndSettle();

        expect(runtime.cancelledRoomUuids, ['room-uuid-99']);
        expect(recordsFetchCount, 2);
      },
    );
  });

  group('Graduate Full Plan & Curriculum Plan WebView Shortcuts', () {
    testWidgets(
      'ProgramCompletionPage opens plan WebViews and displays graduate full plan in centered AlertDialog',
      (tester) async {
        final runtime = _FakeSafeCampusRuntime();
        final capturedUrls = <String>[];

        AppWebViewBridge.instance.registerSessionLoader(
          (targetUrl) async =>
              CampusWebViewSession(targetUrl: targetUrl, authenticated: true),
        );
        AppWebViewBridge.instance.configureTestingOverrides(
          webViewBuilder: (context, webViewCtx) {
            capturedUrls.add(webViewCtx.currentUrl);
            return Scaffold(
              appBar: AppBar(title: const Text('WebView')),
              body: Center(child: Text('WEBVIEW:${webViewCtx.currentUrl}')),
            );
          },
        );

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              campusRuntimeProvider.overrideWith((ref) async => runtime),
              studentIdentityProvider.overrideWith(
                (_) async => const StudentIdentitySnapshot(
                  kind: StudentKind.graduate,
                  source: 'test',
                ),
              ),
              programCompletionProvider.overrideWith(
                (ref) async => thukit_program.ProgramCompletion(
                  completedCredit: 12,
                  compulsoryCredit: 8,
                  restrictedCredit: 4,
                  electiveCredit: 0,
                  excludedCredit: null,
                  duplicatedCourses: const [],
                  courseSets: const [],
                ),
              ),
            ],
            child: const MaterialApp(home: ProgramCompletionPage()),
          ),
        );
        await tester.pumpAndSettle();

        // Major curriculum plan shortcut (inside header menu)
        await tester.tap(find.text('官方入口'));
        await tester.pumpAndSettle();
        await tester.tap(
          find.byKey(const ValueKey('program-major-plan-btn')),
        );
        await tester.pumpAndSettle();
        expect(capturedUrls.last, CampusWebViewRegistry.majorCurriculumPlanUrl);
        await tester.pageBack();
        await tester.pumpAndSettle();

        // Personal study plan shortcut (inside header menu)
        await tester.tap(find.text('官方入口'));
        await tester.pumpAndSettle();
        await tester.tap(
          find.byKey(const ValueKey('program-personal-plan-btn')),
        );
        await tester.pumpAndSettle();
        expect(capturedUrls.last, CampusWebViewRegistry.personalStudyPlanUrl);
        await tester.pageBack();
        await tester.pumpAndSettle();

        // Graduate full plan dialog (inside header menu)
        await tester.tap(find.text('官方入口'));
        await tester.pumpAndSettle();
        await tester.tap(
          find.byKey(const ValueKey('program-graduate-full-plan-btn')),
        );
        await tester.pumpAndSettle();
        expect(find.byType(AlertDialog), findsOneWidget);
        expect(runtime.graduatePlanLoadCount, 1);
        expect(find.text('公共必修课'), findsOneWidget);
        expect(find.textContaining('新时代中国特色社会主义理论与实践'), findsOneWidget);
      },
    );
  });

  group('WorkspaceInfoNewsView Favorite & Subscription Mutations', () {
    testWidgets(
      'toggles favorite and removes subscription via InfoNewsMutationRuntimeGateway',
      (tester) async {
        final gateway = _FakeInfoNewsGateway();

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: WorkspaceInfoNewsView(
                gatewayFuture: Future.value(gateway),
                onSessionExpired: () {},
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('清华大学校园测试通知'), findsOneWidget);

        // Favorite -> Unfavorite
        await tester.tap(
          find.byKey(const ValueKey('info-favorite-toggle-art-1')),
        );
        await tester.pumpAndSettle();
        expect(gateway.addedFavorites.length, 1);
        expect(gateway.addedFavorites.first.$2, 'art-1');

        await tester.tap(
          find.byKey(const ValueKey('info-favorite-toggle-art-1')),
        );
        await tester.pumpAndSettle();
        expect(gateway.removedFavorites.length, 1);
        expect(gateway.removedFavorites.first.$2, 'art-1');

        // Subscriptions tab -> Remove subscription
        await tester.tap(find.byKey(const ValueKey('info-tab-subscriptions')));
        await tester.pumpAndSettle();
        expect(find.text('教务处通知'), findsOneWidget);

        await tester.tap(
          find.byKey(const ValueKey('info-remove-subscription-0123456789abcdef0123456789abcdef')),
        );
        await tester.pumpAndSettle();
        expect(find.text('删除订阅规则'), findsOneWidget);
        await tester.tap(
          find.byKey(const ValueKey('info-remove-subscription-confirm')),
        );
        await tester.pumpAndSettle();
        expect(gateway.removedSubscriptions, ['0123456789abcdef0123456789abcdef']);
      },
    );
  });
}
