import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/core.dart'
    show
        ThudoAnimatedReveal,
        ThudoAnimatedSwitcher,
        ThudoDialog,
        ThudoFixedProgressSlot,
        ThudoIconButton,
        ThudoMotion,
        ThudoSelect,
        ThudoSelectOption,
        ThudoTappable,
        ThudoTextField;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:thukit/core.dart' show ThuKitException;

import '../../../data/residence_catalog.dart';
import '../../../data/residence_preferences.dart';
import '../../../data/thukit_failure.dart';
import '../../../state/campus_auth_controller.dart';
import '../../../state/residence_preferences_controller.dart';
import '../../../state/thukit_laundry_controller.dart';

class ResidenceSettingsDialog extends ConsumerStatefulWidget {
  const ResidenceSettingsDialog({super.key, required this.initialValue});
  final ResidencePreferences initialValue;

  @override
  ConsumerState<ResidenceSettingsDialog> createState() =>
      _ResidenceSettingsDialogState();
}

class _ResidenceSettingsDialogState
    extends ConsumerState<ResidenceSettingsDialog> {
  final _formKey = GlobalKey<FormState>();
  late final String? _accountAtOpen;
  late String? _buildingId = _initialBuildingId;
  late String? _laundryBuildingId = _initialLaundryBuildingId;
  late bool _sameLaundryAsDormitory = _initialSameLaundryAsDormitory;
  bool _saving = false;
  bool _dormitoryChanged = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final auth = ref.read(campusAuthProvider).value;
    _accountAtOpen = auth?.isAuthenticated == true ? auth?.username : null;
  }

  String? get _initialLaundryBuildingId {
    final laundry = widget.initialValue.laundryBuilding;
    if (laundry == null) return null;
    return laundry.catalogId ??
        residenceBuildingForBinding(laundry.provider, laundry.buildingId)?.id ??
        'directory:${laundry.provider}:${laundry.buildingId}';
  }

  bool get _initialSameLaundryAsDormitory {
    final dormId = widget.initialValue.dormitory?.buildingId ??
        widget.initialValue.dormitory?.catalogBuilding?.id;
    final laundryId = _initialLaundryBuildingId;
    if (dormId == null || laundryId == null) return true;
    return dormId == laundryId;
  }

  String? get _initialBuildingId {
    final dormitory = widget.initialValue.dormitory;
    return dormitory != null
        ? dormitory.buildingId ?? dormitory.catalogBuilding?.id
        : _initialLaundryBuildingId;
  }

  Future<void> _save(ResidenceDirectory directory) async {
    if (_saving || !(_formKey.currentState?.validate() ?? false)) return;
    final auth = ref.read(campusAuthProvider).value;
    final account = auth?.isAuthenticated == true ? auth?.username : null;
    if (account != _accountAtOpen) {
      setState(() => _error = '登录账户已变化，请重新打开位置设置。');
      return;
    }
    final building = directory.find(_buildingId);
    if (account != null &&
        !_dormitoryChanged &&
        widget.initialValue.dormitory != null &&
        building == null) {
      setState(() => _error = '请选择目录中的宿舍楼，再保存位置。');
      return;
    }
    if (_buildingId != null && building == null) {
      setState(() => _error = '原来的楼栋未匹配到目录，请重新选择。');
      return;
    }
    final separateLaundry = account != null && !_sameLaundryAsDormitory;
    final laundryBuilding = separateLaundry
        ? directory.find(_laundryBuildingId)
        : building;
    if (separateLaundry &&
        _laundryBuildingId != null &&
        laundryBuilding == null) {
      setState(() => _error = '选择的洗衣楼栋未匹配到目录，请重新选择。');
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final previous = widget.initialValue.dormitory;
      final keepRoom =
          (previous?.buildingId ?? previous?.catalogBuilding?.id) ==
          building?.id;
      final laundryBinding = laundryBuilding?.bindings.firstOrNull;
      await ref
          .read(residencePreferencesProvider.notifier)
          .save(
            ResidencePreferences(
              dormitory: account == null || building == null
                  ? null
                  : DormitoryLocationPreference(
                      buildingId: building.id,
                      building: building.name,
                      floor: keepRoom ? previous?.floor ?? '' : '',
                      room: keepRoom ? previous?.room ?? '' : '',
                    ),
              laundryBuilding: laundryBuilding == null || laundryBinding == null
                  ? null
                  : LaundryBuildingPreference(
                      catalogId: laundryBuilding.id,
                      buildingName: laundryBuilding.name,
                      provider: laundryBinding.provider,
                      buildingId: laundryBinding.id,
                    ),
            ),
          );
      if (mounted) Navigator.of(context).pop();
    } on Object catch (error) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = (error is ThuKitFailure || error is ThuKitException)
              ? thuKitErrorMessage(error)
              : '位置未保存，请稍后重试。';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final canEditDormitory =
        ref.watch(campusAuthProvider).value?.isAuthenticated == true;
    final loaded = ref.watch(residenceDirectoryProvider);
    final directory =
        loaded.value ?? ResidenceDirectory.merge(const [], const {});
    final missingDirectories = directory.failedProviders.where(
      (provider) => !directory.buildings.any(
        (building) =>
            building.bindings.any((binding) => binding.provider == provider),
      ),
    );
    return PopScope(
      canPop: !_saving,
      child: ThudoDialog(
        title: Text(canEditDormitory ? '宿舍位置' : '默认洗衣位置'),
        constraints: const BoxConstraints(minWidth: 300, maxWidth: 540),
        body: SingleChildScrollView(
          child: AbsorbPointer(
            absorbing: _saving,
            child: Form(
              key: _formKey,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  ResidenceBuildingPicker(
                    label: canEditDormitory ? '宿舍' : '洗衣',
                    buildings: directory.buildings
                        .where(
                          (building) =>
                              !canEditDormitory || building.isDormitory,
                        )
                        .toList(),
                    selectedId: _buildingId,
                    onChanged: (id) => setState(() {
                      _buildingId = id;
                      if (_sameLaundryAsDormitory) {
                        _laundryBuildingId = id;
                      }
                      _dormitoryChanged = true;
                      _error = null;
                    }),
                  ),
                  if (canEditDormitory) ...[
                    const SizedBox(height: 8),
                    SwitchListTile.adaptive(
                      key: const ValueKey('same-laundry-as-dormitory-switch'),
                      contentPadding: EdgeInsets.zero,
                      title: const Text('洗衣楼同宿舍楼'),
                      subtitle: const Text('关闭后可单独选择常用洗衣楼栋'),
                      value: _sameLaundryAsDormitory,
                      onChanged: (value) => setState(() {
                        _sameLaundryAsDormitory = value;
                        if (value) {
                          _laundryBuildingId = _buildingId;
                        } else {
                          _laundryBuildingId ??= _buildingId;
                        }
                        _error = null;
                      }),
                    ),
                    ThudoAnimatedReveal(
                      visible: !_sameLaundryAsDormitory,
                      child: Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: ResidenceBuildingPicker(
                          key: const ValueKey('separate-laundry-picker'),
                          label: '洗衣',
                          buildings: directory.buildings,
                          selectedId: _laundryBuildingId,
                          onChanged: (id) => setState(() {
                            _laundryBuildingId = id;
                            _error = null;
                          }),
                        ),
                      ),
                    ),
                  ],
                  if (widget.initialValue.dormitory != null &&
                      !_dormitoryChanged &&
                      _buildingId == null)
                    const Padding(
                      padding: EdgeInsets.only(top: 8),
                      child: Text('原来的宿舍名称未匹配到楼栋，请重新选择。'),
                    ),
                  Padding(
                    padding: EdgeInsets.only(top: loaded.isLoading ? 10 : 2),
                    child: ThudoFixedProgressSlot(
                      active: loaded.isLoading,
                      height: 2,
                    ),
                  ),
                  if (!loaded.isLoading && missingDirectories.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              missingDirectories.length == 1 &&
                                      missingDirectories.single == 'xiaolan'
                                  ? '小蓝楼栋目录暂未取得'
                                  : '部分楼栋目录暂未取得',
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                          ),
                          ThudoIconButton(
                            tooltip: '重新获取楼栋目录',
                            onPressed: () =>
                                ref.invalidate(residenceDirectoryProvider),
                            icon: const Icon(Icons.refresh, size: 18),
                          ),
                        ],
                      ),
                    ),
                  if (_error != null) ...[
                    const SizedBox(height: 8),
                    Text(
                      _error!,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
        actions: [
          FButton(
            variant: FButtonVariant.ghost,
            size: FButtonSizeVariant.sm,
            onPress: _saving ? null : () => Navigator.of(context).pop(),
            child: const Text('取消'),
          ),
          FButton(
            variant: FButtonVariant.primary,
            size: FButtonSizeVariant.sm,
            onPress: _saving ? null : () => _save(directory),
            child: Text(
              _saving
                  ? '正在保存…'
                  : canEditDormitory
                  ? '保存位置'
                  : '保存默认楼栋',
            ),
          ),
        ],
      ),
    );
  }
}

