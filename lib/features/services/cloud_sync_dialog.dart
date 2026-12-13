import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/core.dart';
import '../../data/app_storage_layout.dart';
import '../../data/campus_runtime.dart';
import '../../src/rust/api/runtime.dart' as runtime_api;
import '../../state/app_settings_controller.dart';
import '../../state/campus_auth_controller.dart';
import '../../state/overview_controller.dart';
import '../../state/residence_preferences_controller.dart';
import '../overview/widgets/campus_todos.dart';
import '../widgets/thudo_widget_config_controller.dart';

/// Opens the centered Tsinghua Cloud Drive sync dialog for inspecting diffs,
/// pushing local sync files, and pulling remote sync files.
Future<void> showCloudSyncDialog(
  BuildContext context,
  WidgetRef ref, {
  String? syncDirOverride,
  String? repoId,
  FutureOr<void> Function()? onPullCompleted,
}) {
  return showThudoDialog<void>(
    context: context,
    builder: (_) => CloudSyncDialog(
      syncDirOverride: syncDirOverride,
      repoId: repoId,
      onPullCompleted: onPullCompleted,
    ),
  );
}

/// Human-friendly Chinese display title for well-known relative paths under
/// `<AppDataRoot>/sync/`.
String cloudSyncFriendlyLabel(String relativePath) {
  final normalized = relativePath.replaceAll('\\', '/').trim();
  switch (normalized) {
    case 'campus/preferences.json':
      return '校园偏好设置';
    case 'campus/todos.json':
      return '自定义待办';
    case 'app/preferences.json':
      return '应用外观与小组件偏好';
  }
  if (normalized.startsWith('campus/accounts/')) {
    if (normalized.endsWith('/residence.json')) {
      return '宿舍与电费绑定';
    }
    final fileName = normalized.split('/').last;
    if (fileName.startsWith('schedule_edits_') && fileName.endsWith('.json')) {
      return '个人课表编辑';
    }
  }
  final segments = normalized.split('/').where((s) => s.isNotEmpty).toList();
  return segments.isEmpty ? normalized : segments.last;
}

String _formatSyncBytes(BigInt? bytes) {
  if (bytes == null) return '—';
  final value = bytes.toDouble();
  if (value < 1024) return '${bytes.toInt()} B';
  if (value < 1024 * 1024) return '${(value / 1024).toStringAsFixed(1)} KB';
  if (value < 1024 * 1024 * 1024) {
    return '${(value / (1024 * 1024)).toStringAsFixed(1)} MB';
  }
  return '${(value / (1024 * 1024 * 1024)).toStringAsFixed(2)} GB';
}

String _formatSyncMtime(String? raw) {
  if (raw == null || raw.trim().isEmpty) return '—';
  final parsed = DateTime.tryParse(raw.trim());
  if (parsed == null) return raw.trim();
  final local = parsed.toLocal();
  String two(int v) => v.toString().padLeft(2, '0');
  return '${local.year}-${two(local.month)}-${two(local.day)} '
      '${two(local.hour)}:${two(local.minute)}';
}

bool _existsLocally(String status) =>
    status == 'local_only' || status == 'modified' || status == 'same';

bool _existsRemotely(String status) =>
    status == 'remote_only' || status == 'modified' || status == 'same';

class CloudSyncDialog extends ConsumerStatefulWidget {
  const CloudSyncDialog({
    super.key,
    this.syncDirOverride,
    this.repoId,
    this.onPullCompleted,
  });

  final String? syncDirOverride;
  final String? repoId;
  final FutureOr<void> Function()? onPullCompleted;

  @override
  ConsumerState<CloudSyncDialog> createState() => _CloudSyncDialogState();
}

class _CloudSyncDialogState extends ConsumerState<CloudSyncDialog> {
  bool _loading = true;
  bool _pushing = false;
  bool _pulling = false;
  String? _error;
  String? _resolvedSyncDir;
  runtime_api.CloudSyncDiffResultDto? _diff;
  final Set<String> _selectedPaths = <String>{};
  final Set<String> _expandedPaths = <String>{};

  bool get _busy => _loading || _pushing || _pulling;

  @override
  void initState() {
    super.initState();
    unawaited(_loadDiff());
  }

  Future<String?> _resolveSyncDir() async {
    final override = widget.syncDirOverride?.trim();
    if (override != null && override.isNotEmpty) {
      return override;
    }
    final layout = await AppStorageLayout.resolveDefault();
    return layout?.syncDir.path;
  }

