import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:thukit/core.dart' show ThuKitClient;
import 'package:thukit/library_room.dart' as library_room;
import 'package:thukit/reserves.dart' as reserves;
import 'package:thukit/water.dart' as water;

import '../data/thukit_failure.dart';
import 'thukit_client_provider.dart';

/// Gateway for the Campus Study & Life Extra feature (教参检索、研讨间与宿舍订水).
abstract class CampusLifeExtraGateway {
  Future<reserves.ReservesSearch> searchReserves({
    required String bookName,
    int page = 1,
  });

  Future<reserves.ReservesBookDetail> loadReserveBookDetail({
    required String referenceId,
  });

  Future<library_room.LibraryRoomCatalog> loadLibraryRoomCatalog();

  Future<List<library_room.LibraryRoomRecord>> loadLibraryRoomRecords({
    required String begin,
    required String end,
  });

  Future<water.WaterUser> lookupWaterUser({required String deliveryId});

  Future<List<water.WaterBrandOption>> loadWaterBrands();
}

/// SDK-backed implementation wrapping [ThuKitClient.reserves],
/// [ThuKitClient.libraryRoom], and [ThuKitClient.water].
class ClientCampusLifeExtraGateway implements CampusLifeExtraGateway {
  ClientCampusLifeExtraGateway(this._client);

  final ThuKitClient _client;

  @override
  Future<reserves.ReservesSearch> searchReserves({
    required String bookName,
    int page = 1,
  }) async {
    final result = await ThuKitFailure.guard(
      () => _client.reserves.search(bookName: bookName, page: page),
    );
    return result.data;
  }

  @override
  Future<reserves.ReservesBookDetail> loadReserveBookDetail({
    required String referenceId,
  }) async {
    final result = await ThuKitFailure.guard(
      () => _client.reserves.detail(referenceId: referenceId),
    );
    return result.data;
  }

  @override
  Future<library_room.LibraryRoomCatalog> loadLibraryRoomCatalog() async {
    final result = await ThuKitFailure.guard(
      () => _client.libraryRoom.catalog(),
    );
    return result.data;
  }

  @override
  Future<List<library_room.LibraryRoomRecord>> loadLibraryRoomRecords({
    required String begin,
    required String end,
  }) async {
    final result = await ThuKitFailure.guard(
      () => _client.libraryRoom.records(begin: begin, end: end),
    );
    return result.data;
  }

  @override
  Future<water.WaterUser> lookupWaterUser({required String deliveryId}) =>
      ThuKitFailure.guard(() => _client.water.user(deliveryId: deliveryId));

  @override
  Future<List<water.WaterBrandOption>> loadWaterBrands() =>
      ThuKitFailure.guard(water.WaterClient.brands);
}

/// Formats a 21-day `YYYY-MM-DD` date window (7 days before through 14 days
/// after [anchor]), staying within [library_room.LibraryRoomClient.maxWindowDays].
({String begin, String end}) defaultLibraryRoomRecordWindow([
  DateTime? anchor,
]) {
  final now = anchor ?? DateTime.now();
  final base = DateTime(now.year, now.month, now.day);
  final start = base.subtract(const Duration(days: 7));
  final finish = base.add(const Duration(days: 14));
  String fmt(DateTime date) =>
      '${date.year.toString().padLeft(4, '0')}-'
      '${date.month.toString().padLeft(2, '0')}-'
      '${date.day.toString().padLeft(2, '0')}';
  return (begin: fmt(start), end: fmt(finish));
}

final thuKitCampusLifeExtraGatewayProvider =
    FutureProvider<CampusLifeExtraGateway>((ref) async {
      final client = await ref.watch(thuKitClientProvider.future);
      return ClientCampusLifeExtraGateway(client);
    });

final libraryRoomCatalogProvider =
    FutureProvider.autoDispose<library_room.LibraryRoomCatalog>((ref) async {
      final gateway = await ref.watch(
        thuKitCampusLifeExtraGatewayProvider.future,
      );
      return gateway.loadLibraryRoomCatalog();
    });

final libraryRoomRecordsProvider =
    FutureProvider.autoDispose<List<library_room.LibraryRoomRecord>>((
      ref,
    ) async {
      final gateway = await ref.watch(
        thuKitCampusLifeExtraGatewayProvider.future,
      );
      final window = defaultLibraryRoomRecordWindow();
      return gateway.loadLibraryRoomRecords(
        begin: window.begin,
        end: window.end,
      );
    });

