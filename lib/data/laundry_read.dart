import 'package:thukit/laundry.dart' as sdk;

import 'residence_preferences.dart';
import 'residence_catalog.dart';
import 'thukit_failure.dart';

abstract interface class LaundryReadGateway {
  Future<List<sdk.LaundryProviderOption>> providers();
  Future<List<sdk.LaundryBuildingGroup>> buildings(String provider);
  Future<sdk.LaundryRoomsReport> rooms({
    required String provider,
    required String buildingId,
  });
}

class ClientLaundryRead implements LaundryReadGateway {
  const ClientLaundryRead(this.client);

  final sdk.ThuKitClient client;

  @override
  Future<List<sdk.LaundryProviderOption>> providers() =>
      ThuKitFailure.guard(sdk.LaundryClient.providers);

  @override
  Future<List<sdk.LaundryBuildingGroup>> buildings(String provider) =>
      ThuKitFailure.guard(() => client.laundry.buildings(provider: provider));

  @override
  Future<sdk.LaundryRoomsReport> rooms({
    required String provider,
    required String buildingId,
  }) => ThuKitFailure.guard(
    () => client.laundry.rooms(provider: provider, buildingId: buildingId),
  );
}

Future<sdk.LaundryRoomsReport> readPreferredLaundry(
  LaundryReadGateway gateway,
  ResidencePreferences preferences,
) async {
  final selection = preferences.laundryBuilding;
  if (selection == null || !preferences.hasLaundryBuilding) {
    throw const LaundryLocationNotConfigured();
  }
  final known =
      residenceBuildingById(selection.catalogId) ??
      residenceBuildingForBinding(selection.provider, selection.buildingId);
  if (known != null || selection.catalogId != null) {
    final directory = await loadResidenceDirectory(gateway);
    final building = directory.find(selection.catalogId ?? known?.id);
    if (building == null) throw const LaundryLocationNoLongerAvailable();
    final reports = <sdk.LaundryRoomsReport>[];
    final rooms = <sdk.LaundryRoom>[];
    final failures = <String>[];
    for (final binding in building.bindings) {
      if (!directory.availableBindings.contains(binding.key)) {
        if (directory.failedProviders.contains(binding.provider)) {
          failures.add('directory:${binding.provider}');
        }
        failures.add('building:${binding.key}');
      }
    }
    final availableBindings = building.bindings
        .where((binding) => directory.availableBindings.contains(binding.key))
        .toList();
    final fetched = await Future.wait(
      availableBindings.map((binding) async {
        try {
          final report = await gateway.rooms(
            provider: binding.provider,
            buildingId: binding.id,
          );
          return (binding: binding, report: report, failed: false);
        } on Object {
          return (binding: binding, report: null, failed: true);
        }
      }),
    );
    for (final item in fetched) {
      final binding = item.binding;
      final report = item.report;
      if (item.failed || report == null) {
        failures.add('devices:${binding.key}');
        continue;
      }
      reports.add(report);
      failures.addAll(
        report.failedCategories.map((category) => '${binding.key}:$category'),
      );
      for (final room in report.rooms) {
        final location = [
          binding.label.replaceFirst('清华大学', ''),
          if (!_isProviderLabel(room.name)) room.name,
        ].where((value) => value.trim().isNotEmpty).toSet().join(' · ');
        rooms.add(
          sdk.LaundryRoom(
            name: location,
            machines: [
              for (final machine in room.machines)
                sdk.LaundryMachine(
                  name: machine.name,
                  kind: machine.kind,
                  room: [
                    location,
                    if (machine.room != room.name &&
                        !_isProviderLabel(machine.room))
                      machine.room,
                  ].where((value) => value.trim().isNotEmpty).join(' · '),
                  status: machine.status,
                  etaMinutes: machine.etaMinutes,
                ),
            ],
          ),
        );
      }
    }
    if (reports.isEmpty) throw const LaundrySourcesUnavailable();
    final timestamps =
        reports.map((report) => report.fetchedAt).whereType<DateTime>().toList()
          ..sort();
    return sdk.LaundryRoomsReport(
      provider: 'combined',
      rooms: rooms,
      failedCategories: failures.toSet().toList(),
      fetchedAt: timestamps.length == reports.length ? timestamps.first : null,
    );
  }
  final groups = await gateway.buildings(selection.provider);
  sdk.LaundryBuilding? selectedBuilding;
  for (final group in groups) {
    for (final building in group.buildings) {
      if (building.provider == selection.provider &&
          building.id == selection.buildingId) {
        selectedBuilding = building;
        break;
      }
    }
    if (selectedBuilding != null) break;
  }
  if (selectedBuilding == null) {
    throw const LaundryLocationNoLongerAvailable();
  }
  return gateway.rooms(
    provider: selectedBuilding.provider,
    buildingId: selectedBuilding.id,
  );
}

