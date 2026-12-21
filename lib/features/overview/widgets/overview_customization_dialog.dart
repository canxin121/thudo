import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:thukit/core.dart' show ThuKitException;

import '../../../core/core.dart' show ThudoCheckbox, ThudoDialog, ThudoFilterPill, ThudoIconButton, ThudoTappable, ThudoTextField, showThudoDialog;

import '../../../data/experience_preferences.dart';
import '../../../data/thukit_failure.dart';
import '../../services/peer_service_registry.dart';
import '../../services/service_models.dart';
import '../../services/widgets/service_card.dart';

const dashboardSectionLabels = {
  'schedule': '今日课程',
  'todos': '待办事项',
  'services': '常用服务',
};

/// Unified display-label table for all 29 pinnable services (core + peer).
final Map<String, String> dashboardServiceLabels = Map<String, String>.unmodifiable({
  for (final entry in allDashboardServiceLabels.entries)
    entry.key: serviceDisplayTitleById(entry.key, entry.value),
});

/// Builds the full list of all 29 pinnable campus service options, enriching
/// titles, categories, icons, and descriptions with any live service items.
List<DashboardServiceOption> resolveDashboardServiceOptions({
  List<ServiceItem> catalogServices = const [],
  List<ServiceItem> peerServices = const [],
}) {
  final liveById = <String, ServiceItem>{
    for (final service in peerServices) service.id: service,
    for (final service in catalogServices) service.id: service,
  };
  return List<DashboardServiceOption>.unmodifiable([
    for (final base in allDashboardServiceOptions)
      if (!hiddenCatalogServiceIds.contains(base.id))
        if (liveById[base.id] case final live?)
        DashboardServiceOption(
          id: base.id,
          title: serviceDisplayTitleById(
            base.id,
            live.title.trim().isNotEmpty ? live.title : base.title,
          ),
          category: live.category,
          summary: (live.summary?.trim().isNotEmpty ?? false)
              ? live.summary!.trim()
              : base.summary,
          icon: live.resolvedIcon,
          keywords: {
            ...base.keywords,
            ...live.keywords,
          }.toList(growable: false),
          isPeer: base.isPeer,
        )
      else
        DashboardServiceOption(
          id: base.id,
          title: serviceDisplayTitleById(base.id, base.title),
          category: base.category,
          summary: base.summary,
          icon: base.icon,
          keywords: base.keywords,
          isPeer: base.isPeer,
        ),
  ]);
}

/// Opens a searchable, category-filterable dialog to pick any unpinned campus
/// service cards (core or peer) to add to Overview.
///
/// Returns the list of newly selected service IDs, or `null` if cancelled.
Future<List<String>?> showServiceCardPicker(
  BuildContext context, {
  required List<String> pinnedServiceIds,
  List<ServiceItem> catalogServices = const [],
  List<ServiceItem> peerServices = const [],
}) {
  final options = resolveDashboardServiceOptions(
    catalogServices: catalogServices,
    peerServices: peerServices,
  );
  return showThudoDialog<List<String>>(
    context: context,
    builder: (_) => _ServiceCardPickerDialog(
      options: options,
      pinnedServiceIds: pinnedServiceIds.toSet(),
    ),
  );
}

class _ServiceCardPickerDialog extends StatefulWidget {
  const _ServiceCardPickerDialog({
    required this.options,
    required this.pinnedServiceIds,
  });

  final List<DashboardServiceOption> options;
  final Set<String> pinnedServiceIds;

  @override
  State<_ServiceCardPickerDialog> createState() =>
      _ServiceCardPickerDialogState();
}

