import 'dart:async';
import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';
import 'package:thudo/core/core.dart';
import '../../data/campus_runtime.dart';
import '../../src/rust/api/runtime.dart' as runtime_api;
import '../../state/campus_auth_controller.dart';
import '../learn_files/learn_course_files_dialog.dart'
    show openSavedLearnFileOnDesktop;
import 'cloud_sync_dialog.dart';

String _formatBytes(BigInt bytes) {
  final value = bytes.toDouble();
  if (value < 1024) return '${bytes.toInt()} B';
  if (value < 1024 * 1024) {
    return '${(value / 1024).toStringAsFixed(1)} KB';
  }
  if (value < 1024 * 1024 * 1024) {
    return '${(value / (1024 * 1024)).toStringAsFixed(1)} MB';
  }
  return '${(value / (1024 * 1024 * 1024)).toStringAsFixed(2)} GB';
}

/// Cleans raw HTML into readable plain text with preserved paragraphs and
/// decoded HTML entities, stripping `<style>`, `<script>`, and `<head>` blocks.
String cleanHtmlToReadableText(String rawHtml) {
  var text = rawHtml;
  // Remove head, style, script, noscript blocks and HTML comments.
  text = text.replaceAll(
    RegExp(r'<!--[\s\S]*?-->', caseSensitive: false),
    '',
  );
  text = text.replaceAll(
    RegExp(r'<head\b[^>]*>[\s\S]*?</head>', caseSensitive: false),
    '',
  );
  text = text.replaceAll(
    RegExp(r'<style\b[^>]*>[\s\S]*?</style>', caseSensitive: false),
    '',
  );
  text = text.replaceAll(
    RegExp(r'<script\b[^>]*>[\s\S]*?</script>', caseSensitive: false),
    '',
  );
  text = text.replaceAll(
    RegExp(r'<noscript\b[^>]*>[\s\S]*?</noscript>', caseSensitive: false),
    '',
  );

  // Convert structural breaks to newlines before stripping remaining tags.
  text = text.replaceAll(RegExp(r'<br\s*/?>', caseSensitive: false), '\n');
  text = text.replaceAll(
    RegExp(r'</(p|h[1-6]|blockquote|section|article)\s*>', caseSensitive: false),
    '\n\n',
  );
  text = text.replaceAll(
    RegExp(r'</(div|tr|li|dd|dt)\s*>', caseSensitive: false),
    '\n',
  );
  text = text.replaceAll(RegExp(r'<li\b[^>]*>', caseSensitive: false), '\n• ');
  text = text.replaceAll(
    RegExp(r'</(td|th)\s*>', caseSensitive: false),
    '  ',
  );
  text = text.replaceAll(RegExp(r'<hr\s*/?>', caseSensitive: false), '\n\n');

  // Strip remaining HTML tags.
  text = text.replaceAll(RegExp(r'<[^>]+>'), '');

  // Decode named HTML entities.
  const namedEntities = <String, String>{
    '&nbsp;': ' ',
    '&ensp;': ' ',
    '&emsp;': '  ',
    '&amp;': '&',
    '&lt;': '<',
    '&gt;': '>',
    '&quot;': '"',
    '&apos;': "'",
    '&#39;': "'",
    '&mdash;': '—',
    '&ndash;': '–',
    '&hellip;': '…',
    '&ldquo;': '“',
    '&rdquo;': '”',
    '&lsquo;': '‘',
    '&rsquo;': '’',
    '&copy;': '©',
    '&reg;': '®',
    '&middot;': '·',
    '&times;': '×',
    '&divide;': '÷',
  };
  namedEntities.forEach((entity, replacement) {
    text = text.replaceAll(entity, replacement);
  });

  // Decode numeric HTML entities (decimal and hex).
  text = text.replaceAllMapped(RegExp(r'&#(\d+);'), (match) {
    final code = int.tryParse(match.group(1) ?? '');
    if (code == null || code <= 0 || code > 0x10FFFF) return match.group(0)!;
    return String.fromCharCode(code);
  });
  text = text.replaceAllMapped(RegExp(r'&#[xX]([0-9a-fA-F]+);'), (match) {
    final code = int.tryParse(match.group(1) ?? '', radix: 16);
    if (code == null || code <= 0 || code > 0x10FFFF) return match.group(0)!;
    return String.fromCharCode(code);
  });

  // Normalize whitespace and paragraph breaks.
  text = text.replaceAll('\r\n', '\n').replaceAll('\r', '\n');
  final lines = text
      .split('\n')
      .map((line) => line.replaceAll(RegExp(r'[ \t\u00A0]+'), ' ').trim())
      .toList();
  final buffer = StringBuffer();
  var consecutiveEmpty = 0;
  for (final line in lines) {
    if (line.isEmpty) {
      consecutiveEmpty += 1;
      if (consecutiveEmpty <= 1 && buffer.isNotEmpty) {
        buffer.writeln();
      }
    } else {
      consecutiveEmpty = 0;
      buffer.writeln(line);
    }
  }
  return buffer.toString().trim();
}

IconData _cloudFileIcon(String fileName, {bool isDir = false}) {
  if (isDir) return Icons.folder_outlined;
  final lower = fileName.trim().toLowerCase();
  final dotIdx = lower.lastIndexOf('.');
  if (dotIdx < 0 || dotIdx == lower.length - 1) {
    return Icons.insert_drive_file_outlined;
  }
  final ext = lower.substring(dotIdx + 1);
  return switch (ext) {
    'pdf' => Icons.picture_as_pdf_outlined,
    'doc' || 'docx' || 'rtf' || 'odt' || 'txt' || 'md' =>
      Icons.description_outlined,
    'xls' || 'xlsx' || 'csv' || 'ods' || 'tsv' => Icons.table_chart_outlined,
    'ppt' || 'pptx' || 'key' || 'odp' => Icons.slideshow_outlined,
    'png' ||
    'jpg' ||
    'jpeg' ||
    'gif' ||
    'webp' ||
    'svg' ||
    'bmp' ||
    'heic' ||
    'ico' => Icons.image_outlined,
    'zip' || 'rar' || '7z' || 'tar' || 'gz' || 'bz2' || 'xz' || 'tgz' =>
      Icons.folder_zip_outlined,
    'dart' ||
    'py' ||
    'js' ||
    'ts' ||
    'tsx' ||
    'jsx' ||
    'rs' ||
    'c' ||
    'cc' ||
    'cpp' ||
    'h' ||
    'hpp' ||
    'java' ||
    'kt' ||
    'go' ||
    'sh' ||
    'bash' ||
    'zsh' ||
    'json' ||
    'yaml' ||
    'yml' ||
    'toml' ||
    'xml' ||
    'html' ||
    'css' ||
    'sql' => Icons.code_rounded,
    _ => Icons.insert_drive_file_outlined,
  };
}

String _cloudPermissionLabel(String rawPermission) {
  return switch (rawPermission.trim().toLowerCase()) {
    'r' => '只读',
    'rw' => '可读写',
    '' => '未知权限',
    final other => other,
  };
}

Widget _buildCloudPermissionBadge(BuildContext context, String rawPermission) {
  final scheme = Theme.of(context).colorScheme;
  final lower = rawPermission.trim().toLowerCase();
  final isReadWrite = lower == 'rw';
  final bgColor = isReadWrite
      ? scheme.primaryContainer
      : scheme.surfaceContainerHighest;
  final fgColor = isReadWrite
      ? scheme.onPrimaryContainer
      : scheme.onSurfaceVariant;
  return Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
    decoration: BoxDecoration(
      color: bgColor,
      borderRadius: BorderRadius.circular(999),
    ),
    child: Text(
      _cloudPermissionLabel(rawPermission),
      style: Theme.of(context).textTheme.labelSmall?.copyWith(
        color: fgColor,
        fontWeight: FontWeight.w600,
      ),
    ),
  );
}

/// Opens a centered read-only dialog listing existing Tsinghua Cloud share links.
/// Creating or deleting share links remains in Authenticated WebView.
Future<void> showCloudShareLinksDialog(BuildContext context) {
  return showThudoDialog<void>(
    context: context,
    builder: (_) => const CloudShareLinksDialog(),
  );
}

class CloudShareLinksDialog extends ConsumerStatefulWidget {
  const CloudShareLinksDialog({super.key});

  @override
  ConsumerState<CloudShareLinksDialog> createState() =>
      _CloudShareLinksDialogState();
}

class _CloudShareLinksDialogState extends ConsumerState<CloudShareLinksDialog> {
  bool _loading = true;
  String? _error;
  List<runtime_api.CloudShareLinkDto> _links = const [];

  @override
  void initState() {
    super.initState();
    unawaited(_loadLinks());
  }

