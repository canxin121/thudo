import 'package:tsinghua_kit/laundry.dart' as sdk;

/// Location choices, not device snapshots. Source building IDs were read through
/// the app-owned SDK on 2026-10-04. See docs/residence-catalog.md.
/// A source ID is only meaningful together with its provider; reads revalidate
/// the pair against that source's current directory before requesting devices.
enum ResidenceArea {
  zijing('紫荆'),
  nanqu('南区'),
  shuangqing('双清'),
  other('其他');

  const ResidenceArea(this.label);
  final String label;
}

class LaundryBuildingBinding {
  const LaundryBuildingBinding(this.provider, this.id, this.label);
  final String provider;
  final String id;
  final String label;
  String get key => '$provider:$id';
}

class ResidenceBuilding {
  const ResidenceBuilding({
    required this.id,
    required this.name,
    required this.area,
    required this.bindings,
    this.aliases = const [],
    this.isDormitory = true,
  });
  final String id;
  final String name;
  final ResidenceArea area;
  final List<LaundryBuildingBinding> bindings;
  final List<String> aliases;
  final bool isDormitory;
}

const builtInResidenceBuildings = <ResidenceBuilding>[
  ResidenceBuilding(
    id: 'zijing-1',
    name: '紫荆1号楼',
    area: ResidenceArea.zijing,
    aliases: ['紫荆1号楼'],
    bindings: [LaundryBuildingBinding('jieli', 'ncrkiz1', '紫荆1号楼')],
  ),
  ResidenceBuilding(
    id: 'zijing-2',
    name: '紫荆2号楼',
    area: ResidenceArea.zijing,
    aliases: ['紫荆2号楼'],
    bindings: [LaundryBuildingBinding('jieli', 'rl5sowa', '紫荆2号楼')],
  ),
  ResidenceBuilding(
    id: 'zijing-3',
    name: '紫荆3号楼',
    area: ResidenceArea.zijing,
    aliases: ['紫荆3号楼'],
    bindings: [LaundryBuildingBinding('jieli', 'kerspue', '紫荆3号楼')],
  ),
  ResidenceBuilding(
    id: 'zijing-4',
    name: '紫荆4号楼',
    area: ResidenceArea.zijing,
    aliases: ['紫荆4号楼'],
    bindings: [
      LaundryBuildingBinding('jieli', 'ldycs8x', '紫荆4号楼'),
      LaundryBuildingBinding('haile', '43730', '紫荆4号楼'),
    ],
  ),
  ResidenceBuilding(
    id: 'zijing-5',
    name: '紫荆5号楼',
    area: ResidenceArea.zijing,
    aliases: ['紫荆5号楼'],
    bindings: [
      LaundryBuildingBinding('jieli', 'mg1d2lz', '紫荆5号楼'),
      LaundryBuildingBinding('haile', '43736', '紫荆5号楼'),
    ],
  ),
  ResidenceBuilding(
    id: 'zijing-6',
    name: '紫荆6号楼',
    area: ResidenceArea.zijing,
    aliases: ['紫荆6号楼'],
    bindings: [
      LaundryBuildingBinding('jieli', '2hk4fvi', '紫荆6号楼'),
      LaundryBuildingBinding('haile', '43729', '紫荆6号楼'),
    ],
  ),
  ResidenceBuilding(
    id: 'zijing-8',
    name: '紫荆8号楼',
    area: ResidenceArea.zijing,
    aliases: ['紫荆8号楼2单元', '紫荆8号楼3单元'],
    bindings: [
      LaundryBuildingBinding('jieli', 'kx5btdn', '紫荆8号楼2单元'),
      LaundryBuildingBinding('jieli', '10opqe9', '紫荆8号楼3单元'),
    ],
  ),
  ResidenceBuilding(
    id: 'zijing-9',
    name: '紫荆9号楼',
    area: ResidenceArea.zijing,
    aliases: ['紫荆9号楼', '紫荆9号楼2单元'],
    bindings: [
      LaundryBuildingBinding('jieli', '7w1mkvs', '紫荆9号楼'),
      LaundryBuildingBinding('jieli', '0qvbwk5', '紫荆9号楼2单元'),
    ],
  ),
  ResidenceBuilding(
    id: 'zijing-10',
    name: '紫荆10号楼',
    area: ResidenceArea.zijing,
    aliases: ['紫荆10号楼'],
    bindings: [LaundryBuildingBinding('jieli', '1q3bnfs', '紫荆10号楼')],
  ),
  ResidenceBuilding(
    id: 'zijing-11',
    name: '紫荆11号楼',
    area: ResidenceArea.zijing,
    aliases: ['紫荆11号楼2单元'],
    bindings: [LaundryBuildingBinding('jieli', '1v7589h', '紫荆11号楼2单元')],
  ),
  ResidenceBuilding(
    id: 'zijing-15',
    name: '紫荆15号楼',
    area: ResidenceArea.zijing,
    aliases: ['紫荆15号楼', '紫荆15号楼东', '紫荆15号楼西'],
    bindings: [
      LaundryBuildingBinding('jieli', 'wxnsgh2', '紫荆15号楼东'),
      LaundryBuildingBinding('jieli', 'w49sgh2', '紫荆15号楼西'),
      LaundryBuildingBinding('haile', '47319', '紫荆15号楼'),
    ],
  ),
  ResidenceBuilding(
    id: 'zijing-18',
    name: '紫荆18号楼',
    area: ResidenceArea.zijing,
    aliases: ['紫荆18号楼', '紫荆18号楼东', '紫荆18号楼西'],
    bindings: [
      LaundryBuildingBinding('jieli', 'egr57u3', '紫荆18号楼东'),
      LaundryBuildingBinding('jieli', '0uoz8sf', '紫荆18号楼西'),
      LaundryBuildingBinding('haile', '43745', '紫荆18号楼'),
    ],
  ),
  ResidenceBuilding(
    id: 'zijing-20',
    name: '紫荆20号楼',
    area: ResidenceArea.zijing,
    aliases: ['紫荆20号楼'],
    bindings: [LaundryBuildingBinding('jieli', '2n1uh7u', '紫荆20号楼')],
  ),
  ResidenceBuilding(
    id: 'nanqu-1',
    name: '南区1号楼',
    area: ResidenceArea.nanqu,
    aliases: ['南区1号楼'],
    bindings: [LaundryBuildingBinding('jieli', 'xcm0G', '南区1号楼')],
  ),
  ResidenceBuilding(
    id: 'nanqu-3',
    name: '南区3号楼',
    area: ResidenceArea.nanqu,
    aliases: ['南区3号楼'],
    bindings: [LaundryBuildingBinding('jieli', '0066wkb', '南区3号楼')],
  ),
  ResidenceBuilding(
    id: 'nanqu-4',
    name: '南区4号楼',
    area: ResidenceArea.nanqu,
    aliases: ['南区4号楼'],
    bindings: [LaundryBuildingBinding('jieli', '3aldk', '南区4号楼')],
  ),
  ResidenceBuilding(
    id: 'nanqu-5',
    name: '南区5号楼',
    area: ResidenceArea.nanqu,
    aliases: ['南区5号楼东', '南区5号楼西'],
    bindings: [
      LaundryBuildingBinding('jieli', 'rpwwwsy', '南区5号楼东'),
      LaundryBuildingBinding('jieli', 'al78dbx', '南区5号楼西'),
    ],
  ),
  ResidenceBuilding(
    id: 'nanqu-7',
    name: '南区7号楼',
    area: ResidenceArea.nanqu,
    aliases: ['南区7号楼'],
    bindings: [LaundryBuildingBinding('jieli', 'jkiymgm', '南区7号楼')],
  ),
  ResidenceBuilding(
    id: 'nanqu-8',
    name: '南区8号楼',
    area: ResidenceArea.nanqu,
    aliases: ['南区8号楼'],
    bindings: [LaundryBuildingBinding('jieli', '0055wkb', '南区8号楼')],
  ),
  ResidenceBuilding(
    id: 'nanqu-9',
    name: '南区9号楼',
    area: ResidenceArea.nanqu,
    aliases: ['南区9号楼'],
    bindings: [
      LaundryBuildingBinding('jieli', 'u06r9wt', '南区9号楼'),
      LaundryBuildingBinding('haile', '43750', '南区9号楼'),
    ],
  ),
  ResidenceBuilding(
    id: 'nanqu-10',
    name: '南区10号楼',
    area: ResidenceArea.nanqu,
    aliases: ['南区10号楼', '南区10号楼北'],
    bindings: [
      LaundryBuildingBinding('jieli', '5jrnt1q', '南区10号楼'),
      LaundryBuildingBinding('jieli', 'rhalncg', '南区10号楼北'),
      LaundryBuildingBinding('haile', '43751', '南区10号楼'),
    ],
  ),
  ResidenceBuilding(
    id: 'nanqu-11',
    name: '南区11号楼',
    area: ResidenceArea.nanqu,
    aliases: ['南区11号楼'],
    bindings: [
      LaundryBuildingBinding('jieli', '1n0dx5a', '南区11号楼'),
      LaundryBuildingBinding('haile', '43752', '南区11号楼'),
    ],
  ),
  ResidenceBuilding(
    id: 'nanqu-12',
    name: '南区12号楼',
    area: ResidenceArea.nanqu,
    aliases: ['南区12号楼'],
    bindings: [
      LaundryBuildingBinding('jieli', 'xcm0ug', '南区12号楼'),
      LaundryBuildingBinding('haile', '43735', '南区12号楼'),
    ],
  ),
  ResidenceBuilding(
    id: 'nanqu-13',
    name: '南区13号楼',
    area: ResidenceArea.nanqu,
    aliases: ['南区13号楼'],
    bindings: [LaundryBuildingBinding('jieli', 'x1IJD', '南区13号楼')],
  ),
  ResidenceBuilding(
    id: 'nanqu-14',
    name: '南区14号楼',
    area: ResidenceArea.nanqu,
    aliases: ['南区14号楼东', '南区14号楼西'],
    bindings: [
      LaundryBuildingBinding('jieli', '4w9neux', '南区14号楼东'),
      LaundryBuildingBinding('jieli', '71rx42h', '南区14号楼西'),
    ],
  ),
  ResidenceBuilding(
    id: 'nanqu-16',
    name: '南区16号楼',
    area: ResidenceArea.nanqu,
    aliases: ['南区16号楼'],
    bindings: [
      LaundryBuildingBinding('jieli', 'Ucm54X', '南区16号楼'),
      LaundryBuildingBinding('haile', '43731', '南区16号楼'),
    ],
  ),
  ResidenceBuilding(
    id: 'nanqu-17',
    name: '南区17号楼',
    area: ResidenceArea.nanqu,
    aliases: ['南区17号楼'],
    bindings: [LaundryBuildingBinding('jieli', 'Ucm29X', '南区17号楼')],
  ),
  ResidenceBuilding(
    id: 'nanqu-18',
    name: '南区18号楼',
    area: ResidenceArea.nanqu,
    aliases: ['南区18号楼'],
    bindings: [
      LaundryBuildingBinding('jieli', 'wx4gghc', '南区18号楼'),
      LaundryBuildingBinding('haile', '43733', '南区18号楼'),
    ],
  ),
  ResidenceBuilding(
    id: 'nanqu-19',
    name: '南区19号楼',
    area: ResidenceArea.nanqu,
    aliases: ['南区19号楼'],
    bindings: [
      LaundryBuildingBinding('jieli', '7ld98kx', '南区19号楼'),
      LaundryBuildingBinding('haile', '43763', '南区19号楼'),
    ],
  ),
  ResidenceBuilding(
    id: 'nanqu-20',
    name: '南区20号楼',
    area: ResidenceArea.nanqu,
    aliases: ['南区20号楼'],
    bindings: [LaundryBuildingBinding('jieli', '2ui0lxl', '南区20号楼')],
  ),
  ResidenceBuilding(
    id: 'nanqu-21',
    name: '南区21号楼',
    area: ResidenceArea.nanqu,
    aliases: ['南区21号楼'],
    bindings: [
      LaundryBuildingBinding('jieli', '97zas64', '南区21号楼'),
      LaundryBuildingBinding('haile', '43762', '南区21号楼'),
    ],
  ),
  ResidenceBuilding(
    id: 'nanqu-22',
    name: '南区22号楼',
    area: ResidenceArea.nanqu,
    aliases: ['南区22号楼'],
    bindings: [
      LaundryBuildingBinding('jieli', 'yxs1ch4', '南区22号楼'),
      LaundryBuildingBinding('haile', '43761', '南区22号楼'),
    ],
  ),
  ResidenceBuilding(
    id: 'nanqu-23',
    name: '南区23号楼',
    area: ResidenceArea.nanqu,
    aliases: ['南区23号楼'],
    bindings: [LaundryBuildingBinding('jieli', 'r6d0mgm', '南区23号楼')],
  ),
  ResidenceBuilding(
    id: 'nanqu-24',
    name: '南区24号楼',
    area: ResidenceArea.nanqu,
    aliases: ['南区24号楼'],
    bindings: [LaundryBuildingBinding('jieli', 'y6mhpj1', '南区24号楼')],
  ),
  ResidenceBuilding(
    id: 'nanqu-25',
    name: '南区25号楼',
    area: ResidenceArea.nanqu,
    aliases: ['南区25号楼'],
    bindings: [LaundryBuildingBinding('jieli', 'hn017ep', '南区25号楼')],
  ),
  ResidenceBuilding(
    id: 'nanqu-26',
    name: '南区26号楼',
    area: ResidenceArea.nanqu,
    aliases: ['南区26号楼东', '南区26号楼西'],
    bindings: [
      LaundryBuildingBinding('jieli', 'nwhstuo', '南区26号楼东'),
      LaundryBuildingBinding('jieli', 'yeybcgx', '南区26号楼西'),
    ],
  ),
  ResidenceBuilding(
    id: 'nanqu-27',
    name: '南区27号楼',
    area: ResidenceArea.nanqu,
    aliases: ['南区27号楼'],
    bindings: [
      LaundryBuildingBinding('jieli', 'i4g4zyq', '南区27号楼'),
      LaundryBuildingBinding('haile', '43754', '南区27号楼'),
    ],
  ),
  ResidenceBuilding(
    id: 'nanqu-28',
    name: '南区28号楼',
    area: ResidenceArea.nanqu,
    aliases: ['南区28号楼', '南区28号楼北'],
    bindings: [
      LaundryBuildingBinding('jieli', 'mkjbvx0', '南区28号楼'),
      LaundryBuildingBinding('jieli', 'iwqxt0n', '南区28号楼北'),
    ],
  ),
  ResidenceBuilding(
    id: 'nanqu-29',
    name: '南区29号楼',
    area: ResidenceArea.nanqu,
    aliases: ['南区29号楼'],
    bindings: [
      LaundryBuildingBinding('jieli', '0zu3m86', '南区29号楼'),
      LaundryBuildingBinding('haile', '43759', '南区29号楼'),
    ],
  ),
  ResidenceBuilding(
    id: 'nanqu-30',
    name: '南区30号楼',
    area: ResidenceArea.nanqu,
    aliases: ['南区30号楼', '南区30号楼东', '南区30号楼西'],
    bindings: [
      LaundryBuildingBinding('jieli', '0i180or', '南区30号楼东'),
      LaundryBuildingBinding('jieli', 'am7kmm2', '南区30号楼西'),
      LaundryBuildingBinding('haile', '43734', '南区30号楼'),
    ],
  ),
  ResidenceBuilding(
    id: 'nanqu-31',
    name: '南区31号楼',
    area: ResidenceArea.nanqu,
    aliases: ['南区31号楼'],
    bindings: [
      LaundryBuildingBinding('jieli', 'am7kmm3', '南区31号楼'),
      LaundryBuildingBinding('haile', '43768', '南区31号楼'),
    ],
  ),
  ResidenceBuilding(
    id: 'nanqu-32',
    name: '南区32号楼',
    area: ResidenceArea.nanqu,
    aliases: ['南区32号楼'],
    bindings: [LaundryBuildingBinding('jieli', '6f2clxw', '南区32号楼')],
  ),
  ResidenceBuilding(
    id: 'nanqu-33',
    name: '南区33号楼',
    area: ResidenceArea.nanqu,
    aliases: ['南区33号楼', '南区33号楼西'],
    bindings: [LaundryBuildingBinding('jieli', '8wgpu8c', '南区33号楼')],
  ),
  ResidenceBuilding(
    id: 'nanqu-34',
    name: '南区34号楼',
    area: ResidenceArea.nanqu,
    aliases: ['南区34号楼东', '南区34号楼西'],
    bindings: [
      LaundryBuildingBinding('jieli', 'otp3b4d', '南区34号楼东'),
      LaundryBuildingBinding('jieli', 'lj4k039', '南区34号楼西'),
    ],
  ),
  ResidenceBuilding(
    id: 'nanqu-35',
    name: '南区35号楼',
    area: ResidenceArea.nanqu,
    aliases: ['南区35号楼东', '南区35号楼西'],
    bindings: [
      LaundryBuildingBinding('jieli', 'ano2rka', '南区35号楼东'),
      LaundryBuildingBinding('jieli', 'w8v814j', '南区35号楼西'),
    ],
  ),
  ResidenceBuilding(
    id: 'nanqu-36',
    name: '南区36号楼',
    area: ResidenceArea.nanqu,
    aliases: ['南区36号楼'],
    bindings: [LaundryBuildingBinding('jieli', 'w8v914j', '南区36号楼')],
  ),
  ResidenceBuilding(
    id: 'nanqu-37',
    name: '南区37号楼',
    area: ResidenceArea.nanqu,
    aliases: ['南区37号楼'],
    bindings: [LaundryBuildingBinding('jieli', 'krddtmi', '南区37号楼')],
  ),
  ResidenceBuilding(
    id: 'shuangqing-south',
    name: '双清公寓南楼',
    area: ResidenceArea.shuangqing,
    aliases: ['双清公寓南楼'],
    bindings: [LaundryBuildingBinding('jieli', 'ocmrx', '双清公寓南楼')],
  ),
  ResidenceBuilding(
    id: 'xinzhai',
    name: '新斋',
    area: ResidenceArea.other,
    aliases: ['新斋'],
    bindings: [
      LaundryBuildingBinding('jieli', 'ztcaj5a', '新斋'),
      LaundryBuildingBinding('haile', '43764', '新斋'),
    ],
  ),
  ResidenceBuilding(
    id: 'chemistry',
    name: '化学系',
    area: ResidenceArea.other,
    isDormitory: false,
    aliases: ['化学系1层', '化学系2层', '化学系3层'],
    bindings: [
      LaundryBuildingBinding('haile', '16053', '化学系1层'),
      LaundryBuildingBinding('haile', '16054', '化学系1层'),
      LaundryBuildingBinding('haile', '16055', '化学系2层'),
      LaundryBuildingBinding('haile', '16056', '化学系2层'),
      LaundryBuildingBinding('haile', '16058', '化学系3层'),
    ],
  ),
  ResidenceBuilding(
    id: 'shuangqing-north',
    name: '双清公寓北楼',
    area: ResidenceArea.shuangqing,
    aliases: ['双清北楼'],
    bindings: [LaundryBuildingBinding('haile', '43711', '双清北楼')],
  ),
  ResidenceBuilding(
    id: 'tongyuan',
    name: '同源公寓',
    area: ResidenceArea.other,
    aliases: ['同源公寓'],
    bindings: [LaundryBuildingBinding('haile', '46359', '同源公寓')],
  ),
  ResidenceBuilding(
    id: 'qingzhi',
    name: '清智公寓',
    area: ResidenceArea.other,
    aliases: ['清智公寓'],
    bindings: [LaundryBuildingBinding('haile', '43772', '清智公寓')],
  ),
  ResidenceBuilding(
    id: 'zijing-16',
    name: '紫荆16号楼',
    area: ResidenceArea.zijing,
    aliases: ['紫荆16号楼'],
    bindings: [LaundryBuildingBinding('haile', '39890', '紫荆16号楼')],
  ),
  ResidenceBuilding(
    id: 'zijing-17',
    name: '紫荆17号楼',
    area: ResidenceArea.zijing,
    aliases: ['紫荆17号楼'],
    bindings: [LaundryBuildingBinding('haile', '31921', '紫荆17号楼')],
  ),
  ResidenceBuilding(
    id: 'zijing-19',
    name: '紫荆19号楼',
    area: ResidenceArea.zijing,
    aliases: ['紫荆19号楼'],
    bindings: [LaundryBuildingBinding('haile', '516', '紫荆19号楼')],
  ),
  ResidenceBuilding(
    id: 'zijing-21',
    name: '紫荆21号楼',
    area: ResidenceArea.zijing,
    aliases: ['紫荆21号楼'],
    bindings: [LaundryBuildingBinding('haile', '39832', '紫荆21号楼')],
  ),
  ResidenceBuilding(
    id: 'zijing-23',
    name: '紫荆23号楼',
    area: ResidenceArea.zijing,
    aliases: ['紫荆23号楼'],
    bindings: [LaundryBuildingBinding('haile', '43721', '紫荆23号楼')],
  ),
  ResidenceBuilding(
    id: 'hongshan',
    name: '红杉学生公寓',
    area: ResidenceArea.other,
    aliases: ['红杉学生公寓'],
    bindings: [LaundryBuildingBinding('haile', '440', '红杉学生公寓')],
  ),
];

