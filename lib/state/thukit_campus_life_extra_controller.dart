import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'swr_async_value.dart';
import 'package:thukit/core.dart' show ThuKitClient, ThuKitException;
import 'package:thukit/library_room.dart' as library_room;
import 'package:thukit/reserves.dart' as reserves;
import 'package:thukit/water.dart' as water;

import '../core/service_data_sync.dart';
import '../data/campus_clock.dart' show campusWallTime;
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

  Future<library_room.LibraryRoomAccountInfo> loadLibraryRoomAccountInfo();

  Future<List<library_room.LibraryRoomAvailability>> loadLibraryRoomAvailability({
    required String resvDate,
    BigInt? kindId,
    BigInt? deviceId,
  });

  Future<List<library_room.LibraryRoomMemberCandidate>> searchLibraryRoomMembers({
    required String query,
  });

  Future<water.WaterUser> lookupWaterUser({required String deliveryId});

  Future<List<water.WaterBrandOption>> loadWaterBrands();
}

/// SDK-backed implementation delegating reserves, library room, and water
/// operations directly to [ThuKitClient].
final class ClientCampusLifeExtraGateway implements CampusLifeExtraGateway {
  const ClientCampusLifeExtraGateway(this._client);

  final ThuKitClient _client;

  @override
  Future<reserves.ReservesSearch> searchReserves({
    required String bookName,
    int page = 1,
  }) => ThuKitFailure.guard(() async {
    final result = await _client.reserves.search(
      bookName: bookName,
      page: page,
    );
    return result.data;
  });

  @override
  Future<reserves.ReservesBookDetail> loadReserveBookDetail({
    required String referenceId,
  }) => ThuKitFailure.guard(() async {
    final result = await _client.reserves.detail(referenceId: referenceId);
    return result.data;
  });

  @override
  Future<library_room.LibraryRoomCatalog> loadLibraryRoomCatalog() =>
      ThuKitFailure.guard(() async {
        final result = await _client.libraryRoom.catalog();
        return result.data;
      });

  @override
  Future<List<library_room.LibraryRoomRecord>> loadLibraryRoomRecords({
    required String begin,
    required String end,
  }) => ThuKitFailure.guard(() async {
    final result = await _client.libraryRoom.records(begin: begin, end: end);
    return result.data;
  });

  @override
  Future<library_room.LibraryRoomAccountInfo> loadLibraryRoomAccountInfo() =>
      ThuKitFailure.guard(() => _client.libraryRoom.accountInfo());

  @override
  Future<List<library_room.LibraryRoomAvailability>> loadLibraryRoomAvailability({
    required String resvDate,
    BigInt? kindId,
    BigInt? deviceId,
  }) => ThuKitFailure.guard(
    () => _client.libraryRoom.availability(
      date: resvDate,
      kindId: kindId,
      deviceId: deviceId,
    ),
  );

  @override
  Future<List<library_room.LibraryRoomMemberCandidate>> searchLibraryRoomMembers({
    required String query,
  }) => ThuKitFailure.guard(
    () => _client.libraryRoom.searchMembers(query),
  );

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
  final now = campusWallTime(anchor ?? DateTime.now());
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
      _invalidateOnSyncBusReset(ref);
      final gateway = await ref.watch(
        thuKitCampusLifeExtraGatewayProvider.future,
      );
      return gateway.loadLibraryRoomCatalog();
    });

final libraryRoomRecordsProvider =
    FutureProvider.autoDispose<List<library_room.LibraryRoomRecord>>((
      ref,
    ) async {
      _invalidateOnSyncBusReset(ref);
      final gateway = await ref.watch(
        thuKitCampusLifeExtraGatewayProvider.future,
      );
      final window = defaultLibraryRoomRecordWindow();
      return gateway.loadLibraryRoomRecords(
        begin: window.begin,
        end: window.end,
      );
    });

final libraryRoomAccountInfoProvider =
    FutureProvider.autoDispose<library_room.LibraryRoomAccountInfo>((
      ref,
    ) async {
      _invalidateOnSyncBusReset(ref);
      final gateway = await ref.watch(
        thuKitCampusLifeExtraGatewayProvider.future,
      );
      return gateway.loadLibraryRoomAccountInfo();
    });

typedef LibraryRoomAvailabilityQuery = ({
  String resvDate,
  BigInt? kindId,
  BigInt? deviceId,
});

final libraryRoomAvailabilityProvider = FutureProvider.autoDispose
    .family<List<library_room.LibraryRoomAvailability>, LibraryRoomAvailabilityQuery>(
      (ref, query) async {
        _invalidateOnSyncBusReset(ref);
        final gateway = await ref.watch(
          thuKitCampusLifeExtraGatewayProvider.future,
        );
        return gateway.loadLibraryRoomAvailability(
          resvDate: query.resvDate,
          kindId: query.kindId,
          deviceId: query.deviceId,
        );
      },
    );

