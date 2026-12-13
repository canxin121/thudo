import 'package:material_ui/material_ui.dart';
import 'package:forui/forui.dart';

import '../../core/core.dart';
import '../../data/residence_catalog.dart';
import '../../data/residence_preferences.dart';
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

  String? _selectedBuildingId;
  bool _saving = false;
  bool _skipping = false;
  String? _error;

  bool get _busy => _saving || _skipping;

  ResidenceBuilding? get _selectedBuilding {
    final id = _selectedBuildingId;
    if (id == null) return null;
    for (final building in _dormitoryBuildings) {
      if (building.id == id) return building;
    }
    return null;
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
    } on Object {
      if (mounted) {
        setState(() {
          _error = '宿舍楼栋未保存，请重试或点击跳过。';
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
            final verticalPadding = compact
                ? ThudoSpacing.lg
                : ThudoSpacing.xxl;
            return SingleChildScrollView(
              padding: EdgeInsets.symmetric(
                horizontal: compact ? ThudoSpacing.lg : ThudoSpacing.xxxl,
                vertical: verticalPadding,
              ),
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  minHeight: constraints.maxHeight > 0
                      ? constraints.maxHeight - verticalPadding * 2
                      : 0,
                ),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 460),
                    child: ThudoSurface(
                      padding: EdgeInsets.symmetric(
                        horizontal: compact
                            ? ThudoSpacing.lg
                            : ThudoSpacing.xxl,
                        vertical: compact ? ThudoSpacing.xl : ThudoSpacing.xxl,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (username != null && username.isNotEmpty) ...[
                            Text(
                              username,
                              style: theme.textTheme.labelMedium?.copyWith(
                                color: theme.colorScheme.primary,
                              ),
                            ),
                            const SizedBox(height: ThudoSpacing.xs),
                          ],
                          Text(
                            '选择宿舍楼栋（可选）',
                            style: theme.textTheme.headlineMedium,
                          ),
                          const SizedBox(height: ThudoSpacing.xs),
                          Text(
                            '用于默认展示宿舍电费与洗衣机状态，也可以随时在设置中修改',
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                          if (_error case final message?) ...[
                            const SizedBox(height: ThudoSpacing.lg),
                            _DormitoryOnboardingError(message: message),
                          ],
                          const SizedBox(height: ThudoSpacing.xl),
                          AbsorbPointer(
                            absorbing: _busy,
                            child: ResidenceBuildingPicker(
                              label: '宿舍',
                              buildings: _dormitoryBuildings,
                              selectedId: _selectedBuildingId,
                              onChanged: (id) => setState(() {
                                _selectedBuildingId = id;
                                _error = null;
                              }),
                            ),
                          ),
                          const SizedBox(height: ThudoSpacing.xl),
                          SizedBox(
                            width: double.infinity,
                            child: FButton(
                              key: const ValueKey('dormitory-onboarding-save'),
                              onPress: _busy || selected == null ? null : _save,
                              size: .lg,
                              child: _saving
                                  ? const ThudoActivityIndicator(
                                      size: 20,
                                      label: '正在保存',
                                    )
                                  : const Text('保存并继续'),
                            ),
                          ),
                          const SizedBox(height: ThudoSpacing.md),
                          Center(
                            child: FButton(
                              key: const ValueKey('dormitory-onboarding-skip'),
                              variant: FButtonVariant.ghost,
                              size: FButtonSizeVariant.sm,
                              onPress: _busy ? null : _skip,
                              child: _skipping
                                  ? const ThudoActivityIndicator(
                                      size: 16,
                                      label: '正在跳过',
                                    )
                                  : const Text('跳过'),
                            ),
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
    return ThudoAlertBanner(
      title: Text(message),
      destructive: true,
    );
  }
}
