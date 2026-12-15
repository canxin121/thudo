import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'swr_async_value.dart';
import 'package:thukit/core.dart' show ThuKitException;
import 'package:thukit/read.dart'
    show CacheFreshness, ReadCoverage, ReadMetadata, ReadResult, ReadSource;
import 'package:thukit/sports.dart' as sdk;

import '../data/campus_native_bridge.dart';
import '../data/campus_runtime.dart';
import '../data/thukit_failure.dart';
import 'campus_auth_controller.dart';
import 'thukit_client_provider.dart';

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

/// Formats a [DateTime] into the `YYYY-MM-DD` string required by the SDK.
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

  Future<sdk.SportsCaptcha> captcha();

  Future<void> makeOrder(sdk.SportsSlotReference slot, String captcha);

  Future<void> cancelReservation(sdk.SportsReservationReference reservation);
}

class _RuntimeSportsSlotReference implements sdk.SportsSlotReference {
  const _RuntimeSportsSlotReference(this.selector);

  final String selector;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _RuntimeSportsReservationReference
    implements sdk.SportsReservationReference {
  const _RuntimeSportsReservationReference(this.selector);

  final String selector;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Production [SportsGateway] backed by the app's single authenticated
/// `CampusRuntime` session ([ExtraCampusModulesRuntimeGateway]).
class RuntimeSportsGateway implements SportsGateway {
  const RuntimeSportsGateway(this._runtime);

  final ExtraCampusModulesRuntimeGateway _runtime;

  @override
  Future<sdk.ReadResult<sdk.SportsResources>> resources({
    required String gymId,
    required String itemId,
    required String date,
  }) => _guardSportsRuntime(() async {
    final dto = await _runtime.loadSportsResourcesResult(
      gymId: gymId,
      itemId: itemId,
      date: date,
    );
    return ReadResult(
      data: sdk.SportsResources(
        count: dto.resources.count,
        init: dto.resources.init,
        phone: dto.resources.phone,
        data: dto.resources.data
            .map(
              (slot) => sdk.SportsResource(
                resId: slot.resId,
                resHash: slot.resHash,
                timeSession: slot.timeSession,
                fieldName: slot.fieldName,
                overlaySize: slot.overlaySize,
                canNetBook: slot.canNetBook,
                cost: slot.cost,
                bookId: slot.bookId,
                locked: slot.locked,
                userType: slot.userType,
                paymentStatus: slot.paymentStatus,
                bookable: slot.selector == null
                    ? null
                    : _RuntimeSportsSlotReference(slot.selector!),
              ),
            )
            .toList(growable: false),
      ),
      metadata: _sportsReadMetadata(
        generatedAt: dto.generatedAt,
        source: dto.source,
        status: dto.status,
      ),
    );
  });

  @override
  Future<sdk.ReadResult<List<sdk.SportsReservationRecord>>> records() =>
      _guardSportsRuntime(() async {
        final dto = await _runtime.loadSportsRecordsResult();
        return ReadResult(
          data: dto.records
              .map(
                (record) => sdk.SportsReservationRecord(
                  name: record.name,
                  field: record.field,
                  time: record.time,
                  price: record.price,
                  method: record.method,
                  bookTimestamp: record.bookTimestamp == null
                      ? null
                      : _sportsPlatformInt64ToBigInt(
                          record.bookTimestamp!,
                        ).toInt(),
                  bookId: record.bookId,
                  payId: record.payId,
                  withdrawable: record.selector == null
                      ? null
                      : _RuntimeSportsReservationReference(record.selector!),
                ),
              )
              .toList(growable: false),
          metadata: _sportsReadMetadata(
            generatedAt: dto.generatedAt,
            source: dto.source,
            status: dto.status,
          ),
        );
      });

  @override
  Future<sdk.SportsCaptcha> captcha() => _guardSportsRuntime(() async {
    final dto = await _runtime.loadSportsCaptcha();
    return sdk.SportsCaptcha(contentType: dto.contentType, bytes: dto.bytes);
  });

  @override
  Future<void> makeOrder(sdk.SportsSlotReference slot, String captcha) =>
      _guardSportsRuntime(() async {
        if (slot is! _RuntimeSportsSlotReference) {
          throw const ThuKitFailure(
            service: 'sports',
            code: 'context_mismatch',
          );
        }
        await _runtime.bookSportsSlot(
          selector: slot.selector,
          captcha: captcha,
        );
      });

  @override
  Future<void> cancelReservation(sdk.SportsReservationReference reservation) =>
      _guardSportsRuntime(() async {
        if (reservation is! _RuntimeSportsReservationReference) {
          throw const ThuKitFailure(
            service: 'sports',
            code: 'context_mismatch',
          );
        }
        await _runtime.cancelSportsReservation(selector: reservation.selector);
      });
}

/// Maps structured SDK failures to user-facing Chinese messages for sports.
String sportsFailureMessage(Object error) {
  if (error is CampusNativeBridgeException) {
    return CampusNativeBridgeException.message;
  }
  final failure = switch (error) {
    ThuKitFailure() => error,
    ThuKitException() => ThuKitFailure.fromSdk(error),
    _ => null,
  };
  if (failure == null) {
    final runtimeMsg = runtimeErrorMessage(error);
    if (runtimeMsg != '请求未完成，原因尚未确认，请重试') {
      return runtimeMsg;
    }
    return '体育场馆操作未完成，请稍后重试';
  }
  if (failure.service == 'sports') {
    final specific = switch (failure.code) {
      'outcome_unconfirmed' => '提交结果尚未确认，请勿重复提交，请刷新「我的预约」核实当前状态',
      'context_mismatch' => '当前时段或预约引用已失效，请刷新列表后重试',
      'invalid_input' => '场馆编号、项目编号、日期或验证码格式无效，请检查后重试',
      'authentication_rejected' => '验证码错误或预约条件不满足，请刷新验证码后重试',
      _ => null,
    };
    if (specific != null) return specific;
  }
  return thuKitErrorMessage(failure);
}

/// Shared sports gateway derived from the app's single authenticated
/// [campusRuntimeProvider].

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

  Future<void> updatePhone(String phone);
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
  }) => _guardSportsRuntime(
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
  }) => _guardSportsRuntime(
    () => _client.readVenueUserCredit(pageNum: pageNum, pageSize: pageSize),
  );

  @override
  Future<List<sdk.VenueHistoryRecord>> readVenueHistoryRecords({
    required String year,
    required String startDate,
    required String endDate,
    int pageNum = 1,
    int pageSize = 20,
  }) => _guardSportsRuntime(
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
  }) => _guardSportsRuntime(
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
      _guardSportsRuntime(() => _client.venueCancelReserve(resvUuid));

  @override
  Future<void> updatePhone(String phone) =>
      _guardSportsRuntime(() => _client.updatePhone(phone));
}

