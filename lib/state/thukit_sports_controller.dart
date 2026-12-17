import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'swr_async_value.dart';
import 'package:thukit/core.dart' show ThuKitException;
import 'package:thukit/sports.dart' as sdk;

import '../core/service_data_sync.dart';
import '../data/thukit_failure.dart';
import 'thukit_client_provider.dart';

void _invalidateOnSyncBusReset(Ref ref) {
  var lastResetGen = ServiceDataSyncBus.instance.resetGeneration;
  void handleReset() {
    if (!ref.mounted) return;
    final nextResetGen = ServiceDataSyncBus.instance.resetGeneration;
    if (nextResetGen == lastResetGen) return;
    lastResetGen = nextResetGen;
    ref.invalidateSelf();
  }

  ServiceDataSyncBus.instance.addListener(handleReset);
  ref.onDispose(() => ServiceDataSyncBus.instance.removeListener(handleReset));
}

/// Immutable query key for a single sports venue/item/date availability read.
class SportsResourcesQuery {
  const SportsResourcesQuery({
    required this.gymId,
    required this.itemId,
    required this.date,
  });

  /// Digit string identifying the venue (gymId).
  final String gymId;

  /// Digit string identifying the sport/item (itemId).
  final String itemId;

  /// Calendar day formatted as `YYYY-MM-DD`.
  final String date;

  SportsResourcesQuery copyWith({
    String? gymId,
    String? itemId,
    String? date,
  }) => SportsResourcesQuery(
    gymId: gymId ?? this.gymId,
    itemId: itemId ?? this.itemId,
    date: date ?? this.date,
  );

  @override
  bool operator ==(Object other) =>
      other is SportsResourcesQuery &&
      other.gymId == gymId &&
      other.itemId == itemId &&
      other.date == date;

  @override
  int get hashCode => Object.hash(gymId, itemId, date);
}

/// Curated preset for a Tsinghua sports venue and item pair.
class SportsVenuePreset {
  const SportsVenuePreset({
    required this.label,
    required this.venueName,
    required this.itemName,
    required this.gymId,
    required this.itemId,
  });

  final String label;
  final String venueName;
  final String itemName;
  final String gymId;
  final String itemId;
}

const List<SportsVenuePreset> defaultSportsVenuePresets = [
  SportsVenuePreset(
    label: '气膜馆 · 羽毛球',
    venueName: '气膜馆',
    itemName: '羽毛球',
    gymId: '3998000',
    itemId: '4045681',
  ),
  SportsVenuePreset(
    label: '综体 · 羽毛球',
    venueName: '综合体育馆',
    itemName: '羽毛球',
    gymId: '4797914',
    itemId: '4797899',
  ),
  SportsVenuePreset(
    label: '综体 · 乒乓球',
    venueName: '综合体育馆',
    itemName: '乒乓球',
    gymId: '4797914',
    itemId: '4797900',
  ),
  SportsVenuePreset(
    label: '西体 · 羽毛球',
    venueName: '西体育馆',
    itemName: '羽毛球',
    gymId: '4836273',
    itemId: '4836274',
  ),
];

/// Formats a local [DateTime] into `YYYY-MM-DD` for sports venue queries.
String formatSportsDate(DateTime date) {
  final year = date.year.toString().padLeft(4, '0');
  final month = date.month.toString().padLeft(2, '0');
  final day = date.day.toString().padLeft(2, '0');
  return '$year-$month-$day';
}

/// Boundary wrapping all ThuKit sports read and write operations.
abstract interface class SportsGateway {
  Future<sdk.ReadResult<sdk.SportsResources>> resources({
    required String gymId,
    required String itemId,
    required String date,
  });

  Future<sdk.ReadResult<List<sdk.SportsReservationRecord>>> records();

  Future<void> makeOrder(sdk.SportsSlotReference slot, String captcha);

  Future<void> cancelReservation(sdk.SportsReservationReference reservation);
}