Future<ResidenceDirectory> loadResidenceDirectory(
  LaundryReadGateway gateway,
) async {
  final buildings = <sdk.LaundryBuilding>[];
  final failures = <String>{};
  List<sdk.LaundryProviderOption> providers;
  try {
    providers = await gateway.providers();
  } on Object {
    return ResidenceDirectory.merge(const [], {'directory'});
  }
  final results = await Future.wait(
    providers.map((provider) async {
      try {
        final groups = await gateway.buildings(provider.key);
        return (
          providerKey: provider.key,
          buildings: groups.expand((group) => group.buildings).toList(),
          failed: false,
        );
      } on Object {
        return (
          providerKey: provider.key,
          buildings: const <sdk.LaundryBuilding>[],
          failed: true,
        );
      }
    }),
  );
  for (final result in results) {
    if (result.failed) {
      failures.add(result.providerKey);
    } else {
      buildings.addAll(result.buildings);
    }
  }
  if (providers.isEmpty) failures.add('directory');
  return ResidenceDirectory.merge(buildings, failures);
}

bool _isProviderLabel(String value) =>
    const {'杰力洗衣', '海乐生活', '小蓝洗衣'}.contains(value.trim());

class LaundrySourcesUnavailable implements Exception {
  const LaundrySourcesUnavailable();
}

class LaundryLocationNotConfigured implements Exception {
  const LaundryLocationNotConfigured();
}

class LaundryLocationNoLongerAvailable implements Exception {
  const LaundryLocationNoLongerAvailable();
}

List<sdk.LaundryRoom> laundryRoomsForSelection(
  sdk.LaundryRoomsReport report, {
  String? roomName,
}) {
  if (roomName == null) return report.rooms;
  final selected = report.rooms.where((room) => room.name == roomName).toList();
  return selected.isEmpty ? report.rooms : selected;
}

String laundryMachineSummary(
  sdk.LaundryRoomsReport report, {
  String? roomName,
}) {
  final rooms = laundryRoomsForSelection(report, roomName: roomName);
  final machines = rooms.expand((room) => room.machines).toList();
  if (machines.isEmpty) return '服务商暂未返回设备数据';
  final idle = machines
      .where((item) => item.status == sdk.LaundryStatus.idle)
      .length;
  final working = machines
      .where((item) => item.status == sdk.LaundryStatus.working)
      .length;
  final error = machines
      .where(
        (item) =>
            item.status == sdk.LaundryStatus.error ||
            item.status == sdk.LaundryStatus.offline,
      )
      .length;
  return [
    '${machines.length} 台设备',
    '$working 台使用中',
    if (error > 0) '$error 台故障或离线',
    if (report.failedCategories.isNotEmpty) '部分设备状态暂缺',
    if (roomName != null && !rooms.any((room) => room.name == roomName))
      '常用洗衣房暂缺，显示本楼全部设备',
    if (idle == 0)
      report.failedCategories.isNotEmpty ||
              machines.any(
                (machine) => machine.status == sdk.LaundryStatus.unknown,
              )
          ? '暂无已确认空闲设备'
          : '当前没有空闲设备',
  ].join(' · ');
}

String laundryMachineHeadline(
  sdk.LaundryRoomsReport report, {
  String? roomName,
}) {
  final rooms = laundryRoomsForSelection(report, roomName: roomName);
  final idle = rooms
      .expand((room) => room.machines)
      .where((item) => item.status == sdk.LaundryStatus.idle)
      .length;
  if (rooms.every((room) => room.machines.isEmpty)) {
    return '设备状态暂缺';
  }
  if (idle == 0 &&
      (report.failedCategories.isNotEmpty ||
          rooms
              .expand((room) => room.machines)
              .any((machine) => machine.status == sdk.LaundryStatus.unknown))) {
    return '暂无已确认空闲设备';
  }
  return idle == 0 ? '当前没有空闲设备' : '$idle 台空闲';
}
