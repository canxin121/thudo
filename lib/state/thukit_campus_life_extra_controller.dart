import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'swr_async_value.dart';
import 'package:thukit/core.dart' show ThuKitClient, ThuKitException;
import 'package:thukit/library_room.dart' as library_room;
import 'package:thukit/reserves.dart' as reserves;
import 'package:thukit/water.dart' as water;

import '../data/campus_native_bridge.dart';
import '../data/campus_runtime.dart';
import '../data/thukit_failure.dart';
import 'campus_auth_controller.dart';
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

/// Runtime-backed implementation routing authenticated reserves and study-room
/// reads through the single shared `CampusRuntime` session, while keeping only
/// account-independent bottled-water lookups lazily backed by [ThuKitClient].
class RuntimeCampusLifeExtraGateway implements CampusLifeExtraGateway {
  RuntimeCampusLifeExtraGateway(
    this._runtime, {
    required this.loadWaterClient,
  });

  final ExtraCampusModulesRuntimeGateway _runtime;
  final Future<ThuKitClient> Function() loadWaterClient;
  int _reservesGeneration = 0;
  final Map<String, ReservesRef> _reservesRefs = {};

  @override
  Future<reserves.ReservesSearch> searchReserves({
    required String bookName,
    int page = 1,
  }) => _guardCampusLifeRuntime('reserves', () async {
    final dto = await _runtime.loadReservesSearchItemsResult(
      bookName: bookName,
      page: page,
    );
    final generation = ++_reservesGeneration;
    _reservesRefs.clear();
    final books = <reserves.ReservesBook>[];
    for (var i = 0; i < dto.books.length; i++) {
      final item = dto.books[i];
      final refId = 'reserves:$generation:$i';
      _reservesRefs[refId] = item.reference;
      books.add(
        reserves.ReservesBook(
          title: item.title,
          imageUrl: item.imageUrl,
          isbn: item.isbn,
          author: item.author,
          publisher: item.publisher,
          referenceId: refId,
        ),
      );
    }
    return reserves.ReservesSearch(
      books: books,
      total: dto.total,
      pageCount: dto.pageCount,
      page: dto.page,
    );
  });

  @override
  Future<reserves.ReservesBookDetail> loadReserveBookDetail({
    required String referenceId,
  }) => _guardCampusLifeRuntime('reserves', () async {
    final reference = _reservesRefs[referenceId];
    if (reference == null) {
      throw const ThuKitFailure(service: 'reserves', code: 'context_mismatch');
    }
    final dto = await _runtime.loadReservesDetailResult(reference: reference);
    final book = dto.book;
    return reserves.ReservesBookDetail(
      title: book.title,
      imageUrl: book.imageUrl,
      author: book.author,
      publisher: book.publisher,
      isbn: book.isbn,
      version: book.version,
      volume: book.volume,
      chapters: book.chapters
          .map(
            (chapter) =>
                reserves.ReservesChapter(title: chapter.title, url: chapter.url),
          )
          .toList(growable: false),
    );
  });

  @override
  Future<library_room.LibraryRoomCatalog> loadLibraryRoomCatalog() =>
      _guardCampusLifeRuntime('library_room', () async {
        final dto = await _runtime.loadLibraryRoomCatalogResult();
        return library_room.LibraryRoomCatalog(
          roomCount: dto.roomCount,
          kinds: dto.kinds
              .map(
                (kind) => library_room.LibraryRoomKind(
                  kindId: kind.kindId,
                  kindName: kind.kindName,
                  rooms: kind.rooms
                      .map(
                        (room) => library_room.LibraryRoom(
                          deviceId: room.deviceId,
                          name: room.name,
                          minReserveMinutes: room.minReserveMinutes,
                        ),
                      )
                      .toList(growable: false),
                ),
              )
              .toList(growable: false),
        );
      });

  @override
  Future<List<library_room.LibraryRoomRecord>> loadLibraryRoomRecords({
    required String begin,
    required String end,
  }) => _guardCampusLifeRuntime('library_room', () async {
    final dto = await _runtime.loadLibraryRoomRecordsResult(
      begin: begin,
      end: end,
    );
    return dto.records
        .map(
          (record) => library_room.LibraryRoomRecord(
            name: record.name,
            deviceName: record.deviceName,
            kindName: record.kindName,
            date: record.date,
            beginTime: record.beginTime,
            endTime: record.endTime,
            members: record.members
                .map((member) => library_room.LibraryRoomMember(name: member.name))
                .toList(growable: false),
          ),
        )
        .toList(growable: false);
  });