  Future<void> _loadLinks() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final gw = await ref.read(campusRuntimeProvider.future);
      if (!mounted) return;
      if (gw is! P3CampusRuntimeGateway) {
        setState(() {
          _loading = false;
          _error = '当前运行时暂不支持读取云盘外链，请使用网页端查看';
        });
        return;
      }
      final res = await (gw as P3CampusRuntimeGateway).loadCloudShareLinks();
      if (!mounted) return;
      final err = res.error?.trim();
      setState(() {
        _loading = false;
        _links = res.links;
        _error = (err != null && err.isNotEmpty) ? err : null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = '加载我的外链失败：$e';
      });
    }
  }

  Future<void> _copyLink(String url) async {
    await Clipboard.setData(ClipboardData(text: url));
    if (!mounted) return;
    showThudoToast(context, '已复制外链地址');
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return ThudoDialog(
      constraints: const BoxConstraints(minWidth: 320, maxWidth: 640),
      title: Row(
        children: [
          const Expanded(child: Text('我的外链（只读）')),
          ThudoButton(
            variant: FButtonVariant.secondary,
            size: FButtonSizeVariant.sm,
            onPress: () => openAuthenticatedWebView(
              context,
              title: '清华云盘',
              url: CampusWebViewRegistry.campusCloudDriveUrl,
              subtitle: '安全免登录页（新增 / 删除外链）',
            ),
            prefix: const Icon(Icons.open_in_browser_outlined, size: 16),
            child: const Text('网页管理外链'),
          ),
        ],
      ),
      body: SizedBox(
        width: 580,
        height: 400,
        child: _loading
            ? const Center(child: ThudoActivityIndicator(size: 24))
            : _error != null && _links.isEmpty
            ? Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(_error!, textAlign: TextAlign.center),
                    const SizedBox(height: 10),
                    ThudoButton(
                      variant: FButtonVariant.outline,
                      size: FButtonSizeVariant.sm,
                      onPress: () => unawaited(_loadLinks()),
                      child: const Text('重试'),
                    ),
                  ],
                ),
              )
            : _links.isEmpty
            ? Center(
                child: Text(
                  '暂无已创建的分享外链（新增或删除外链请前往网页端管理）。',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              )
            : ListView.separated(
                itemCount: _links.length,
                separatorBuilder: (_, _) => const ThudoDivider(),
                itemBuilder: (context, index) {
                  final link = _links[index];
                  final name = (link.objName ?? '').trim().isNotEmpty
                      ? link.objName!.trim()
                      : link.path;
                  final meta = [
                    if ((link.repoName ?? '').trim().isNotEmpty)
                      link.repoName!.trim(),
                    link.path,
                    '浏览 ${link.viewCnt} 次',
                    if (link.isExpired)
                      '已过期'
                    else if ((link.expireDate ?? '').trim().isNotEmpty)
                      '有效期至 ${link.expireDate!.trim()}',
                  ];
                  return ThudoTile(
                    prefix: Icon(
                      link.isDir
                          ? Icons.folder_shared_outlined
                          : Icons.link_rounded,
                      color: link.isExpired ? scheme.error : scheme.primary,
                    ),
                    title: Text(name),
                    subtitle: Text(meta.join(' · ')),
                    suffix: ThudoButton(
                      variant: FButtonVariant.ghost,
                      size: FButtonSizeVariant.sm,
                      onPress: link.link.trim().isEmpty
                          ? null
                          : () => unawaited(_copyLink(link.link)),
                      prefix: const Icon(Icons.copy_rounded, size: 16),
                      child: const Text('复制链接'),
                    ),
                  );
                },
              ),
      ),
      actions: [
        ThudoIconButton(
          tooltip: '刷新外链',
          onPressed: _loading ? null : () => unawaited(_loadLinks()),
          icon: const Icon(Icons.refresh_rounded, size: 20),
        ),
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

/// Tsinghua Cloud libraries browser with cross-library search, direct file
/// download, file upload, temporary link preview, and share links viewer.
/// Destructive actions (delete/share management) stay in Authenticated WebView.
class CloudLibrariesBrowserCard extends ConsumerStatefulWidget {
  const CloudLibrariesBrowserCard({
    super.key,
    this.savePathPicker,
    this.uploadFilePicker,
    this.fileOpener,
  });

  /// Override only for deterministic widget tests; production uses `file_selector`.
  final Future<String?> Function(String suggestedName)? savePathPicker;

  /// Override only for deterministic widget tests; production uses `file_selector`.
  final Future<XFile?> Function()? uploadFilePicker;

  /// Override only for deterministic widget tests; production opens via OS handler.
  final Future<bool> Function(String filePath)? fileOpener;

  @override
  ConsumerState<CloudLibrariesBrowserCard> createState() =>
      _CloudLibrariesBrowserCardState();
}

class _CloudLibrariesBrowserCardState
    extends ConsumerState<CloudLibrariesBrowserCard> {
  final TextEditingController _searchController = TextEditingController();

  bool _loading = false;
  String? _error;
  List<runtime_api.CloudLibraryDto> _libraries = const [];
  runtime_api.CloudLibraryDto? _selectedRepo;
  String _currentPath = '/';
  List<runtime_api.CloudDirEntryDto> _entries = const [];
  bool _dirLoading = false;
  String? _dirError;

  bool _searchActive = false;
  bool _searching = false;
  String? _searchError;
  String _activeQuery = '';
  BigInt _searchTotal = BigInt.zero;
  List<runtime_api.CloudSearchHitDto> _searchHits = const [];

  String? _downloadingKey;
  String? _linkLoadingKey;
  bool _uploading = false;
  String? _lastDownloadedPath;
  String? _lastDownloadNotice;

  @override
  void initState() {
    super.initState();
    unawaited(_loadLibraries());
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<P2ReadOnlyCampusRuntimeGateway?> _gateway() async {
    try {
      final gw = await ref.read(campusRuntimeProvider.future);
      return gw is P2ReadOnlyCampusRuntimeGateway
          ? gw as P2ReadOnlyCampusRuntimeGateway
          : null;
    } catch (_) {
      return null;
    }
  }

  Future<P3CampusRuntimeGateway?> _p3Gateway() async {
    try {
      final gw = await ref.read(campusRuntimeProvider.future);
      return gw is P3CampusRuntimeGateway ? gw as P3CampusRuntimeGateway : null;
    } catch (_) {
      return null;
    }
  }

  Future<void> _loadLibraries() async {
    if (!mounted) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    final gw = await _gateway();
    if (!mounted) return;
    if (gw == null) {
      setState(() {
        _loading = false;
        _error = '当前运行时未启用云盘只读浏览，可直接点击上方免登录打开网页';
      });
      return;
    }
    try {
      final res = await gw.loadCloudLibraries();
      if (!mounted) return;
      setState(() {
        _loading = false;
        _libraries = res.libraries;
        _error = res.error;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = '加载资料库失败：$e';
      });
    }
  }

  Future<void> _openDir(runtime_api.CloudLibraryDto repo, String path) async {
    setState(() {
      _searchActive = false;
      _selectedRepo = repo;
      _currentPath = path;
      _dirLoading = true;
      _dirError = null;
    });
    final gw = await _gateway();
    if (!mounted) return;
    if (gw == null) {
      setState(() {
        _dirLoading = false;
        _dirError = '当前运行时不支持目录读取';
      });
      return;
    }
    try {
      final res = await gw.listCloudDir(repoId: repo.id, path: path);
      if (!mounted) return;
      setState(() {
        _dirLoading = false;
        _entries = res.entries;
        _dirError = res.error;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _dirLoading = false;
        _dirError = '读取目录失败：$e';
      });
    }
  }

  Future<void> _searchFiles() async {
    final query = _searchController.text.trim();
    if (query.isEmpty) {
      _clearSearch();
      return;
    }
    setState(() {
      _searchActive = true;
      _searching = true;
      _activeQuery = query;
      _searchError = null;
    });
    final p3 = await _p3Gateway();
    if (!mounted) return;
    if (p3 == null) {
      setState(() {
        _searching = false;
        _searchError = '当前运行时暂不支持跨库文件搜索';
      });
      return;
    }
    try {
      final res = await p3.searchCloudFiles(
        query: query,
        page: 1,
        perPage: 20,
      );
      if (!mounted) return;
      final err = res.error?.trim();
      setState(() {
        _searching = false;
        _searchHits = res.results;
        _searchTotal = res.total;
        _searchError = (err != null && err.isNotEmpty) ? err : null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _searching = false;
        _searchError = '搜索云盘文件失败：$e';
      });
    }
  }

  void _clearSearch() {
    _searchController.clear();
    setState(() {
      _searchActive = false;
      _searching = false;
      _activeQuery = '';
      _searchError = null;
      _searchHits = const [];
      _searchTotal = BigInt.zero;
    });
  }

  Future<String?> _pickSavePath(String suggestedName) async {
    if (widget.savePathPicker != null) {
      return widget.savePathPicker!(suggestedName);
    }
    try {
      final location = await getSaveLocation(suggestedName: suggestedName);
      return location?.path;
    } on UnimplementedError {
      // Mobile platforms may not support OS save dialogs; fall back to app downloads/documents dir.
      final dir =
          await getDownloadsDirectory() ??
          await getApplicationDocumentsDirectory();
      final sanitized = suggestedName
          .replaceAll(RegExp(r'[\\/:*?"<>|]'), '_')
          .trim();
      final baseName = sanitized.isEmpty ? 'cloud-file' : sanitized;
      var candidate = '${dir.path}${Platform.pathSeparator}$baseName';
      if (!File(candidate).existsSync()) {
        return candidate;
      }
      final dot = baseName.lastIndexOf('.');
      final stem = dot > 0 ? baseName.substring(0, dot) : baseName;
      final ext = dot > 0 ? baseName.substring(dot) : '';
      for (var i = 1; i <= 999; i++) {
        candidate = '${dir.path}${Platform.pathSeparator}$stem ($i)$ext';
        if (!File(candidate).existsSync()) {
          return candidate;
        }
      }
      return '${dir.path}${Platform.pathSeparator}${DateTime.now().millisecondsSinceEpoch}_$baseName';
    }
  }

  Future<void> _downloadFile({
    required String repoId,
    required String path,
    required String fileName,
  }) async {
    final key = '$repoId::$path';
    if (_downloadingKey != null) return;
    setState(() => _downloadingKey = key);
    try {
      final p3 = await _p3Gateway();
      if (!mounted) return;
      if (p3 == null) {
        showThudoToast(context, '当前运行时暂不支持直接下载云盘文件', isError: true);
        return;
      }
      final outputPath = await _pickSavePath(fileName);
      if (!mounted) return;
      if (outputPath == null || outputPath.trim().isEmpty) {
        return;
      }
      final res = await p3.downloadCloudFile(
        repoId: repoId,
        path: path,
        outputPath: outputPath,
      );
      if (!mounted) return;
      final err = res.error?.trim();
      if (err != null && err.isNotEmpty) {
        showThudoToast(context, '下载失败：$err', isError: true);
        return;
      }
      final notice = '已保存 ${res.fileName}（${_formatBytes(res.bytesWritten)}）';
      setState(() {
        _lastDownloadedPath = res.outputPath;
        _lastDownloadNotice = notice;
      });
      showThudoToast(context, notice);
    } catch (e) {
      if (!mounted) return;
      showThudoToast(context, '下载失败：$e', isError: true);
    } finally {
      if (mounted) {
        setState(() => _downloadingKey = null);
      }
    }
  }

  Future<void> _openSavedFile() async {
    final savedPath = _lastDownloadedPath;
    if (savedPath == null || savedPath.isEmpty) return;
    final opener = widget.fileOpener ?? openSavedLearnFileOnDesktop;
    final opened = await opener(savedPath);
    if (!mounted) return;
    if (!opened) {
      showThudoToast(context, '无法直接打开文件，请使用「复制路径」手动查看', isError: true);
    }
  }

  Future<void> _uploadFile() async {
    final repo = _selectedRepo;
    if (repo == null || _uploading) return;
    if (repo.permission.trim().toLowerCase() == 'r') {
      showThudoToast(context, '当前资料库为只读权限，无法上传文件', isError: true);
      return;
    }
    try {
      final picked = widget.uploadFilePicker != null
          ? await widget.uploadFilePicker!()
          : await openFile();
      if (!mounted || picked == null) return;
      final localPath = picked.path.trim();
      if (localPath.isEmpty) {
        showThudoToast(context, '未获取到有效的本地文件路径', isError: true);
        return;
      }
      final pickedName = picked.name.trim().isNotEmpty
          ? picked.name.trim()
          : localPath.split(RegExp(r'[/\\]')).last;

      var replace = false;
      final hasDuplicate = _entries.any(
        (entry) => entry.entryType != 'dir' && entry.name == pickedName,
      );
      if (hasDuplicate) {
        final choice = await showThudoDialog<String>(
          context: context,
          builder: (dialogContext) => ThudoDialog(
            constraints: const BoxConstraints(minWidth: 320, maxWidth: 460),
            title: const Text('同名文件已存在'),
            body: Text('当前目录已存在「$pickedName」，请选择上传方式：'),
            actions: [
              ThudoButton(
                variant: FButtonVariant.ghost,
                size: FButtonSizeVariant.sm,
                onPress: () => Navigator.of(dialogContext).pop(),
                child: const Text('取消'),
              ),
              ThudoButton(
                variant: FButtonVariant.outline,
                size: FButtonSizeVariant.sm,
                onPress: () => Navigator.of(dialogContext).pop('keep'),
                child: const Text('保留两者'),
              ),
              ThudoButton(
                variant: FButtonVariant.primary,
                size: FButtonSizeVariant.sm,
                onPress: () => Navigator.of(dialogContext).pop('replace'),
                child: const Text('覆盖原文件'),
              ),
            ],
          ),
        );
        if (!mounted || choice == null) return;
        replace = choice == 'replace';
      }

      setState(() => _uploading = true);
      final p3 = await _p3Gateway();
      if (!mounted) return;
      if (p3 == null) {
        showThudoToast(context, '当前运行时暂不支持上传云盘文件', isError: true);
        return;
      }
      final res = await p3.uploadCloudFile(
        repoId: repo.id,
        parentDir: _currentPath,
        localPath: localPath,
        fileName: pickedName.isNotEmpty ? pickedName : null,
        replace: replace,
      );
      if (!mounted) return;
      final err = res.error?.trim();
      if (err != null && err.isNotEmpty) {
        showThudoToast(context, '上传失败：$err', isError: true);
        return;
      }
      showThudoToast(
        context,
        '已上传 ${res.fileName}（${_formatBytes(res.bytesUploaded)}）',
      );
      await _openDir(repo, _currentPath);
    } catch (e) {
      if (!mounted) return;
      showThudoToast(context, '上传失败：$e', isError: true);
    } finally {
      if (mounted) {
        setState(() => _uploading = false);
      }
    }
  }

  Future<void> _requestDownloadLink({
    required String repoId,
    required String path,
    required String fileName,
  }) async {
    final key = '$repoId::$path';
    if (_linkLoadingKey != null) return;
    setState(() => _linkLoadingKey = key);
    try {
      final p3 = await _p3Gateway();
      if (!mounted) return;
      if (p3 == null) {
        showThudoToast(context, '当前运行时暂不支持获取云盘下载链接', isError: true);
        return;
      }
      final res = await p3.getCloudFileDownloadLink(
        repoId: repoId,
        path: path,
        reuse: true,
      );
      if (!mounted) return;
      final err = res.error?.trim();
      if ((err != null && err.isNotEmpty) || res.downloadUrl.trim().isEmpty) {
        showThudoToast(
          context,
          '获取下载链接失败：${err ?? '未返回有效链接'}',
          isError: true,
        );
        return;
      }
      final url = res.downloadUrl.trim();
      setState(() => _linkLoadingKey = null);
      await showThudoDialog<void>(
        context: context,
        builder: (dialogContext) => ThudoDialog(
          constraints: const BoxConstraints(minWidth: 320, maxWidth: 580),
          title: Text('链接与预览 · $fileName'),
          body: SizedBox(
            width: 520,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('已生成临时文件链接，可复制或直接在认证浏览器中打开预览：'),
                const SizedBox(height: 10),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: Theme.of(
                      dialogContext,
                    ).colorScheme.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: SelectableText(
                    url,
                    style: Theme.of(dialogContext).textTheme.bodySmall,
                  ),
                ),
              ],
            ),
          ),
          actions: [
            ThudoButton(
              variant: FButtonVariant.ghost,
              size: FButtonSizeVariant.sm,
              onPress: () async {
                await Clipboard.setData(ClipboardData(text: url));
                if (!mounted) return;
                showThudoToast(context, '已复制下载链接');
              },
              prefix: const Icon(Icons.copy_rounded, size: 16),
              child: const Text('复制链接'),
            ),
            ThudoButton(
              variant: FButtonVariant.secondary,
              size: FButtonSizeVariant.sm,
              onPress: () {
                Navigator.of(dialogContext).pop();
                openAuthenticatedWebView(
                  context,
                  title: fileName,
                  url: url,
                  subtitle: '清华云盘文件预览',
                );
              },
              prefix: const Icon(Icons.open_in_browser_outlined, size: 16),
              child: const Text('在浏览器中打开'),
            ),
            ThudoButton(
              variant: FButtonVariant.ghost,
              size: FButtonSizeVariant.sm,
              onPress: () => Navigator.of(dialogContext).pop(),
              child: const Text('关闭'),
            ),
          ],
        ),
      );
    } catch (e) {
      if (!mounted) return;
      showThudoToast(context, '获取下载链接失败：$e', isError: true);
    } finally {
      if (mounted) {
        setState(() => _linkLoadingKey = null);
      }
    }
  }

  String _parentPath(String path) {
    final trimmed = path.endsWith('/') && path.length > 1
        ? path.substring(0, path.length - 1)
        : path;
    final idx = trimmed.lastIndexOf('/');
    if (idx <= 0) return '/';
    return trimmed.substring(0, idx);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return ThudoSurface(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.folder_shared_outlined, color: scheme.primary),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  _searchActive
                      ? '云盘搜索结果（共 $_searchTotal 条）'
                      : _selectedRepo == null
                      ? '我的资料库'
                      : '${_selectedRepo!.name} · $_currentPath',
                  style: theme.textTheme.titleMedium,
                ),
              ),
              if (!_searchActive && _selectedRepo != null) ...[
                ThudoButton(
                  key: const ValueKey('cloud-upload-file-button'),
                  variant: FButtonVariant.secondary,
                  size: FButtonSizeVariant.sm,
                  onPress:
                      _uploading ||
                          _selectedRepo!.permission.trim().toLowerCase() == 'r'
                      ? null
                      : () => unawaited(_uploadFile()),
                  prefix: _uploading
                      ? const ThudoActivityIndicator(size: 14, label: '正在上传')
                      : const Icon(Icons.upload_file_outlined, size: 16),
                  child: Text(_uploading ? '上传中…' : '上传文件'),
                ),
                const SizedBox(width: 6),
              ],
              ThudoButton(
                key: const ValueKey<String>('cloud-sync-button'),
                variant: FButtonVariant.outline,
                size: FButtonSizeVariant.sm,
                onPress: () => unawaited(showCloudSyncDialog(context, ref)),
                prefix: const Icon(Icons.cloud_sync_outlined, size: 16),
                child: const Text('云盘同步'),
              ),
              const SizedBox(width: 6),
              ThudoButton(
                variant: FButtonVariant.outline,
                size: FButtonSizeVariant.sm,
                onPress: () => unawaited(showCloudShareLinksDialog(context)),
                prefix: const Icon(Icons.link_rounded, size: 16),
                child: const Text('我的外链'),
              ),
              if (!_searchActive && _selectedRepo != null)
                ThudoButton(
                  variant: FButtonVariant.ghost,
                  size: FButtonSizeVariant.sm,
                  onPress: () {
                    if (_currentPath == '/') {
                      setState(() {
                        _selectedRepo = null;
                        _entries = const [];
                        _dirError = null;
                      });
                    } else {
                      unawaited(
                        _openDir(_selectedRepo!, _parentPath(_currentPath)),
                      );
                    }
                  },
                  prefix: const Icon(Icons.arrow_back, size: 16),
                  child: Text(_currentPath == '/' ? '返回资料库' : '上一级'),
                ),
              ThudoIconButton(
                tooltip: '刷新',
                onPressed: _loading || _dirLoading || _searching
                    ? null
                    : () {
                        if (_searchActive) {
                          unawaited(_searchFiles());
                        } else if (_selectedRepo != null) {
                          unawaited(_openDir(_selectedRepo!, _currentPath));
                        } else {
                          unawaited(_loadLibraries());
                        }
                      },
                icon: const Icon(Icons.refresh_rounded, size: 20),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: ThudoTextField(
                  controller: _searchController,
                  textInputAction: TextInputAction.search,
                  hint: '跨库搜索云盘文件名或内容…',
                  prefixIcon: const Icon(Icons.search_rounded, size: 18),
                  onSubmitted: (_) => unawaited(_searchFiles()),
                ),
              ),
              const SizedBox(width: 8),
              ThudoButton(
                variant: FButtonVariant.secondary,
                size: FButtonSizeVariant.sm,
                onPress: _searching ? null : () => unawaited(_searchFiles()),
                child: const Text('搜索'),
              ),
              if (_searchActive || _activeQuery.isNotEmpty) ...[
                const SizedBox(width: 4),
                ThudoButton(
                  variant: FButtonVariant.ghost,
                  size: FButtonSizeVariant.sm,
                  onPress: _clearSearch,
                  child: const Text('清除'),
                ),
              ],
            ],
          ),
          if (_lastDownloadNotice != null && _lastDownloadedPath != null) ...[
            const SizedBox(height: 10),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: scheme.surfaceContainerHighest.withValues(alpha: 0.6),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: scheme.outlineVariant.withValues(alpha: 0.6),
                ),
              ),
              child: Row(
                children: [
                  Icon(
                    Icons.check_circle_outline_rounded,
                    size: 16,
                    color: scheme.primary,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      _lastDownloadNotice!,
                      style: theme.textTheme.bodySmall,
                    ),
                  ),
                  ThudoButton(
                    key: const ValueKey('cloud-open-downloaded-file'),
                    variant: FButtonVariant.ghost,
                    size: FButtonSizeVariant.sm,
                    onPress: () => unawaited(_openSavedFile()),
                    child: const Text('打开文件'),
                  ),
                  ThudoButton(
                    variant: FButtonVariant.ghost,
                    size: FButtonSizeVariant.sm,
                    onPress: () async {
                      await Clipboard.setData(
                        ClipboardData(text: _lastDownloadedPath!),
                      );
                      if (!context.mounted) return;
                      showThudoToast(context, '已复制保存路径');
                    },
                    child: const Text('复制路径'),
                  ),
                  ThudoIconButton(
                    tooltip: '关闭提示',
                    onPressed: () => setState(() {
                      _lastDownloadNotice = null;
                      _lastDownloadedPath = null;
                    }),
                    icon: const Icon(Icons.close_rounded, size: 16),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 10),
          if (_searchActive) ...[
            if (_searching)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 16),
                child: Center(child: ThudoActivityIndicator(size: 24)),
              )
            else if (_searchError != null)
              Text(_searchError!, style: TextStyle(color: scheme.error))
            else if (_searchHits.isEmpty)
              Text(
                '未找到包含「$_activeQuery」的文件',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              )
            else
              Column(
                children: [
                  for (final hit in _searchHits)
                    ThudoTile(
                      prefix: Icon(
                        _cloudFileIcon(hit.name, isDir: hit.isDir),
                      ),
                      title: Text(hit.name),
                      subtitle: Text(
                        [
                          if ((hit.repoName ?? '').trim().isNotEmpty)
                            hit.repoName!.trim(),
                          hit.fullpath,
                          if (hit.size != null) _formatBytes(hit.size!),
                        ].join(' · '),
                      ),
                      suffix: hit.isDir
                          ? null
                          : _buildDownloadButton(
                              repoId: hit.repoId,
                              path: hit.fullpath,
                              fileName: hit.name,
                            ),
                    ),
                ],
              ),
          ] else if (_selectedRepo == null) ...[
            if (_loading)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 16),
                child: Center(child: ThudoActivityIndicator(size: 24)),
              )
            else if (_error != null)
              Text(_error!, style: TextStyle(color: scheme.onSurfaceVariant))
            else if (_libraries.isEmpty)
              Text(
                '暂无可浏览的云盘资料库（也可使用上方免登录网页管理云盘）。',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              )
            else
              Column(
                children: [
                  for (final repo in _libraries)
                    ThudoTile(
                      prefix: Icon(
                        repo.encrypted
                            ? Icons.lock_outline
                            : Icons.cloud_outlined,
                        color: scheme.primary,
                      ),
                      title: Text(repo.name),
                      subtitle: Text(
                        (repo.ownerName ?? '').isNotEmpty
                            ? repo.ownerName!
                            : repo.owner,
                      ),
                      suffix: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          _buildCloudPermissionBadge(context, repo.permission),
                          const SizedBox(width: 6),
                          const Icon(Icons.chevron_right),
                        ],
                      ),
                      onTap: () => unawaited(_openDir(repo, '/')),
                    ),
                ],
              ),
          ] else ...[
            if (_dirLoading)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 16),
                child: Center(child: ThudoActivityIndicator(size: 24)),
              )
            else if (_dirError != null)
              Text(_dirError!, style: TextStyle(color: scheme.error))
            else if (_entries.isEmpty)
              Text(
                '该目录为空',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              )
            else
              Column(
                children: [
                  for (final entry in _entries)
                    ThudoTile(
                      prefix: Icon(
                        _cloudFileIcon(
                          entry.name,
                          isDir: entry.entryType == 'dir',
                        ),
                      ),
                      title: Text(entry.name),
                      subtitle: Text(
                        [
                          if ((entry.modifierName ?? '').isNotEmpty)
                            entry.modifierName!,
                          if (entry.size != null) _formatBytes(entry.size!),
                        ].join(' · '),
                      ),
                      suffix: entry.entryType == 'dir'
                          ? const Icon(Icons.chevron_right)
                          : _buildDownloadButton(
                              repoId: _selectedRepo!.id,
                              path: _currentPath == '/'
                                  ? '/${entry.name}'
                                  : '$_currentPath/${entry.name}',
                              fileName: entry.name,
                            ),
                      onTap: entry.entryType == 'dir'
                          ? () {
                              final next = _currentPath == '/'
                                  ? '/${entry.name}'
                                  : '$_currentPath/${entry.name}';
                              unawaited(_openDir(_selectedRepo!, next));
                            }
                          : null,
                    ),
                ],
              ),
          ],
        ],
      ),
    );
  }

  Widget _buildDownloadButton({
    required String repoId,
    required String path,
    required String fileName,
  }) {
    final key = '$repoId::$path';
    final downloading = _downloadingKey == key;
    final loadingLink = _linkLoadingKey == key;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        ThudoButton(
          key: ValueKey('cloud-download-$key'),
          variant: FButtonVariant.ghost,
          size: FButtonSizeVariant.sm,
          onPress: _downloadingKey != null
              ? null
              : () => unawaited(
                  _downloadFile(
                    repoId: repoId,
                    path: path,
                    fileName: fileName,
                  ),
                ),
          prefix: downloading
              ? const ThudoActivityIndicator(size: 14, label: '正在下载')
              : const Icon(Icons.download_outlined, size: 16),
          child: Text(downloading ? '下载中…' : '下载'),
        ),
        ThudoIconButton(
          key: ValueKey('cloud-link-$key'),
          tooltip: '查看下载链接或在浏览器中打开',
          onPressed: _linkLoadingKey != null
              ? null
              : () => unawaited(
                  _requestDownloadLink(
                    repoId: repoId,
                    path: path,
                    fileName: fileName,
                  ),
                ),
          icon: loadingLink
              ? const ThudoActivityIndicator(size: 14, label: '正在获取链接')
              : const Icon(Icons.open_in_new_rounded, size: 16),
        ),
      ],
    );
  }
}

