import 'dart:async';

import 'package:flutter/services.dart';
import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/core.dart';
import '../../core/logging/logging.dart';
import '../services/widgets/service_feature_frame.dart';
import 'log_export_service.dart';

/// Opens the in-app Log Viewer page as a full-screen route.
Future<void> openLogViewerPage(
  BuildContext context, {
  AppLogService? logService,
  LogExportService? exportService,
}) {
  return Navigator.of(context).push<void>(
    MaterialPageRoute<void>(
      builder: (_) => LogViewerPage(
        logService: logService,
        exportService: exportService,
      ),
    ),
  );
}

/// Full-page in-app log viewer and exporter built with THUdo's Forui design
/// system.
class LogViewerPage extends StatefulWidget {
  const LogViewerPage({
    super.key,
    this.logService,
    this.exportService,
  });

  final AppLogService? logService;
  final LogExportService? exportService;

  @override
  State<LogViewerPage> createState() => _LogViewerPageState();
}

class _LogViewerPageState extends State<LogViewerPage> {
  late final AppLogService _logService;
  late final LogExportService _exportService;
  final TextEditingController _searchController = TextEditingController();
  final ScrollController _scrollController = ScrollController();

  AppLogSource? _sourceFilter;
  AppLogLevel? _minLevelFilter;
  String? _tagFilter;
  String _keyword = '';
  bool _autoScroll = true;
  bool _paused = false;
  bool _exporting = false;
  bool _showScrollToBottom = false;
  final Set<int> _expandedIds = <int>{};
  List<AppLogEntry>? _frozenEntries;

