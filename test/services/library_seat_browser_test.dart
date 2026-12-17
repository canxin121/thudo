import 'package:flutter_test/flutter_test.dart';
import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:thudo/core/core.dart';
import 'package:thudo/features/services/library_seat_browser.dart';

enum _MockSocketStatus { available, unavailable, unknown }

class _MockSeat {
  const _MockSeat({
    required this.id,
    required this.name,
    required this.isValid,
    this.socketStatus = _MockSocketStatus.unknown,
  });

  final Object id;
  final String name;
  final bool isValid;
  final _MockSocketStatus socketStatus;
}

class _MockSeatResult {
  const _MockSeatResult({required this.seats, this.socketError});

  final List<_MockSeat> seats;
  final String? socketError;
}

class _MockAvailability {
  const _MockAvailability({required this.seats});

  final List<_MockSeat> seats;
}

Future<void> _pumpBrowser(
  WidgetTester tester, {
  required LibrarySeatBrowser browser,
  Size size = const Size(1000, 860),
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  await tester.pumpWidget(
    MaterialApp(
      theme: ThudoTheme.light(),
      home: FTheme(
        data: FTheme.neutral.light.desktop,
        platform: FPlatformVariant.macOS,
        child: Scaffold(body: browser),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets(
    'renders loading skeleton and message with retry button when no result yet',
    (tester) async {
      var retried = 0;
      await _pumpBrowser(
        tester,
        browser: LibrarySeatBrowser(
          summary: '人文馆 · 二层东区 · 今日 14:00-18:00',
          filters: const [Text('区域筛选器')],
          availability: null,
          result: null,
          loading: true,
          message: '座位数据加载失败，请重试',
          onRetry: () => retried++,
        ),
      );

      expect(find.text('人文馆 · 二层东区 · 今日 14:00-18:00'), findsOneWidget);
      expect(find.byType(ThudoGaugeWorkspaceSkeleton), findsOneWidget);
      expect(find.text('座位数据加载失败，请重试'), findsOneWidget);
      // Retry button is disabled while loading
      await tester.tap(find.text('重试'));
      await tester.pumpAndSettle();
      expect(retried, 0);
    },
  );

  testWidgets('renders empty state when result has no seats', (tester) async {
    await _pumpBrowser(
      tester,
      browser: const LibrarySeatBrowser(
        summary: '西馆 · 一层',
        filters: [Text('时段筛选')],
        availability: null,
        result: _MockSeatResult(seats: [], socketError: '插座数据暂不可用'),
        loading: false,
      ),
    );

    expect(find.text('该时段没有座位'), findsOneWidget);
  });

  testWidgets(
    'renders seat grid with socket states, quick filters, search, smart sort, and reset',
    (tester) async {
      var myReservationsTapped = 0;
      var refreshed = 0;

      final result = _MockSeatResult(
        seats: const [
          _MockSeat(
            id: 101,
            name: 'A01',
            isValid: false,
            socketStatus: _MockSocketStatus.unavailable,
          ),
          _MockSeat(
            id: 102,
            name: 'A02',
            isValid: true,
            socketStatus: _MockSocketStatus.unknown,
          ),
          _MockSeat(
            id: 103,
            name: 'B03',
            isValid: true,
            socketStatus: _MockSocketStatus.available,
          ),
        ],
      );

      await _pumpBrowser(
        tester,
        browser: LibrarySeatBrowser(
          summary: '北馆 · 三层阅览室',
          filters: const [Text('自定义筛选项')],
          availability: null,
          result: result,
          loading: false,
          onRefresh: () async => refreshed++,
          onOpenMyReservations: () => myReservationsTapped++,
        ),
      );

      expect(find.text('A01'), findsOneWidget);
      expect(find.text('A02'), findsOneWidget);
      expect(find.text('B03'), findsOneWidget);
      // Socket labels rendered
      expect(find.text('插座可用'), findsOneWidget);
      expect(find.text('插座不可用'), findsOneWidget);

      // Header buttons
      await tester.tap(find.byKey(const ValueKey('library-my-reservations')));
      await tester.pumpAndSettle();
      expect(myReservationsTapped, 1);

      await tester.tap(find.byKey(const ValueKey('library-seat-refresh')));
      await tester.pumpAndSettle();
      expect(refreshed, 1);

      // Toggle filter drawer
      expect(find.text('自定义筛选项'), findsNothing);
      await tester.tap(find.byKey(const ValueKey('library-filter-toggle')));
      await tester.pumpAndSettle();
      expect(find.text('自定义筛选项'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('library-filter-toggle')));
      await tester.pumpAndSettle();

      // Filter: only available
      await tester.tap(
        find.byKey(const ValueKey('library-filter-only-available')),
      );
      await tester.pumpAndSettle();
      expect(find.text('A01'), findsNothing);
      expect(find.text('A02'), findsOneWidget);
      expect(find.text('B03'), findsOneWidget);

      // Filter: only with socket
      await tester.tap(
        find.byKey(const ValueKey('library-filter-with-socket')),
      );
      await tester.pumpAndSettle();
      expect(find.text('A02'), findsNothing);
      expect(find.text('B03'), findsOneWidget);

      // Search with no match shows reset filters button
      await tester.enterText(find.byType(EditableText), 'Z99');
      await tester.pumpAndSettle();
      expect(find.text('没有符合筛选条件的座位'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('library-seat-reset-filters')),
        findsOneWidget,
      );

      // Reset restores all seats
      await tester.tap(
        find.byKey(const ValueKey('library-seat-reset-filters')),
      );
      await tester.pumpAndSettle();
      expect(find.text('A01'), findsOneWidget);
      expect(find.text('A02'), findsOneWidget);
      expect(find.text('B03'), findsOneWidget);

      // Smart sort moves valid+socket seat (B03) before A01
      await tester.tap(find.byKey(const ValueKey('library-sort-smart-toggle')));
      await tester.pumpAndSettle();
      final b03TopLeft = tester.getTopLeft(find.text('B03'));
      final a01TopLeft = tester.getTopLeft(find.text('A01'));
      expect(
        b03TopLeft.dx < a01TopLeft.dx || b03TopLeft.dy < a01TopLeft.dy,
        isTrue,
      );
    },
  );

  testWidgets(
    'supports seat booking, socket reporting, and displays booking error in dialog',
    (tester) async {
      BigInt? bookedId;
      String? bookedName;
      bool? reportedAvailable;
      var failBooking = true;

      final result = _MockSeatResult(
        seats: [
          _MockSeat(
            id: BigInt.from(2001),
            name: 'C12',
            isValid: true,
            socketStatus: _MockSocketStatus.available,
          ),
        ],
      );

      await _pumpBrowser(
        tester,
        browser: LibrarySeatBrowser(
          summary: '文图 · 四层',
          filters: const [],
          availability: null,
          result: result,
          loading: false,
          onBookSeat: (seatId, seatName) async {
            if (failBooking) {
              throw StateError('该座位已被他人预约');
            }
            bookedId = seatId;
            bookedName = seatName;
          },
          onReportSocket: (seatId, seatName, isAvailable) async {
            reportedAvailable = isAvailable;
          },
        ),
      );

      // Open seat action dialog
      await tester.tap(find.text('C12'));
      await tester.pumpAndSettle();

      expect(find.text('当前插座状态：可用'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('library-seat-book-confirm')),
        findsOneWidget,
      );

      // Booking error stays in dialog and displays message
      await tester.tap(find.byKey(const ValueKey('library-seat-book-confirm')));
      await tester.pumpAndSettle();
      expect(find.text('该座位已被他人预约'), findsOneWidget);
      expect(bookedId, isNull);

      // Succeed booking closes dialog and invokes callback
      failBooking = false;
      await tester.tap(find.byKey(const ValueKey('library-seat-book-confirm')));
      await tester.pumpAndSettle();
      expect(bookedId, BigInt.from(2001));
      expect(bookedName, 'C12');

      // Re-open and report socket unavailable
      await tester.tap(find.text('C12'));
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const ValueKey('library-socket-unavailable')),
      );
      await tester.pumpAndSettle();
      expect(reportedAvailable, isFalse);
    },
  );

  testWidgets('supports legacy availability shape without socket annotations', (
    tester,
  ) async {
    await _pumpBrowser(
      tester,
      browser: const LibrarySeatBrowser(
        summary: '美术馆分馆 · 二层',
        filters: [],
        availability: _MockAvailability(
          seats: [
            _MockSeat(id: 301, name: 'M01', isValid: true),
            _MockSeat(id: 302, name: 'M02', isValid: false),
          ],
        ),
        result: null,
        loading: false,
      ),
    );

    expect(find.text('M01'), findsOneWidget);
    expect(find.text('M02'), findsOneWidget);
  });
}