/// Write boundary for CAB study-room booking and cancellation backed by
/// [library_room.LibraryRoomClient] (`package:thukit/library_room.dart`).
abstract interface class LibraryRoomWriteGateway {
  Future<library_room.LibraryRoomBookReceipt> bookRoom({
    required BigInt deviceId,
    BigInt? applicantAccNo,
    List<BigInt> memberAccNos = const [],
    required String beginTime,
    required String endTime,
    required String topic,
    String? memo,
    String? captcha,
    int sysKind = 1,
    int memberKind = 1,
    int resvProperty = 0,
  });

  Future<library_room.LibraryRoomCancelReceipt> cancelRoomReservation({
    required String uuid,
    BigInt? resvId,
  });

  Future<void> updateContact({String? email, String? phone});
}

final class ClientLibraryRoomWriteGateway implements LibraryRoomWriteGateway {
  const ClientLibraryRoomWriteGateway(this._client);

  final library_room.LibraryRoomClient _client;

  @override
  Future<library_room.LibraryRoomBookReceipt> bookRoom({
    required BigInt deviceId,
    BigInt? applicantAccNo,
    List<BigInt> memberAccNos = const [],
    required String beginTime,
    required String endTime,
    required String topic,
    String? memo,
    String? captcha,
    int sysKind = 1,
    int memberKind = 1,
    int resvProperty = 0,
  }) => ThuKitFailure.guard(
    () => _client.bookRoom(
      deviceId: deviceId,
      applicantAccNo: applicantAccNo,
      memberAccNos: memberAccNos,
      beginTime: beginTime,
      endTime: endTime,
      topic: topic,
      memo: memo,
      captcha: captcha,
      sysKind: sysKind,
      memberKind: memberKind,
      resvProperty: resvProperty,
    ),
  );

  @override
  Future<library_room.LibraryRoomCancelReceipt> cancelRoomReservation({
    required String uuid,
    BigInt? resvId,
  }) => ThuKitFailure.guard(
    () => _client.cancelRoomReservation(uuid: uuid, resvId: resvId),
  );

  @override
  Future<void> updateContact({String? email, String? phone}) =>
      ThuKitFailure.guard(
        () => _client.updateContact(email: email, phone: phone),
      );
}

/// Resolves [LibraryRoomWriteGateway] directly from [thuKitClientProvider].
final libraryRoomWriteGatewayProvider =
    FutureProvider<LibraryRoomWriteGateway>((ref) async {
      final client = await ref.watch(thuKitClientProvider.future);
      return ClientLibraryRoomWriteGateway(client.libraryRoom);
    }, retry: (_, _) => null);

/// High-level actions controller for booking and cancelling library study rooms.
class LibraryRoomActionsController {
  const LibraryRoomActionsController(this._ref);

  final Ref _ref;

  Future<library_room.LibraryRoomBookReceipt> bookRoom({
    required BigInt deviceId,
    BigInt? applicantAccNo,
    List<BigInt> memberAccNos = const [],
    required String beginTime,
    required String endTime,
    required String topic,
    String? memo,
    String? captcha,
    int sysKind = 1,
    int memberKind = 1,
    int resvProperty = 0,
  }) async {
    final gateway = await _ref.read(libraryRoomWriteGatewayProvider.future);
    final receipt = await gateway.bookRoom(
      deviceId: deviceId,
      applicantAccNo: applicantAccNo,
      memberAccNos: memberAccNos,
      beginTime: beginTime,
      endTime: endTime,
      topic: topic,
      memo: memo,
      captcha: captcha,
      sysKind: sysKind,
      memberKind: memberKind,
      resvProperty: resvProperty,
    );
    _ref.invalidate(libraryRoomRecordsProvider);
    _ref.invalidate(libraryRoomAvailabilityProvider);
    ServiceDataSyncBus.instance.notifyMany(
      const ['library', 'campus_library_rooms'],
    );
    return receipt;
  }

  Future<library_room.LibraryRoomCancelReceipt> cancelRoomReservation({
    required String uuid,
    BigInt? resvId,
  }) async {
    final gateway = await _ref.read(libraryRoomWriteGatewayProvider.future);
    final receipt = await gateway.cancelRoomReservation(
      uuid: uuid,
      resvId: resvId,
    );
    _ref.invalidate(libraryRoomRecordsProvider);
    _ref.invalidate(libraryRoomAvailabilityProvider);
    ServiceDataSyncBus.instance.notifyMany(
      const ['library', 'campus_library_rooms'],
    );
    return receipt;
  }

  Future<void> updateContact({String? email, String? phone}) async {
    final gateway = await _ref.read(libraryRoomWriteGatewayProvider.future);
    await gateway.updateContact(email: email, phone: phone);
    _ref.invalidate(libraryRoomAccountInfoProvider);
  }
}

final libraryRoomActionsProvider = Provider<LibraryRoomActionsController>(
  LibraryRoomActionsController.new,
);

