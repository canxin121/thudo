import 'dart:async';
import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';
import 'package:thudo/core/core.dart' hide ThudoSurface, ThudoSurfaceTone;
import 'package:thukit/extra_services.dart' as extra_sdk;

import '../../state/campus_auth_controller.dart';
import '../../core/service_data_sync.dart';
import '../../data/thukit_failure.dart';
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
  List<_CloudShareLink> _links = const [];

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
      final client = await ref.read(thuKitClientProvider.future);
      if (!mounted) return;
      final rawLinks = await ThuKitFailure.guard(
        () => client.cloud.shareLinks(),
      );
      if (!mounted) return;
      final links = rawLinks
          .map(_parseCloudShareLinkJson)
          .toList(growable: false);
      setState(() {
        _loading = false;
        _links = links;
        _error = null;
      });
    } on Object catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = '加载我的外链失败：${thuKitErrorMessage(e)}';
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
    final viewport = MediaQuery.sizeOf(context);
    final dialogWidth = (viewport.width - 48).clamp(320.0, 740.0);
    final dialogHeight = (viewport.height - 160).clamp(320.0, 520.0);
    return ThudoDialog(
      constraints: BoxConstraints(minWidth: 320, maxWidth: dialogWidth + 40),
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
        width: dialogWidth,
        height: dialogHeight,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ThudoFixedProgressSlot(
              active: _loading && _links.isNotEmpty,
              borderRadius: BorderRadius.circular(999),
            ),
            Expanded(
              child: _loading && _links.isEmpty
                  ? const SingleChildScrollView(
                      child: ThudoListSkeleton(itemCount: 4, dense: true),
                    )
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
                  : SingleChildScrollView(
                child: ThudoCardGrid(
                  minCardWidth: 320,
                  maxColumns: 3,
                  gap: 10,
                  equalHeights: true,
                  perRowHeights: true,
                  children: [
                    for (final link in _links)
                      Builder(
                        builder: (context) {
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
                                crossAxisAlignment: WrapCrossAlignment.center,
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
                  ],
                ),
              ),
            ),
          ],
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
      CloudLibrariesBrowserCardState();
}

class CloudLibrariesBrowserCardState
    extends ConsumerState<CloudLibrariesBrowserCard> {
  final TextEditingController _searchController = TextEditingController();

  bool _loading = false;
  String? _error;
  List<_CloudLibrary> _libraries = const [];
  _CloudLibrary? _selectedRepo;
  String _currentPath = '/';
  List<_CloudDirEntry> _entries = const [];
  bool _dirLoading = false;
  String? _dirError;

  bool _searchActive = false;
  bool _searching = false;
  String? _searchError;
  String _activeQuery = '';
  BigInt _searchTotal = BigInt.zero;
  List<_CloudSearchHit> _searchHits = const [];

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



  Future<void> refresh() {
    if (_searchActive) return _searchFiles();
    if (_selectedRepo != null) return _openDir(_selectedRepo!, _currentPath);
    return _loadLibraries();
  }

  String _formatCloudLoadError(Object error) {
    final raw = error.toString().trim();
    final mapped = runtimeErrorMessage(error);
    final auth = ref.read(campusAuthProvider).value;
    final isGenericFallback =
        raw == '请求未完成，原因尚未确认，请重试' ||
        mapped == '请求未完成，原因尚未确认，请重试';
    if (isGenericFallback) {
      if (auth?.phase == CampusAuthPhase.signedOut ||
          auth?.phase == CampusAuthPhase.expired) {
        return '请先完成校园统一认证后查看云盘资料库';
      }
      return '云盘会话未建立或请求未完成，请重试或点击下方“免登录打开清华云盘”';
    }
    return '加载资料库失败：$mapped';
  }

  Future<void> _loadLibraries() async {
    if (!mounted) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final client = await ref.read(thuKitClientProvider.future);
      if (!mounted) return;
      final rawRepos = await ThuKitFailure.guard(() => client.cloud.repos());
      if (!mounted) return;
      final libraries = rawRepos
          .map(_parseCloudLibraryJson)
          .toList(growable: false);
      setState(() {
        _loading = false;
        _libraries = libraries;
        _error = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = _formatCloudLoadError(e);
      });
    }
  }

  Future<void> _openDir(_CloudLibrary repo, String path) async {
    setState(() {
      _searchActive = false;
      _selectedRepo = repo;
      _currentPath = path;
      _dirLoading = true;
      _dirError = null;
    });
    try {
      final client = await ref.read(thuKitClientProvider.future);
      if (!mounted) return;
      final rawEntries = await ThuKitFailure.guard(
        () => client.cloud.listDir(
          repoId: repo.id,
          path: path,
        ),
      );
      if (!mounted) return;
      final entries = rawEntries
          .map(_parseCloudDirEntryJson)
          .toList(growable: false);
      setState(() {
        _dirLoading = false;
        _entries = entries;
        _dirError = null;
      });
    } on Object catch (e) {
      if (!mounted) return;
      setState(() {
        _dirLoading = false;
        _dirError = '读取目录失败：${thuKitErrorMessage(e)}';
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
    try {
      final client = await ref.read(thuKitClientProvider.future);
      if (!mounted) return;
      final raw = await ThuKitFailure.guard(
        () => client.cloud.searchFiles(
          query: query,
          page: 1,
          perPage: 20,
        ),
      );
      if (!mounted) return;
      final rawResults = raw['results'];
      final hits = rawResults is List<dynamic>
          ? rawResults
                .whereType<Map>()
                .map((m) => _parseCloudSearchHitJson(Map<String, dynamic>.from(m)))
                .toList(growable: false)
          : const <_CloudSearchHit>[];
      setState(() {
        _searching = false;
        _searchHits = hits;
        _searchTotal = _p2BigInt(raw['total'], BigInt.from(hits.length));
        _searchError = null;
      });
    } on Object catch (e) {
      if (!mounted) return;
      setState(() {
        _searching = false;
        _searchError = '搜索云盘文件失败：${thuKitErrorMessage(e)}';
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
      final client = await ref.read(thuKitClientProvider.future);
      if (!mounted) return;
      final outputPath = await _pickSavePath(fileName);
      if (!mounted) return;
      if (outputPath == null || outputPath.trim().isEmpty) {
        return;
      }
      final saved = await ThuKitFailure.guard(
        () => client.cloud.downloadFile(
          repoId: repoId,
          path: path,
          savePath: outputPath,
        ),
      );
      if (!mounted) return;
      final savedName = saved.fileName.trim().isNotEmpty
          ? saved.fileName.trim()
          : fileName;
      final savedPath = saved.savePath.trim().isNotEmpty
          ? saved.savePath.trim()
          : outputPath;
      final notice = '已保存 $savedName（${_formatBytes(saved.bytesWritten)}）';
      setState(() {
        _lastDownloadedPath = savedPath;
        _lastDownloadNotice = notice;
      });
      showThudoToast(context, notice);
    } on Object catch (e) {
      if (!mounted) return;
      showThudoToast(context, '下载失败：${thuKitErrorMessage(e)}', isError: true);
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
      final client = await ref.read(thuKitClientProvider.future);
      if (!mounted) return;
      final bytes = await picked.readAsBytes();
      if (!mounted) return;
      final uploadLink = await ThuKitFailure.guard(
        () => client.cloud.getUploadLink(
          repoId: repo.id,
          parentDir: _currentPath,
        ),
      );
      if (!mounted) return;
      final res = await ThuKitFailure.guard(
        () => client.cloud.uploadFileBytes(
          uploadLink: uploadLink,
          parentDir: _currentPath,
          filename: pickedName,
          bytes: bytes,
          replace: replace,
        ),
      );
      if (!mounted) return;
      final uploadedName = _p2OptStr(res['name']) ?? pickedName;
      final uploadedSize = _p2BigInt(res['size'], BigInt.from(bytes.length));
      showThudoToast(
        context,
        '已上传 $uploadedName（${_formatBytes(uploadedSize)}）',
      );
      await _openDir(repo, _currentPath);
    } on Object catch (e) {
      if (!mounted) return;
      showThudoToast(context, '上传失败：${thuKitErrorMessage(e)}', isError: true);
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
      final client = await ref.read(thuKitClientProvider.future);
      if (!mounted) return;
      final url = (await ThuKitFailure.guard(
        () => client.cloud.downloadLink(
          repoId: repoId,
          path: path,
          reuse: true,
        ),
      )).trim();
      if (!mounted) return;
      if (url.isEmpty) {
        showThudoToast(
          context,
          '获取下载链接失败：未返回有效链接',
          isError: true,
        );
        return;
      }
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
    } on Object catch (e) {
      if (!mounted) return;
      showThudoToast(
        context,
        '获取下载链接失败：${thuKitErrorMessage(e)}',
        isError: true,
      );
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

  Widget _buildCloudBreadcrumb(
    BuildContext context,
    ThemeData theme,
    ColorScheme scheme,
  ) {
    if (_searchActive) {
      return Text(
        '云盘搜索结果（共 $_searchTotal 条）',
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: theme.textTheme.titleMedium?.copyWith(
          fontWeight: FontWeight.w600,
        ),
      );
    }
    if (_selectedRepo == null) {
      return Text(
        '我的资料库',
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: theme.textTheme.titleMedium?.copyWith(
          fontWeight: FontWeight.w600,
        ),
      );
    }
    final segments = _currentPath
        .split('/')
        .where((part) => part.trim().isNotEmpty)
        .toList(growable: false);
    final chips = <Widget>[
      _BreadcrumbSegment(
        label: '资料库',
        isCurrent: false,
        onTap: () => setState(() {
          _selectedRepo = null;
          _entries = const [];
          _dirError = null;
        }),
      ),
      Icon(
        Icons.chevron_right_rounded,
        size: 16,
        color: scheme.onSurfaceVariant.withValues(alpha: 0.6),
      ),
      _BreadcrumbSegment(
        label: _selectedRepo!.name,
        isCurrent: segments.isEmpty,
        onTap: segments.isEmpty
            ? null
            : () => unawaited(_openDir(_selectedRepo!, '/')),
      ),
    ];
    var accumPath = '';
    for (var i = 0; i < segments.length; i++) {
      accumPath = '$accumPath/${segments[i]}';
      final targetPath = accumPath;
      final isLast = i == segments.length - 1;
      chips.add(
        Icon(
          Icons.chevron_right_rounded,
          size: 16,
          color: scheme.onSurfaceVariant.withValues(alpha: 0.6),
        ),
      );
      chips.add(
        _BreadcrumbSegment(
          label: segments[i],
          isCurrent: isLast,
          onTap: isLast
              ? null
              : () => unawaited(_openDir(_selectedRepo!, targetPath)),
        ),
      );
    }
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: chips,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<AsyncValue<CampusAuthState>>(campusAuthProvider, (previous, next) {
      if (previous?.value?.phase != CampusAuthPhase.authenticated &&
          next.value?.phase == CampusAuthPhase.authenticated &&
          !_loading &&
          _libraries.isEmpty &&
          _error != null) {
        unawaited(_loadLibraries());
      }
    });
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final tokens = ThudoThemeExtension.of(context);
    return ThudoSurface(
      leadingAccentColor: _searchActive ? tokens.info : scheme.primary,
      padding: const EdgeInsets.fromLTRB(18, 16, 16, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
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
              Expanded(
                child: _buildCloudBreadcrumb(context, theme, scheme),
              ),
              const SizedBox(width: 6),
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
          LayoutBuilder(
            builder: (context, constraints) {
              final searchRow = Row(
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
                    mainAxisSize: MainAxisSize.min,
                    onPress: _searching ? null : () => unawaited(_searchFiles()),
                    child: const Text('搜索'),
                  ),
                  if (_searchActive || _activeQuery.isNotEmpty) ...[
                    const SizedBox(width: 4),
                    ThudoButton(
                      variant: FButtonVariant.ghost,
                      size: FButtonSizeVariant.sm,
                      mainAxisSize: MainAxisSize.min,
                      onPress: _clearSearch,
                      child: const Text('清除'),
                    ),
                  ],
                ],
              );
              final actionWrap = Wrap(
                spacing: 8,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  if (!_searchActive && _selectedRepo != null)
                    ThudoButton(
                      key: const ValueKey('cloud-upload-file-button'),
                      variant: FButtonVariant.secondary,
                      size: FButtonSizeVariant.sm,
                      mainAxisSize: MainAxisSize.min,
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
                    mainAxisSize: MainAxisSize.min,
                    onPress: () => unawaited(showCloudSyncDialog(context, ref)),
                    prefix: const Icon(Icons.cloud_sync_outlined, size: 16),
                    child: const Text('云盘同步'),
                  ),
                  ThudoButton(
                    variant: FButtonVariant.outline,
                    size: FButtonSizeVariant.sm,
                    mainAxisSize: MainAxisSize.min,
                    onPress: () => unawaited(showCloudShareLinksDialog(context)),
                    prefix: const Icon(Icons.link_rounded, size: 16),
                    child: const Text('我的外链'),
                  ),
                  if (!_searchActive && _selectedRepo != null)
                    ThudoButton(
                      variant: FButtonVariant.ghost,
                      size: FButtonSizeVariant.sm,
                      mainAxisSize: MainAxisSize.min,
                      onPress: () {
                        if (_currentPath == '/') {
                          setState(() {
                            _selectedRepo = null;
                            _entries = const [];
                            _dirError = null;
                          });
                        } else {
                          unawaited(
                            _openDir(
                              _selectedRepo!,
                              _parentPath(_currentPath),
                            ),
                          );
                        }
                      },
                      prefix: const Icon(Icons.arrow_back, size: 16),
                      child: Text(_currentPath == '/' ? '返回资料库' : '上一级'),
                    ),
                ],
              );
              if (constraints.maxWidth >= 720) {
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Expanded(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 420),
                        child: searchRow,
                      ),
                    ),
                    const SizedBox(width: 12),
                    actionWrap,
                  ],
                );
              }
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  searchRow,
                  const SizedBox(height: 8),
                  actionWrap,
                ],
              );
            },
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
          const SizedBox(height: 6),
          ThudoFixedProgressSlot(
            active:
                (_searchActive && _searching && _searchHits.isNotEmpty) ||
                (!_searchActive &&
                    _selectedRepo == null &&
                    _loading &&
                    _libraries.isNotEmpty) ||
                (!_searchActive &&
                    _selectedRepo != null &&
                    _dirLoading &&
                    _entries.isNotEmpty),
            borderRadius: BorderRadius.circular(999),
          ),
          const SizedBox(height: 4),
          if (_searchActive) ...[
            if (_searching && _searchHits.isEmpty)
              const ThudoListSkeleton(itemCount: 4, dense: true)
            else if (_searchError != null && _searchHits.isEmpty)
              Text(_searchError!, style: TextStyle(color: scheme.error))
            else if (_searchHits.isEmpty)
              Text(
                '未找到包含「$_activeQuery」的文件',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              )
            else
              ThudoFileBrowser(
                viewModeKeyPrefix: 'cloud_search_browser',
                initialViewMode: ThudoFileBrowserViewMode.list,
                shrinkWrap: true,
                foldersFirst: true,
                cardMinWidth: 300,
                cardMaxColumns: 3,
                batchActions: [
                  ThudoFileBatchAction(
                    label: '复制文件名',
                    icon: Icons.copy_rounded,
                    onPressed: (selected) {
                      final text = selected.map((e) => e.name).join('\n');
                      unawaited(Clipboard.setData(ClipboardData(text: text)));
                      if (mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text('已复制 ${selected.length} 项名称'),
                            duration: const Duration(seconds: 2),
                          ),
                        );
                      }
                    },
                  ),
                ],
                items: [
                  for (final hit in _searchHits)
                    () {
                      final accent = _cloudFileAccentColor(
                        context,
                        hit.name,
                        isDir: hit.isDir,
                      );
                      final repoName = (hit.repoName ?? '').trim();
                      final dot = hit.name.lastIndexOf('.');
                      final ext = !hit.isDir && dot >= 0 && dot + 1 < hit.name.length
                          ? hit.name.substring(dot + 1).toUpperCase()
                          : null;
                      return ThudoFileItem(
                        id: '${hit.repoId}:${hit.fullpath}',
                        name: hit.name,
                        icon: _cloudFileIcon(hit.name, isDir: hit.isDir),
                        accentColor: accent,
                        isDir: hit.isDir,
                        sizeBytes: hit.size?.toInt(),
                        sizeLabel: hit.size != null
                            ? _formatBytes(hit.size!)
                            : null,
                        extensionLabel: ext,
                        subtitle: hit.fullpath.trim().isNotEmpty
                            ? hit.fullpath.trim()
                            : null,
                        badgeLabel: repoName.isNotEmpty ? repoName : null,
                        badgeTone: ThudoStatusTone.info,
                        metadataRows: [
                          if (repoName.isNotEmpty)
                            ThudoFileMetadataRow(label: '资料库', value: repoName),
                          if (hit.fullpath.trim().isNotEmpty)
                            ThudoFileMetadataRow(
                              label: '路径',
                              value: hit.fullpath.trim(),
                            ),
                        ],
                        trailing: hit.isDir
                            ? null
                            : _buildDownloadButton(
                                repoId: hit.repoId,
                                path: hit.fullpath,
                                fileName: hit.name,
                              ),
                        quickLookActions: hit.isDir
                            ? null
                            : (ctx, close) => TextButton.icon(
                                icon: const Icon(
                                  Icons.download_rounded,
                                  size: 16,
                                ),
                                label: const Text('下载保存'),
                                onPressed: () {
                                  close();
                                  unawaited(
                                    _downloadFile(
                                      repoId: hit.repoId,
                                      path: hit.fullpath,
                                      fileName: hit.name,
                                    ),
                                  );
                                },
                              ),
                      );
                    }(),
                ],
              ),
          ] else if (_selectedRepo == null) ...[
            if (_loading && _libraries.isEmpty)
              const ThudoListSkeleton(itemCount: 4, dense: true)
            else if (_error != null && _libraries.isEmpty)
              ThudoSurface(
                tone: ThudoSurfaceTone.subtle,
                radius: 12,
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Icon(
                      Icons.info_outline_rounded,
                      size: 18,
                      color: scheme.onSurfaceVariant,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        _error!,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    ThudoButton(
                      variant: FButtonVariant.outline,
                      size: FButtonSizeVariant.sm,
                      onPress: _loading ? null : () => unawaited(_loadLibraries()),
                      prefix: const Icon(Icons.refresh_rounded, size: 15),
                      child: const Text('重试'),
                    ),
                  ],
                ),
              )
            else if (_libraries.isEmpty)
              Text(
                '暂无可浏览的云盘资料库，也可点击下方“免登录打开清华云盘”管理文件。',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              )
            else
              ThudoCardGrid(
                minCardWidth: 240,
                maxColumns: 4,
                gap: 10,
                equalHeights: true,
                perRowHeights: true,
                children: [
                  for (var i = 0; i < _libraries.length; i++)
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
              ),
          ] else ...[
            if (_dirLoading && _entries.isEmpty)
              const ThudoListSkeleton(itemCount: 5, dense: true)
            else if (_dirError != null && _entries.isEmpty)
              Text(_dirError!, style: TextStyle(color: scheme.error))
            else if (_entries.isEmpty)
              Text(
                '该目录为空',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              )
            else
              ThudoFileBrowser(
                viewModeKeyPrefix: 'cloud_entries_browser',
                initialViewMode: ThudoFileBrowserViewMode.list,
                shrinkWrap: true,
                foldersFirst: true,
                cardMinWidth: 300,
                cardMaxColumns: 3,
                batchActions: [
                  ThudoFileBatchAction(
                    label: '复制文件名',
                    icon: Icons.copy_rounded,
                    onPressed: (selected) {
                      final text = selected.map((e) => e.name).join('\n');
                      unawaited(Clipboard.setData(ClipboardData(text: text)));
                      if (mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text('已复制 ${selected.length} 项名称'),
                            duration: const Duration(seconds: 2),
                          ),
                        );
                      }
                    },
                  ),
                ],
                items: [
                  for (final entry in _entries)
                    () {
                      final isDir = entry.entryType == 'dir';
                      final fullPath = _currentPath == '/'
                          ? '/${entry.name}'
                          : '$_currentPath/${entry.name}';
                      final accent = _cloudFileAccentColor(
                        context,
                        entry.name,
                        isDir: isDir,
                      );
                      final modifierName = (entry.modifierName ?? '').trim();
                      final dot = entry.name.lastIndexOf('.');
                      final ext = !isDir && dot >= 0 && dot + 1 < entry.name.length
                          ? entry.name.substring(dot + 1).toUpperCase()
                          : null;
                      return ThudoFileItem(
                        id: '${_selectedRepo!.id}:$fullPath',
                        name: entry.name,
                        icon: _cloudFileIcon(entry.name, isDir: isDir),
                        accentColor: accent,
                        isDir: isDir,
                        sizeBytes: entry.size?.toInt(),
                        sizeLabel: entry.size != null
                            ? _formatBytes(entry.size!)
                            : null,
                        extensionLabel: ext,
                        subtitle: modifierName.isNotEmpty ? modifierName : null,
                        metadataRows: [
                          ThudoFileMetadataRow(label: '路径', value: fullPath),
                          if (modifierName.isNotEmpty)
                            ThudoFileMetadataRow(
                              label: '修改者',
                              value: modifierName,
                            ),
                        ],
                        onOpen: isDir
                            ? () => unawaited(_openDir(_selectedRepo!, fullPath))
                            : null,
                        trailing: isDir
                            ? Icon(
                                Icons.chevron_right,
                                size: 18,
                                color: scheme.onSurfaceVariant,
                              )
                            : _buildDownloadButton(
                                repoId: _selectedRepo!.id,
                                path: fullPath,
                                fileName: entry.name,
                              ),
                        quickLookActions: isDir
                            ? (ctx, close) => TextButton.icon(
                                icon: const Icon(
                                  Icons.folder_open_rounded,
                                  size: 16,
                                ),
                                label: const Text('打开文件夹'),
                                onPressed: () {
                                  close();
                                  unawaited(_openDir(_selectedRepo!, fullPath));
                                },
                              )
                            : (ctx, close) => TextButton.icon(
                                icon: const Icon(
                                  Icons.download_rounded,
                                  size: 16,
                                ),
                                label: const Text('下载保存'),
                                onPressed: () {
                                  close();
                                  unawaited(
                                    _downloadFile(
                                      repoId: _selectedRepo!.id,
                                      path: fullPath,
                                      fileName: entry.name,
                                    ),
                                  );
                                },
                              ),
                      );
                    }(),
                ],
                cardBuilder: (
                  context,
                  item,
                  selected,
                  selectionMode,
                  toggleSelect,
                  openQuickLook,
                ) {
                  final entry = _entries.firstWhere(
                    (e) =>
                        '${_selectedRepo!.id}:${_currentPath == '/' ? '/${e.name}' : '$_currentPath/${e.name}'}' ==
                        item.id,
                  );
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
                    onTap: selectionMode
                        ? toggleSelect
                        : isDir
                        ? () {
                            final next = _currentPath == '/'
                                ? '/${entry.name}'
                                : '$_currentPath/${entry.name}';
                            unawaited(_openDir(_selectedRepo!, next));
                          }
                        : openQuickLook,
                    child: Row(
                      children: [
                        if (selectionMode) ...[
                          Checkbox(
                            value: selected,
                            onChanged: (_) => toggleSelect(),
                            visualDensity: VisualDensity.compact,
                          ),
                          const SizedBox(width: 4),
                        ],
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
                                style: theme.textTheme.titleSmall?.copyWith(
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
                                              color: scheme.onSurfaceVariant,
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
  List<_CareerJob> _jobs = const [];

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
    _CareerJob job,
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

  void _openJobDetail(_CareerJob job) {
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
          final viewport = MediaQuery.sizeOf(dialogContext);
          final dialogWidth = (viewport.width - 48).clamp(320.0, 620.0);
          return ThudoDialog(
            constraints: BoxConstraints(
              minWidth: 320,
              maxWidth: dialogWidth + 40,
            ),
            title: Text(job.title),
            body: SizedBox(
              width: dialogWidth,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  ThudoSurface(
                    tone: ThudoSurfaceTone.subtle,
                    radius: 12,
                    leadingAccentColor: style.accent,
                    padding: const EdgeInsets.fromLTRB(16, 14, 14, 14),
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
                            crossAxisAlignment: WrapCrossAlignment.center,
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
      final client = await ref.read(thuKitClientProvider.future);
      if (!mounted) return;
      final extra_sdk.CareerClient career = client.career;
      final rawJobs = await ThuKitFailure.guard(
        () => career.jobPosts(
          keyword: _activeKeyword.isEmpty ? null : _activeKeyword,
          page: page,
        ),
      );
      if (!mounted) return;
      final jobs = rawJobs
          .map(
            (m) => _CareerJob(
              id: (m['id'] ?? '').toString(),
              title: (m['title'] ?? '').toString(),
              employer: _p2OptStr(m['employer'] ?? m['company']),
              publishDate: (m['publish_date'] ?? m['publishDate'] ?? '')
                  .toString(),
              scope: _p2OptStr(m['scope'] ?? m['location']),
              detailUrl: (m['detail_url'] ?? m['detailUrl'] ?? m['url'] ?? '')
                  .toString(),
            ),
          )
          .toList(growable: false);
      setState(() {
        _loading = false;
        _jobs = jobs;
        _error = null;
      });
    } on Object catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = '加载招聘岗位失败：${thuKitErrorMessage(e)}';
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
          const SizedBox(height: 6),
          ThudoFixedProgressSlot(
            active: _loading && _jobs.isNotEmpty,
            borderRadius: BorderRadius.circular(999),
          ),
          const SizedBox(height: 4),
          if (_loading && _jobs.isEmpty)
            const ThudoListSkeleton(itemCount: 5, dense: true)
          else if (_error != null && _jobs.isEmpty)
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
                                      crossAxisAlignment: WrapCrossAlignment.center,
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
  HallEventDetailData? _detail;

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
      final client = await ref.read(thuKitClientProvider.future);
      if (!mounted) return;
      final extra_sdk.HallClient hall = client.hall;
      final parsedId = BigInt.tryParse(widget.eventId.trim());
      if (parsedId == null) {
        setState(() {
          _loading = false;
          _error = '读取演出详情失败：演出编号格式无效';
        });
        return;
      }
      final m = await ThuKitFailure.guard(() => hall.eventDetail(parsedId));
      if (!mounted) return;
      final detail = parseHallEventDetailJson(
        m,
        fallbackId: widget.eventId,
        fallbackTitle: widget.title,
      );
      setState(() {
        _loading = false;
        _detail = detail;
        _error = null;
      });
    } on Object catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = '读取演出详情失败：${thuKitErrorMessage(e)}';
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

    final viewport = MediaQuery.sizeOf(context);
    final dialogWidth = (viewport.width - 48).clamp(320.0, 680.0);
    final maxBodyHeight = (viewport.height - 160).clamp(320.0, 600.0);
    return ThudoDialog(
      constraints: BoxConstraints(minWidth: 320, maxWidth: dialogWidth + 40),
      title: Text(resolvedTitle),
      body: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: maxBodyHeight),
        child: SizedBox(
          width: dialogWidth,
          child: _loading
            ? const SingleChildScrollView(
                child: ThudoDetailDialogSkeleton(minHeight: 220, lineCount: 5),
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
                                    frameBuilder: thudoImageFrameBuilder(
                                      placeholder: Container(
                                        color: scheme.surfaceContainerHighest,
                                      ),
                                    ),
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
                                              crossAxisAlignment: WrapCrossAlignment.center,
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
                          crossAxisAlignment: WrapCrossAlignment.center,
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
                            style: theme.textTheme.bodyMedium?.copyWith(
                              height: 1.6,
                              letterSpacing: 0.1,
                            ),
                          ),
                        ],
                      ],
                    );
                  },
                ),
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
  List<_MailFolder> _folders = const [];
  int _selectedFid = 1;
  bool _loadingMessages = false;
  List<_MailMessageSummary> _messages = const [];
  _MailMessageDetail? _detail;
  bool _loadingDetail = false;
  _MailUserProfileResult? _profile;
  String? _profileError;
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

  List<_MailMessageSummary> get _filteredMessages {
    final query = _mailSearchQuery.trim().toLowerCase();
    return _messages.where((msg) {
      if (_unreadOnly && !msg.unread) return false;
      if (query.isEmpty) return true;
      return msg.subject.toLowerCase().contains(query) ||
          msg.from.toLowerCase().contains(query) ||
          (msg.snippet ?? '').toLowerCase().contains(query);
    }).toList();
  }

  bool _isPlaceholderMailText(String text) {
    final compact = text.replaceAll(RegExp(r'\s+'), '').toLowerCase();
    if (compact.isEmpty) return true;
    return compact == '请使用html模式阅读' ||
        compact == '请使用html方式阅读' ||
        compact == '请使用html格式阅读' ||
        compact == '请用html模式阅读' ||
        compact == '请切换至html模式阅读' ||
        compact == 'pleaseviewthisemailinhtmlmode' ||
        compact == 'pleaseusehtmlmodetoread' ||
        (compact.length <= 48 && compact.contains('请使用html模式阅读'));
  }

  String _resolveMailSender(_MailMessageDetail detail) {
    final direct = detail.from.trim();
    if (direct.isNotEmpty) return direct;
    for (final msg in _messages) {
      if (msg.id == detail.id && msg.from.trim().isNotEmpty) {
        return msg.from.trim();
      }
    }

    return '未知发件人';
  }

  String _resolveMailBody(_MailMessageDetail detail) {
    final text = (detail.textBody ?? '').trim();
    if (text.isNotEmpty && !_isPlaceholderMailText(text)) return text;
    final html = (detail.htmlBody ?? '').trim();
    if (html.isNotEmpty) {
      final cleaned = cleanHtmlToReadableText(html);
      if (cleaned.isNotEmpty) return cleaned;
    }
    if (text.isNotEmpty) return text;
    return '(无正文内容)';
  }

  Future<void> _loadProfile() async {
    if (mounted && _profileError != null) {
      setState(() => _profileError = null);
    }
    try {
      final client = await ref.read(thuKitClientProvider.future);
      if (!mounted) return;
      final raw = await ThuKitFailure.guard(() => client.mail.userAttrs());
      if (!mounted) return;
      setState(
        () {
          _profile = _MailUserProfileResult(
            email: _p2OptStr(raw['email']),
            displayName: _p2OptStr(raw['display_name'] ?? raw['displayName']),
            generatedAt: DateTime.now().toUtc().toIso8601String(),
            source: 'live',
            status: 'ready',
          );
          _profileError = null;
        },
      );
    } on Object catch (error) {
      if (!mounted) return;
      setState(() {
        _profileError = '读取邮箱账户信息失败：${thuKitErrorMessage(error)}';
      });
    }
  }

  Future<void> _loadFolders() async {
    setState(() {
      _loadingFolders = true;
      _error = null;
    });
    try {
      final client = await ref.read(thuKitClientProvider.future);
      if (!mounted) return;
      final rawFolders = await ThuKitFailure.guard(
        () => client.mail.folders(),
      );
      if (!mounted) return;
      final folders = rawFolders
          .map(_parseMailFolderJson)
          .toList(growable: false);
      setState(() {
        _loadingFolders = false;
        _folders = folders;
        _error = null;
        if (_folders.isNotEmpty) {
          _selectedFid = _folders.first.id;
        }
      });
      await _loadMessages(_selectedFid);
    } on Object catch (e) {
      if (!mounted) return;
      setState(() {
        _loadingFolders = false;
        _error = '读取邮箱目录失败：${thuKitErrorMessage(e)}';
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
    try {
      final client = await ref.read(thuKitClientProvider.future);
      if (!mounted) return;
      final raw = await ThuKitFailure.guard(
        () => client.mail.messages(folderId: fid, start: 0, limit: 30),
      );
      if (!mounted) return;
      final rawMessages = raw['messages'];
      final messages = rawMessages is List<dynamic>
          ? rawMessages
                .whereType<Map>()
                .map(
                  (m) => _parseMailMessageSummaryJson(
                    Map<String, dynamic>.from(m),
                    fallbackFolderId: fid,
                  ),
                )
                .toList(growable: false)
          : const <_MailMessageSummary>[];
      setState(() {
        _loadingMessages = false;
        _messages = messages;
        _error = null;
      });
    } on Object catch (e) {
      if (!mounted) return;
      setState(() {
        _loadingMessages = false;
        _error = '读取邮件列表失败：${thuKitErrorMessage(e)}';
      });
    }
  }

  Future<void> _openMessage(_MailMessageSummary msg) async {
    setState(() {
      _loadingDetail = true;
      _error = null;
    });
    try {
      final client = await ref.read(thuKitClientProvider.future);
      if (!mounted) return;
      final raw = await ThuKitFailure.guard(
        () => client.mail.readMessage(messageId: msg.id),
      );
      if (!mounted) return;
      setState(() {
        _loadingDetail = false;
        _detail = _parseMailMessageDetailJson(raw, fallbackId: msg.id);
        _error = null;
      });
    } on Object catch (e) {
      if (!mounted) return;
      setState(() {
        _loadingDetail = false;
        _error = '读取邮件正文失败：${thuKitErrorMessage(e)}';
      });
    }
  }

  _MailMessageSummary? _findSummaryById(String mid) {
    for (final msg in _messages) {
      if (msg.id == mid) return msg;
    }
    return null;
  }

  Future<void> _toggleMailRead(_MailMessageSummary msg) async {
    if (_mutatingMailIds.contains(msg.id)) return;
    final markAsRead = msg.unread;
    setState(() => _mutatingMailIds.add(msg.id));
    try {
      final client = await ref.read(thuKitClientProvider.future);
      if (!mounted) return;
      await ThuKitFailure.guard(
        () => client.mail.markRead(mids: [msg.id], read: markAsRead),
      );
      if (!mounted) return;
      ServiceDataSyncBus.instance.notifyUpdated('campus_mail');
      setState(() {
        _messages = [
          for (final item in _messages)
            if (item.id == msg.id)
              _MailMessageSummary(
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
              _MailFolder(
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
    } on Object catch (e) {
      if (!mounted) return;
      showThudoToast(context, '标记失败：${thuKitErrorMessage(e)}', isError: true);
    } finally {
      if (mounted) {
        setState(() => _mutatingMailIds.remove(msg.id));
      }
    }
  }

  Future<void> _toggleMailFlagged(_MailMessageSummary msg) async {
    if (_mutatingMailIds.contains(msg.id)) return;
    final nextFlagged = !msg.flagged;
    setState(() => _mutatingMailIds.add(msg.id));
    try {
      final client = await ref.read(thuKitClientProvider.future);
      if (!mounted) return;
      await ThuKitFailure.guard(
        () => client.mail.markFlagged(
          mids: [msg.id],
          flagged: nextFlagged,
        ),
      );
      if (!mounted) return;
      setState(() {
        _messages = [
          for (final item in _messages)
            if (item.id == msg.id)
              _MailMessageSummary(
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
    } on Object catch (e) {
      if (!mounted) return;
      showThudoToast(
        context,
        '标星操作失败：${thuKitErrorMessage(e)}',
        isError: true,
      );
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
    final hasProfileError = !hasIdentity && _profileError != null;
    if (!hasIdentity && _folders.isEmpty && !hasProfileError) return null;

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
            if (hasProfileError)
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.warning_amber_rounded,
                    size: 15,
                    color: scheme.error,
                  ),
                  const SizedBox(width: 6),
                  Flexible(
                    child: Text(
                      _profileError!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: scheme.error,
                      ),
                    ),
                  ),
                  const SizedBox(width: 4),
                  ThudoButton(
                    variant: FButtonVariant.ghost,
                    size: FButtonSizeVariant.sm,
                    onPress: () => unawaited(_loadProfile()),
                    child: const Text('重试'),
                  ),
                ],
              ),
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

  String _formatMailBodyForReading(_MailMessageDetail detail) {
    final raw = _resolveMailBody(detail).replaceAll('\r\n', '\n');
    return raw.replaceAll(RegExp(r'\n{3,}'), '\n\n').trim();
  }

  Widget _buildMailSearchAndFilterBar(
    BuildContext context, {
    required bool compact,
  }) {
    if (compact) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ThudoTextField(
            controller: _mailSearchController,
            hint: '搜索邮件主题、发件人…',
            prefixIcon: const Icon(Icons.search_rounded, size: 18),
            onChanged: (value) => setState(() => _mailSearchQuery = value),
          ),
          const SizedBox(height: 6),
          Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 6,
            runSpacing: 6,
            children: [
              ThudoFilterPill(
                label: '全部',
                selected: !_unreadOnly,
                expand: false,
                onPressed: () => setState(() => _unreadOnly = false),
              ),
              ThudoFilterPill(
                label: '未读',
                selected: _unreadOnly,
                expand: false,
                onPressed: () => setState(() => _unreadOnly = true),
              ),
            ],
          ),
        ],
      );
    }
    return Row(
      children: [
        Expanded(
          child: ThudoTextField(
            controller: _mailSearchController,
            hint: '搜索邮件主题、发件人…',
            prefixIcon: const Icon(Icons.search_rounded, size: 18),
            onChanged: (value) => setState(() => _mailSearchQuery = value),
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
    );
  }

  Widget _buildMailListPane(
    BuildContext context, {
    required List<_MailMessageSummary> filteredMessages,
    required bool splitMode,
  }) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    if (_loadingMessages && _messages.isEmpty) {
      return const SingleChildScrollView(
        child: ThudoListSkeleton(itemCount: 5, dense: true),
      );
    }
    if (filteredMessages.isEmpty) {
      return Center(
        child: Text(
          _messages.isEmpty ? '该文件夹暂无邮件' : '没有符合筛选条件的邮件',
          style: theme.textTheme.bodyMedium?.copyWith(
            color: scheme.onSurfaceVariant,
          ),
        ),
      );
    }
    return ListView.separated(
      itemCount: filteredMessages.length,
      separatorBuilder: (_, _) => SizedBox(height: splitMode ? 6 : 8),
      itemBuilder: (context, i) {
        final msg = filteredMessages[i];
        final tokens = ThudoThemeExtension.of(context);
        final mutating = _mutatingMailIds.contains(msg.id);
        final receivedAt = (msg.receivedAt ?? '').trim();
        final senderLabel = _extractSenderDisplayName(msg.from);
        final isSelected = splitMode && _detail?.id == msg.id;
        return ThudoSurface(
          tone: isSelected || msg.unread
              ? ThudoSurfaceTone.raised
              : ThudoSurfaceTone.subtle,
          radius: 12,
          borderColor: isSelected
              ? scheme.primary.withValues(alpha: 0.55)
              : null,
          leadingAccentColor: isSelected
              ? scheme.primary
              : msg.unread
              ? scheme.primary
              : msg.flagged
              ? tokens.warning
              : null,
          leadingAccentWidth: isSelected ? 3.0 : 2.5,
          padding: splitMode
              ? const EdgeInsets.fromLTRB(11, 8, 6, 8)
              : const EdgeInsets.fromLTRB(14, 10, 8, 10),
          onTap: () => unawaited(_openMessage(msg)),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              _buildSenderMonogramAvatar(
                context,
                from: msg.from,
                size: splitMode ? 32 : 38,
              ),
              SizedBox(width: splitMode ? 9 : 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        if (msg.unread) ...[
                          ThudoPulseDot(
                            color: scheme.primary,
                            size: 6,
                            animate: false,
                          ),
                          const SizedBox(width: 4),
                        ],
                        Expanded(
                          child: Text(
                            msg.subject.isEmpty ? '(无主题)' : msg.subject,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.titleSmall?.copyWith(
                              fontWeight: msg.unread || isSelected
                                  ? FontWeight.w700
                                  : FontWeight.w500,
                            ),
                          ),
                        ),
                        if (receivedAt.isNotEmpty) ...[
                          const SizedBox(width: 6),
                          Text(
                            receivedAt,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: _tabularStyle(
                              theme.textTheme.labelSmall,
                              color: msg.unread
                                  ? scheme.primary
                                  : scheme.onSurfaceVariant,
                              fontWeight: msg.unread
                                  ? FontWeight.w600
                                  : FontWeight.w400,
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 3),
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          senderLabel,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                        if (msg.hasAttachments)
                          const ThudoStatusPill(
                            icon: Icons.attach_file_rounded,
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
              const SizedBox(width: 2),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  ThudoIconButton(
                    tooltip: msg.unread ? '标为已读' : '标为未读',
                    onPressed: mutating
                        ? null
                        : () => unawaited(_toggleMailRead(msg)),
                    icon: Icon(
                      msg.unread
                          ? Icons.mark_email_read_outlined
                          : Icons.mark_email_unread_outlined,
                      size: 17,
                    ),
                  ),
                  ThudoIconButton(
                    tooltip: msg.flagged ? '取消标星' : '标星',
                    onPressed: mutating
                        ? null
                        : () => unawaited(_toggleMailFlagged(msg)),
                    icon: Icon(
                      msg.flagged
                          ? Icons.star_rounded
                          : Icons.star_border_rounded,
                      size: 17,
                      color: msg.flagged ? Colors.amber.shade700 : null,
                    ),
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildMailDetailPane(
    BuildContext context, {
    required _MailMessageSummary? detailSummary,
    required bool showBackButton,
  }) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    if (_loadingDetail && _detail == null) {
      return const SingleChildScrollView(
        child: ThudoDetailDialogSkeleton(minHeight: 240, lineCount: 6),
      );
    }
    final detail = _detail;
    if (detail == null) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.mark_email_read_outlined,
              size: 36,
              color: scheme.onSurfaceVariant.withValues(alpha: 0.45),
            ),
            const SizedBox(height: 10),
            Text(
              '选择左侧邮件以阅读正文',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      );
    }

    final tokens = ThudoThemeExtension.of(context);
    final isUnread = detailSummary?.unread ?? false;
    final isFlagged = detailSummary?.flagged ?? false;
    final folderName = _selectedFolderName;
    final receivedAt = (detail.receivedAt ?? '').trim();
    final formattedBody = _formatMailBodyForReading(detail);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (showBackButton || detailSummary != null)
          Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            runSpacing: 8,
            children: [
              if (showBackButton)
                ThudoButton(
                  variant: FButtonVariant.ghost,
                  size: FButtonSizeVariant.sm,
                  mainAxisSize: MainAxisSize.min,
                  onPress: () => setState(() => _detail = null),
                  prefix: const Icon(Icons.arrow_back, size: 16),
                  child: const Text('返回邮件列表'),
                ),
              if (detailSummary != null) ...[
                ThudoButton(
                  variant: FButtonVariant.ghost,
                  size: FButtonSizeVariant.sm,
                  mainAxisSize: MainAxisSize.min,
                  onPress: _mutatingMailIds.contains(detailSummary.id)
                      ? null
                      : () => unawaited(_toggleMailRead(detailSummary)),
                  prefix: Icon(
                    detailSummary.unread
                        ? Icons.mark_email_read_outlined
                        : Icons.mark_email_unread_outlined,
                    size: 16,
                  ),
                  child: Text(detailSummary.unread ? '标为已读' : '标为未读'),
                ),
                ThudoButton(
                  variant: FButtonVariant.ghost,
                  size: FButtonSizeVariant.sm,
                  mainAxisSize: MainAxisSize.min,
                  onPress: _mutatingMailIds.contains(detailSummary.id)
                      ? null
                      : () => unawaited(_toggleMailFlagged(detailSummary)),
                  prefix: Icon(
                    detailSummary.flagged
                        ? Icons.star_rounded
                        : Icons.star_border_rounded,
                    size: 16,
                    color: detailSummary.flagged ? Colors.amber.shade700 : null,
                  ),
                  child: Text(detailSummary.flagged ? '取消标星' : '标星'),
                ),
              ],
            ],
          ),
        const SizedBox(height: 6),
        ThudoSurface(
          tone: ThudoSurfaceTone.subtle,
          radius: 12,
          leadingAccentColor: isUnread
              ? scheme.primary
              : isFlagged
              ? tokens.warning
              : tokens.info,
          padding: const EdgeInsets.fromLTRB(14, 11, 12, 11),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildSenderMonogramAvatar(context, from: _resolveMailSender(detail), size: 38),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        if (isUnread) ...[
                          ThudoPulseDot(
                            color: scheme.primary,
                            size: 6,
                            animate: false,
                          ),
                          const SizedBox(width: 4),
                        ],
                        Expanded(
                          child: Text(
                            detail.subject,
                            style: theme.textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.w600,
                              height: 1.3,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '发件人：${_resolveMailSender(detail)}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        if (folderName != null)
                          ThudoStatusPill(
                            icon: Icons.folder_outlined,
                            label: folderName,
                            tone: ThudoStatusTone.neutral,
                            compact: true,
                          ),
                        if (isUnread)
                          const ThudoStatusPill(
                            icon: Icons.mark_email_unread_outlined,
                            label: '未读',
                            tone: ThudoStatusTone.primary,
                            compact: true,
                          ),
                        if (isFlagged)
                          const ThudoStatusPill(
                            icon: Icons.star_rounded,
                            label: '已标星',
                            tone: ThudoStatusTone.warning,
                            compact: true,
                          ),
                        if (detail.attachments.isNotEmpty)
                          ThudoStatusPill(
                            icon: Icons.attach_file_rounded,
                            label: '附件 ${detail.attachments.length}',
                            tone: ThudoStatusTone.info,
                            compact: true,
                          ),
                        if (receivedAt.isNotEmpty)
                          Text(
                            receivedAt,
                            style: _tabularStyle(
                              theme.textTheme.labelSmall,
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
        ),
        if (detail.attachments.isNotEmpty) ...[
          const SizedBox(height: 8),
          ThudoSurface(
            tone: ThudoSurfaceTone.subtle,
            radius: 12,
            leadingAccentColor: tokens.info,
            padding: const EdgeInsets.fromLTRB(14, 9, 10, 9),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    ThudoStatusPill(
                      icon: Icons.attach_file_rounded,
                      label: '附件（${detail.attachments.length}）',
                      tone: ThudoStatusTone.info,
                      compact: true,
                    ),
                    const Spacer(),
                    Flexible(
                      child: Text(
                        '如需下载请点击右上角网页邮箱',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Wrap(
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final att in detail.attachments)
                      Builder(
                        builder: (context) {
                          final attAccent = _cloudFileAccentColor(
                            context,
                            att.filename,
                          );
                          return Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 9,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: scheme.surface,
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(color: scheme.outlineVariant),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  _cloudFileIcon(att.filename),
                                  size: 14,
                                  color: attAccent,
                                ),
                                const SizedBox(width: 6),
                                ConstrainedBox(
                                  constraints: const BoxConstraints(
                                    maxWidth: 180,
                                  ),
                                  child: Text(
                                    att.filename.isEmpty
                                        ? '未命名附件'
                                        : att.filename,
                                    overflow: TextOverflow.ellipsis,
                                    style: theme.textTheme.bodySmall?.copyWith(
                                      fontWeight: FontWeight.w500,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 6),
                                Text(
                                  '${_formatBytes(att.sizeBytes)} · ${att.inline ? '内嵌' : '可网页下载'}',
                                  style: _tabularStyle(
                                    theme.textTheme.labelSmall,
                                    color: scheme.onSurfaceVariant,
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
        const SizedBox(height: 10),
        Expanded(
          child: ThudoSurface(
            tone: ThudoSurfaceTone.subtle,
            radius: 12,
            padding: const EdgeInsets.fromLTRB(18, 16, 18, 20),
            child: SingleChildScrollView(
              child: SelectableText(
                formattedBody,
                style: theme.textTheme.bodyMedium?.copyWith(
                  height: 1.65,
                  letterSpacing: 0.15,
                  color: scheme.onSurface,
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final profileSummary = _buildProfileSummaryBar(context);
    final detailSummary =
        _detail != null ? _findSummaryById(_detail!.id) : null;
    final filteredMessages = _filteredMessages;
    final viewport = MediaQuery.sizeOf(context);
    final dialogWidth = (viewport.width - 48).clamp(320.0, 920.0);
    final dialogHeight = (viewport.height - 120).clamp(380.0, 640.0);
    final useSplitPane = dialogWidth >= 760;

    return ThudoDialog(
      constraints: BoxConstraints(minWidth: 320, maxWidth: dialogWidth + 40),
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
        width: dialogWidth,
        height: dialogHeight,
        child: _loadingFolders && _folders.isEmpty
            ? const SingleChildScrollView(
                child: ThudoSplitPaneSkeleton(wideBreakpoint: 760),
              )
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
                    Wrap(
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        for (final folder in _folders)
                          ThudoFilterPill(
                            label: folder.unreadCount > BigInt.zero
                                ? '${folder.name} (${folder.unreadCount})'
                                : folder.name,
                            selected: _selectedFid == folder.id,
                            expand: false,
                            onPressed: () =>
                                unawaited(_loadMessages(folder.id)),
                          ),
                      ],
                    ),
                  if (!useSplitPane && _detail == null) ...[
                    const SizedBox(height: 10),
                    _buildMailSearchAndFilterBar(context, compact: false),
                  ],
                  const SizedBox(height: 6),
                  ThudoFixedProgressSlot(
                    active:
                        (_loadingFolders && _folders.isNotEmpty) ||
                        (_loadingMessages && _messages.isNotEmpty) ||
                        (_loadingDetail && _detail != null),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  const SizedBox(height: 4),
                  Expanded(
                    child: useSplitPane
                        ? Row(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              SizedBox(
                                width: 320,
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    _buildMailSearchAndFilterBar(
                                      context,
                                      compact: true,
                                    ),
                                    const SizedBox(height: 8),
                                    Expanded(
                                      child: _buildMailListPane(
                                        context,
                                        filteredMessages: filteredMessages,
                                        splitMode: true,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                ),
                                child: VerticalDivider(
                                  width: 1,
                                  thickness: 1,
                                  color: scheme.outlineVariant.withValues(
                                    alpha: 0.65,
                                  ),
                                ),
                              ),
                              Expanded(
                                child: _buildMailDetailPane(
                                  context,
                                  detailSummary: detailSummary,
                                  showBackButton: false,
                                ),
                              ),
                            ],
                          )
                        : ThudoAnimatedSwitcher(
                            slideOffset: (_detail != null || _loadingDetail)
                                ? const Offset(0.04, 0)
                                : const Offset(-0.04, 0),
                            alignment: Alignment.topCenter,
                            child: _detail != null || _loadingDetail
                                ? SizedBox.expand(
                                    key: const ValueKey<String>(
                                      'mail-detail-pane',
                                    ),
                                    child: _buildMailDetailPane(
                                      context,
                                      detailSummary: detailSummary,
                                      showBackButton: true,
                                    ),
                                  )
                                : SizedBox.expand(
                                    key: const ValueKey<String>(
                                      'mail-list-pane',
                                    ),
                                    child: _buildMailListPane(
                                      context,
                                      filteredMessages: filteredMessages,
                                      splitMode: false,
                                    ),
                                  ),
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

@visibleForTesting
HallEventDetailData parseHallEventDetailJson(
  Map<String, dynamic> m, {
  String fallbackId = '',
  String fallbackTitle = '',
}) {
  return HallEventDetailData(
    id: (m['id'] ?? fallbackId).toString(),
    title: (m['title'] ?? fallbackTitle).toString(),
    showTime: (m['show_time'] ?? m['showTime'] ?? '').toString(),
    venue: (m['venue'] ?? '').toString(),
    ticketPrice: _p2OptStr(m['ticket_price'] ?? m['ticketPrice']),
    saleTime: _p2OptStr(m['sale_time'] ?? m['saleTime']),
    ticketStatus: (m['status'] ?? m['ticket_status'] ?? m['ticketStatus'] ?? '')
        .toString(),
    warmNotice: _p2OptStr(m['warm_notice'] ?? m['warmNotice']),
    posterUrl: _p2OptStr(m['poster_url'] ?? m['posterUrl']),
    detailUrl: (m['detail_url'] ?? m['detailUrl'] ?? '').toString(),
    description: (m['description'] ?? '').toString(),
  );
}
BigInt _p2BigInt(Object? value, [BigInt? fallback]) {
  if (value is BigInt) return value;
  if (value is int) return BigInt.from(value);
  if (value is num) return BigInt.from(value.toInt());
  if (value != null) {
    final parsed = BigInt.tryParse(value.toString().trim());
    if (parsed != null) return parsed;
  }
  return fallback ?? BigInt.zero;
}

BigInt? _p2OptBigInt(Object? value) {
  if (value == null) return null;
  if (value is BigInt) return value;
  if (value is int) return BigInt.from(value);
  if (value is num) return BigInt.from(value.toInt());
  return BigInt.tryParse(value.toString().trim());
}

int? _p2OptInt(Object? value) {
  if (value == null) return null;
  if (value is int) return value;
  if (value is num) return value.toInt();
  return int.tryParse(value.toString().trim());
}

List<String> _p2StrList(Object? value) {
  if (value is! List<dynamic>) return const <String>[];
  return value.map((e) => e.toString()).toList(growable: false);
}


_CloudLibrary _parseCloudLibraryJson(Map<String, dynamic> m) {
  return _CloudLibrary(
    id: (m['id'] ?? '').toString(),
    name: (m['name'] ?? '').toString(),
    owner: (m['owner'] ?? '').toString(),
    ownerName: _p2OptStr(m['owner_name'] ?? m['ownerName']),
    size: _p2BigInt(m['size']),
    mtime: _p2OptInt(m['mtime']) ?? 0,
    permission: (m['permission'] ?? 'r').toString(),
    encrypted: m['encrypted'] == true,
    repoType: (m['repo_type'] ?? m['repoType'] ?? 'repo').toString(),
  );
}

_CloudDirEntry _parseCloudDirEntryJson(Map<String, dynamic> m) {
  return _CloudDirEntry(
    id: (m['id'] ?? '').toString(),
    name: (m['name'] ?? '').toString(),
    entryType: (m['entry_type'] ?? m['entryType'] ?? m['type'] ?? 'file')
        .toString(),
    size: _p2OptBigInt(m['size']),
    mtime: _p2OptInt(m['mtime']) ?? 0,
    permission: _p2OptStr(m['permission']),
    modifierName: _p2OptStr(m['modifier_name'] ?? m['modifierName']),
    parentDir: _p2OptStr(m['parent_dir'] ?? m['parentDir']),
  );
}

_CloudSearchHit _parseCloudSearchHitJson(Map<String, dynamic> m) {
  final rawMtime = _p2OptInt(m['mtime']);
  return _CloudSearchHit(
    repoId: (m['repo_id'] ?? m['repoId'] ?? '').toString(),
    repoName: _p2OptStr(m['repo_name'] ?? m['repoName']),
    fullpath: (m['fullpath'] ?? m['path'] ?? '').toString(),
    name: (m['name'] ?? '').toString(),
    isDir: m['is_dir'] == true || m['isDir'] == true,
    size: _p2OptBigInt(m['size']),
    mtime: rawMtime,
    contentHighlight: _p2OptStr(m['content_highlight'] ?? m['contentHighlight']),
  );
}

_CloudShareLink _parseCloudShareLinkJson(Map<String, dynamic> m) {
  final rawPerms = m['permissions'];
  final perms = rawPerms is Map
      ? Map<String, dynamic>.from(rawPerms)
      : const <String, dynamic>{};
  return _CloudShareLink(
    token: (m['token'] ?? '').toString(),
    link: (m['link'] ?? '').toString(),
    repoId: (m['repo_id'] ?? m['repoId'] ?? '').toString(),
    repoName: _p2OptStr(m['repo_name'] ?? m['repoName']),
    path: (m['path'] ?? '').toString(),
    objName: _p2OptStr(m['obj_name'] ?? m['objName']),
    isDir: m['is_dir'] == true || m['isDir'] == true,
    isExpired: m['is_expired'] == true || m['isExpired'] == true,
    expireDate: _p2OptStr(m['expire_date'] ?? m['expireDate']),
    ctime: _p2OptStr(m['ctime']),
    viewCnt: _p2BigInt(m['view_cnt'] ?? m['viewCnt']),
    username: _p2OptStr(m['username']),
    permissions: _CloudSharePermissions(
      canEdit: perms['can_edit'] == true || perms['canEdit'] == true,
      canDownload: perms['can_download'] != false && perms['canDownload'] != false,
      canUpload: perms['can_upload'] == true || perms['canUpload'] == true,
    ),
  );
}

_MailFolder _parseMailFolderJson(Map<String, dynamic> m) {
  return _MailFolder(
    id: _p2OptInt(m['id']) ?? 1,
    name: (m['name'] ?? '').toString(),
    parentId: _p2OptInt(m['parent_id'] ?? m['parentId']),
    messageCount: _p2BigInt(m['message_count'] ?? m['messageCount']),
    unreadCount: _p2BigInt(m['unread_count'] ?? m['unreadCount']),
    sizeBytes: _p2BigInt(m['size_bytes'] ?? m['sizeBytes']),
  );
}

_MailMessageSummary _parseMailMessageSummaryJson(
  Map<String, dynamic> m, {
  required int fallbackFolderId,
}) {
  return _MailMessageSummary(
    id: (m['id'] ?? '').toString(),
    folderId: _p2OptInt(m['folder_id'] ?? m['folderId']) ?? fallbackFolderId,
    subject: (m['subject'] ?? '').toString(),
    from: (m['from'] ?? '').toString(),
    to: _p2StrList(m['to']),
    receivedAt: _p2OptStr(m['received_at'] ?? m['receivedAt']),
    sentAt: _p2OptStr(m['sent_at'] ?? m['sentAt']),
    sizeBytes: _p2BigInt(m['size_bytes'] ?? m['sizeBytes']),
    unread: m['unread'] == true,
    flagged: m['flagged'] == true,
    hasAttachments: m['has_attachments'] == true || m['hasAttachments'] == true,
    snippet: _p2OptStr(m['snippet']),
  );
}

_MailMessageDetail _parseMailMessageDetailJson(
  Map<String, dynamic> m, {
  required String fallbackId,
}) {
  final rawAttachments = m['attachments'];
  final attachments = <_MailAttachment>[];
  if (rawAttachments is List<dynamic>) {
    for (final item in rawAttachments) {
      if (item is! Map) continue;
      final a = Map<String, dynamic>.from(item);
      attachments.add(
        _MailAttachment(
          partId: (a['part_id'] ?? a['partId'] ?? '').toString(),
          filename: (a['filename'] ?? '').toString(),
          contentType: _p2OptStr(a['content_type'] ?? a['contentType']),
          sizeBytes: _p2BigInt(a['size_bytes'] ?? a['sizeBytes']),
          inline: a['inline'] == true,
        ),
      );
    }
  }
  return _MailMessageDetail(
    id: _p2OptStr(m['id']) ?? fallbackId,
    folderId: _p2OptInt(m['folder_id'] ?? m['folderId']),
    subject: (m['subject'] ?? '').toString(),
    from: (m['from'] ?? '').toString(),
    to: _p2StrList(m['to']),
    cc: _p2StrList(m['cc']),
    receivedAt: _p2OptStr(m['received_at'] ?? m['receivedAt']),
    sentAt: _p2OptStr(m['sent_at'] ?? m['sentAt']),
    textBody: _p2OptStr(m['text_body'] ?? m['textBody']),
    htmlBody: _p2OptStr(m['html_body'] ?? m['htmlBody']),
    attachments: attachments,
  );
}


class HallEventDetailData {
  const HallEventDetailData({
    required this.id,
    required this.title,
    required this.showTime,
    required this.venue,
    this.ticketPrice,
    this.saleTime,
    required this.ticketStatus,
    this.warmNotice,
    this.posterUrl,
    required this.detailUrl,
    required this.description,
  });

  final String id;
  final String title;
  final String showTime;
  final String venue;
  final String? ticketPrice;
  final String? saleTime;
  final String ticketStatus;
  final String? warmNotice;
  final String? posterUrl;
  final String detailUrl;
  final String description;
}

class _CareerJob {
  const _CareerJob({
    required this.id,
    required this.title,
    this.employer,
    required this.publishDate,
    this.scope,
    required this.detailUrl,
  });

  final String id;
  final String title;
  final String? employer;
  final String publishDate;
  final String? scope;
  final String detailUrl;
}

class _CloudLibrary {
  const _CloudLibrary({
    required this.id,
    required this.name,
    required this.owner,
    this.ownerName,
    required this.size,
    required this.mtime,
    required this.permission,
    required this.encrypted,
    required this.repoType,
  });

  final String id;
  final String name;
  final String owner;
  final String? ownerName;
  final BigInt size;
  final int mtime;
  final String permission;
  final bool encrypted;
  final String repoType;
}

class _CloudDirEntry {
  const _CloudDirEntry({
    required this.id,
    required this.name,
    required this.entryType,
    this.size,
    required this.mtime,
    this.permission,
    this.modifierName,
    this.parentDir,
  });

  final String id;
  final String name;
  final String entryType;
  final BigInt? size;
  final int mtime;
  final String? permission;
  final String? modifierName;
  final String? parentDir;
}

class _CloudSearchHit {
  const _CloudSearchHit({
    required this.repoId,
    this.repoName,
    required this.fullpath,
    required this.name,
    required this.isDir,
    this.size,
    this.mtime,
    this.contentHighlight,
  });

  final String repoId;
  final String? repoName;
  final String fullpath;
  final String name;
  final bool isDir;
  final BigInt? size;
  final int? mtime;
  final String? contentHighlight;
}

class _CloudSharePermissions {
  const _CloudSharePermissions({
    required this.canEdit,
    required this.canDownload,
    required this.canUpload,
  });

  final bool canEdit;
  final bool canDownload;
  final bool canUpload;
}

class _CloudShareLink {
  const _CloudShareLink({
    required this.token,
    required this.link,
    required this.repoId,
    this.repoName,
    required this.path,
    this.objName,
    required this.isDir,
    required this.isExpired,
    this.expireDate,
    this.ctime,
    required this.viewCnt,
    this.username,
    required this.permissions,
  });

  final String token;
  final String link;
  final String repoId;
  final String? repoName;
  final String path;
  final String? objName;
  final bool isDir;
  final bool isExpired;
  final String? expireDate;
  final String? ctime;
  final BigInt viewCnt;
  final String? username;
  final _CloudSharePermissions permissions;
}

class _MailUserProfileResult {
  const _MailUserProfileResult({
    this.email,
    this.displayName,
    required this.generatedAt,
    required this.source,
    required this.status,
  });

  final String? email;
  final String? displayName;
  final String generatedAt;
  final String source;
  final String status;
}

class _MailFolder {
  const _MailFolder({
    required this.id,
    required this.name,
    this.parentId,
    required this.messageCount,
    required this.unreadCount,
    required this.sizeBytes,
  });

  final int id;
  final String name;
  final int? parentId;
  final BigInt messageCount;
  final BigInt unreadCount;
  final BigInt sizeBytes;
}

class _MailMessageSummary {
  const _MailMessageSummary({
    required this.id,
    required this.folderId,
    required this.subject,
    required this.from,
    required this.to,
    this.receivedAt,
    this.sentAt,
    required this.sizeBytes,
    required this.unread,
    required this.flagged,
    required this.hasAttachments,
    this.snippet,
  });

  final String id;
  final int folderId;
  final String subject;
  final String from;
  final List<String> to;
  final String? receivedAt;
  final String? sentAt;
  final BigInt sizeBytes;
  final bool unread;
  final bool flagged;
  final bool hasAttachments;
  final String? snippet;
}

class _MailAttachment {
  const _MailAttachment({
    required this.partId,
    required this.filename,
    this.contentType,
    required this.sizeBytes,
    required this.inline,
  });

  final String partId;
  final String filename;
  final String? contentType;
  final BigInt sizeBytes;
  final bool inline;
}

class _MailMessageDetail {
  const _MailMessageDetail({
    required this.id,
    this.folderId,
    required this.subject,
    required this.from,
    required this.to,
    required this.cc,
    this.receivedAt,
    this.sentAt,
    this.textBody,
    this.htmlBody,
    required this.attachments,
  });

  final String id;
  final int? folderId;
  final String subject;
  final String from;
  final List<String> to;
  final List<String> cc;
  final String? receivedAt;
  final String? sentAt;
  final String? textBody;
  final String? htmlBody;
  final List<_MailAttachment> attachments;
}

class _BreadcrumbSegment extends StatelessWidget {
  const _BreadcrumbSegment({
    required this.label,
    required this.isCurrent,
    this.onTap,
  });

  final String label;
  final bool isCurrent;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final text = Text(
      label,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: theme.textTheme.titleSmall?.copyWith(
        fontWeight: isCurrent ? FontWeight.w700 : FontWeight.w500,
        color: isCurrent ? scheme.onSurface : scheme.onSurfaceVariant,
      ),
    );
    if (onTap == null) {
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
        child: text,
      );
    }
    return InkWell(
      borderRadius: BorderRadius.circular(6),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
        child: text,
      ),
    );
  }
}