  @override
  Future<water.WaterUser> lookupWaterUser({required String deliveryId}) =>
      ThuKitFailure.guard(() async {
        final client = await loadWaterClient();
        return client.water.user(deliveryId: deliveryId);
      });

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
      final runtime = await ref.watch(campusRuntimeProvider.future);
      if (runtime case final ExtraCampusModulesRuntimeGateway extra) {
        return RuntimeCampusLifeExtraGateway(
          extra,
          loadWaterClient: () => ref.read(thuKitClientProvider.future),
        );
      }
      throw const ThuKitFailure(service: 'reserves', code: 'unsupported');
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

/// Write boundary for CAB study-room booking and cancellation backed by
/// [library_room.LibraryRoomClient] (`package:thukit/library_room.dart`).
abstract interface class LibraryRoomWriteGateway {
  Future<library_room.LibraryRoomBookReceipt> bookRoom({
    required BigInt deviceId,
    required BigInt applicantAccNo,
    List<BigInt> memberAccNos = const [],
    required String beginTime,
    required String endTime,
    required String topic,
    String? memo,
    String? captcha,
    int sysKind = 8,
    int memberKind = 1,
    int resvProperty = 0,
  });

  Future<library_room.LibraryRoomCancelReceipt> cancelRoomReservation({
    required String uuid,
    BigInt? resvId,
  });
}

final class ClientLibraryRoomWriteGateway implements LibraryRoomWriteGateway {
  const ClientLibraryRoomWriteGateway(this._client);

  final library_room.LibraryRoomClient _client;

  @override
  Future<library_room.LibraryRoomBookReceipt> bookRoom({
    required BigInt deviceId,
    required BigInt applicantAccNo,
    List<BigInt> memberAccNos = const [],
    required String beginTime,
    required String endTime,
    required String topic,
    String? memo,
    String? captcha,
    int sysKind = 8,
    int memberKind = 1,
    int resvProperty = 0,
  }) => _guardCampusLifeRuntime(
    'library_room',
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
  }) => _guardCampusLifeRuntime(
    'library_room',
    () => _client.cancelRoomReservation(uuid: uuid, resvId: resvId),
  );
}

final class _SafeRuntimeLibraryRoomWriteAdapter
    implements LibraryRoomWriteGateway {
  const _SafeRuntimeLibraryRoomWriteAdapter(this._safeGateway);

  final SafeCampusActionsRuntimeGateway _safeGateway;

  @override
  Future<library_room.LibraryRoomBookReceipt> bookRoom({
    required BigInt deviceId,
    required BigInt applicantAccNo,
    List<BigInt> memberAccNos = const [],
    required String beginTime,
    required String endTime,
    required String topic,
    String? memo,
    String? captcha,
    int sysKind = 8,
    int memberKind = 1,
    int resvProperty = 0,
  }) => _guardCampusLifeRuntime('library_room', () async {
    final result = await _safeGateway.reserveLibraryRoom(
      deviceId: deviceId,
      applicantAccNo: applicantAccNo,
      beginTime: beginTime,
      endTime: endTime,
      topic: topic,
      memo: memo,
      memberAccNos: memberAccNos,
    );
    if (result.error != null && result.error!.trim().isNotEmpty) {
      throw StateError(result.error!.trim());
    }
    return library_room.LibraryRoomBookReceipt(
      uuid: result.uuid,
      resvId: result.resvId,
    );
  });

  @override
  Future<library_room.LibraryRoomCancelReceipt> cancelRoomReservation({
    required String uuid,
    BigInt? resvId,
  }) => _guardCampusLifeRuntime('library_room', () async {
    final result = await _safeGateway.cancelLibraryRoomReservation(
      uuid: uuid,
      resvId: resvId,
    );
    if (result.error != null && result.error!.trim().isNotEmpty) {
      throw StateError(result.error!.trim());
    }
    return library_room.LibraryRoomCancelReceipt(uuid: result.uuid);
  });
}

/// Resolves [LibraryRoomWriteGateway] from the app-scope [ThuKitClient],
/// falling back to [SafeCampusActionsRuntimeGateway] in isolated runtime tests.
final libraryRoomWriteGatewayProvider =
    FutureProvider<LibraryRoomWriteGateway>((ref) async {
      try {
        final runtime = await ref.watch(campusRuntimeProvider.future);
        if (runtime is! FrbCampusRuntimeGateway &&
            runtime is SafeCampusActionsRuntimeGateway) {
          return _SafeRuntimeLibraryRoomWriteAdapter(
            runtime as SafeCampusActionsRuntimeGateway,
          );
        }
      } on Object {
        // Fall through to ThuKitClient when legacy runtime is absent.
      }
      final client = await ref.watch(thuKitClientProvider.future);
      return ClientLibraryRoomWriteGateway(client.libraryRoom);
    }, retry: (_, _) => null);

