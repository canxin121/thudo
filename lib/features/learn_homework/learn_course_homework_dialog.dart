import 'dart:async';

import 'package:flutter/material.dart';

import '../../data/campus_runtime.dart';
import '../../data/campus_clock.dart';
import '../services/widgets/service_feature_frame.dart';

/// Read-only course homework. Rust owns assignment IDs, CSRF and both detail
/// requests; this view receives only temporary selectors and display fields.
class LearnCourseHomeworkDialog extends StatefulWidget {
  const LearnCourseHomeworkDialog({
    super.key,
    required this.course,
    required this.gateway,
    required this.onSessionExpired,
    this.onRequestError,
  });

  final LearnCourse course;
  final LearnHomeworkRuntimeGateway gateway;
  final VoidCallback onSessionExpired;
  final void Function(Object error)? onRequestError;

  @override
  State<LearnCourseHomeworkDialog> createState() =>
      _LearnCourseHomeworkDialogState();
}

class _LearnCourseHomeworkDialogState extends State<LearnCourseHomeworkDialog> {
  LearnHomeworkList? _list;
  LearnHomework? _selected;
  LearnHomeworkDetail? _detail;
  String? _listError;
  String? _detailError;
  bool _listLoading = true;
  bool _detailLoading = false;
  int _generation = 0;

  @override
  void initState() {
    super.initState();
    unawaited(Future<void>.microtask(_loadList));
  }

  @override
  void dispose() {
    _generation++;
    super.dispose();
  }

  Future<void> _loadList() async {
    final generation = ++_generation;
    setState(() {
      _listLoading = true;
      _list = null;
      _listError = null;
      _selected = null;
      _detail = null;
      _detailError = null;
      _detailLoading = false;
    });
    try {
      final result = validateLearnHomeworkList(
        await widget.gateway.loadLearnHomework(
          courseId: widget.course.courseId,
        ),
        courseId: widget.course.courseId,
      );
      if (!mounted || generation != _generation) return;
      setState(() {
        _list = result;
        _listLoading = false;
      });
    } on Object catch (error) {
      widget.onRequestError?.call(error);
      if (!mounted || generation != _generation) return;
      _notifyExpiry(error);
      setState(() {
        _listError = _message(error);
        _listLoading = false;
      });
    }
  }

  Future<void> _openDetail(LearnHomework item) async {
    final generation = ++_generation;
    setState(() {
      _selected = item;
      _detail = null;
      _detailError = null;
      _detailLoading = true;
    });
    try {
      final result = validateLearnHomeworkDetail(
        await widget.gateway.loadLearnHomeworkDetail(selector: item.selector),
        selector: item.selector,
      );
      if (!mounted || generation != _generation) return;
      setState(() {
        _detail = result;
        _detailLoading = false;
      });
    } on Object catch (error) {
      widget.onRequestError?.call(error);
      if (!mounted || generation != _generation) return;
      _notifyExpiry(error);
      setState(() {
        _detailError = _message(error);
        _detailLoading = false;
      });
    }
  }

  void _notifyExpiry(Object error) {
    final message = error.toString();
    if (message.contains('会话已过期') || message.contains('会话未建立')) {
      widget.onSessionExpired();
    }
  }

  String _message(Object error) {
    final message = error.toString();
    if (message.contains('课程不在当前真实课程列表中')) {
      return '课程已不在当前列表中，请刷新课程';
    }
    for (final marker in [
      '网络学堂课程作业数据格式未确认',
      '网络学堂课程作业来源路径未确认',
      '网络学堂课程作业网络连接失败',
      '网络学堂课程作业请求失败',
      '网络学堂作业详情数据格式未确认',
      '网络学堂作业详情来源路径未确认',
      '网络学堂作业详情网络连接失败',
      '网络学堂作业详情请求失败',
      '请先刷新当前课程作业列表',
      '本项作业未提供详情 ID',
      '课程作业达到单次读取上限',
    ]) {
      if (message.contains(marker)) return marker;
    }
    return learnRuntimeErrorMessage(error) ?? '网络学堂课程作业加载失败，请稍后重试';
  }