/// Read-only Career job postings section with keyword search rendered alongside career talks.
class CareerJobsReadSection extends ConsumerStatefulWidget {
  const CareerJobsReadSection({super.key});

  @override
  ConsumerState<CareerJobsReadSection> createState() =>
      _CareerJobsReadSectionState();
}

class _CareerJobsReadSectionState extends ConsumerState<CareerJobsReadSection> {
  static const int _minFullPageSize = 10;

  final TextEditingController _searchController = TextEditingController();
  int _page = 1;
  bool _loading = false;
  String? _error;
  String _activeKeyword = '';
  List<runtime_api.CareerJobDto> _jobs = const [];

  bool get _hasNextPage => _jobs.length >= _minFullPageSize;

  @override
  void initState() {
    super.initState();
    unawaited(_loadPage(1));
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _runSearch() async {
    final kw = _searchController.text.trim();
    setState(() => _activeKeyword = kw);
    await _loadPage(1);
  }

  Future<void> _clearSearch() async {
    _searchController.clear();
    setState(() => _activeKeyword = '');
    await _loadPage(1);
  }

  void _openJobDetail(runtime_api.CareerJobDto job) {
    final url = job.detailUrl.trim();
    final targetUrl =
        url.isNotEmpty ? url : 'https://career.tsinghua.edu.cn/';
    unawaited(
      showThudoDialog<void>(
        context: context,
        builder: (dialogContext) {
          final theme = Theme.of(dialogContext);
          final scheme = theme.colorScheme;
          return ThudoDialog(
            constraints: const BoxConstraints(minWidth: 320, maxWidth: 540),
            title: Text(job.title),
            body: SizedBox(
              width: 480,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      if ((job.employer ?? '').trim().isNotEmpty)
                        _buildMetaChip(
                          dialogContext,
                          icon: Icons.business_outlined,
                          label: job.employer!.trim(),
                        ),
                      if ((job.scope ?? '').trim().isNotEmpty)
                        _buildMetaChip(
                          dialogContext,
                          icon: Icons.badge_outlined,
                          label: job.scope!.trim(),
                        ),
                      if (job.publishDate.trim().isNotEmpty)
                        _buildMetaChip(
                          dialogContext,
                          icon: Icons.calendar_today_outlined,
                          label: '发布：${job.publishDate.trim()}',
                        ),
                    ],
                  ),
                  if (url.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    Text(
                      '可在清华就业信息网查看完整岗位职责、应聘要求与投递入口。',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            actions: [
              if (url.isNotEmpty)
                ThudoButton(
                  variant: FButtonVariant.ghost,
                  size: FButtonSizeVariant.sm,
                  onPress: () async {
                    await Clipboard.setData(ClipboardData(text: targetUrl));
                    if (!dialogContext.mounted) return;
                    showThudoToast(dialogContext, '已复制岗位链接');
                  },
                  prefix: const Icon(Icons.copy_rounded, size: 15),
                  child: const Text('复制链接'),
                ),
              ThudoButton(
                variant: FButtonVariant.secondary,
                size: FButtonSizeVariant.sm,
                onPress: () {
                  Navigator.of(dialogContext).pop();
                  unawaited(
                    openAuthenticatedWebView(
                      context,
                      title: job.title,
                      url: targetUrl,
                      subtitle: '清华大学就业信息网',
                    ),
                  );
                },
                prefix: const Icon(Icons.open_in_browser_outlined, size: 16),
                child: const Text('打开网页'),
              ),
              ThudoButton(
                variant: FButtonVariant.ghost,
                size: FButtonSizeVariant.sm,
                onPress: () => Navigator.of(dialogContext).pop(),
                child: const Text('关闭'),
              ),
            ],
          );
        },
      ),
    );
  }

  Future<void> _loadPage(int page) async {
    setState(() {
      _page = page;
      _loading = true;
      _error = null;
    });
    try {
      final gw = await ref.read(campusRuntimeProvider.future);
      if (!mounted) return;
      final runtime_api.CareerJobsResultDto res;
      if (_activeKeyword.isNotEmpty) {
        if (gw is! P3CampusRuntimeGateway) {
          setState(() {
            _loading = false;
            _error = '当前运行时暂不支持招聘岗位关键词搜索';
          });
          return;
        }
        res = await (gw as P3CampusRuntimeGateway).searchCareerJobs(
          keyword: _activeKeyword,
          page: page,
        );
      } else {
        if (gw is! P2ReadOnlyCampusRuntimeGateway) {
          setState(() {
            _loading = false;
            _error = '当前运行时暂不支持招聘岗位查询';
          });
          return;
        }
        res = await (gw as P2ReadOnlyCampusRuntimeGateway).loadCareerJobs(
          page: page,
        );
      }
      if (!mounted) return;
      final err = res.error?.trim();
      setState(() {
        _loading = false;
        _jobs = res.jobs;
        _error = (err != null && err.isNotEmpty) ? err : null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = '加载招聘岗位失败：$e';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return ThudoSurface(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.work_outline_rounded, color: scheme.primary),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  _activeKeyword.isEmpty
                      ? '最新招聘岗位（第 $_page 页）'
                      : '岗位搜索「$_activeKeyword」（第 $_page 页）',
                  style: theme.textTheme.titleMedium,
                ),
              ),
              ThudoIconButton(
                tooltip: '上一页',
                onPressed: _loading || _page <= 1
                    ? null
                    : () => unawaited(_loadPage(_page - 1)),
                icon: const Icon(Icons.chevron_left),
              ),
              ThudoIconButton(
                tooltip: '下一页',
                onPressed: _loading || !_hasNextPage
                    ? null
                    : () => unawaited(_loadPage(_page + 1)),
                icon: const Icon(Icons.chevron_right),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: ThudoTextField(
                  controller: _searchController,
                  textInputAction: TextInputAction.search,
                  hint: '搜索职位、单位或关键词…',
                  prefixIcon: const Icon(Icons.search_rounded, size: 18),
                  onSubmitted: (_) => unawaited(_runSearch()),
                ),
              ),
              const SizedBox(width: 8),
              ThudoButton(
                variant: FButtonVariant.secondary,
                size: FButtonSizeVariant.sm,
                onPress: _loading ? null : () => unawaited(_runSearch()),
                child: const Text('搜索'),
              ),
              if (_activeKeyword.isNotEmpty) ...[
                const SizedBox(width: 4),
                ThudoButton(
                  variant: FButtonVariant.ghost,
                  size: FButtonSizeVariant.sm,
                  onPress: _loading ? null : () => unawaited(_clearSearch()),
                  child: const Text('清除'),
                ),
              ],
            ],
          ),
          const SizedBox(height: 8),
          if (_loading)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 16),
              child: Center(child: ThudoActivityIndicator(size: 24)),
            )
          else if (_error != null)
            Text(_error!, style: TextStyle(color: scheme.onSurfaceVariant))
          else if (_jobs.isEmpty)
            Text(
              _activeKeyword.isEmpty
                  ? '当前页暂无招聘岗位信息'
                  : '未找到包含「$_activeKeyword」的招聘岗位',
              style: theme.textTheme.bodySmall?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            )
          else
            Column(
              children: [
                for (final job in _jobs)
                  ThudoTile(
                    title: Text(job.title),
                    subtitle: Text(
                      [
                        if ((job.employer ?? '').isNotEmpty) job.employer!,
                        if ((job.scope ?? '').isNotEmpty) job.scope!,
                        if (job.publishDate.isNotEmpty) job.publishDate,
                      ].join(' · '),
                    ),
                    suffix: const Icon(Icons.chevron_right, size: 18),
                    onTap: () => _openJobDetail(job),
                  ),
              ],
            ),
        ],
      ),
    );
  }
}