  Future<void> _loadDiff() async {
    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final syncDir = await _resolveSyncDir();
      if (!mounted) return;
      if (syncDir == null || syncDir.isEmpty) {
        setState(() {
          _loading = false;
          _error = '当前环境无法定位本地同步目录';
        });
        return;
      }
      _resolvedSyncDir = syncDir;

      final gateway = await ref.read(campusRuntimeProvider.future);
      if (!mounted) return;
      if (gateway is! P3CampusRuntimeGateway) {
        setState(() {
          _loading = false;
          _error = '当前运行时暂不支持清华云盘同步';
        });
        return;
      }
      final p3Gateway = gateway as P3CampusRuntimeGateway;

      final result = await p3Gateway.inspectCloudSyncDiff(
        syncDir: syncDir,
        repoId: widget.repoId,
      );
      if (!mounted) return;

      final nextSelected = <String>{
        for (final file in result.files)
          if (file.status != 'same') file.relativePath,
      };
      final validPaths = {for (final file in result.files) file.relativePath};
      setState(() {
        _diff = result;
        _error = result.error?.trim().isNotEmpty == true ? result.error : null;
        _selectedPaths
          ..clear()
          ..addAll(nextSelected);
        _expandedPaths.removeWhere((p) => !validPaths.contains(p));
        _loading = false;
      });
    } on Object catch (error) {
      if (!mounted) return;
      setState(() {
        _error = runtimeErrorMessage(error);
        _loading = false;
      });
    }
  }

  List<String> _selectedLocalPaths() {
    final files = _diff?.files ?? const <runtime_api.CloudSyncFileDiffDto>[];
    return [
      for (final file in files)
        if (_selectedPaths.contains(file.relativePath) &&
            _existsLocally(file.status))
          file.relativePath,
    ];
  }

  List<String> _selectedRemotePaths() {
    final files = _diff?.files ?? const <runtime_api.CloudSyncFileDiffDto>[];
    return [
      for (final file in files)
        if (_selectedPaths.contains(file.relativePath) &&
            _existsRemotely(file.status))
          file.relativePath,
    ];
  }

  Future<void> _pushSelected() async {
    final syncDir = _resolvedSyncDir;
    final paths = _selectedLocalPaths();
    if (syncDir == null || paths.isEmpty || _busy) return;

    setState(() => _pushing = true);
    try {
      final gateway = await ref.read(campusRuntimeProvider.future);
      if (!mounted) return;
      if (gateway is! P3CampusRuntimeGateway) {
        showThudoToast(context, '当前运行时暂不支持清华云盘同步', isError: true);
        return;
      }
      final p3Gateway = gateway as P3CampusRuntimeGateway;

      final effectiveRepoId =
          widget.repoId ??
          (_diff != null && _diff!.repoId.isNotEmpty ? _diff!.repoId : null);
      final result = await p3Gateway.pushCloudSync(
        syncDir: syncDir,
        repoId: effectiveRepoId,
        relativePaths: paths,
      );
      if (!mounted) return;

      final succeeded = result.items.where((item) => item.ok).length;
      final failed = result.items.where((item) => !item.ok).length;
      final hasError =
          failed > 0 || (result.error != null && result.error!.trim().isNotEmpty);

      if (hasError) {
        showThudoToast(
          context,
          '上传完成：成功 $succeeded 项，失败 $failed 项',
          description: result.error?.trim().isNotEmpty == true
              ? result.error!.trim()
              : null,
          isError: true,
        );
      } else {
        showThudoToast(context, '已上传 $succeeded 项文件到云盘');
      }

      await _loadDiff();
    } on Object catch (error) {
      if (!mounted) return;
      showThudoToast(
        context,
        '上传到云盘失败',
        description: runtimeErrorMessage(error),
        isError: true,
      );
    } finally {
      if (mounted) {
        setState(() => _pushing = false);
      }
    }
  }

  Future<void> _pullSelected() async {
    final syncDir = _resolvedSyncDir;
    final paths = _selectedRemotePaths();
    if (syncDir == null || paths.isEmpty || _busy) return;

    setState(() => _pulling = true);
    try {
      final gateway = await ref.read(campusRuntimeProvider.future);
      if (!mounted) return;
      if (gateway is! P3CampusRuntimeGateway) {
        showThudoToast(context, '当前运行时暂不支持清华云盘同步', isError: true);
        return;
      }
      final p3Gateway = gateway as P3CampusRuntimeGateway;

      final effectiveRepoId =
          widget.repoId ??
          (_diff != null && _diff!.repoId.isNotEmpty ? _diff!.repoId : null);
      final result = await p3Gateway.pullCloudSync(
        syncDir: syncDir,
        repoId: effectiveRepoId,
        relativePaths: paths,
      );
      if (!mounted) return;

      final succeeded = result.items.where((item) => item.ok).length;
      final failed = result.items.where((item) => !item.ok).length;

      if (succeeded > 0) {
        await _reloadLocalProviders();
        if (!mounted) return;
      }

      final hasError =
          failed > 0 || (result.error != null && result.error!.trim().isNotEmpty);
      if (hasError) {
        showThudoToast(
          context,
          '拉取完成：成功 $succeeded 项，失败 $failed 项',
          description: result.error?.trim().isNotEmpty == true
              ? result.error!.trim()
              : null,
          isError: true,
        );
      } else {
        showThudoToast(context, '已从云盘拉取 $succeeded 项文件并刷新本地配置');
      }

      await _loadDiff();
    } on Object catch (error) {
      if (!mounted) return;
      showThudoToast(
        context,
        '从云盘拉取失败',
        description: runtimeErrorMessage(error),
        isError: true,
      );
    } finally {
      if (mounted) {
        setState(() => _pulling = false);
      }
    }
  }

  Future<void> _reloadLocalProviders() async {
    try {
      await ref.read(appSettingsProvider.notifier).reload();
    } on Object {
      // Non-fatal in minimal test containers.
    }
    ref.invalidate(thudoWidgetConfigProvider);
    ref.invalidate(residencePreferencesProvider);
    ref.invalidate(customTodosProvider);
    ref.invalidate(overviewProvider);
    if (widget.onPullCompleted != null) {
      await widget.onPullCompleted!();
    }
  }

  void _selectDiffOnly() {
    final files = _diff?.files ?? const <runtime_api.CloudSyncFileDiffDto>[];
    setState(() {
      _selectedPaths
        ..clear()
        ..addAll(
          files.where((f) => f.status != 'same').map((f) => f.relativePath),
        );
    });
  }

  void _selectAll() {
    final files = _diff?.files ?? const <runtime_api.CloudSyncFileDiffDto>[];
    setState(() {
      _selectedPaths
        ..clear()
        ..addAll(files.map((f) => f.relativePath));
    });
  }

  void _clearSelection() {
    setState(() => _selectedPaths.clear());
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final files = _diff?.files ?? const <runtime_api.CloudSyncFileDiffDto>[];
    final pushablePaths = _selectedLocalPaths();
    final pullablePaths = _selectedRemotePaths();

    final modifiedCount = files.where((f) => f.status == 'modified').length;
    final localOnlyCount = files.where((f) => f.status == 'local_only').length;
    final remoteOnlyCount = files
        .where((f) => f.status == 'remote_only')
        .length;
    final sameCount = files.where((f) => f.status == 'same').length;

    return ThudoDialog(
      constraints: const BoxConstraints(
        minWidth: 320,
        maxWidth: 680,
        maxHeight: 680,
      ),
      title: Row(
        children: [
          Icon(Icons.cloud_sync_outlined, size: 20, color: scheme.primary),
          const SizedBox(width: 8),
          const Expanded(child: Text('清华云盘同步')),
          ThudoButton(
            key: const ValueKey<String>('cloud-sync-refresh-button'),
            variant: FButtonVariant.outline,
            size: FButtonSizeVariant.sm,
            onPress: _busy ? null : () => unawaited(_loadDiff()),
            prefix: _loading
                ? const ThudoActivityIndicator(size: 14, label: '正在对比')
                : const Icon(Icons.refresh_rounded, size: 15),
            child: const Text('重新对比'),
          ),
        ],
      ),
      subtitle: _diff == null
          ? const Text('对比本地同步目录与清华云盘，按需选择上传或拉取配置')
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  '${_diff!.repoName.isEmpty ? '默认资料库' : _diff!.repoName} · ${_diff!.remoteRoot}',
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    _StatusCountChip(
                      label: '有差异',
                      count: modifiedCount,
                      color: const Color(0xFFD97706),
                    ),
                    _StatusCountChip(
                      label: '仅本地',
                      count: localOnlyCount,
                      color: scheme.primary,
                    ),
                    _StatusCountChip(
                      label: '仅云盘',
                      count: remoteOnlyCount,
                      color: const Color(0xFF0284C7),
                    ),
                    _StatusCountChip(
                      label: '已同步',
                      count: sameCount,
                      color: const Color(0xFF16A34A),
                    ),
                  ],
                ),
              ],
            ),
      body: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_error != null) ...[
            ThudoAlertBanner(
              destructive: true,
              icon: const Icon(Icons.error_outline_rounded, size: 18),
              title: const Text('同步状态检查异常'),
              subtitle: Text(_error!),
            ),
            const SizedBox(height: 10),
          ],
          if (_loading && _diff == null)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 36),
              child: Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    ThudoActivityIndicator(size: 24, label: '正在对比本地与云盘文件'),
                    SizedBox(height: 10),
                    Text('正在对比本地与清华云盘文件…'),
                  ],
                ),
              ),
            )
          else if (files.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 28),
              child: Center(
                child: Text(
                  _error == null ? '本地与云盘暂无可同步的配置文件' : '未能获取同步文件列表，请重试',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ),
            )
          else ...[
            Wrap(
              spacing: 6,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                ThudoButton(
                  key: const ValueKey<String>('cloud-sync-select-diff'),
                  variant: FButtonVariant.outline,
                  size: FButtonSizeVariant.sm,
                  onPress: _busy ? null : _selectDiffOnly,
                  child: const Text('仅选差异'),
                ),
                ThudoButton(
                  key: const ValueKey<String>('cloud-sync-select-all'),
                  variant: FButtonVariant.outline,
                  size: FButtonSizeVariant.sm,
                  onPress: _busy ? null : _selectAll,
                  child: const Text('全选'),
                ),
                ThudoButton(
                  key: const ValueKey<String>('cloud-sync-clear-selection'),
                  variant: FButtonVariant.ghost,
                  size: FButtonSizeVariant.sm,
                  onPress: _busy || _selectedPaths.isEmpty
                      ? null
                      : _clearSelection,
                  child: const Text('清空'),
                ),
                Text(
                  '已选 ${_selectedPaths.length}/${files.length} 项',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Flexible(
              child: ListView.separated(
                shrinkWrap: true,
                itemCount: files.length,
                separatorBuilder: (_, _) => const SizedBox(height: 8),
                itemBuilder: (context, index) {
                  final file = files[index];
                  final selected = _selectedPaths.contains(file.relativePath);
                  final expanded = _expandedPaths.contains(file.relativePath);
                  return _CloudSyncFileCard(
                    file: file,
                    selected: selected,
                    expanded: expanded,
                    enabled: !_busy,
                    onToggleSelected: (checked) {
                      setState(() {
                        if (checked) {
                          _selectedPaths.add(file.relativePath);
                        } else {
                          _selectedPaths.remove(file.relativePath);
                        }
                      });
                    },
                    onToggleExpanded: file.diffLines.isEmpty
                        ? null
                        : () {
                            setState(() {
                              if (expanded) {
                                _expandedPaths.remove(file.relativePath);
                              } else {
                                _expandedPaths.add(file.relativePath);
                              }
                            });
                          },
                  );
                },
              ),
            ),
          ],
        ],
      ),
      actions: [
        ThudoButton(
          key: const ValueKey<String>('cloud-sync-close-button'),
          variant: FButtonVariant.ghost,
          size: FButtonSizeVariant.sm,
          onPress: _busy ? null : () => Navigator.of(context).maybePop(),
          child: const Text('关闭'),
        ),
        ThudoButton(
          key: const ValueKey<String>('cloud-sync-pull-button'),
          variant: FButtonVariant.outline,
          size: FButtonSizeVariant.sm,
          onPress: _busy || pullablePaths.isEmpty
              ? null
              : () => unawaited(_pullSelected()),
          prefix: _pulling
              ? const ThudoActivityIndicator(size: 14, label: '正在拉取')
              : const Icon(Icons.cloud_download_outlined, size: 16),
          child: Text(
            _pulling
                ? '拉取中…'
                : pullablePaths.isEmpty
                ? '从云盘拉取'
                : '从云盘拉取 (${pullablePaths.length})',
          ),
        ),
        ThudoButton(
          key: const ValueKey<String>('cloud-sync-push-button'),
          variant: FButtonVariant.primary,
          size: FButtonSizeVariant.sm,
          onPress: _busy || pushablePaths.isEmpty
              ? null
              : () => unawaited(_pushSelected()),
          prefix: _pushing
              ? const ThudoActivityIndicator(size: 14, label: '正在上传')
              : const Icon(Icons.cloud_upload_outlined, size: 16),
          child: Text(
            _pushing
                ? '上传中…'
                : pushablePaths.isEmpty
                ? '上传到云盘'
                : '上传到云盘 (${pushablePaths.length})',
          ),
        ),
      ],
    );
  }
}