final classroomMyApplicationsProvider =
    FutureProvider.autoDispose<Map<String, dynamic>>((ref) async {
      _invalidateOnSyncBusReset(ref);
      final client = await ref.watch(thuKitClientProvider.future);
      return ThuKitFailure.guard(() => client.classrooms.myApplications());
    });

final assessmentHistoryEvaluationsProvider =
    FutureProvider.autoDispose<Map<String, dynamic>>((ref) async {
      _invalidateOnSyncBusReset(ref);
      final client = await ref.watch(thuKitClientProvider.future);
      return ThuKitFailure.guard(() => client.assessment.historyEvaluations());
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
      _invalidateOnSyncBusReset(ref);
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
  int _generation = 0;
  String _lastQuery = '';
  int _lastPage = 1;

  String get lastQuery => _lastQuery;
  int get lastPage => _lastPage;

  @override
  Future<reserves.ReservesSearch?> build() async {
    ++_generation;
    _lastQuery = '';
    _lastPage = 1;
    var lastResetGen = ServiceDataSyncBus.instance.resetGeneration;
    void handleReset() {
      if (!ref.mounted) return;
      final nextResetGen = ServiceDataSyncBus.instance.resetGeneration;
      if (nextResetGen == lastResetGen) return;
      lastResetGen = nextResetGen;
      _lastQuery = '';
      _lastPage = 1;
      ++_generation;
      ref.invalidateSelf();
    }

    ServiceDataSyncBus.instance.addListener(handleReset);
    ref.onDispose(() {
      _generation++;
      ServiceDataSyncBus.instance.removeListener(handleReset);
    });
    return null;
  }

  Future<void> search(String bookName, {int page = 1}) async {
    final generation = ++_generation;
    final trimmed = bookName.trim();
    if (trimmed.isEmpty) {
      _lastQuery = '';
      _lastPage = 1;
      state = const AsyncData(null);
      return;
    }
    _lastQuery = trimmed;
    _lastPage = page;
    state = state.toSwrLoading();
    final next = await AsyncValue.guard(() async {
      final gateway = await ref.read(
        thuKitCampusLifeExtraGatewayProvider.future,
      );
      return gateway.searchReserves(bookName: trimmed, page: page);
    });
    if (!ref.mounted || generation != _generation) return;
    state = next;
  }

  Future<void> retry() async {
    if (_lastQuery.isEmpty) return;
    await search(_lastQuery, page: _lastPage);
  }

  void clear() {
    ++_generation;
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
  int _generation = 0;
  String _lastDeliveryId = '';

  String get lastDeliveryId => _lastDeliveryId;

  @override
  Future<water.WaterUser?> build() async {
    ++_generation;
    _lastDeliveryId = '';
    var lastResetGen = ServiceDataSyncBus.instance.resetGeneration;
    void handleReset() {
      if (!ref.mounted) return;
      final nextResetGen = ServiceDataSyncBus.instance.resetGeneration;
      if (nextResetGen == lastResetGen) return;
      lastResetGen = nextResetGen;
      _lastDeliveryId = '';
      ++_generation;
      ref.invalidateSelf();
    }

    ServiceDataSyncBus.instance.addListener(handleReset);
    ref.onDispose(() {
      _generation++;
      ServiceDataSyncBus.instance.removeListener(handleReset);
    });
    return null;
  }

  Future<void> lookup(String deliveryId) async {
    final generation = ++_generation;
    final trimmed = deliveryId.trim();
    if (trimmed.isEmpty) {
      _lastDeliveryId = '';
      state = const AsyncData(null);
      return;
    }
    _lastDeliveryId = trimmed;
    state = state.toSwrLoading();
    final next = await AsyncValue.guard(() async {
      final gateway = await ref.read(
        thuKitCampusLifeExtraGatewayProvider.future,
      );
      return gateway.lookupWaterUser(deliveryId: trimmed);
    });
    if (!ref.mounted || generation != _generation) return;
    state = next;
  }

  Future<void> retry() async {
    if (_lastDeliveryId.isEmpty) return;
    await lookup(_lastDeliveryId);
  }

  void clear() {
    ++_generation;
    _lastDeliveryId = '';
    state = const AsyncData(null);
  }
}

/// Maps structured SDK failures from reserves, library_room, and water into
/// concise Chinese user-facing messages.
String campusLifeExtraErrorMessage(Object error) {
  final failure = switch (error) {
    ThuKitFailure() => error,
    ThuKitException() => ThuKitFailure.fromSdk(error),
    _ => null,
  };
  if (failure != null) {
    final specific = switch ((failure.service, failure.code)) {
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
      ('classrooms', 'session_required') => '请先完成统一认证后再查看教室借用申请',
      ('classrooms', 'session_expired') => '教室借用会话已过期，请重新登录',
      ('assessment', 'session_required') => '请先完成统一认证后再查看历史评教记录',
      ('assessment', 'session_expired') => '教学评估会话已过期，请重新登录',
      _ => null,
    };
    if (specific != null) return specific;
    return thuKitErrorMessage(failure);
  }
  return thuKitErrorMessage(error);
}
