import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:thudo/core/core.dart' hide ThudoColors;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:path_provider/path_provider.dart';
import 'package:thukit/laundry.dart' as sdk;

import '../../data/campus_clock.dart';
import '../../data/laundry_read.dart';
import '../../data/residence_preferences.dart';
import '../../state/residence_preferences_controller.dart';
import '../../state/thukit_laundry_controller.dart';
import '../overview/overview_theme.dart';
import '../overview/widgets/residence_settings_dialog.dart';

/// Persists starred laundry buildings to a JSON file in the application
/// support directory provided by `path_provider`.
class LaundryFavoriteBuildingsStore {
  const LaundryFavoriteBuildingsStore({this.directoryProvider});

  final Future<Directory> Function()? directoryProvider;

  static const String fileName = 'laundry_favorite_buildings.json';

  Future<File?> _resolveFile() async {
    if (kIsWeb) return null;
    try {
      final dir = directoryProvider != null
          ? await directoryProvider!()
          : await getApplicationSupportDirectory();
      return File('${dir.path}${Platform.pathSeparator}$fileName');
    } on Object {
      return null;
    }
  }

  Future<List<LaundryBuildingPreference>> load() async {
    try {
      final file = await _resolveFile();
      if (file == null || !await file.exists()) return const [];
      final raw = await file.readAsString();
      final decoded = jsonDecode(raw);
      final list = decoded is Map
          ? decoded['favorites']
          : decoded is List
          ? decoded
          : null;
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
      final file = await _resolveFile();
      if (file == null) return;
      await file.parent.create(recursive: true);
      final payload = jsonEncode({
        'favorites': [for (final item in favorites) item.toJson()],
      });
      await file.writeAsString(payload);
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
            constraints: const BoxConstraints(maxWidth: 920),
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
                padding: const EdgeInsets.fromLTRB(20, 18, 20, 32),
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
                      const SizedBox(height: 12),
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
                      const SizedBox(height: 10),
                      _LaundryFavoritesBar(
                        favorites: _favorites,
                        activeBuilding: currentBuilding,
                        onSelect: (building) =>
                            _selectBuilding(preferences, building),
                        onRemove: _toggleFavorite,
                      ),
                    ],
                    const SizedBox(height: 14),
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
    padding: const EdgeInsets.fromLTRB(22, 19, 14, 19),
    child: Row(
      children: [
        DecoratedBox(
          decoration: BoxDecoration(
            color: ThudoColors.of(context).primarySoft,
            borderRadius: BorderRadius.circular(15),
          ),
          child: SizedBox.square(
            dimension: 48,
            child: Icon(
              Icons.local_laundry_service_outlined,
              color: ThudoColors.of(context).primary,
            ),
          ),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                building.buildingName,
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 3),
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
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.push_pin_outlined, size: 16, color: colors.amber),
              const SizedBox(width: 6),
              Text(
                '常用楼宇（已置顶）',
                style: Theme.of(context).textTheme.labelMedium?.copyWith(
                  color: colors.muted,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final building in favorites)
                InputChip(
                  key: ValueKey(
                    'laundry-fav-chip-${_laundryBuildingKey(building)}',
                  ),
                  avatar: Icon(
                    Icons.star_rounded,
                    size: 16,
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
  late List<LaundryBuildingPreference> _favorites;

  @override
  void initState() {
    super.initState();
    _favorites = [...widget.initialFavorites];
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

    return ThudoDialog(
      title: const Text('常用楼宇与收藏'),
      body: SizedBox(
        width: 440,
        height: 420,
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
            return ListView.builder(
              itemCount: sorted.length,
              itemBuilder: (context, index) {
                final item = sorted[index];
                final fav = _isFavorite(item);
                return ThudoTile(
                  title: Text(item.buildingName),
                  selected: activeKey == _laundryBuildingKey(item),
                  suffix: ThudoIconButton(
                    tooltip: fav ? '取消收藏' : '收藏并置顶',
                    onPressed: () => _toggle(item),
                    icon: Icon(
                      fav ? Icons.star_rounded : Icons.star_border_rounded,
                      color: fav ? colors.amber : colors.muted,
                    ),
                  ),
                  onTap: () async {
                    await widget.onSelectBuilding(item);
                    if (context.mounted) Navigator.of(context).pop();
                  },
                );
              },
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

class _LaundryReportView extends StatelessWidget {
  const _LaundryReportView({
    required this.report,
    required this.onlyIdle,
    required this.onToggleOnlyIdle,
  });

  final sdk.LaundryRoomsReport report;
  final bool onlyIdle;
  final ValueChanged<bool> onToggleOnlyIdle;

  @override
  Widget build(BuildContext context) {
    final machines = report.rooms.expand((room) => room.machines).toList();
    final idle = machines
        .where((machine) => machine.status == sdk.LaundryStatus.idle)
        .length;
    final working = machines
        .where((machine) => machine.status == sdk.LaundryStatus.working)
        .length;
    final visibleMachines = onlyIdle
        ? machines
              .where((machine) => machine.status == sdk.LaundryStatus.idle)
              .toList(growable: false)
        : machines;
    final timestamp = report.fetchedAt == null
        ? null
        : DateFormat('M月d日 HH:mm').format(campusWallTime(report.fetchedAt!));
    final scheme = Theme.of(context).colorScheme;
    final colors = ThudoColors.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 10,
          runSpacing: 8,
          children: [
            Container(
              key: const ValueKey('laundry-summary-badge'),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(
                color: colors.primarySoft,
                borderRadius: BorderRadius.circular(999),
              ),
              child: Text(
                '空闲 $idle / 运行中 $working / 总计 ${machines.length}',
                style: Theme.of(context).textTheme.labelMedium?.copyWith(
                  color: colors.primary,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            ThudoFilterPill(
              key: const ValueKey('laundry-only-idle-filter'),
              label: '仅看空闲',
              selected: onlyIdle,
              onPressed: () => onToggleOnlyIdle(!onlyIdle),
            ),
          ],
        ),
        const SizedBox(height: 12),
        ThudoCardGrid(
          minCardWidth: 80,
          maxColumns: 3,
          gap: 10,
          children: [
            _LaundryMetric(label: '空闲', value: idle, color: scheme.primary),
            _LaundryMetric(label: '使用中', value: working, color: scheme.primary),
            _LaundryMetric(
              label: '已读取',
              value: machines.length,
              color: scheme.onSurface,
            ),
          ],
        ),
        const SizedBox(height: 16),
        if (report.failedCategories.isNotEmpty) const _PartialLaundryNotice(),
        if (machines.isEmpty)
          const ThudoSurface(
            padding: EdgeInsets.all(24),
            child: Text('暂未取得设备信息，请稍后刷新。'),
          )
        else if (visibleMachines.isEmpty)
          ThudoSurface(
            padding: const EdgeInsets.all(24),
            child: Column(
              children: [
                const Text('当前楼宇暂无空闲设备'),
                const SizedBox(height: 10),
                ThudoButton(
                  variant: FButtonVariant.outline,
                  size: FButtonSizeVariant.sm,
                  onPress: () => onToggleOnlyIdle(false),
                  child: const Text('查看全部设备'),
                ),
              ],
            ),
          )
        else
          ThudoCardGrid(
            minCardWidth: 280,
            maxColumns: 3,
            gap: 12,
            children: [
              for (final machine in visibleMachines)
                _LaundryMachineCard(machine: machine),
            ],
          ),
        const SizedBox(height: 16),
        Text(
          timestamp == null
              ? '设备状态来自洗衣服务，部分来源未提供更新时间。'
              : '设备状态 · $timestamp 更新（北京时间）',
          style: Theme.of(
            context,
          ).textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
        ),
      ],
    );
  }
}

class _LaundryMetric extends StatelessWidget {
  const _LaundryMetric({
    required this.label,
    required this.value,
    required this.color,
  });

  final String label;
  final int value;
  final Color color;

  @override
  Widget build(BuildContext context) => ThudoSurface(
    padding: const EdgeInsets.fromLTRB(16, 15, 16, 15),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '$value',
          style: Theme.of(context).textTheme.headlineSmall?.copyWith(
            color: color,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 2),
        Text(label, style: Theme.of(context).textTheme.bodySmall),
      ],
    ),
  );
}

class _LaundryMachineCard extends StatelessWidget {
  const _LaundryMachineCard({required this.machine});
  final sdk.LaundryMachine machine;

  @override
  Widget build(BuildContext context) => ThudoSurface(
    padding: const EdgeInsets.all(16),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Icon(
              _machineIcon(machine.status),
              color: _machineColor(context, machine.status),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                machine.name.trim().isEmpty ? machine.kind : machine.name,
                style: Theme.of(context).textTheme.titleSmall,
              ),
            ),
            const SizedBox(width: 8),
            _LaundryStatusPill(status: machine.status),
          ],
        ),
        const SizedBox(height: 10),
        Text(
          [
            machine.kind,
            if (machine.room.trim().isNotEmpty) machine.room,
          ].join(' · '),
          style: Theme.of(context).textTheme.bodySmall,
        ),
        if (machine.status == sdk.LaundryStatus.working &&
            machine.etaMinutes != null) ...[
          const SizedBox(height: 6),
          Text(
            '约 ${machine.etaMinutes} 分钟结束',
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ],
      ],
    ),
  );
}

class _LaundryStatusPill extends StatelessWidget {
  const _LaundryStatusPill({required this.status});

  final sdk.LaundryStatus status;

  @override
  Widget build(BuildContext context) {
    final color = _machineColor(context, status);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(99),
      ),
      child: Text(
        _machineLabel(status),
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
          color: color,
          fontWeight: FontWeight.w600,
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

IconData _machineIcon(sdk.LaundryStatus status) => switch (status) {
  sdk.LaundryStatus.idle => Icons.check_circle_outline_rounded,
  sdk.LaundryStatus.working => Icons.autorenew_rounded,
  sdk.LaundryStatus.error => Icons.warning_amber_rounded,
  sdk.LaundryStatus.offline => Icons.power_off_outlined,
  sdk.LaundryStatus.standby => Icons.power_outlined,
  sdk.LaundryStatus.unknown => Icons.help_outline_rounded,
};

Color _machineColor(BuildContext context, sdk.LaundryStatus status) {
  final scheme = Theme.of(context).colorScheme;
  return switch (status) {
    sdk.LaundryStatus.idle => scheme.primary,
    sdk.LaundryStatus.working => ThudoColors.of(context).amber,
    sdk.LaundryStatus.error || sdk.LaundryStatus.offline => scheme.error,
    sdk.LaundryStatus.standby => scheme.secondary,
    sdk.LaundryStatus.unknown => scheme.onSurfaceVariant,
  };
}
