import 'dart:async';
import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:forui/forui.dart';
import 'package:thudo/core/core.dart' hide ThudoSurface, ThudoSurfaceTone;
import 'package:thudo/features/overview/widgets/overview_components.dart'
    show ThudoSurface, ThudoSurfaceTone;
import 'package:thukit/thukit.dart' as thukit;

import '../../core/service_data_sync.dart';
import '../../data/campus_clock.dart' show campusWallTime;
import '../../data/thukit_failure.dart';
import '../../state/thukit_client_provider.dart';

/// Gateway abstraction for Teaching Building Study Room Reservation
/// (`https://jxlytj.tsinghua.edu.cn`) enabling offline widget/unit tests.
abstract interface class TeachingStudyRoomGateway {
  Future<String> scenesJson();

  Future<String> chooseSitesJson({String sceneUuid = ''});

  Future<String> availabilityJson({
    required String sceneUuid,
    required String date,
    int pageNum = 1,
    int pageSize = 50,
  });

  Future<String> myReservationsJson({int pageNum = 1, int pageSize = 20});

  Future<String> historyReservationsJson({
    String year = '',
    String startDate = '',
    String endDate = '',
    int pageNum = 1,
    int pageSize = 20,
  });

  Future<String> addReserveJson({
    required String sceneUuid,
    required String siteUuid,
    required String reserveDate,
    required String startTime,
    required String endTime,
    String title = '',
    List<String> memberIds = const <String>[],
    String? remark,
  });

  Future<String> cancelReserveJson({
    required String reserveUuid,
    String? reason,
  });
}

/// Live gateway backed by `ThuKitClient.teachingStudyRoom`.
class ThuKitTeachingStudyRoomGateway implements TeachingStudyRoomGateway {
  const ThuKitTeachingStudyRoomGateway(this._client);

  final thukit.TeachingStudyRoomClient _client;

  @override
  Future<String> scenesJson() => ThuKitFailure.guard(_client.scenesJson);

  @override
  Future<String> chooseSitesJson({String sceneUuid = ''}) =>
      ThuKitFailure.guard(
        () => _client.chooseSitesJson(sceneUuid: sceneUuid),
      );

  @override
  Future<String> availabilityJson({
    required String sceneUuid,
    required String date,
    int pageNum = 1,
    int pageSize = 50,
  }) => ThuKitFailure.guard(
    () => _client.availabilityJson(
      sceneUuid: sceneUuid,
      date: date,
      pageNum: pageNum,
      pageSize: pageSize,
    ),
  );

  @override
  Future<String> myReservationsJson({int pageNum = 1, int pageSize = 20}) =>
      ThuKitFailure.guard(
        () => _client.myReservationsJson(pageNum: pageNum, pageSize: pageSize),
      );

  @override
  Future<String> historyReservationsJson({
    String year = '',
    String startDate = '',
    String endDate = '',
    int pageNum = 1,
    int pageSize = 20,
  }) => ThuKitFailure.guard(
    () => _client.historyReservationsJson(
      year: year,
      startDate: startDate,
      endDate: endDate,
      pageNum: pageNum,
      pageSize: pageSize,
    ),
  );

  @override
  Future<String> addReserveJson({
    required String sceneUuid,
    required String siteUuid,
    required String reserveDate,
    required String startTime,
    required String endTime,
    String title = '',
    List<String> memberIds = const <String>[],
    String? remark,
  }) => ThuKitFailure.guard(
    () => _client.addReserveJson(
      sceneUuid: sceneUuid,
      siteUuid: siteUuid,
      reserveDate: reserveDate,
      startTime: startTime,
      endTime: endTime,
      title: title,
      memberIds: memberIds,
      remark: remark,
    ),
  );

  @override
  Future<String> cancelReserveJson({
    required String reserveUuid,
    String? reason,
  }) => ThuKitFailure.guard(
    () => _client.cancelReserveJson(reserveUuid: reserveUuid, reason: reason),
  );
}

class TeachingStudyRoomSceneModel {
  const TeachingStudyRoomSceneModel({
    required this.uuid,
    required this.name,
    this.campus,
    this.building,
    this.siteType,
    this.openTime,
    this.description,
  });

  final String uuid;
  final String name;
  final String? campus;
  final String? building;
  final String? siteType;
  final String? openTime;
  final String? description;

  factory TeachingStudyRoomSceneModel.fromJson(Map<String, dynamic> json) {
    return TeachingStudyRoomSceneModel(
      uuid: _readString(json['uuid']),
      name: _readString(json['name'], fallback: '教学楼'),
      campus: _readOptionalString(json['campus']),
      building: _readOptionalString(json['building']),
      siteType: _readOptionalString(json['site_type']),
      openTime: _readOptionalString(json['open_time']),
      description: _readOptionalString(json['description']),
    );
  }
}

