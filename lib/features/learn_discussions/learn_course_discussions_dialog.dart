import 'dart:async';

import 'package:flutter/material.dart';

import '../../data/campus_runtime.dart';
import '../services/widgets/service_feature_frame.dart';

/// Live topics from one proven Learn course. Topic/board IDs stay in Rust.
class LearnCourseDiscussionsDialog extends StatefulWidget {
  const LearnCourseDiscussionsDialog({
    super.key,
    required this.course,
    required this.gateway,
    required this.onSessionExpired,
    this.onRequestError,
  });

  final LearnCourse course;
  final LearnDiscussionsRuntimeGateway gateway;
  final VoidCallback onSessionExpired;
  final void Function(Object error)? onRequestError;

  @override
  State<LearnCourseDiscussionsDialog> createState() =>
      _LearnCourseDiscussionsDialogState();
}

class _LearnCourseDiscussionsDialogState
    extends State<LearnCourseDiscussionsDialog> {
  LearnDiscussionList? _result;
  String? _error;
  bool _loading = true;
  int _generation = 0;

  @override
  void initState() {
    super.initState();
    unawaited(Future<void>.microtask(_load));
  }

  @override
  void dispose() {
    _generation++;
    super.dispose();
  }

  Future<void> _load() async {
    final generation = ++_generation;
    setState(() {
      _loading = true;
      _error = null;
      _result = null;
    });
    try {
      final result = validateLearnDiscussionList(
        await widget.gateway.loadLearnDiscussions(
          courseId: widget.course.courseId,
        ),
        courseId: widget.course.courseId,
      );
      if (!mounted || generation != _generation) return;
      setState(() {
        _result = result;
        _loading = false;
      });
    } on Object catch (error) {
      if (!mounted || generation != _generation) return;
      widget.onRequestError?.call(error);
      final message = _errorMessage(error);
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

  String _errorMessage(Object error) {
    final message = error.toString();
    for (final known in [
      '网络学堂课程讨论数据格式未确认，请稍后重试',
      '网络学堂课程讨论来源路径未确认，已停止读取',
      '网络学堂课程讨论网络连接失败，请稍后重试',
      '网络学堂课程讨论请求失败，请稍后重试',
      '网络学堂课程不在当前真实课程列表中',
      '网络学堂账号会话未确认，请重新登录',
    ]) {
      if (message.contains(known)) return known;
    }
    return learnRuntimeErrorMessage(error) ?? '网络学堂课程讨论加载失败，请稍后重试';
  }

  @override
  Widget build(BuildContext context) => ServiceFeatureFrame(
    title: const Text('网络学堂 · 课程讨论'),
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
            Text(
              _result!.complete
                  ? '课程讨论 ${_result!.items.length} 项 · 实时读取'
                  : '已读取 ${_result!.items.length} 项 · 结果可能未完整',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            if (_result!.error != null)
              Text(
                _result!.error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            const SizedBox(height: 12),
            Expanded(
              child: _result!.items.isEmpty
                  ? const Center(child: Text('本课程暂无讨论'))
                  : ListView.builder(
                      itemCount: _result!.items.length,
                      itemBuilder: (context, index) {
                        final item = _result!.items[index];
                        return ListTile(
                          key: ValueKey(item.selector),
                          leading: const Icon(Icons.forum_outlined),
                          title: Text(item.title),
                          subtitle: Text(
                            '${item.publisherName} · ${item.publishedAt} · ${item.replyCount} 条回复',
                          ),
                        );
                      },
                    ),
            ),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton.icon(
                onPressed: _load,
                icon: const Icon(Icons.refresh),
                label: const Text('刷新讨论'),
              ),
            ),
          ],
        ],
      ),
    ),
  );
}
