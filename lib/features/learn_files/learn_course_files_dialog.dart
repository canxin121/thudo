import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';

import 'package:thudo/core/core.dart' hide ThudoSurface, ThudoSurfaceTone;
import 'package:flutter/services.dart';
import 'package:file_selector/file_selector.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:thukit/learn.dart' as sdk;
import 'package:thukit/read.dart' as provenance;

import '../../data/thukit_failure.dart';
import '../../data/thukit_learn_read.dart';
import '../../state/thukit_learn_controller.dart';
import '../overview/widgets/overview_components.dart' hide ThudoStatusPill;
import '../services/widgets/service_feature_frame.dart';

/// Formats raw byte counts into human-readable `B / KB / MB / GB` labels.
String formatLearnFileBytes(BigInt bytes) {
  final value = bytes.toDouble();
  if (value < 1024) {
    return '${bytes.toInt()} B';
  }
  if (value < 1024 * 1024) {
    return '${(value / 1024).toStringAsFixed(1)} KB';
  }
  if (value < 1024 * 1024 * 1024) {
    return '${(value / (1024 * 1024)).toStringAsFixed(2)} MB';
  }
  return '${(value / (1024 * 1024 * 1024)).toStringAsFixed(2)} GB';
}

/// Normalizes a server-supplied size string such as `"1548291"` or
/// `"1548291 字节"` into human-readable units while preserving already
/// formatted strings like `"2 MB"`.
String? formatLearnFileSizeLabel(String? raw) {
  if (raw == null) return null;
  final trimmed = raw.trim();
  if (trimmed.isEmpty) return null;
  final rawBytesMatch = RegExp(
    r'^(\d+)\s*(?:字节|B|bytes?)?$',
    caseSensitive: false,
  ).firstMatch(trimmed);
  if (rawBytesMatch != null) {
    final parsed = BigInt.tryParse(rawBytesMatch.group(1)!);
    if (parsed != null) {
      return formatLearnFileBytes(parsed);
    }
  }
  return trimmed;
}

/// Maps a filename or extension to a distinct colored icon for Learn files
/// and attachments.
({IconData icon, Color color}) learnFileVisualStyle(
  String filename, {
  String? fileType,
}) {
  var ext = (fileType ?? '').trim().toLowerCase();
  if (ext.isEmpty) {
    final dot = filename.lastIndexOf('.');
    if (dot >= 0 && dot + 1 < filename.length) {
      ext = filename.substring(dot + 1).trim().toLowerCase();
    }
  }
  if (ext.startsWith('.')) ext = ext.substring(1);

  return switch (ext) {
    'pdf' => (icon: Icons.picture_as_pdf_rounded, color: const Color(0xFFDC2626)),
    'ppt' || 'pptx' || 'key' => (
      icon: Icons.slideshow_rounded,
      color: const Color(0xFFEA580C),
    ),
    'doc' || 'docx' || 'rtf' || 'odt' => (
      icon: Icons.description_rounded,
      color: const Color(0xFF2563EB),
    ),
    'xls' || 'xlsx' || 'csv' => (
      icon: Icons.table_chart_rounded,
      color: const Color(0xFF16A34A),
    ),
    'zip' || 'rar' || '7z' || 'tar' || 'gz' || 'bz2' || 'xz' => (
      icon: Icons.folder_zip_rounded,
      color: const Color(0xFFB45309),
    ),
    'mp4' || 'mov' || 'avi' || 'mkv' || 'webm' || 'flv' => (
      icon: Icons.video_file_rounded,
      color: const Color(0xFF7C3AED),
    ),
    'mp3' || 'wav' || 'flac' || 'm4a' || 'ogg' => (
      icon: Icons.audio_file_rounded,
      color: const Color(0xFFDB2777),
    ),
    'png' || 'jpg' || 'jpeg' || 'gif' || 'webp' || 'svg' || 'bmp' => (
      icon: Icons.image_rounded,
      color: const Color(0xFF0D9488),
    ),
    'dart' ||
    'py' ||
    'rs' ||
    'c' ||
    'cpp' ||
    'cc' ||
    'h' ||
    'hpp' ||
    'java' ||
    'js' ||
    'ts' ||
    'jsx' ||
    'tsx' ||
    'go' ||
    'sh' ||
    'json' ||
    'yaml' ||
    'yml' ||
    'xml' ||
    'html' ||
    'css' ||
    'sql' ||
    'ipynb' ||
    'tex' ||
    'md' => (
      icon: Icons.code_rounded,
      color: const Color(0xFF4F46E5),
    ),
    _ => (
      icon: Icons.insert_drive_file_outlined,
      color: const Color(0xFF64748B),
    ),
  };
}

