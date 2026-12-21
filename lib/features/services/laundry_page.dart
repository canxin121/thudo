import 'dart:async';
import 'dart:io';

import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:thudo/core/core.dart' hide ThudoColors;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:thukit/core.dart' show ThuKitException;
import 'package:thukit/laundry.dart' as sdk;

import '../../data/laundry_read.dart';
import '../../data/residence_preferences.dart';
import '../../data/thukit_failure.dart';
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

  Future<void> _refreshLaundry() async {
    ref.invalidate(preferredLaundryRoomsProvider);
    try {
      await ref.read(preferredLaundryRoomsProvider.future);
      notifyLaundrySyncFromProvider();
    } on Object {
      // Error state is rendered by the provider watcher.
    }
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
    await _refreshLaundry();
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
              : () => unawaited(_refreshLaundry()),
          icon: const Icon(Icons.refresh_rounded),
        ),
      ],
      child: SafeArea(
        top: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1120),
            child: RefreshIndicator(
              onRefresh: _refreshLaundry,
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 24),
                children: [
                  if (location.isLoading && !location.hasValue)
                    const ThudoLaundryGridSkeleton()
                  else if (location.hasError && !location.hasValue)
                    _LaundryErrorCard(
                      message: '已保存的位置暂时无法读取，请重试或重新设置默认楼栋。',
                      onRetry: () =>
                          ref.invalidate(residencePreferencesProvider),
                      onEditLocation: () => _editLocation(context, preferences),
                    )
                  else if (!preferences.hasLaundryBuilding) ...[
                    ThudoAnimatedReveal(
                      visible: _favorites.isNotEmpty,
                      child: Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: _LaundryFavoritesBar(
                          favorites: _favorites,
                          activeBuilding: null,
                          onSelect: (building) =>
                              _selectBuilding(preferences, building),
                          onRemove: _toggleFavorite,
                        ),
                      ),
                    ),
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
                    ThudoAnimatedReveal(
                      visible: _favorites.isNotEmpty,
                      child: Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: _LaundryFavoritesBar(
                          favorites: _favorites,
                          activeBuilding: currentBuilding,
                          onSelect: (building) =>
                              _selectBuilding(preferences, building),
                          onRemove: _toggleFavorite,
                        ),
                      ),
                    ),
                    const SizedBox(height: 6),
                    ThudoFixedProgressSlot(
                      active: report.isLoading && report.hasValue,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    const SizedBox(height: 4),
                    report.when(
                      skipLoadingOnRefresh: true,
                      skipLoadingOnReload: true,
                      loading: () => const ThudoLaundryGridSkeleton(),
                      error: (error, _) => _LaundryErrorCard(
                        message: _laundryErrorMessage(error),
                        onRetry: () => unawaited(_refreshLaundry()),
                        onEditLocation: () =>
                            _editLocation(context, preferences),
                      ),
                      data: (value) => value == null
                          ? _LocationPrompt(
                              onTap: () => _editLocation(context, preferences),
                            )
                          : _LaundryReportView(
                              buildingName: currentBuilding.buildingName,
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
  ) async {
    final before = value.laundryBuilding;
    await showThudoDialog<void>(
      context: context,
      builder: (_) => ResidenceSettingsDialog(initialValue: value),
    );
    if (!mounted) return;
    final after = ref.read(residencePreferencesProvider).value?.laundryBuilding;
    if (before != after) {
      try {
        await ref.read(preferredLaundryRoomsProvider.future);
        notifyLaundrySyncFromProvider();
      } on Object {
        // Error state is rendered by the provider watcher.
      }
    }
  }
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
  Widget build(BuildContext context) {
    final dormLabel = dormitory?.label.trim() ?? '';
    final buildingName = building.buildingName.trim();
    final showDormTag =
        dormLabel.isNotEmpty &&
        dormLabel != buildingName &&
        !buildingName.contains(dormLabel);
    final colors = ThudoColors.of(context);
    final theme = Theme.of(context);
    return ThudoSurface(
      padding: const EdgeInsets.fromLTRB(12, 7, 6, 7),
      child: Row(
        children: [
          DecoratedBox(
            decoration: BoxDecoration(
              color: colors.primarySoft,
              borderRadius: BorderRadius.circular(8),
            ),
            child: SizedBox.square(
              dimension: 30,
              child: Icon(
                Icons.local_laundry_service_outlined,
                size: 16,
                color: colors.primary,
              ),
            ),
          ),
          const SizedBox(width: 9),
          Expanded(
            child: Row(
              children: [
                Flexible(
                  child: Text(
                    buildingName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                if (showDormTag) ...[
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      dormLabel,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
          ThudoIconButton(
            key: const ValueKey('laundry-favorite-toggle'),
            tooltip: isFavorite ? '取消收藏常用楼宇' : '收藏为常用楼宇',
            onPressed: onToggleFavorite,
            icon: AnimatedSwitcher(
              duration: ThudoMotion.durationOf(context, ThudoMotion.fast),
              switchInCurve: ThudoMotion.spring,
              switchOutCurve: Curves.easeInCubic,
              transitionBuilder: (child, animation) =>
                  ScaleTransition(scale: animation, child: child),
              child: Icon(
                isFavorite ? Icons.star_rounded : Icons.star_border_rounded,
                key: ValueKey<bool>(isFavorite),
                size: 19,
                color: isFavorite
                    ? colors.amber
                    : theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
        ],
      ),
    );
  }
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
            crossAxisAlignment: WrapCrossAlignment.center,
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
                  label: Text(
                    building.buildingName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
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
          skipLoadingOnRefresh: true,
          skipLoadingOnReload: true,
          loading: () => const SingleChildScrollView(
            child: ThudoListSkeleton(itemCount: 5, dense: true),
          ),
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
                LayoutBuilder(
                  builder: (context, constraints) {
                    final searchField = ThudoTextField(
                      key: const ValueKey('laundry-buildings-search'),
                      controller: _searchController,
                      hint: '搜索楼宇名称（如 紫荆 1 号楼 / 南区）…',
                      prefixIcon: const Icon(Icons.search_rounded, size: 18),
                      onChanged: (value) =>
                          setState(() => _searchQuery = value),
                    );
                    final zonePills = Wrap(
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        for (final zone in _zonePresets)
                          ThudoFilterPill(
                            key: ValueKey('laundry-zone-chip-$zone'),
                            label: zone,
                            selected: _selectedZone == zone,
                            expand: false,
                            onPressed: () =>
                                setState(() => _selectedZone = zone),
                          ),
                      ],
                    );
                    if (constraints.maxWidth >= 720) {
                      return Row(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 360),
                            child: searchField,
                          ),
                          const SizedBox(width: 12),
                          Expanded(child: zonePills),
                        ],
                      );
                    }
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        searchField,
                        const SizedBox(height: 8),
                        zonePills,
                      ],
                    );
                  },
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
    required this.buildingName,
    required this.report,
    required this.onlyIdle,
    required this.onToggleOnlyIdle,
  });

  final String buildingName;
  final sdk.LaundryRoomsReport report;
  final bool onlyIdle;
  final ValueChanged<bool> onToggleOnlyIdle;

  @override
  State<_LaundryReportView> createState() => _LaundryReportViewState();
}

class _LaundryReportViewState extends State<_LaundryReportView> {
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

    final filteredGroups = <_LaundryFloorGroup>[];
    for (final group in allGroups) {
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

    final scheme = Theme.of(context).colorScheme;
    final colors = ThudoColors.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Compact single-row status summary + only-idle toggle
        Row(
          children: [
            Flexible(
              child: Container(
                key: const ValueKey('laundry-summary-badge'),
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 5,
                ),
                decoration: BoxDecoration(
                  color: colors.primarySoft,
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(
                    color: colors.primary.withValues(alpha: 0.2),
                  ),
                ),
                child: Text(
                  '空闲 $idle / 运行中 $working / 总计 ${machines.length}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: colors.primary,
                    fontWeight: FontWeight.w700,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
            ),
            const SizedBox(width: 8),
            ThudoFilterPill(
              key: const ValueKey('laundry-only-idle-filter'),
              label: '仅看空闲',
              selected: widget.onlyIdle,
              onPressed: () => widget.onToggleOnlyIdle(!widget.onlyIdle),
            ),
          ],
        ),
        if (machines.isNotEmpty) ...[
          const SizedBox(height: 8),
          Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 6,
            runSpacing: 6,
            children: [
              ThudoFilterPill(
                key: const ValueKey('laundry-kind-all'),
                label: '全部 (${machines.length})',
                selected: _selectedKind == null,
                expand: false,
                onPressed: () => setState(() => _selectedKind = null),
              ),
              ThudoFilterPill(
                key: const ValueKey('laundry-kind-washer'),
                label: '洗衣机 ($washerCount)',
                selected: _selectedKind == _WasherApplianceKind.washer,
                expand: false,
                onPressed: () => setState(
                  () => _selectedKind = _WasherApplianceKind.washer,
                ),
              ),
              ThudoFilterPill(
                key: const ValueKey('laundry-kind-dryer'),
                label: '烘干机 ($dryerCount)',
                selected: _selectedKind == _WasherApplianceKind.dryer,
                expand: false,
                onPressed: () => setState(
                  () => _selectedKind = _WasherApplianceKind.dryer,
                ),
              ),
              ThudoFilterPill(
                key: const ValueKey('laundry-kind-shoe'),
                label: '洗鞋机 ($shoeWasherCount)',
                selected: _selectedKind == _WasherApplianceKind.shoeWasher,
                expand: false,
                onPressed: () => setState(
                  () => _selectedKind = _WasherApplianceKind.shoeWasher,
                ),
              ),
            ],
          ),
        ],
        const SizedBox(height: 10),
        if (report.failedCategories.isNotEmpty) const _PartialLaundryNotice(),
        if (machines.isEmpty)
          const ThudoSurface(
            padding: EdgeInsets.all(20),
            child: Text('暂未取得设备信息，请稍后刷新。'),
          )
        else if (filteredGroups.isEmpty)
          ThudoSurface(
            padding: const EdgeInsets.all(20),
            child: Column(
              children: [
                Icon(
                  Icons.local_laundry_service_outlined,
                  size: 28,
                  color: scheme.onSurfaceVariant,
                ),
                const SizedBox(height: 6),
                Text(
                  _selectedKind != null
                      ? '当前筛选条件下暂无符合的设备'
                      : '当前楼宇暂无空闲设备',
                ),
                const SizedBox(height: 10),
                if (_selectedKind != null || widget.onlyIdle)
                  Wrap(
                    crossAxisAlignment: WrapCrossAlignment.center,
                    alignment: WrapAlignment.center,
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      if (_selectedKind != null)
                        ThudoButton(
                          variant: FButtonVariant.outline,
                          size: FButtonSizeVariant.sm,
                          mainAxisSize: MainAxisSize.min,
                          onPress: () => setState(() => _selectedKind = null),
                          child: const Text('查看全部设备类型'),
                        ),
                      if (widget.onlyIdle)
                        ThudoButton(
                          variant: FButtonVariant.outline,
                          size: FButtonSizeVariant.sm,
                          mainAxisSize: MainAxisSize.min,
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
            if (i > 0) const SizedBox(height: 12),
            _LaundryFloorSection(
              buildingName: widget.buildingName,
              group: filteredGroups[i],
            ),
          ],
      ],
    );
  }
}

class _LaundryFloorSection extends StatelessWidget {
  const _LaundryFloorSection({
    required this.buildingName,
    required this.group,
  });

  final String buildingName;
  final _LaundryFloorGroup group;

  String _compactRoomLabel() {
    if (group.roomNames.isEmpty) return group.floor.label;
    final prefix = buildingName.trim();
    final cleaned = group.roomNames
        .map((raw) {
          var s = raw.trim();
          if (prefix.isNotEmpty && s.startsWith(prefix)) {
            s = s.substring(prefix.length).replaceFirst(RegExp(r'^[·\s\-/]+'), '');
          }
          return s;
        })
        .where((s) => s.isNotEmpty)
        .toSet()
        .toList(growable: false);
    if (cleaned.isEmpty) return group.floor.label;
    return cleaned.join(' · ');
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final tokens = ThudoThemeExtension.of(context);
    final idleCount = group.idleCount;
    final hasIdle = idleCount > 0;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 7),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: scheme.primary,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  group.floor.badge,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: scheme.onPrimary,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.3,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  _compactRoomLabel(),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelLarge?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                hasIdle
                    ? '$idleCount/${group.machines.length} 空闲'
                    : '全忙 · ${group.machines.length} 台',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: hasIdle ? tokens.success : tokens.warning,
                  fontWeight: FontWeight.w700,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
        ),
        ThudoCardGrid(
          minCardWidth: 168,
          maxColumns: 4,
          gap: 8,
          equalHeights: true,
          children: [
            for (final machine in group.machines)
              _CompactLaundryTile(machine: machine),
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

String _applianceDisplayName(_WasherApplianceKind kind) => switch (kind) {
  _WasherApplianceKind.washer => '洗衣机',
  _WasherApplianceKind.dryer => '烘干机',
  _WasherApplianceKind.shoeWasher => '洗鞋机',
};

IconData _applianceIcon(_WasherApplianceKind kind) => switch (kind) {
  _WasherApplianceKind.washer => Icons.local_laundry_service_outlined,
  _WasherApplianceKind.dryer => Icons.wb_sunny_outlined,
  _WasherApplianceKind.shoeWasher => Icons.cleaning_services_outlined,
};

/// Returns a human-friendly secondary label (e.g. "01 号机") when `machine.name`
/// carries readable Chinese wording; suppresses raw vendor hardware IDs like
/// "465628", "dr10003193", or "wm2000011".
String? _readableMachineSubLabel(
  sdk.LaundryMachine machine,
  String displayName,
) {
  final raw = machine.name.trim();
  if (raw.isEmpty || raw == displayName) return null;
  if (RegExp(r'^[A-Za-z0-9_\-\.#]+$').hasMatch(raw)) {
    return null;
  }
  return raw;
}

class _CompactLaundryTile extends StatelessWidget {
  const _CompactLaundryTile({required this.machine});

  final sdk.LaundryMachine machine;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final statusColor = _machineColor(context, machine.status);
    final kind = _resolveApplianceKind(machine);
    final displayName = _applianceDisplayName(kind);
    final subLabel = _readableMachineSubLabel(machine, displayName);
    final isIdle = machine.status == sdk.LaundryStatus.idle;
    final isWorking = machine.status == sdk.LaundryStatus.working;
    final eta = machine.etaMinutes;

    final double progress;
    if (isIdle) {
      progress = 1.0;
    } else if (isWorking) {
      progress = eta == null ? 0.55 : ((45 - eta) / 45).clamp(0.12, 0.94);
    } else {
      progress = 0.0;
    }

    final statusDetail = switch (machine.status) {
      sdk.LaundryStatus.idle => '立即可用',
      sdk.LaundryStatus.working =>
        eta != null ? '剩 $eta 分钟' : '运行中',
      sdk.LaundryStatus.error => '设备故障',
      sdk.LaundryStatus.standby => '待机中',
      sdk.LaundryStatus.offline => '暂未联网',
      sdk.LaundryStatus.unknown => '状态未知',
    };

    return AnimatedContainer(
      duration: ThudoMotion.durationOf(context, ThudoMotion.normal),
      curve: ThudoMotion.standard,
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: isIdle
              ? statusColor.withValues(alpha: 0.35)
              : scheme.outlineVariant.withValues(alpha: 0.55),
          width: 1,
        ),
      ),
      padding: const EdgeInsets.fromLTRB(11, 9, 11, 9),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            children: [
              Icon(_applianceIcon(kind), size: 15, color: statusColor),
              const SizedBox(width: 5),
              Expanded(
                child: Row(
                  children: [
                    Flexible(
                      child: Text(
                        displayName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    if (subLabel != null) ...[
                      const SizedBox(width: 5),
                      Flexible(
                        child: Text(
                          subLabel,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 6),
              _LaundryStatusPill(status: machine.status),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: Text(
                  statusDetail,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: isWorking || isIdle
                        ? statusColor
                        : scheme.onSurfaceVariant,
                    fontWeight: FontWeight.w700,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
              if (isWorking && eta != null)
                Text(
                  '${(progress * 100).round()}%',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
            ],
          ),
          const SizedBox(height: 6),
          ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: SizedBox(
              height: 5,
              width: double.infinity,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: statusColor.withValues(alpha: 0.14),
                ),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: AnimatedFractionallySizedBox(
                    duration: ThudoMotion.durationOf(
                      context,
                      ThudoMotion.medium,
                    ),
                    curve: ThudoMotion.standard,
                    widthFactor: progress.clamp(0.0, 1.0),
                    heightFactor: 1.0,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: isIdle
                            ? statusColor.withValues(alpha: 0.65)
                            : statusColor,
                        borderRadius: BorderRadius.circular(999),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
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
          crossAxisAlignment: WrapCrossAlignment.center,
          alignment: WrapAlignment.center,
          spacing: 8,
          runSpacing: 8,
          children: [
            ThudoButton(
              variant: FButtonVariant.outline,
              size: FButtonSizeVariant.sm,
              mainAxisSize: MainAxisSize.min,
              onPress: onEditLocation,
              prefix: const Icon(Icons.tune_rounded, size: 16),
              child: const Text('检查默认楼栋'),
            ),
            ThudoButton(
              variant: FButtonVariant.primary,
              size: FButtonSizeVariant.sm,
              mainAxisSize: MainAxisSize.min,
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
        Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(minWidth: 120),
            child: ThudoButton(
              variant: FButtonVariant.primary,
              size: FButtonSizeVariant.sm,
              mainAxisSize: MainAxisSize.min,
              onPress: onTap,
              prefix: const Icon(Icons.tune_rounded, size: 16),
              child: const Text('设置默认楼栋'),
            ),
          ),
        ),
      ],
    ),
  );
}

String _laundryErrorMessage(Object error) => switch (error) {
  LaundryLocationNoLongerAvailable() => '默认洗衣楼已不在服务商目录中，请重新选择楼栋。',
  LaundryLocationNotConfigured() => '还没有设置默认洗衣楼栋。',
  ThuKitFailure() || ThuKitException() => thuKitErrorMessage(error),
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
