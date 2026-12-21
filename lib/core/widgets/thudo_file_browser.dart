import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'thudo_responsive.dart';
import 'thudo_surface.dart';
import 'thudo_visual_primitives.dart';

/// Display layout mode inspired by macOS Finder.
enum ThudoFileBrowserViewMode {
  /// Compact table-like list with sortable column headers.
  list,

  /// Icon grid with large tinted thumbnails and centered labels.
  grid,

  /// Dense multi-column metadata cards.
  cards,
}

/// Sortable columns for [ThudoFileBrowser].
enum ThudoFileBrowserSortField {
  name,
  date,
  size,
  kind,
}

/// A single metadata row shown inside the Quick Look preview modal.
@immutable
class ThudoFileMetadataRow {
  const ThudoFileMetadataRow({required this.label, required this.value});

  final String label;
  final String value;
}

/// Descriptor for one item rendered by [ThudoFileBrowser].
@immutable
class ThudoFileItem {
  const ThudoFileItem({
    required this.id,
    required this.name,
    required this.icon,
    required this.accentColor,
    this.isDir = false,
    this.subtitle,
    this.description,
    this.extensionLabel,
    this.sizeLabel,
    this.sizeBytes,
    this.dateLabel,
    this.dateSortKey,
    this.badgeLabel,
    this.badgeTone = ThudoStatusTone.neutral,
    this.highlighted = false,
    this.metadataRows = const <ThudoFileMetadataRow>[],
    this.onOpen,
    this.trailing,
    this.quickLookActions,
    this.previewBuilder,
  });

  final String id;
  final String name;
  final IconData icon;
  final Color accentColor;
  final bool isDir;
  final String? subtitle;
  final String? description;
  final String? extensionLabel;
  final String? sizeLabel;
  final int? sizeBytes;
  final String? dateLabel;
  final String? dateSortKey;
  final String? badgeLabel;
  final ThudoStatusTone badgeTone;
  final bool highlighted;
  final List<ThudoFileMetadataRow> metadataRows;
  final VoidCallback? onOpen;
  final Widget? trailing;
  final Widget Function(BuildContext context, VoidCallback close)?
  quickLookActions;

  /// Optional custom content preview rendered inside the Quick Look hero area
  /// (e.g. image thumbnail, text excerpt, or PDF page preview).
  final Widget Function(BuildContext context)? previewBuilder;
}

/// Batch action shown when one or more items are selected.
@immutable
class ThudoFileBatchAction {
  const ThudoFileBatchAction({
    required this.label,
    required this.icon,
    required this.onPressed,
    this.destructive = false,
  });

  final String label;
  final IconData icon;
  final void Function(List<ThudoFileItem> selected) onPressed;
  final bool destructive;
}

/// Toolbar + Finder-style multi-view file browser (`list` / `grid` / `cards`)
/// with sorting, multi-select batch bar, and Quick Look preview modal.
class ThudoFileBrowser extends StatefulWidget {
  const ThudoFileBrowser({
    super.key,
    required this.items,
    this.initialViewMode = ThudoFileBrowserViewMode.list,
    this.viewModeKeyPrefix = 'file_browser',
    this.enableSelection = true,
    this.enableQuickLook = true,
    this.enableSorting = true,
    this.foldersFirst = true,
    this.batchActions = const <ThudoFileBatchAction>[],
    this.cardBuilder,
    this.emptyState,
    this.toolbarLeading,
    this.toolbarTrailing,
    this.shrinkWrap = false,
    this.physics,
    this.padding = EdgeInsets.zero,
    this.cardMinWidth = 300,
    this.cardMaxColumns = 3,
    this.gridTileWidth = 132,
  });

  final List<ThudoFileItem> items;
  final ThudoFileBrowserViewMode initialViewMode;
  final String viewModeKeyPrefix;
  final bool enableSelection;
  final bool enableQuickLook;
  final bool enableSorting;
  final bool foldersFirst;
  final List<ThudoFileBatchAction> batchActions;
  final Widget Function(
    BuildContext context,
    ThudoFileItem item,
    bool selected,
    bool selectionMode,
    VoidCallback toggleSelect,
    VoidCallback openQuickLook,
  )?
  cardBuilder;
  final Widget? emptyState;
  final Widget? toolbarLeading;
  final Widget? toolbarTrailing;
  final bool shrinkWrap;
  final ScrollPhysics? physics;
  final EdgeInsetsGeometry padding;
  final double cardMinWidth;
  final int cardMaxColumns;
  final double gridTileWidth;

