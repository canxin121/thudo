import 'dart:convert';
import 'dart:io';

import 'app_storage_layout.dart';
import 'residence_catalog.dart';
import 'thudo_settings_store.dart';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

@immutable
class DormitoryLocationPreference {
  const DormitoryLocationPreference({
    required this.building,
    this.buildingId,
    this.floor = '',
    this.room = '',
  });

  final String building;
  final String? buildingId;

  ResidenceBuilding? get catalogBuilding => buildingId == null
      ? residenceBuildingByName(building)
      : residenceBuildingById(buildingId);
  final String floor;
  final String room;

  String get label => [
    building,
    if (floor.trim().isNotEmpty) '${floor.trim()} 层',
    if (room.trim().isNotEmpty) '${room.trim()} 室',
  ].join(' · ');

  Map<String, Object?> toJson() => {
    'building': building,
    if (buildingId != null) 'buildingId': buildingId,
    'floor': floor,
    'room': room,
  };

  factory DormitoryLocationPreference.fromJson(Map<Object?, Object?> json) =>
      DormitoryLocationPreference(
        building: _boundedText(json['building'], 64),
        buildingId: _optionalText(json['buildingId'], 128),
        floor: _boundedText(json['floor'], 16),
        room: _boundedText(json['room'], 32),
      );

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is DormitoryLocationPreference &&
          other.building == building &&
          other.buildingId == buildingId &&
          other.floor == floor &&
          other.room == room;

  @override
  int get hashCode => Object.hash(building, buildingId, floor, room);
}

@immutable
class LaundryBuildingPreference {
  const LaundryBuildingPreference({
    required this.provider,
    required this.buildingId,
    required this.buildingName,
    this.catalogId,
    this.roomName,
  });

  final String provider;
  final String buildingId;
  final String buildingName;
  final String? catalogId;
  final String? roomName;

  String get label => [
    buildingName,
    if (roomName?.trim().isNotEmpty == true) roomName!.trim(),
  ].join(' · ');

  LaundryBuildingPreference withRoom(String? name) => LaundryBuildingPreference(
    provider: provider,
    buildingId: buildingId,
    buildingName: buildingName,
    catalogId: catalogId,
    roomName: name,
  );

  Map<String, Object?> toJson() => {
    'provider': provider,
    'buildingId': buildingId,
    'buildingName': buildingName,
    if (catalogId != null) 'catalogId': catalogId,
    if (roomName != null) 'roomName': roomName,
  };

  factory LaundryBuildingPreference.fromJson(Map<Object?, Object?> json) =>
      LaundryBuildingPreference(
        provider: _boundedText(json['provider'], 64),
        buildingId: _boundedText(json['buildingId'], 128),
        buildingName: _boundedText(json['buildingName'], 64),
        catalogId: _optionalText(json['catalogId'], 128),
        roomName: _optionalText(json['roomName'], 128),
      );

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is LaundryBuildingPreference &&
          other.provider == provider &&
          other.buildingId == buildingId &&
          other.buildingName == buildingName &&
          other.catalogId == catalogId &&
          other.roomName == roomName;

  @override
  int get hashCode =>
      Object.hash(provider, buildingId, buildingName, catalogId, roomName);
}

@immutable
class ResidencePreferences {
  const ResidencePreferences({
    this.dormitory,
    this.laundryBuilding,
    this.dormitoryPromptSkipped = false,
  });

  final DormitoryLocationPreference? dormitory;
  final LaundryBuildingPreference? laundryBuilding;
  final bool dormitoryPromptSkipped;

  bool get hasLaundryBuilding =>
      laundryBuilding?.provider.trim().isNotEmpty == true &&
      laundryBuilding?.buildingId.trim().isNotEmpty == true;

  ResidencePreferences copyWith({
    DormitoryLocationPreference? dormitory,
    bool clearDormitory = false,
    LaundryBuildingPreference? laundryBuilding,
    bool clearLaundryBuilding = false,
    bool? dormitoryPromptSkipped,
  }) => ResidencePreferences(
    dormitory: clearDormitory ? null : (dormitory ?? this.dormitory),
    laundryBuilding: clearLaundryBuilding
        ? null
        : (laundryBuilding ?? this.laundryBuilding),
    dormitoryPromptSkipped:
        dormitoryPromptSkipped ?? this.dormitoryPromptSkipped,
  );

  Map<String, Object?> toJson() => {
    if (dormitory != null) 'dormitory': dormitory!.toJson(),
    if (laundryBuilding != null) 'laundryBuilding': laundryBuilding!.toJson(),
    if (dormitoryPromptSkipped) 'dormitoryPromptSkipped': true,
  };