class TeachingStudyRoomSlotModel {
  const TeachingStudyRoomSlotModel({
    required this.startTime,
    required this.endTime,
    required this.timeSession,
    required this.available,
    required this.status,
  });

  final String startTime;
  final String endTime;
  final String timeSession;
  final bool available;
  final String status;

  String get displayRange {
    if (startTime.isNotEmpty && endTime.isNotEmpty) {
      return '$startTime-$endTime';
    }
    return timeSession.isNotEmpty ? timeSession : '时段';
  }

  factory TeachingStudyRoomSlotModel.fromJson(Map<String, dynamic> json) {
    return TeachingStudyRoomSlotModel(
      startTime: _readString(json['start_time']),
      endTime: _readString(json['end_time']),
      timeSession: _readString(json['time_session']),
      available: json['available'] == true,
      status: _readString(json['status']),
    );
  }
}

class TeachingStudyRoomItemModel {
  const TeachingStudyRoomItemModel({
    required this.uuid,
    required this.sceneUuid,
    required this.name,
    this.building,
    this.floor,
    this.capacity,
    this.equipment,
    required this.openStatus,
    required this.reserveStatus,
    this.openTime,
    required this.slots,
  });

  final String uuid;
  final String sceneUuid;
  final String name;
  final String? building;
  final String? floor;
  final int? capacity;
  final String? equipment;
  final String openStatus;
  final String reserveStatus;
  final String? openTime;
  final List<TeachingStudyRoomSlotModel> slots;

  factory TeachingStudyRoomItemModel.fromJson(Map<String, dynamic> json) {
    final rawSlots = json['slots'];
    final slots = <TeachingStudyRoomSlotModel>[];
    if (rawSlots is List) {
      for (final item in rawSlots) {
        if (item is Map<String, dynamic>) {
          slots.add(TeachingStudyRoomSlotModel.fromJson(item));
        } else if (item is Map) {
          slots.add(
            TeachingStudyRoomSlotModel.fromJson(
              Map<String, dynamic>.from(item),
            ),
          );
        }
      }
    }
    return TeachingStudyRoomItemModel(
      uuid: _readString(json['uuid']),
      sceneUuid: _readString(json['scene_uuid']),
      name: _readString(json['name'], fallback: '研讨间'),
      building: _readOptionalString(json['building']),
      floor: _readOptionalString(json['floor']),
      capacity: _readOptionalInt(json['capacity']),
      equipment: _readOptionalString(json['equipment']),
      openStatus: _readString(json['open_status']),
      reserveStatus: _readString(json['reserve_status']),
      openTime: _readOptionalString(json['open_time']),
      slots: slots,
    );
  }
}

class TeachingStudyRoomReservationModel {
  const TeachingStudyRoomReservationModel({
    required this.uuid,
    this.orderNo,
    required this.sceneName,
    required this.siteName,
    required this.reserveDate,
    required this.startTime,
    required this.endTime,
    required this.status,
    required this.statusName,
    required this.canCancel,
    this.remark,
  });

  final String uuid;
  final String? orderNo;
  final String sceneName;
  final String siteName;
  final String reserveDate;
  final String startTime;
  final String endTime;
  final String status;
  final String statusName;
  final bool canCancel;
  final String? remark;

  factory TeachingStudyRoomReservationModel.fromJson(
    Map<String, dynamic> json,
  ) {
    return TeachingStudyRoomReservationModel(
      uuid: _readString(json['uuid']),
      orderNo: _readOptionalString(json['order_no']),
      sceneName: _readString(json['scene_name']),
      siteName: _readString(json['site_name'], fallback: '研讨间'),
      reserveDate: _readString(json['reserve_date']),
      startTime: _readString(json['start_time']),
      endTime: _readString(json['end_time']),
      status: _readString(json['status']),
      statusName: _readString(json['status_name'], fallback: '未知状态'),
      canCancel: json['can_cancel'] == true,
      remark: _readOptionalString(json['remark']),
    );
  }
}

class TeachingStudyRoomWriteReceiptModel {
  const TeachingStudyRoomWriteReceiptModel({
    required this.accepted,
    this.orderUuid,
    required this.message,
  });

  final bool accepted;
  final String? orderUuid;
  final String message;

  factory TeachingStudyRoomWriteReceiptModel.fromJson(
    Map<String, dynamic> json,
  ) {
    return TeachingStudyRoomWriteReceiptModel(
      accepted: json['accepted'] == true,
      orderUuid: _readOptionalString(json['order_uuid']),
      message: _readString(json['message']),
    );
  }
}

String _readString(Object? value, {String fallback = ''}) {
  if (value == null) return fallback;
  final text = value.toString().trim();
  return text.isEmpty ? fallback : text;
}

String? _readOptionalString(Object? value) {
  if (value == null) return null;
  final text = value.toString().trim();
  return text.isEmpty ? null : text;
}