class _ServiceCardPickerDialogState extends State<_ServiceCardPickerDialog> {
  final TextEditingController _searchController = TextEditingController();
  String _query = '';
  ServiceCategory? _selectedCategory;
  final List<String> _selectedIds = [];

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _toggle(String id) {
    if (widget.pinnedServiceIds.contains(id)) return;
    setState(() {
      if (_selectedIds.contains(id)) {
        _selectedIds.remove(id);
      } else {
        _selectedIds.add(id);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final normalizedQuery = _query.trim().toLowerCase();
    final categories = [
      for (final category in ServiceCategory.values)
        if (widget.options.any((option) => option.category == category))
          category,
    ];
    final matching = widget.options
        .where((option) {
          if (_selectedCategory != null &&
              option.category != _selectedCategory) {
            return false;
          }
          return option.matchesSearch(normalizedQuery);
        })
        .toList(growable: false);

    // Show unpinned cards first so newly addable services are immediately visible.
    final ordered = [
      ...matching.where((o) => !widget.pinnedServiceIds.contains(o.id)),
      ...matching.where((o) => widget.pinnedServiceIds.contains(o.id)),
    ];
    final allPinned = widget.options.every(
      (option) => widget.pinnedServiceIds.contains(option.id),
    );

    final viewport = MediaQuery.sizeOf(context);
    final dialogMinWidth = viewport.width < 360 ? 280.0 : 320.0;
    final dialogMaxWidth = (viewport.width * 0.92).clamp(320.0, 620.0);
    final bodyHeight = (viewport.height * 0.62).clamp(320.0, 560.0);

    return ThudoDialog(
      title: Row(
        children: [
          const Expanded(child: Text('添加服务卡片')),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(
              color: scheme.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(999),
            ),
            child: Text(
              '共 ${widget.options.length} 项',
              style: theme.textTheme.labelSmall?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
          ),
        ],
      ),
      constraints: BoxConstraints(
        minWidth: dialogMinWidth,
        maxWidth: dialogMaxWidth,
      ),
      body: SizedBox(
        width: dialogMaxWidth,
        height: bodyHeight,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Align(
              alignment: Alignment.centerLeft,
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxWidth: dialogMaxWidth >= 480 ? 320 : double.infinity,
                ),
                child: ThudoTextField(
                  key: const ValueKey('service-picker-search'),
                  controller: _searchController,
                  onChanged: (value) => setState(() => _query = value),
                  textInputAction: TextInputAction.search,
                  hint: '搜索服务名称、分类或关键词…',
                  prefixIcon: const Icon(Icons.search_rounded, size: 20),
                  suffixIcon: _query.isEmpty
                      ? null
                      : ThudoIconButton(
                          tooltip: '清空搜索',
                          icon: const Icon(Icons.close_rounded, size: 18),
                          onPressed: () {
                            _searchController.clear();
                            setState(() => _query = '');
                          },
                        ),
                ),
              ),
            ),
            const SizedBox(height: 8),
            Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 6,
              runSpacing: 6,
              children: [
                ThudoFilterPill(
                  key: const ValueKey('picker-category-all'),
                  label: '全部',
                  selected: _selectedCategory == null,
                  expand: false,
                  onPressed: () => setState(() => _selectedCategory = null),
                ),
                for (final category in categories)
                  ThudoFilterPill(
                    key: ValueKey('picker-category-${category.name}'),
                    label: category.label,
                    selected: _selectedCategory == category,
                    expand: false,
                    onPressed: () =>
                        setState(() => _selectedCategory = category),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            Expanded(
              child: allPinned && normalizedQuery.isEmpty
                  ? Center(
                      child: Text(
                        '全部校园服务均已添加到概览',
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    )
                  : ordered.isEmpty
                  ? Center(
                      child: Text(
                        '没有匹配的校园服务',
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    )
                  : ListView.separated(
                      itemCount: ordered.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 4),
                      itemBuilder: (context, index) {
                        final option = ordered[index];
                        final isPinned = widget.pinnedServiceIds.contains(
                          option.id,
                        );
                        final isSelected = _selectedIds.contains(option.id);
                        final accent = serviceCategoryAccent(
                          context,
                          option.category,
                        );

                        return Material(
                          key: ValueKey('picker-option-${option.id}'),
                          color: isSelected
                              ? scheme.primaryContainer.withValues(alpha: 0.35)
                              : isPinned
                              ? scheme.surfaceContainerLowest
                              : scheme.surfaceContainerLow,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                            side: BorderSide(
                              color: isSelected
                                  ? scheme.primary.withValues(alpha: 0.65)
                                  : scheme.outlineVariant.withValues(
                                      alpha: 0.55,
                                    ),
                            ),
                          ),
                          clipBehavior: Clip.antiAlias,
                          child: ThudoTappable(
                            onTap: isPinned ? null : () => _toggle(option.id),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 7,
                              ),
                              child: Row(
                                children: [
                                  Container(
                                    width: 30,
                                    height: 30,
                                    decoration: BoxDecoration(
                                      color: accent.withValues(alpha: 0.12),
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                    alignment: Alignment.center,
                                    child: Icon(
                                      option.icon,
                                      size: 16,
                                      color: accent,
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Row(
                                          children: [
                                            Flexible(
                                              child: Text(
                                                option.title,
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: theme
                                                    .textTheme
                                                    .titleSmall
                                                    ?.copyWith(
                                                      color: isPinned
                                                          ? scheme
                                                                .onSurfaceVariant
                                                          : null,
                                                    ),
                                              ),
                                            ),
                                            const SizedBox(width: 6),
                                            Container(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                    horizontal: 6,
                                                    vertical: 1,
                                                  ),
                                              decoration: BoxDecoration(
                                                color: accent.withValues(
                                                  alpha: 0.1,
                                                ),
                                                borderRadius:
                                                    BorderRadius.circular(999),
                                              ),
                                              child: Text(
                                                option.category.label,
                                                style: theme
                                                    .textTheme
                                                    .labelSmall
                                                    ?.copyWith(
                                                      color: accent,
                                                      fontSize: 10,
                                                    ),
                                              ),
                                            ),
                                          ],
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          option.summary,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: theme.textTheme.bodySmall
                                              ?.copyWith(
                                                color: scheme.onSurfaceVariant,
                                              ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  if (isPinned)
                                    Text(
                                      '已添加',
                                      style: theme.textTheme.labelSmall
                                          ?.copyWith(
                                            color: scheme.onSurfaceVariant,
                                          ),
                                    )
                                  else
                                    Icon(
                                      isSelected
                                          ? Icons.check_circle_rounded
                                          : Icons.add_circle_outline_rounded,
                                      size: 20,
                                      color: isSelected
                                          ? scheme.primary
                                          : scheme.onSurfaceVariant,
                                    ),
                                ],
                              ),
                            ),
                          ),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
      actions: [
        FButton(
          variant: FButtonVariant.ghost,
          size: FButtonSizeVariant.sm,
          onPress: () => Navigator.of(context).pop(),
          child: const Text('取消'),
        ),
        FButton(
          key: const ValueKey('confirm-add-services'),
          variant: FButtonVariant.primary,
          size: FButtonSizeVariant.sm,
          onPress: _selectedIds.isEmpty
              ? null
              : () => Navigator.of(
                  context,
                ).pop(List<String>.unmodifiable(_selectedIds)),
          child: Text(
            _selectedIds.isEmpty ? '添加' : '添加 (${_selectedIds.length})',
          ),
        ),
      ],
    );
  }
}

class OverviewCustomizationDialog extends StatefulWidget {
  const OverviewCustomizationDialog({
    super.key,
    required this.value,
    required this.onSave,
    this.catalogServices = const [],
    this.peerServices = const [],
  });

  final DashboardPreferences value;
  final Future<void> Function(DashboardPreferences) onSave;
  final List<ServiceItem> catalogServices;
  final List<ServiceItem> peerServices;

  @override
  State<OverviewCustomizationDialog> createState() => _CustomizationState();
}

class _CustomizationState extends State<OverviewCustomizationDialog> {
  late DashboardPreferences _draft = widget.value;
  bool _saving = false;
  String? _error;

  void _moveSection(int index, int delta) {
    final order = [..._draft.sectionOrder];
    final item = order.removeAt(index);
    order.insert(index + delta, item);
    setState(() => _draft = _draft.copyWith(sectionOrder: order));
  }

  void _movePin(int index, int delta) {
    final pins = [..._draft.pinnedServices];
    final target = index + delta;
    if (target < 0 || target >= pins.length) return;
    final item = pins.removeAt(index);
    pins.insert(target, item);
    setState(() => _draft = _draft.copyWith(pinnedServices: pins));
  }

  void _reorderPin(int oldIndex, int newIndex) {
    final pins = [..._draft.pinnedServices];
    final item = pins.removeAt(oldIndex);
    pins.insert(newIndex, item);
    setState(() => _draft = _draft.copyWith(pinnedServices: pins));
  }

  void _removePin(String serviceId) {
    if (_draft.pinnedServices.length <= 1) return;
    final pins = [..._draft.pinnedServices]..remove(serviceId);
    setState(() => _draft = _draft.copyWith(pinnedServices: pins));
  }

  Future<void> _openAddCardsPicker() async {
    final added = await showServiceCardPicker(
      context,
      pinnedServiceIds: _draft.pinnedServices,
      catalogServices: widget.catalogServices,
      peerServices: widget.peerServices,
    );
    if (!mounted || added == null || added.isEmpty) return;
    final pins = [..._draft.pinnedServices];
    for (final id in added) {
      if (!pins.contains(id)) {
        pins.add(id);
      }
    }
    setState(() => _draft = _draft.copyWith(pinnedServices: pins));
  }

  Future<void> _confirmResetDefaults() async {
    if (_saving) return;
    final confirmed = await showThudoDialog<bool>(
      context: context,
      builder: (dialogContext) => ThudoDialog(
        title: const Text('恢复默认首页设置？'),
        constraints: const BoxConstraints(minWidth: 280, maxWidth: 420),
        body: const Text('将重置模块顺序、显示状态、已固定的校园服务卡片及布局选项。此操作在点击「保存」后生效。'),
        actions: [
          FButton(
            variant: FButtonVariant.ghost,
            size: FButtonSizeVariant.sm,
            onPress: () => Navigator.of(dialogContext).pop(false),
            child: const Text('取消'),
          ),
          FButton(
            key: const ValueKey('confirm-reset-overview-defaults'),
            variant: FButtonVariant.destructive,
            size: FButtonSizeVariant.sm,
            onPress: () => Navigator.of(dialogContext).pop(true),
            child: const Text('恢复默认'),
          ),
        ],
      ),
    );
    if (confirmed == true && mounted) {
      setState(() => _draft = const DashboardPreferences());
    }
  }

  Future<void> _save() async {
    if (_saving) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await widget.onSave(_draft);
      if (mounted) Navigator.of(context).pop();
    } on Object catch (error) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = (error is ThuKitFailure || error is ThuKitException)
              ? thuKitErrorMessage(error)
              : '设置未保存，请检查登录状态后重试';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final options = resolveDashboardServiceOptions(
      catalogServices: widget.catalogServices,
      peerServices: widget.peerServices,
    );
    final optionById = {for (final option in options) option.id: option};

    final viewport = MediaQuery.sizeOf(context);
    final dialogMinWidth = viewport.width < 360 ? 280.0 : 320.0;
    final dialogMaxWidth = (viewport.width * 0.92).clamp(320.0, 640.0);
    final maxBodyHeight = (viewport.height * 0.68).clamp(320.0, 640.0);

    return PopScope(
      canPop: !_saving,
      child: ThudoDialog(
        title: const Text('定制首页'),
        constraints: BoxConstraints(
          minWidth: dialogMinWidth,
          maxWidth: dialogMaxWidth,
        ),
        body: SizedBox(
          width: dialogMaxWidth,
          child: ConstrainedBox(
            constraints: BoxConstraints(maxHeight: maxBodyHeight),
            child: SingleChildScrollView(
            child: AbsorbPointer(
              absorbing: _saving,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    '模块顺序与显示',
                    style: TextStyle(fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 6),
                  for (var i = 0; i < _draft.sectionOrder.length; i++)
                    Container(
                      margin: const EdgeInsets.only(bottom: 4),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: scheme.surfaceContainerLow,
                        borderRadius: BorderRadius.circular(9),
                        border: Border.all(
                          color: scheme.outlineVariant.withValues(alpha: 0.55),
                        ),
                      ),
                      child: Row(
                        children: [
                          ThudoCheckbox(
                            key: ValueKey('section-${_draft.sectionOrder[i]}'),
                            value: !_draft.hiddenSections.contains(
                              _draft.sectionOrder[i],
                            ),
                            onChanged: (visible) {
                              final hidden = [..._draft.hiddenSections];
                              final key = _draft.sectionOrder[i];
                              if (visible) {
                                hidden.remove(key);
                              } else if (hidden.length < 2) {
                                hidden.add(key);
                              }
                              setState(
                                () => _draft = _draft.copyWith(
                                  hiddenSections: hidden,
                                ),
                              );
                            },
                          ),
                          Expanded(
                            child: Text(
                              dashboardSectionLabels[_draft.sectionOrder[i]]!,
                              style: theme.textTheme.bodyMedium?.copyWith(
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ),
                          ThudoIconButton(
                            tooltip:
                                '上移${dashboardSectionLabels[_draft.sectionOrder[i]]}',
                            onPressed:
                                i == 0 ? null : () => _moveSection(i, -1),
                            icon: const Icon(Icons.arrow_upward, size: 17),
                          ),
                          ThudoIconButton(
                            tooltip:
                                '下移${dashboardSectionLabels[_draft.sectionOrder[i]]}',
                            onPressed: i == _draft.sectionOrder.length - 1
                                ? null
                                : () => _moveSection(i, 1),
                            icon: const Icon(Icons.arrow_downward, size: 17),
                          ),
                        ],
                      ),
                    ),
                  const SizedBox(height: 2),
                  Text(
                    '至少保留一个模块。未选中的服务仍可在「全部服务」中打开。',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          '校园服务卡片 · 已选 ${_draft.pinnedServices.length} 项',
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                      ),
                      FButton(
                        key: const ValueKey('add-service-card-button'),
                        variant: FButtonVariant.secondary,
                        size: FButtonSizeVariant.sm,
                        mainAxisSize: MainAxisSize.min,
                        onPress: _openAddCardsPicker,
                        prefix: const Icon(Icons.add_rounded, size: 16),
                        child: const Text('添加卡片'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '拖动或点击箭头调整顺序，可自由添加全部 ${options.length} 项校园服务（至少保留 1 项）。',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 8),
                  ReorderableListView.builder(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    buildDefaultDragHandles: false,
                    itemCount: _draft.pinnedServices.length,
                    onReorderItem: _reorderPin,
                    proxyDecorator: (child, index, animation) {
                      return AnimatedBuilder(
                        animation: animation,
                        builder: (context, child) {
                          final t = Curves.easeOutCubic.transform(
                            animation.value,
                          );
                          final scale = 1.0 + 0.02 * t;
                          return Transform.scale(
                            scale: scale,
                            child: Material(
                              color: Colors.transparent,
                              elevation: 6 * t,
                              shadowColor: scheme.shadow.withValues(
                                alpha: 0.24,
                              ),
                              borderRadius: BorderRadius.circular(10),
                              child: DecoratedBox(
                                position: DecorationPosition.foreground,
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(10),
                                  border: Border.all(
                                    color: scheme.primary.withValues(
                                      alpha: 0.65 * t,
                                    ),
                                    width: 1.5,
                                  ),
                                ),
                                child: child,
                              ),
                            ),
                          );
                        },
                        child: child,
                      );
                    },
                    itemBuilder: (context, index) {
                      final id = _draft.pinnedServices[index];
                      final option = optionById[id];
                      final label =
                          option?.title ?? dashboardServiceLabels[id] ?? id;
                      final category = option?.category ?? ServiceCategory.other;
                      final icon = option?.icon ?? Icons.widgets_outlined;
                      final accent = serviceCategoryAccent(context, category);
                      final canRemove = _draft.pinnedServices.length > 1;

                      return Container(
                        key: ValueKey('pinned-service-$id'),
                        margin: const EdgeInsets.only(bottom: 4),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: scheme.surfaceContainerLow,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: scheme.outlineVariant.withValues(alpha: 0.6),
                          ),
                        ),
                        child: Row(
                          children: [
                            ReorderableDragStartListener(
                              index: index,
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 4,
                                  vertical: 4,
                                ),
                                child: Icon(
                                  Icons.drag_handle_rounded,
                                  size: 18,
                                  color: scheme.onSurfaceVariant,
                                ),
                              ),
                            ),
                            const SizedBox(width: 4),
                            Icon(icon, size: 18, color: accent),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    label,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: theme.textTheme.bodyMedium?.copyWith(
                                      fontWeight: FontWeight.w500,
                                    ),
                                  ),
                                  Text(
                                    category.label,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: theme.textTheme.labelSmall?.copyWith(
                                      color: scheme.onSurfaceVariant,
                                      fontSize: 11,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            ThudoIconButton(
                              tooltip: '上移$label',
                              onPressed: index == 0
                                  ? null
                                  : () => _movePin(index, -1),
                              icon: const Icon(Icons.arrow_upward, size: 17),
                            ),
                            ThudoIconButton(
                              tooltip: '下移$label',
                              onPressed:
                                  index == _draft.pinnedServices.length - 1
                                  ? null
                                  : () => _movePin(index, 1),
                              icon: const Icon(Icons.arrow_downward, size: 17),
                            ),
                            ThudoIconButton(
                              tooltip: '移除$label',
                              onPressed: canRemove
                                  ? () => _removePin(id)
                                  : null,
                              icon: Icon(
                                Icons.close_rounded,
                                size: 17,
                                color: canRemove
                                    ? scheme.error
                                    : scheme.onSurfaceVariant.withValues(
                                        alpha: 0.35,
                                      ),
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                  const SizedBox(height: 10),
                  SwitchListTile.adaptive(
                    dense: true,
                    visualDensity: const VisualDensity(vertical: -2),
                    contentPadding: EdgeInsets.zero,
                    title: const Text('紧凑布局'),
                    subtitle: const Text('减少模块间距，优先显示近期内容'),
                    value: _draft.compact,
                    onChanged: (value) => setState(
                      () => _draft = _draft.copyWith(compact: value),
                    ),
                  ),
                  SwitchListTile.adaptive(
                    dense: true,
                    visualDensity: const VisualDensity(vertical: -2),
                    contentPadding: EdgeInsets.zero,
                    title: const Text('自动更新首页'),
                    subtitle: const Text('打开首页时更新内容'),
                    value: _draft.autoRefresh,
                    onChanged: (value) => setState(
                      () => _draft = _draft.copyWith(autoRefresh: value),
                    ),
                  ),
                  SwitchListTile.adaptive(
                    dense: true,
                    visualDensity: const VisualDensity(vertical: -2),
                    contentPadding: EdgeInsets.zero,
                    title: const Text('首页显示服务数据'),
                    subtitle: const Text('显示课程、余额等信息；关闭后停止自动加载。'),
                    value: _draft.preload,
                    onChanged: (value) => setState(
                      () => _draft = _draft.copyWith(preload: value),
                    ),
                  ),
                  if (_error != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 10),
                      child: Text(
                        _error!,
                        style: TextStyle(color: scheme.error),
                      ),
                    ),
                ],
              ),
            ),
          ),
          ),
        ),
        actions: [
          FButton(
            variant: FButtonVariant.ghost,
            size: FButtonSizeVariant.sm,
            onPress: _saving ? null : _confirmResetDefaults,
            child: const Text('恢复默认'),
          ),
          FButton(
            variant: FButtonVariant.ghost,
            size: FButtonSizeVariant.sm,
            onPress: _saving ? null : () => Navigator.of(context).pop(),
            child: const Text('取消'),
          ),
          FButton(
            variant: FButtonVariant.primary,
            size: FButtonSizeVariant.sm,
            onPress: _saving ? null : _save,
            child: Text(_saving ? '正在保存…' : '保存'),
          ),
        ],
      ),
    );
  }
}