/// Compatibility adapter for isolated widget tests that override
/// [campusRuntimeProvider] with a fake [P3CampusRuntimeGateway].
final class _P3RuntimeSportsV2Adapter implements SportsV2Gateway {
  const _P3RuntimeSportsV2Adapter(this._p3);

  final P3CampusRuntimeGateway _p3;

  @override
  Future<List<sdk.VenuePeriodSlot>> readVenuePeriodAvailability({
    required String sceneUuid,
    required String siteUuid,
    required String siteType,
    required String startDate,
    required String endDate,
    required String startTime,
    required String endTime,
  }) => _guardSportsRuntime(() async {
    final dto = await _p3.loadSportsVenuePeriodAvailability(
      sceneUuid: sceneUuid,
      siteUuid: siteUuid,
      siteType: siteType,
      startDate: startDate,
      endDate: endDate,
      startTime: startTime,
      endTime: endTime,
    );
    final err = dto.error?.trim();
    if (err != null && err.isNotEmpty) {
      throw StateError(err);
    }
    return dto.slots
        .map(
          (slot) => sdk.VenuePeriodSlot(
            currentDate: slot.currentDate,
            available: slot.available,
            openRanges: slot.openRanges
                .map((r) => (r.startTime, r.endTime))
                .toList(growable: false),
          ),
        )
        .toList(growable: false);
  });