int? _readOptionalInt(Object? value) {
  if (value is int) return value;
  if (value is num) return value.toInt();
  if (value is String) return int.tryParse(value.trim());
  return null;
}

List<Map<String, dynamic>> _decodeJsonMapList(String raw) {
  final decoded = jsonDecode(raw);
  final List<dynamic> list;
  if (decoded is List) {
    list = decoded;
  } else if (decoded is Map) {
    final nested =
        decoded['items'] ??
        decoded['records'] ??
        decoded['list'] ??
        decoded['rows'] ??
        decoded['data'];
    list = nested is List ? nested : const <dynamic>[];
  } else {
    list = const <dynamic>[];
  }
  final out = <Map<String, dynamic>>[];
  for (final item in list) {
    if (item is Map<String, dynamic>) {
      out.add(item);
    } else if (item is Map) {
      out.add(Map<String, dynamic>.from(item));
    }
  }
  return out;
}

String _formatDateYmd(DateTime date) {
  final y = date.year.toString().padLeft(4, '0');
  final m = date.month.toString().padLeft(2, '0');
  final d = date.day.toString().padLeft(2, '0');
  return '$y-$m-$d';
}

String _formatDateChipLabel(DateTime date, DateTime today) {
  final diff = DateTime(
    date.year,
    date.month,
    date.day,
  ).difference(DateTime(today.year, today.month, today.day)).inDays;
  const weekdays = ['一', '二', '三', '四', '五', '六', '日'];
  final md =
      '${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';
  if (diff == 0) return '今天 $md';
  if (diff == 1) return '明天 $md';
  if (diff == 2) return '后天 $md';
  return '周${weekdays[date.weekday - 1]} $md';
}

/// Native page for Tsinghua Teaching Building Study Room Reservation
/// (`https://jxlytj.tsinghua.edu.cn`).
class TeachingStudyRoomPage extends ConsumerStatefulWidget {
  const TeachingStudyRoomPage({
    super.key,
    this.gateway,
    this.initialBuildingName,
    this.initialTabIndex = 0,
    this.nowProvider,
    this.embedded = false,
  });

  /// Optional gateway override for widget/unit tests.
  final TeachingStudyRoomGateway? gateway;

  /// Optional building name hint to pre-select a matching scene.
  final String? initialBuildingName;

  /// Initial tab: 0 = 可约时段, 1 = 我的预约, 2 = 历史预约.
  final int initialTabIndex;

  /// Optional clock override for deterministic tests.
  final DateTime Function()? nowProvider;

  /// When true, renders without its own page scaffold for embedding in tabs.
  final bool embedded;

  @override
  ConsumerState<TeachingStudyRoomPage> createState() =>
      _TeachingStudyRoomPageState();
}

class _TeachingStudyRoomPageState extends ConsumerState<TeachingStudyRoomPage> {
  int _tabIndex = 0;

  bool _loadingScenes = false;
  String? _scenesError;
  List<TeachingStudyRoomSceneModel> _scenes = const [];
  TeachingStudyRoomSceneModel? _selectedScene;

  late DateTime _selectedDate;
  bool _loadingAvailability = false;
  String? _availabilityError;
  List<TeachingStudyRoomItemModel> _rooms = const [];

  bool _loadingMyReservations = false;
  String? _myReservationsError;
  List<TeachingStudyRoomReservationModel> _myReservations = const [];
  bool _myReservationsLoaded = false;

  bool _loadingHistory = false;
  String? _historyError;
  List<TeachingStudyRoomReservationModel> _historyReservations = const [];
  bool _historyLoaded = false;

  bool _submitting = false;
  int _lastResetGeneration = 0;
  int _sessionGeneration = 0;

  DateTime get _now => widget.nowProvider != null
      ? widget.nowProvider!()
      : campusWallTime(DateTime.now());

  @override
  void initState() {
    super.initState();
    _tabIndex = widget.initialTabIndex.clamp(0, 2);
    final now = _now;
    _selectedDate = DateTime(now.year, now.month, now.day);
    _lastResetGeneration = ServiceDataSyncBus.instance.resetGeneration;
    ServiceDataSyncBus.instance.addListener(_handleSyncReset);
    unawaited(_loadScenesAndAvailability());
    if (_tabIndex == 1) {
      unawaited(_loadMyReservations());
    } else if (_tabIndex == 2) {
      unawaited(_loadHistoryReservations());
    }
  }

  @override
  void dispose() {
    ServiceDataSyncBus.instance.removeListener(_handleSyncReset);
    super.dispose();
  }

