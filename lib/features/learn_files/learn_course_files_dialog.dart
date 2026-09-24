import 'dart:async';

import 'package:flutter/material.dart';
import 'package:file_selector/file_selector.dart';

import '../../data/campus_runtime.dart';
import '../services/widgets/service_feature_frame.dart';

/// One selected course's live, read-only file metadata. Rust retains file IDs,
/// download routes, authentication, and the full-response limit check.
class LearnCourseFilesDialog extends StatefulWidget {
  const LearnCourseFilesDialog({
    super.key,
    required this.course,
    required this.gateway,
    required this.onSessionExpired,
    this.onRequestError,
    this.savePathPicker,
  });

  final LearnCourse course;
  final LearnFilesRuntimeGateway gateway;
  final VoidCallback onSessionExpired;
  final void Function(Object error)? onRequestError;

  /// Override only for deterministic widget tests; production uses the OS dialog.
  final Future<String?> Function(String suggestedName)? savePathPicker;

  @override
  State<LearnCourseFilesDialog> createState() => _LearnCourseFilesDialogState();
}

class _LearnCourseFilesDialogState extends State<LearnCourseFilesDialog> {
  LearnFileList? _result;
  LearnFileCategoryList? _categories;
  String? _error;
  String? _categoryError;
  String? _downloadNotice;
  String? _downloadError;
  String? _downloadingFileId;
  bool _loading = true;
  bool _categoriesLoading = false;
  String? _selectedCategory;
  int _generation = 0;
  int _categoryGeneration = 0;
  int _downloadGeneration = 0;

  @override
  void initState() {
    super.initState();
    unawaited(Future<void>.microtask(_load));
  }

  @override
  void dispose() {
    _generation++;
    _categoryGeneration++;
    _downloadGeneration++;
    super.dispose();
  }

  Future<void> _load() async {
    final generation = ++_generation;
    _categoryGeneration++;
    _downloadGeneration++;
    setState(() {
      _loading = true;
      _error = null;
      _result = null;
      _categories = null;
      _categoryError = null;
      _categoriesLoading = false;
      _selectedCategory = null;
      _downloadNotice = null;
      _downloadError = null;
      _downloadingFileId = null;
    });
    try {
      final result = validateLearnFileList(
        await widget.gateway.loadLearnFiles(courseId: widget.course.courseId),
        courseId: widget.course.courseId,
      );
      if (!mounted || generation != _generation) return;
      setState(() {
        _result = result;
        _loading = false;
      });
    } on Object catch (error) {
      widget.onRequestError?.call(error);
      if (!mounted || generation != _generation) return;
      final message = _fileErrorMessage(error);
      if (message.contains('会话已过期') || message.contains('会话未建立')) {
        widget.onSessionExpired();
        if (!mounted || generation != _generation) return;
      }
      setState(() {
        _error = message;
        _loading = false;
      });
    }
  }

  Future<void> _loadCategories() async {
    final generation = ++_categoryGeneration;
    setState(() {
      _categoriesLoading = true;
      _categoryError = null;
      _selectedCategory = null;
    });
    try {
      final result = validateLearnFileCategoryList(
        await widget.gateway.loadLearnFileCategories(
          courseId: widget.course.courseId,
        ),
        courseId: widget.course.courseId,
      );
      if (!mounted || generation != _categoryGeneration) return;
      setState(() {
        _categories = result;
        _categoriesLoading = false;
      });
    } on Object catch (error) {
      if (!mounted || generation != _categoryGeneration) return;
      widget.onRequestError?.call(error);
      final message = _fileErrorMessage(error);
      if (message.contains('会话已过期') || message.contains('会话未建立')) {
        widget.onSessionExpired();
        if (!mounted || generation != _categoryGeneration) return;
      }
      setState(() {
        _categoryError = message;
        _categoriesLoading = false;
      });
    }
  }