  @override
  State<ThudoFileBrowser> createState() => _ThudoFileBrowserState();
}

class _ThudoFileBrowserState extends State<ThudoFileBrowser> {
  late ThudoFileBrowserViewMode _viewMode = widget.initialViewMode;
  ThudoFileBrowserSortField _sortField = ThudoFileBrowserSortField.name;
  bool _sortAscending = true;
  bool _selectionMode = false;
  final Set<String> _selectedIds = <String>{};

  @override
  void didUpdateWidget(covariant ThudoFileBrowser oldWidget) {
    super.didUpdateWidget(oldWidget);
    final validIds = widget.items.map((e) => e.id).toSet();
    _selectedIds.removeWhere((id) => !validIds.contains(id));
    if (_selectedIds.isEmpty && _selectionMode && widget.items.isEmpty) {
      _selectionMode = false;
    }
  }

  List<ThudoFileItem> get _sortedItems {
    final copy = List<ThudoFileItem>.of(widget.items);
    if (!widget.enableSorting) return copy;
    copy.sort((a, b) {
      if (widget.foldersFirst && a.isDir != b.isDir) {
        return a.isDir ? -1 : 1;
      }
      int cmp;
      switch (_sortField) {
        case ThudoFileBrowserSortField.name:
          cmp = a.name.toLowerCase().compareTo(b.name.toLowerCase());
          break;
        case ThudoFileBrowserSortField.size:
          cmp = (a.sizeBytes ?? -1).compareTo(b.sizeBytes ?? -1);
          break;
        case ThudoFileBrowserSortField.date:
          cmp = (a.dateSortKey ?? a.dateLabel ?? '').compareTo(
            b.dateSortKey ?? b.dateLabel ?? '',
          );
          break;
        case ThudoFileBrowserSortField.kind:
          final ka = a.isDir ? '0' : (a.extensionLabel ?? '').toLowerCase();
          final kb = b.isDir ? '0' : (b.extensionLabel ?? '').toLowerCase();
          cmp = ka.compareTo(kb);
          break;
      }
      if (cmp == 0) {
        cmp = a.name.toLowerCase().compareTo(b.name.toLowerCase());
      }
      return _sortAscending ? cmp : -cmp;
    });
    return copy;
  }

  void _toggleSort(ThudoFileBrowserSortField field) {
    setState(() {
      if (_sortField == field) {
        _sortAscending = !_sortAscending;
      } else {
        _sortField = field;
        _sortAscending = field != ThudoFileBrowserSortField.date;
      }
    });
  }

  void _toggleSelection(String id) {
    setState(() {
      if (_selectedIds.contains(id)) {
        _selectedIds.remove(id);
      } else {
        _selectedIds.add(id);
        _selectionMode = true;
      }
    });
  }

  void _selectAllOrClear(List<ThudoFileItem> sorted) {
    setState(() {
      if (_selectedIds.length == sorted.length && sorted.isNotEmpty) {
        _selectedIds.clear();
      } else {
        _selectedIds
          ..clear()
          ..addAll(sorted.map((e) => e.id));
        _selectionMode = true;
      }
    });
  }

  void _exitSelectionMode() {
    setState(() {
      _selectionMode = false;
      _selectedIds.clear();
    });
  }

  void _openQuickLook(List<ThudoFileItem> sorted, int initialIndex) {
    if (!widget.enableQuickLook || sorted.isEmpty) return;
    showThudoFileQuickLook(
      context: context,
      items: sorted,
      initialIndex: initialIndex,
    );
  }