Widget _buildMetaChip(
  BuildContext context, {
  required IconData icon,
  required String label,
  bool highlighted = false,
}) {
  final scheme = Theme.of(context).colorScheme;
  return Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
    decoration: BoxDecoration(
      color: highlighted
          ? scheme.primaryContainer
          : scheme.surfaceContainerHighest,
      borderRadius: BorderRadius.circular(999),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(
          icon,
          size: 14,
          color: highlighted
              ? scheme.onPrimaryContainer
              : scheme.onSurfaceVariant,
        ),
        const SizedBox(width: 5),
        Flexible(
          child: Text(
            label,
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: highlighted
                  ? scheme.onPrimaryContainer
                  : scheme.onSurface,
              fontWeight: highlighted ? FontWeight.w600 : FontWeight.w500,
            ),
          ),
        ),
      ],
    ),
  );
}

/// Centered dialog displaying full New Tsinghua Hall event details.
Future<void> showHallEventDetailDialog(
  BuildContext context, {
  required String eventId,
  required String title,
}) {
  return showThudoDialog<void>(
    context: context,
    builder: (_) => _HallEventDetailDialog(eventId: eventId, title: title),
  );
}

class _HallEventDetailDialog extends ConsumerStatefulWidget {
  const _HallEventDetailDialog({required this.eventId, required this.title});

