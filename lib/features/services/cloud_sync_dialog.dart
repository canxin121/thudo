import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/core.dart' hide ThudoSurface, ThudoSurfaceTone;
import '../../data/app_storage_layout.dart';
import '../../data/thukit_failure.dart';
import '../../state/thukit_client_provider.dart';
import '../../state/app_settings_controller.dart';
import '../../state/campus_auth_controller.dart';
import '../../state/overview_controller.dart';
import '../../state/residence_preferences_controller.dart';
import '../overview/widgets/campus_todos.dart';
import '../overview/widgets/overview_components.dart'
    show ThudoSurface, ThudoSurfaceTone;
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
  final rawName = segments.isEmpty ? normalized : segments.last;
  return rawName.replaceFirst(RegExp(r'\.json$', caseSensitive: false), '');
}

/// Human-friendly Chinese description explaining what a sync item stores
/// without exposing internal JSON file paths.
String cloudSyncFriendlyDescription(String relativePath) {
  final normalized = relativePath.replaceAll('\\', '/').trim();
  switch (normalized) {
    case 'campus/preferences.json':
      return '学期选择、洗衣楼栋等校园偏好';
    case 'campus/todos.json':
      return '本地创建的自定义待办事项';
    case 'app/preferences.json':
      return '主题外观、界面布局与桌面小组件配置';
  }
  if (normalized.startsWith('campus/accounts/')) {
    if (normalized.endsWith('/residence.json')) {
      return '已绑定的宿舍楼栋、楼层与电费查询配置';
    }
    final fileName = normalized.split('/').last;
    if (fileName.startsWith('schedule_edits_') && fileName.endsWith('.json')) {
      return '手动添加或调整的个人课程安排';
    }
  }
  return '应用同步配置数据';
}

enum _DiffKind { added, modified, removed, info }

class _HumanizedDiffEntry {
  const _HumanizedDiffEntry({
    required this.kind,
    required this.fieldLabel,
    required this.valueText,
  });

  final _DiffKind kind;
  final String fieldLabel;
  final String valueText;
}

const Map<String, String> _kKnownDiffFieldLabels = <String, String>{
  'academic.selectedSemester': '当前学期',
  'selectedSemester': '当前学期',
  'laundry.defaultBuilding': '默认洗衣楼栋',
  'defaultBuilding': '默认洗衣楼栋',
  'laundry.legacyKey': '旧版洗衣设置',
  'legacyKey': '旧版设置项',
  'laundryBuilding': '洗衣楼栋',
  'dormitory': '宿舍信息',
  'dormitory.building': '宿舍楼栋',
  'dormitory.buildingId': '宿舍楼栋编号',
  'dormitory.floor': '宿舍楼层',
  'dormitory.room': '宿舍房间号',
  'building': '楼栋',
  'buildingName': '楼栋名称',
  'floor': '楼层',
  'room': '房间号',
  'themeMode': '外观主题',
  'app.themeMode': '外观主题',
  'theme': '主题风格',
  'locale': '语言设置',
  'todos': '待办事项',
  'items': '条目列表',
  'widgets': '桌面小组件',
  'scheduleEdits': '课表编辑记录',
};

String _humanizeDiffFieldKey(String rawKey) {
  final trimmed = rawKey.trim();
  if (_kKnownDiffFieldLabels.containsKey(trimmed)) {
    return _kKnownDiffFieldLabels[trimmed]!;
  }
  final parts = trimmed.split('.');
  if (parts.length > 1) {
    final tail = parts.last;
    if (_kKnownDiffFieldLabels.containsKey(tail)) {
      return _kKnownDiffFieldLabels[tail]!;
    }
  }
  // Convert camelCase or snake_case segments into clean readable labels.
  final lastSegment = parts.isEmpty ? trimmed : parts.last;
  final spaced = lastSegment
      .replaceAll('_', ' ')
      .replaceAllMapped(
        RegExp(r'([a-z])([A-Z])'),
        (m) => '${m.group(1)} ${m.group(2)}',
      )
      .trim();
  if (spaced.isEmpty) return '配置项';
  return spaced[0].toUpperCase() + spaced.substring(1);
}