  void _handleSyncReset() {
    if (!mounted) return;
    final nextResetGen = ServiceDataSyncBus.instance.resetGeneration;
    if (nextResetGen == _lastResetGeneration) return;
    _lastResetGeneration = nextResetGen;
    _sessionGeneration++;
    final now = _now;
    setState(() {
      _loadingScenes = false;
      _scenesError = null;
      _scenes = const [];
      _selectedScene = null;
      _selectedDate = DateTime(now.year, now.month, now.day);
      _loadingAvailability = false;
      _availabilityError = null;
      _rooms = const [];
      _loadingMyReservations = false;
      _myReservationsError = null;
      _myReservations = const [];
      _myReservationsLoaded = false;
      _loadingHistory = false;
      _historyError = null;
      _historyReservations = const [];
      _historyLoaded = false;
    });
    unawaited(_loadScenesAndAvailability());
    if (_tabIndex == 1) {
      unawaited(_loadMyReservations());
    } else if (_tabIndex == 2) {
      unawaited(_loadHistoryReservations());
    }
  }

  Future<TeachingStudyRoomGateway> _resolveGateway() async {
    if (widget.gateway != null) {
      return widget.gateway!;
    }
    final client = await ref.read(thuKitClientProvider.future);
    return ThuKitTeachingStudyRoomGateway(client.teachingStudyRoom);
  }

  String _friendlyError(Object error) {
    if (error is ThuKitFailure || error is thukit.ThuKitException) {
      return thuKitErrorMessage(error);
    }
    final text = error.toString().trim();
    if (text.contains('session') || text.contains('Session')) {
      return '教学楼研讨间会话未就绪或已过期，请刷新重试或点击右上角打开网页';
    }
    return thuKitErrorMessage(error);
  }

  Future<void> _loadScenesAndAvailability() async {
    final generation = _sessionGeneration;
    setState(() {
      _loadingScenes = true;
      _scenesError = null;
    });
    try {
      final gw = await _resolveGateway();
      final raw = await gw.scenesJson();
      final scenes = _decodeJsonMapList(
        raw,
      ).map(TeachingStudyRoomSceneModel.fromJson).toList(growable: false);
      if (!mounted || generation != _sessionGeneration) return;
      TeachingStudyRoomSceneModel? nextSelected = _selectedScene;
      if (nextSelected != null) {
        nextSelected = scenes
            .where((s) => s.uuid == nextSelected!.uuid)
            .firstOrNull;
      }
      if (nextSelected == null && scenes.isNotEmpty) {
        final hint = widget.initialBuildingName?.trim();
        if (hint != null && hint.isNotEmpty) {
          nextSelected =
              scenes
                  .where(
                    (s) =>
                        s.name.contains(hint) ||
                        (s.building?.contains(hint) ?? false),
                  )
                  .firstOrNull ??
              scenes.first;
        } else {
          nextSelected = scenes.first;
        }
      }
      setState(() {
        _loadingScenes = false;
        _scenes = scenes;
        _selectedScene = nextSelected;
      });
      if (nextSelected != null) {
        await _loadAvailabilityFor(nextSelected, _selectedDate);
      } else {
        setState(() {
          _rooms = const [];
          _availabilityError = null;
        });
      }
    } catch (e) {
      if (!mounted || generation != _sessionGeneration) return;
      setState(() {
        _loadingScenes = false;
        _scenesError = _friendlyError(e);
      });
    }
  }

  Future<void> _loadAvailabilityFor(
    TeachingStudyRoomSceneModel scene,
    DateTime date,
  ) async {
    final generation = _sessionGeneration;
    setState(() {
      _loadingAvailability = true;
      _availabilityError = null;
    });
    try {
      final gw = await _resolveGateway();
      final dateStr = _formatDateYmd(date);
      final raw = await gw.availabilityJson(
        sceneUuid: scene.uuid,
        date: dateStr,
      );
      var rooms = _decodeJsonMapList(
        raw,
      ).map(TeachingStudyRoomItemModel.fromJson).toList(growable: false);
      if (rooms.isEmpty) {
        final fallbackRaw = await gw.chooseSitesJson(sceneUuid: scene.uuid);
        rooms = _decodeJsonMapList(
          fallbackRaw,
        ).map(TeachingStudyRoomItemModel.fromJson).toList(growable: false);
      }
      if (!mounted ||
          generation != _sessionGeneration ||
          _selectedScene?.uuid != scene.uuid) {
        return;
      }
      setState(() {
        _loadingAvailability = false;
        _rooms = rooms;
      });
    } catch (e) {
      if (!mounted ||
          generation != _sessionGeneration ||
          _selectedScene?.uuid != scene.uuid) {
        return;
      }
      setState(() {
        _loadingAvailability = false;
        _availabilityError = _friendlyError(e);
      });
    }
  }

  Future<void> _loadMyReservations() async {
    final generation = _sessionGeneration;
    setState(() {
      _loadingMyReservations = true;
      _myReservationsError = null;
    });
    try {
      final gw = await _resolveGateway();
      final raw = await gw.myReservationsJson();
      final items = _decodeJsonMapList(
        raw,
      ).map(TeachingStudyRoomReservationModel.fromJson).toList(growable: false);
      if (!mounted || generation != _sessionGeneration) return;
      setState(() {
        _loadingMyReservations = false;
        _myReservations = items;
        _myReservationsLoaded = true;
      });
    } catch (e) {
      if (!mounted || generation != _sessionGeneration) return;
      setState(() {
        _loadingMyReservations = false;
        _myReservationsError = _friendlyError(e);
      });
    }
  }

