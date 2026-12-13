import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:thudo/core/core.dart' hide ThudoColors;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:thukit/laundry.dart' as sdk;

import '../../data/campus_clock.dart';
import '../../data/laundry_read.dart';
import '../../data/residence_preferences.dart';
import '../../data/thudo_settings_store.dart';
import '../../state/residence_preferences_controller.dart';
import '../../state/thukit_laundry_controller.dart';
import '../overview/overview_theme.dart';
import '../overview/widgets/residence_settings_dialog.dart';

/// Persists starred laundry buildings in `sync/campus/preferences.json`
/// (`'laundry'` section, key `'favorites'`).
class LaundryFavoriteBuildingsStore {
  const LaundryFavoriteBuildingsStore({this.directoryProvider});

  final Future<Directory> Function()? directoryProvider;

  ThudoSettingsFileStore get _store =>
      ThudoSettingsFileStore.campusPreferences(
        supportDirectoryProvider: directoryProvider,
      );

  Future<List<LaundryBuildingPreference>> load() async {
    try {
      final section = await _store.readSection('laundry');
      final list = section?['favorites'];
      if (list is! List) return const [];
      final result = <LaundryBuildingPreference>[];
      final seen = <String>{};
      for (final entry in list) {
        if (entry is! Map) continue;
        final pref = LaundryBuildingPreference.fromJson(entry);
        if (pref.provider.isEmpty || pref.buildingId.isEmpty) continue;
        final key = '${pref.provider}:${pref.buildingId}';
        if (seen.add(key)) {
          result.add(pref);
        }
      }
      return List<LaundryBuildingPreference>.unmodifiable(result);
    } on Object {
      return const [];
    }
  }

  Future<void> save(List<LaundryBuildingPreference> favorites) async {
    try {
      await _store.updateSection('laundry', (current) {
        final next = <String, dynamic>{...?current};
        next['favorites'] = [for (final item in favorites) item.toJson()];
        return next;
      });
    } on Object {
      // Non-fatal persistence failure (e.g., sandboxed test environment).
    }
  }
}

String _laundryBuildingKey(LaundryBuildingPreference building) =>
    '${building.provider}:${building.buildingId}';

/// Sorts [buildings] with starred [favorites] pinned to the top (preserving
/// favorite order first, then remaining buildings in their original order).
List<LaundryBuildingPreference> sortLaundryBuildingsPinnedFavorites(
  List<LaundryBuildingPreference> buildings,
  List<LaundryBuildingPreference> favorites,
) {
  final favoriteOrder = <String, int>{
    for (var i = 0; i < favorites.length; i++)
      _laundryBuildingKey(favorites[i]): i,
  };
  final pinned = <LaundryBuildingPreference>[];
  final others = <LaundryBuildingPreference>[];
  for (final building in buildings) {
    if (favoriteOrder.containsKey(_laundryBuildingKey(building))) {
      pinned.add(building);
    } else {
      others.add(building);
    }
  }
  pinned.sort(
    (a, b) => favoriteOrder[_laundryBuildingKey(a)]!.compareTo(
      favoriteOrder[_laundryBuildingKey(b)]!,
    ),
  );
  return [...pinned, ...others];
}

class LaundryPage extends ConsumerStatefulWidget {
  const LaundryPage({super.key, this.favoritesStore});

  final LaundryFavoriteBuildingsStore? favoritesStore;

  @override
  ConsumerState<LaundryPage> createState() => _LaundryPageState();
}

class _LaundryPageState extends ConsumerState<LaundryPage> {
  late final LaundryFavoriteBuildingsStore _store;
  List<LaundryBuildingPreference> _favorites = const [];
  var _onlyIdle = false;

  @override
  void initState() {
    super.initState();
    _store = widget.favoritesStore ?? const LaundryFavoriteBuildingsStore();
    unawaited(_loadFavorites());
  }

  Future<void> _loadFavorites() async {
    final loaded = await _store.load();
    if (!mounted) return;
    setState(() => _favorites = loaded);
  }

  bool _isFavorite(LaundryBuildingPreference building) {
    final key = _laundryBuildingKey(building);
    return _favorites.any((item) => _laundryBuildingKey(item) == key);
  }

  Future<void> _toggleFavorite(LaundryBuildingPreference building) async {
    final key = _laundryBuildingKey(building);
    final next = <LaundryBuildingPreference>[..._favorites];
    final existingIndex = next.indexWhere(
      (item) => _laundryBuildingKey(item) == key,
    );
    if (existingIndex >= 0) {
      next.removeAt(existingIndex);
    } else {
      next.insert(0, building);
    }
    setState(() => _favorites = List<LaundryBuildingPreference>.unmodifiable(next));
    await _store.save(next);
  }

  Future<void> _selectBuilding(
    ResidencePreferences preferences,
    LaundryBuildingPreference building,
  ) async {
    final current = preferences.laundryBuilding;
    if (current != null &&
        _laundryBuildingKey(current) == _laundryBuildingKey(building)) {
      return;
    }
    await ref
        .read(residencePreferencesProvider.notifier)
        .save(preferences.copyWith(laundryBuilding: building));
    ref.invalidate(preferredLaundryRoomsProvider);
  }