String _locationName(String value) => value
    .replaceAll(RegExp(r'\s+'), '')
    .replaceFirst(RegExp(r'^清华大学'), '')
    .replaceFirst('紫荆公寓', '紫荆');

ResidenceBuilding? residenceBuildingById(String? id) {
  if (id == null) return null;
  for (final building in builtInResidenceBuildings) {
    if (building.id == id) return building;
  }
  return null;
}

ResidenceBuilding? residenceBuildingByName(String? name) {
  if (name == null || name.trim().isEmpty) return null;
  final normalized = _locationName(name);
  for (final building in builtInResidenceBuildings) {
    if (_locationName(building.name) == normalized ||
        building.aliases.any((alias) => _locationName(alias) == normalized)) {
      return building;
    }
  }
  return null;
}

ResidenceBuilding? residenceBuildingForBinding(String provider, String id) {
  for (final building in builtInResidenceBuildings) {
    if (building.bindings.any((b) => b.provider == provider && b.id == id)) {
      return building;
    }
  }
  return null;
}

ResidenceArea _areaForLocation(String name) {
  if (name.contains('紫荆')) return ResidenceArea.zijing;
  if (name.contains('南区')) return ResidenceArea.nanqu;
  if (name.contains('双清')) return ResidenceArea.shuangqing;
  return ResidenceArea.other;
}