String _humanizeDiffScalar(String raw) {
  final trimmed = raw.trim();
  if (trimmed.isEmpty) return '空';
  if (trimmed == 'true') return '开启';
  if (trimmed == 'false') return '关闭';
  if (trimmed == 'null') return '未设置';
  if (trimmed.length >= 2 &&
      ((trimmed.startsWith('"') && trimmed.endsWith('"')) ||
          (trimmed.startsWith("'") && trimmed.endsWith("'")))) {
    return trimmed.substring(1, trimmed.length - 1);
  }
  return trimmed;
}

_HumanizedDiffEntry _humanizeDiffLine(String rawLine) {
  final trimmed = rawLine.trim();
  _DiffKind kind = _DiffKind.info;
  var rest = trimmed;
  if (rest.startsWith('+')) {
    kind = _DiffKind.added;
    rest = rest.substring(1).trim();
  } else if (rest.startsWith('~')) {
    kind = _DiffKind.modified;
    rest = rest.substring(1).trim();
  } else if (rest.startsWith('-')) {
    kind = _DiffKind.removed;
    rest = rest.substring(1).trim();
  }

  final colonIndex = rest.indexOf(':');
  if (colonIndex <= 0) {
    return _HumanizedDiffEntry(
      kind: kind,
      fieldLabel: '变更内容',
      valueText: _humanizeDiffScalar(rest),
    );
  }

  final rawKey = rest.substring(0, colonIndex).trim();
  final rawValue = rest.substring(colonIndex + 1).trim();
  final fieldLabel = _humanizeDiffFieldKey(rawKey);

  String valueText;
  if (rawValue.contains('->')) {
    final arrowIdx = rawValue.indexOf('->');
    final before = _humanizeDiffScalar(rawValue.substring(0, arrowIdx));
    final after = _humanizeDiffScalar(rawValue.substring(arrowIdx + 2));
    valueText = '$before → $after';
  } else {
    valueText = _humanizeDiffScalar(rawValue);
  }

  return _HumanizedDiffEntry(
    kind: kind,
    fieldLabel: fieldLabel,
    valueText: valueText,
  );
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

final RegExp _kUnsafeCloudErrorPattern = RegExp(
  r'https?://|file://|ftp://|\b(?:localhost|(?:\d{1,3}\.){3}\d{1,3}|[a-z0-9-]+(?:\.[a-z0-9-]+)+)\b|#\d+\s|stack\s*trace|backtrace|panicked at|\.dart:|\.rs:|(?:^|\s)(?:[A-Za-z]:\\|/(?:home|Users|tmp|var|etc|opt|usr)/)',
  caseSensitive: false,
);

String? _sanitizeCloudSyncError(String? raw) {
  final trimmed = raw?.trim();
  if (trimmed == null || trimmed.isEmpty) return null;
  final mapped = runtimeErrorMessage(trimmed);
  if (mapped != '请求未完成，原因尚未确认，请重试') {
    return mapped;
  }
  final hasUnsafe =
      trimmed.contains('\n') ||
      trimmed.contains('\r') ||
      _kUnsafeCloudErrorPattern.hasMatch(trimmed);
  if (hasUnsafe || !RegExp(r'[\u4e00-\u9fff]').hasMatch(trimmed)) {
    return '云盘同步失败，请稍后重试';
  }
  return trimmed;
}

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
  _CloudSyncDiffResult? _diff;
  final Set<String> _selectedPaths = <String>{};
  final Set<String> _expandedPaths = <String>{};
  bool _onlyDiffFilter = false;
  int _loadGeneration = 0;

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
    final layout = await AppStorageLayout.resolveDefault(
      supportDirectoryProvider: ref.read(thuKitSupportDirectoryProvider),
    );
    return layout?.syncDir.path;
  }

  Future<void> _loadDiff() async {
    final generation = ++_loadGeneration;
    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final syncDir = await _resolveSyncDir();
      if (!mounted || generation != _loadGeneration) return;
      if (syncDir == null || syncDir.isEmpty) {
        setState(() {
          _loading = false;
          _error = '当前环境无法定位本地同步目录';
        });
        return;
      }
      _resolvedSyncDir = syncDir;

      final client = await ref.read(thuKitClientProvider.future);
      if (!mounted) return;

      final raw = await ThuKitFailure.guard(
        () => client.cloud.inspectSyncDiff(
          localSyncDir: syncDir,
          repoIdOverride: widget.repoId,
        ),
      );
      final result = _parseCloudSyncDiffResult(raw);
      if (!mounted || generation != _loadGeneration) return;

      final nextSelected = <String>{
        for (final file in result.files)
          if (file.status != 'same') file.relativePath,
      };
      final validPaths = {for (final file in result.files) file.relativePath};
      setState(() {
        _diff = result;
        _error = _sanitizeCloudSyncError(result.error);
        _selectedPaths
          ..clear()
          ..addAll(nextSelected);
        _expandedPaths.removeWhere((p) => !validPaths.contains(p));
        _loading = false;
      });
    } on Object catch (error) {
      if (!mounted || generation != _loadGeneration) return;
      setState(() {
        _error = runtimeErrorMessage(error);
        _loading = false;
      });
    }
  }

  List<String> _selectedLocalPaths() {
    final files = _diff?.files ?? const <_CloudSyncFileDiff>[];
    return [
      for (final file in files)
        if (_selectedPaths.contains(file.relativePath) &&
            _existsLocally(file.status))
          file.relativePath,
    ];
  }

  List<String> _selectedRemotePaths() {
    final files = _diff?.files ?? const <_CloudSyncFileDiff>[];
    return [
      for (final file in files)
        if (_selectedPaths.contains(file.relativePath) &&
            _existsRemotely(file.status))
          file.relativePath,
    ];
  }

  String? _summarizeTransferError(
    _CloudSyncTransferResult result,
  ) {
    final top = _sanitizeCloudSyncError(result.error);
    if (top != null) {
      return top;
    }
    for (final item in result.items) {
      if (item.ok) continue;
      final itemErr = _sanitizeCloudSyncError(item.error);
      if (itemErr != null) {
        final label = cloudSyncFriendlyLabel(item.relativePath);
        return '$label：$itemErr';
      }
    }
    return null;
  }

  Future<void> _pushSelected() async {
    final syncDir = _resolvedSyncDir;
    final paths = _selectedLocalPaths();
    if (syncDir == null || paths.isEmpty || _busy) return;

    setState(() => _pushing = true);
    try {
      final client = await ref.read(thuKitClientProvider.future);
      if (!mounted) return;

      final effectiveRepoId =
          widget.repoId ??
          (_diff != null && _diff!.repoId.isNotEmpty ? _diff!.repoId : null);
      final raw = await ThuKitFailure.guard(
        () => client.cloud.pushSync(
          localSyncDir: syncDir,
          repoIdOverride: effectiveRepoId,
          relativePaths: paths,
        ),
      );
      final result = _parseCloudSyncTransferResult(raw);
      if (!mounted) return;

      final succeeded = result.items.where((item) => item.ok).length;
      final failed = result.items.where((item) => !item.ok).length;
      final hasError =
          failed > 0 || (result.error != null && result.error!.trim().isNotEmpty);

      if (hasError) {
        final detail = _summarizeTransferError(result);
        showThudoToast(
          context,
          succeeded == 0 && failed == 0
              ? '上传到云盘失败'
              : '上传完成：成功 $succeeded 项，失败 $failed 项',
          description: detail,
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
      final client = await ref.read(thuKitClientProvider.future);
      if (!mounted) return;

      final effectiveRepoId =
          widget.repoId ??
          (_diff != null && _diff!.repoId.isNotEmpty ? _diff!.repoId : null);
      final raw = await ThuKitFailure.guard(
        () => client.cloud.pullSync(
          localSyncDir: syncDir,
          repoIdOverride: effectiveRepoId,
          relativePaths: paths,
        ),
      );
      final result = _parseCloudSyncTransferResult(raw);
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
        final detail = _summarizeTransferError(result);
        showThudoToast(
          context,
          succeeded == 0 && failed == 0
              ? '从云盘拉取失败'
              : '拉取完成：成功 $succeeded 项，失败 $failed 项',
          description: detail,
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
    final files = _diff?.files ?? const <_CloudSyncFileDiff>[];
    setState(() {
      _selectedPaths
        ..clear()
        ..addAll(
          files.where((f) => f.status != 'same').map((f) => f.relativePath),
        );
    });
  }

  void _selectAll() {
    final files = _diff?.files ?? const <_CloudSyncFileDiff>[];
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
    final tokens = ThudoThemeExtension.of(context);
    final files = _diff?.files ?? const <_CloudSyncFileDiff>[];
    final pushablePaths = _selectedLocalPaths();
    final pullablePaths = _selectedRemotePaths();

    final modifiedCount = files.where((f) => f.status == 'modified').length;
    final localOnlyCount = files.where((f) => f.status == 'local_only').length;
    final remoteOnlyCount = files
        .where((f) => f.status == 'remote_only')
        .length;
    final sameCount = files.where((f) => f.status == 'same').length;
    final diffCount = modifiedCount + localOnlyCount + remoteOnlyCount;
    final visibleFiles = _onlyDiffFilter
        ? files.where((f) => f.status != 'same').toList(growable: false)
        : files;

    final isSyncing = _loading || _pushing || _pulling;
    final isConnected = !isSyncing && _diff != null && _error == null;
    final pulseColor = isSyncing
        ? scheme.primary
        : _error != null
        ? tokens.danger
        : isConnected
        ? tokens.success
        : scheme.outlineVariant;
    final syncStateLabel = _pushing
        ? '上传中'
        : _pulling
        ? '拉取中'
        : _loading
        ? '对比中'
        : _error != null
        ? '连接异常'
        : '已连接';
    final syncStateTone = isSyncing
        ? ThudoStatusTone.primary
        : _error != null
        ? ThudoStatusTone.danger
        : ThudoStatusTone.success;

    DateTime? latestTime;
    for (final file in files) {
      for (final raw in [file.remoteMtime, file.localMtime]) {
        final parsed = raw == null ? null : DateTime.tryParse(raw.trim());
        if (parsed != null &&
            (latestTime == null || parsed.isAfter(latestTime))) {
          latestTime = parsed;
        }
      }
    }
    final latestTimeLabel = latestTime == null
        ? null
        : _formatSyncMtime(latestTime.toIso8601String());

    final viewport = MediaQuery.sizeOf(context);
    final dialogWidth = (viewport.width - 48).clamp(340.0, 920.0);
    final maxDialogHeight = (viewport.height - 64).clamp(440.0, 860.0);
    final maxBodyHeight = (maxDialogHeight - 210).clamp(240.0, 620.0);

    return ThudoDialog(
      constraints: BoxConstraints(
        minWidth: 340,
        maxWidth: dialogWidth,
        maxHeight: maxDialogHeight,
      ),
      title: Row(
        children: [
          ThudoPulseDot(
            color: pulseColor,
            size: 7,
            animate: isSyncing,
          ),
          const SizedBox(width: 6),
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
          ? const Text('对比本地配置与清华云盘，按需选择上传或拉取')
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      '云盘资料库：${_diff!.repoName.isEmpty ? '默认资料库' : _diff!.repoName}',
                    ),
                    ThudoStatusPill(
                      label: syncStateLabel,
                      tone: syncStateTone,
                      compact: true,
                    ),
                    const ThudoStatusPill(
                      icon: Icons.cloud_outlined,
                      label: '清华云盘',
                      tone: ThudoStatusTone.info,
                      variant: ThudoPillVariant.outlined,
                      compact: true,
                    ),
                    if (latestTimeLabel != null)
                      ThudoStatusPill(
                        icon: Icons.schedule_rounded,
                        label: latestTimeLabel,
                        tone: ThudoStatusTone.neutral,
                        compact: true,
                      ),
                  ],
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    _StatusCountChip(
                      label: '有差异',
                      count: modifiedCount,
                      tone: ThudoStatusTone.warning,
                    ),
                    _StatusCountChip(
                      label: '仅本地',
                      count: localOnlyCount,
                      tone: ThudoStatusTone.primary,
                    ),
                    _StatusCountChip(
                      label: '仅云盘',
                      count: remoteOnlyCount,
                      tone: ThudoStatusTone.info,
                    ),
                    _StatusCountChip(
                      label: '已同步',
                      count: sameCount,
                      tone: ThudoStatusTone.success,
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    ThudoFilterPill(
                      key: const ValueKey<String>('cloud-sync-only-diff-filter'),
                      icon: Icons.filter_list_rounded,
                      label: '仅看有差异',
                      selected: _onlyDiffFilter,
                      expand: false,
                      onPressed: _busy
                          ? null
                          : () => setState(
                              () => _onlyDiffFilter = !_onlyDiffFilter,
                            ),
                    ),
                  ],
                ),
              ],
            ),
      body: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: maxBodyHeight),
        child: AnimatedSize(
          duration: ThudoMotion.durationOf(context, ThudoMotion.normal),
          curve: ThudoMotion.standard,
          alignment: Alignment.topCenter,
          child: Column(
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
                const SizedBox(height: 8),
              ],
              if (_loading && _diff == null)
                const Flexible(
                  child: SingleChildScrollView(
                    child: ThudoDetailDialogSkeleton(
                      minHeight: 200,
                      lineCount: 5,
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
                spacing: 8,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  ThudoButton(
                    key: const ValueKey<String>('cloud-sync-select-diff'),
                    variant: FButtonVariant.outline,
                    size: FButtonSizeVariant.sm,
                    mainAxisSize: MainAxisSize.min,
                    prefix: const Icon(Icons.done_all_rounded, size: 15),
                    onPress: _busy || diffCount == 0 ? null : _selectDiffOnly,
                    child: const Text(
                      '全选差异项',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  ThudoButton(
                    key: const ValueKey<String>('cloud-sync-select-all'),
                    variant: FButtonVariant.outline,
                    size: FButtonSizeVariant.sm,
                    mainAxisSize: MainAxisSize.min,
                    onPress: _busy ? null : _selectAll,
                    child: const Text('全选'),
                  ),
                  ThudoButton(
                    key: const ValueKey<String>('cloud-sync-clear-selection'),
                    variant: FButtonVariant.ghost,
                    size: FButtonSizeVariant.sm,
                    mainAxisSize: MainAxisSize.min,
                    onPress: _busy || _selectedPaths.isEmpty
                        ? null
                        : _clearSelection,
                    child: const Text('清空'),
                  ),
                  Text(
                    _onlyDiffFilter
                        ? '已选 ${_selectedPaths.length}/${files.length} 项 · 显示 ${visibleFiles.length} 项差异'
                        : '已选 ${_selectedPaths.length}/${files.length} 项',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              if (visibleFiles.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 24),
                  child: Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          '所有配置文件均已与清华云盘保持同步',
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Center(
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(minWidth: 112),
                            child: ThudoButton(
                              variant: FButtonVariant.outline,
                              size: FButtonSizeVariant.sm,
                              mainAxisSize: MainAxisSize.min,
                              onPress: () =>
                                  setState(() => _onlyDiffFilter = false),
                              child: const Text('显示全部文件'),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                )
              else
                Flexible(
                  child: ListView.separated(
                    shrinkWrap: true,
                    itemCount: visibleFiles.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 6),
                    itemBuilder: (context, index) {
                      final file = visibleFiles[index];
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
      ),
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
    required this.tone,
  });

  final String label;
  final int count;
  final ThudoStatusTone tone;

  @override
  Widget build(BuildContext context) {
    return ThudoStatusPill(label: '$label $count', tone: tone, compact: true);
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

  final _CloudSyncFileDiff file;
  final bool selected;
  final bool expanded;
  final bool enabled;
  final ValueChanged<bool> onToggleSelected;
  final VoidCallback? onToggleExpanded;

  (String, Color, ThudoStatusTone, String) _statusMeta(
    ColorScheme scheme,
    ThudoThemeExtension tokens,
  ) => switch (file.status) {
    'local_only' => (
      '仅本地',
      scheme.primary,
      ThudoStatusTone.primary,
      '仅保存在当前设备，可上传至云盘',
    ),
    'remote_only' => (
      '仅云盘',
      tokens.info,
      ThudoStatusTone.info,
      '仅保存在清华云盘，可拉取到本机',
    ),
    'modified' => (
      '有差异',
      tokens.warning,
      ThudoStatusTone.warning,
      '本地与云盘存在配置差异，可展开核对变更',
    ),
    'same' => ('已同步', tokens.success, ThudoStatusTone.success, '本地与云盘内容一致'),
    _ => ('未知状态', scheme.onSurfaceVariant, ThudoStatusTone.neutral, ''),
  };

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final tokens = ThudoThemeExtension.of(context);
    final (statusLabel, statusColor, statusTone, statusHint) = _statusMeta(
      scheme,
      tokens,
    );
    final friendly = cloudSyncFriendlyLabel(file.relativePath);
    final description = cloudSyncFriendlyDescription(file.relativePath);
    final hasLocal = _existsLocally(file.status);
    final hasRemote = _existsRemotely(file.status);

    return ThudoSurface(
      key: ValueKey<String>('cloud-sync-item-${file.relativePath}'),
      tone: ThudoSurfaceTone.subtle,
      radius: 12,
      leadingAccentColor: statusColor,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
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
                              height: 1.2,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        ThudoStatusPill(
                          label: statusLabel,
                          tone: statusTone,
                          compact: true,
                        ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text.rich(
                      TextSpan(
                        children: [
                          TextSpan(
                            text: description,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: scheme.onSurfaceVariant,
                              height: 1.25,
                            ),
                          ),
                          if (statusHint.isNotEmpty) ...[
                            TextSpan(
                              text: ' · ',
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: scheme.onSurfaceVariant,
                              ),
                            ),
                            TextSpan(
                              text: statusHint,
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: statusColor.withValues(alpha: 0.9),
                                height: 1.25,
                              ),
                            ),
                          ],
                        ],
                      ),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 3),
                    Wrap(
                      spacing: 10,
                      runSpacing: 2,
                      children: [
                        if (hasLocal)
                          Text(
                            '本地：${_formatSyncBytes(file.localSize)} · ${_formatSyncMtime(file.localMtime)}',
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: scheme.onSurfaceVariant,
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                            ),
                          ),
                        if (hasRemote)
                          Text(
                            '云盘：${_formatSyncBytes(file.remoteSize)} · ${_formatSyncMtime(file.remoteMtime)}',
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: scheme.onSurfaceVariant,
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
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
            const SizedBox(height: 4),
            Align(
              alignment: Alignment.centerLeft,
              child: ThudoButton(
                key: ValueKey<String>(
                  'cloud-sync-diff-toggle-${file.relativePath}',
                ),
                variant: FButtonVariant.ghost,
                size: FButtonSizeVariant.sm,
                onPress: onToggleExpanded,
                prefix: ThudoExpandChevron(expanded: expanded, size: 16),
                child: Text(
                  expanded
                      ? '收起差异'
                      : '查看差异 (${file.diffLines.length} 项变更)',
                ),
              ),
            ),
            ThudoCollapsibleSection(
              expanded: expanded,
              child: Padding(
                padding: const EdgeInsets.only(top: 4),
                child: _CloudSyncDiffPreview(
                  key: ValueKey<String>(
                    'cloud-sync-diff-preview-${file.relativePath}',
                  ),
                  lines: file.diffLines,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _CloudSyncDiffPreview extends StatelessWidget {
  const _CloudSyncDiffPreview({super.key, required this.lines});

  final List<String> lines;

  (String, ThudoStatusTone) _kindBadge(_DiffKind kind) => switch (kind) {
    _DiffKind.added => ('新增', ThudoStatusTone.success),
    _DiffKind.modified => ('修改', ThudoStatusTone.warning),
    _DiffKind.removed => ('移除', ThudoStatusTone.danger),
    _DiffKind.info => ('变更', ThudoStatusTone.neutral),
  };

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final entries = [for (final line in lines) _humanizeDiffLine(line)];
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(8),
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
          for (var i = 0; i < entries.length; i++) ...[
            if (i > 0) const SizedBox(height: 4),
            Builder(
              builder: (context) {
                final entry = entries[i];
                final (badgeLabel, badgeTone) = _kindBadge(entry.kind);
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    ThudoStatusPill(
                      label: badgeLabel,
                      tone: badgeTone,
                      compact: true,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: RichText(
                        text: TextSpan(
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: scheme.onSurface,
                            height: 1.4,
                          ),
                          children: [
                            TextSpan(
                              text: '${entry.fieldLabel}：',
                              style: const TextStyle(
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            TextSpan(
                              text: entry.valueText,
                              style: TextStyle(color: scheme.onSurfaceVariant),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                );
              },
            ),
          ],
        ],
      ),
    );
  }
}
String _normalizeCloudSyncStatus(Object? raw) {
  final value = (raw ?? '').toString().trim();
  return switch (value) {
    'Same' || 'same' => 'same',
    'LocalOnly' || 'local_only' => 'local_only',
    'RemoteOnly' || 'remote_only' => 'remote_only',
    'Modified' || 'modified' => 'modified',
    _ => value.toLowerCase(),
  };
}

BigInt? _parseOptionalBigInt(Object? value) {
  if (value == null) return null;
  if (value is BigInt) return value;
  if (value is int) return BigInt.from(value);
  if (value is num) return BigInt.from(value.toInt());
  return BigInt.tryParse(value.toString().trim());
}

String? _parseOptionalString(Object? value) {
  if (value == null) return null;
  final text = value.toString();
  return text.isEmpty ? null : text;
}

_CloudSyncDiffResult _parseCloudSyncDiffResult(
  Map<String, dynamic> map,
) {
  final rawFiles = map['files'];
  final files = <_CloudSyncFileDiff>[];
  if (rawFiles is List<dynamic>) {
    for (final entry in rawFiles) {
      if (entry is! Map) continue;
      final item = Map<String, dynamic>.from(entry);
      final rawLines = item['diff_lines'];
      final diffLines = rawLines is List<dynamic>
          ? rawLines.map((e) => e.toString()).toList(growable: false)
          : const <String>[];
      files.add(
        _CloudSyncFileDiff(
          relativePath: (item['relative_path'] ?? '').toString(),
          status: _normalizeCloudSyncStatus(item['status']),
          localSize: _parseOptionalBigInt(item['local_size']),
          remoteSize: _parseOptionalBigInt(item['remote_size']),
          localSha256: _parseOptionalString(item['local_sha256']),
          remoteSha256: _parseOptionalString(item['remote_sha256']),
          localMtime: _parseOptionalString(item['local_mtime']),
          remoteMtime: _parseOptionalString(item['remote_mtime']),
          diffLines: diffLines,
        ),
      );
    }
  }
  return _CloudSyncDiffResult(
    repoId: (map['repo_id'] ?? '').toString(),
    repoName: (map['repo_name'] ?? '').toString(),
    remoteRoot: (map['remote_root'] ?? '/THUdo/sync').toString(),
    files: files,
    generatedAt: (map['generated_at'] ?? DateTime.now().toIso8601String())
        .toString(),
    source: (map['source'] ?? 'live').toString(),
    status: (map['status'] ?? 'ok').toString(),
    error: _parseOptionalString(map['error']),
  );
}

_CloudSyncTransferResult _parseCloudSyncTransferResult(
  Map<String, dynamic> map,
) {
  final rawItems = map['items'];
  final items = <_CloudSyncTransferItem>[];
  if (rawItems is List<dynamic>) {
    for (final entry in rawItems) {
      if (entry is! Map) continue;
      final item = Map<String, dynamic>.from(entry);
      items.add(
        _CloudSyncTransferItem(
          relativePath: (item['relative_path'] ?? '').toString(),
          direction: (item['direction'] ?? '').toString(),
          bytes: _parseOptionalBigInt(item['bytes']) ?? BigInt.zero,
          ok: item['ok'] == true,
          error: _parseOptionalString(item['error']),
        ),
      );
    }
  }
  return _CloudSyncTransferResult(
    repoId: (map['repo_id'] ?? '').toString(),
    repoName: (map['repo_name'] ?? '').toString(),
    remoteRoot: (map['remote_root'] ?? '/THUdo/sync').toString(),
    items: items,
    generatedAt: (map['generated_at'] ?? DateTime.now().toIso8601String())
        .toString(),
    source: (map['source'] ?? 'live').toString(),
    status: (map['status'] ?? 'ok').toString(),
    error: _parseOptionalString(map['error']),
  );
}


class _CloudSyncFileDiff {
  const _CloudSyncFileDiff({
    required this.relativePath,
    required this.status,
    this.localSize,
    this.remoteSize,
    this.localSha256,
    this.remoteSha256,
    this.localMtime,
    this.remoteMtime,
    required this.diffLines,
  });

  final String relativePath;
  final String status;
  final BigInt? localSize;
  final BigInt? remoteSize;
  final String? localSha256;
  final String? remoteSha256;
  final String? localMtime;
  final String? remoteMtime;
  final List<String> diffLines;
}

class _CloudSyncDiffResult {
  const _CloudSyncDiffResult({
    required this.repoId,
    required this.repoName,
    required this.remoteRoot,
    required this.files,
    required this.generatedAt,
    required this.source,
    required this.status,
    this.error,
  });

  final String repoId;
  final String repoName;
  final String remoteRoot;
  final List<_CloudSyncFileDiff> files;
  final String generatedAt;
  final String source;
  final String status;
  final String? error;
}

class _CloudSyncTransferItem {
  const _CloudSyncTransferItem({
    required this.relativePath,
    required this.direction,
    required this.bytes,
    required this.ok,
    this.error,
  });

  final String relativePath;
  final String direction;
  final BigInt bytes;
  final bool ok;
  final String? error;
}

class _CloudSyncTransferResult {
  const _CloudSyncTransferResult({
    required this.repoId,
    required this.repoName,
    required this.remoteRoot,
    required this.items,
    required this.generatedAt,
    required this.source,
    required this.status,
    this.error,
  });

  final String repoId;
  final String repoName;
  final String remoteRoot;
  final List<_CloudSyncTransferItem> items;
  final String generatedAt;
  final String source;
  final String status;
  final String? error;
}