/// Production [SportsGateway] delegating directly to [sdk.SportsClient].
final class ClientSportsGateway implements SportsGateway {
  const ClientSportsGateway(this._client);

  final sdk.SportsClient _client;

  @override
  Future<sdk.ReadResult<sdk.SportsResources>> resources({
    required String gymId,
    required String itemId,
    required String date,
  }) => ThuKitFailure.guard(
    () => _client.resources(gymId: gymId, itemId: itemId, date: date),
  );

  @override
  Future<sdk.ReadResult<List<sdk.SportsReservationRecord>>> records() =>
      ThuKitFailure.guard(_client.records);

  @override
  Future<void> makeOrder(sdk.SportsSlotReference slot, String captcha) =>
      ThuKitFailure.guard(() => _client.makeOrder(slot, captcha));

  @override
  Future<void> cancelReservation(sdk.SportsReservationReference reservation) =>
      ThuKitFailure.guard(() => _client.cancelReservation(reservation));
}

/// Maps structured SDK failures to user-facing Chinese messages for sports.
String sportsFailureMessage(Object error) {
  final failure = switch (error) {
    ThuKitFailure() => error,
    ThuKitException() => ThuKitFailure.fromSdk(error),
    _ => null,
  };
  if (failure == null) {
    return '体育场馆操作未完成，请稍后重试';
  }
  if (failure.service == 'sports') {
    final specific = switch (failure.code) {
      'outcome_unconfirmed' => '提交结果尚未确认，请勿重复提交，请刷新「我的预约」核实当前状态',
      'context_mismatch' => '当前时段或预约引用已失效，请刷新列表后重试',
      'invalid_input' => '场馆编号、项目编号、日期或验证码格式无效，请检查后重试',
      'authentication_rejected' => '身份验证未通过或预约条件不满足，请重新登录后重试',
      _ => null,
    };
    if (specific != null) return specific;
  }
  return thuKitErrorMessage(failure);
}

/// Sports v2 gateway backed by `package:thukit/sports.dart` ([sdk.SportsClient]).
abstract interface class SportsV2Gateway {
  Future<List<sdk.VenuePeriodSlot>> readVenuePeriodAvailability({
    required String sceneUuid,
    required String siteUuid,
    required String siteType,
    required String startDate,
    required String endDate,
    required String startTime,
    required String endTime,
  });

  Future<List<sdk.VenueCreditRecord>> readVenueUserCredit({
    int pageNum = 1,
    int pageSize = 20,
  });

  Future<List<sdk.VenueHistoryRecord>> readVenueHistoryRecords({
    required String year,
    required String startDate,
    required String endDate,
    int pageNum = 1,
    int pageSize = 20,
  });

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
  });

  Future<sdk.VenueCancelReserveReceipt> venueCancelReserve(String resvUuid);
}

/// Production [SportsV2Gateway] delegating directly to [sdk.SportsClient].
final class ClientSportsV2Gateway implements SportsV2Gateway {
  const ClientSportsV2Gateway(this._client);

  final sdk.SportsClient _client;

  @override
  Future<List<sdk.VenuePeriodSlot>> readVenuePeriodAvailability({
    required String sceneUuid,
    required String siteUuid,
    required String siteType,
    required String startDate,
    required String endDate,
    required String startTime,
    required String endTime,
  }) => ThuKitFailure.guard(
    () => _client.readVenuePeriodAvailability(
      sceneUuid: sceneUuid,
      siteUuid: siteUuid,
      siteType: siteType,
      startDate: startDate,
      endDate: endDate,
      startTime: startTime,
      endTime: endTime,
    ),
  );

  @override
  Future<List<sdk.VenueCreditRecord>> readVenueUserCredit({
    int pageNum = 1,
    int pageSize = 20,
  }) => ThuKitFailure.guard(
    () => _client.readVenueUserCredit(pageNum: pageNum, pageSize: pageSize),
  );