  Future<void> _loadHistoryReservations() async {
    final generation = _sessionGeneration;
    setState(() {
      _loadingHistory = true;
      _historyError = null;
    });
    try {
      final gw = await _resolveGateway();
      final raw = await gw.historyReservationsJson();
      final items = _decodeJsonMapList(
        raw,
      ).map(TeachingStudyRoomReservationModel.fromJson).toList(growable: false);
      if (!mounted || generation != _sessionGeneration) return;
      setState(() {
        _loadingHistory = false;
        _historyReservations = items;
        _historyLoaded = true;
      });
    } catch (e) {
      if (!mounted || generation != _sessionGeneration) return;
      setState(() {
        _loadingHistory = false;
        _historyError = _friendlyError(e);
      });
    }
  }

  Future<void> _refreshCurrentTab() async {
    if (_tabIndex == 0) {
      if (_scenes.isEmpty || _selectedScene == null) {
        await _loadScenesAndAvailability();
      } else {
        await _loadAvailabilityFor(_selectedScene!, _selectedDate);
      }
    } else if (_tabIndex == 1) {
      await _loadMyReservations();
    } else {
      await _loadHistoryReservations();
    }
  }

  void _selectTab(int nextIndex) {
    if (_tabIndex == nextIndex) return;
    setState(() {
      _tabIndex = nextIndex;
    });
    if (nextIndex == 1 && !_myReservationsLoaded && !_loadingMyReservations) {
      unawaited(_loadMyReservations());
    } else if (nextIndex == 2 && !_historyLoaded && !_loadingHistory) {
      unawaited(_loadHistoryReservations());
    }
  }

  void _openWebView() {
    unawaited(
      openAuthenticatedWebView(
        context,
        title: '教学楼研讨间预约',
        url: CampusWebViewRegistry.seminarRoomBookingUrl,
        subtitle: '清华大学教学楼研讨间预约系统',
      ),
    );
  }

  Future<void> _pickDate() async {
    final today = _now;
    final first = DateTime(today.year, today.month, today.day);
    final last = first.add(const Duration(days: 30));
    final picked = await showDatePicker(
      context: context,
      initialDate: _selectedDate.isBefore(first) ? first : _selectedDate,
      firstDate: first,
      lastDate: last,
    );
    if (picked == null || !mounted) return;
    setState(() {
      _selectedDate = DateTime(picked.year, picked.month, picked.day);
    });
    if (_selectedScene != null) {
      await _loadAvailabilityFor(_selectedScene!, _selectedDate);
    }
  }