  factory ResidencePreferences.fromJson(Map<Object?, Object?> json) {
    final rawDormitory = json['dormitory'];
    final rawLaundry = json['laundryBuilding'];
    final rawSkipped = json['dormitoryPromptSkipped'];
    if (rawSkipped != null && rawSkipped is! bool) {
      throw const FormatException('宿舍提示偏好设置无效');
    }
    final dormitory = rawDormitory is Map
        ? DormitoryLocationPreference.fromJson(rawDormitory)
        : null;
    final laundry = rawLaundry is Map
        ? LaundryBuildingPreference.fromJson(rawLaundry)
        : null;
    if (laundry != null &&
        (laundry.provider.isEmpty || laundry.buildingId.isEmpty)) {
      throw const FormatException('宿舍洗衣位置设置无效');
    }
    return ResidencePreferences(
      dormitory: dormitory?.building.isEmpty == true ? null : dormitory,
      laundryBuilding: laundry,
      dormitoryPromptSkipped: rawSkipped == true,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ResidencePreferences &&
          other.dormitory == dormitory &&
          other.laundryBuilding == laundryBuilding &&
          other.dormitoryPromptSkipped == dormitoryPromptSkipped;

  @override
  int get hashCode =>
      Object.hash(dormitory, laundryBuilding, dormitoryPromptSkipped);
}

abstract interface class ResidencePreferencesStore {
  Future<ResidencePreferences> load(String? account);
  Future<ResidencePreferences> save(
    String? account,
    ResidencePreferences value,
  );
}

abstract interface class DormitoryPromptPreferencesStore {
  Future<void> saveDormitoryPromptSkipped(String account, bool skipped);
}

/// Stores user-selected location hints inside the app's private support folder.
/// Room-level details are account-scoped. The default laundry building is a
/// device preference because the laundry service itself has no campus account.
/// Usernames are never written to disk by this store.
class FileResidencePreferencesStore
    implements ResidencePreferencesStore, DormitoryPromptPreferencesStore {
  const FileResidencePreferencesStore({this.supportDirectoryProvider});

  final Future<Directory> Function()? supportDirectoryProvider;

  @override
  Future<ResidencePreferences> load(String? account) async {
    final accountData = account?.trim().isNotEmpty == true
        ? await _readEnvelope(await _accountFileFor(account!.trim()))
        : null;
    final laundrySection = await _settingsStore.readSection('laundry');
    final rawLaundry =
        laundrySection != null && laundrySection.containsKey('defaultBuilding')
        ? laundrySection['defaultBuilding']
        : accountData?['laundryBuilding'];
    return _normalizePreferences(
      ResidencePreferences.fromJson({
        if (accountData?['dormitory'] != null)
          'dormitory': accountData!['dormitory'],
        'laundryBuilding': ?rawLaundry,
        if (accountData?['dormitoryPromptSkipped'] == true)
          'dormitoryPromptSkipped': true,
      }),
    );
  }

  @override
  Future<ResidencePreferences> save(
    String? account,
    ResidencePreferences value,
  ) async {
    final normalized = _normalizePreferences(value);
    final accountId = account?.trim();
    if ((accountId == null || accountId.isEmpty) &&
        (normalized.dormitory != null || normalized.dormitoryPromptSkipped)) {
      throw const FormatException('登录后才能保存楼层和房间信息');
    }
    if (accountId != null && accountId.isNotEmpty) {
      final profileFile = await _accountFileFor(accountId);
      if (normalized.dormitory == null && !normalized.dormitoryPromptSkipped) {
        if (await profileFile.exists()) await profileFile.delete();
      } else {
        await _writeEnvelope(profileFile, {
          if (normalized.dormitory != null)
            'dormitory': normalized.dormitory!.toJson(),
          if (normalized.dormitoryPromptSkipped) 'dormitoryPromptSkipped': true,
        });
      }
    }
    await _settingsStore.updateSection('laundry', (current) {
      final next = <String, dynamic>{...?current};
      if (normalized.laundryBuilding == null) {
        next['defaultBuilding'] = null;
      } else {
        next['defaultBuilding'] = normalized.laundryBuilding!.toJson();
      }
      return next;
    });
    return normalized;
  }

  @override
  Future<void> saveDormitoryPromptSkipped(String account, bool skipped) async {
    final accountId = account.trim();
    if (accountId.isEmpty) {
      throw const FormatException('登录后才能保存宿舍提示偏好');
    }
    final profileFile = await _accountFileFor(accountId);
    final existing = await _readEnvelope(profileFile);
    final nextData = <String, Object?>{
      if (existing != null)
        for (final entry in existing.entries)
          if (entry.key is String) entry.key as String: entry.value,
    };
    if (skipped) {
      nextData['dormitoryPromptSkipped'] = true;
    } else {
      nextData.remove('dormitoryPromptSkipped');
    }
    if (nextData.isEmpty) {
      if (await profileFile.exists()) await profileFile.delete();
    } else {
      await _writeEnvelope(profileFile, nextData);
    }
  }

  Future<Map<Object?, Object?>?> _readEnvelope(File file) async {
    if (!await file.exists()) return null;
    try {
      if (await file.length() > 16 * 1024) {
        throw const FormatException('宿舍位置设置文件过大');
      }
      final decoded = jsonDecode(await file.readAsString());
      if (decoded is! Map ||
          decoded['version'] != 1 ||
          decoded['data'] is! Map) {
        throw const FormatException('宿舍位置设置格式无效');
      }
      return Map<Object?, Object?>.from(decoded['data'] as Map);
    } on FormatException {
      rethrow;
    } on Object {
      throw const FormatException('宿舍位置设置暂时无法读取');
    }
  }

  Future<void> _writeEnvelope(File file, Map<String, Object?> data) async {
    await file.parent.create(recursive: true);
    final temporary = File('${file.path}.tmp');
    await temporary.writeAsString(
      jsonEncode({'version': 1, 'data': data}),
      flush: true,
    );
    if (await file.exists()) await file.delete();
    await temporary.rename(file.path);
  }

  ThudoSettingsFileStore get _settingsStore =>
      ThudoSettingsFileStore.campusPreferences(
        supportDirectoryProvider: supportDirectoryProvider,
      );

  Future<File> _accountFileFor(String account) async {
    final directory =
        await (supportDirectoryProvider ?? getApplicationSupportDirectory)();
    return AppStorageLayout(directory).campusResidenceFile(_accountKey(account));
  }
}

ResidencePreferences _normalizePreferences(ResidencePreferences value) {
  final dormitory = value.dormitory;
  final knownDormitory = dormitory?.catalogBuilding;
  var laundry = value.laundryBuilding;
  // Default laundry selection from the chosen catalog dormitory only when no
  // laundry building has been selected yet, preserving any user-chosen
  // building/provider and roomName.
  if (knownDormitory != null && laundry == null) {
    final binding = knownDormitory.bindings.first;
    laundry = LaundryBuildingPreference(
      provider: binding.provider,
      buildingId: binding.id,
      buildingName: knownDormitory.name,
      catalogId: knownDormitory.id,
    );
  }
  final isDirectoryDormitory =
      laundry != null &&
      laundry.catalogId ==
          'directory:${laundry.provider}:${laundry.buildingId}' &&
      dormitory?.buildingId == laundry.catalogId;
  if (dormitory?.buildingId != null &&
      knownDormitory == null &&
      !isDirectoryDormitory) {
    throw const FormatException('请选择目录中的宿舍楼');
  }
  final normalizedDormitory = dormitory == null
      ? null
      : DormitoryLocationPreference(
          building:
              knownDormitory?.name ??
              _boundedText(
                isDirectoryDormitory
                    ? laundry.buildingName
                    : dormitory.building,
                64,
              ),
          buildingId:
              knownDormitory?.id ?? _optionalText(dormitory.buildingId, 128),
          floor: _boundedText(dormitory.floor, 16),
          room: _boundedText(dormitory.room, 32),
        );
  final knownLaundry = residenceBuildingById(laundry?.catalogId);
  if (laundry?.catalogId != null &&
      (knownLaundry == null
          ? laundry!.catalogId !=
                'directory:${laundry.provider}:${laundry.buildingId}'
          : !knownLaundry.bindings.any(
              (binding) =>
                  binding.provider == laundry!.provider &&
                  binding.id == laundry.buildingId,
            ))) {
    throw const FormatException('洗衣楼栋标识与目录不一致');
  }
  final normalizedLaundry = laundry == null
      ? null
      : LaundryBuildingPreference(
          provider: _boundedText(laundry.provider, 64),
          buildingId: _boundedText(laundry.buildingId, 128),
          buildingName:
              knownLaundry?.name ?? _boundedText(laundry.buildingName, 64),
          catalogId: _optionalText(laundry.catalogId, 128),
          roomName: _optionalText(laundry.roomName, 128),
        );
  if (normalizedLaundry != null &&
      (normalizedLaundry.provider.isEmpty ||
          normalizedLaundry.buildingId.isEmpty ||
          normalizedLaundry.buildingName.isEmpty)) {
    throw const FormatException('请选择有效的洗衣服务商和楼栋');
  }
  if (normalizedDormitory != null && normalizedDormitory.building.isEmpty) {
    if (normalizedDormitory.floor.isNotEmpty ||
        normalizedDormitory.room.isNotEmpty) {
      throw const FormatException('填写楼层或房间前，请先填写宿舍楼');
    }
  }
  final finalDormitory = normalizedDormitory?.building.isEmpty == true
      ? null
      : normalizedDormitory;
  return ResidencePreferences(
    dormitory: finalDormitory,
    laundryBuilding: normalizedLaundry,
    dormitoryPromptSkipped:
        finalDormitory == null && value.dormitoryPromptSkipped,
  );
}

String _boundedText(Object? value, int maximumLength) {
  if (value is! String) return '';
  final normalized = value.trim().replaceAll(RegExp(r'[\u0000-\u001f]'), '');
  if (normalized.length > maximumLength) {
    throw const FormatException('宿舍位置设置内容过长');
  }
  return normalized;
}

String? _optionalText(Object? value, int maximumLength) {
  final text = _boundedText(value, maximumLength);
  return text.isEmpty ? null : text;
}

String _accountKey(String account) {
  const mask = 0xffffffffffffffff;
  const prime = 0x100000001b3;
  var hash = BigInt.from(0xcbf29ce484222325);
  for (final byte in utf8.encode(account.trim())) {
    hash =
        ((hash ^ BigInt.from(byte)) * BigInt.from(prime)) & BigInt.from(mask);
  }
  return hash.toRadixString(16).padLeft(16, '0');
}