bool _isDormitoryLocation(String name) {
  final normalized = _locationName(name);
  return RegExp(r'^(紫荆|南区)\d+号楼').hasMatch(normalized) ||
      normalized.contains('公寓') ||
      normalized.contains('学生宿舍') ||
      normalized == '双清北楼' ||
      normalized == '双清南楼' ||
      normalized == '新斋';
}

/// Combines fixed locations with all normalized SDK directory entries. Failed
/// directory sources are diagnostic metadata, not device-read failures.
class ResidenceDirectory {
  ResidenceDirectory({
    required this.buildings,
    required this.availableBindings,
    required this.failedProviders,
  });
  final List<ResidenceBuilding> buildings;
  final Set<String> availableBindings;
  final Set<String> failedProviders;

  ResidenceBuilding? find(String? id) {
    for (final building in buildings) {
      if (building.id == id) return building;
    }
    return null;
  }

  factory ResidenceDirectory.merge(
    List<sdk.LaundryBuilding> values,
    Set<String> failedProviders,
  ) {
    final buildings = {for (final b in builtInResidenceBuildings) b.id: b};
    final available = <String>{};
    for (final value in values) {
      final binding = LaundryBuildingBinding(
        value.provider,
        value.id,
        value.name,
      );
      if (!available.add(binding.key)) continue;
      var known =
          residenceBuildingForBinding(value.provider, value.id) ??
          residenceBuildingByName(value.name);
      if (known == null) {
        final name = _locationName(value.name);
        for (final building in buildings.values) {
          if (_locationName(building.name) == name ||
              building.bindings.any((old) => old.key == binding.key)) {
            known = building;
            break;
          }
        }
      }
      final key = known?.id ?? 'directory:${binding.key}';
      final previous = buildings[key];
      buildings[key] = ResidenceBuilding(
        id: key,
        name: previous?.name ?? value.name,
        area: previous?.area ?? _areaForLocation(value.name),
        isDormitory: previous?.isDormitory ?? _isDormitoryLocation(value.name),
        aliases: previous?.aliases ?? const [],
        bindings: [
          for (final old in previous?.bindings ?? <LaundryBuildingBinding>[])
            if (old.key != binding.key) old,
          binding,
        ],
      );
    }
    return ResidenceDirectory(
      buildings: List.unmodifiable(buildings.values),
      availableBindings: Set.unmodifiable(available),
      failedProviders: Set.unmodifiable(failedProviders),
    );
  }
}
