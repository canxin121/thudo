import 'dart:async';
import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';
import 'package:thudo/core/core.dart' hide ThudoSurface, ThudoSurfaceTone;
import '../../data/campus_runtime.dart';
import '../../src/rust/api/runtime.dart' as runtime_api;
import 'package:thukit/extra_services.dart' as extra_sdk;

import '../../state/campus_auth_controller.dart';
import '../../state/thukit_client_provider.dart';
import '../learn_files/learn_course_files_dialog.dart'
    show openSavedLearnFileOnDesktop;
import '../overview/widgets/overview_components.dart'
    show ThudoSurface, ThudoSurfaceTone;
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

Color _cloudFileAccentColor(
  BuildContext context,
  String fileName, {
  bool isDir = false,
}) {
  final scheme = Theme.of(context).colorScheme;
  final tokens = ThudoThemeExtension.of(context);
  if (isDir) return tokens.warning;
  final lower = fileName.trim().toLowerCase();
  final dotIdx = lower.lastIndexOf('.');
  if (dotIdx < 0 || dotIdx == lower.length - 1) {
    return scheme.onSurfaceVariant;
  }
  final ext = lower.substring(dotIdx + 1);
  return switch (ext) {
    'pdf' => tokens.danger,
    'doc' || 'docx' || 'rtf' || 'odt' || 'txt' || 'md' => tokens.info,
    'xls' || 'xlsx' || 'csv' || 'ods' || 'tsv' => tokens.success,
    'ppt' || 'pptx' || 'key' || 'odp' => tokens.warning,
    'png' ||
    'jpg' ||
    'jpeg' ||
    'gif' ||
    'webp' ||
    'svg' ||
    'bmp' ||
    'heic' ||
    'ico' => scheme.tertiary,
    'zip' || 'rar' || '7z' || 'tar' || 'gz' || 'bz2' || 'xz' || 'tgz' =>
      scheme.secondary,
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
    'sql' => scheme.primary,
    _ => scheme.onSurfaceVariant,
  };
}

Widget _buildIconBadge(
  BuildContext context, {
  required IconData icon,
  required Color accentColor,
  double size = 38,
  double iconSize = 19,
  double radius = 10,
}) {
  final isDark = Theme.of(context).brightness == Brightness.dark;
  return Container(
    width: size,
    height: size,
    decoration: BoxDecoration(
      color: accentColor.withValues(alpha: isDark ? 0.22 : 0.12),
      borderRadius: BorderRadius.circular(radius),
      border: Border.all(
        color: accentColor.withValues(alpha: isDark ? 0.34 : 0.22),
        width: 0.75,
      ),
    ),
    alignment: Alignment.center,
    child: Icon(icon, size: iconSize, color: accentColor),
  );
}

String _extractSenderDisplayName(String rawFrom) {
  final trimmed = rawFrom.trim();
  if (trimmed.isEmpty) return '未知发件人';
  final angleIdx = trimmed.indexOf('<');
  if (angleIdx > 0) {
    final name = trimmed
        .substring(0, angleIdx)
        .trim()
        .replaceAll(RegExp('^["\']+|["\']+\$'), '')
        .trim();
    if (name.isNotEmpty) return name;
  }
  final atIdx = trimmed.indexOf('@');
  if (atIdx > 0 && !trimmed.contains(' ')) {
    return trimmed.substring(0, atIdx).replaceAll(RegExp(r'^<'), '');
  }
  return trimmed;
}

String _senderInitial(String rawFrom) {
  final name = _extractSenderDisplayName(rawFrom).trim();
  if (name.isEmpty) return '邮';
  final firstRune = name.runes.first;
  return String.fromCharCode(firstRune).toUpperCase();
}

Color _senderAvatarColor(BuildContext context, String rawFrom) {
  final scheme = Theme.of(context).colorScheme;
  final tokens = ThudoThemeExtension.of(context);
  final palette = <Color>[
    scheme.primary,
    tokens.info,
    tokens.success,
    tokens.warning,
    scheme.tertiary,
    scheme.secondary,
  ];
  final key = rawFrom.trim().toLowerCase();
  var hash = 0;
  for (final code in key.codeUnits) {
    hash = (hash * 31 + code) & 0x7fffffff;
  }
  return palette[hash % palette.length];
}

Widget _buildSenderMonogramAvatar(
  BuildContext context, {
  required String from,
  double size = 38,
}) {
  final theme = Theme.of(context);
  final isDark = theme.brightness == Brightness.dark;
  final color = _senderAvatarColor(context, from);
  final initial = _senderInitial(from);
  return Container(
    width: size,
    height: size,
    decoration: BoxDecoration(
      color: color.withValues(alpha: isDark ? 0.24 : 0.14),
      shape: BoxShape.circle,
      border: Border.all(
        color: color.withValues(alpha: isDark ? 0.40 : 0.24),
        width: 0.75,
      ),
    ),
    alignment: Alignment.center,
    child: Text(
      initial,
      maxLines: 1,
      style: theme.textTheme.titleSmall?.copyWith(
        color: color,
        fontSize: size * 0.42,
        fontWeight: FontWeight.w700,
        height: 1.0,
      ),
    ),
  );
}