final waterBrandsProvider =
    FutureProvider.autoDispose<List<water.WaterBrandOption>>((ref) async {
      final gateway = await ref.watch(
        thuKitCampusLifeExtraGatewayProvider.future,
      );
      return gateway.loadWaterBrands();
    });

final reserveBookDetailProvider =
    FutureProvider.autoDispose.family<reserves.ReservesBookDetail, String>((
      ref,
      referenceId,
    ) async {
      final gateway = await ref.watch(
        thuKitCampusLifeExtraGatewayProvider.future,
      );
      return gateway.loadReserveBookDetail(referenceId: referenceId);
    });

final reservesSearchProvider =
    AsyncNotifierProvider.autoDispose<
      ReservesSearchController,
      reserves.ReservesSearch?
    >(ReservesSearchController.new);

class ReservesSearchController extends AsyncNotifier<reserves.ReservesSearch?> {
  String _lastQuery = '';
  int _lastPage = 1;

  String get lastQuery => _lastQuery;
  int get lastPage => _lastPage;

  @override
  Future<reserves.ReservesSearch?> build() async => null;

  Future<void> search(String bookName, {int page = 1}) async {
    final trimmed = bookName.trim();
    if (trimmed.isEmpty) {
      _lastQuery = '';
      _lastPage = 1;
      state = const AsyncData(null);
      return;
    }
    _lastQuery = trimmed;
    _lastPage = page;
    state = const AsyncLoading();
    final next = await AsyncValue.guard(() async {
      final gateway = await ref.read(
        thuKitCampusLifeExtraGatewayProvider.future,
      );
      return gateway.searchReserves(bookName: trimmed, page: page);
    });
    if (!ref.mounted) return;
    state = next;
  }

  Future<void> retry() async {
    if (_lastQuery.isEmpty) return;
    await search(_lastQuery, page: _lastPage);
  }

  void clear() {
    _lastQuery = '';
    _lastPage = 1;
    state = const AsyncData(null);
  }
}

final waterUserLookupProvider =
    AsyncNotifierProvider.autoDispose<
      WaterUserLookupController,
      water.WaterUser?
    >(WaterUserLookupController.new);

class WaterUserLookupController extends AsyncNotifier<water.WaterUser?> {
  String _lastDeliveryId = '';

  String get lastDeliveryId => _lastDeliveryId;

  @override
  Future<water.WaterUser?> build() async => null;

  Future<void> lookup(String deliveryId) async {
    final trimmed = deliveryId.trim();
    if (trimmed.isEmpty) {
      _lastDeliveryId = '';
      state = const AsyncData(null);
      return;
    }
    _lastDeliveryId = trimmed;
    state = const AsyncLoading();
    final next = await AsyncValue.guard(() async {
      final gateway = await ref.read(
        thuKitCampusLifeExtraGatewayProvider.future,
      );
      return gateway.lookupWaterUser(deliveryId: trimmed);
    });
    if (!ref.mounted) return;
    state = next;
  }

  Future<void> retry() async {
    if (_lastDeliveryId.isEmpty) return;
    await lookup(_lastDeliveryId);
  }

  void clear() {
    _lastDeliveryId = '';
    state = const AsyncData(null);
  }
}

/// Maps structured SDK failures from reserves, library_room, and water into
/// concise Chinese user-facing messages.
String campusLifeExtraErrorMessage(Object error) {
  if (error is ThuKitFailure) {
    final specific = switch ((error.service, error.code)) {
      ('reserves', 'session_required') => '请先完成统一认证后再检索馆藏教参',
      ('reserves', 'session_expired') => '教参检索会话已过期，请重新登录',
      ('reserves', 'invalid_input') => '请输入有效的教参书名关键字',
      ('reserves', 'context_mismatch') => '教参记录引用已失效，请重新检索后查看',
      ('library_room', 'session_required') => '请先完成统一认证后再查看研讨间',
      ('library_room', 'session_expired') => '研讨间会话已过期，请重新登录',
      ('library_room', 'invalid_input') => '研讨间查询日期范围无效，请稍后重试',
      ('water', 'invalid_input') => '配送号格式无效，请检查后重试',
      ('water', 'service_unavailable') => '订水服务暂时不可用，请稍后重试',
      ('water', 'network_unavailable') => '订水服务网络连接失败，请稍后重试',
      _ => null,
    };
    if (specific != null) return specific;
  }
  return thuKitErrorMessage(error);
}