class ResidenceBuildingPicker extends StatefulWidget {
  const ResidenceBuildingPicker({
    super.key,
    required this.label,
    required this.buildings,
    required this.selectedId,
    required this.onChanged,
    this.showSearch = true,
  });
  final String label;
  final List<ResidenceBuilding> buildings;
  final String? selectedId;
  final ValueChanged<String?> onChanged;
  final bool showSearch;
  @override
  State<ResidenceBuildingPicker> createState() =>
      _ResidenceBuildingPickerState();
}

class _ResidenceBuildingPickerState extends State<ResidenceBuildingPicker> {
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';
  ResidenceArea? _area;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  List<ResidenceBuilding> _sortBuildings(Iterable<ResidenceBuilding> source) {
    final list = source.toList();
    list.sort((left, right) {
      final number = RegExp(r'\d+');
      final a = int.tryParse(number.firstMatch(left.name)?.group(0) ?? '');
      final b = int.tryParse(number.firstMatch(right.name)?.group(0) ?? '');
      if (a != null && b != null && a != b) return a.compareTo(b);
      return left.name.compareTo(right.name);
    });
    return list;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    ResidenceBuilding? selected;
    for (final building in widget.buildings) {
      if (building.id == widget.selectedId) selected = building;
    }
    final normalizedQuery = widget.showSearch
        ? _searchQuery.trim().toLowerCase()
        : '';
    final searchMatches = normalizedQuery.isEmpty
        ? const <ResidenceBuilding>[]
        : _sortBuildings(
            widget.buildings.where(
              (b) =>
                  b.name.toLowerCase().contains(normalizedQuery) ||
                  b.area.label.toLowerCase().contains(normalizedQuery),
            ),
          );
    final area = _area ?? selected?.area;
    final buildings = _sortBuildings(
      widget.buildings.where((b) => b.area == area),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (widget.showSearch) ...[
          ThudoTextField(
            key: ValueKey('${widget.label}-building-search'),
            controller: _searchController,
            onChanged: (value) => setState(() => _searchQuery = value),
            textInputAction: TextInputAction.search,
            hint: '搜索${widget.label}楼栋名称或区域…',
            prefixIcon: const Icon(Icons.search_rounded, size: 18),
            suffixIcon: _searchQuery.isEmpty
                ? null
                : ThudoIconButton(
                    tooltip: '清空搜索',
                    icon: const Icon(Icons.close_rounded, size: 16),
                    onPressed: () {
                      _searchController.clear();
                      setState(() => _searchQuery = '');
                    },
                  ),
          ),
          const SizedBox(height: 10),
        ],
        ThudoAnimatedSwitcher(
          duration: ThudoMotion.normal,
          child: normalizedQuery.isNotEmpty
              ? KeyedSubtree(
                  key: ValueKey('search-${searchMatches.isEmpty}'),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (searchMatches.isEmpty)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 10),
                          child: Text(
                            '未找到匹配的楼栋',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                        )
                      else
                        ConstrainedBox(
                          constraints: const BoxConstraints(maxHeight: 180),
                          child: ListView.separated(
                            shrinkWrap: true,
                            itemCount: searchMatches.length,
                            separatorBuilder: (_, _) =>
                                const SizedBox(height: 4),
                            itemBuilder: (context, index) {
                              final building = searchMatches[index];
                              final isSelected =
                                  building.id == widget.selectedId;
                              return Material(
                                color: isSelected
                                    ? scheme.primaryContainer.withValues(
                                        alpha: 0.45,
                                      )
                                    : scheme.surfaceContainerLow,
                                borderRadius: BorderRadius.circular(10),
                                clipBehavior: Clip.antiAlias,
                                child: ThudoTappable(
                                  onTap: () {
                                    setState(() {
                                      _area = building.area;
                                      _searchQuery = '';
                                      _searchController.clear();
                                    });
                                    widget.onChanged(building.id);
                                  },
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 12,
                                      vertical: 8,
                                    ),
                                    child: Row(
                                      children: [
                                        Expanded(
                                          child: Text(
                                            building.name,
                                            style: theme.textTheme.bodyMedium
                                                ?.copyWith(
                                                  fontWeight: isSelected
                                                      ? FontWeight.w600
                                                      : FontWeight.w500,
                                                ),
                                          ),
                                        ),
                                        Text(
                                          building.area.label,
                                          style: theme.textTheme.labelSmall
                                              ?.copyWith(
                                                color: scheme.onSurfaceVariant,
                                              ),
                                        ),
                                        if (isSelected) ...[
                                          const SizedBox(width: 6),
                                          Icon(
                                            Icons.check_rounded,
                                            size: 16,
                                            color: scheme.primary,
                                          ),
                                        ],
                                      ],
                                    ),
                                  ),
                                ),
                              );
                            },
                          ),
                        ),
                      const SizedBox(height: 8),
                    ],
                  ),
                )
              : KeyedSubtree(
                  key: const ValueKey('select-dropdowns'),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      ThudoSelect<ResidenceArea>(
                        key: ValueKey('${widget.label}-area-${area?.name}'),
                        value: area,
                        label: '${widget.label}区域',
                        hint: '选择区域',
                        options: [
                          for (final optionArea in ResidenceArea.values)
                            if (widget.buildings.any(
                              (b) => b.area == optionArea,
                            ))
                              ThudoSelectOption(
                                value: optionArea,
                                label: optionArea.label,
                              ),
                        ],
                        onChanged: (value) {
                          setState(() => _area = value);
                          widget.onChanged(null);
                        },
                      ),
                      const SizedBox(height: 14),
                      FormField<String>(
                        key: ValueKey(
                          '${widget.label}-building-field-${selected?.id}-$area',
                        ),
                        initialValue:
                            selected?.area == area ? selected?.id : null,
                        validator: (value) =>
                            area != null && value == null ? '请选择楼栋' : null,
                        builder: (field) => Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            ThudoSelect<String>(
                              key: ValueKey(
                                '${widget.label}-building-${selected?.id}-$area',
                              ),
                              value: selected?.area == area
                                  ? selected?.id
                                  : null,
                              label: widget.label == '宿舍' ? '宿舍楼' : '洗衣楼栋',
                              hint: area == null ? '先选择区域' : '选择楼栋',
                              enabled: buildings.isNotEmpty,
                              options: [
                                for (final building in buildings)
                                  ThudoSelectOption(
                                    value: building.id,
                                    label: building.name,
                                  ),
                              ],
                              onChanged: buildings.isEmpty
                                  ? null
                                  : (value) {
                                      field.didChange(value);
                                      widget.onChanged(value);
                                    },
                            ),
                            if (field.hasError) ...[
                              const SizedBox(height: 6),
                              Text(
                                field.errorText!,
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: scheme.error,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
        ),
        if (widget.selectedId != null) ...[
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerLeft,
            child: FButton(
              variant: FButtonVariant.outline,
              size: FButtonSizeVariant.sm,
              mainAxisSize: MainAxisSize.min,
              onPress: () {
                setState(() {
                  _area = null;
                  _searchQuery = '';
                  _searchController.clear();
                });
                widget.onChanged(null);
              },
              child: Text('清除${widget.label}楼栋'),
            ),
          ),
        ],
      ],
    );
  }
}