({String topLabel, String dayText, String? bottomLabel})? _parseDateForBadge(
  String rawDate,
) {
  final text = rawDate.trim();
  if (text.isEmpty) return null;

  final timeMatch = RegExp(r'(\d{1,2}:\d{2})').firstMatch(text);
  final timeLabel = timeMatch?.group(1);

  final fullMatch = RegExp(
    r'(\d{4})[-/.年](\d{1,2})[-/.月](\d{1,2})',
  ).firstMatch(text);
  if (fullMatch != null) {
    final year = fullMatch.group(1)!;
    final month = int.tryParse(fullMatch.group(2)!);
    final day = int.tryParse(fullMatch.group(3)!);
    if (month != null && day != null && month >= 1 && month <= 12) {
      return (
        topLabel: '$month月',
        dayText: day.toString().padLeft(2, '0'),
        bottomLabel: timeLabel ?? year,
      );
    }
  }

  final shortMatch = RegExp(r'(\d{1,2})[-/.月](\d{1,2})').firstMatch(text);
  if (shortMatch != null) {
    final month = int.tryParse(shortMatch.group(1)!);
    final day = int.tryParse(shortMatch.group(2)!);
    if (month != null && day != null && month >= 1 && month <= 12) {
      return (
        topLabel: '$month月',
        dayText: day.toString().padLeft(2, '0'),
        bottomLabel: timeLabel,
      );
    }
  }
  return null;
}