  @override
  Widget build(BuildContext context) {
    final sorted = _sortedItems;
    final selectedItems = sorted
        .where((item) => _selectedIds.contains(item.id))
        .toList(growable: false);

    final toolbar = _buildToolbar(context, sorted);
    final batchBar =
        (_selectionMode || selectedItems.isNotEmpty) && widget.enableSelection
        ? _buildBatchBar(context, sorted, selectedItems)
        : null;

    Widget content;
    if (sorted.isEmpty) {
      content =
          widget.emptyState ??
          const Center(
            child: Padding(
              padding: EdgeInsets.all(24),
              child: Text('暂无文件'),
            ),
          );
    } else {
      switch (_viewMode) {
        case ThudoFileBrowserViewMode.list:
          content = _buildListView(context, sorted);
          break;
        case ThudoFileBrowserViewMode.grid:
          content = _buildIconGridView(context, sorted);
          break;
        case ThudoFileBrowserViewMode.cards:
          content = _buildCardsView(context, sorted);
          break;
      }
    }

    if (widget.shrinkWrap) {
      return Padding(
        padding: widget.padding,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            toolbar,
            if (batchBar != null) ...[
              const SizedBox(height: 6),
              batchBar,
            ],
            const SizedBox(height: 8),
            content,
          ],
        ),
      );
    }

    return Padding(
      padding: widget.padding,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          toolbar,
          if (batchBar != null) ...[
            const SizedBox(height: 6),
            batchBar,
          ],
          const SizedBox(height: 8),
          Expanded(
            child: sorted.isEmpty
                ? content
                : SingleChildScrollView(
                    physics: widget.physics,
                    child: content,
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildToolbar(BuildContext context, List<ThudoFileItem> sorted) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Wrap(
      spacing: 8,
      runSpacing: 6,
      crossAxisAlignment: WrapCrossAlignment.center,
      alignment: WrapAlignment.spaceBetween,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (widget.toolbarLeading != null) ...[
              widget.toolbarLeading!,
              const SizedBox(width: 8),
            ],
            Text(
              '共 ${sorted.length} 项',
              style: theme.textTheme.labelMedium?.copyWith(
                color: scheme.onSurfaceVariant,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ],
        ),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            if (widget.toolbarTrailing != null) widget.toolbarTrailing!,
            if (widget.enableSelection && sorted.isNotEmpty)
              _ToolbarChipButton(
                key: Key('${widget.viewModeKeyPrefix}_toggle_select'),
                icon: _selectionMode
                    ? Icons.check_box_rounded
                    : Icons.checklist_rounded,
                label: _selectionMode ? '完成' : '多选',
                active: _selectionMode,
                onTap: () {
                  if (_selectionMode) {
                    _exitSelectionMode();
                  } else {
                    setState(() => _selectionMode = true);
                  }
                },
              ),
            // Finder-style view mode segmented switcher.
            Container(
              decoration: BoxDecoration(
                color: scheme.surfaceContainerHighest.withValues(alpha: 0.65),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: scheme.outlineVariant.withValues(alpha: 0.5),
                ),
              ),
              padding: const EdgeInsets.all(2),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _ViewModeButton(
                    key: Key('${widget.viewModeKeyPrefix}_view_list'),
                    icon: Icons.view_list_rounded,
                    tooltip: '列表视图',
                    active: _viewMode == ThudoFileBrowserViewMode.list,
                    onTap: () =>
                        setState(() => _viewMode = ThudoFileBrowserViewMode.list),
                  ),
                  _ViewModeButton(
                    key: Key('${widget.viewModeKeyPrefix}_view_grid'),
                    icon: Icons.grid_view_rounded,
                    tooltip: '图标视图',
                    active: _viewMode == ThudoFileBrowserViewMode.grid,
                    onTap: () =>
                        setState(() => _viewMode = ThudoFileBrowserViewMode.grid),
                  ),
                  _ViewModeButton(
                    key: Key('${widget.viewModeKeyPrefix}_view_cards'),
                    icon: Icons.view_agenda_outlined,
                    tooltip: '卡片视图',
                    active: _viewMode == ThudoFileBrowserViewMode.cards,
                    onTap: () => setState(
                      () => _viewMode = ThudoFileBrowserViewMode.cards,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildBatchBar(
    BuildContext context,
    List<ThudoFileItem> sorted,
    List<ThudoFileItem> selectedItems,
  ) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final allSelected =
        sorted.isNotEmpty && selectedItems.length == sorted.length;
    return Container(
      key: Key('${widget.viewModeKeyPrefix}_batch_bar'),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: scheme.primaryContainer.withValues(alpha: 0.45),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: scheme.primary.withValues(alpha: 0.25),
        ),
      ),
      child: Wrap(
        spacing: 8,
        runSpacing: 6,
        crossAxisAlignment: WrapCrossAlignment.center,
        alignment: WrapAlignment.spaceBetween,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.check_circle_rounded, size: 16, color: scheme.primary),
              const SizedBox(width: 6),
              Text(
                '已选 ${selectedItems.length} 项',
                style: theme.textTheme.labelMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: scheme.onSurface,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
              const SizedBox(width: 8),
              InkWell(
                borderRadius: BorderRadius.circular(6),
                onTap: () => _selectAllOrClear(sorted),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 2,
                  ),
                  child: Text(
                    allSelected ? '取消全选' : '全选',
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: scheme.primary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
            ],
          ),
          Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 6,
            runSpacing: 4,
            children: [
              for (final action in widget.batchActions)
                _ToolbarChipButton(
                  icon: action.icon,
                  label: action.label,
                  active: false,
                  destructive: action.destructive,
                  enabled: selectedItems.isNotEmpty,
                  onTap: () => action.onPressed(selectedItems),
                ),
              _ToolbarChipButton(
                icon: Icons.close_rounded,
                label: '退出',
                active: false,
                onTap: _exitSelectionMode,
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildListView(BuildContext context, List<ThudoFileItem> sorted) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return LayoutBuilder(
      builder: (context, constraints) {
        final showWideColumns = constraints.maxWidth >= 560;
        return Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: scheme.outlineVariant.withValues(alpha: 0.28),
            ),
            color: scheme.surface,
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Finder sortable column header.
              if (widget.enableSorting)
                Container(
                  color: scheme.surfaceContainerHighest.withValues(alpha: 0.45),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  child: Row(
                    children: [
                      if (_selectionMode) const SizedBox(width: 28),
                      const SizedBox(width: 30),
                      Expanded(
                        flex: 5,
                        child: _SortHeaderCell(
                          label: '名称',
                          active: _sortField == ThudoFileBrowserSortField.name,
                          ascending: _sortAscending,
                          onTap: () =>
                              _toggleSort(ThudoFileBrowserSortField.name),
                        ),
                      ),
                      if (showWideColumns) ...[
                        Expanded(
                          flex: 2,
                          child: _SortHeaderCell(
                            label: '修改日期',
                            active:
                                _sortField == ThudoFileBrowserSortField.date,
                            ascending: _sortAscending,
                            onTap: () =>
                                _toggleSort(ThudoFileBrowserSortField.date),
                          ),
                        ),
                        Expanded(
                          flex: 1,
                          child: _SortHeaderCell(
                            label: '大小',
                            active:
                                _sortField == ThudoFileBrowserSortField.size,
                            ascending: _sortAscending,
                            alignment: Alignment.centerRight,
                            onTap: () =>
                                _toggleSort(ThudoFileBrowserSortField.size),
                          ),
                        ),
                        Expanded(
                          flex: 1,
                          child: _SortHeaderCell(
                            label: '类型',
                            active:
                                _sortField == ThudoFileBrowserSortField.kind,
                            ascending: _sortAscending,
                            alignment: Alignment.centerRight,
                            onTap: () =>
                                _toggleSort(ThudoFileBrowserSortField.kind),
                          ),
                        ),
                      ],
                      const SizedBox(width: 84),
                    ],
                  ),
                ),
              for (var i = 0; i < sorted.length; i++) ...[
                if (i > 0 || widget.enableSorting)
                  Divider(
                    height: 1,
                    thickness: 0.75,
                    color: scheme.outlineVariant.withValues(alpha: 0.22),
                  ),
                _buildListRow(
                  context,
                  sorted,
                  sorted[i],
                  i,
                  showWideColumns: showWideColumns,
                ),
              ],
            ],
          ),
        );
      },
    );
  }

  Widget _buildListRow(
    BuildContext context,
    List<ThudoFileItem> sorted,
    ThudoFileItem item,
    int index, {
    required bool showWideColumns,
  }) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final selected = _selectedIds.contains(item.id);
    final isZebra = index.isOdd;
    final bgColor = selected
        ? scheme.primaryContainer.withValues(alpha: 0.38)
        : isZebra
        ? scheme.surfaceContainerLowest.withValues(alpha: 0.5)
        : Colors.transparent;

    return Material(
      color: bgColor,
      child: InkWell(
        hoverColor: scheme.primary.withValues(alpha: 0.05),
        splashColor: scheme.primary.withValues(alpha: 0.08),
        onTap: () {
          if (_selectionMode) {
            _toggleSelection(item.id);
          } else if (item.onOpen != null) {
            item.onOpen!();
          } else {
            _openQuickLook(sorted, index);
          }
        },
        onLongPress: widget.enableSelection
            ? () => _toggleSelection(item.id)
            : null,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
          child: Row(
            children: [
              if (_selectionMode)
                SizedBox(
                  width: 28,
                  height: 24,
                  child: Checkbox(
                    value: selected,
                    onChanged: (_) => _toggleSelection(item.id),
                    visualDensity: VisualDensity.compact,
                    materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                ),
              Container(
                width: 26,
                height: 26,
                decoration: BoxDecoration(
                  color: item.accentColor.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(6),
                ),
                alignment: Alignment.center,
                child: Icon(item.icon, size: 16, color: item.accentColor),
              ),
              const SizedBox(width: 8),
              Expanded(
                flex: 5,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            item.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodyMedium?.copyWith(
                              fontWeight: item.highlighted || selected
                                  ? FontWeight.w700
                                  : FontWeight.w500,
                            ),
                          ),
                        ),
                        if (item.badgeLabel != null &&
                            item.badgeLabel!.isNotEmpty) ...[
                          const SizedBox(width: 6),
                          ThudoStatusPill(
                            label: item.badgeLabel!,
                            tone: item.badgeTone,
                            compact: true,
                          ),
                        ],
                      ],
                    ),
                    if (!showWideColumns &&
                        (item.subtitle ?? item.sizeLabel ?? item.dateLabel) !=
                            null)
                      Text(
                        [
                          if ((item.sizeLabel ?? '').isNotEmpty) item.sizeLabel!,
                          if ((item.dateLabel ?? '').isNotEmpty) item.dateLabel!,
                          if ((item.subtitle ?? '').isNotEmpty) item.subtitle!,
                        ].join(' · '),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                  ],
                ),
              ),
              if (showWideColumns) ...[
                Expanded(
                  flex: 2,
                  child: Text(
                    item.dateLabel ?? '—',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
                Expanded(
                  flex: 1,
                  child: Text(
                    item.isDir ? '—' : (item.sizeLabel ?? '—'),
                    textAlign: TextAlign.right,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
                Expanded(
                  flex: 1,
                  child: Text(
                    item.isDir ? '文件夹' : (item.extensionLabel ?? '文件'),
                    textAlign: TextAlign.right,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ],
              const SizedBox(width: 6),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (widget.enableQuickLook)
                    IconButton(
                      tooltip: '快速预览',
                      visualDensity: VisualDensity.compact,
                      constraints: const BoxConstraints(
                        minWidth: 28,
                        minHeight: 28,
                      ),
                      padding: EdgeInsets.zero,
                      icon: Icon(
                        Icons.visibility_outlined,
                        size: 16,
                        color: scheme.onSurfaceVariant,
                      ),
                      onPressed: () => _openQuickLook(sorted, index),
                    ),
                  if (item.trailing != null) item.trailing!,
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildIconGridView(BuildContext context, List<ThudoFileItem> sorted) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return LayoutBuilder(
      builder: (context, constraints) {
        final available = constraints.maxWidth.isFinite
            ? constraints.maxWidth
            : 600.0;
        final cols = (available / widget.gridTileWidth).floor().clamp(2, 8);
        const gap = 10.0;
        final tileWidth = (available - gap * (cols - 1)) / cols;
        return Wrap(
          spacing: gap,
          runSpacing: gap,
          children: [
            for (var i = 0; i < sorted.length; i++)
              Builder(
                builder: (context) {
                  final item = sorted[i];
                  final selected = _selectedIds.contains(item.id);
                  return SizedBox(
                    width: tileWidth,
                    child: Material(
                      color: selected
                          ? scheme.primaryContainer.withValues(alpha: 0.42)
                          : scheme.surfaceContainerLowest,
                      borderRadius: BorderRadius.circular(12),
                      clipBehavior: Clip.antiAlias,
                      child: InkWell(
                        hoverColor: scheme.primary.withValues(alpha: 0.06),
                        splashColor: scheme.primary.withValues(alpha: 0.1),
                        onTap: () {
                          if (_selectionMode) {
                            _toggleSelection(item.id);
                          } else if (item.onOpen != null) {
                            item.onOpen!();
                          } else {
                            _openQuickLook(sorted, i);
                          }
                        },
                        onLongPress: widget.enableSelection
                            ? () => _toggleSelection(item.id)
                            : null,
                        child: Container(
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: selected
                                  ? scheme.primary.withValues(alpha: 0.6)
                                  : scheme.outlineVariant.withValues(
                                      alpha: 0.24,
                                    ),
                              width: selected ? 1.5 : 1,
                            ),
                          ),
                          padding: const EdgeInsets.fromLTRB(8, 12, 8, 10),
                          child: Stack(
                            children: [
                              Column(
                                mainAxisSize: MainAxisSize.min,
                                crossAxisAlignment: CrossAxisAlignment.center,
                                children: [
                                  const SizedBox(height: 2),
                                  Center(
                                    child: Container(
                                      width: 52,
                                      height: 52,
                                      decoration: BoxDecoration(
                                        color: item.accentColor.withValues(
                                          alpha: 0.14,
                                        ),
                                        borderRadius: BorderRadius.circular(14),
                                      ),
                                      alignment: Alignment.center,
                                      child: Icon(
                                        item.icon,
                                        size: 30,
                                        color: item.accentColor,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(height: 8),
                                  Text(
                                    item.name,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    textAlign: TextAlign.center,
                                    style: theme.textTheme.bodySmall?.copyWith(
                                      fontWeight: FontWeight.w600,
                                      height: 1.25,
                                    ),
                                  ),
                                  const SizedBox(height: 3),
                                  Text(
                                    item.isDir
                                        ? '文件夹'
                                        : [
                                            if ((item.sizeLabel ?? '')
                                                .isNotEmpty)
                                              item.sizeLabel!,
                                            if ((item.extensionLabel ?? '')
                                                .isNotEmpty)
                                              item.extensionLabel!,
                                          ].join(' · '),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    textAlign: TextAlign.center,
                                    style: theme.textTheme.labelSmall?.copyWith(
                                      color: scheme.onSurfaceVariant,
                                      fontFeatures: const [
                                        FontFeature.tabularFigures(),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                              if (_selectionMode || selected)
                                Positioned(
                                  top: 0,
                                  left: 0,
                                  child: Icon(
                                    selected
                                        ? Icons.check_circle_rounded
                                        : Icons.radio_button_unchecked_rounded,
                                    size: 18,
                                    color: selected
                                        ? scheme.primary
                                        : scheme.onSurfaceVariant.withValues(
                                            alpha: 0.7,
                                          ),
                                  ),
                                ),
                              if (widget.enableQuickLook)
                                Positioned(
                                  top: -4,
                                  right: -4,
                                  child: IconButton(
                                    tooltip: '快速预览',
                                    visualDensity: VisualDensity.compact,
                                    constraints: const BoxConstraints(
                                      minWidth: 24,
                                      minHeight: 24,
                                    ),
                                    padding: EdgeInsets.zero,
                                    icon: Icon(
                                      Icons.visibility_outlined,
                                      size: 14,
                                      color: scheme.onSurfaceVariant,
                                    ),
                                    onPressed: () => _openQuickLook(sorted, i),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  );
                },
              ),
          ],
        );
      },
    );
  }

  Widget _buildCardsView(BuildContext context, List<ThudoFileItem> sorted) {
    return ThudoCardGrid(
      minCardWidth: widget.cardMinWidth,
      maxColumns: widget.cardMaxColumns,
      gap: 10,
      equalHeights: true,
      perRowHeights: true,
      children: [
        for (var i = 0; i < sorted.length; i++)
          Builder(
            builder: (context) {
              final item = sorted[i];
              final selected = _selectedIds.contains(item.id);
              if (widget.cardBuilder != null) {
                return widget.cardBuilder!(
                  context,
                  item,
                  selected,
                  _selectionMode,
                  () => _toggleSelection(item.id),
                  () => _openQuickLook(sorted, i),
                );
              }
              return ThudoSurface(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
                onTap: () {
                  if (_selectionMode) {
                    _toggleSelection(item.id);
                  } else if (item.onOpen != null) {
                    item.onOpen!();
                  } else {
                    _openQuickLook(sorted, i);
                  }
                },
                child: Row(
                  children: [
                    if (_selectionMode) ...[
                      Checkbox(
                        value: selected,
                        onChanged: (_) => _toggleSelection(item.id),
                        visualDensity: VisualDensity.compact,
                      ),
                      const SizedBox(width: 4),
                    ],
                    Container(
                      width: 34,
                      height: 34,
                      decoration: BoxDecoration(
                        color: item.accentColor.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      alignment: Alignment.center,
                      child: Icon(item.icon, size: 18, color: item.accentColor),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            item.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.titleSmall
                                ?.copyWith(fontWeight: FontWeight.w600),
                          ),
                          if ((item.subtitle ?? item.sizeLabel ?? item.dateLabel) !=
                              null) ...[
                            const SizedBox(height: 2),
                            Text(
                              [
                                if ((item.sizeLabel ?? '').isNotEmpty)
                                  item.sizeLabel!,
                                if ((item.dateLabel ?? '').isNotEmpty)
                                  item.dateLabel!,
                                if ((item.subtitle ?? '').isNotEmpty)
                                  item.subtitle!,
                              ].join(' · '),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context).textTheme.bodySmall
                                  ?.copyWith(
                                    color: Theme.of(
                                      context,
                                    ).colorScheme.onSurfaceVariant,
                                    fontFeatures: const [
                                      FontFeature.tabularFigures(),
                                    ],
                                  ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    if (widget.enableQuickLook)
                      IconButton(
                        tooltip: '快速预览',
                        visualDensity: VisualDensity.compact,
                        icon: const Icon(Icons.visibility_outlined, size: 16),
                        onPressed: () => _openQuickLook(sorted, i),
                      ),
                    if (item.trailing != null) item.trailing!,
                  ],
                ),
              );
            },
          ),
      ],
    );
  }
}

/// Shows a macOS Finder Quick Look-style preview dialog for [items].
Future<void> showThudoFileQuickLook({
  required BuildContext context,
  required List<ThudoFileItem> items,
  required int initialIndex,
}) {
  return showDialog<void>(
    context: context,
    builder: (ctx) => _ThudoFileQuickLookDialog(
      items: items,
      initialIndex: initialIndex.clamp(0, items.length - 1),
    ),
  );
}

class _ThudoFileQuickLookDialog extends StatefulWidget {
  const _ThudoFileQuickLookDialog({
    required this.items,
    required this.initialIndex,
  });

  final List<ThudoFileItem> items;
  final int initialIndex;

  @override
  State<_ThudoFileQuickLookDialog> createState() =>
      _ThudoFileQuickLookDialogState();
}

class _ThudoFileQuickLookDialogState extends State<_ThudoFileQuickLookDialog> {
  late int _index = widget.initialIndex;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final item = widget.items[_index];
    final hasPrev = _index > 0;
    final hasNext = _index + 1 < widget.items.length;

    return CallbackShortcuts(
      bindings: <ShortcutActivator, VoidCallback>{
        if (hasPrev)
          const SingleActivator(LogicalKeyboardKey.arrowLeft): () =>
              setState(() => _index--),
        if (hasNext)
          const SingleActivator(LogicalKeyboardKey.arrowRight): () =>
              setState(() => _index++),
        const SingleActivator(LogicalKeyboardKey.escape): () =>
            Navigator.of(context).pop(),
      },
      child: Focus(
        autofocus: true,
        child: AlertDialog(
      titlePadding: const EdgeInsets.fromLTRB(16, 12, 8, 8),
      contentPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      actionsPadding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
      title: Row(
        children: [
          Icon(Icons.visibility_outlined, size: 18, color: scheme.primary),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              '快速预览（${_index + 1} / ${widget.items.length}）',
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w700,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
          IconButton(
            tooltip: '上一个',
            visualDensity: VisualDensity.compact,
            onPressed: hasPrev ? () => setState(() => _index--) : null,
            icon: const Icon(Icons.chevron_left_rounded, size: 20),
          ),
          IconButton(
            tooltip: '下一个',
            visualDensity: VisualDensity.compact,
            onPressed: hasNext ? () => setState(() => _index++) : null,
            icon: const Icon(Icons.chevron_right_rounded, size: 20),
          ),
        ],
      ),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 460),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 20,
                ),
                decoration: BoxDecoration(
                  color: item.accentColor.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: item.accentColor.withValues(alpha: 0.25),
                  ),
                ),
                child: Column(
                  children: [
                    if (item.previewBuilder != null)
                      ClipRRect(
                        borderRadius: BorderRadius.circular(10),
                        child: item.previewBuilder!(context),
                      )
                    else
                      Container(
                        width: 64,
                        height: 64,
                        decoration: BoxDecoration(
                          color: item.accentColor.withValues(alpha: 0.16),
                          borderRadius: BorderRadius.circular(18),
                        ),
                        alignment: Alignment.center,
                        child: Icon(
                          item.icon,
                          size: 36,
                          color: item.accentColor,
                        ),
                      ),
                    const SizedBox(height: 12),
                    SelectableText(
                      item.name,
                      textAlign: TextAlign.center,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    if ((item.extensionLabel ?? '').isNotEmpty ||
                        item.isDir) ...[
                      const SizedBox(height: 6),
                      ThudoStatusPill(
                        label: item.isDir ? '文件夹' : item.extensionLabel!,
                        tone: item.isDir
                            ? ThudoStatusTone.warning
                            : ThudoStatusTone.neutral,
                        compact: true,
                      ),
                    ],
                  ],
                ),
              ),
              if (item.metadataRows.isNotEmpty ||
                  (item.sizeLabel ?? '').isNotEmpty ||
                  (item.dateLabel ?? '').isNotEmpty) ...[
                const SizedBox(height: 12),
                Container(
                  decoration: BoxDecoration(
                    color: scheme.surfaceContainerLowest,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: scheme.outlineVariant.withValues(alpha: 0.45),
                    ),
                  ),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                  child: Column(
                    children: [
                      if ((item.sizeLabel ?? '').isNotEmpty &&
                          !item.isDir)
                        _MetadataLine(label: '大小', value: item.sizeLabel!),
                      if ((item.dateLabel ?? '').isNotEmpty)
                        _MetadataLine(label: '日期', value: item.dateLabel!),
                      for (final row in item.metadataRows)
                        _MetadataLine(label: row.label, value: row.value),
                    ],
                  ),
                ),
              ],
              if ((item.description ?? '').trim().isNotEmpty) ...[
                const SizedBox(height: 12),
                Text(
                  '说明',
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: scheme.onSurfaceVariant,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 4),
                SelectableText(
                  item.description!.trim(),
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: scheme.onSurface,
                    height: 1.45,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        if (item.quickLookActions != null)
          item.quickLookActions!(
            context,
            () => Navigator.of(context).pop(),
          ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('关闭'),
        ),
      ],
        ),
      ),
    );
  }
}

class _MetadataLine extends StatelessWidget {
  const _MetadataLine({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 72,
            child: Text(
              label,
              style: theme.textTheme.bodySmall?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
          ),
          Expanded(
            child: SelectableText(
              value,
              style: theme.textTheme.bodySmall?.copyWith(
                fontWeight: FontWeight.w500,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SortHeaderCell extends StatelessWidget {
  const _SortHeaderCell({
    required this.label,
    required this.active,
    required this.ascending,
    required this.onTap,
    this.alignment = Alignment.centerLeft,
  });

  final String label;
  final bool active;
  final bool ascending;
  final VoidCallback onTap;
  final Alignment alignment;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final alignRight = alignment == Alignment.centerRight;
    return InkWell(
      borderRadius: BorderRadius.circular(4),
      onTap: onTap,
      child: Row(
        mainAxisAlignment: alignRight
            ? MainAxisAlignment.end
            : MainAxisAlignment.start,
        children: [
          Text(
            label,
            style: theme.textTheme.labelSmall?.copyWith(
              fontWeight: active ? FontWeight.w700 : FontWeight.w600,
              color: active ? scheme.primary : scheme.onSurfaceVariant,
            ),
          ),
          if (active) ...[
            const SizedBox(width: 2),
            Icon(
              ascending
                  ? Icons.arrow_upward_rounded
                  : Icons.arrow_downward_rounded,
              size: 12,
              color: scheme.primary,
            ),
          ],
        ],
      ),
    );
  }
}

class _ViewModeButton extends StatelessWidget {
  const _ViewModeButton({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.active,
    required this.onTap,
  });

  final IconData icon;
  final String tooltip;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Tooltip(
      message: tooltip,
      child: InkWell(
        borderRadius: BorderRadius.circular(6),
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 140),
          curve: Curves.easeOutCubic,
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          decoration: BoxDecoration(
            color: active ? scheme.surface : Colors.transparent,
            borderRadius: BorderRadius.circular(6),
            boxShadow: active
                ? [
                    BoxShadow(
                      color: scheme.shadow.withValues(alpha: 0.08),
                      blurRadius: 2,
                      offset: const Offset(0, 1),
                    ),
                  ]
                : null,
          ),
          child: Icon(
            icon,
            size: 16,
            color: active ? scheme.primary : scheme.onSurfaceVariant,
          ),
        ),
      ),
    );
  }
}

class _ToolbarChipButton extends StatelessWidget {
  const _ToolbarChipButton({
    super.key,
    required this.icon,
    required this.label,
    required this.active,
    required this.onTap,
    this.destructive = false,
    this.enabled = true,
  });

  final IconData icon;
  final String label;
  final bool active;
  final VoidCallback onTap;
  final bool destructive;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final fg = !enabled
        ? scheme.onSurfaceVariant.withValues(alpha: 0.45)
        : destructive
        ? scheme.error
        : active
        ? scheme.primary
        : scheme.onSurface;
    return InkWell(
      borderRadius: BorderRadius.circular(7),
      onTap: enabled ? onTap : null,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
          color: active
              ? scheme.primaryContainer.withValues(alpha: 0.55)
              : scheme.surfaceContainerHighest.withValues(alpha: 0.5),
          borderRadius: BorderRadius.circular(7),
          border: Border.all(
            color: active
                ? scheme.primary.withValues(alpha: 0.4)
                : scheme.outlineVariant.withValues(alpha: 0.45),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 14, color: fg),
            const SizedBox(width: 4),
            Text(
              label,
              style: theme.textTheme.labelSmall?.copyWith(
                color: fg,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