  Future<void> _openReserveDialog(
    TeachingStudyRoomItemModel room,
    TeachingStudyRoomSlotModel slot,
  ) async {
    final scene = _selectedScene;
    if (scene == null || _submitting) return;
    var titleInput = '小组研讨';
    var membersInput = '';
    var remarkInput = '';
    final dateStr = _formatDateYmd(_selectedDate);

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: const Text('确认预约研讨间'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('教学楼：${scene.name}'),
                const SizedBox(height: 4),
                Text('研讨间：${room.name}'),
                const SizedBox(height: 4),
                Text('时段：$dateStr ${slot.displayRange}'),
                const SizedBox(height: 12),
                TextFormField(
                  key: const Key('teaching_study_room_reserve_title_input'),
                  initialValue: titleInput,
                  onChanged: (v) => titleInput = v,
                  decoration: const InputDecoration(
                    labelText: '预约主题',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
                const SizedBox(height: 10),
                TextFormField(
                  key: const Key('teaching_study_room_reserve_members_input'),
                  initialValue: membersInput,
                  onChanged: (v) => membersInput = v,
                  decoration: const InputDecoration(
                    labelText: '同行成员学号（可选，逗号分隔）',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
                const SizedBox(height: 10),
                TextFormField(
                  key: const Key('teaching_study_room_reserve_remark_input'),
                  initialValue: remarkInput,
                  onChanged: (v) => remarkInput = v,
                  decoration: const InputDecoration(
                    labelText: '备注（可选）',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('取消'),
            ),
            FilledButton(
              key: const Key('teaching_study_room_confirm_reserve_btn'),
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text('确认预约'),
            ),
          ],
        );
      },
    );

    final title = titleInput.trim();
    final rawMembers = membersInput.trim();
    final remark = remarkInput.trim();

    if (confirmed != true || !mounted) return;

    final memberIds = rawMembers.isEmpty
        ? const <String>[]
        : rawMembers
              .split(RegExp(r'[,，\s]+'))
              .map((s) => s.trim())
              .where((s) => s.isNotEmpty)
              .toList(growable: false);

    setState(() {
      _submitting = true;
    });
    try {
      final gw = await _resolveGateway();
      final raw = await gw.addReserveJson(
        sceneUuid: room.sceneUuid.isNotEmpty ? room.sceneUuid : scene.uuid,
        siteUuid: room.uuid,
        reserveDate: dateStr,
        startTime: slot.startTime,
        endTime: slot.endTime,
        title: title.isEmpty ? '小组研讨' : title,
        memberIds: memberIds,
        remark: remark.isEmpty ? null : remark,
      );
      final receipt = TeachingStudyRoomWriteReceiptModel.fromJson(
        jsonDecode(raw) as Map<String, dynamic>,
      );
      if (!mounted) return;
      showThudoToast(
        context,
        receipt.message.isNotEmpty
            ? receipt.message
            : (receipt.accepted ? '预约提交成功' : '预约未通过'),
        isError: !receipt.accepted,
      );
      if (receipt.accepted) {
        ServiceDataSyncBus.instance.notifyUpdated('classroom');
      }
      await _loadAvailabilityFor(scene, _selectedDate);
      unawaited(_loadMyReservations());
    } catch (e) {
      if (!mounted) return;
      showThudoToast(context, '预约失败：${_friendlyError(e)}', isError: true);
    } finally {
      if (mounted) {
        setState(() {
          _submitting = false;
        });
      }
    }
  }

  Future<void> _openCancelDialog(
    TeachingStudyRoomReservationModel reservation,
  ) async {
    if (_submitting) return;
    var reasonInput = '';
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: const Text('取消研讨间预约'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('确定取消 ${reservation.siteName} 的预约吗？'),
              const SizedBox(height: 4),
              Text(
                '${reservation.reserveDate} ${reservation.startTime}-${reservation.endTime}',
              ),
              const SizedBox(height: 12),
              TextFormField(
                key: const Key('teaching_study_room_cancel_reason_input'),
                initialValue: reasonInput,
                onChanged: (v) => reasonInput = v,
                decoration: const InputDecoration(
                  labelText: '取消原因（可选）',
                  border: OutlineInputBorder(),
                  isDense: true,
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('保留预约'),
            ),
            FilledButton(
              key: const Key('teaching_study_room_confirm_cancel_btn'),
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text('确认取消'),
            ),
          ],
        );
      },
    );
    final reason = reasonInput.trim();
    if (confirmed != true || !mounted) return;

    setState(() {
      _submitting = true;
    });
    try {
      final gw = await _resolveGateway();
      final raw = await gw.cancelReserveJson(
        reserveUuid: reservation.uuid,
        reason: reason.isEmpty ? null : reason,
      );
      final receipt = TeachingStudyRoomWriteReceiptModel.fromJson(
        jsonDecode(raw) as Map<String, dynamic>,
      );
      if (!mounted) return;
      showThudoToast(
        context,
        receipt.message.isNotEmpty
            ? receipt.message
            : (receipt.accepted ? '已取消预约' : '取消预约未成功'),
        isError: !receipt.accepted,
      );
      if (receipt.accepted) {
        ServiceDataSyncBus.instance.notifyUpdated('classroom');
      }
      await _loadMyReservations();
      if (_selectedScene != null) {
        unawaited(_loadAvailabilityFor(_selectedScene!, _selectedDate));
      }
    } catch (e) {
      if (!mounted) return;
      showThudoToast(context, '取消失败：${_friendlyError(e)}', isError: true);
    } finally {
      if (mounted) {
        setState(() {
          _submitting = false;
        });
      }
    }
  }