  Future<void> _openFavoritesManager(
    BuildContext context,
    ResidencePreferences preferences,
  ) async {
    await showThudoDialog<void>(
      context: context,
      builder: (_) => _LaundryBuildingsDialog(
        preferences: preferences,
        initialFavorites: _favorites,
        onToggleFavorite: _toggleFavorite,
        onSelectBuilding: (building) => _selectBuilding(preferences, building),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final location = ref.watch(residencePreferencesProvider);
    final report = ref.watch(preferredLaundryRoomsProvider);
    final preferences = location.value ?? const ResidencePreferences();
    final currentBuilding = preferences.laundryBuilding;
    return ThudoPageScaffold(
      title: const Text('洗衣机'),
      actions: [
        ThudoIconButton(
          key: const ValueKey('laundry-favorites-manager'),
          tooltip: '常用楼宇与收藏',
          onPressed: location.isLoading
              ? null
              : () => _openFavoritesManager(context, preferences),
          icon: const Icon(Icons.star_outline_rounded),
        ),
        ThudoIconButton(
          tooltip: '设置默认楼栋',
          onPressed: location.isLoading
              ? null
              : () => _editLocation(context, preferences),
          icon: const Icon(Icons.tune_rounded),
        ),
        ThudoIconButton(
          tooltip: '刷新设备状态',
          onPressed: report.isLoading
              ? null
              : () => ref.invalidate(preferredLaundryRoomsProvider),
          icon: const Icon(Icons.refresh_rounded),
        ),
      ],
      child: SafeArea(
        top: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1120),
            child: RefreshIndicator(
              onRefresh: () async {
                ref.invalidate(preferredLaundryRoomsProvider);
                try {
                  await ref.read(preferredLaundryRoomsProvider.future);
                } on Object {
                  // Error state is rendered by the provider watcher.
                }
              },
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 24),
                children: [
                  if (location.isLoading)
                    const _LaundryLoadingCard(label: '正在读取已保存的位置…')
                  else if (location.hasError)
                    _LaundryErrorCard(
                      message: '已保存的位置暂时无法读取，请重试或重新设置默认楼栋。',
                      onRetry: () =>
                          ref.invalidate(residencePreferencesProvider),
                      onEditLocation: () => _editLocation(context, preferences),
                    )
                  else if (!preferences.hasLaundryBuilding) ...[
                    if (_favorites.isNotEmpty) ...[
                      _LaundryFavoritesBar(
                        favorites: _favorites,
                        activeBuilding: null,
                        onSelect: (building) =>
                            _selectBuilding(preferences, building),
                        onRemove: _toggleFavorite,
                      ),
                      const SizedBox(height: 8),
                    ],
                    _LocationPrompt(
                      onTap: () => _editLocation(context, preferences),
                    ),
                  ] else ...[
                    _LaundryLocationHeader(
                      dormitory: preferences.dormitory,
                      building: currentBuilding!,
                      isFavorite: _isFavorite(currentBuilding),
                      onToggleFavorite: () => _toggleFavorite(currentBuilding),
                    ),
                    if (_favorites.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      _LaundryFavoritesBar(
                        favorites: _favorites,
                        activeBuilding: currentBuilding,
                        onSelect: (building) =>
                            _selectBuilding(preferences, building),
                        onRemove: _toggleFavorite,
                      ),
                    ],
                    const SizedBox(height: 10),
                    report.when(
                      loading: () =>
                          const _LaundryLoadingCard(label: '正在读取这栋楼的设备状态…'),
                      error: (error, _) => _LaundryErrorCard(
                        message: _laundryErrorMessage(error),
                        onRetry: () =>
                            ref.invalidate(preferredLaundryRoomsProvider),
                        onEditLocation: () =>
                            _editLocation(context, preferences),
                      ),
                      data: (value) => value == null
                          ? _LocationPrompt(
                              onTap: () => _editLocation(context, preferences),
                            )
                          : _LaundryReportView(
                              report: value,
                              onlyIdle: _onlyIdle,
                              onToggleOnlyIdle: (next) =>
                                  setState(() => _onlyIdle = next),
                            ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _editLocation(
    BuildContext context,
    ResidencePreferences value,
  ) => showThudoDialog<void>(
    context: context,
    builder: (_) => ResidenceSettingsDialog(initialValue: value),
  );
}

class _LaundryLocationHeader extends StatelessWidget {
  const _LaundryLocationHeader({
    required this.dormitory,
    required this.building,
    required this.isFavorite,
    required this.onToggleFavorite,
  });

  final DormitoryLocationPreference? dormitory;
  final LaundryBuildingPreference building;
  final bool isFavorite;
  final VoidCallback onToggleFavorite;

  @override
  Widget build(BuildContext context) => ThudoSurface(
    padding: const EdgeInsets.fromLTRB(14, 10, 10, 10),
    child: Row(
      children: [
        DecoratedBox(
          decoration: BoxDecoration(
            color: ThudoColors.of(context).primarySoft,
            borderRadius: BorderRadius.circular(11),
          ),
          child: SizedBox.square(
            dimension: 38,
            child: Icon(
              Icons.local_laundry_service_outlined,
              size: 20,
              color: ThudoColors.of(context).primary,
            ),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                building.buildingName,
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 1),
              Text(
                dormitory?.label ?? '默认洗衣楼栋',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
        ThudoIconButton(
          key: const ValueKey('laundry-favorite-toggle'),
          tooltip: isFavorite ? '取消收藏常用楼宇' : '收藏为常用楼宇',
          onPressed: onToggleFavorite,
          icon: Icon(
            isFavorite ? Icons.star_rounded : Icons.star_border_rounded,
            color: isFavorite
                ? ThudoColors.of(context).amber
                : Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    ),
  );
}

class _LaundryFavoritesBar extends StatelessWidget {
  const _LaundryFavoritesBar({
    required this.favorites,
    required this.activeBuilding,
    required this.onSelect,
    required this.onRemove,
  });

  final List<LaundryBuildingPreference> favorites;
  final LaundryBuildingPreference? activeBuilding;
  final ValueChanged<LaundryBuildingPreference> onSelect;
  final ValueChanged<LaundryBuildingPreference> onRemove;

  @override
  Widget build(BuildContext context) {
    final colors = ThudoColors.of(context);
    final activeKey = activeBuilding == null
        ? null
        : _laundryBuildingKey(activeBuilding!);
    return ThudoSurface(
      key: const ValueKey('laundry-favorites-bar'),
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.push_pin_outlined, size: 15, color: colors.amber),
              const SizedBox(width: 6),
              Text(
                '常用楼宇（已置顶）',
                style: Theme.of(context).textTheme.labelMedium?.copyWith(
                  color: colors.muted,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final building in favorites)
                InputChip(
                  key: ValueKey(
                    'laundry-fav-chip-${_laundryBuildingKey(building)}',
                  ),
                  visualDensity: VisualDensity.compact,
                  materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  avatar: Icon(
                    Icons.star_rounded,
                    size: 15,
                    color: colors.amber,
                  ),
                  label: Text(building.buildingName),
                  selected: activeKey == _laundryBuildingKey(building),
                  onPressed: () => onSelect(building),
                  onDeleted: () => onRemove(building),
                  deleteButtonTooltipMessage: '取消收藏',
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _LaundryBuildingsDialog extends ConsumerStatefulWidget {
  const _LaundryBuildingsDialog({
    required this.preferences,
    required this.initialFavorites,
    required this.onToggleFavorite,
    required this.onSelectBuilding,
  });

  final ResidencePreferences preferences;
  final List<LaundryBuildingPreference> initialFavorites;
  final Future<void> Function(LaundryBuildingPreference building)
  onToggleFavorite;
  final Future<void> Function(LaundryBuildingPreference building)
  onSelectBuilding;

  @override
  ConsumerState<_LaundryBuildingsDialog> createState() =>
      _LaundryBuildingsDialogState();
}

class _LaundryBuildingsDialogState
    extends ConsumerState<_LaundryBuildingsDialog> {
  static const List<String> _zonePresets = [
    '全部',
    '紫荆',
    '南区',
    '西区',
    '东区',
    '双清',
  ];

  late List<LaundryBuildingPreference> _favorites;
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';
  String _selectedZone = '全部';

  @override
  void initState() {
    super.initState();
    _favorites = [...widget.initialFavorites];
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  bool _matchesFilter(LaundryBuildingPreference item) {
    final name = item.buildingName.toLowerCase();
    if (_selectedZone != '全部' && !name.contains(_selectedZone.toLowerCase())) {
      return false;
    }
    final q = _searchQuery.trim().toLowerCase();
    if (q.isEmpty) return true;
    return name.contains(q);
  }

  bool _isFavorite(LaundryBuildingPreference building) {
    final key = _laundryBuildingKey(building);
    return _favorites.any((item) => _laundryBuildingKey(item) == key);
  }

  Future<void> _toggle(LaundryBuildingPreference building) async {
    await widget.onToggleFavorite(building);
    final key = _laundryBuildingKey(building);
    setState(() {
      final idx = _favorites.indexWhere(
        (item) => _laundryBuildingKey(item) == key,
      );
      if (idx >= 0) {
        _favorites.removeAt(idx);
      } else {
        _favorites.insert(0, building);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final directoryAsync = ref.watch(residenceDirectoryProvider);
    final activeKey = widget.preferences.laundryBuilding == null
        ? null
        : _laundryBuildingKey(widget.preferences.laundryBuilding!);
    final colors = ThudoColors.of(context);

    final viewport = MediaQuery.sizeOf(context);
    final dialogWidth = (viewport.width - 48).clamp(320.0, 560.0);
    final dialogHeight = (viewport.height - 200).clamp(320.0, 580.0);

    return ThudoDialog(
      constraints: BoxConstraints(minWidth: 320, maxWidth: dialogWidth + 40),
      title: const Text('常用楼宇与收藏'),
      body: SizedBox(
        width: dialogWidth,
        height: dialogHeight,
        child: directoryAsync.when(
          loading: () => const Center(child: ThudoActivityIndicator(size: 24)),
          error: (_, _) {
            if (_favorites.isEmpty) {
              return const Center(child: Text('暂时无法读取楼宇目录'));
            }
            return ListView.builder(
              itemCount: _favorites.length,
              itemBuilder: (context, index) {
                final item = _favorites[index];
                return ThudoTile(
                  prefix: Icon(Icons.star_rounded, color: colors.amber),
                  title: Text(item.buildingName),
                  selected: activeKey == _laundryBuildingKey(item),
                  suffix: ThudoIconButton(
                    tooltip: '取消收藏',
                    onPressed: () => _toggle(item),
                    icon: Icon(Icons.star_rounded, color: colors.amber),
                  ),
                  onTap: () async {
                    await widget.onSelectBuilding(item);
                    if (context.mounted) Navigator.of(context).pop();
                  },
                );
              },
            );
          },
          data: (directory) {
            final allBuildings = <LaundryBuildingPreference>[];
            final seen = <String>{};
            for (final building in directory.buildings) {
              for (final binding in building.bindings) {
                final pref = LaundryBuildingPreference(
                  provider: binding.provider,
                  buildingId: binding.id,
                  buildingName: binding.label.isNotEmpty
                      ? binding.label
                      : building.name,
                  catalogId: building.id,
                );
                if (seen.add(_laundryBuildingKey(pref))) {
                  allBuildings.add(pref);
                }
              }
            }
            for (final fav in _favorites) {
              if (seen.add(_laundryBuildingKey(fav))) {
                allBuildings.add(fav);
              }
            }
            final sorted = sortLaundryBuildingsPinnedFavorites(
              allBuildings,
              _favorites,
            );
            if (sorted.isEmpty) {
              return const Center(child: Text('暂无可选洗衣楼宇'));
            }
            final filtered = sorted
                .where(_matchesFilter)
                .toList(growable: false);
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                ThudoTextField(
                  key: const ValueKey('laundry-buildings-search'),
                  controller: _searchController,
                  hint: '搜索楼宇名称（如 紫荆 1 号楼 / 南区）…',
                  prefixIcon: const Icon(Icons.search_rounded, size: 18),
                  onChanged: (value) => setState(() => _searchQuery = value),
                ),
                const SizedBox(height: 8),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      for (final zone in _zonePresets) ...[
                        ThudoFilterPill(
                          key: ValueKey('laundry-zone-chip-$zone'),
                          label: zone,
                          selected: _selectedZone == zone,
                          onPressed: () =>
                              setState(() => _selectedZone = zone),
                        ),
                        const SizedBox(width: 6),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 8),
                Expanded(
                  child: filtered.isEmpty
                      ? const Center(child: Text('未找到匹配的洗衣楼宇'))
                      : ListView.builder(
                          itemCount: filtered.length,
                          itemBuilder: (context, index) {
                            final item = filtered[index];
                            final fav = _isFavorite(item);
                            return ThudoTile(
                              title: Text(item.buildingName),
                              selected: activeKey == _laundryBuildingKey(item),
                              suffix: ThudoIconButton(
                                tooltip: fav ? '取消收藏' : '收藏并置顶',
                                onPressed: () => _toggle(item),
                                icon: Icon(
                                  fav
                                      ? Icons.star_rounded
                                      : Icons.star_border_rounded,
                                  color: fav ? colors.amber : colors.muted,
                                ),
                              ),
                              onTap: () async {
                                await widget.onSelectBuilding(item);
                                if (context.mounted) {
                                  Navigator.of(context).pop();
                                }
                              },
                            );
                          },
                        ),
                ),
              ],
            );
          },
        ),
      ),
      actions: [
        ThudoButton(
          variant: FButtonVariant.ghost,
          size: FButtonSizeVariant.sm,
          onPress: () => Navigator.of(context).pop(),
          child: const Text('关闭'),
        ),
      ],
    );
  }
}

class _LaundryFloorInfo {
  const _LaundryFloorInfo({
    required this.key,
    required this.badge,
    required this.label,
    required this.order,
  });

  final String key;
  final String badge;
  final String label;
  final int order;
}

class _LaundryFloorGroup {
  const _LaundryFloorGroup({
    required this.floor,
    required this.roomNames,
    required this.machines,
  });

  final _LaundryFloorInfo floor;
  final List<String> roomNames;
  final List<sdk.LaundryMachine> machines;

  int get idleCount =>
      machines.where((m) => m.status == sdk.LaundryStatus.idle).length;

  int get workingCount =>
      machines.where((m) => m.status == sdk.LaundryStatus.working).length;

  int get faultCount => machines
      .where(
        (m) =>
            m.status == sdk.LaundryStatus.error ||
            m.status == sdk.LaundryStatus.offline,
      )
      .length;
}

const _publicFloor = _LaundryFloorInfo(
  key: 'public',
  badge: '公共区',
  label: '公共洗衣区',
  order: 999,
);

int? _parseChineseFloorNumber(String raw) {
  const map = <String, int>{
    '一': 1,
    '二': 2,
    '三': 3,
    '四': 4,
    '五': 5,
    '六': 6,
    '七': 7,
    '八': 8,
    '九': 9,
    '十': 10,
    '十一': 11,
    '十二': 12,
    '十三': 13,
    '十四': 14,
    '十五': 15,
    '十六': 16,
    '十七': 17,
    '十八': 18,
    '十九': 19,
    '二十': 20,
    '廿': 20,
  };
  return map[raw];
}

_LaundryFloorInfo _parseLaundryFloorFromTexts(List<String> candidates) {
  final basementDigit = RegExp(r'(?:^|[^A-Za-z0-9])B([1-9])(?![0-9])', caseSensitive: false);
  final basementZh = RegExp(r'(?:地下|负)([1-9]|[一二三四五])(?:层|楼|F)?');
  final fPattern = RegExp(r'(?:^|[^0-9A-Za-z])([1-9]|1[0-9]|2[0-5])\s*[Ff](?![A-Za-z0-9])');
  final cengPattern = RegExp(r'(?:^|[^0-9])([1-9]|1[0-9]|2[0-5])\s*层');
  final zhCengPattern = RegExp(r'(二十|十[一二三四五六七八九]|[一二三四五六七八九十])(?:层|楼(?!宇|栋))');
  final louPattern = RegExp(r'(?:^|[^0-9号])([1-9]|1[0-9]|2[0-5])\s*楼(?!宇|栋)');

  for (final raw in candidates) {
    final text = raw.trim();
    if (text.isEmpty) continue;

    final bDigit = basementDigit.firstMatch(text);
    if (bDigit != null) {
      final n = int.parse(bDigit.group(1)!);
      return _LaundryFloorInfo(
        key: 'B$n',
        badge: 'B$n',
        label: '地下 $n 层',
        order: -n,
      );
    }

    final bZh = basementZh.firstMatch(text);
    if (bZh != null) {
      final token = bZh.group(1)!;
      final n = int.tryParse(token) ?? _parseChineseFloorNumber(token) ?? 1;
      return _LaundryFloorInfo(
        key: 'B$n',
        badge: 'B$n',
        label: '地下 $n 层',
        order: -n,
      );
    }

    final fMatch = fPattern.firstMatch(text);
    if (fMatch != null) {
      final n = int.parse(fMatch.group(1)!);
      return _LaundryFloorInfo(
        key: '${n}F',
        badge: '${n}F',
        label: '$n 层洗衣区',
        order: n,
      );
    }

    final cengMatch = cengPattern.firstMatch(text);
    if (cengMatch != null) {
      final n = int.parse(cengMatch.group(1)!);
      return _LaundryFloorInfo(
        key: '${n}F',
        badge: '${n}F',
        label: '$n 层洗衣区',
        order: n,
      );
    }

    final zhMatch = zhCengPattern.firstMatch(text);
    if (zhMatch != null) {
      final n = _parseChineseFloorNumber(zhMatch.group(1)!);
      if (n != null) {
        return _LaundryFloorInfo(
          key: '${n}F',
          badge: '${n}F',
          label: '$n 层洗衣区',
          order: n,
        );
      }
    }

    final louMatch = louPattern.firstMatch(text);
    if (louMatch != null) {
      final start = louMatch.start;
      final prefix = start > 0 ? text.substring(0, start) : '';
      if (!prefix.endsWith('号') && !prefix.endsWith('区')) {
        final n = int.parse(louMatch.group(1)!);
        return _LaundryFloorInfo(
          key: '${n}F',
          badge: '${n}F',
          label: '$n 层洗衣区',
          order: n,
        );
      }
    }
  }
  return _publicFloor;
}

List<_LaundryFloorGroup> _groupLaundryByFloor(sdk.LaundryRoomsReport report) {
  final buckets = <String, ({_LaundryFloorInfo floor, Set<String> rooms, List<sdk.LaundryMachine> machines})>{};
  for (final room in report.rooms) {
    for (final machine in room.machines) {
      final floor = _parseLaundryFloorFromTexts([
        machine.room,
        room.name,
        machine.name,
      ]);
      final bucket = buckets.putIfAbsent(
        floor.key,
        () => (floor: floor, rooms: <String>{}, machines: <sdk.LaundryMachine>[]),
      );
      if (room.name.trim().isNotEmpty) {
        bucket.rooms.add(room.name.trim());
      }
      bucket.machines.add(machine);
    }
  }
  final groups = buckets.values
      .map(
        (b) => _LaundryFloorGroup(
          floor: b.floor,
          roomNames: b.rooms.toList(growable: false),
          machines: b.machines,
        ),
      )
      .toList(growable: false)
    ..sort((a, b) => a.floor.order.compareTo(b.floor.order));
  return groups;
}

class _LaundryReportView extends StatefulWidget {
  const _LaundryReportView({
    required this.report,
    required this.onlyIdle,
    required this.onToggleOnlyIdle,
  });

  final sdk.LaundryRoomsReport report;
  final bool onlyIdle;
  final ValueChanged<bool> onToggleOnlyIdle;

  @override
  State<_LaundryReportView> createState() => _LaundryReportViewState();
}

class _LaundryReportViewState extends State<_LaundryReportView> {
  String? _selectedFloorKey;
  _WasherApplianceKind? _selectedKind;

  @override
  Widget build(BuildContext context) {
    final report = widget.report;
    final allGroups = _groupLaundryByFloor(report);
    final machines = report.rooms.expand((room) => room.machines).toList();
    final idle = machines
        .where((machine) => machine.status == sdk.LaundryStatus.idle)
        .length;
    final working = machines
        .where((machine) => machine.status == sdk.LaundryStatus.working)
        .length;
    final washerCount = machines
        .where((m) => _resolveApplianceKind(m) == _WasherApplianceKind.washer)
        .length;
    final dryerCount = machines
        .where((m) => _resolveApplianceKind(m) == _WasherApplianceKind.dryer)
        .length;
    final shoeWasherCount = machines
        .where(
          (m) => _resolveApplianceKind(m) == _WasherApplianceKind.shoeWasher,
        )
        .length;
    final activeFloorKey =
        _selectedFloorKey != null &&
            allGroups.any((g) => g.floor.key == _selectedFloorKey)
        ? _selectedFloorKey
        : null;

    final filteredGroups = <_LaundryFloorGroup>[];
    for (final group in allGroups) {
      if (activeFloorKey != null && group.floor.key != activeFloorKey) {
        continue;
      }
      final floorMachines = group.machines
          .where((m) {
            if (widget.onlyIdle && m.status != sdk.LaundryStatus.idle) {
              return false;
            }
            if (_selectedKind != null &&
                _resolveApplianceKind(m) != _selectedKind) {
              return false;
            }
            return true;
          })
          .toList(growable: false);
      if (floorMachines.isNotEmpty) {
        filteredGroups.add(
          _LaundryFloorGroup(
            floor: group.floor,
            roomNames: group.roomNames,
            machines: floorMachines,
          ),
        );
      }
    }

    final timestamp = report.fetchedAt == null
        ? null
        : DateFormat('M月d日 HH:mm').format(campusWallTime(report.fetchedAt!));
    final scheme = Theme.of(context).colorScheme;
    final tokens = ThudoThemeExtension.of(context);
    final colors = ThudoColors.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _LaundryBuildingOverviewCard(
          groups: allGroups,
          selectedFloorKey: activeFloorKey,
          onSelectFloor: (key) => setState(() => _selectedFloorKey = key),
          idle: idle,
          working: working,
          total: machines.length,
          onlyIdle: widget.onlyIdle,
          onToggleOnlyIdle: widget.onToggleOnlyIdle,
          timestamp: timestamp,
          tokens: tokens,
          colors: colors,
        ),
        if (machines.isNotEmpty) ...[
          const SizedBox(height: 8),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                ThudoFilterPill(
                  key: const ValueKey('laundry-kind-all'),
                  label: '全部 (${machines.length})',
                  selected: _selectedKind == null,
                  onPressed: () => setState(() => _selectedKind = null),
                ),
                const SizedBox(width: 8),
                ThudoFilterPill(
                  key: const ValueKey('laundry-kind-washer'),
                  label: '洗衣机 ($washerCount)',
                  selected: _selectedKind == _WasherApplianceKind.washer,
                  onPressed: () => setState(
                    () => _selectedKind = _WasherApplianceKind.washer,
                  ),
                ),
                const SizedBox(width: 8),
                ThudoFilterPill(
                  key: const ValueKey('laundry-kind-dryer'),
                  label: '烘干机 ($dryerCount)',
                  selected: _selectedKind == _WasherApplianceKind.dryer,
                  onPressed: () => setState(
                    () => _selectedKind = _WasherApplianceKind.dryer,
                  ),
                ),
                const SizedBox(width: 8),
                ThudoFilterPill(
                  key: const ValueKey('laundry-kind-shoe'),
                  label: '洗鞋机 ($shoeWasherCount)',
                  selected: _selectedKind == _WasherApplianceKind.shoeWasher,
                  onPressed: () => setState(
                    () => _selectedKind = _WasherApplianceKind.shoeWasher,
                  ),
                ),
              ],
            ),
          ),
        ],
        const SizedBox(height: 10),
        if (report.failedCategories.isNotEmpty) const _PartialLaundryNotice(),
        if (machines.isEmpty)
          const ThudoSurface(
            padding: EdgeInsets.all(24),
            child: Text('暂未取得设备信息，请稍后刷新。'),
          )
        else if (filteredGroups.isEmpty)
          ThudoSurface(
            padding: const EdgeInsets.all(24),
            child: Column(
              children: [
                Icon(
                  Icons.local_laundry_service_outlined,
                  size: 32,
                  color: scheme.onSurfaceVariant,
                ),
                const SizedBox(height: 8),
                Text(
                  activeFloorKey != null || _selectedKind != null
                      ? '当前筛选条件下暂无符合的设备'
                      : '当前楼宇暂无空闲设备',
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  alignment: WrapAlignment.center,
                  children: [
                    if (activeFloorKey != null)
                      ThudoButton(
                        variant: FButtonVariant.outline,
                        size: FButtonSizeVariant.sm,
                        onPress: () => setState(() => _selectedFloorKey = null),
                        child: const Text('查看全部楼层'),
                      ),
                    if (_selectedKind != null)
                      ThudoButton(
                        variant: FButtonVariant.outline,
                        size: FButtonSizeVariant.sm,
                        onPress: () => setState(() => _selectedKind = null),
                        child: const Text('查看全部设备类型'),
                      ),
                    if (widget.onlyIdle)
                      ThudoButton(
                        variant: FButtonVariant.outline,
                        size: FButtonSizeVariant.sm,
                        onPress: () => widget.onToggleOnlyIdle(false),
                        child: const Text('查看全部状态'),
                      ),
                  ],
                ),
              ],
            ),
          )
        else
          for (var i = 0; i < filteredGroups.length; i++) ...[
            if (i > 0) const SizedBox(height: 16),
            _LaundryFloorSection(group: filteredGroups[i]),
          ],
      ],
    );
  }
}

class _LaundryBuildingOverviewCard extends StatelessWidget {
  const _LaundryBuildingOverviewCard({
    required this.groups,
    required this.selectedFloorKey,
    required this.onSelectFloor,
    required this.idle,
    required this.working,
    required this.total,
    required this.onlyIdle,
    required this.onToggleOnlyIdle,
    required this.timestamp,
    required this.tokens,
    required this.colors,
  });

  final List<_LaundryFloorGroup> groups;
  final String? selectedFloorKey;
  final ValueChanged<String?> onSelectFloor;
  final int idle;
  final int working;
  final int total;
  final bool onlyIdle;
  final ValueChanged<bool> onToggleOnlyIdle;
  final String? timestamp;
  final ThudoThemeExtension tokens;
  final OverviewColors colors;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final idleRatio = total == 0 ? 0.0 : (idle / total).clamp(0.0, 1.0);
    final workingRatio = total == 0 ? 0.0 : (working / total).clamp(0.0, 1.0);

    return ThudoSurface(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Container(
                    key: const ValueKey('laundry-summary-badge'),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: colors.primarySoft,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      '空闲 $idle / 运行中 $working / 总计 $total',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: colors.primary,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              if (timestamp != null) ...[
                Text(
                  timestamp!,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(width: 8),
              ],
              ThudoFilterPill(
                key: const ValueKey('laundry-only-idle-filter'),
                label: '仅看空闲',
                selected: onlyIdle,
                onPressed: () => onToggleOnlyIdle(!onlyIdle),
              ),
            ],
          ),
          const SizedBox(height: 8),
          ThudoCardGrid(
            minCardWidth: 86,
            maxColumns: 3,
            gap: 8,
            equalHeights: true,
            children: [
              _LaundryMetricGaugeTile(
                label: '空闲',
                value: idle,
                ratio: idleRatio,
                color: tokens.success,
              ),
              _LaundryMetricGaugeTile(
                label: '使用中',
                value: working,
                ratio: workingRatio,
                color: tokens.warning,
              ),
              _LaundryMetricGaugeTile(
                label: '已读取',
                value: total,
                ratio: total > 0 ? 1.0 : 0.0,
                color: scheme.primary,
              ),
            ],
          ),
          if (groups.isNotEmpty) ...[
            const SizedBox(height: 8),
            _DormitoryFloorElevationStrip(
              groups: groups,
              selectedFloorKey: selectedFloorKey,
              onSelectFloor: onSelectFloor,
            ),
          ],
        ],
      ),
    );
  }
}

class _LaundryMetricGaugeTile extends StatelessWidget {
  const _LaundryMetricGaugeTile({
    required this.label,
    required this.value,
    required this.ratio,
    required this.color,
  });

  final String label;
  final int value;
  final double ratio;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: scheme.outlineVariant.withValues(alpha: 0.7)),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(10, 7, 10, 7),
        child: Row(
          children: [
            SizedBox(
              width: 28,
              height: 28,
              child: CustomPaint(
                painter: _MiniRingGaugePainter(
                  progress: ratio,
                  color: color,
                  trackColor: color.withValues(alpha: 0.16),
                ),
                child: Center(
                  child: Container(
                    width: 6,
                    height: 6,
                    decoration: BoxDecoration(
                      color: color,
                      shape: BoxShape.circle,
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    '$value',
                    style: theme.textTheme.titleMedium?.copyWith(
                      color: color,
                      fontWeight: FontWeight.w800,
                      height: 1.05,
                    ),
                  ),
                  const SizedBox(height: 1),
                  Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DormitoryFloorElevationStrip extends StatelessWidget {
  const _DormitoryFloorElevationStrip({
    required this.groups,
    required this.selectedFloorKey,
    required this.onSelectFloor,
  });

  final List<_LaundryFloorGroup> groups;
  final String? selectedFloorKey;
  final ValueChanged<String?> onSelectFloor;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final tokens = ThudoThemeExtension.of(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: scheme.outlineVariant.withValues(alpha: 0.7)),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(10, 7, 10, 7),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  Icons.apartment_rounded,
                  size: 15,
                  color: scheme.primary,
                ),
                const SizedBox(width: 6),
                Text(
                  '楼层分布视图',
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: scheme.onSurfaceVariant,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const Spacer(),
                if (selectedFloorKey != null)
                  ThudoTappable(
                    onTap: () => onSelectFloor(null),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 2,
                      ),
                      child: Text(
                        '显示全部楼层',
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: scheme.primary,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 6),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  _FloorElevationChip(
                    badge: '全部',
                    subtitle: '${groups.length} 层',
                    selected: selectedFloorKey == null,
                    dots: const [],
                    onTap: () => onSelectFloor(null),
                  ),
                  for (final group in groups) ...[
                    const SizedBox(width: 8),
                    _FloorElevationChip(
                      badge: group.floor.badge,
                      subtitle: '${group.idleCount}/${group.machines.length} 可用',
                      selected: selectedFloorKey == group.floor.key,
                      dots: [
                        for (final m in group.machines.take(8))
                          switch (m.status) {
                            sdk.LaundryStatus.idle => tokens.success,
                            sdk.LaundryStatus.working => tokens.warning,
                            sdk.LaundryStatus.error ||
                            sdk.LaundryStatus.offline => tokens.danger,
                            _ => scheme.outline,
                          },
                      ],
                      onTap: () => onSelectFloor(
                        selectedFloorKey == group.floor.key
                            ? null
                            : group.floor.key,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _FloorElevationChip extends StatelessWidget {
  const _FloorElevationChip({
    required this.badge,
    required this.subtitle,
    required this.selected,
    required this.dots,
    required this.onTap,
  });

  final String badge;
  final String subtitle;
  final bool selected;
  final List<Color> dots;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Material(
      color: selected
          ? scheme.primaryContainer.withValues(alpha: 0.72)
          : scheme.surfaceContainerLow,
      borderRadius: BorderRadius.circular(11),
      child: InkWell(
        borderRadius: BorderRadius.circular(11),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(11),
            border: Border.all(
              color: selected
                  ? scheme.primary.withValues(alpha: 0.65)
                  : scheme.outlineVariant.withValues(alpha: 0.65),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    badge,
                    style: theme.textTheme.labelLarge?.copyWith(
                      fontWeight: FontWeight.w800,
                      color: selected
                          ? scheme.onPrimaryContainer
                          : scheme.onSurface,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    subtitle,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: selected
                          ? scheme.onPrimaryContainer.withValues(alpha: 0.85)
                          : scheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
              if (dots.isNotEmpty) ...[
                const SizedBox(height: 5),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (var i = 0; i < dots.length; i++) ...[
                      if (i > 0) const SizedBox(width: 3),
                      Container(
                        width: 6,
                        height: 6,
                        decoration: BoxDecoration(
                          color: dots[i],
                          shape: BoxShape.circle,
                        ),
                      ),
                    ],
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _LaundryFloorSection extends StatelessWidget {
  const _LaundryFloorSection({required this.group});

  final _LaundryFloorGroup group;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final tokens = ThudoThemeExtension.of(context);
    final idleCount = group.idleCount;
    final hasIdle = idleCount > 0;
    final roomHint = group.roomNames.isEmpty
        ? group.floor.label
        : group.roomNames.join(' · ');

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 5,
                ),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [
                      scheme.primary,
                      scheme.primary.withValues(alpha: 0.8),
                    ],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: BorderRadius.circular(9),
                  boxShadow: [
                    BoxShadow(
                      color: scheme.primary.withValues(alpha: 0.22),
                      blurRadius: 6,
                      offset: const Offset(0, 2),
                    ),
                  ],
                ),
                child: Text(
                  group.floor.badge,
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: scheme.onPrimary,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.4,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  roomHint,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                decoration: BoxDecoration(
                  color: (hasIdle ? tokens.success : tokens.warning).withValues(
                    alpha: 0.13,
                  ),
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(
                    color: (hasIdle ? tokens.success : tokens.warning)
                        .withValues(alpha: 0.28),
                  ),
                ),
                child: Text(
                  hasIdle
                      ? '$idleCount 台可用 / ${group.machines.length}'
                      : '全忙 · ${group.machines.length} 台',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: hasIdle ? tokens.success : tokens.warning,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
        ),
        ThudoCardGrid(
          minCardWidth: 196,
          maxColumns: 3,
          gap: 12,
          equalHeights: true,
          children: [
            for (final machine in group.machines)
              _SkeuomorphicWasherTile(machine: machine),
          ],
        ),
      ],
    );
  }
}

enum _WasherApplianceKind { washer, dryer, shoeWasher }

_WasherApplianceKind _resolveApplianceKind(sdk.LaundryMachine machine) {
  final text = '${machine.kind} ${machine.name}'.toLowerCase();
  if (text.contains('烘') || text.contains('dry')) {
    return _WasherApplianceKind.dryer;
  }
  if (text.contains('鞋') || text.contains('shoe')) {
    return _WasherApplianceKind.shoeWasher;
  }
  return _WasherApplianceKind.washer;
}

class _SkeuomorphicWasherTile extends StatelessWidget {
  const _SkeuomorphicWasherTile({required this.machine});

  final sdk.LaundryMachine machine;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final statusColor = _machineColor(context, machine.status);
    final kind = _resolveApplianceKind(machine);
    final title = machine.name.trim().isEmpty ? machine.kind : machine.name;
    final isWorking = machine.status == sdk.LaundryStatus.working;
    final eta = machine.etaMinutes;
    final progress = isWorking
        ? eta == null
              ? 0.55
              : (1.0 - (eta / 60.0)).clamp(0.12, 0.94)
        : machine.status == sdk.LaundryStatus.idle
        ? 1.0
        : 0.0;

    final bodyGradient = LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: isDark
          ? [scheme.surfaceContainerHigh, scheme.surfaceContainer]
          : [Colors.white, scheme.surfaceContainerLow],
    );

    final consoleBg = isDark
        ? scheme.surfaceContainerHighest.withValues(alpha: 0.72)
        : scheme.surfaceContainer.withValues(alpha: 0.85);

    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: bodyGradient,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: machine.status == sdk.LaundryStatus.idle
              ? statusColor.withValues(alpha: 0.35)
              : scheme.outlineVariant.withValues(alpha: 0.8),
          width: machine.status == sdk.LaundryStatus.idle ? 1.25 : 1,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.24 : 0.05),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(17),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Appliance top control console
            Container(
              color: consoleBg,
              padding: const EdgeInsets.fromLTRB(12, 9, 10, 9),
              child: Row(
                children: [
                  // Tactile detergent drawer / LED indicator
                  Container(
                    width: 8,
                    height: 8,
                    decoration: BoxDecoration(
                      color: statusColor,
                      shape: BoxShape.circle,
                      boxShadow: [
                        BoxShadow(
                          color: statusColor.withValues(alpha: 0.55),
                          blurRadius: 6,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 7),
                  Expanded(
                    child: Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  _LaundryStatusPill(status: machine.status),
                ],
              ),
            ),
            Divider(
              height: 1,
              thickness: 1,
              color: scheme.outlineVariant.withValues(alpha: 0.45),
            ),
            // Skeuomorphic circular drum porthole
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 14, 12, 12),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  SizedBox(
                    width: 88,
                    height: 88,
                    child: CustomPaint(
                      painter: _WasherDrumPainter(
                        status: machine.status,
                        kind: kind,
                        accent: statusColor,
                        progress: progress,
                        isDark: isDark,
                        surfaceColor: scheme.surfaceContainerLowest,
                        bezelColor: isDark
                            ? const Color(0xFF474258)
                            : const Color(0xFFD6D1E2),
                      ),
                      child: Center(
                        child: isWorking && eta != null
                            ? Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    '$eta',
                                    style: theme.textTheme.titleMedium
                                        ?.copyWith(
                                          color: Colors.white,
                                          fontWeight: FontWeight.w800,
                                          height: 1.0,
                                        ),
                                  ),
                                  Text(
                                    '分钟',
                                    style: theme.textTheme.labelSmall?.copyWith(
                                      color: Colors.white.withValues(
                                        alpha: 0.88,
                                      ),
                                      fontSize: 10,
                                    ),
                                  ),
                                ],
                              )
                            : Icon(
                                switch (machine.status) {
                                  sdk.LaundryStatus.idle =>
                                    kind == _WasherApplianceKind.dryer
                                        ? Icons.wb_sunny_outlined
                                        : kind ==
                                              _WasherApplianceKind.shoeWasher
                                        ? Icons.cleaning_services_outlined
                                        : Icons.check_rounded,
                                  sdk.LaundryStatus.working =>
                                    Icons.autorenew_rounded,
                                  sdk.LaundryStatus.error =>
                                    Icons.warning_amber_rounded,
                                  sdk.LaundryStatus.offline =>
                                    Icons.power_off_rounded,
                                  sdk.LaundryStatus.standby =>
                                    Icons.power_settings_new_rounded,
                                  sdk.LaundryStatus.unknown =>
                                    Icons.help_outline_rounded,
                                },
                                size: 24,
                                color: machine.status == sdk.LaundryStatus.idle
                                    ? statusColor
                                    : Colors.white.withValues(alpha: 0.9),
                              ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    [
                      machine.kind,
                      if (machine.room.trim().isNotEmpty) machine.room.trim(),
                    ].join(' · '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                  if (isWorking && eta != null) ...[
                    const SizedBox(height: 3),
                    Text(
                      '约 $eta 分钟结束',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: statusColor,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _WasherDrumPainter extends CustomPainter {
  const _WasherDrumPainter({
    required this.status,
    required this.kind,
    required this.accent,
    required this.progress,
    required this.isDark,
    required this.surfaceColor,
    required this.bezelColor,
  });

  final sdk.LaundryStatus status;
  final _WasherApplianceKind kind;
  final Color accent;
  final double progress;
  final bool isDark;
  final Color surfaceColor;
  final Color bezelColor;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final outerRadius = math.min(size.width, size.height) / 2 - 2;
    final innerRadius = outerRadius - 8.5;

    // Outer metallic bezel with subtle gradient
    final bezelPaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [
          bezelColor.withValues(alpha: isDark ? 0.95 : 1.0),
          bezelColor.withValues(alpha: isDark ? 0.45 : 0.65),
        ],
      ).createShader(Rect.fromCircle(center: center, radius: outerRadius));
    canvas.drawCircle(center, outerRadius, bezelPaint);

    // Status progress ring around bezel
    final trackPaint = Paint()
      ..color = accent.withValues(alpha: 0.16)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3.2;
    canvas.drawCircle(center, outerRadius - 2.5, trackPaint);

    if (progress > 0) {
      final arcPaint = Paint()
        ..color = accent
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3.2
        ..strokeCap = StrokeCap.round;
      canvas.drawArc(
        Rect.fromCircle(center: center, radius: outerRadius - 2.5),
        -math.pi / 2,
        2 * math.pi * progress,
        false,
        arcPaint,
      );
    }

    // Recessed glass porthole interior
    final glassColors = switch (status) {
      sdk.LaundryStatus.idle => [
        isDark ? const Color(0xFF1A2825) : const Color(0xFFEAF7F1),
        isDark ? const Color(0xFF101918) : const Color(0xFFD6EFE4),
      ],
      sdk.LaundryStatus.working =>
        kind == _WasherApplianceKind.dryer
            ? const [Color(0xFFB85D19), Color(0xFF6B2A0E)]
            : kind == _WasherApplianceKind.shoeWasher
            ? const [Color(0xFF1B5B7A), Color(0xFF0E344B)]
            : const [Color(0xFF18688C), Color(0xFF0E3852)],
      sdk.LaundryStatus.error || sdk.LaundryStatus.offline => const [
        Color(0xFF4F2326),
        Color(0xFF2B1416),
      ],
      _ => [
        isDark ? const Color(0xFF252230) : const Color(0xFF3E3A4D),
        isDark ? const Color(0xFF171520) : const Color(0xFF282534),
      ],
    };

    final glassPaint = Paint()
      ..shader = RadialGradient(
        center: const Alignment(-0.25, -0.3),
        radius: 0.95,
        colors: glassColors,
      ).createShader(Rect.fromCircle(center: center, radius: innerRadius));
    canvas.drawCircle(center, innerRadius, glassPaint);

    // Clip interior details to porthole circle
    canvas.save();
    canvas.clipPath(
      Path()..addOval(Rect.fromCircle(center: center, radius: innerRadius)),
    );

    if (status == sdk.LaundryStatus.working) {
      // Water / heat wave layers inside drum
      final waveColor = kind == _WasherApplianceKind.dryer
          ? const Color(0xFFFFB74D)
          : const Color(0xFF67D4F5);
      final wavePath = Path()
        ..moveTo(center.dx - innerRadius, center.dy + 6)
        ..quadraticBezierTo(
          center.dx - innerRadius * 0.4,
          center.dy - 4,
          center.dx,
          center.dy + 5,
        )
        ..quadraticBezierTo(
          center.dx + innerRadius * 0.45,
          center.dy + 14,
          center.dx + innerRadius,
          center.dy + 3,
        )
        ..lineTo(center.dx + innerRadius, center.dy + innerRadius)
        ..lineTo(center.dx - innerRadius, center.dy + innerRadius)
        ..close();
      canvas.drawPath(
        wavePath,
        Paint()..color = waveColor.withValues(alpha: 0.28),
      );

      final wavePath2 = Path()
        ..moveTo(center.dx - innerRadius, center.dy + 13)
        ..quadraticBezierTo(
          center.dx - innerRadius * 0.35,
          center.dy + 20,
          center.dx + 4,
          center.dy + 11,
        )
        ..quadraticBezierTo(
          center.dx + innerRadius * 0.5,
          center.dy + 4,
          center.dx + innerRadius,
          center.dy + 14,
        )
        ..lineTo(center.dx + innerRadius, center.dy + innerRadius)
        ..lineTo(center.dx - innerRadius, center.dy + innerRadius)
        ..close();
      canvas.drawPath(
        wavePath2,
        Paint()..color = waveColor.withValues(alpha: 0.22),
      );
    } else if (status == sdk.LaundryStatus.idle) {
      // Subtle drum perforation dots for realism
      final dotPaint = Paint()..color = accent.withValues(alpha: 0.18);
      for (var i = 0; i < 8; i++) {
        final angle = i * math.pi / 4;
        final dx = center.dx + math.cos(angle) * (innerRadius * 0.68);
        final dy = center.dy + math.sin(angle) * (innerRadius * 0.68);
        canvas.drawCircle(Offset(dx, dy), 1.8, dotPaint);
      }
    }

    // Specular glass highlight arc on top-left
    final highlightPaint = Paint()
      ..color = Colors.white.withValues(
        alpha: status == sdk.LaundryStatus.idle && !isDark ? 0.55 : 0.22,
      )
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3.0
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(
      Rect.fromCircle(center: center, radius: innerRadius - 5),
      -math.pi * 0.82,
      math.pi * 0.42,
      false,
      highlightPaint,
    );

    canvas.restore();

    // Inner dark rim seal
    canvas.drawCircle(
      center,
      innerRadius,
      Paint()
        ..color = Colors.black.withValues(alpha: isDark ? 0.45 : 0.16)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4,
    );
  }

  @override
  bool shouldRepaint(covariant _WasherDrumPainter oldDelegate) =>
      oldDelegate.status != status ||
      oldDelegate.kind != kind ||
      oldDelegate.accent != accent ||
      oldDelegate.progress != progress ||
      oldDelegate.isDark != isDark ||
      oldDelegate.bezelColor != bezelColor;
}

class _MiniRingGaugePainter extends CustomPainter {
  const _MiniRingGaugePainter({
    required this.progress,
    required this.color,
    required this.trackColor,
  });

  final double progress;
  final Color color;
  final Color trackColor;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = math.min(size.width, size.height) / 2 - 2.5;
    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..color = trackColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3.5,
    );
    if (progress > 0) {
      canvas.drawArc(
        Rect.fromCircle(center: center, radius: radius),
        -math.pi / 2,
        2 * math.pi * progress.clamp(0.0, 1.0),
        false,
        Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3.5
          ..strokeCap = StrokeCap.round,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _MiniRingGaugePainter oldDelegate) =>
      oldDelegate.progress != progress ||
      oldDelegate.color != color ||
      oldDelegate.trackColor != trackColor;
}

class _LaundryStatusPill extends StatelessWidget {
  const _LaundryStatusPill({required this.status});

  final sdk.LaundryStatus status;

  @override
  Widget build(BuildContext context) {
    final color = _machineColor(context, status);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3.5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.13),
        borderRadius: BorderRadius.circular(99),
        border: Border.all(color: color.withValues(alpha: 0.25)),
      ),
      child: Text(
        _machineLabel(status),
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
          color: color,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

class _PartialLaundryNotice extends StatelessWidget {
  const _PartialLaundryNotice();

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Material(
      color: Theme.of(context).colorScheme.tertiaryContainer,
      borderRadius: BorderRadius.circular(14),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(
          children: [
            const Icon(Icons.info_outline_rounded),
            const SizedBox(width: 10),
            Expanded(child: Text('部分设备状态暂时无法读取，下面显示已取得的结果。')),
          ],
        ),
      ),
    ),
  );
}

class _LaundryLoadingCard extends StatelessWidget {
  const _LaundryLoadingCard({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) => ThudoSurface(
    padding: const EdgeInsets.all(28),
    child: Column(
      children: [
        const ThudoActivityIndicator(size: 24),
        const SizedBox(height: 14),
        Text(label),
      ],
    ),
  );
}

class _LaundryErrorCard extends StatelessWidget {
  const _LaundryErrorCard({
    required this.message,
    required this.onRetry,
    required this.onEditLocation,
  });

  final String message;
  final VoidCallback onRetry;
  final VoidCallback onEditLocation;

  @override
  Widget build(BuildContext context) => ThudoSurface(
    padding: const EdgeInsets.all(22),
    child: Column(
      children: [
        const Icon(Icons.cloud_off_outlined, size: 30),
        const SizedBox(height: 8),
        Text(message, textAlign: TextAlign.center),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          children: [
            ThudoButton(
              variant: FButtonVariant.outline,
              size: FButtonSizeVariant.sm,
              onPress: onEditLocation,
              prefix: const Icon(Icons.tune_rounded, size: 16),
              child: const Text('检查默认楼栋'),
            ),
            ThudoButton(
              variant: FButtonVariant.primary,
              size: FButtonSizeVariant.sm,
              onPress: onRetry,
              prefix: const Icon(Icons.refresh_rounded, size: 16),
              child: const Text('重试'),
            ),
          ],
        ),
      ],
    ),
  );
}

class _LocationPrompt extends StatelessWidget {
  const _LocationPrompt({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => ThudoSurface(
    padding: const EdgeInsets.fromLTRB(24, 28, 24, 26),
    child: Column(
      children: [
        const Icon(Icons.add_location_alt_outlined, size: 34),
        const SizedBox(height: 10),
        Text('先设置常用洗衣楼栋', style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 6),
        const Text('选择楼栋后，即可一起查看这栋楼内的洗衣设备。', textAlign: TextAlign.center),
        const SizedBox(height: 14),
        ThudoButton(
          variant: FButtonVariant.primary,
          size: FButtonSizeVariant.sm,
          onPress: onTap,
          prefix: const Icon(Icons.tune_rounded, size: 16),
          child: const Text('设置默认楼栋'),
        ),
      ],
    ),
  );
}

String _laundryErrorMessage(Object error) => switch (error) {
  LaundryLocationNoLongerAvailable() => '默认洗衣楼已不在服务商目录中，请重新选择楼栋。',
  LaundryLocationNotConfigured() => '还没有设置默认洗衣楼栋。',
  _ => '暂时无法读取洗衣设备状态，请检查网络或稍后重试。',
};

String _machineLabel(sdk.LaundryStatus status) => switch (status) {
  sdk.LaundryStatus.idle => '空闲',
  sdk.LaundryStatus.working => '使用中',
  sdk.LaundryStatus.error => '故障',
  sdk.LaundryStatus.offline => '离线',
  sdk.LaundryStatus.standby => '待机',
  sdk.LaundryStatus.unknown => '状态未知',
};

Color _machineColor(BuildContext context, sdk.LaundryStatus status) {
  final scheme = Theme.of(context).colorScheme;
  final tokens = ThudoThemeExtension.of(context);
  return switch (status) {
    sdk.LaundryStatus.idle => tokens.success,
    sdk.LaundryStatus.working => tokens.warning,
    sdk.LaundryStatus.error || sdk.LaundryStatus.offline => tokens.danger,
    sdk.LaundryStatus.standby => scheme.secondary,
    sdk.LaundryStatus.unknown => scheme.onSurfaceVariant,
  };
}