TextStyle? _tabularStyle(
  TextStyle? base, {
  Color? color,
  FontWeight? fontWeight,
}) {
  return (base ?? const TextStyle()).copyWith(
    color: color,
    fontWeight: fontWeight,
    fontFeatures: const [FontFeature.tabularFigures()],
  );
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
  final lower = rawPermission.trim().toLowerCase();
  final isReadWrite = lower == 'rw';
  final isReadOnly = lower == 'r';
  return ThudoStatusPill(
    icon: isReadWrite
        ? Icons.edit_outlined
        : isReadOnly
        ? Icons.visibility_outlined
        : Icons.vpn_key_outlined,
    label: _cloudPermissionLabel(rawPermission),
    tone: isReadWrite ? ThudoStatusTone.primary : ThudoStatusTone.neutral,
    compact: true,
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
                separatorBuilder: (_, _) => const SizedBox(height: 8),
                itemBuilder: (context, index) {
                  final link = _links[index];
                  final tokens = ThudoThemeExtension.of(context);
                  final name = (link.objName ?? '').trim().isNotEmpty
                      ? link.objName!.trim()
                      : link.path;
                  final accentColor = link.isExpired
                      ? tokens.danger
                      : _cloudFileAccentColor(
                          context,
                          name,
                          isDir: link.isDir,
                        );
                  final repoName = (link.repoName ?? '').trim();
                  final expireDate = (link.expireDate ?? '').trim();
                  return ThudoSurface(
                    tone: ThudoSurfaceTone.subtle,
                    radius: 12,
                    leadingAccentColor: accentColor,
                    padding: const EdgeInsets.fromLTRB(14, 10, 10, 10),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        _buildIconBadge(
                          context,
                          icon: link.isDir
                              ? Icons.folder_shared_outlined
                              : _cloudFileIcon(name),
                          accentColor: accentColor,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.titleSmall?.copyWith(
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              if (link.path.trim().isNotEmpty) ...[
                                const SizedBox(height: 2),
                                Text(
                                  link.path,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: scheme.onSurfaceVariant,
                                  ),
                                ),
                              ],
                              const SizedBox(height: 6),
                              Wrap(
                                spacing: 6,
                                runSpacing: 4,
                                children: [
                                  if (link.isExpired)
                                    const ThudoStatusPill(
                                      icon: Icons.event_busy_outlined,
                                      label: '已过期',
                                      tone: ThudoStatusTone.danger,
                                      compact: true,
                                    )
                                  else if (expireDate.isNotEmpty)
                                    ThudoStatusPill(
                                      icon: Icons.schedule_rounded,
                                      label: '有效期至 $expireDate',
                                      tone: ThudoStatusTone.success,
                                      compact: true,
                                    )
                                  else
                                    const ThudoStatusPill(
                                      icon: Icons.all_inclusive_rounded,
                                      label: '长期有效',
                                      tone: ThudoStatusTone.info,
                                      compact: true,
                                    ),
                                  if (repoName.isNotEmpty)
                                    ThudoStatusPill(
                                      icon: Icons.cloud_outlined,
                                      label: repoName,
                                      tone: ThudoStatusTone.neutral,
                                      compact: true,
                                    ),
                                  ThudoStatusPill(
                                    icon: Icons.visibility_outlined,
                                    label: '浏览 ${link.viewCnt} 次',
                                    tone: ThudoStatusTone.neutral,
                                    compact: true,
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        ThudoButton(
                          variant: FButtonVariant.ghost,
                          size: FButtonSizeVariant.sm,
                          onPress: link.link.trim().isEmpty
                              ? null
                              : () => unawaited(_copyLink(link.link)),
                          prefix: const Icon(Icons.copy_rounded, size: 16),
                          child: const Text('复制链接'),
                        ),
                      ],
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
    final tokens = ThudoThemeExtension.of(context);
    return ThudoSurface(
      leadingAccentColor: _searchActive ? tokens.info : scheme.primary,
      padding: const EdgeInsets.fromLTRB(18, 16, 16, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            alignment: WrapAlignment.spaceBetween,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _buildIconBadge(
                    context,
                    icon: _searchActive
                        ? Icons.manage_search_rounded
                        : Icons.folder_shared_outlined,
                    accentColor: _searchActive ? tokens.info : scheme.primary,
                    size: 34,
                    iconSize: 18,
                    radius: 9,
                  ),
                  const SizedBox(width: 10),
                  Flexible(
                    child: Text(
                      _searchActive
                          ? '云盘搜索结果（共 $_searchTotal 条）'
                          : _selectedRepo == null
                          ? '我的资料库'
                          : '${_selectedRepo!.name} · $_currentPath',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  if (!_searchActive && _selectedRepo != null)
                    ThudoButton(
                      key: const ValueKey('cloud-upload-file-button'),
                      variant: FButtonVariant.secondary,
                      size: FButtonSizeVariant.sm,
                      onPress:
                          _uploading ||
                              _selectedRepo!.permission.trim().toLowerCase() ==
                                  'r'
                          ? null
                          : () => unawaited(_uploadFile()),
                      prefix: _uploading
                          ? const ThudoActivityIndicator(
                              size: 14,
                              label: '正在上传',
                            )
                          : const Icon(Icons.upload_file_outlined, size: 16),
                      child: Text(_uploading ? '上传中…' : '上传文件'),
                    ),
                  ThudoButton(
                    key: const ValueKey<String>('cloud-sync-button'),
                    variant: FButtonVariant.outline,
                    size: FButtonSizeVariant.sm,
                    onPress: () => unawaited(showCloudSyncDialog(context, ref)),
                    prefix: const Icon(Icons.cloud_sync_outlined, size: 16),
                    child: const Text('云盘同步'),
                  ),
                  ThudoButton(
                    variant: FButtonVariant.outline,
                    size: FButtonSizeVariant.sm,
                    onPress: () =>
                        unawaited(showCloudShareLinksDialog(context)),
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
                              unawaited(
                                _openDir(_selectedRepo!, _currentPath),
                              );
                            } else {
                              unawaited(_loadLibraries());
                            }
                          },
                    icon: const Icon(Icons.refresh_rounded, size: 20),
                  ),
                ],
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
            ThudoSurface(
              tone: ThudoSurfaceTone.subtle,
              radius: 10,
              leadingAccentColor: tokens.success,
              padding: const EdgeInsets.fromLTRB(14, 8, 8, 8),
              child: Row(
                children: [
                  Icon(
                    Icons.check_circle_outline_rounded,
                    size: 16,
                    color: tokens.success,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      _lastDownloadNotice!,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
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
                  for (var i = 0; i < _searchHits.length; i++) ...[
                    if (i > 0) const SizedBox(height: 8),
                    Builder(
                      builder: (context) {
                        final hit = _searchHits[i];
                        final accent = _cloudFileAccentColor(
                          context,
                          hit.name,
                          isDir: hit.isDir,
                        );
                        final repoName = (hit.repoName ?? '').trim();
                        return ThudoSurface(
                          tone: ThudoSurfaceTone.subtle,
                          radius: 12,
                          leadingAccentColor: accent,
                          padding: const EdgeInsets.fromLTRB(14, 10, 8, 10),
                          child: Row(
                            children: [
                              _buildIconBadge(
                                context,
                                icon: _cloudFileIcon(
                                  hit.name,
                                  isDir: hit.isDir,
                                ),
                                accentColor: accent,
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(
                                      hit.name,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: theme.textTheme.titleSmall
                                          ?.copyWith(
                                            fontWeight: FontWeight.w600,
                                          ),
                                    ),
                                    if (hit.fullpath.trim().isNotEmpty) ...[
                                      const SizedBox(height: 2),
                                      Text(
                                        hit.fullpath,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: theme.textTheme.bodySmall
                                            ?.copyWith(
                                              color: scheme.onSurfaceVariant,
                                            ),
                                      ),
                                    ],
                                    const SizedBox(height: 5),
                                    Wrap(
                                      spacing: 6,
                                      runSpacing: 4,
                                      children: [
                                        if (repoName.isNotEmpty)
                                          ThudoStatusPill(
                                            icon: Icons.cloud_outlined,
                                            label: repoName,
                                            tone: ThudoStatusTone.info,
                                            compact: true,
                                          ),
                                        if (hit.size != null)
                                          ThudoStatusPill(
                                            icon: Icons.data_usage_rounded,
                                            label: _formatBytes(hit.size!),
                                            tone: ThudoStatusTone.neutral,
                                            compact: true,
                                          ),
                                        if (hit.isDir)
                                          const ThudoStatusPill(
                                            icon: Icons.folder_outlined,
                                            label: '文件夹',
                                            tone: ThudoStatusTone.warning,
                                            compact: true,
                                          ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                              if (!hit.isDir) ...[
                                const SizedBox(width: 6),
                                _buildDownloadButton(
                                  repoId: hit.repoId,
                                  path: hit.fullpath,
                                  fileName: hit.name,
                                ),
                              ],
                            ],
                          ),
                        );
                      },
                    ),
                  ],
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
                  for (var i = 0; i < _libraries.length; i++) ...[
                    if (i > 0) const SizedBox(height: 8),
                    Builder(
                      builder: (context) {
                        final repo = _libraries[i];
                        final isReadWrite =
                            repo.permission.trim().toLowerCase() == 'rw';
                        final accent = repo.encrypted
                            ? tokens.warning
                            : isReadWrite
                            ? scheme.primary
                            : tokens.info;
                        final ownerLabel = (repo.ownerName ?? '').isNotEmpty
                            ? repo.ownerName!
                            : repo.owner;
                        return ThudoSurface(
                          tone: ThudoSurfaceTone.subtle,
                          radius: 12,
                          leadingAccentColor: accent,
                          padding: const EdgeInsets.fromLTRB(14, 10, 10, 10),
                          onTap: () => unawaited(_openDir(repo, '/')),
                          child: Row(
                            children: [
                              _buildIconBadge(
                                context,
                                icon: repo.encrypted
                                    ? Icons.lock_outline
                                    : Icons.cloud_outlined,
                                accentColor: accent,
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(
                                      repo.name,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: theme.textTheme.titleSmall
                                          ?.copyWith(
                                            fontWeight: FontWeight.w600,
                                          ),
                                    ),
                                    const SizedBox(height: 5),
                                    Wrap(
                                      spacing: 6,
                                      runSpacing: 4,
                                      crossAxisAlignment:
                                          WrapCrossAlignment.center,
                                      children: [
                                        _buildCloudPermissionBadge(
                                          context,
                                          repo.permission,
                                        ),
                                        if (repo.encrypted)
                                          const ThudoStatusPill(
                                            icon: Icons.shield_outlined,
                                            label: '已加密',
                                            tone: ThudoStatusTone.warning,
                                            compact: true,
                                          ),
                                        if (ownerLabel.trim().isNotEmpty)
                                          Text(
                                            ownerLabel,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: theme.textTheme.bodySmall
                                                ?.copyWith(
                                                  color:
                                                      scheme.onSurfaceVariant,
                                                ),
                                          ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 6),
                              Icon(
                                Icons.chevron_right,
                                size: 18,
                                color: scheme.onSurfaceVariant,
                              ),
                            ],
                          ),
                        );
                      },
                    ),
                  ],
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
                  for (var i = 0; i < _entries.length; i++) ...[
                    if (i > 0) const SizedBox(height: 8),
                    Builder(
                      builder: (context) {
                        final entry = _entries[i];
                        final isDir = entry.entryType == 'dir';
                        final accent = _cloudFileAccentColor(
                          context,
                          entry.name,
                          isDir: isDir,
                        );
                        final modifierName = (entry.modifierName ?? '').trim();
                        return ThudoSurface(
                          tone: ThudoSurfaceTone.subtle,
                          radius: 12,
                          leadingAccentColor: accent,
                          padding: const EdgeInsets.fromLTRB(14, 10, 8, 10),
                          onTap: isDir
                              ? () {
                                  final next = _currentPath == '/'
                                      ? '/${entry.name}'
                                      : '$_currentPath/${entry.name}';
                                  unawaited(_openDir(_selectedRepo!, next));
                                }
                              : null,
                          child: Row(
                            children: [
                              _buildIconBadge(
                                context,
                                icon: _cloudFileIcon(entry.name, isDir: isDir),
                                accentColor: accent,
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(
                                      entry.name,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: theme.textTheme.titleSmall
                                          ?.copyWith(
                                            fontWeight: FontWeight.w600,
                                          ),
                                    ),
                                    if (isDir ||
                                        entry.size != null ||
                                        modifierName.isNotEmpty) ...[
                                      const SizedBox(height: 5),
                                      Wrap(
                                        spacing: 6,
                                        runSpacing: 4,
                                        crossAxisAlignment:
                                            WrapCrossAlignment.center,
                                        children: [
                                          if (isDir)
                                            const ThudoStatusPill(
                                              icon: Icons.folder_outlined,
                                              label: '文件夹',
                                              tone: ThudoStatusTone.warning,
                                              compact: true,
                                            ),
                                          if (entry.size != null)
                                            ThudoStatusPill(
                                              icon: Icons.data_usage_rounded,
                                              label: _formatBytes(entry.size!),
                                              tone: ThudoStatusTone.neutral,
                                              compact: true,
                                            ),
                                          if (modifierName.isNotEmpty)
                                            Text(
                                              modifierName,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: theme.textTheme.bodySmall
                                                  ?.copyWith(
                                                    color:
                                                        scheme.onSurfaceVariant,
                                                  ),
                                            ),
                                        ],
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                              const SizedBox(width: 6),
                              if (isDir)
                                Icon(
                                  Icons.chevron_right,
                                  size: 18,
                                  color: scheme.onSurfaceVariant,
                                )
                              else
                                _buildDownloadButton(
                                  repoId: _selectedRepo!.id,
                                  path: _currentPath == '/'
                                      ? '/${entry.name}'
                                      : '$_currentPath/${entry.name}',
                                  fileName: entry.name,
                                ),
                            ],
                          ),
                        );
                      },
                    ),
                  ],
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

  ({Color accent, ThudoStatusTone scopeTone}) _resolveJobStyle(
    BuildContext context,
    runtime_api.CareerJobDto job,
  ) {
    final scheme = Theme.of(context).colorScheme;
    final tokens = ThudoThemeExtension.of(context);
    final scope = (job.scope ?? '').trim();
    if (scope.contains('实习')) {
      return (accent: tokens.info, scopeTone: ThudoStatusTone.info);
    }
    if (scope.contains('校招') || scope.contains('全职') || scope.contains('应届')) {
      return (accent: scheme.primary, scopeTone: ThudoStatusTone.primary);
    }
    if (scope.contains('科研') || scope.contains('博士') || scope.contains('教职')) {
      return (accent: tokens.success, scopeTone: ThudoStatusTone.success);
    }
    return (accent: scheme.primary, scopeTone: ThudoStatusTone.primary);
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
          final style = _resolveJobStyle(dialogContext, job);
          final parsedDate = _parseDateForBadge(job.publishDate);
          return ThudoDialog(
            constraints: const BoxConstraints(minWidth: 320, maxWidth: 540),
            title: Text(job.title),
            body: SizedBox(
              width: 480,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  ThudoSurface(
                    tone: ThudoSurfaceTone.subtle,
                    radius: 12,
                    leadingAccentColor: style.accent,
                    padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (parsedDate != null)
                          ThudoTearOffDateBadge(
                            topLabel: parsedDate.topLabel,
                            dayText: parsedDate.dayText,
                            bottomLabel: parsedDate.bottomLabel,
                            accentColor: style.accent,
                            width: 48,
                            compact: true,
                          )
                        else
                          _buildIconBadge(
                            dialogContext,
                            icon: Icons.work_outline_rounded,
                            accentColor: style.accent,
                          ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              if ((job.employer ?? '').trim().isNotEmpty)
                                ThudoStatusPill(
                                  icon: Icons.business_outlined,
                                  label: job.employer!.trim(),
                                  tone: ThudoStatusTone.neutral,
                                ),
                              if ((job.scope ?? '').trim().isNotEmpty)
                                ThudoStatusPill(
                                  icon: Icons.badge_outlined,
                                  label: job.scope!.trim(),
                                  tone: style.scopeTone,
                                ),
                              if (job.publishDate.trim().isNotEmpty)
                                ThudoStatusPill(
                                  icon: Icons.calendar_today_outlined,
                                  label: '发布：${job.publishDate.trim()}',
                                  tone: ThudoStatusTone.info,
                                ),
                            ],
                          ),
                        ),
                      ],
                    ),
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
      if (gw is FrbCampusRuntimeGateway) {
        final client = await ref.read(thuKitClientProvider.future);
        final extra_sdk.CareerClient career = client.career;
        final rawJobs = await career.jobPosts(
          keyword: _activeKeyword.isEmpty ? null : _activeKeyword,
          page: page,
        );
        res = runtime_api.CareerJobsResultDto(
          page: page,
          jobs: rawJobs
              .map(
                (m) => runtime_api.CareerJobDto(
                  id: (m['id'] ?? '').toString(),
                  title: (m['title'] ?? '').toString(),
                  employer: _p2OptStr(m['employer'] ?? m['company']),
                  publishDate: (m['publish_date'] ?? m['publishDate'] ?? '').toString(),
                  scope: _p2OptStr(m['scope'] ?? m['location']),
                  detailUrl: (m['detail_url'] ?? m['detailUrl'] ?? m['url'] ?? '').toString(),
                ),
              )
              .toList(growable: false),
          generatedAt: DateTime.now().toUtc().toIso8601String(),
          source: 'live',
          status: 'ready',
        );
      } else if (_activeKeyword.isNotEmpty) {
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
      leadingAccentColor: scheme.primary,
      padding: const EdgeInsets.fromLTRB(18, 16, 16, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              _buildIconBadge(
                context,
                icon: Icons.work_outline_rounded,
                accentColor: scheme.primary,
                size: 34,
                iconSize: 18,
                radius: 9,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  _activeKeyword.isEmpty
                      ? '最新招聘岗位（第 $_page 页）'
                      : '岗位搜索「$_activeKeyword」（第 $_page 页）',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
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
          const SizedBox(height: 10),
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
                for (var i = 0; i < _jobs.length; i++) ...[
                  if (i > 0) const SizedBox(height: 8),
                  Builder(
                    builder: (context) {
                      final job = _jobs[i];
                      final style = _resolveJobStyle(context, job);
                      final parsedDate = _parseDateForBadge(job.publishDate);
                      final employer = (job.employer ?? '').trim();
                      final scope = (job.scope ?? '').trim();
                      final publishDate = job.publishDate.trim();
                      return ThudoSurface(
                        tone: ThudoSurfaceTone.subtle,
                        radius: 12,
                        leadingAccentColor: style.accent,
                        padding: const EdgeInsets.fromLTRB(14, 10, 10, 10),
                        onTap: () => _openJobDetail(job),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            if (parsedDate != null)
                              ThudoTearOffDateBadge(
                                topLabel: parsedDate.topLabel,
                                dayText: parsedDate.dayText,
                                bottomLabel: parsedDate.bottomLabel,
                                accentColor: style.accent,
                                width: 46,
                                compact: true,
                              )
                            else
                              _buildIconBadge(
                                context,
                                icon: Icons.work_outline_rounded,
                                accentColor: style.accent,
                              ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    job.title,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: theme.textTheme.titleSmall?.copyWith(
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  if (employer.isNotEmpty ||
                                      scope.isNotEmpty ||
                                      (parsedDate == null &&
                                          publishDate.isNotEmpty)) ...[
                                    const SizedBox(height: 6),
                                    Wrap(
                                      spacing: 6,
                                      runSpacing: 4,
                                      children: [
                                        if (employer.isNotEmpty)
                                          ThudoStatusPill(
                                            icon: Icons.business_outlined,
                                            label: employer,
                                            tone: ThudoStatusTone.neutral,
                                            compact: true,
                                          ),
                                        if (scope.isNotEmpty)
                                          ThudoStatusPill(
                                            icon: Icons.badge_outlined,
                                            label: scope,
                                            tone: style.scopeTone,
                                            compact: true,
                                          ),
                                        if (parsedDate == null &&
                                            publishDate.isNotEmpty)
                                          ThudoStatusPill(
                                            icon: Icons.calendar_today_outlined,
                                            label: publishDate,
                                            tone: ThudoStatusTone.info,
                                            compact: true,
                                          ),
                                      ],
                                    ),
                                  ],
                                ],
                              ),
                            ),
                            const SizedBox(width: 6),
                            Icon(
                              Icons.chevron_right,
                              size: 18,
                              color: scheme.onSurfaceVariant,
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                ],
              ],
            ),
        ],
      ),
    );
  }
}

({ThudoStatusTone tone, Color accent}) _resolveHallTicketStyle(
  BuildContext context,
  String ticketStatus,
) {
  final scheme = Theme.of(context).colorScheme;
  final tokens = ThudoThemeExtension.of(context);
  final status = ticketStatus.trim();
  if (status.contains('售票中') ||
      status.contains('购票') ||
      status.contains('可购') ||
      status.contains('有票')) {
    return (tone: ThudoStatusTone.success, accent: tokens.success);
  }
  if (status.contains('即将') || status.contains('预售') || status.contains('未开')) {
    return (tone: ThudoStatusTone.warning, accent: tokens.warning);
  }
  if (status.contains('售罄') ||
      status.contains('结束') ||
      status.contains('取消') ||
      status.contains('已满')) {
    return (tone: ThudoStatusTone.danger, accent: tokens.danger);
  }
  return (tone: ThudoStatusTone.primary, accent: scheme.primary);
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
      final runtime_api.HallEventDetailResultDto res;
      if (gw is FrbCampusRuntimeGateway) {
        final client = await ref.read(thuKitClientProvider.future);
        final extra_sdk.HallClient hall = client.hall;
        final parsedId = BigInt.tryParse(widget.eventId.trim());
        if (parsedId == null) {
          throw StateError('演出编号格式无效');
        }
        final m = await hall.eventDetail(parsedId);
        res = runtime_api.HallEventDetailResultDto(
          detail: runtime_api.HallEventDetailDto(
            id: (m['id'] ?? widget.eventId).toString(),
            title: (m['title'] ?? widget.title).toString(),
            showTime: (m['show_time'] ?? m['showTime'] ?? '').toString(),
            venue: (m['venue'] ?? '').toString(),
            ticketPrice: _p2OptStr(m['ticket_price'] ?? m['ticketPrice']),
            saleTime: _p2OptStr(m['sale_time'] ?? m['saleTime']),
            ticketStatus: (m['ticket_status'] ?? m['ticketStatus'] ?? '').toString(),
            warmNotice: _p2OptStr(m['warm_notice'] ?? m['warmNotice']),
            posterUrl: _p2OptStr(m['poster_url'] ?? m['posterUrl']),
            detailUrl: (m['detail_url'] ?? m['detailUrl'] ?? '').toString(),
            description: (m['description'] ?? '').toString(),
          ),
          generatedAt: DateTime.now().toUtc().toIso8601String(),
          source: 'live',
          status: 'ready',
        );
      } else {
        if (gw is! P2ReadOnlyCampusRuntimeGateway) {
          setState(() {
            _loading = false;
            _error = '当前运行时暂不支持演出详情读取';
          });
          return;
        }
        res = await (gw as P2ReadOnlyCampusRuntimeGateway)
            .loadHallEventDetail(eventId: widget.eventId);
      }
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
                child: Builder(
                  builder: (context) {
                    final tokens = ThudoThemeExtension.of(context);
                    final ticketStyle = _resolveHallTicketStyle(
                      context,
                      detail!.ticketStatus,
                    );
                    final parsedShowDate = _parseDateForBadge(detail.showTime);
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        // Header poster / title hero area
                        ThudoSurface(
                          tone: ThudoSurfaceTone.subtle,
                          radius: 14,
                          leadingAccentColor: ticketStyle.accent,
                          padding: EdgeInsets.zero,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (posterUrl.isNotEmpty)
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
                                padding: const EdgeInsets.fromLTRB(
                                  16,
                                  12,
                                  14,
                                  12,
                                ),
                                child: Row(
                                  crossAxisAlignment: CrossAxisAlignment.center,
                                  children: [
                                    if (parsedShowDate != null)
                                      ThudoTearOffDateBadge(
                                        topLabel: parsedShowDate.topLabel,
                                        dayText: parsedShowDate.dayText,
                                        bottomLabel: parsedShowDate.bottomLabel,
                                        accentColor: ticketStyle.accent,
                                        width: 50,
                                      )
                                    else
                                      _buildIconBadge(
                                        context,
                                        icon: Icons.theater_comedy_outlined,
                                        accentColor: ticketStyle.accent,
                                        size: 44,
                                        iconSize: 22,
                                      ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Text(
                                            resolvedTitle,
                                            maxLines: 2,
                                            overflow: TextOverflow.ellipsis,
                                            style: theme.textTheme.titleSmall
                                                ?.copyWith(
                                                  fontWeight: FontWeight.w600,
                                                ),
                                          ),
                                          if (detail.ticketStatus.isNotEmpty ||
                                              detail.venue.isNotEmpty) ...[
                                            const SizedBox(height: 6),
                                            Wrap(
                                              spacing: 6,
                                              runSpacing: 4,
                                              children: [
                                                if (detail
                                                    .ticketStatus
                                                    .isNotEmpty)
                                                  ThudoStatusPill(
                                                    icon: Icons
                                                        .local_activity_outlined,
                                                    label: detail.ticketStatus,
                                                    tone: ticketStyle.tone,
                                                    compact: true,
                                                  ),
                                                if (detail.venue.isNotEmpty)
                                                  ThudoStatusPill(
                                                    icon: Icons
                                                        .location_on_outlined,
                                                    label: detail.venue,
                                                    tone:
                                                        ThudoStatusTone.neutral,
                                                    compact: true,
                                                  ),
                                              ],
                                            ),
                                          ],
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 12),
                        // Semantic status pills (time / venue / price / sale time / status)
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            if (detail.showTime.isNotEmpty)
                              ThudoStatusPill(
                                icon: Icons.schedule_rounded,
                                label: detail.showTime,
                                tone: ThudoStatusTone.info,
                              ),
                            if (detail.venue.isNotEmpty)
                              ThudoStatusPill(
                                icon: Icons.location_on_outlined,
                                label: detail.venue,
                                tone: ThudoStatusTone.neutral,
                              ),
                            if ((detail.ticketPrice ?? '').isNotEmpty)
                              ThudoStatusPill(
                                icon: Icons.confirmation_number_outlined,
                                label: '票价 ${detail.ticketPrice}',
                                tone: ThudoStatusTone.primary,
                              ),
                            if ((detail.saleTime ?? '').isNotEmpty)
                              ThudoStatusPill(
                                icon: Icons.event_available_outlined,
                                label: '售票 ${detail.saleTime}',
                                tone: ThudoStatusTone.warning,
                              ),
                            if (detail.ticketStatus.isNotEmpty)
                              ThudoStatusPill(
                                icon: Icons.info_outline_rounded,
                                label: detail.ticketStatus,
                                tone: ticketStyle.tone,
                              ),
                          ],
                        ),
                        if ((detail.warmNotice ?? '').isNotEmpty) ...[
                          const SizedBox(height: 12),
                          ThudoSurface(
                            tone: ThudoSurfaceTone.subtle,
                            radius: 12,
                            leadingAccentColor: tokens.warning,
                            padding: const EdgeInsets.fromLTRB(14, 10, 10, 10),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Icon(
                                  Icons.tips_and_updates_outlined,
                                  size: 16,
                                  color: tokens.warning,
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
                    );
                  },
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

  String? get _selectedFolderName {
    for (final folder in _folders) {
      if (folder.id == _selectedFid) {
        final name = folder.name.trim();
        if (name.isNotEmpty) return name;
      }
    }
    return null;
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

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: ThudoSurface(
        tone: ThudoSurfaceTone.subtle,
        radius: 12,
        leadingAccentColor: scheme.primary,
        padding: const EdgeInsets.fromLTRB(14, 8, 12, 8),
        child: Wrap(
          spacing: 10,
          runSpacing: 6,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            if (identityText.isNotEmpty)
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _buildSenderMonogramAvatar(
                    context,
                    from: identityText,
                    size: 26,
                  ),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      identityText,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            if (_folders.isNotEmpty) ...[
              ThudoStatusPill(
                icon: Icons.mail_outline_rounded,
                label: '共 $totalMessages 封',
                tone: ThudoStatusTone.neutral,
                compact: true,
              ),
              ThudoStatusPill(
                icon: Icons.mark_email_unread_outlined,
                label: '未读 $totalUnread 封',
                tone: totalUnread > BigInt.zero
                    ? ThudoStatusTone.primary
                    : ThudoStatusTone.neutral,
                compact: true,
              ),
            ],
            if (totalSize > BigInt.zero)
              ThudoStatusPill(
                icon: Icons.storage_rounded,
                label: '已用 ${_formatBytes(totalSize)}',
                tone: ThudoStatusTone.info,
                compact: true,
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
                              const SizedBox(height: 6),
                              Builder(
                                builder: (context) {
                                  final tokens = ThudoThemeExtension.of(
                                    context,
                                  );
                                  final isUnread =
                                      detailSummary?.unread ?? false;
                                  final isFlagged =
                                      detailSummary?.flagged ?? false;
                                  final folderName = _selectedFolderName;
                                  final receivedAt =
                                      (_detail!.receivedAt ?? '').trim();
                                  return ThudoSurface(
                                    tone: ThudoSurfaceTone.subtle,
                                    radius: 12,
                                    leadingAccentColor: isUnread
                                        ? scheme.primary
                                        : isFlagged
                                        ? tokens.warning
                                        : tokens.info,
                                    padding: const EdgeInsets.fromLTRB(
                                      14,
                                      10,
                                      12,
                                      10,
                                    ),
                                    child: Row(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        _buildSenderMonogramAvatar(
                                          context,
                                          from: _detail!.from,
                                          size: 40,
                                        ),
                                        const SizedBox(width: 12),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              Row(
                                                children: [
                                                  if (isUnread) ...[
                                                    ThudoPulseDot(
                                                      color: scheme.primary,
                                                      size: 6,
                                                    ),
                                                    const SizedBox(width: 4),
                                                  ],
                                                  Expanded(
                                                    child: Text(
                                                      _detail!.subject,
                                                      style: theme
                                                          .textTheme
                                                          .titleMedium
                                                          ?.copyWith(
                                                            fontWeight:
                                                                FontWeight.w600,
                                                          ),
                                                    ),
                                                  ),
                                                ],
                                              ),
                                              const SizedBox(height: 4),
                                              Text(
                                                '发件人：${_detail!.from}',
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: theme.textTheme.bodySmall
                                                    ?.copyWith(
                                                      color: scheme
                                                          .onSurfaceVariant,
                                                    ),
                                              ),
                                              const SizedBox(height: 6),
                                              Wrap(
                                                spacing: 6,
                                                runSpacing: 4,
                                                crossAxisAlignment:
                                                    WrapCrossAlignment.center,
                                                children: [
                                                  if (folderName != null)
                                                    ThudoStatusPill(
                                                      icon: Icons
                                                          .folder_outlined,
                                                      label: folderName,
                                                      tone: ThudoStatusTone
                                                          .neutral,
                                                      compact: true,
                                                    ),
                                                  if (isUnread)
                                                    const ThudoStatusPill(
                                                      icon: Icons
                                                          .mark_email_unread_outlined,
                                                      label: '未读',
                                                      tone: ThudoStatusTone
                                                          .primary,
                                                      compact: true,
                                                    ),
                                                  if (isFlagged)
                                                    const ThudoStatusPill(
                                                      icon: Icons.star_rounded,
                                                      label: '已标星',
                                                      tone: ThudoStatusTone
                                                          .warning,
                                                      compact: true,
                                                    ),
                                                  if (_detail!
                                                      .attachments
                                                      .isNotEmpty)
                                                    ThudoStatusPill(
                                                      icon: Icons
                                                          .attach_file_rounded,
                                                      label:
                                                          '附件 ${_detail!.attachments.length}',
                                                      tone:
                                                          ThudoStatusTone.info,
                                                      compact: true,
                                                    ),
                                                  if (receivedAt.isNotEmpty)
                                                    Text(
                                                      receivedAt,
                                                      style: _tabularStyle(
                                                        theme
                                                            .textTheme
                                                            .labelSmall,
                                                        color: scheme
                                                            .onSurfaceVariant,
                                                      ),
                                                    ),
                                                ],
                                              ),
                                            ],
                                          ),
                                        ),
                                      ],
                                    ),
                                  );
                                },
                              ),
                              if (_detail!.attachments.isNotEmpty) ...[
                                const SizedBox(height: 10),
                                ThudoSurface(
                                  tone: ThudoSurfaceTone.subtle,
                                  radius: 12,
                                  leadingAccentColor: ThudoThemeExtension.of(
                                    context,
                                  ).info,
                                  padding: const EdgeInsets.fromLTRB(
                                    14,
                                    10,
                                    10,
                                    10,
                                  ),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        children: [
                                          ThudoStatusPill(
                                            icon: Icons.attach_file_rounded,
                                            label:
                                                '附件（${_detail!.attachments.length}）',
                                            tone: ThudoStatusTone.info,
                                            compact: true,
                                          ),
                                          const Spacer(),
                                          Flexible(
                                            child: Text(
                                              '如需下载请点击右上角网页邮箱',
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: theme.textTheme.labelSmall
                                                  ?.copyWith(
                                                    color:
                                                        scheme.onSurfaceVariant,
                                                  ),
                                            ),
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 8),
                                      Wrap(
                                        spacing: 8,
                                        runSpacing: 6,
                                        children: [
                                          for (final att
                                              in _detail!.attachments)
                                            Builder(
                                              builder: (context) {
                                                final attAccent =
                                                    _cloudFileAccentColor(
                                                      context,
                                                      att.filename,
                                                    );
                                                return Container(
                                                  padding:
                                                      const EdgeInsets.symmetric(
                                                        horizontal: 10,
                                                        vertical: 5,
                                                      ),
                                                  decoration: BoxDecoration(
                                                    color: scheme.surface,
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                          8,
                                                        ),
                                                    border: Border.all(
                                                      color:
                                                          scheme.outlineVariant,
                                                    ),
                                                  ),
                                                  child: Row(
                                                    mainAxisSize:
                                                        MainAxisSize.min,
                                                    children: [
                                                      Icon(
                                                        _cloudFileIcon(
                                                          att.filename,
                                                        ),
                                                        size: 15,
                                                        color: attAccent,
                                                      ),
                                                      const SizedBox(width: 6),
                                                      ConstrainedBox(
                                                        constraints:
                                                            const BoxConstraints(
                                                              maxWidth: 200,
                                                            ),
                                                        child: Text(
                                                          att.filename.isEmpty
                                                              ? '未命名附件'
                                                              : att.filename,
                                                          overflow: TextOverflow
                                                              .ellipsis,
                                                          style: theme
                                                              .textTheme
                                                              .bodySmall
                                                              ?.copyWith(
                                                                fontWeight:
                                                                    FontWeight
                                                                        .w500,
                                                              ),
                                                        ),
                                                      ),
                                                      const SizedBox(width: 6),
                                                      Text(
                                                        '${_formatBytes(att.sizeBytes)} · ${att.inline ? '内嵌' : '可网页下载'}',
                                                        style: _tabularStyle(
                                                          theme
                                                              .textTheme
                                                              .labelSmall,
                                                          color: scheme
                                                              .onSurfaceVariant,
                                                        ),
                                                      ),
                                                    ],
                                                  ),
                                                );
                                              },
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
                                const SizedBox(height: 8),
                            itemBuilder: (context, i) {
                              final msg = filteredMessages[i];
                              final tokens = ThudoThemeExtension.of(context);
                              final mutating = _mutatingMailIds.contains(
                                msg.id,
                              );
                              final receivedAt = (msg.receivedAt ?? '').trim();
                              final senderLabel = _extractSenderDisplayName(
                                msg.from,
                              );
                              return ThudoSurface(
                                tone: msg.unread
                                    ? ThudoSurfaceTone.raised
                                    : ThudoSurfaceTone.subtle,
                                radius: 12,
                                leadingAccentColor: msg.unread
                                    ? scheme.primary
                                    : msg.flagged
                                    ? tokens.warning
                                    : null,
                                padding: const EdgeInsets.fromLTRB(
                                  14,
                                  10,
                                  8,
                                  10,
                                ),
                                onTap: () => unawaited(_openMessage(msg)),
                                child: Row(
                                  crossAxisAlignment: CrossAxisAlignment.center,
                                  children: [
                                    _buildSenderMonogramAvatar(
                                      context,
                                      from: msg.from,
                                      size: 38,
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Row(
                                            children: [
                                              if (msg.unread) ...[
                                                ThudoPulseDot(
                                                  color: scheme.primary,
                                                  size: 6,
                                                ),
                                                const SizedBox(width: 4),
                                              ],
                                              Expanded(
                                                child: Text(
                                                  msg.subject.isEmpty
                                                      ? '(无主题)'
                                                      : msg.subject,
                                                  maxLines: 1,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: theme
                                                      .textTheme
                                                      .titleSmall
                                                      ?.copyWith(
                                                        fontWeight: msg.unread
                                                            ? FontWeight.w700
                                                            : FontWeight.w500,
                                                      ),
                                                ),
                                              ),
                                              if (receivedAt.isNotEmpty) ...[
                                                const SizedBox(width: 8),
                                                Text(
                                                  receivedAt,
                                                  maxLines: 1,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: _tabularStyle(
                                                    theme.textTheme.labelSmall,
                                                    color: msg.unread
                                                        ? scheme.primary
                                                        : scheme
                                                              .onSurfaceVariant,
                                                    fontWeight: msg.unread
                                                        ? FontWeight.w600
                                                        : FontWeight.w400,
                                                  ),
                                                ),
                                              ],
                                            ],
                                          ),
                                          const SizedBox(height: 4),
                                          Wrap(
                                            spacing: 6,
                                            runSpacing: 4,
                                            crossAxisAlignment:
                                                WrapCrossAlignment.center,
                                            children: [
                                              Text(
                                                senderLabel,
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: theme.textTheme.bodySmall
                                                    ?.copyWith(
                                                      color: scheme
                                                          .onSurfaceVariant,
                                                    ),
                                              ),
                                              if (msg.hasAttachments)
                                                const ThudoStatusPill(
                                                  icon:
                                                      Icons.attach_file_rounded,
                                                  label: '附件',
                                                  tone: ThudoStatusTone.info,
                                                  compact: true,
                                                ),
                                              if (msg.flagged)
                                                const ThudoStatusPill(
                                                  icon: Icons.star_rounded,
                                                  label: '已标星',
                                                  tone: ThudoStatusTone.warning,
                                                  compact: true,
                                                ),
                                            ],
                                          ),
                                        ],
                                      ),
                                    ),
                                    const SizedBox(width: 4),
                                    Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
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
                                                : Icons
                                                      .mark_email_unread_outlined,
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
                                  ],
                                ),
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


String? _p2OptStr(dynamic value) {
  if (value == null) return null;
  final s = value.toString().trim();
  return s.isEmpty ? null : s;
}