  @override
  Future<List<sdk.VenueHistoryRecord>> readVenueHistoryRecords({
    required String year,
    required String startDate,
    required String endDate,
    int pageNum = 1,
    int pageSize = 20,
  }) => ThuKitFailure.guard(
    () => _client.readVenueHistoryRecords(
      year: year,
      startDate: startDate,
      endDate: endDate,
      pageNum: pageNum,
      pageSize: pageSize,
    ),
  );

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
  }) => ThuKitFailure.guard(
    () => _client.venueAddReserve(
      sceneUuid: sceneUuid,
      sceneUseType: sceneUseType,
      siteUuid: siteUuid,
      siteType: siteType,
      resvKind: resvKind,
      resvMember: resvMember,
      reserveTime: reserveTime,
      payType: payType,
      purchaseUuid: purchaseUuid,
      lockKey: lockKey,
      ignoreError: ignoreError,
      captcha: captcha,
    ),
  );

  @override
  Future<sdk.VenueCancelReserveReceipt> venueCancelReserve(String resvUuid) =>
      ThuKitFailure.guard(() => _client.venueCancelReserve(resvUuid));
}

/// Shared Sports v2 gateway backed directly by [thuKitClientProvider].
final thuKitSportsV2GatewayProvider = FutureProvider<SportsV2Gateway?>((
  ref,
) async {
  try {
    final client = await ref.watch(thuKitClientProvider.future);
    return ClientSportsV2Gateway(client.sports);
  } on Object catch (error, stackTrace) {
    debugPrint(
      'thuKitSportsV2GatewayProvider failed to initialize ThuKitClient: $error',
    );
    Error.throwWithStackTrace(error, stackTrace);
  }
}, retry: (_, _) => null);

/// Actions controller for Sports v2 operations (`package:thukit/sports.dart`).
class SportsV2ActionsController {
  const SportsV2ActionsController(this._ref);

  final Ref _ref;

  Future<SportsV2Gateway> _requireGateway() async {
    final gateway = await _ref.read(thuKitSportsV2GatewayProvider.future);
    if (gateway == null) {
      throw const ThuKitFailure(service: 'sports', code: 'not_available');
    }
    return gateway;
  }

  Future<List<sdk.VenuePeriodSlot>> readVenuePeriodAvailability({
    required String sceneUuid,
    required String siteUuid,
    required String siteType,
    required String startDate,
    required String endDate,
    required String startTime,
    required String endTime,
  }) async {
    final gateway = await _requireGateway();
    return gateway.readVenuePeriodAvailability(
      sceneUuid: sceneUuid,
      siteUuid: siteUuid,
      siteType: siteType,
      startDate: startDate,
      endDate: endDate,
      startTime: startTime,
      endTime: endTime,
    );
  }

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
    final gateway = await _requireGateway();
    return gateway.venueAddReserve(
      sceneUuid: sceneUuid,
      sceneUseType: sceneUseType,
      siteUuid: siteUuid,
      siteType: siteType,
      resvKind: resvKind,
      resvMember: resvMember,
      reserveTime: reserveTime,
      payType: payType,
      purchaseUuid: purchaseUuid,
      lockKey: lockKey,
      ignoreError: ignoreError,
      captcha: captcha,
    );
  }

  Future<sdk.VenueCancelReserveReceipt> venueCancelReserve(
    String resvUuid,
  ) async {
    final gateway = await _requireGateway();
    return gateway.venueCancelReserve(resvUuid);
  }
}

final sportsV2ActionsProvider = Provider<SportsV2ActionsController>(
  SportsV2ActionsController.new,
);

/// Shared sports gateway backed directly by [thuKitClientProvider].
final thuKitSportsGatewayProvider = FutureProvider<SportsGateway>((ref) async {
  final client = await ref.watch(thuKitClientProvider.future);
  return ClientSportsGateway(client.sports);
});

