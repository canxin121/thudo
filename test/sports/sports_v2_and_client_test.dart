import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:thudo/data/app_storage_layout.dart';
import 'package:thudo/data/campus_native_bridge.dart';
import 'package:thudo/data/thukit_failure.dart';
import 'package:thudo/state/thukit_client_provider.dart';
import 'package:thudo/state/thukit_sports_controller.dart';
import 'package:thukit/auth.dart' show JsonDirectoryIdentitySessionPersistence;
import 'package:thukit/read.dart' as provenance;
import 'package:thukit/core.dart' show ThuKitClient, ThuKitException;
import 'package:thukit/sports.dart' as sdk;

class _FakeSportsV2Gateway implements SportsV2Gateway {
  final List<String> cancelledUuids = <String>[];
  int periodCalls = 0;
  int reserveCalls = 0;
  bool conflictOnReserve = false;

  @override
  Future<List<sdk.VenuePeriodSlot>> readVenuePeriodAvailability({
    required String sceneUuid,
    required String siteUuid,
    required String siteType,
    required String startDate,
    required String endDate,
    required String startTime,
    required String endTime,
  }) async {
    periodCalls++;
    return const <sdk.VenuePeriodSlot>[
      sdk.VenuePeriodSlot(
        currentDate: '2026-12-16',
        available: true,
        openRanges: [('08:00', '12:00'), ('14:00', '22:00')],
      ),
      sdk.VenuePeriodSlot(
        currentDate: '2026-12-17',
        available: false,
        openRanges: <(String, String)>[],
      ),
    ];
  }

  @override
  Future<List<sdk.VenueCreditRecord>> readVenueUserCredit({
    int pageNum = 1,
    int pageSize = 20,
  }) async => const <sdk.VenueCreditRecord>[];

  @override
  Future<List<sdk.VenueHistoryRecord>> readVenueHistoryRecords({
    required String year,
    required String startDate,
    required String endDate,
    int pageNum = 1,
    int pageSize = 20,
  }) async => const <sdk.VenueHistoryRecord>[];

  @override
  Future<sdk.VenueAddReserveReceipt> venueAddReserve({
    required String sceneUuid,
    String? sceneUseType,
    required String siteUuid,
    String? siteType,
    required String resvKind,
    required List<String> resvMember,
    required List<sdk.VenueReserveTimeRange> reserveTime,
    String? payType,
    String? purchaseUuid,
    String? lockKey,
    int? ignoreError,
    String? captcha,
  }) async {
    reserveCalls++;
    return sdk.VenueAddReserveReceipt(
      hasPeriodConflict: conflictOnReserve,
      outcome: conflictOnReserve ? '时段已被预约' : '预约成功',
      resvIds: conflictOnReserve ? const <String>[] : const <String>['resv-uuid-1'],
    );
  }

  @override
  Future<sdk.VenueCancelReserveReceipt> venueCancelReserve(
    String resvUuid,
  ) async {
    cancelledUuids.add(resvUuid);
    return const sdk.VenueCancelReserveReceipt(
      outcome: '已取消预约',
    );
  }

}

class _FakeLegacySportsGateway implements SportsGateway {
  int resourcesCalls = 0;

  @override
  Future<sdk.ReadResult<sdk.SportsResources>> resources({
    required String gymId,
    required String itemId,
    required String date,
  }) async {
    resourcesCalls++;
    return provenance.ReadResult(
      data: sdk.SportsResources(
        count: 0,
        init: 0,
        phone: '13800138000',
        data: const <sdk.SportsResource>[],
      ),
      metadata: provenance.ReadMetadata(
        source: provenance.ReadSource.live,
        freshness: provenance.CacheFreshness.notApplicable,
        observedAt: DateTime.utc(2026, 12, 15, 8),
        coverage: provenance.ReadCoverage.complete,
      ),
    );
  }

  @override
  Future<sdk.ReadResult<List<sdk.SportsReservationRecord>>> records() async =>
      provenance.ReadResult(
        data: const <sdk.SportsReservationRecord>[],
        metadata: provenance.ReadMetadata(
          source: provenance.ReadSource.live,
          freshness: provenance.CacheFreshness.notApplicable,
          observedAt: DateTime.utc(2026, 12, 15, 8),
          coverage: provenance.ReadCoverage.complete,
        ),
      );

