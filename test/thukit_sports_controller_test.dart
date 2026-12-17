import 'dart:async';

import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:thudo/core/core.dart';
import 'package:thudo/core/service_data_sync.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:thudo/data/thukit_failure.dart';
import 'package:thudo/features/sports/sports_page.dart';
import 'package:thudo/state/thukit_sports_controller.dart';
import 'package:thukit/read.dart' as provenance;
import 'package:thukit/sports.dart' as sdk;

// Minimal valid 1x1 transparent PNG for Image.memory in widget tests.
provenance.ReadMetadata _metadata() => provenance.ReadMetadata(
  source: provenance.ReadSource.live,
  freshness: provenance.CacheFreshness.notApplicable,
  observedAt: DateTime.utc(2026, 12, 12, 8),
  coverage: provenance.ReadCoverage.complete,
);

class _FakeSlotReference implements sdk.SportsSlotReference {
  const _FakeSlotReference(this.tag);
  final String tag;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeReservationReference implements sdk.SportsReservationReference {
  const _FakeReservationReference(this.tag);
  final String tag;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeSportsGateway implements SportsGateway {
  int resourcesReads = 0;
  int recordsReads = 0;
  int captchaReads = 0;
  final List<SportsResourcesQuery> requestedQueries = [];
  final List<(sdk.SportsSlotReference, String)> submittedOrders = [];
  final List<sdk.SportsReservationReference> cancelledReservations = [];

  Completer<sdk.ReadResult<sdk.SportsResources>>? pendingResources;
  Completer<sdk.ReadResult<List<sdk.SportsReservationRecord>>>? pendingRecords;

  Object? Function(String operation)? failureFor;
  List<sdk.SportsResource> slots = [
    const sdk.SportsResource(
      resId: '101',
      resHash: 'opaque-secret-hash-101',
      timeSession: '18:00-19:00',
      fieldName: '1号场地',
      overlaySize: null,
      canNetBook: true,
      cost: '40',
      bookId: null,
      locked: false,
      userType: '校内',
      paymentStatus: null,
      bookable: _FakeSlotReference('slot-101'),
    ),
    const sdk.SportsResource(
      resId: '102',
      resHash: 'opaque-secret-hash-102',
      timeSession: '19:00-20:00',
      fieldName: '2号场地',
      overlaySize: null,
      canNetBook: false,
      cost: '40',
      bookId: 'opaque-book-102',
      locked: false,
      userType: '校内',
      paymentStatus: true,
      bookable: null,
    ),
  ];

  List<sdk.SportsReservationRecord> reservationList = [
    const sdk.SportsReservationRecord(
      name: '气膜馆',
      field: '1号场地',
      time: '2026-12-12 18:00-19:00',
      price: '40',
      method: '网上支付',
      bookTimestamp: 1765500000,
      bookId: 'opaque-book-id',
      payId: 'opaque-pay-id',
      withdrawable: _FakeReservationReference('res-1'),
    ),
    const sdk.SportsReservationRecord(
      name: '综合体育馆',
      field: '3号场地',
      time: '2026-12-13 10:00-11:00',
      price: '30',
      method: '已支付',
      bookTimestamp: null,
      bookId: null,
      payId: null,
      withdrawable: null,
    ),
  ];

  @override
  Future<sdk.ReadResult<sdk.SportsResources>> resources({
    required String gymId,
    required String itemId,
    required String date,
  }) async {
    resourcesReads++;
    requestedQueries.add(
      SportsResourcesQuery(gymId: gymId, itemId: itemId, date: date),
    );
    if (pendingResources != null) return pendingResources!.future;
    final failure = failureFor?.call('resources');
    if (failure != null) throw failure;
    return provenance.ReadResult(
      data: sdk.SportsResources(
        count: 2,
        init: 2,
        phone: '13800000000',
        data: slots,
      ),
      metadata: _metadata(),
    );
  }

  @override
  Future<sdk.ReadResult<List<sdk.SportsReservationRecord>>> records() async {
    recordsReads++;
    if (pendingRecords != null) return pendingRecords!.future;
    final failure = failureFor?.call('records');
    if (failure != null) throw failure;
    return provenance.ReadResult(
      data: List<sdk.SportsReservationRecord>.unmodifiable(reservationList),
      metadata: _metadata(),
    );
  }

  @override
  Future<void> makeOrder(sdk.SportsSlotReference slot, String captcha) async {
    submittedOrders.add((slot, captcha));
    final failure = failureFor?.call('makeOrder');
    if (failure != null) throw failure;
  }

  @override
  Future<void> cancelReservation(
    sdk.SportsReservationReference reservation,
  ) async {
    cancelledReservations.add(reservation);
    final failure = failureFor?.call('cancelReservation');
    if (failure != null) throw failure;
    reservationList = reservationList
        .where((r) => !identical(r.withdrawable, reservation))
        .toList();
  }
}

ProviderContainer _containerFor(_FakeSportsGateway gateway) {
  final container = ProviderContainer(
    overrides: [
      thuKitSportsGatewayProvider.overrideWith((ref) async => gateway),
    ],
  );
  addTearDown(container.dispose);
  return container;
}

Widget _pumpHost(_FakeSportsGateway gateway) {
  return ProviderScope(
    overrides: [
      thuKitSportsGatewayProvider.overrideWith((ref) async => gateway),
      thuKitSportsV2GatewayProvider.overrideWith((ref) async => null),
    ],
    child: MaterialApp(
      theme: ThudoTheme.light(),
      builder: (context, child) => FTheme(
        data: FTheme.neutral.light.desktop,
        child: FToaster(child: child!),
      ),
      home: SportsPage(initialDate: DateTime(2026, 12, 12)),
    ),
  );
}

void main() {
  group('ThuKit sports controller', () {
    test('loads resources by query and records with explicit refresh', () async {
      final gateway = _FakeSportsGateway();
      final container = _containerFor(gateway);

      const query = SportsResourcesQuery(
        gymId: '3998000',
        itemId: '4045681',
        date: '2026-12-12',
      );
      final res = await container.read(sportsResourcesProvider(query).future);
      expect(res.data.data, hasLength(2));
      expect(res.data.data.first.fieldName, '1号场地');
      expect(gateway.resourcesReads, 1);

      final records = await container.read(sportsRecordsProvider.future);
      expect(records.data, hasLength(2));
      expect(records.data.first.name, '气膜馆');
      expect(gateway.recordsReads, 1);

      await container.read(sportsRecordsProvider.notifier).refresh();
      expect(gateway.recordsReads, 2);
    });

    test('makeOrder and cancelReservation dispatch once and invalidate', () async {
      final gateway = _FakeSportsGateway();
      final container = _containerFor(gateway);

      const query = SportsResourcesQuery(
        gymId: '3998000',
        itemId: '4045681',
        date: '2026-12-12',
      );
      final subRes = container.listen(sportsResourcesProvider(query), (_, _) {});
      final subRec = container.listen(sportsRecordsProvider, (_, _) {});
      addTearDown(subRes.close);
      addTearDown(subRec.close);

      final resources = await container.read(
        sportsResourcesProvider(query).future,
      );
      final records = await container.read(sportsRecordsProvider.future);

      final slotRef = resources.data.data.first.bookable!;
      await container
          .read(sportsRecordsProvider.notifier)
          .makeOrder(slot: slotRef, captcha: 'AB12', refreshQuery: query);
      expect(gateway.submittedOrders, hasLength(1));
      expect(gateway.submittedOrders.single.$2, 'AB12');

      final resRef = records.data.first.withdrawable!;
      await container
          .read(sportsRecordsProvider.notifier)
          .cancelReservation(resRef, refreshQuery: query);
      expect(gateway.cancelledReservations, hasLength(1));

      final refreshed = await container.read(sportsRecordsProvider.future);
      expect(refreshed.data, hasLength(1));
      expect(refreshed.data.single.name, '综合体育馆');
    });

    test('maps structured sports failures without exposing raw details', () {
      expect(
        sportsFailureMessage(
          const ThuKitFailure(service: 'sports', code: 'outcome_unconfirmed'),
        ),
        contains('请勿重复提交'),
      );
      expect(
        sportsFailureMessage(
          const ThuKitFailure(service: 'sports', code: 'context_mismatch'),
        ),
        contains('请刷新列表后重试'),
      );
      expect(
        sportsFailureMessage(
          const ThuKitFailure(service: 'sports', code: 'session_expired'),
        ),
        '登录会话已过期，请重新登录',
      );
      expect(
        sportsFailureMessage(
          const ThuKitFailure(
            service: 'sports',
            code: 'rate_limited',
            retryAfter: Duration(seconds: 30),
          ),
        ),
        contains('30 秒'),
      );
      expect(
        sportsFailureMessage(StateError('raw internal stack')),
        '体育场馆操作未完成，请稍后重试',
      );
    });

    test(
      'ServiceDataSyncBus.reset invalidates mounted sportsResourcesProvider and sportsRecordsProvider',
      () async {
        final gateway = _FakeSportsGateway();
        final container = _containerFor(gateway);
        const query = SportsResourcesQuery(
          gymId: '3998000',
          itemId: '4045681',
          date: '2026-12-12',
        );

        final subRes = container.listen(sportsResourcesProvider(query), (_, _) {});
        final subRec = container.listen(sportsRecordsProvider, (_, _) {});
        addTearDown(subRes.close);
        addTearDown(subRec.close);

        await container.read(sportsResourcesProvider(query).future);
        await container.read(sportsRecordsProvider.future);
        expect(gateway.resourcesReads, 1);
        expect(gateway.recordsReads, 1);

        ServiceDataSyncBus.instance.reset();
        await container.read(sportsResourcesProvider(query).future);
        await container.read(sportsRecordsProvider.future);
        expect(gateway.resourcesReads, 2);
        expect(gateway.recordsReads, 2);
      },
    );
  });

  group('SportsPage widget tests', () {
    testWidgets('renders loading state while availability is pending', (
      tester,
    ) async {
      final gateway = _FakeSportsGateway()
        ..pendingResources = Completer<sdk.ReadResult<sdk.SportsResources>>();

      await tester.pumpWidget(_pumpHost(gateway));
      await tester.pump();

      expect(find.text('体育场馆预约'), findsOneWidget);
      expect(find.byType(ThudoClassroomMatrixSkeleton), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('renders populated slots and completes captcha booking flow', (
      tester,
    ) async {
      final gateway = _FakeSportsGateway();

      await tester.pumpWidget(_pumpHost(gateway));
      await tester.pumpAndSettle();

      expect(find.byType(TabBar), findsNothing);
      expect(find.text('1号场地'), findsOneWidget);
      expect(find.text('18:00-19:00'), findsOneWidget);
      expect(find.text('2号场地'), findsOneWidget);
      expect(find.text('可预约'), findsOneWidget);
      expect(find.text('已预约'), findsOneWidget);
      // Never render opaque resHash or raw phone number.
      expect(find.textContaining('opaque-secret-hash'), findsNothing);
      expect(find.textContaining('13800000000'), findsNothing);

      final bookButton = find.widgetWithText(FButton, '预约');
      await tester.scrollUntilVisible(bookButton, 200, scrollable: find.byType(Scrollable).first);
      await tester.pumpAndSettle();
      await tester.tap(bookButton);
      await tester.pumpAndSettle();

      expect(find.byType(AuthenticatedWebViewPage), findsOneWidget);
      expect(find.text('1号场地 · 18:00-19:00'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('renders empty state when venue returns no slots', (
      tester,
    ) async {
      final gateway = _FakeSportsGateway()..slots = const [];

      await tester.pumpWidget(_pumpHost(gateway));
      await tester.pumpAndSettle();

      expect(find.text('当日暂无可显示的场地时段'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('renders error state and retries on button tap', (
      tester,
    ) async {
      var fail = true;
      final gateway = _FakeSportsGateway()
        ..failureFor = (op) => op == 'resources' && fail
            ? const ThuKitFailure(service: 'sports', code: 'session_expired')
            : null;

      await tester.pumpWidget(_pumpHost(gateway));
      await tester.pumpAndSettle();

      expect(find.text('场馆余量读取失败'), findsOneWidget);
      expect(find.text('登录会话已过期，请重新登录'), findsOneWidget);

      fail = false;
      final retry = find.widgetWithText(FButton, '重试');
      await tester.scrollUntilVisible(retry, 200, scrollable: find.byType(Scrollable).first);
      await tester.pumpAndSettle();
      await tester.tap(retry);
      await tester.pumpAndSettle();

      expect(find.text('1号场地'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('renders my reservations section and completes cancel flow', (
      tester,
    ) async {
      final gateway = _FakeSportsGateway();

      await tester.pumpWidget(_pumpHost(gateway));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey('sports-mobile-summary-card')));
      await tester.pumpAndSettle();

      expect(find.byType(TabBar), findsNothing);
      expect(find.text('气膜馆 · 1号场地'), findsOneWidget);
      expect(find.text('网上支付'), findsOneWidget);
      expect(find.text('综合体育馆 · 3号场地'), findsOneWidget);
      expect(find.text('已支付'), findsOneWidget);
      // Never render opaque bookId/payId.
      expect(find.textContaining('opaque-book-id'), findsNothing);
      expect(find.textContaining('opaque-pay-id'), findsNothing);

      await tester.tap(find.text('退订'));
      await tester.pumpAndSettle();

      expect(find.text('确认退订'), findsNWidgets(2));
      await tester.tap(find.widgetWithText(FButton, '确认退订'));
      await tester.pumpAndSettle();

      expect(gateway.cancelledReservations, hasLength(1));
      expect(find.textContaining('已提交退订：气膜馆'), findsOneWidget);
      expect(find.text('气膜馆 · 1号场地'), findsNothing);
      expect(find.text('综合体育馆 · 3号场地'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('renders empty and error states on my reservations section', (
      tester,
    ) async {
      final gateway = _FakeSportsGateway()..reservationList = const [];

      await tester.pumpWidget(_pumpHost(gateway));
      await tester.pumpAndSettle();

      expect(find.byType(TabBar), findsNothing);
      expect(find.text('1号场地'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('sports-mobile-summary-card')));
      await tester.pumpAndSettle();

      expect(find.text('暂无场馆预约记录'), findsOneWidget);

      gateway.failureFor = (op) => op == 'records'
          ? const ThuKitFailure(service: 'sports', code: 'network_unavailable')
          : null;
      await tester.tap(find.byTooltip('刷新'));
      await tester.pumpAndSettle();

      expect(find.text('预约记录读取失败'), findsOneWidget);
      // Venue availability stays independently usable on the same page even when records fail.
      await tester.scrollUntilVisible(find.text('1号场地'), 200);
      expect(find.text('1号场地'), findsOneWidget);
      expect(gateway.resourcesReads, 2);
      expect(gateway.recordsReads, 2);
      expect(tester.takeException(), isNull);
    });
  });
}