  Widget _buildTabBar(ThemeData theme) {
    final labels = const ['可约时段', '我的预约', '历史预约'];
    return Row(
      children: [
        for (var i = 0; i < labels.length; i++) ...[
          if (i > 0) const SizedBox(width: 8),
          Expanded(
            child: ChoiceChip(
              key: Key('teaching_study_room_tab_$i'),
              label: Center(child: Text(labels[i])),
              selected: _tabIndex == i,
              onSelected: (_) => _selectTab(i),
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildErrorBanner(
    ThemeData theme,
    String message,
    VoidCallback onRetry,
  ) {
    final scheme = theme.colorScheme;
    return ThudoSurface(
      tone: ThudoSurfaceTone.subtle,
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.error_outline, color: scheme.error, size: 20),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  message,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: scheme.onSurface,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            runSpacing: 8,
            children: [
              OutlinedButton.icon(
                onPressed: onRetry,
                icon: const Icon(Icons.refresh_outlined, size: 16),
                label: const Text('重试'),
              ),
              TextButton.icon(
                onPressed: _openWebView,
                icon: const Icon(Icons.open_in_browser_outlined, size: 16),
                label: const Text('打开网页'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildAvailabilityTab(ThemeData theme) {
    final scheme = theme.colorScheme;
    final today = _now;
    final quickDates = List<DateTime>.generate(
      7,
      (offset) => DateTime(today.year, today.month, today.day + offset),
    );

    if (_loadingScenes && _scenes.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_scenesError != null && _scenes.isEmpty) {
      return _buildErrorBanner(
        theme,
        _scenesError!,
        () => unawaited(_loadScenesAndAvailability()),
      );
    }

    return ListView(
      children: [
        // Building / scene selector
        Text(
          '选择教学楼 / 场景',
          style: theme.textTheme.labelLarge?.copyWith(
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 8),
        if (_scenes.isEmpty)
          Text(
            '暂无可选教学楼场景',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          )
        else
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (final scene in _scenes) ...[
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      key: Key('teaching_study_room_scene_${scene.uuid}'),
                      label: Text(scene.name),
                      selected: _selectedScene?.uuid == scene.uuid,
                      onSelected: (selected) {
                        if (!selected || _selectedScene?.uuid == scene.uuid) {
                          return;
                        }
                        setState(() {
                          _selectedScene = scene;
                        });
                        unawaited(_loadAvailabilityFor(scene, _selectedDate));
                      },
                    ),
                  ),
                ],
              ],
            ),
          ),
        const SizedBox(height: 14),
        // Date selector
        Row(
          children: [
            Text(
              '选择日期',
              style: theme.textTheme.labelLarge?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
            const Spacer(),
            TextButton.icon(
              key: const Key('teaching_study_room_date_picker_btn'),
              onPressed: _pickDate,
              icon: const Icon(Icons.calendar_today_outlined, size: 15),
              label: Text(_formatDateYmd(_selectedDate)),
            ),
          ],
        ),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              for (final date in quickDates) ...[
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    key: Key('teaching_study_room_date_${_formatDateYmd(date)}'),
                    label: Text(_formatDateChipLabel(date, today)),
                    selected:
                        _formatDateYmd(date) == _formatDateYmd(_selectedDate),
                    onSelected: (selected) {
                      if (!selected) return;
                      setState(() {
                        _selectedDate = date;
                      });
                      if (_selectedScene != null) {
                        unawaited(_loadAvailabilityFor(_selectedScene!, date));
                      }
                    },
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 16),
        if (_loadingAvailability)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 32),
            child: Center(child: CircularProgressIndicator()),
          )
        else if (_availabilityError != null)
          _buildErrorBanner(
            theme,
            _availabilityError!,
            () {
              if (_selectedScene != null) {
                unawaited(_loadAvailabilityFor(_selectedScene!, _selectedDate));
              }
            },
          )
        else if (_rooms.isEmpty)
          ThudoSurface(
            tone: ThudoSurfaceTone.subtle,
            padding: const EdgeInsets.all(20),
            child: Center(
              child: Text(
                '当日暂无可查询的研讨间时段',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ),
          )
        else
          for (final room in _rooms) ...[
            _buildRoomCard(theme, room),
            const SizedBox(height: 12),
          ],
      ],
    );
  }

  Widget _buildRoomCard(ThemeData theme, TeachingStudyRoomItemModel room) {
    final scheme = theme.colorScheme;
    final metaParts = <String>[
      if (room.building != null && room.building!.isNotEmpty) room.building!,
      if (room.floor != null && room.floor!.isNotEmpty) room.floor!,
      if (room.capacity != null) '容纳 ${room.capacity} 人',
      if (room.openTime != null && room.openTime!.isNotEmpty) room.openTime!,
    ];

    return ThudoSurface(
      key: Key('teaching_study_room_card_${room.uuid}'),
      tone: ThudoSurfaceTone.subtle,
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  room.name,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              if (room.reserveStatus.isNotEmpty)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: scheme.secondaryContainer,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    room.reserveStatus,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: scheme.onSecondaryContainer,
                    ),
                  ),
                ),
            ],
          ),
          if (metaParts.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              metaParts.join(' · '),
              style: theme.textTheme.bodySmall?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
          ],
          if (room.equipment != null && room.equipment!.isNotEmpty) ...[
            const SizedBox(height: 2),
            Text(
              '设备：${room.equipment}',
              style: theme.textTheme.bodySmall?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
          ],
          const SizedBox(height: 10),
          if (room.slots.isEmpty)
            Text(
              '暂无可预约时段信息',
              style: theme.textTheme.bodySmall?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            )
          else
            Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final slot in room.slots)
                  ActionChip(
                    key: Key(
                      'teaching_study_room_slot_${room.uuid}_${slot.startTime}',
                    ),
                    label: Text(
                      slot.available
                          ? slot.displayRange
                          : '${slot.displayRange} (${slot.status.isNotEmpty ? slot.status : '不可约'})',
                    ),
                    backgroundColor: slot.available
                        ? scheme.primaryContainer.withValues(alpha: 0.65)
                        : scheme.surfaceContainerHighest.withValues(alpha: 0.4),
                    onPressed: slot.available && !_submitting
                        ? () => unawaited(_openReserveDialog(room, slot))
                        : null,
                  ),
              ],
            ),
        ],
      ),
    );
  }

  Widget _buildReservationsListTab({
    required ThemeData theme,
    required bool loading,
    required String? error,
    required List<TeachingStudyRoomReservationModel> items,
    required String emptyText,
    required VoidCallback onRetry,
    required bool allowCancel,
  }) {
    final scheme = theme.colorScheme;
    if (loading && items.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }
    if (error != null && items.isEmpty) {
      return _buildErrorBanner(theme, error, onRetry);
    }
    if (items.isEmpty) {
      return Center(
        child: Text(
          emptyText,
          style: theme.textTheme.bodyMedium?.copyWith(
            color: scheme.onSurfaceVariant,
          ),
        ),
      );
    }
    return SingleChildScrollView(
      child: ThudoCardGrid(
        minCardWidth: 320,
        maxColumns: 3,
        gap: 10,
        equalHeights: true,
        perRowHeights: true,
        children: [
          for (var index = 0; index < items.length; index++)
            Builder(
              builder: (context) {
                final item = items[index];
        return ThudoSurface(
          key: Key('teaching_study_room_res_${item.uuid}'),
          tone: ThudoSurfaceTone.subtle,
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      item.siteName,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: scheme.secondaryContainer,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      item.statusName,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: scheme.onSecondaryContainer,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                '${item.sceneName.isNotEmpty ? '${item.sceneName} · ' : ''}${item.reserveDate} ${item.startTime}-${item.endTime}',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
              if (item.orderNo != null && item.orderNo!.isNotEmpty) ...[
                const SizedBox(height: 2),
                Text(
                  '预约单号：${item.orderNo}',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ],
              if (item.remark != null && item.remark!.isNotEmpty) ...[
                const SizedBox(height: 2),
                Text(
                  '备注：${item.remark}',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ],
              if (allowCancel && item.canCancel) ...[
                const SizedBox(height: 10),
                Align(
                  alignment: Alignment.centerRight,
                  child: OutlinedButton.icon(
                    key: Key('teaching_study_room_cancel_btn_${item.uuid}'),
                    onPressed: _submitting
                        ? null
                        : () => unawaited(_openCancelDialog(item)),
                    icon: const Icon(Icons.cancel_outlined, size: 16),
                    label: const Text('取消预约'),
                  ),
                ),
              ],
            ],
          ),
        );
              },
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isBusy =
        _loadingScenes ||
        _loadingAvailability ||
        _loadingMyReservations ||
        _loadingHistory ||
        _submitting;

    final body = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (widget.embedded)
          Row(
            children: [
              Expanded(child: _buildTabBar(theme)),
              const SizedBox(width: 8),
              ThudoIconButton(
                tooltip: '刷新',
                onPressed: isBusy ? null : () => unawaited(_refreshCurrentTab()),
                icon: const Icon(Icons.refresh_outlined),
              ),
              FButton(
                variant: FButtonVariant.secondary,
                size: FButtonSizeVariant.sm,
                onPress: _openWebView,
                prefix: const Icon(Icons.open_in_browser_outlined, size: 15),
                child: const Text('打开网页'),
              ),
            ],
          )
        else
          _buildTabBar(theme),
        const SizedBox(height: 14),
        Expanded(
          child: switch (_tabIndex) {
            0 => _buildAvailabilityTab(theme),
            1 => _buildReservationsListTab(
              theme: theme,
              loading: _loadingMyReservations,
              error: _myReservationsError,
              items: _myReservations,
              emptyText: '当前暂无进行中的教学楼研讨间预约',
              onRetry: () => unawaited(_loadMyReservations()),
              allowCancel: true,
            ),
            _ => _buildReservationsListTab(
              theme: theme,
              loading: _loadingHistory,
              error: _historyError,
              items: _historyReservations,
              emptyText: '暂无教学楼研讨间历史预约记录',
              onRetry: () => unawaited(_loadHistoryReservations()),
              allowCancel: false,
            ),
          },
        ),
      ],
    );

    if (widget.embedded) {
      return body;
    }

    return ThudoPageScaffold(
      title: const Text('教学楼研讨间'),
      actions: [
        ThudoIconButton(
          tooltip: '刷新',
          onPressed: isBusy ? null : () => unawaited(_refreshCurrentTab()),
          icon: const Icon(Icons.refresh_outlined),
        ),
        FButton(
          variant: FButtonVariant.secondary,
          size: FButtonSizeVariant.sm,
          onPress: _openWebView,
          prefix: const Icon(Icons.open_in_browser_outlined, size: 15),
          child: const Text('打开网页'),
        ),
      ],
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: body,
        ),
      ),
    );
  }
}