/// High-level actions controller for booking and cancelling library study rooms.
class LibraryRoomActionsController {
  const LibraryRoomActionsController(this._ref);

  final Ref _ref;

  Future<library_room.LibraryRoomBookReceipt> bookRoom({
    required BigInt deviceId,
    required BigInt applicantAccNo,
    List<BigInt> memberAccNos = const [],
    required String beginTime,
    required String endTime,
    required String topic,
    String? memo,
    String? captcha,
    int sysKind = 8,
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
    return receipt;
  }
}

final libraryRoomActionsProvider = Provider<LibraryRoomActionsController>(
  LibraryRoomActionsController.new,
);


final classroomMyApplicationsProvider =
    FutureProvider.autoDispose<Map<String, dynamic>>((ref) async {
      final client = await ref.watch(thuKitClientProvider.future);
      return _guardCampusLifeRuntime(
        'classrooms',
        () => client.classrooms.myApplications(),
      );
    });

final assessmentHistoryEvaluationsProvider =
    FutureProvider.autoDispose<Map<String, dynamic>>((ref) async {
      final client = await ref.watch(thuKitClientProvider.future);
      return _guardCampusLifeRuntime(
        'assessment',
        () => client.assessment.historyEvaluations(),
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
    state = state.toSwrLoading();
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
    state = state.toSwrLoading();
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
  if (error is CampusNativeBridgeException) {
    return CampusNativeBridgeException.message;
  }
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
  final runtimeMsg = runtimeErrorMessage(error);
  if (runtimeMsg != '请求未完成，原因尚未确认，请重试') {
    return runtimeMsg;
  }
  return thuKitErrorMessage(error);
}

Future<T> _guardCampusLifeRuntime<T>(
  String service,
  Future<T> Function() operation,
) async {
  try {
    return await operation();
  } on ThuKitFailure {
    rethrow;
  } on ThuKitException catch (error) {
    throw ThuKitFailure.fromSdk(error);
  } on CampusNativeBridgeException {
    rethrow;
  } on Object catch (error) {
    throw _mapCampusLifeRuntimeError(service, error);
  }
}

ThuKitFailure _mapCampusLifeRuntimeError(String service, Object error) {
  final message = error.toString();
  final diagnostic = RegExp(r'（([a-z0-9_]+)）').firstMatch(message)?.group(1);
  if (diagnostic != null) {
    final mapped = switch (diagnostic) {
      'reserves_auth_required' ||
      'library_room_auth_required' => 'session_expired',
      'reserves_config' ||
      'reserves_input' ||
      'library_room_config' ||
      'library_room_window' => 'invalid_input',
      'reserves_network' || 'library_room_network' => 'network_unavailable',
      'reserves_origin' ||
      'reserves_path' ||
      'library_room_origin' ||
      'library_room_path' ||
      'library_room_mapping_rejected' => 'redirect_refused',
      'reserves_http' ||
      'library_room_http' ||
      'library_room_deployment' => 'service_unavailable',
      'reserves_reference' => 'context_mismatch',
      'library_room_rejected' => 'not_available',
      'reserves_size' || 'library_room_size' => 'incomplete_result',
      _ => 'invalid_response',
    };
    return ThuKitFailure(service: service, code: mapped);
  }
  if (message.contains('请先完成统一认证') ||
      message.contains('服务会话未建立') ||
      message.contains('服务会话尚未建立')) {
    return ThuKitFailure(service: service, code: 'session_required');
  }
  if (message.contains('需要交互认证') || message.contains('需要二次认证')) {
    return ThuKitFailure(service: service, code: 'interaction_required');
  }
  if (message.contains('会话已过期') ||
      message.contains('会话已失效') ||
      message.contains('凭证已失效') ||
      message.contains('需要重新完成统一认证') ||
      message.contains('已过期')) {
    return ThuKitFailure(service: service, code: 'session_expired');
  }
  if (message.contains('请求过于频繁') || message.contains('429')) {
    return ThuKitFailure(service: service, code: 'rate_limited');
  }
  if (message.contains('网络连接失败') || message.contains('连接暂时不可用')) {
    return ThuKitFailure(service: service, code: 'network_unavailable');
  }
  return ThuKitFailure(service: service, code: 'service_unavailable');
}