  @override
  Future<List<sdk.VenueCreditRecord>> readVenueUserCredit({
    int pageNum = 1,
    int pageSize = 20,
  }) => _guardSportsRuntime(() async {
    final dto = await _p3.loadSportsVenueCredit(
      pageNum: pageNum,
      pageSize: pageSize,
    );
    return dto.records
        .map(
          (r) => sdk.VenueCreditRecord(
            sceneName: r.sceneName,
            occurDate: r.occurDate,
            score: r.score.toInt(),
            kindType: r.kindType,
            active: r.active,
            memo: r.memo,
          ),
        )
        .toList(growable: false);
  });

  @override
  Future<List<sdk.VenueHistoryRecord>> readVenueHistoryRecords({
    required String year,
    required String startDate,
    required String endDate,
    int pageNum = 1,
    int pageSize = 20,
  }) => _guardSportsRuntime(() async {
    final dto = await _p3.loadSportsVenueHistory(
      year: year,
      startDate: startDate,
      endDate: endDate,
      pageNum: pageNum,
      pageSize: pageSize,
    );
    return dto.records
        .map(
          (r) => sdk.VenueHistoryRecord(
            resvUuid: r.resvUuid,
            sceneName: r.sceneName,
            siteNames: r.siteNames,
            title: r.title,
            resvTime: r.resvTime,
            status: r.status,
          ),
        )
        .toList(growable: false);
  });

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
  }) => Future.error(
    const ThuKitFailure(service: 'sports', code: 'not_available'),
  );

  @override
  Future<sdk.VenueCancelReserveReceipt> venueCancelReserve(String resvUuid) =>
      Future.error(
        const ThuKitFailure(service: 'sports', code: 'not_available'),
      );

  @override
  Future<void> updatePhone(String phone) => Future.error(
    const ThuKitFailure(service: 'sports', code: 'not_available'),
  );
}