/// Live availability read for one `(gymId, itemId, date)` tuple.
final sportsResourcesProvider = FutureProvider.autoDispose
    .family<sdk.ReadResult<sdk.SportsResources>, SportsResourcesQuery>(
      (ref, query) async {
        _invalidateOnSyncBusReset(ref);
        final gateway = await ref.watch(thuKitSportsGatewayProvider.future);
        return gateway.resources(
          gymId: query.gymId,
          itemId: query.itemId,
          date: query.date,
        );
      },
      retry: (_, _) => null,
    );

/// Account-bound sports reservations and one-shot booking/withdrawal actions.
final sportsRecordsProvider =
    AsyncNotifierProvider.autoDispose<
      SportsRecordsController,
      sdk.ReadResult<List<sdk.SportsReservationRecord>>
    >(SportsRecordsController.new, retry: (_, _) => null);

class SportsRecordsController
    extends AsyncNotifier<sdk.ReadResult<List<sdk.SportsReservationRecord>>> {
  Future<void>? _refresh;
  int _generation = 0;

  @override
  Future<sdk.ReadResult<List<sdk.SportsReservationRecord>>> build() async {
    final generation = ++_generation;
    _refresh = null;
    var lastResetGen = ServiceDataSyncBus.instance.resetGeneration;
    void handleReset() {
      if (!ref.mounted || generation != _generation) return;
      final nextResetGen = ServiceDataSyncBus.instance.resetGeneration;
      if (nextResetGen == lastResetGen) return;
      lastResetGen = nextResetGen;
      ref.invalidateSelf();
    }

    ServiceDataSyncBus.instance.addListener(handleReset);
    ref.onDispose(() {
      _generation++;
      ServiceDataSyncBus.instance.removeListener(handleReset);
    });
    final gateway = await ref.watch(thuKitSportsGatewayProvider.future);
    final result = await gateway.records();
    if (!ref.mounted || generation != _generation) {
      throw StateError('体育场馆预约会话已改变');
    }
    return result;
  }

  /// Reloads the account's reservation list from the venue.
  Future<void> refresh() {
    if (_refresh != null) return _refresh!;
    if (state.isLoading) return Future<void>.value();
    final generation = _generation;
    state = state.toSwrLoading();
    return _refresh = () async {
      try {
        final gateway = await ref.read(thuKitSportsGatewayProvider.future);
        if (!ref.mounted || generation != _generation) return;
        final result = await gateway.records();
        if (ref.mounted && generation == _generation) {
          state = AsyncData(result);
        }
      } on Object catch (error, stack) {
        if (ref.mounted && generation == _generation) {
          state = AsyncError(error, stack);
        }
      } finally {
        if (generation == _generation) _refresh = null;
      }
    }();
  }

  /// Submits one booking order for [slot] with user-entered [captcha].
  ///
  /// The SDK dispatches the order exactly once and spends [slot]; callers must
  /// never automatically replay this method on failure.
  Future<void> makeOrder({
    required sdk.SportsSlotReference slot,
    required String captcha,
    SportsResourcesQuery? refreshQuery,
  }) async {
    final gateway = await ref.read(thuKitSportsGatewayProvider.future);
    try {
      await gateway.makeOrder(slot, captcha);
    } finally {
      if (ref.mounted) {
        if (refreshQuery != null) {
          ref.invalidate(sportsResourcesProvider(refreshQuery));
        }
        ref.invalidateSelf();
      }
    }
  }

  /// Withdraws one reservation from the latest records read.
  ///
  /// The SDK dispatches the withdrawal exactly once and spends [reservation].
  Future<void> cancelReservation(
    sdk.SportsReservationReference reservation, {
    SportsResourcesQuery? refreshQuery,
  }) async {
    final gateway = await ref.read(thuKitSportsGatewayProvider.future);
    try {
      await gateway.cancelReservation(reservation);
    } finally {
      if (ref.mounted) {
        if (refreshQuery != null) {
          ref.invalidate(sportsResourcesProvider(refreshQuery));
        }
        ref.invalidateSelf();
      }
    }
  }
}