/// Opens a locally saved file with the host desktop OS default application
/// without adding native plugin dependencies.
Future<bool> openSavedLearnFileOnDesktop(String filePath) async {
  if (kIsWeb || filePath.trim().isEmpty) return false;
  try {
    final String executable;
    final List<String> arguments;
    if (Platform.isLinux) {
      executable = 'xdg-open';
      arguments = [filePath];
    } else if (Platform.isMacOS) {
      executable = 'open';
      arguments = [filePath];
    } else if (Platform.isWindows) {
      executable = 'explorer';
      arguments = [filePath];
    } else {
      return false;
    }
    final result = await Process.run(executable, arguments);
    return result.exitCode == 0;
  } on Object {
    return false;
  }
}

({String id, String title, String? code, sdk.LearnCourseReference? reference})
_extractFileCourseMeta(Object course) {
  if (course is sdk.LearnCourse) {
    return (
      id: course.code ?? course.title,
      title: course.title,
      code: course.code,
      reference: course.reference,
    );
  }
  final dynamic raw = course;
  String? tryStr(String? Function() fn) {
    try {
      return fn();
    } on Object {
      return null;
    }
  }
  final id = tryStr(() => raw.courseId as String?) ?? '';
  final title = tryStr(() => raw.title as String?) ?? '';
  final code = tryStr(() => raw.courseCode as String?) ??
      tryStr(() => raw.code as String?);
  return (id: id, title: title, code: code, reference: null);
}

String _fileKey(sdk.LearnCourseFile file) =>
    '${file.title}::${file.suggestedFilename}';

/// One selected course's live, read-only file metadata. Rust retains file IDs,
/// download routes, authentication, and the full-response limit check.
class LearnCourseFilesDialog extends ConsumerStatefulWidget {
  const LearnCourseFilesDialog({
    super.key,
    required this.course,
    this.gateway,
    required this.onSessionExpired,
    this.onRequestError,
    this.savePathPicker,
    this.fileOpener,
    this.embedded = false,
  });

  /// Accepts [sdk.LearnCourse] or legacy LearnCourseDto until Wave 3.
  final Object course;

  /// Deprecated: retained only for call-site compatibility until Wave 3.
  final Object? gateway;
  final VoidCallback onSessionExpired;
  final void Function(Object error)? onRequestError;

  /// Override only for deterministic widget tests; production uses the OS dialog.
  final Future<String?> Function(String suggestedName)? savePathPicker;

  /// Override only for deterministic widget tests; production uses desktop OS open.
  final Future<bool> Function(String filePath)? fileOpener;
  final bool embedded;

  @override
  ConsumerState<LearnCourseFilesDialog> createState() =>
      _LearnCourseFilesDialogState();
}