  @override
  void initState() {
    super.initState();
    _logService = widget.logService ?? AppLogService.instance;
    _exportService = widget.exportService ?? const LogExportService();
    _logService.buffer.addListener(_onBufferChanged);
    _scrollController.addListener(_onScrollChanged);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _autoScroll && !_paused) {
        _jumpToBottom();
      }
    });
  }

  @override
  void dispose() {
    _logService.buffer.removeListener(_onBufferChanged);
    _scrollController.removeListener(_onScrollChanged);
    _scrollController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  void _onBufferChanged() {
    if (!mounted) return;
    if (_paused) return;
    setState(() {});
    if (_autoScroll) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _autoScroll && !_paused) {
          _scrollToBottomAnimated();
        }
      });
    }
  }

  void _onScrollChanged() {
    if (!_scrollController.hasClients) return;
    final pos = _scrollController.position;
    final atBottom = pos.maxScrollExtent - pos.pixels <= 36;
    final shouldShow = !atBottom && pos.maxScrollExtent > 0;
    if (shouldShow != _showScrollToBottom) {
      setState(() => _showScrollToBottom = shouldShow);
    }
  }

  void _jumpToBottom() {
    if (!_scrollController.hasClients) return;
    _scrollController.jumpTo(_scrollController.position.maxScrollExtent);
  }

  void _scrollToBottomAnimated() {
    if (!_scrollController.hasClients) return;
    final target = _scrollController.position.maxScrollExtent;
    if ((target - _scrollController.offset).abs() < 2) return;
    unawaited(
      _scrollController.animateTo(
        target,
        duration: ThudoMotion.durationOf(context, ThudoMotion.fast),
        curve: ThudoMotion.standard,
      ),
    );
  }

  void _togglePause() {
    setState(() {
      _paused = !_paused;
      if (_paused) {
        _frozenEntries = _logService.buffer.entries;
      } else {
        _frozenEntries = null;
        if (_autoScroll) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) _scrollToBottomAnimated();
          });
        }
      }
    });
  }

  void _toggleAutoScroll() {
    setState(() {
      _autoScroll = !_autoScroll;
      if (_autoScroll && !_paused) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _scrollToBottomAnimated();
        });
      }
    });
  }

  List<AppLogEntry> _filteredEntries() {
    final sourceEntries = _paused && _frozenEntries != null
        ? _frozenEntries!
        : _logService.buffer.entries;
    final normalizedTag = _tagFilter?.trim();
    final hasTag = normalizedTag != null && normalizedTag.isNotEmpty;
    final normalizedKeyword = _keyword.trim().toLowerCase();
    final hasKeyword = normalizedKeyword.isNotEmpty;

    if (_sourceFilter == null &&
        _minLevelFilter == null &&
        !hasTag &&
        !hasKeyword) {
      return sourceEntries;
    }

    return sourceEntries
        .where((entry) {
          if (_sourceFilter != null && entry.source != _sourceFilter) {
            return false;
          }
          if (_minLevelFilter != null &&
              entry.level.severity < _minLevelFilter!.severity) {
            return false;
          }
          if (hasTag && entry.tag != normalizedTag) {
            return false;
          }
          if (hasKeyword) {
            final inMessage = entry.message.toLowerCase().contains(
              normalizedKeyword,
            );
            final inTag = entry.tag.toLowerCase().contains(normalizedKeyword);
            final inDiag =
                entry.diagnosticId?.toLowerCase().contains(normalizedKeyword) ??
                false;
            if (!inMessage && !inTag && !inDiag) {
              return false;
            }
          }
          return true;
        })
        .toList(growable: false);
  }

  Future<void> _copyAllFiltered(List<AppLogEntry> entries) async {
    if (entries.isEmpty) {
      showThudoToast(context, '当前没有可复制的日志');
      return;
    }
    final text = entries.map((e) => e.formatFull()).join('\n');
    await Clipboard.setData(ClipboardData(text: text));
    if (!mounted) return;
    showThudoToast(context, '已复制 ${entries.length} 条日志');
  }

  Future<void> _copySingleEntry(AppLogEntry entry) async {
    await Clipboard.setData(ClipboardData(text: entry.formatFull()));
    if (!mounted) return;
    showThudoToast(context, '已复制该条日志');
  }

  Future<void> _copyLogFilePath(String path) async {
    await Clipboard.setData(ClipboardData(text: path));
    if (!mounted) return;
    showThudoToast(context, '已复制日志文件路径');
  }

  Future<void> _exportFiltered(List<AppLogEntry> entries) async {
    if (_exporting) return;
    if (entries.isEmpty) {
      showThudoToast(context, '当前没有可导出的日志');
      return;
    }
    setState(() => _exporting = true);
    try {
      final result = await _exportService.exportLogs(
        entries: entries,
        sourceFilter: _sourceFilter,
        minLevelFilter: _minLevelFilter,
        tagFilter: _tagFilter,
        keywordFilter: _keyword,
      );
      if (!mounted) return;
      if (result.status != LogExportStatus.cancelled) {
        showThudoToast(context, result.message);
      }
    } on Object {
      if (!mounted) return;
      showThudoToast(context, '导出日志失败，请重试', isError: true);
    } finally {
      if (mounted) {
        setState(() => _exporting = false);
      }
    }
  }

  Future<void> _confirmClearLogs() async {
    final confirmed = await showThudoDialog<bool>(
      context: context,
      builder: (dialogContext) => ThudoDialog(
        title: const Text('清空运行日志'),
        subtitle: const Text('将清除当前内存缓冲区和本地日志文件中的记录，此操作不可撤销。'),
        body: const Text('确认清空所有运行日志吗？'),
        actions: [
          ThudoButton(
            key: const ValueKey<String>('log-clear-cancel'),
            variant: FButtonVariant.outline,
            size: FButtonSizeVariant.sm,
            onPress: () => Navigator.of(dialogContext).pop(false),
            child: const Text('取消'),
          ),
          ThudoButton(
            key: const ValueKey<String>('log-clear-confirm'),
            variant: FButtonVariant.destructive,
            size: FButtonSizeVariant.sm,
            onPress: () => Navigator.of(dialogContext).pop(true),
            child: const Text('确认清空'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    await _logService.clear();
    if (!mounted) return;
    setState(() {
      _expandedIds.clear();
      _frozenEntries = _paused ? const <AppLogEntry>[] : null;
      _tagFilter = null;
    });
    showThudoToast(context, '已清空运行日志');
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final tokens = ThudoThemeExtension.of(context);
    final entries = _filteredEntries();
    final totalCount = _logService.buffer.length;
    final tags = _logService.buffer.distinctTags;
    final logFilePath = _logService.currentLogFilePath;

    if (_tagFilter != null && !tags.contains(_tagFilter)) {
      _tagFilter = null;
    }

    return ServicePageHost(
      title: const Text('运行日志'),
      maxWidth: 1120,
      actions: [
        ThudoButton(
          key: const ValueKey<String>('log-viewer-copy-all'),
          variant: FButtonVariant.outline,
          size: FButtonSizeVariant.sm,
          prefix: const Icon(Icons.copy_all_rounded, size: 15),
          onPress: () => unawaited(_copyAllFiltered(entries)),
          child: const Text('复制'),
        ),
        const SizedBox(width: 6),
        ThudoButton(
          key: const ValueKey<String>('log-viewer-export'),
          variant: FButtonVariant.outline,
          size: FButtonSizeVariant.sm,
          loading: _exporting,
          loadingLabel: '导出中',
          prefix: const Icon(Icons.download_rounded, size: 15),
          onPress: () => unawaited(_exportFiltered(entries)),
          child: const Text('导出 .log'),
        ),
        const SizedBox(width: 6),
        ThudoButton(
          key: const ValueKey<String>('log-viewer-clear'),
          variant: FButtonVariant.destructive,
          size: FButtonSizeVariant.sm,
          prefix: const Icon(Icons.delete_outline_rounded, size: 15),
          onPress: totalCount == 0 ? null : () => unawaited(_confirmClearLogs()),
          child: const Text('清空'),
        ),
      ],
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          ThudoSpacing.md,
          ThudoSpacing.sm,
          ThudoSpacing.md,
          ThudoSpacing.md,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _buildControlPanel(
              context,
              theme: theme,
              scheme: scheme,
              tokens: tokens,
              tags: tags,
              filteredCount: entries.length,
              totalCount: totalCount,
              logFilePath: logFilePath,
            ),
            const SizedBox(height: ThudoSpacing.sm),
            Expanded(
              child: Stack(
                children: [
                  ThudoSurface(
                    tone: ThudoSurfaceTone.subtle,
                    padding: EdgeInsets.zero,
                    child: entries.isEmpty
                        ? _buildEmptyState(context, totalCount: totalCount)
                        : ListView.separated(
                            key: const ValueKey<String>('log-viewer-list'),
                            controller: _scrollController,
                            padding: const EdgeInsets.symmetric(vertical: 6),
                            itemCount: entries.length,
                            separatorBuilder: (_, _) => const ThudoDivider(),
                            itemBuilder: (context, index) {
                              final entry = entries[index];
                              final expanded = _expandedIds.contains(entry.id);
                              return _LogEntryTile(
                                entry: entry,
                                expanded: expanded,
                                onToggle: () {
                                  setState(() {
                                    if (expanded) {
                                      _expandedIds.remove(entry.id);
                                    } else {
                                      _expandedIds.add(entry.id);
                                    }
                                  });
                                },
                                onCopy: () => unawaited(_copySingleEntry(entry)),
                              );
                            },
                          ),
                  ),
                  if (_showScrollToBottom || _paused)
                    Positioned(
                      right: 12,
                      bottom: 12,
                      child: ThudoButton(
                        key: const ValueKey<String>('log-viewer-scroll-bottom'),
                        variant: FButtonVariant.primary,
                        size: FButtonSizeVariant.sm,
                        prefix: const Icon(
                          Icons.arrow_downward_rounded,
                          size: 14,
                        ),
                        onPress: () {
                          if (_paused) {
                            _togglePause();
                          }
                          _scrollToBottomAnimated();
                        },
                        child: const Text('回到底部'),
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

  Widget _buildControlPanel(
    BuildContext context, {
    required ThemeData theme,
    required ColorScheme scheme,
    required ThudoThemeExtension tokens,
    required List<String> tags,
    required int filteredCount,
    required int totalCount,
    required String? logFilePath,
  }) {
    return ThudoSurface(
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: ThudoTextField(
                  key: const ValueKey<String>('log-viewer-search'),
                  controller: _searchController,
                  hint: '搜索消息、模块标签或 diagnosticId…',
                  prefixIcon: const Icon(Icons.search_rounded, size: 18),
                  suffixIcon: _keyword.isEmpty
                      ? null
                      : ThudoIconButton(
                          tooltip: '清除搜索',
                          icon: const Icon(Icons.close_rounded, size: 16),
                          onPressed: () {
                            _searchController.clear();
                            setState(() => _keyword = '');
                          },
                        ),
                  onChanged: (value) => setState(() => _keyword = value),
                ),
              ),
              const SizedBox(width: 8),
              ThudoFilterPill(
                key: const ValueKey<String>('log-viewer-pause-toggle'),
                label: _paused ? '已暂停' : '实时中',
                icon: _paused
                    ? Icons.play_arrow_rounded
                    : Icons.pause_rounded,
                selected: _paused,
                onPressed: _togglePause,
              ),
              const SizedBox(width: 6),
              ThudoFilterPill(
                key: const ValueKey<String>('log-viewer-autoscroll-toggle'),
                label: '自动滚动',
                icon: Icons.vertical_align_bottom_rounded,
                selected: _autoScroll,
                onPressed: _toggleAutoScroll,
              ),
            ],
          ),
          const SizedBox(height: 10),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                ThudoFilterPill(
                  key: const ValueKey<String>('log-source-all'),
                  label: '全部',
                  selected: _sourceFilter == null,
                  onPressed: () => setState(() => _sourceFilter = null),
                ),
                const SizedBox(width: 6),
                ThudoFilterPill(
                  key: const ValueKey<String>('log-source-flutter'),
                  label: 'Flutter',
                  selected: _sourceFilter == AppLogSource.flutter,
                  onPressed: () =>
                      setState(() => _sourceFilter = AppLogSource.flutter),
                ),
                const SizedBox(width: 6),
                ThudoFilterPill(
                  key: const ValueKey<String>('log-source-rust'),
                  label: 'Rust',
                  selected: _sourceFilter == AppLogSource.rust,
                  onPressed: () =>
                      setState(() => _sourceFilter = AppLogSource.rust),
                ),
                const SizedBox(width: 14),
                SizedBox(
                  height: 20,
                  child: VerticalDivider(
                    width: 1,
                    color: scheme.outlineVariant,
                  ),
                ),
                const SizedBox(width: 14),
                ThudoFilterPill(
                  key: const ValueKey<String>('log-level-all'),
                  label: 'ALL',
                  selected: _minLevelFilter == null,
                  onPressed: () => setState(() => _minLevelFilter = null),
                ),
                for (final level in AppLogLevel.values) ...[
                  const SizedBox(width: 6),
                  ThudoFilterPill(
                    key: ValueKey<String>('log-level-${level.name}'),
                    label: level.label,
                    selected: _minLevelFilter == level,
                    onPressed: () => setState(() => _minLevelFilter = level),
                  ),
                ],
              ],
            ),
          ),
          if (tags.isNotEmpty) ...[
            const SizedBox(height: 8),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  ThudoFilterPill(
                    key: const ValueKey<String>('log-tag-all'),
                    label: '全部模块',
                    selected: _tagFilter == null,
                    onPressed: () => setState(() => _tagFilter = null),
                  ),
                  for (final tag in tags) ...[
                    const SizedBox(width: 6),
                    ThudoFilterPill(
                      key: ValueKey<String>('log-tag-$tag'),
                      label: tag,
                      selected: _tagFilter == tag,
                      onPressed: () => setState(
                        () => _tagFilter = _tagFilter == tag ? null : tag,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
          const SizedBox(height: 8),
          Wrap(
            spacing: 10,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              ThudoStatusPill(
                label: '显示 $filteredCount / $totalCount 条',
                tone: ThudoStatusTone.neutral,
                compact: true,
              ),
              if (logFilePath != null && logFilePath.isNotEmpty)
                InkWell(
                  key: const ValueKey<String>('log-viewer-file-path'),
                  borderRadius: BorderRadius.circular(6),
                  onTap: () => unawaited(_copyLogFilePath(logFilePath)),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 3,
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.description_outlined,
                          size: 13,
                          color: tokens.info,
                        ),
                        const SizedBox(width: 4),
                        ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 460),
                          child: Text(
                            logFilePath,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.labelSmall?.copyWith(
                              fontFamily: 'monospace',
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                        ),
                        const SizedBox(width: 4),
                        Icon(
                          Icons.content_copy_rounded,
                          size: 12,
                          color: scheme.onSurfaceVariant,
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyState(BuildContext context, {required int totalCount}) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.article_outlined,
              size: 32,
              color: scheme.onSurfaceVariant,
            ),
            const SizedBox(height: 8),
            Text(
              totalCount == 0 ? '暂无运行日志' : '没有匹配当前筛选条件的日志',
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              totalCount == 0
                  ? '应用运行过程中产生的诊断日志会自动记录在这里'
                  : '可尝试放宽级别、来源或关键字筛选',
              style: theme.textTheme.bodySmall?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _LogEntryTile extends StatelessWidget {
  const _LogEntryTile({
    required this.entry,
    required this.expanded,
    required this.onToggle,
    required this.onCopy,
  });

  final AppLogEntry entry;
  final bool expanded;
  final VoidCallback onToggle;
  final VoidCallback onCopy;

  ThudoStatusTone _levelTone(AppLogLevel level) => switch (level) {
    AppLogLevel.error => ThudoStatusTone.danger,
    AppLogLevel.warn => ThudoStatusTone.warning,
    AppLogLevel.info => ThudoStatusTone.info,
    AppLogLevel.debug => ThudoStatusTone.primary,
    AppLogLevel.trace => ThudoStatusTone.neutral,
  };

  String _shortTime(DateTime dt) {
    final local = dt.toLocal();
    final h = local.hour.toString().padLeft(2, '0');
    final m = local.minute.toString().padLeft(2, '0');
    final s = local.second.toString().padLeft(2, '0');
    final ms = local.millisecond.toString().padLeft(3, '0');
    return '$h:$m:$s.$ms';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final hasDetails =
        (entry.diagnosticId != null && entry.diagnosticId!.isNotEmpty) ||
        entry.fields.isNotEmpty ||
        (entry.stackTrace != null && entry.stackTrace!.isNotEmpty);

    return InkWell(
      key: ValueKey<String>('log-entry-${entry.id}'),
      onTap: onToggle,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Text(
                  _shortTime(entry.timestamp),
                  style: theme.textTheme.labelSmall?.copyWith(
                    fontFamily: 'monospace',
                    color: scheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(width: 6),
                ThudoStatusPill(
                  label: entry.level.label,
                  tone: _levelTone(entry.level),
                  compact: true,
                ),
                const SizedBox(width: 6),
                ThudoStatusPill(
                  label: entry.source == AppLogSource.rust ? 'Rust' : 'Flutter',
                  tone: entry.source == AppLogSource.rust
                      ? ThudoStatusTone.primary
                      : ThudoStatusTone.neutral,
                  variant: ThudoPillVariant.outlined,
                  compact: true,
                ),
                const SizedBox(width: 6),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: scheme.surfaceContainerHighest.withValues(
                      alpha: 0.65,
                    ),
                    borderRadius: BorderRadius.circular(5),
                  ),
                  child: Text(
                    entry.tag,
                    style: theme.textTheme.labelSmall?.copyWith(
                      fontFamily: 'monospace',
                      fontWeight: FontWeight.w600,
                      color: scheme.onSurface,
                    ),
                  ),
                ),
                const Spacer(),
                if (hasDetails)
                  Icon(
                    expanded
                        ? Icons.expand_less_rounded
                        : Icons.expand_more_rounded,
                    size: 16,
                    color: scheme.onSurfaceVariant,
                  ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              entry.message,
              maxLines: expanded ? null : 2,
              overflow: expanded ? TextOverflow.visible : TextOverflow.ellipsis,
              style: theme.textTheme.bodySmall?.copyWith(
                fontFamily: 'monospace',
                height: 1.35,
                color: scheme.onSurface,
              ),
            ),
            if (expanded) ...[
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: scheme.surfaceContainerHighest.withValues(alpha: 0.45),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: scheme.outlineVariant.withValues(alpha: 0.5),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SelectableText(
                      'UTC: ${entry.formattedTimestamp}',
                      style: theme.textTheme.labelSmall?.copyWith(
                        fontFamily: 'monospace',
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                    if (entry.diagnosticId != null &&
                        entry.diagnosticId!.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      SelectableText(
                        'diagnosticId: ${entry.diagnosticId}',
                        style: theme.textTheme.labelSmall?.copyWith(
                          fontFamily: 'monospace',
                          fontWeight: FontWeight.w600,
                          color: scheme.primary,
                        ),
                      ),
                    ],
                    if (entry.fields.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      for (final field in entry.fields.entries)
                        SelectableText(
                          '${field.key}: ${field.value}',
                          style: theme.textTheme.labelSmall?.copyWith(
                            fontFamily: 'monospace',
                            color: scheme.onSurface,
                          ),
                        ),
                    ],
                    if (entry.stackTrace != null &&
                        entry.stackTrace!.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      SelectableText(
                        entry.stackTrace!,
                        style: theme.textTheme.labelSmall?.copyWith(
                          fontFamily: 'monospace',
                          fontSize: 11,
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                    const SizedBox(height: 8),
                    Align(
                      alignment: Alignment.centerRight,
                      child: ThudoButton(
                        key: ValueKey<String>('log-entry-copy-${entry.id}'),
                        variant: FButtonVariant.outline,
                        size: FButtonSizeVariant.sm,
                        prefix: const Icon(Icons.copy_rounded, size: 13),
                        onPress: onCopy,
                        child: const Text('复制此条'),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
