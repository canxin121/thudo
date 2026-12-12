import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:thukit/core.dart' show ThuKitException;
import 'package:thukit/sports.dart' as sdk;

import '../data/thukit_failure.dart';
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

/// Production [SportsGateway] backed by the app-scoped [sdk.ThuKitClient].
class ClientSportsGateway implements SportsGateway {
  const ClientSportsGateway(this._client);

  final sdk.ThuKitClient _client;

  @override
  Future<sdk.ReadResult<sdk.SportsResources>> resources({
    required String gymId,
    required String itemId,
    required String date,
  }) => ThuKitFailure.guard(
    () => _client.sports.resources(gymId: gymId, itemId: itemId, date: date),
  );

  @override
  Future<sdk.ReadResult<List<sdk.SportsReservationRecord>>> records() =>
      ThuKitFailure.guard(() => _client.sports.records());

  @override
  Future<sdk.SportsCaptcha> captcha() =>
      ThuKitFailure.guard(() => _client.sports.captcha());

  @override
  Future<void> makeOrder(sdk.SportsSlotReference slot, String captcha) =>
      ThuKitFailure.guard(() => _client.sports.makeOrder(slot, captcha));

  @override
  Future<void> cancelReservation(sdk.SportsReservationReference reservation) =>
      ThuKitFailure.guard(() => _client.sports.cancelReservation(reservation));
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
      'authentication_rejected' => '验证码错误或预约条件不满足，请刷新验证码后重试',
      _ => null,
    };
    if (specific != null) return specific;
  }
  return thuKitErrorMessage(failure);
}

/// Shared sports gateway derived from the app-owned [thuKitClientProvider].
final thuKitSportsGatewayProvider = FutureProvider<SportsGateway>((ref) async {
  final client = await ref.watch(thuKitClientProvider.future);
  return ClientSportsGateway(client);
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
    state = const AsyncLoading();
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