class _LearnCourseFilesDialogState
    extends ConsumerState<LearnCourseFilesDialog> {
  sdk.LearnCourseFiles? _result;
  sdk.LearnCourseFileCategories? _categories;
  sdk.LearnCourseReference? _resolvedCourseRef;
  String? _error;
  String? _categoryError;
  String? _downloadNotice;
  String? _downloadError;
  String? _downloadingFileId;
  String? _lastSavedFilePath;
  bool _loading = true;
  bool _switchingCourse = false;
  bool _categoriesLoading = false;
  String? _selectedCategory;
  bool _onlyNewFiles = false;
  final TextEditingController _searchCtrl = TextEditingController();
  String _searchQuery = '';
  final Set<String> _downloadedFileIds = <String>{};
  int _generation = 0;
  int _categoryGeneration = 0;
  int _downloadGeneration = 0;

  @override
  void initState() {
    super.initState();
    unawaited(Future<void>.microtask(_load));
  }

  String get _courseTitle => _extractFileCourseMeta(widget.course).title;
  String get _courseId => _extractFileCourseMeta(widget.course).id;

  String get _courseWebViewTarget {
    final courseRef =
        _resolvedCourseRef ?? _extractFileCourseMeta(widget.course).reference;
    if (courseRef != null) {
      final token = sdk.LearnClient.courseWebViewToken(courseRef);
      if (token != null && token.isNotEmpty) return token;
    }
    return _courseId;
  }

  Future<sdk.LearnCourseReference> _resolveCourseReference(
    ThuKitLearnRead read, {
    bool forceLookup = false,
  }) async {
    final meta = _extractFileCourseMeta(widget.course);
    if (!forceLookup && meta.reference != null) {
      _resolvedCourseRef = meta.reference!;
      return meta.reference!;
    }
    if (!forceLookup && _resolvedCourseRef != null) return _resolvedCourseRef!;
    final catalog = (await read.courses()).data;
    final titleTrim = meta.title.trim();
    final codeTrim = meta.code?.trim();
    for (final c in catalog.courses) {
      if (codeTrim != null &&
          codeTrim.isNotEmpty &&
          c.code?.trim() == codeTrim &&
          c.title.trim() == titleTrim) {
        _resolvedCourseRef = c.reference;
        return c.reference;
      }
    }
    for (final c in catalog.courses) {
      if (c.title.trim() == titleTrim) {
        _resolvedCourseRef = c.reference;
        return c.reference;
      }
    }
    if (catalog.courses.length == 1) {
      _resolvedCourseRef = catalog.courses.first.reference;
      return catalog.courses.first.reference;
    }
    throw StateError('课程不在当前真实课程列表中');
  }

  @override
  void didUpdateWidget(covariant LearnCourseFilesDialog oldWidget) {
    super.didUpdateWidget(oldWidget);
    final oldMeta = _extractFileCourseMeta(oldWidget.course);
    final newMeta = _extractFileCourseMeta(widget.course);
    if (oldMeta.id != newMeta.id ||
        oldMeta.title != newMeta.title ||
        oldMeta.reference != newMeta.reference) {
      _resolvedCourseRef = null;
      _searchCtrl.clear();
      _searchQuery = '';
      _onlyNewFiles = false;
      unawaited(_load(switchingCourse: true));
    }
  }

  @override
  void dispose() {
    _generation++;
    _categoryGeneration++;
    _downloadGeneration++;
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _load({bool switchingCourse = false}) async {
    final generation = ++_generation;
    _downloadGeneration++;
    setState(() {
      _loading = true;
      _switchingCourse = switchingCourse;
      _error = null;
      _categoryError = null;
      if (switchingCourse) {
        _selectedCategory = null;
      }
      _downloadNotice = null;
      _downloadError = null;
      _downloadingFileId = null;
      _lastSavedFilePath = null;
    });
    try {
      final read = await ref.read(thuKitLearnReadProvider.future);
      var courseRef = await _resolveCourseReference(read);
      if (!mounted || generation != _generation) return;
      // Resolve the course handle once before loading files and categories concurrently.
      unawaited(
        _loadCategories(
          resetSelection: switchingCourse,
          read: read,
          courseRef: courseRef,
        ),
      );
      provenance.ReadResult<sdk.LearnCourseFiles> readResult;
      try {
        readResult = await read.files(courseRef);
      } on ThuKitFailure catch (error) {
        if (error.code != 'context_mismatch') rethrow;
        _resolvedCourseRef = null;
        courseRef = await _resolveCourseReference(read, forceLookup: true);
        if (!mounted || generation != _generation) return;
        unawaited(
          _loadCategories(
            resetSelection: switchingCourse,
            read: read,
            courseRef: courseRef,
          ),
        );
        readResult = await read.files(courseRef);
      }
      final result = readResult.data;
      if (!mounted || generation != _generation) return;
      setState(() {
        _result = result;
        _loading = false;
        _switchingCourse = false;
      });
    } on Object catch (error) {
      if (error is ThuKitFailure && error.code == 'context_mismatch') {
        _resolvedCourseRef = null;
      }
      widget.onRequestError?.call(error);
      if (!mounted || generation != _generation) return;
      final message = _fileErrorMessage(error);
      if (_isSessionError(error, message)) {
        widget.onSessionExpired();
        if (!mounted || generation != _generation) return;
      }
      setState(() {
        _error = message;
        _loading = false;
        _switchingCourse = false;
      });
    }
  }

  Future<void> _loadCategories({
    bool resetSelection = false,
    ThuKitLearnRead? read,
    sdk.LearnCourseReference? courseRef,
  }) async {
    final generation = ++_categoryGeneration;
    setState(() {
      _categoriesLoading = true;
      _categoryError = null;
      if (resetSelection) {
        _selectedCategory = null;
      }
    });
    try {
      final ThuKitLearnRead activeRead =
          read ?? await ref.read(thuKitLearnReadProvider.future);
      var activeRef =
          courseRef ?? await _resolveCourseReference(activeRead);
      provenance.ReadResult<sdk.LearnCourseFileCategories> readResult;
      try {
        readResult = await activeRead.fileCategories(activeRef);
      } on ThuKitFailure catch (error) {
        if (error.code != 'context_mismatch') rethrow;
        _resolvedCourseRef = null;
        activeRef = await _resolveCourseReference(
          activeRead,
          forceLookup: true,
        );
        readResult = await activeRead.fileCategories(activeRef);
      }
      final result = readResult.data;
      if (!mounted || generation != _categoryGeneration) return;
      setState(() {
        _categories = result;
        _categoriesLoading = false;
      });
    } on Object catch (error) {
      if (!mounted || generation != _categoryGeneration) return;
      widget.onRequestError?.call(error);
      final message = _fileErrorMessage(error);
      if (_isSessionError(error, message)) {
        widget.onSessionExpired();
        if (!mounted || generation != _categoryGeneration) return;
      }
      setState(() {
        _categoryError = message;
        _categoriesLoading = false;
      });
    }
  }

  Future<void> _download(sdk.LearnCourseFile file) async {
    if (_downloadingFileId != null) return;
    final generation = ++_downloadGeneration;
    final fileKey = _fileKey(file);
    var choosingLocation = true;
    setState(() {
      _downloadingFileId = fileKey;
      _downloadNotice = null;
      _downloadError = null;
    });
    try {
      final path = widget.savePathPicker != null
          ? await widget.savePathPicker!(file.suggestedFilename)
          : (await getSaveLocation(
              suggestedName: file.suggestedFilename,
            ))?.path;
      if (!mounted || generation != _downloadGeneration) return;
      if (path == null) {
        setState(() => _downloadingFileId = null);
        return;
      }
      choosingLocation = false;
      final read = await ref.read(thuKitLearnReadProvider.future);
      final result = await read.saveFile(
        file: file.reference,
        destinationPath: path,
      );
      if (result.bytesWritten <= BigInt.zero) {
        throw StateError('网络学堂资料下载结果未确认，请检查所选文件');
      }
      if (!mounted || generation != _downloadGeneration) return;
      setState(() {
        _downloadingFileId = null;
        _downloadedFileIds.add(fileKey);
        _lastSavedFilePath = path;
        _downloadNotice =
            '已保存 ${file.title} · ${formatLearnFileBytes(result.bytesWritten)}';
      });
    } on Object catch (error) {
      if (!mounted || generation != _downloadGeneration) return;
      final message = choosingLocation
          ? '无法选择保存位置，请重试'
          : _fileErrorMessage(error);
      widget.onRequestError?.call(
        choosingLocation ? StateError(message) : error,
      );
      if (_isSessionError(error, message)) {
        widget.onSessionExpired();
        if (!mounted || generation != _downloadGeneration) return;
      }
      setState(() {
        _downloadingFileId = null;
        _downloadError = message;
      });
    }
  }

  Future<void> _openSavedFile() async {
    final savedPath = _lastSavedFilePath;
    if (savedPath == null || savedPath.isEmpty) return;
    final opener = widget.fileOpener ?? openSavedLearnFileOnDesktop;
    final opened = await opener(savedPath);
    if (!mounted) return;
    if (!opened) {
      setState(() {
        _downloadError = '无法直接拉起默认应用打开文件，请使用「复制路径」手动查看';
      });
    } else {
      setState(() {
        _downloadError = null;
      });
    }
  }

  Future<void> _copySavedPath() async {
    final savedPath = _lastSavedFilePath;
    if (savedPath == null || savedPath.isEmpty) return;
    await Clipboard.setData(ClipboardData(text: savedPath));
    if (!mounted) return;
    showThudoToast(context, '已复制保存路径');
  }

  bool _isSessionError(Object error, String message) {
    if (error is ThuKitFailure &&
        (error.code == 'session_expired' ||
            error.code == 'session_not_established' ||
            error.code == 'unauthenticated')) {
      return true;
    }
    return message.contains('会话已过期') || message.contains('会话未建立');
  }

  String _fileErrorMessage(Object error) {
    if (error is ThuKitFailure) {
      return learnFailureMessage(error);
    }
    final message = error.toString();
    for (final known in [
      '目标文件已存在，请另选保存位置',
      '所选保存位置无法写入，请重新选择',
      '课程资料超过 512 MB 下载上限',
      '网络学堂资料下载目标未确认，已停止读取',
      '网络学堂资料下载网络连接失败，请稍后重试',
      '网络学堂资料下载请求失败，请稍后重试',
      '网络学堂资料下载返回内容未确认，已停止保存',
      '网络学堂资料下载结果未确认，请检查所选文件',
      '课程资料已变化，请刷新列表后重试',
    ]) {
      if (message.contains(known)) return known;
    }
    if (message.contains('课程不在当前真实课程列表中')) {
      return '课程已不在当前列表中，请刷新课程';
    }
    if (message.contains('网络学堂账号会话未确认')) {
      return '网络学堂账号会话未确认，请重新登录';
    }
    if (message.contains('课程资料数据格式未确认')) {
      return '网络学堂课程资料数据格式未确认，请稍后重试';
    }
    if (message.contains('课程资料来源路径未确认')) {
      return '网络学堂课程资料来源路径未确认，已停止读取';
    }
    if (message.contains('课程资料网络连接失败')) {
      return '网络学堂课程资料网络连接失败，请稍后重试';
    }
    if (message.contains('课程资料请求失败')) {
      return '网络学堂课程资料请求失败，请稍后重试';
    }
    if (message.contains('课程资料读取失败')) {
      return '网络学堂课程资料读取失败，请稍后重试';
    }
    for (final known in [
      '网络学堂课程资料分类网络连接失败，请稍后重试',
      '网络学堂课程资料分类请求失败，请稍后重试',
      '网络学堂课程资料分类来源路径未确认，已停止读取',
      '网络学堂课程资料分类数据格式未确认，请稍后重试',
    ]) {
      if (message.contains(known)) return known;
    }
    if (message.contains('会话已过期')) return '学习平台服务会话已过期，请重新建立';
    if (message.contains('会话未建立')) return '学习平台服务会话未建立，请重新建立';
    return '网络学堂课程资料加载失败，请稍后重试';
  }

  @override
  Widget build(BuildContext context) {
    final screen = MediaQuery.sizeOf(context);
    final dialogWidth = (screen.width * 0.90).clamp(320.0, 920.0);
    final dialogHeight = (screen.height * 0.85).clamp(400.0, 720.0);

    final actions = <Widget>[
      _foruiButton(
        context,
        key: const ValueKey<String>('learn-files-open-webview'),
        variant: FButtonVariant.outline,
        size: FButtonSizeVariant.sm,
        onPress: () => openAuthenticatedWebView(
          context,
          title: '$_courseTitle · 课程文件',
          url: CampusWebViewRegistry.learnCourseFilesUrl(
            _courseWebViewTarget,
          ),
          subtitle: '网络学堂 · 免登录文件页',
        ),
        prefix: const Icon(Icons.open_in_browser_outlined, size: 16),
        child: const Text('学堂文件页'),
      ),
      if (!_loading && _error == null && _result != null)
        _foruiButton(
          context,
          variant: FButtonVariant.ghost,
          size: FButtonSizeVariant.sm,
          onPress: _downloadingFileId == null ? _load : null,
          prefix: const Icon(Icons.refresh, size: 16),
          child: const Text('刷新资料'),
        ),
    ];

    final hasFilesSearchBar =
        !(_loading && _result == null) &&
        !(_error != null && _result == null) &&
        _result != null &&
        _result!.items.isNotEmpty;

    final bodyColumn = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (widget.embedded) ...[
          if (actions.isNotEmpty && !hasFilesSearchBar) ...[
            Align(
              alignment: Alignment.centerRight,
              child: Wrap(
                spacing: 8,
                runSpacing: 6,
                alignment: WrapAlignment.end,
                children: actions,
              ),
            ),
            const SizedBox(height: 8),
          ],
        ] else ...[
          Text(
            _courseTitle,
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 8),
        ],
        ThudoFixedProgressSlot(
          active:
              (_loading && _result != null) ||
              _categoriesLoading ||
              _downloadingFileId != null,
        ),
        if (_loading && _result == null)
          const Expanded(
            child: ThudoListSkeleton(itemCount: 6, showLeadingAccent: true),
          )
        else if (_error != null && _result == null)
          Expanded(
            child: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    _error!,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                  const SizedBox(height: 12),
                  _foruiButton(
                    context,
                    variant: FButtonVariant.outline,
                    size: FButtonSizeVariant.sm,
                    onPress: _load,
                    prefix: const Icon(Icons.refresh, size: 16),
                    child: const Text('重试'),
                  ),
                ],
              ),
            ),
          )
        else if (_result != null) ...[
          if (_error != null) ...[
            Text(
              '更新未完成，正在显示上次读取的资料：$_error',
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
            const SizedBox(height: 6),
          ],
          if (_result!.items.isNotEmpty) ...[
            LayoutBuilder(
              builder: (context, constraints) {
                final searchRow = Row(
                  children: [
                    Expanded(
                      child: ThudoTextField(
                        key: const ValueKey<String>('learn-files-search'),
                        controller: _searchCtrl,
                        hint: '搜索资料名称或说明…',
                        prefixIcon: const Icon(Icons.search, size: 18),
                        onChanged: (value) =>
                            setState(() => _searchQuery = value),
                      ),
                    ),
                    if (_searchQuery.isNotEmpty) ...[
                      const SizedBox(width: 6),
                      ThudoIconButton(
                        tooltip: '清空搜索',
                        icon: const Icon(Icons.close, size: 18),
                        onPressed: () {
                          _searchCtrl.clear();
                          setState(() => _searchQuery = '');
                        },
                      ),
                    ],
                  ],
                );
                if (widget.embedded && actions.isNotEmpty) {
                  final actionsWrap = Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    alignment: WrapAlignment.end,
                    children: actions,
                  );
                  if (constraints.maxWidth >= 560) {
                    return Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        Expanded(child: searchRow),
                        const SizedBox(width: 8),
                        actionsWrap,
                      ],
                    );
                  }
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      searchRow,
                      const SizedBox(height: 6),
                      Align(alignment: Alignment.centerRight, child: actionsWrap),
                    ],
                  );
                }
                return searchRow;
              },
            ),
            const SizedBox(height: 8),
          ],
          if (_categoryError != null)
            Row(
              children: [
                Expanded(
                  child: Text(
                    _categoryError!,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                ),
                _foruiButton(
                  context,
                  variant: FButtonVariant.ghost,
                  size: FButtonSizeVariant.sm,
                  onPress: _loadCategories,
                  child: const Text('重试分类'),
                ),
              ],
            ),
          if ((_categories != null && _categories!.items.isNotEmpty) ||
              _newFilesCount > 0) ...[
            if (_categoryError != null) const SizedBox(height: 6),
            Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 6,
              runSpacing: 6,
              children: [
                if (_newFilesCount > 0)
                  ThudoFilterPill(
                    key: const ValueKey<String>('learn-files-only-new-pill'),
                    label: '仅看新文件 ($_newFilesCount)',
                    selected: _onlyNewFiles,
                    expand: false,
                    onPressed: () =>
                        setState(() => _onlyNewFiles = !_onlyNewFiles),
                  ),
                if (_categories != null &&
                    _categories!.items.isNotEmpty) ...[
                  ThudoFilterPill(
                    label: '全部',
                    selected: _selectedCategory == null,
                    expand: false,
                    onPressed: () => setState(() => _selectedCategory = null),
                  ),
                  for (final category in _categories!.items)
                    ThudoFilterPill(
                      label: category.title,
                      selected: _selectedCategory == category.title,
                      expand: false,
                      onPressed: () =>
                          setState(() => _selectedCategory = category.title),
                    ),
                ],
              ],
            ),
          ],
          const SizedBox(height: 6),
          Text(
            _result!.coverage == provenance.ReadCoverage.complete
                ? '课程资料 ${_result!.items.length} 项 · 实时读取'
                : '已读取 ${_result!.items.length} 项 · 结果可能未完整',
            style: Theme.of(context).textTheme.bodySmall,
          ),
          if (_result!.coverage != provenance.ReadCoverage.complete) ...[
            const SizedBox(height: 6),
            Text(
              _result!.coverage == provenance.ReadCoverage.partialReadLimitReached
                  ? '课程资料达到单次读取上限，列表可能未完整'
                  : '课程资料未能完整读取，列表可能不完整',
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ],
          const SizedBox(height: 8),
          ThudoAnimatedReveal(
            visible: _downloadingFileId != null,
            child: const Padding(
              padding: EdgeInsets.only(bottom: 6),
              child: Text('正在保存所选课程资料…'),
            ),
          ),
          if (_downloadNotice != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(_downloadNotice!),
                  if (_lastSavedFilePath != null) ...[
                    const SizedBox(height: 8),
                    Wrap(
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 8,
                      runSpacing: 6,
                      children: [
                        _foruiButton(
                          context,
                          key: const ValueKey<String>('learn-files-open-saved'),
                          variant: FButtonVariant.secondary,
                          size: FButtonSizeVariant.sm,
                          onPress: _openSavedFile,
                          prefix: const Icon(
                            Icons.open_in_new_rounded,
                            size: 16,
                          ),
                          child: const Text('打开文件'),
                        ),
                        _foruiButton(
                          context,
                          key: const ValueKey<String>('learn-files-copy-path'),
                          variant: FButtonVariant.outline,
                          size: FButtonSizeVariant.sm,
                          onPress: _copySavedPath,
                          prefix: const Icon(Icons.copy_rounded, size: 16),
                          child: const Text('复制路径'),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          if (_downloadError != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text(
                _downloadError!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ),
          Expanded(
            child: ThudoStaleOverlay(
              stale: _loading && _switchingCourse,
              staleOpacity: 0.9,
              child: _visibleFiles.isEmpty
                  ? Center(
                      child: Text(
                        _searchQuery.trim().isNotEmpty
                            ? '未找到匹配的课程资料'
                            : _onlyNewFiles && _newFilesCount > 0
                            ? '当前筛选下暂无新文件'
                            : _selectedCategory == null
                            ? '本课程暂无资料'
                            : '当前已读取资料中无此分类',
                      ),
                    )
                  : ThudoFileBrowser(
                      viewModeKeyPrefix: 'learn_files_browser',
                      initialViewMode: ThudoFileBrowserViewMode.cards,
                      cardMinWidth: 300,
                      cardMaxColumns: 3,
                      items: [
                        for (final file in _visibleFiles)
                          _toFileBrowserItem(context, file),
                      ],
                      batchActions: [
                        ThudoFileBatchAction(
                          label: '复制文件名',
                          icon: Icons.copy_rounded,
                          onPressed: (selected) {
                            final text = selected.map((e) => e.name).join('\n');
                            unawaited(Clipboard.setData(ClipboardData(text: text)));
                            setState(() {
                              _downloadNotice = '已复制 ${selected.length} 个文件名';
                              _downloadError = null;
                            });
                          },
                        ),
                      ],
                      cardBuilder: (
                        context,
                        item,
                        selected,
                        selectionMode,
                        toggleSelect,
                        openQuickLook,
                      ) {
                        final match = _visibleFiles.firstWhere(
                          (f) => _fileKey(f) == item.id,
                        );
                        return _buildFileCard(context, match);
                      },
                    ),
            ),
          ),
        ],
          ],
        );

    if (widget.embedded) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
        child: bodyColumn,
      );
    }

    return ServiceFeatureFrame(
      title: const Text('网络学堂 · 课程资料'),
      actions: actions,
      content: SizedBox(
        width: dialogWidth,
        height: dialogHeight,
        child: bodyColumn,
      ),
    );
  }



  bool _isRecentUnreadFile(sdk.LearnCourseFile file) {
    if (_downloadedFileIds.contains(_fileKey(file))) return false;
    final raw = file.uploadedAtLabel?.trim();
    if (raw == null || raw.isEmpty) return false;
    final normalized = raw.replaceFirst(' ', 'T');
    final parsed = DateTime.tryParse(normalized);
    if (parsed == null) return false;
    final diff = DateTime.now().difference(parsed);
    return !diff.isNegative && diff.inDays <= 7;
  }

  String? _fileExtensionTag(sdk.LearnCourseFile file) {
    var ext = (file.fileType ?? '').trim().toLowerCase();
    if (ext.isEmpty) {
      final dot = file.suggestedFilename.lastIndexOf('.');
      if (dot >= 0 && dot + 1 < file.suggestedFilename.length) {
        ext = file.suggestedFilename.substring(dot + 1).trim().toLowerCase();
      }
    }
    if (ext.startsWith('.')) ext = ext.substring(1);
    if (ext.isEmpty || ext.length > 6) return null;
    return ext.toUpperCase();
  }

  ThudoFileItem _toFileBrowserItem(
    BuildContext context,
    sdk.LearnCourseFile file,
  ) {
    final visual = learnFileVisualStyle(
      file.suggestedFilename,
      fileType: file.fileType,
    );
    final formattedSize = formatLearnFileSizeLabel(file.sizeLabel);
    final extTag = _fileExtensionTag(file);
    final isNew = _isRecentUnreadFile(file);
    final isDownloading = _downloadingFileId == _fileKey(file);
    return ThudoFileItem(
      id: _fileKey(file),
      name: file.title,
      icon: visual.icon,
      accentColor: visual.color,
      subtitle: file.description,
      description: file.description,
      extensionLabel: extTag,
      sizeLabel: formattedSize,
      dateLabel: file.uploadedAtLabel,
      dateSortKey: file.uploadedAtLabel,
      badgeLabel: isNew ? '新' : null,
      badgeTone: ThudoStatusTone.info,
      highlighted: isNew,
      metadataRows: [
        if (file.suggestedFilename.trim().isNotEmpty)
          ThudoFileMetadataRow(
            label: '建议文件名',
            value: file.suggestedFilename.trim(),
          ),
        if (_courseTitle.trim().isNotEmpty)
          ThudoFileMetadataRow(label: '所属课程', value: _courseTitle.trim()),
      ],
      trailing: ThudoIconButton(
        tooltip: isDownloading ? '正在保存…' : '保存文件',
        onPressed: _downloadingFileId != null
            ? null
            : () => unawaited(_download(file)),
        icon: isDownloading
            ? const ThudoActivityIndicator(size: 14, label: '正在保存')
            : const Icon(Icons.download_rounded, size: 16),
      ),
      quickLookActions: (ctx, close) => TextButton.icon(
        icon: const Icon(Icons.download_rounded, size: 16),
        label: const Text('下载保存'),
        onPressed: _downloadingFileId != null
            ? null
            : () {
                close();
                unawaited(_download(file));
              },
      ),
    );
  }

  Widget _buildFileCard(BuildContext context, sdk.LearnCourseFile file) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final tokens = ThudoThemeExtension.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final visual = learnFileVisualStyle(
      file.suggestedFilename,
      fileType: file.fileType,
    );
    final formattedSize = formatLearnFileSizeLabel(file.sizeLabel);
    const String? categoryTitle = null;
    final extTag = _fileExtensionTag(file);
    final isNew = _isRecentUnreadFile(file);
    final isDownloading = _downloadingFileId == _fileKey(file);
    final details = [
      ?formattedSize,
      ?file.uploadedAtLabel,
      ?file.description,
    ];

    return ThudoSurface(
      key: ValueKey(_fileKey(file)),
      leadingAccentColor: visual.color.withValues(alpha: isDark ? 0.85 : 0.78),
      leadingAccentWidth: 3.0,
      padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: visual.color.withValues(alpha: isDark ? 0.22 : 0.12),
              borderRadius: ThudoRadius.small,
              border: Border.all(
                color: visual.color.withValues(alpha: isDark ? 0.34 : 0.22),
              ),
            ),
            child: Icon(visual.icon, color: visual.color, size: 18),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    if (isNew) ...[
                      ThudoPulseDot(
                        color: tokens.info,
                        size: 6,
                        animate: false,
                      ),
                      const SizedBox(width: 5),
                    ],
                    Expanded(
                      child: Text(
                        file.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w600,
                          height: 1.25,
                        ),
                      ),
                    ),
                    if (extTag != null) ...[
                      const SizedBox(width: 6),
                      ThudoStatusPill(
                        label: extTag,
                        customColor: visual.color,
                        compact: true,
                      ),
                    ],
                    if (categoryTitle != null) ...[
                      const SizedBox(width: 5),
                      ThudoStatusPill(
                        label: '分类 · $categoryTitle',
                        tone: ThudoStatusTone.primary,
                        compact: true,
                      ),
                    ],
                  ],
                ),
                if (details.isNotEmpty) ...[
                  const SizedBox(height: 3),
                  Text(
                    details.join(' · '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                      height: 1.25,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: 4),
          ThudoIconButton(
            tooltip: '保存 ${file.title}',
            onPressed: _downloadingFileId == null
                ? () => _download(file)
                : null,
            icon: isDownloading
                ? const ThudoActivityIndicator(size: 16)
                : const Icon(Icons.download_outlined, size: 19),
          ),
        ],
      ),
    );
  }

  int get _newFilesCount {
    final files = _result?.items ?? const <sdk.LearnCourseFile>[];
    var count = 0;
    for (final file in files) {
      if (_isRecentUnreadFile(file)) count++;
    }
    return count;
  }

  List<sdk.LearnCourseFile> get _visibleFiles {
    final files = _result?.items ?? const <sdk.LearnCourseFile>[];
    final selector = _selectedCategory;
    final filterNew = _onlyNewFiles && _newFilesCount > 0;
    final q = _searchQuery.trim().toLowerCase();
    return files.where((file) {
      if (filterNew && !_isRecentUnreadFile(file)) return false;
      if (selector != null) {
        final catHaystack =
            '${file.title} ${file.suggestedFilename} ${file.description ?? ''}'
                .toLowerCase();
        if (!catHaystack.contains(selector.toLowerCase())) return false;
      }
      if (q.isNotEmpty) {
        final haystack =
            '${file.title} ${file.suggestedFilename} ${file.description ?? ''}'
                .toLowerCase();
        if (!haystack.contains(q)) return false;
      }
      return true;
    }).toList();
  }
}

Widget _foruiButton(
  BuildContext context, {
  Key? key,
  required FButtonVariant variant,
  FButtonSizeVariant size = FButtonSizeVariant.sm,
  required VoidCallback? onPress,
  Widget? prefix,
  required Widget child,
}) {
  final button = FButton(
    key: key,
    variant: variant,
    size: size,
    mainAxisSize: MainAxisSize.min,
    onPress: onPress,
    prefix: prefix,
    child: child,
  );
  if (hasForuiTheme(context)) return button;
  final isDark = Theme.of(context).brightness == Brightness.dark;
  return FTheme(
    data: isDark ? FTheme.neutral.dark.touch : FTheme.neutral.light.touch,
    child: button,
  );
}
