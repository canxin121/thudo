import 'package:material_ui/material_ui.dart';
import 'package:forui/forui.dart';
import 'package:thukit/core.dart' show ThuKitException;

import '../../core/core.dart';
import '../../data/residence_catalog.dart';
import '../../data/residence_preferences.dart';
import '../../data/thukit_failure.dart';
import '../overview/widgets/residence_settings_dialog.dart';

/// Optional post-login step allowing the user to pick their dormitory building
/// from the offline built-in catalog, or skip directly into the app.
class DormitoryOnboardingPage extends StatefulWidget {
  const DormitoryOnboardingPage({
    super.key,
    required this.onSave,
    required this.onSkip,
    this.username,
  });

  final Future<void> Function(ResidencePreferences preferences) onSave;
  final Future<void> Function() onSkip;
  final String? username;

  @override
  State<DormitoryOnboardingPage> createState() =>
      _DormitoryOnboardingPageState();
}

class _DormitoryOnboardingPageState extends State<DormitoryOnboardingPage> {
  static final List<ResidenceBuilding> _dormitoryBuildings = List.unmodifiable(
    builtInResidenceBuildings.where((building) => building.isDormitory),
  );

  final TextEditingController _searchController = TextEditingController();
  final TextEditingController _floorController = TextEditingController();
  final TextEditingController _roomController = TextEditingController();
  String? _selectedBuildingId;
  bool _saving = false;
  bool _skipping = false;
  String? _error;

  bool get _busy => _saving || _skipping;

  @override
  void dispose() {
    _searchController.dispose();
    _floorController.dispose();
    _roomController.dispose();
    super.dispose();
  }

  ResidenceBuilding? get _selectedBuilding {
    final id = _selectedBuildingId;
    if (id == null) return null;
    for (final building in _dormitoryBuildings) {
      if (building.id == id) return building;
    }
    return null;
  }

  List<ResidenceBuilding> get _filteredBuildings {
    final query = _searchController.text.trim().toLowerCase();
    if (query.isEmpty) return const [];
    final matches = _dormitoryBuildings.where((building) {
      if (building.name.toLowerCase().contains(query)) return true;
      if (building.area.label.toLowerCase().contains(query)) return true;
      if (building.id.toLowerCase().contains(query)) return true;
      return building.aliases.any(
        (alias) => alias.toLowerCase().contains(query),
      );
    }).toList();
    matches.sort((left, right) {
      final number = RegExp(r'\d+');
      final a = int.tryParse(number.firstMatch(left.name)?.group(0) ?? '');
      final b = int.tryParse(number.firstMatch(right.name)?.group(0) ?? '');
      if (a != null && b != null && a != b) return a.compareTo(b);
      return left.name.compareTo(right.name);
    });
    return matches;
  }