class _StatusCountChip extends StatelessWidget {
  const _StatusCountChip({
    required this.label,
    required this.count,
    required this.color,
  });

  final String label;
  final int count;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Text(
        '$label $count',
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
          color: color,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

class _CloudSyncFileCard extends StatelessWidget {
  const _CloudSyncFileCard({
    required this.file,
    required this.selected,
    required this.expanded,
    required this.enabled,
    required this.onToggleSelected,
    required this.onToggleExpanded,
  });

  final runtime_api.CloudSyncFileDiffDto file;
  final bool selected;
  final bool expanded;
  final bool enabled;
  final ValueChanged<bool> onToggleSelected;
  final VoidCallback? onToggleExpanded;

  (String, Color) _statusBadge(ColorScheme scheme) => switch (file.status) {
    'local_only' => ('仅本地', scheme.primary),
    'remote_only' => ('仅云盘', const Color(0xFF0284C7)),
    'modified' => ('有差异', const Color(0xFFD97706)),
    'same' => ('已同步', const Color(0xFF16A34A)),
    _ => (file.status, scheme.onSurfaceVariant),
  };

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final (statusLabel, statusColor) = _statusBadge(scheme);
    final friendly = cloudSyncFriendlyLabel(file.relativePath);

    return ThudoSurface(
      key: ValueKey<String>('cloud-sync-item-${file.relativePath}'),
      tone: ThudoSurfaceTone.subtle,
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ThudoCheckbox(
                key: ValueKey<String>('cloud-sync-check-${file.relativePath}'),
                value: selected,
                enabled: enabled,
                semanticsLabel: '选择 $friendly',
                onChanged: onToggleSelected,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            friendly,
                            style: theme.textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: statusColor.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(999),
                            border: Border.all(
                              color: statusColor.withValues(alpha: 0.35),
                            ),
                          ),
                          child: Text(
                            statusLabel,
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: statusColor,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      file.relativePath,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                        fontFamily: 'monospace',
                      ),
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 12,
                      runSpacing: 4,
                      children: [
                        Text(
                          '本地：${_formatSyncBytes(file.localSize)} · ${_formatSyncMtime(file.localMtime)}',
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                        Text(
                          '云盘：${_formatSyncBytes(file.remoteSize)} · ${_formatSyncMtime(file.remoteMtime)}',
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (onToggleExpanded != null) ...[
            const SizedBox(height: 6),
            Align(
              alignment: Alignment.centerLeft,
              child: ThudoButton(
                key: ValueKey<String>(
                  'cloud-sync-diff-toggle-${file.relativePath}',
                ),
                variant: FButtonVariant.ghost,
                size: FButtonSizeVariant.sm,
                onPress: onToggleExpanded,
                prefix: Icon(
                  expanded
                      ? Icons.expand_less_rounded
                      : Icons.expand_more_rounded,
                  size: 16,
                ),
                child: Text(expanded ? '收起差异' : '查看差异'),
              ),
            ),
            if (expanded) ...[
              const SizedBox(height: 6),
              _CloudSyncDiffPreview(
                key: ValueKey<String>(
                  'cloud-sync-diff-preview-${file.relativePath}',
                ),
                lines: file.diffLines,
              ),
            ],
          ],
        ],
      ),
    );
  }
}

class _CloudSyncDiffPreview extends StatelessWidget {
  const _CloudSyncDiffPreview({super.key, required this.lines});

  final List<String> lines;

  Color _lineColor(String line, ColorScheme scheme) {
    final trimmed = line.trimLeft();
    if (trimmed.startsWith('+')) return const Color(0xFF16A34A);
    if (trimmed.startsWith('~')) return const Color(0xFFD97706);
    if (trimmed.startsWith('-')) return scheme.error;
    return scheme.onSurface;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest.withValues(alpha: 0.55),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: scheme.outlineVariant.withValues(alpha: 0.6),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final line in lines)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 1),
              child: Text(
                line,
                style: theme.textTheme.bodySmall?.copyWith(
                  fontFamily: 'monospace',
                  fontSize: 12,
                  color: _lineColor(line, scheme),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