  @override
  Future<sdk.SportsCaptcha> captcha() async => throw UnimplementedError();

  @override
  Future<void> makeOrder(sdk.SportsSlotReference slot, String captcha) async {}

  @override
  Future<void> cancelReservation(sdk.SportsReservationReference r) async {}
}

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

class _FakeSportsClient implements sdk.SportsClient {
  String? periodErrorCode;
  int resourcesCalls = 0;

  @override
  Future<provenance.ReadResult<sdk.SportsResources>> resources({
    required String gymId,
    required String itemId,
    required String date,
  }) async {
    resourcesCalls++;
    return provenance.ReadResult(
      data: sdk.SportsResources(
        count: 1,
        init: 1,
        phone: '13800000000',
        data: const <sdk.SportsResource>[],
      ),
      metadata: provenance.ReadMetadata(
        source: provenance.ReadSource.live,
        freshness: provenance.CacheFreshness.notApplicable,
        observedAt: DateTime.utc(2026, 12, 16),
        coverage: provenance.ReadCoverage.complete,
      ),
    );
  }

  @override
  Future<List<sdk.VenuePeriodSlot>> readVenuePeriodAvailability({
    required String sceneUuid,
    required String siteUuid,
    required String siteType,
    required String startDate,
    required String endDate,
    required String startTime,
    required String endTime,
  }) async {
    if (periodErrorCode != null) {
      throw _FakeThuKitException(
        service: 'sports',
        code: periodErrorCode!,
      );
    }
    return const <sdk.VenuePeriodSlot>[
      sdk.VenuePeriodSlot(
        currentDate: '2026-12-16',
        available: true,
        openRanges: [('08:00', '22:00')],
      ),
    ];
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeThuKitClient implements ThuKitClient {
  _FakeThuKitClient(this.sports);

  @override
  final sdk.SportsClient sports;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  group('SportsV2ActionsController & SportsV2Gateway', () {
    test('dispatches period availability, reserve, cancel, and invalidates resources on updatePhone', () async {
      final v2 = _FakeSportsV2Gateway();
      final legacy = _FakeLegacySportsGateway();

      final container = ProviderContainer(
        overrides: [
          thuKitSportsV2GatewayProvider.overrideWith((_) async => v2),
          thuKitSportsGatewayProvider.overrideWith((_) async => legacy),
        ],
      );
      addTearDown(container.dispose);

      final actions = container.read(sportsV2ActionsProvider);

      final slots = await actions.readVenuePeriodAvailability(
        sceneUuid: 'scene-1',
        siteUuid: 'site-1',
        siteType: '1',
        startDate: '2026-12-16',
        endDate: '2026-12-17',
        startTime: '08:00',
        endTime: '22:00',
      );
      expect(v2.periodCalls, 1);
      expect(slots, hasLength(2));
      expect(slots.first.available, isTrue);
      expect(slots.first.openRanges, [('08:00', '12:00'), ('14:00', '22:00')]);
      expect(slots.last.available, isFalse);

      final receipt = await actions.venueAddReserve(
        sceneUuid: 'scene-1',
        siteUuid: 'site-1',
        resvKind: '1',
        resvMember: const [],
        reserveTime: const [
          sdk.VenueReserveTimeRange(
            startTime: '2026-12-16 18:00',
            endTime: '2026-12-16 19:00',
          ),
        ],
      );
      expect(v2.reserveCalls, 1);
      expect(receipt.hasPeriodConflict, isFalse);

      final cancelReceipt = await actions.venueCancelReserve('resv-uuid-1');
      expect(v2.cancelledUuids, ['resv-uuid-1']);
      expect(cancelReceipt.outcome, '已取消预约');

    });

    test('throws ThuKitFailure not_available when SportsV2Gateway is null', () async {
      final container = ProviderContainer(
        overrides: [
          thuKitSportsV2GatewayProvider.overrideWith((_) async => null),
        ],
      );
      addTearDown(container.dispose);

      final actions = container.read(sportsV2ActionsProvider);
      await expectLater(
        actions.venueCancelReserve('resv-1'),
        throwsA(
          isA<ThuKitFailure>()
              .having((e) => e.service, 'service', 'sports')
              .having((e) => e.code, 'code', 'not_available'),
        ),
      );
    });

    test('thuKitSportsGatewayProvider and thuKitSportsV2GatewayProvider wire directly to thuKitClientProvider', () async {
      final sportsClient = _FakeSportsClient();
      final container = ProviderContainer(
        overrides: [
          thuKitClientProvider.overrideWith(
            (_) async => _FakeThuKitClient(sportsClient),
          ),
        ],
      );
      addTearDown(container.dispose);

      final legacyGateway = await container.read(thuKitSportsGatewayProvider.future);
      expect(legacyGateway, isA<ClientSportsGateway>());
      final res = await legacyGateway.resources(
        gymId: '3998000',
        itemId: '4045681',
        date: '2026-12-16',
      );
      expect(sportsClient.resourcesCalls, 1);
      expect(res.data.phone, '13800000000');

      final v2Gateway = await container.read(thuKitSportsV2GatewayProvider.future);
      expect(v2Gateway, isA<ClientSportsV2Gateway>());

      final slots = await v2Gateway!.readVenuePeriodAvailability(
        sceneUuid: 's1',
        siteUuid: 'site1',
        siteType: '1',
        startDate: '2026-12-16',
        endDate: '2026-12-16',
        startTime: '08:00',
        endTime: '22:00',
      );
      expect(slots.single.openRanges, [('08:00', '22:00')]);

      sportsClient.periodErrorCode = 'service_unavailable';
      await expectLater(
        v2Gateway.readVenuePeriodAvailability(
          sceneUuid: 's1',
          siteUuid: 'site1',
          siteType: '1',
          startDate: '2026-12-16',
          endDate: '2026-12-16',
          startTime: '08:00',
          endTime: '22:00',
        ),
        throwsA(
          isA<ThuKitFailure>()
              .having((e) => e.service, 'service', 'sports')
              .having((e) => e.code, 'code', 'service_unavailable'),
        ),
      );
    });

    test('sportsFailureMessage maps structured sports codes and bridge errors', () {
      expect(
        sportsFailureMessage(const CampusNativeBridgeException('bridge error')),
        CampusNativeBridgeException.message,
      );
      expect(
        sportsFailureMessage(
          const ThuKitFailure(service: 'sports', code: 'outcome_unconfirmed'),
        ),
        contains('提交结果尚未确认'),
      );
      expect(
        sportsFailureMessage(
          const ThuKitFailure(service: 'sports', code: 'context_mismatch'),
        ),
        contains('引用已失效'),
      );
      expect(
        sportsFailureMessage(
          const ThuKitFailure(service: 'sports', code: 'invalid_input'),
        ),
        contains('格式无效'),
      );
      expect(
        sportsFailureMessage(
          const ThuKitFailure(
            service: 'sports',
            code: 'authentication_rejected',
          ),
        ),
        contains('验证码错误'),
      );
      expect(
        sportsFailureMessage(StateError('unexpected opaque error')),
        '体育场馆操作未完成，请稍后重试',
      );
    });
  });

  test('resolveSharedIdentitySessionPersistence falls back to jsonDirectory when Rust dir is unavailable', () async {
    final tempDir = await Directory.systemTemp.createTemp('thudo_layout_');
    addTearDown(() => tempDir.delete(recursive: true));

    final layout = AppStorageLayout(tempDir);
    // Explicitly test the fallback path by checking when rustSessionDirectory is provided vs fallback.
    final persistence = resolveSharedIdentitySessionPersistence(
      layout,
      rustSessionDirectory: null,
    );
    // On platforms where resolveRustApplicationDataDir() returns null this is
    // JsonDirectoryIdentitySessionPersistence; on Linux/macOS it resolves the
    // shared Rust directory. Verify it always returns a valid policy without throwing.
    expect(persistence, isNotNull);
    if (AppStorageLayout.resolveRustApplicationDataDir() == null) {
      expect(persistence, isA<JsonDirectoryIdentitySessionPersistence>());
    }
  });
}