  Future<void> _save() async {
    final building = _selectedBuilding;
    if (_busy || building == null) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final firstBinding = building.bindings.isEmpty
          ? null
          : building.bindings.first;
      final preferences = ResidencePreferences(
        dormitory: DormitoryLocationPreference(
          buildingId: building.id,
          building: building.name,
          floor: _floorController.text.trim(),
          room: _roomController.text.trim(),
        ),
        laundryBuilding: firstBinding == null
            ? null
            : LaundryBuildingPreference(
                catalogId: building.id,
                buildingName: building.name,
                provider: firstBinding.provider,
                buildingId: firstBinding.id,
              ),
      );
      await widget.onSave(preferences);
    } on Object catch (error) {
      if (mounted) {
        setState(() {
          _error = (error is ThuKitFailure || error is ThuKitException)
              ? thuKitErrorMessage(error)
              : '宿舍楼栋未保存，请重试或点击跳过。';
        });
      }
    } finally {
      if (mounted) {
        setState(() => _saving = false);
      }
    }
  }

  Future<void> _skip() async {
    if (_busy) return;
    setState(() {
      _skipping = true;
      _error = null;
    });
    try {
      await widget.onSkip();
    } on Object {
      // Skipping is optional and must never block the user from continuing.
    } finally {
      if (mounted) {
        setState(() => _skipping = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final selected = _selectedBuilding;
    final username = widget.username?.trim();

    return ThudoPageScaffold(
      title: const Text('宿舍设置'),
      showBackButton: false,
      child: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final compact = constraints.maxWidth < 600;
            final tightVertical = constraints.maxHeight > 0 && constraints.maxHeight < 680;
            final outerHorizontal = compact
                ? ThudoSpacing.md
                : ThudoSpacing.xxxl;
            final verticalPadding = tightVertical
                ? ThudoSpacing.xs
                : compact
                ? ThudoSpacing.md
                : ThudoSpacing.xl;
            return SingleChildScrollView(
              padding: EdgeInsets.symmetric(
                horizontal: outerHorizontal,
                vertical: verticalPadding,
              ),
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  minHeight: constraints.maxHeight > 0
                      ? (constraints.maxHeight - verticalPadding * 2)
                            .clamp(0.0, double.infinity)
                      : 0,
                ),
                child: Center(
                  child: ConstrainedBox(
                    constraints: BoxConstraints(maxWidth: compact ? 456 : 500),
                    child: ThudoSurface(
                      borderRadius: BorderRadius.circular(compact ? 18 : 22),
                      padding: EdgeInsets.symmetric(
                        horizontal: compact ? 20 : 24,
                        vertical: tightVertical
                            ? 14
                            : compact
                            ? 20
                            : 24,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Wrap(
                            spacing: ThudoSpacing.xs,
                            runSpacing: 4,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              Text(
                                '选择宿舍楼栋（可选）',
                                style:
                                    (compact || tightVertical
                                            ? theme.textTheme.titleLarge
                                            : theme.textTheme.headlineMedium)
                                        ?.copyWith(
                                          fontWeight: FontWeight.w700,
                                          letterSpacing: -0.3,
                                        ),
                              ),
                              if (username != null && username.isNotEmpty)
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 3,
                                  ),
                                  decoration: BoxDecoration(
                                    color: theme.colorScheme.primary.withValues(
                                      alpha: 0.09,
                                    ),
                                    borderRadius: ThudoRadius.pillRadius,
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(
                                        Icons.person_outline_rounded,
                                        size: 13,
                                        color: theme.colorScheme.primary,
                                      ),
                                      const SizedBox(width: 4),
                                      Text(
                                        username,
                                        style: theme.textTheme.labelSmall
                                            ?.copyWith(
                                              color: theme.colorScheme.primary,
                                              fontWeight: FontWeight.w600,
                                            ),
                                      ),
                                    ],
                                  ),
                                ),
                            ],
                          ),
                          const SizedBox(height: 4),
                          Text(
                            '用于默认展示宿舍电费与洗衣机状态，也可以随时在设置中修改',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                              height: 1.45,
                            ),
                          ),
                          ThudoAnimatedReveal(
                            visible: _error != null,
                            child: Padding(
                              padding: const EdgeInsets.only(
                                top: ThudoSpacing.xs,
                              ),
                              child: _error != null
                                  ? _DormitoryOnboardingError(message: _error!)
                                  : const SizedBox.shrink(),
                            ),
                          ),
                          const SizedBox(height: ThudoSpacing.sm),
                          ThudoSurface(
                            tone: ThudoSurfaceTone.subtle,
                            borderRadius: ThudoRadius.medium,
                            padding: const EdgeInsets.all(8),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                ThudoTextField(
                                  key: const ValueKey(
                                    'dormitory-onboarding-search',
                                  ),
                                  controller: _searchController,
                                  enabled: !_busy,
                                  label: const Text('搜索宿舍楼栋'),
                                  hint: '输入楼栋名称或区域，如“紫荆1”或“南区”',
                                  prefixIcon: const Icon(
                                    Icons.search_rounded,
                                    size: 18,
                                  ),
                                  suffixIcon:
                                      _searchController.text.trim().isEmpty
                                      ? null
                                      : ThudoIconButton(
                                          tooltip: '清空搜索',
                                          onPressed: _busy
                                              ? null
                                              : () => setState(
                                                  () =>
                                                      _searchController.clear(),
                                                ),
                                          icon: const Icon(
                                            Icons.close_rounded,
                                            size: 16,
                                          ),
                                        ),
                                  onChanged: (_) => setState(() {}),
                                ),
                                const SizedBox(height: ThudoSpacing.xs),
                                ThudoAnimatedSwitcher(
                                  duration: ThudoMotion.fast,
                                  alignment: Alignment.topCenter,
                                  child:
                                      _searchController.text.trim().isNotEmpty
                                      ? Builder(
                                          key: const ValueKey<String>(
                                            'dorm-search-results',
                                          ),
                                          builder: (context) {
                                            final matches = _filteredBuildings;
                                            if (matches.isEmpty) {
                                              return Padding(
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                      vertical: ThudoSpacing.xs,
                                                    ),
                                                child: Text(
                                                  '未找到匹配的宿舍楼栋，请尝试其他关键词或清空搜索按区域选择。',
                                                  style: theme
                                                      .textTheme
                                                      .bodySmall
                                                      ?.copyWith(
                                                        color: theme
                                                            .colorScheme
                                                            .onSurfaceVariant,
                                                        height: 1.4,
                                                      ),
                                                ),
                                              );
                                            }
                                            return ConstrainedBox(
                                              constraints: const BoxConstraints(
                                                maxHeight: 184,
                                              ),
                                              child: ListView.separated(
                                                shrinkWrap: true,
                                                itemCount: matches.length,
                                                separatorBuilder: (_, _) =>
                                                    const SizedBox(height: 4),
                                                itemBuilder: (context, index) {
                                                  final building =
                                                      matches[index];
                                                  final isSelected =
                                                      building.id ==
                                                      _selectedBuildingId;
                                                  return ThudoTile(
                                                    title: Text(building.name),
                                                    subtitle: Text(
                                                      building.area.label,
                                                    ),
                                                    selected: isSelected,
                                                    enabled: !_busy,
                                                    suffix: isSelected
                                                        ? Icon(
                                                            Icons.check_rounded,
                                                            size: 16,
                                                            color: theme
                                                                .colorScheme
                                                                .primary,
                                                          )
                                                        : null,
                                                    onTap: () => setState(() {
                                                      _selectedBuildingId =
                                                          building.id;
                                                      _error = null;
                                                    }),
                                                  );
                                                },
                                              ),
                                            );
                                          },
                                        )
                                      : AbsorbPointer(
                                          key: const ValueKey<String>(
                                            'dorm-area-picker',
                                          ),
                                          absorbing: _busy,
                                          child: ResidenceBuildingPicker(
                                            label: '宿舍',
                                            buildings: _dormitoryBuildings,
                                            selectedId: _selectedBuildingId,
                                            showSearch: false,
                                            onChanged: (id) => setState(() {
                                              _selectedBuildingId = id;
                                              _error = null;
                                            }),
                                          ),
                                        ),
                                ),
                              ],
                            ),
                          ),
                          ThudoAnimatedReveal(
                            visible: selected != null,
                            child: selected != null
                                ? Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: [
                                      const SizedBox(height: ThudoSpacing.xs),
                                      Container(
                                        width: double.infinity,
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 10,
                                          vertical: 5,
                                        ),
                                        decoration: BoxDecoration(
                                          color: theme.colorScheme.primary
                                              .withValues(alpha: 0.08),
                                          borderRadius: ThudoRadius.small,
                                          border: Border.all(
                                            color: theme.colorScheme.primary
                                                .withValues(alpha: 0.2),
                                          ),
                                        ),
                                        child: Row(
                                          children: [
                                            Icon(
                                              Icons.apartment_rounded,
                                              size: 15,
                                              color: theme.colorScheme.primary,
                                            ),
                                            const SizedBox(width: 6),
                                            Expanded(
                                              child: Text(
                                                '已选楼栋：${selected.area.label} · ${selected.name}',
                                                style: theme.textTheme.bodySmall
                                                    ?.copyWith(
                                                      color: theme
                                                          .colorScheme
                                                          .primary,
                                                      fontWeight:
                                                          FontWeight.w600,
                                                    ),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                      const SizedBox(height: ThudoSpacing.xs),
                                      Row(
                                        children: [
                                          Expanded(
                                            child: ThudoTextField(
                                              key: const ValueKey(
                                                'dormitory-onboarding-floor',
                                              ),
                                              controller: _floorController,
                                              enabled: !_busy,
                                              label: const Text('楼层（选填）'),
                                              hint: '如 3',
                                            ),
                                          ),
                                          const SizedBox(
                                            width: ThudoSpacing.sm,
                                          ),
                                          Expanded(
                                            child: ThudoTextField(
                                              key: const ValueKey(
                                                'dormitory-onboarding-room',
                                              ),
                                              controller: _roomController,
                                              enabled: !_busy,
                                              label: const Text('房间号（选填）'),
                                              hint: '如 301A',
                                            ),
                                          ),
                                        ],
                                      ),
                                    ],
                                  )
                                : const SizedBox.shrink(),
                          ),
                          const SizedBox(height: 10),
                          if (compact)
                            Row(
                              children: [
                                Expanded(
                                  child: ThudoButton(
                                    key: const ValueKey(
                                      'dormitory-onboarding-skip',
                                    ),
                                    variant: FButtonVariant.outline,
                                    size: FButtonSizeVariant.md,
                                    mainAxisSize: MainAxisSize.max,
                                    loading: _skipping,
                                    loadingLabel: '正在跳过',
                                    onPress: _busy ? null : _skip,
                                    child: const Text('跳过'),
                                  ),
                                ),
                                const SizedBox(width: ThudoSpacing.sm),
                                Expanded(
                                  child: ThudoButton(
                                    key: const ValueKey(
                                      'dormitory-onboarding-save',
                                    ),
                                    onPress: _busy || selected == null
                                        ? null
                                        : _save,
                                    size: FButtonSizeVariant.md,
                                    mainAxisSize: MainAxisSize.max,
                                    loading: _saving,
                                    loadingLabel: '正在保存',
                                    child: const Text('保存并继续'),
                                  ),
                                ),
                              ],
                            )
                          else
                            Row(
                              mainAxisAlignment: MainAxisAlignment.end,
                              children: [
                                ThudoButton(
                                  key: const ValueKey(
                                    'dormitory-onboarding-skip',
                                  ),
                                  variant: FButtonVariant.outline,
                                  size: tightVertical
                                      ? FButtonSizeVariant.md
                                      : FButtonSizeVariant.lg,
                                  mainAxisSize: MainAxisSize.min,
                                  loading: _skipping,
                                  loadingLabel: '正在跳过',
                                  onPress: _busy ? null : _skip,
                                  child: const Text('跳过'),
                                ),
                                const SizedBox(width: ThudoSpacing.sm),
                                ThudoButton(
                                  key: const ValueKey(
                                    'dormitory-onboarding-save',
                                  ),
                                  onPress: _busy || selected == null
                                      ? null
                                      : _save,
                                  size: tightVertical
                                      ? FButtonSizeVariant.md
                                      : FButtonSizeVariant.lg,
                                  mainAxisSize: MainAxisSize.min,
                                  loading: _saving,
                                  loadingLabel: '正在保存',
                                  child: const Text('保存并继续'),
                                ),
                              ],
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

class _DormitoryOnboardingError extends StatelessWidget {
  const _DormitoryOnboardingError({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = ThudoThemeExtension.of(context);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: colors.danger.withValues(alpha: 0.08),
        borderRadius: ThudoRadius.small,
        border: Border.all(color: colors.danger.withValues(alpha: 0.22)),
      ),
      child: Row(
        children: [
          Icon(Icons.error_outline_rounded, size: 15, color: colors.danger),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              message,
              style: theme.textTheme.bodySmall?.copyWith(color: colors.danger),
            ),
          ),
        ],
      ),
    );
  }
}