  final String eventId;
  final String title;

  @override
  ConsumerState<_HallEventDetailDialog> createState() =>
      _HallEventDetailDialogState();
}

class _HallEventDetailDialogState
    extends ConsumerState<_HallEventDetailDialog> {
  bool _loading = true;
  String? _error;
  runtime_api.HallEventDetailDto? _detail;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final gw = await ref.read(campusRuntimeProvider.future);
      if (!mounted) return;
      if (gw is! P2ReadOnlyCampusRuntimeGateway) {
        setState(() {
          _loading = false;
          _error = '当前运行时暂不支持演出详情读取';
        });
        return;
      }
      final res = await (gw as P2ReadOnlyCampusRuntimeGateway)
          .loadHallEventDetail(eventId: widget.eventId);
      if (!mounted) return;
      setState(() {
        _loading = false;
        _detail = res.detail;
        _error = res.error;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = '读取演出详情失败：$e';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final detail = _detail;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final resolvedTitle =
        detail?.title.isNotEmpty == true ? detail!.title : widget.title;
    final posterUrl = (detail?.posterUrl ?? '').trim();
    final detailUrl = (detail?.detailUrl ?? '').trim();
    final webUrl =
        detailUrl.isNotEmpty ? detailUrl : 'https://www.hall.tsinghua.edu.cn/';

    return ThudoDialog(
      constraints: const BoxConstraints(minWidth: 320, maxWidth: 600),
      title: Text(resolvedTitle),
      body: SizedBox(
        width: 540,
        child: _loading
            ? const Padding(
                padding: EdgeInsets.symmetric(vertical: 24),
                child: Center(child: ThudoActivityIndicator(size: 24)),
              )
            : _error != null
            ? Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  ThudoAlertBanner(
                    destructive: true,
                    icon: const Icon(Icons.error_outline_rounded, size: 18),
                    title: const Text('演出详情加载失败'),
                    subtitle: Text(_error!),
                  ),
                  const SizedBox(height: 12),
                  ThudoButton(
                    variant: FButtonVariant.secondary,
                    size: FButtonSizeVariant.sm,
                    onPress: () => unawaited(_load()),
                    child: const Text('重试'),
                  ),
                ],
              )
            : SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // Header poster / title hero area
                    Container(
                      width: double.infinity,
                      decoration: BoxDecoration(
                        color: scheme.surfaceContainerHighest,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: posterUrl.isNotEmpty
                          ? Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                SizedBox(
                                  height: 168,
                                  width: double.infinity,
                                  child: Image.network(
                                    posterUrl,
                                    fit: BoxFit.cover,
                                    errorBuilder: (_, _, _) => Container(
                                      color: scheme.primaryContainer
                                          .withValues(alpha: 0.45),
                                      alignment: Alignment.center,
                                      child: Icon(
                                        Icons.theater_comedy_outlined,
                                        size: 40,
                                        color: scheme.primary,
                                      ),
                                    ),
                                  ),
                                ),
                                Padding(
                                  padding: const EdgeInsets.all(12),
                                  child: Text(
                                    resolvedTitle,
                                    style: theme.textTheme.titleSmall?.copyWith(
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                              ],
                            )
                          : Padding(
                              padding: const EdgeInsets.all(14),
                              child: Row(
                                children: [
                                  Container(
                                    width: 44,
                                    height: 44,
                                    decoration: BoxDecoration(
                                      color: scheme.primaryContainer,
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                    child: Icon(
                                      Icons.theater_comedy_outlined,
                                      color: scheme.onPrimaryContainer,
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          resolvedTitle,
                                          style: theme.textTheme.titleSmall
                                              ?.copyWith(
                                                fontWeight: FontWeight.w600,
                                              ),
                                        ),
                                        if (detail!.ticketStatus.isNotEmpty)
                                          Padding(
                                            padding: const EdgeInsets.only(
                                              top: 2,
                                            ),
                                            child: Text(
                                              detail.ticketStatus,
                                              style: theme.textTheme.bodySmall
                                                  ?.copyWith(
                                                    color: scheme.primary,
                                                  ),
                                            ),
                                          ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                    ),
                    const SizedBox(height: 12),
                    // Icon meta chips (time / venue / price / status)
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        if (detail!.showTime.isNotEmpty)
                          _buildMetaChip(
                            context,
                            icon: Icons.schedule_rounded,
                            label: detail.showTime,
                          ),
                        if (detail.venue.isNotEmpty)
                          _buildMetaChip(
                            context,
                            icon: Icons.location_on_outlined,
                            label: detail.venue,
                          ),
                        if ((detail.ticketPrice ?? '').isNotEmpty)
                          _buildMetaChip(
                            context,
                            icon: Icons.confirmation_number_outlined,
                            label: '票价 ${detail.ticketPrice}',
                            highlighted: true,
                          ),
                        if ((detail.saleTime ?? '').isNotEmpty)
                          _buildMetaChip(
                            context,
                            icon: Icons.event_available_outlined,
                            label: '售票 ${detail.saleTime}',
                          ),
                        if (detail.ticketStatus.isNotEmpty)
                          _buildMetaChip(
                            context,
                            icon: Icons.info_outline_rounded,
                            label: detail.ticketStatus,
                          ),
                      ],
                    ),
                    if ((detail.warmNotice ?? '').isNotEmpty) ...[
                      const SizedBox(height: 12),
                      ThudoSurface(
                        tone: ThudoSurfaceTone.subtle,
                        padding: const EdgeInsets.all(10),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Icon(
                              Icons.tips_and_updates_outlined,
                              size: 16,
                              color: scheme.primary,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                '温馨提示：${detail.warmNotice}',
                                style: theme.textTheme.bodySmall,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                    if (detail.description.isNotEmpty) ...[
                      const SizedBox(height: 12),
                      SelectableText(
                        cleanHtmlToReadableText(detail.description),
                      ),
                    ],
                  ],
                ),
              ),
      ),
      actions: [
        if (detail != null)
          ThudoButton(
            variant: FButtonVariant.secondary,
            size: FButtonSizeVariant.sm,
            onPress: () => openAuthenticatedWebView(
              context,
              title: resolvedTitle,
              url: webUrl,
              subtitle: '新清华学堂演出详情页',
            ),
            prefix: const Icon(Icons.open_in_browser_outlined, size: 16),
            child: const Text('打开网页'),
          ),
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

/// Centered Tsinghua Student Mail inbox, profile summary, message viewer,
/// and safe read/flag actions. Sending or deleting mail stays in Authenticated WebView.
Future<void> showCampusMailReadDialog(BuildContext context) {
  return showThudoDialog<void>(
    context: context,
    builder: (_) => const CampusMailReadDialog(),
  );
}

class CampusMailReadDialog extends ConsumerStatefulWidget {
  const CampusMailReadDialog({super.key});

  @override
  ConsumerState<CampusMailReadDialog> createState() =>
      _CampusMailReadDialogState();
}

class _CampusMailReadDialogState extends ConsumerState<CampusMailReadDialog> {
  final TextEditingController _mailSearchController = TextEditingController();
  bool _loadingFolders = true;
  String? _error;
  List<runtime_api.MailFolderDto> _folders = const [];
  int _selectedFid = 1;
  bool _loadingMessages = false;
  List<runtime_api.MailMessageSummaryDto> _messages = const [];
  runtime_api.MailMessageDetailDto? _detail;
  bool _loadingDetail = false;
  runtime_api.MailUserProfileResultDto? _profile;
  final Set<String> _mutatingMailIds = <String>{};
  String _mailSearchQuery = '';
  bool _unreadOnly = false;

  @override
  void initState() {
    super.initState();
    unawaited(_loadProfile());
    unawaited(_loadFolders());
  }

  @override
  void dispose() {
    _mailSearchController.dispose();
    super.dispose();
  }

  List<runtime_api.MailMessageSummaryDto> get _filteredMessages {
    final query = _mailSearchQuery.trim().toLowerCase();
    return _messages.where((msg) {
      if (_unreadOnly && !msg.unread) return false;
      if (query.isEmpty) return true;
      return msg.subject.toLowerCase().contains(query) ||
          msg.from.toLowerCase().contains(query) ||
          (msg.snippet ?? '').toLowerCase().contains(query);
    }).toList();
  }

  String _resolveMailBody(runtime_api.MailMessageDetailDto detail) {
    final text = (detail.textBody ?? '').trim();
    if (text.isNotEmpty) return text;
    final html = (detail.htmlBody ?? '').trim();
    if (html.isNotEmpty) {
      final cleaned = cleanHtmlToReadableText(html);
      if (cleaned.isNotEmpty) return cleaned;
    }
    return '(无正文内容)';
  }

  Future<P2ReadOnlyCampusRuntimeGateway?> _gateway() async {
    try {
      final gw = await ref.read(campusRuntimeProvider.future);
      return gw is P2ReadOnlyCampusRuntimeGateway
          ? gw as P2ReadOnlyCampusRuntimeGateway
          : null;
    } catch (_) {
      return null;
    }
  }

  Future<P3CampusRuntimeGateway?> _p3Gateway() async {
    try {
      final gw = await ref.read(campusRuntimeProvider.future);
      return gw is P3CampusRuntimeGateway ? gw as P3CampusRuntimeGateway : null;
    } catch (_) {
      return null;
    }
  }

  Future<void> _loadProfile() async {
    final p3 = await _p3Gateway();
    if (!mounted || p3 == null) return;
    try {
      final profile = await p3.loadMailUserProfile();
      if (!mounted) return;
      setState(() => _profile = profile);
    } catch (_) {
      // Profile summary is optional enhancement; ignore silently on failure.
    }
  }

  Future<void> _loadFolders() async {
    setState(() {
      _loadingFolders = true;
      _error = null;
    });
    final gw = await _gateway();
    if (!mounted) return;
    if (gw == null) {
      setState(() {
        _loadingFolders = false;
        _error = '当前运行时暂不支持只读邮箱，可直接点击右上角免登录网页邮箱';
      });
      return;
    }
    try {
      final res = await gw.loadMailFolders();
      if (!mounted) return;
      setState(() {
        _loadingFolders = false;
        _folders = res.folders;
        _error = res.error;
        if (_folders.isNotEmpty) {
          _selectedFid = _folders.first.id;
        }
      });
      if (res.error == null) {
        await _loadMessages(_selectedFid);
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loadingFolders = false;
        _error = '读取邮箱目录失败：$e';
      });
    }
  }

  Future<void> _loadMessages(int fid) async {
    setState(() {
      _selectedFid = fid;
      _loadingMessages = true;
      _detail = null;
      _error = null;
    });
    final gw = await _gateway();
    if (!mounted || gw == null) return;
    try {
      final res = await gw.loadMailMessages(fid: fid, limit: 30);
      if (!mounted) return;
      setState(() {
        _loadingMessages = false;
        _messages = res.messages;
        _error = res.error;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loadingMessages = false;
        _error = '读取邮件列表失败：$e';
      });
    }
  }

  Future<void> _openMessage(runtime_api.MailMessageSummaryDto msg) async {
    setState(() {
      _loadingDetail = true;
      _error = null;
    });
    final gw = await _gateway();
    if (!mounted || gw == null) return;
    try {
      final res = await gw.loadMailDetail(mid: msg.id);
      if (!mounted) return;
      setState(() {
        _loadingDetail = false;
        _detail = res.message;
        _error = res.error;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loadingDetail = false;
        _error = '读取邮件正文失败：$e';
      });
    }
  }

  runtime_api.MailMessageSummaryDto? _findSummaryById(String mid) {
    for (final msg in _messages) {
      if (msg.id == mid) return msg;
    }
    return null;
  }

  Future<void> _toggleMailRead(runtime_api.MailMessageSummaryDto msg) async {
    if (_mutatingMailIds.contains(msg.id)) return;
    final markAsRead = msg.unread;
    setState(() => _mutatingMailIds.add(msg.id));
    try {
      final p3 = await _p3Gateway();
      if (!mounted) return;
      if (p3 == null) {
        showThudoToast(context, '当前运行时暂不支持标记已读/未读', isError: true);
        return;
      }
      final res = await p3.markMailRead(mids: [msg.id], read: markAsRead);
      if (!mounted) return;
      final err = res.error?.trim();
      if (err != null && err.isNotEmpty) {
        showThudoToast(context, '操作失败：$err', isError: true);
        return;
      }
      setState(() {
        _messages = [
          for (final item in _messages)
            if (item.id == msg.id)
              runtime_api.MailMessageSummaryDto(
                id: item.id,
                folderId: item.folderId,
                subject: item.subject,
                from: item.from,
                to: item.to,
                receivedAt: item.receivedAt,
                sentAt: item.sentAt,
                sizeBytes: item.sizeBytes,
                unread: !markAsRead,
                flagged: item.flagged,
                hasAttachments: item.hasAttachments,
                snippet: item.snippet,
              )
            else
              item,
        ];
        _folders = [
          for (final folder in _folders)
            if (folder.id == msg.folderId)
              runtime_api.MailFolderDto(
                id: folder.id,
                name: folder.name,
                parentId: folder.parentId,
                messageCount: folder.messageCount,
                unreadCount: markAsRead
                    ? (folder.unreadCount > BigInt.zero
                        ? folder.unreadCount - BigInt.one
                        : BigInt.zero)
                    : folder.unreadCount + BigInt.one,
                sizeBytes: folder.sizeBytes,
              )
            else
              folder,
        ];
      });
      showThudoToast(context, markAsRead ? '已标为已读' : '已标为未读');
    } catch (e) {
      if (!mounted) return;
      showThudoToast(context, '标记失败：$e', isError: true);
    } finally {
      if (mounted) {
        setState(() => _mutatingMailIds.remove(msg.id));
      }
    }
  }

  Future<void> _toggleMailFlagged(runtime_api.MailMessageSummaryDto msg) async {
    if (_mutatingMailIds.contains(msg.id)) return;
    final nextFlagged = !msg.flagged;
    setState(() => _mutatingMailIds.add(msg.id));
    try {
      final p3 = await _p3Gateway();
      if (!mounted) return;
      if (p3 == null) {
        showThudoToast(context, '当前运行时暂不支持标星操作', isError: true);
        return;
      }
      final res = await p3.markMailFlagged(
        mids: [msg.id],
        flagged: nextFlagged,
      );
      if (!mounted) return;
      final err = res.error?.trim();
      if (err != null && err.isNotEmpty) {
        showThudoToast(context, '标星操作失败：$err', isError: true);
        return;
      }
      setState(() {
        _messages = [
          for (final item in _messages)
            if (item.id == msg.id)
              runtime_api.MailMessageSummaryDto(
                id: item.id,
                folderId: item.folderId,
                subject: item.subject,
                from: item.from,
                to: item.to,
                receivedAt: item.receivedAt,
                sentAt: item.sentAt,
                sizeBytes: item.sizeBytes,
                unread: item.unread,
                flagged: nextFlagged,
                hasAttachments: item.hasAttachments,
                snippet: item.snippet,
              )
            else
              item,
        ];
      });
      showThudoToast(context, nextFlagged ? '已添加标星' : '已取消标星');
    } catch (e) {
      if (!mounted) return;
      showThudoToast(context, '标星操作失败：$e', isError: true);
    } finally {
      if (mounted) {
        setState(() => _mutatingMailIds.remove(msg.id));
      }
    }
  }

  Widget? _buildProfileSummaryBar(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final displayName = _profile?.displayName?.trim() ?? '';
    final email = _profile?.email?.trim() ?? '';
    final hasIdentity = displayName.isNotEmpty || email.isNotEmpty;
    if (!hasIdentity && _folders.isEmpty) return null;

    var totalMessages = BigInt.zero;
    var totalUnread = BigInt.zero;
    var totalSize = BigInt.zero;
    for (final folder in _folders) {
      totalMessages += folder.messageCount;
      totalUnread += folder.unreadCount;
      totalSize += folder.sizeBytes;
    }
    final identityText = displayName.isNotEmpty && email.isNotEmpty
        ? '$displayName <$email>'
        : (displayName.isNotEmpty ? displayName : email);
    final quotaParts = [
      if (_folders.isNotEmpty) '共 $totalMessages 封',
      if (_folders.isNotEmpty) '未读 $totalUnread 封',
      if (totalSize > BigInt.zero) '已用 ${_formatBytes(totalSize)}',
    ];

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: ThudoSurface(
        tone: ThudoSurfaceTone.subtle,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        child: Wrap(
          spacing: 12,
          runSpacing: 4,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            if (identityText.isNotEmpty)
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.account_circle_outlined,
                    size: 16,
                    color: scheme.primary,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    identityText,
                    style: theme.textTheme.bodySmall?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            if (quotaParts.isNotEmpty)
              Text(
                quotaParts.join(' · '),
                style: theme.textTheme.bodySmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final profileSummary = _buildProfileSummaryBar(context);
    final detailSummary =
        _detail != null ? _findSummaryById(_detail!.id) : null;
    final filteredMessages = _filteredMessages;

    return ThudoDialog(
      constraints: const BoxConstraints(minWidth: 320, maxWidth: 740),
      title: Row(
        children: [
          const Expanded(child: Text('清华邮箱（只读收件箱）')),
          ThudoButton(
            variant: FButtonVariant.secondary,
            size: FButtonSizeVariant.sm,
            onPress: () => openAuthenticatedWebView(
              context,
              title: '清华邮箱',
              url: CampusWebViewRegistry.campusMailboxUrl,
              subtitle: '安全免登录页（写信 / 删除 / 完整管理）',
            ),
            prefix: const Icon(Icons.open_in_browser_outlined, size: 16),
            child: const Text('网页写信/管理'),
          ),
        ],
      ),
      body: SizedBox(
        width: 680,
        height: 480,
        child: _loadingFolders
            ? const Center(child: ThudoActivityIndicator(size: 24))
            : _error != null
            ? Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    ThudoAlertBanner(
                      destructive: true,
                      icon: const Icon(Icons.error_outline_rounded, size: 18),
                      title: const Text('邮箱读取失败'),
                      subtitle: Text(_error!),
                    ),
                    const SizedBox(height: 12),
                    ThudoButton(
                      variant: FButtonVariant.secondary,
                      size: FButtonSizeVariant.sm,
                      onPress: () => unawaited(
                        _folders.isEmpty
                            ? _loadFolders()
                            : _loadMessages(_selectedFid),
                      ),
                      prefix: const Icon(Icons.refresh_rounded, size: 16),
                      child: const Text('重试'),
                    ),
                  ],
                ),
              )
            : Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  ?profileSummary,
                  if (_folders.isNotEmpty)
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: [
                          for (final folder in _folders)
                            Padding(
                              padding: const EdgeInsets.only(right: 8),
                              child: ThudoFilterPill(
                                label: folder.unreadCount > BigInt.zero
                                    ? '${folder.name} (${folder.unreadCount})'
                                    : folder.name,
                                selected: _selectedFid == folder.id,
                                onPressed: () =>
                                    unawaited(_loadMessages(folder.id)),
                              ),
                            ),
                        ],
                      ),
                    ),
                  if (_detail == null) ...[
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: ThudoTextField(
                            controller: _mailSearchController,
                            hint: '搜索邮件主题、发件人…',
                            prefixIcon: const Icon(
                              Icons.search_rounded,
                              size: 18,
                            ),
                            onChanged: (value) =>
                                setState(() => _mailSearchQuery = value),
                          ),
                        ),
                        const SizedBox(width: 8),
                        ThudoFilterPill(
                          label: '全部',
                          selected: !_unreadOnly,
                          onPressed: () => setState(() => _unreadOnly = false),
                        ),
                        const SizedBox(width: 6),
                        ThudoFilterPill(
                          label: '未读',
                          selected: _unreadOnly,
                          onPressed: () => setState(() => _unreadOnly = true),
                        ),
                      ],
                    ),
                  ],
                  const SizedBox(height: 10),
                  Expanded(
                    child: _loadingMessages || _loadingDetail
                        ? const Center(child: ThudoActivityIndicator(size: 24))
                        : _detail != null
                        ? Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Wrap(
                                spacing: 8,
                                runSpacing: 4,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                children: [
                                  ThudoButton(
                                    variant: FButtonVariant.ghost,
                                    size: FButtonSizeVariant.sm,
                                    onPress: () =>
                                        setState(() => _detail = null),
                                    prefix: const Icon(
                                      Icons.arrow_back,
                                      size: 16,
                                    ),
                                    child: const Text('返回邮件列表'),
                                  ),
                                  if (detailSummary != null) ...[
                                    ThudoButton(
                                      variant: FButtonVariant.ghost,
                                      size: FButtonSizeVariant.sm,
                                      onPress: _mutatingMailIds.contains(
                                              detailSummary.id,
                                            )
                                          ? null
                                          : () => unawaited(
                                              _toggleMailRead(detailSummary),
                                            ),
                                      prefix: Icon(
                                        detailSummary.unread
                                            ? Icons.mark_email_read_outlined
                                            : Icons.mark_email_unread_outlined,
                                        size: 16,
                                      ),
                                      child: Text(
                                        detailSummary.unread
                                            ? '标为已读'
                                            : '标为未读',
                                      ),
                                    ),
                                    ThudoButton(
                                      variant: FButtonVariant.ghost,
                                      size: FButtonSizeVariant.sm,
                                      onPress: _mutatingMailIds.contains(
                                              detailSummary.id,
                                            )
                                          ? null
                                          : () => unawaited(
                                              _toggleMailFlagged(detailSummary),
                                            ),
                                      prefix: Icon(
                                        detailSummary.flagged
                                            ? Icons.star_rounded
                                            : Icons.star_border_rounded,
                                        size: 16,
                                        color: detailSummary.flagged
                                            ? Colors.amber.shade700
                                            : null,
                                      ),
                                      child: Text(
                                        detailSummary.flagged
                                            ? '取消标星'
                                            : '标星',
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                              Text(
                                _detail!.subject,
                                style: theme.textTheme.titleMedium,
                              ),
                              const SizedBox(height: 4),
                              Text(
                                '发件人：${_detail!.from} · ${_detail!.receivedAt ?? ''}',
                                style: theme.textTheme.bodySmall,
                              ),
                              if (_detail!.attachments.isNotEmpty) ...[
                                const SizedBox(height: 10),
                                ThudoSurface(
                                  tone: ThudoSurfaceTone.subtle,
                                  padding: const EdgeInsets.all(10),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        children: [
                                          Icon(
                                            Icons.attach_file_rounded,
                                            size: 16,
                                            color: scheme.primary,
                                          ),
                                          const SizedBox(width: 6),
                                          Text(
                                            '附件（${_detail!.attachments.length}）',
                                            style: theme.textTheme.labelMedium
                                                ?.copyWith(
                                                  fontWeight: FontWeight.w600,
                                                ),
                                          ),
                                          const Spacer(),
                                          Text(
                                            '如需下载请点击右上角网页邮箱',
                                            style: theme.textTheme.labelSmall
                                                ?.copyWith(
                                                  color:
                                                      scheme.onSurfaceVariant,
                                                ),
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 6),
                                      Wrap(
                                        spacing: 8,
                                        runSpacing: 6,
                                        children: [
                                          for (final att
                                              in _detail!.attachments)
                                            Container(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                    horizontal: 10,
                                                    vertical: 5,
                                                  ),
                                              decoration: BoxDecoration(
                                                color: scheme.surface,
                                                borderRadius:
                                                    BorderRadius.circular(8),
                                                border: Border.all(
                                                  color: scheme.outlineVariant,
                                                ),
                                              ),
                                              child: Row(
                                                mainAxisSize: MainAxisSize.min,
                                                children: [
                                                  Icon(
                                                    _cloudFileIcon(
                                                      att.filename,
                                                    ),
                                                    size: 15,
                                                    color: scheme.primary,
                                                  ),
                                                  const SizedBox(width: 6),
                                                  ConstrainedBox(
                                                    constraints:
                                                        const BoxConstraints(
                                                          maxWidth: 220,
                                                        ),
                                                    child: Text(
                                                      att.filename.isEmpty
                                                          ? '未命名附件'
                                                          : att.filename,
                                                      overflow:
                                                          TextOverflow.ellipsis,
                                                      style: theme
                                                          .textTheme
                                                          .bodySmall
                                                          ?.copyWith(
                                                            fontWeight:
                                                                FontWeight.w500,
                                                          ),
                                                    ),
                                                  ),
                                                  const SizedBox(width: 6),
                                                  Text(
                                                    '${_formatBytes(att.sizeBytes)} · ${att.inline ? '内嵌' : '可网页下载'}',
                                                    style: theme
                                                        .textTheme
                                                        .labelSmall
                                                        ?.copyWith(
                                                          color: scheme
                                                              .onSurfaceVariant,
                                                        ),
                                                  ),
                                                ],
                                              ),
                                            ),
                                        ],
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                              const SizedBox(height: 12),
                              Expanded(
                                child: SingleChildScrollView(
                                  child: SelectableText(
                                    _resolveMailBody(_detail!),
                                  ),
                                ),
                              ),
                            ],
                          )
                        : filteredMessages.isEmpty
                        ? Center(
                            child: Text(
                              _messages.isEmpty
                                  ? '该文件夹暂无邮件'
                                  : '没有符合筛选条件的邮件',
                            ),
                          )
                        : ListView.separated(
                            itemCount: filteredMessages.length,
                            separatorBuilder: (_, _) =>
                                const ThudoDivider(),
                            itemBuilder: (context, i) {
                              final msg = filteredMessages[i];
                              final mutating = _mutatingMailIds.contains(
                                msg.id,
                              );
                              return ThudoTile(
                                prefix: Icon(
                                  msg.unread
                                      ? Icons.mark_email_unread_outlined
                                      : Icons.drafts_outlined,
                                ),
                                title: Text(
                                  msg.subject.isEmpty ? '(无主题)' : msg.subject,
                                  style: msg.unread
                                      ? const TextStyle(
                                          fontWeight: FontWeight.w600,
                                        )
                                      : null,
                                ),
                                subtitle: Text(
                                  '${msg.from} · ${msg.receivedAt ?? ''}',
                                ),
                                suffix: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    if (msg.hasAttachments)
                                      const Padding(
                                        padding: EdgeInsets.only(right: 4),
                                        child: Icon(
                                          Icons.attach_file,
                                          size: 16,
                                        ),
                                      ),
                                    ThudoIconButton(
                                      tooltip: msg.unread ? '标为已读' : '标为未读',
                                      onPressed: mutating
                                          ? null
                                          : () => unawaited(
                                              _toggleMailRead(msg),
                                            ),
                                      icon: Icon(
                                        msg.unread
                                            ? Icons.mark_email_read_outlined
                                            : Icons.mark_email_unread_outlined,
                                        size: 18,
                                      ),
                                    ),
                                    ThudoIconButton(
                                      tooltip: msg.flagged ? '取消标星' : '标星',
                                      onPressed: mutating
                                          ? null
                                          : () => unawaited(
                                              _toggleMailFlagged(msg),
                                            ),
                                      icon: Icon(
                                        msg.flagged
                                            ? Icons.star_rounded
                                            : Icons.star_border_rounded,
                                        size: 18,
                                        color: msg.flagged
                                            ? Colors.amber.shade700
                                            : null,
                                      ),
                                    ),
                                  ],
                                ),
                                onTap: () => unawaited(_openMessage(msg)),
                              );
                            },
                          ),
                  ),
                ],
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