  String _stateLabel(String value) => switch (value) {
    'pending' => '待提交',
    'submitted' => '已提交',
    'graded' => '已批改',
    _ => '状态未确认',
  };

  String _fileKind(String value) => switch (value) {
    'assignment' => '作业附件',
    'answer' => '参考答案附件',
    'submitted' => '提交附件',
    'grade' => '批改附件',
    _ => '附件',
  };

  String _deadline(String value) {
    final instant = parseCampusInstant(value);
    return instant == null
        ? value
        : campusDeadlineLabel(instant, DateTime.now());
  }

  @override
  Widget build(BuildContext context) => ServiceFeatureFrame(
    title: const Text('网络学堂 · 课程作业'),
    actions: [
      if (_selected == null &&
          !_listLoading &&
          _listError == null &&
          _list != null)
        TextButton.icon(
          onPressed: _loadList,
          icon: const Icon(Icons.refresh),
          label: const Text('刷新作业'),
        ),
    ],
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
          if (_selected != null)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: () => setState(() {
                  _generation++;
                  _selected = null;
                  _detail = null;
                  _detailError = null;
                  _detailLoading = false;
                }),
                icon: const Icon(Icons.arrow_back),
                label: const Text('返回作业列表'),
              ),
            ),
          Expanded(child: _selected == null ? _listBody() : _detailBody()),
        ],
      ),
    ),
  );

  Widget _listBody() {
    if (_listLoading) return const Center(child: CircularProgressIndicator());
    if (_listError != null) {
      return _errorBody(_listError!, _loadList);
    }
    final list = _list;
    if (list == null) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('课程作业 ${list.items.length} 项 · 实时读取'),
        const SizedBox(height: 12),
        Expanded(
          child: list.items.isEmpty
              ? const Center(child: Text('本课程暂无作业'))
              : ListView.builder(
                  itemCount: list.items.length,
                  itemBuilder: (context, index) {
                    final item = list.items[index];
                    return ListTile(
                      key: ValueKey(item.selector),
                      title: Text(item.title),
                      subtitle: Text(
                        '${_stateLabel(item.state)} · 截止 ${_deadline(item.dueAt)}',
                      ),
                      trailing: item.detailAvailable
                          ? const Icon(Icons.chevron_right)
                          : const Text('详情未提供'),
                      onTap: item.detailAvailable
                          ? () => _openDetail(item)
                          : null,
                    );
                  },
                ),
        ),
      ],
    );
  }

  Widget _detailBody() {
    if (_detailLoading) return const Center(child: CircularProgressIndicator());
    if (_detailError != null) {
      return _errorBody(_detailError!, () => _openDetail(_selected!));
    }
    final item = _selected;
    final detail = _detail;
    if (item == null || detail == null) return const SizedBox.shrink();
    return ListView(
      children: [
        Text(item.title, style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 8),
        Text('${_stateLabel(item.state)} · 截止 ${_deadline(item.dueAt)}'),
        const SizedBox(height: 18),
        _detailSection('作业说明', detail.description),
        _detailSection('参考答案', detail.answerContent),
        _detailSection('提交内容', detail.submittedContent),
        if (detail.attachments.isNotEmpty) ...[
          Text('附件', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 8),
          for (final file in detail.attachments)
            ListTile(
              dense: true,
              leading: const Icon(Icons.attach_file),
              title: Text(file.name),
              subtitle: Text(
                [
                  _fileKind(file.kind),
                  if (file.size != null) file.size!,
                ].join(' · '),
              ),
            ),
        ],
      ],
    );
  }

  Widget _detailSection(String title, String? content) {
    if (content == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 6),
          SelectableText(content),
        ],
      ),
    );
  }

  Widget _errorBody(String message, Future<void> Function() retry) => Center(
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          message,
          style: TextStyle(color: Theme.of(context).colorScheme.error),
        ),
        const SizedBox(height: 12),
        OutlinedButton.icon(
          onPressed: retry,
          icon: const Icon(Icons.refresh),
          label: const Text('重试'),
        ),
      ],
    ),
  );
}