/// Shared Sports v2 gateway backed by [ThuKitClient.sports], with automatic
/// compatibility fallback when tests override [campusRuntimeProvider] with a
/// fake [P3CampusRuntimeGateway].
final thuKitSportsV2GatewayProvider = FutureProvider<SportsV2Gateway?>((
  ref,
) async {
  try {
    final runtime = await ref.watch(campusRuntimeProvider.future);
    if (runtime is! FrbCampusRuntimeGateway) {
      if (runtime is P3CampusRuntimeGateway) {
        return _P3RuntimeSportsV2Adapter(runtime as P3CampusRuntimeGateway);
      }
      return null;
    }
  } on Object {
    // Fall through to ThuKitClient when legacy runtime is unavailable.
  }
  try {
    final client = await ref.watch(thuKitClientProvider.future);
    return ClientSportsV2Gateway(client.sports);
  } on Object catch (error, stackTrace) {
    debugPrint('thuKitSportsV2GatewayProvider failed to initialize ThuKitClient: $error');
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

  Future<void> updatePhone(
    String phone, {
    SportsResourcesQuery? refreshQuery,
  }) async {
    final gateway = await _requireGateway();
    await gateway.updatePhone(phone);
    if (refreshQuery != null) {
      _ref.invalidate(sportsResourcesProvider(refreshQuery));
    }
  }
}

final sportsV2ActionsProvider = Provider<SportsV2ActionsController>(
  SportsV2ActionsController.new,
);

final thuKitSportsGatewayProvider = FutureProvider<SportsGateway>((ref) async {
  final runtime = await ref.watch(campusRuntimeProvider.future);
  if (runtime case final ExtraCampusModulesRuntimeGateway extra) {
    return RuntimeSportsGateway(extra);
  }
  throw const ThuKitFailure(service: 'sports', code: 'unsupported');
});

/// Live availability read for one `(gymId, itemId, date)` tuple.
final sportsResourcesProvider = FutureProvider.autoDispose
    .family<sdk.ReadResult<sdk.SportsResources>, SportsResourcesQuery>(
      (ref, query) async {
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
    ref.onDispose(() => _generation++);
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

  /// Fetches a fresh booking captcha image from the venue.
  Future<sdk.SportsCaptcha> fetchCaptcha() async {
    final gateway = await ref.read(thuKitSportsGatewayProvider.future);
    return gateway.captcha();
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

BigInt _sportsPlatformInt64ToBigInt(Object value) =>
    value is BigInt ? value : BigInt.from(value as int);

ReadMetadata _sportsReadMetadata({
  required String generatedAt,
  required String source,
  required String status,
}) {
  return ReadMetadata(
    source: switch (source) {
      'live' => ReadSource.live,
      'cache' => ReadSource.persistentCache,
      _ => ReadSource.unknown,
    },
    freshness: switch ((source, status)) {
      ('live', _) => CacheFreshness.notApplicable,
      ('cache', 'ready') => CacheFreshness.fresh,
      ('cache', 'stale') => CacheFreshness.stale,
      _ => CacheFreshness.unknown,
    },
    observedAt:
        DateTime.tryParse(generatedAt)?.toUtc() ?? DateTime.now().toUtc(),
    coverage: switch (status) {
      'ready' || 'stale' => ReadCoverage.complete,
      'partial' => ReadCoverage.partialCompletionUnconfirmed,
      _ => ReadCoverage.unknown,
    },
  );
}

Future<T> _guardSportsRuntime<T>(Future<T> Function() operation) async {
  try {
    return await operation();
  } on ThuKitFailure {
    rethrow;
  } on ThuKitException catch (error) {
    throw ThuKitFailure.fromSdk(error);
  } on CampusNativeBridgeException {
    rethrow;
  } on Object catch (error) {
    throw _mapSportsRuntimeError(error);
  }
}

ThuKitFailure _mapSportsRuntimeError(Object error) {
  final message = error.toString();
  final diagnostic = RegExp(r'（([a-z0-9_]+)）').firstMatch(message)?.group(1);
  if (diagnostic != null) {
    final mapped = switch (diagnostic) {
      'sports_input' ||
      'sports_config' ||
      'sports_write_request' => 'invalid_input',
      'sports_auth_required' ||
      'sports_write_session_expired' => 'session_expired',
      'sports_network' || 'sports_write_network' => 'network_unavailable',
      'sports_origin' || 'sports_path' => 'redirect_refused',
      'sports_http' || 'sports_write_http' => 'service_unavailable',
      'sports_too_large' => 'incomplete_result',
      'sports_write_unconfirmed' => 'outcome_unconfirmed',
      'sports_write_refused' => 'authentication_rejected',
      'sports_write_not_allowed' => 'not_available',
      _ => 'invalid_response',
    };
    return ThuKitFailure(service: 'sports', code: mapped);
  }
  if (message.contains('选择已失效')) {
    return const ThuKitFailure(service: 'sports', code: 'context_mismatch');
  }
  if (message.contains('尚未登记联系电话') || message.contains('联系电话格式异常')) {
    return const ThuKitFailure(service: 'sports', code: 'not_available');
  }
  if (message.contains('请先完成统一认证') ||
      message.contains('服务会话未建立') ||
      message.contains('服务会话尚未建立')) {
    return const ThuKitFailure(service: 'sports', code: 'session_required');
  }
  if (message.contains('需要交互认证') || message.contains('需要二次认证')) {
    return const ThuKitFailure(service: 'sports', code: 'interaction_required');
  }
  if (message.contains('会话已过期') ||
      message.contains('会话已失效') ||
      message.contains('凭证已失效') ||
      message.contains('需要重新完成统一认证') ||
      message.contains('已过期')) {
    return const ThuKitFailure(service: 'sports', code: 'session_expired');
  }
  if (message.contains('请求过于频繁') || message.contains('429')) {
    return const ThuKitFailure(service: 'sports', code: 'rate_limited');
  }
  if (message.contains('网络连接失败') || message.contains('连接暂时不可用')) {
    return const ThuKitFailure(service: 'sports', code: 'network_unavailable');
  }
  return const ThuKitFailure(service: 'sports', code: 'service_unavailable');
}