  Future<void> _download(LearnFile file) async {
    if (_downloadingFileId != null) return;
    final generation = ++_downloadGeneration;
    var choosingLocation = true;
    setState(() {
      _downloadingFileId = file.id;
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
      final result = validateLearnFileDownload(
        await widget.gateway.downloadLearnFile(
          courseId: widget.course.courseId,
          fileId: file.id,
          outputPath: path,
        ),
        courseId: widget.course.courseId,
        fileId: file.id,
      );
      if (!mounted || generation != _downloadGeneration) return;
      setState(() {
        _downloadingFileId = null;
        _downloadNotice = '已保存 ${file.title} · ${result.bytesWritten} 字节';
      });
    } on Object catch (error) {
      if (!mounted || generation != _downloadGeneration) return;
      final message = choosingLocation
          ? '无法选择保存位置，请重试'
          : _fileErrorMessage(error);
      widget.onRequestError?.call(
        choosingLocation ? StateError(message) : error,
      );
      if (message.contains('会话已过期') || message.contains('会话未建立')) {
        widget.onSessionExpired();
        if (!mounted || generation != _downloadGeneration) return;
      }
      setState(() {
        _downloadingFileId = null;
        _downloadError = message;
      });
    }
  }

  String _fileErrorMessage(Object error) {
    final message = error.toString();
    final runtime = learnRuntimeErrorMessage(error);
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
    if (runtime != null && runtime.contains('服务会话')) return runtime;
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
    if (runtime != null) return runtime;
    return '网络学堂课程资料加载失败，请稍后重试';
  }

  @override
  Widget build(BuildContext context) => ServiceFeatureFrame(
    title: const Text('网络学堂 · 课程资料'),
    content: SizedBox(
      width: 760,
      height: 620,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            widget.course.title,
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 12),
          if (_loading)
            const Expanded(child: Center(child: CircularProgressIndicator()))
          else if (_error != null)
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
                    OutlinedButton.icon(
                      onPressed: _load,
                      icon: const Icon(Icons.refresh),
                      label: const Text('重试'),
                    ),
                  ],
                ),
              ),
            )
          else if (_result != null) ...[
            if (_categoriesLoading)
              const LinearProgressIndicator()
            else if (_categoryError != null)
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
                  TextButton(
                    onPressed: _loadCategories,
                    child: const Text('重试分类'),
                  ),
                ],
              )
            else if (_categories == null)
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: _loadCategories,
                  icon: const Icon(Icons.category_outlined),
                  label: const Text('查看资料分类'),
                ),
              )
            else if (_categories!.categories.isEmpty)
              const Text('本课程没有资料分类')
            else
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    ChoiceChip(
                      label: const Text('全部'),
                      selected: _selectedCategory == null,
                      onSelected: (_) =>
                          setState(() => _selectedCategory = null),
                    ),
                    const SizedBox(width: 8),
                    for (final category in _categories!.categories) ...[
                      ChoiceChip(
                        label: Text(category.title),
                        selected: _selectedCategory == category.selector,
                        onSelected: (_) => setState(
                          () => _selectedCategory = category.selector,
                        ),
                      ),
                      const SizedBox(width: 8),
                    ],
                  ],
                ),
              ),
            const SizedBox(height: 8),
            Text(
              _result!.complete
                  ? '课程资料 ${_result!.files.length} 项 · 实时读取'
                  : '已读取 ${_result!.files.length} 项 · 结果可能未完整',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            if (_result!.error != null) ...[
              const SizedBox(height: 8),
              Text(
                _result!.error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ],
            const SizedBox(height: 12),
            if (_downloadingFileId != null) ...[
              const LinearProgressIndicator(),
              const SizedBox(height: 6),
              const Text('正在保存所选课程资料…'),
            ],
            if (_downloadNotice != null) Text(_downloadNotice!),
            if (_downloadError != null)
              Text(
                _downloadError!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            Expanded(
              child: _visibleFiles.isEmpty
                  ? Center(
                      child: Text(
                        _selectedCategory == null ? '本课程暂无资料' : '当前已读取资料中无此分类',
                      ),
                    )
                  : ListView.builder(
                      itemCount: _visibleFiles.length,
                      itemBuilder: (context, index) {
                        final file = _visibleFiles[index];
                        final details = [
                          if (file.size != null) file.size!,
                          if (file.uploadedAt != null) file.uploadedAt!,
                          if (file.description != null) file.description!,
                        ];
                        return ListTile(
                          key: ValueKey(file.id),
                          leading: const Icon(Icons.insert_drive_file_outlined),
                          title: Text(file.title),
                          subtitle: details.isEmpty
                              ? null
                              : Text(details.join(' · ')),
                          trailing: IconButton(
                            tooltip: '保存 ${file.title}',
                            onPressed: _downloadingFileId == null
                                ? () => _download(file)
                                : null,
                            icon: const Icon(Icons.download_outlined),
                          ),
                        );
                      },
                    ),
            ),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton.icon(
                onPressed: _downloadingFileId == null ? _load : null,
                icon: const Icon(Icons.refresh),
                label: const Text('刷新资料'),
              ),
            ),
          ],
        ],
      ),
    ),
  );

  List<LearnFile> get _visibleFiles {
    final files = _result?.files ?? const <LearnFile>[];
    final selector = _selectedCategory;
    if (selector == null) return files;
    return files.where((file) => file.categorySelector == selector).toList();
  }
}
