import 'dart:async';

import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';

import 'package:thudo/core/core.dart';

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

  Future<void> _openCreatePostDialog() async {
    final gateway = widget.gateway;
    if (gateway is! SafeCampusActionsRuntimeGateway) return;
    final safeGateway = gateway as SafeCampusActionsRuntimeGateway;
    final draft = await showThudoDialog<({String title, String content})>(
      context: context,
      builder: (_) => const _NewDiscussionDialog(),
    );
    if (draft == null || !mounted) return;
    final title = draft.title;
    final content = draft.content;
    try {
      final result = await safeGateway.createLearnDiscussionPost(
        courseId: widget.course.courseId,
        title: title,
        content: content,
      );
      if (!mounted) return;
      showThudoToast(
        context,
        result.error == null ? '已发布讨论「$title」' : (result.error ?? '发布失败'),
        isError: result.error != null,
      );
      if (result.error == null) {
        await _load();
      }
    } catch (error) {
      if (!mounted) return;
      showThudoToast(context, '发布讨论失败：$error', isError: true);
    }
  }

  Future<void> _openReplyDialog(LearnDiscussion item) async {
    final gateway = widget.gateway;
    if (gateway is! SafeCampusActionsRuntimeGateway) return;
    final safeGateway = gateway as SafeCampusActionsRuntimeGateway;
    final content = await showThudoDialog<String>(
      context: context,
      builder: (_) => _ReplyDiscussionDialog(topicTitle: item.title),
    );
    if (content == null || content.isEmpty || !mounted) return;
    try {
      final result = await safeGateway.replyLearnDiscussion(
        courseId: widget.course.courseId,
        topicId: item.selector,
        content: content,
      );
      if (!mounted) return;
      showThudoToast(
        context,
        result.error == null
            ? '已回复「${item.title}」'
            : (result.error ?? '回复失败'),
        isError: result.error != null,
      );
      if (result.error == null) {
        await _load();
      }
    } catch (error) {
      if (!mounted) return;
      showThudoToast(context, '回复失败：$error', isError: true);
    }
  }

  @override
  Widget build(BuildContext context) => ServiceFeatureFrame(
    title: const Text('网络学堂 · 课程讨论'),
    actions: [
      if (widget.gateway is SafeCampusActionsRuntimeGateway)
        _foruiButton(
        context,
          variant: FButtonVariant.secondary,
          size: FButtonSizeVariant.sm,
          onPress: _loading ? null : _openCreatePostDialog,
          prefix: const Icon(Icons.edit_note_outlined, size: 16),
          child: const Text('发起讨论'),
        ),
      if (!_loading && _error == null && _result != null)
        _foruiButton(
        context,
          variant: FButtonVariant.ghost,
          size: FButtonSizeVariant.sm,
          onPress: _load,
          prefix: const Icon(Icons.refresh, size: 16),
          child: const Text('刷新讨论'),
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
          if (_loading)
            const Expanded(child: Center(child: ThudoActivityIndicator()))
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
                        return ThudoTile(
                          key: ValueKey(item.selector),
                          prefix: const Icon(Icons.forum_outlined),
                          title: Text(item.title),
                          subtitle: Text(
                            '${item.publisherName} · ${item.publishedAt} · ${item.replyCount} 条回复',
                          ),
                          suffix:
                              widget.gateway is SafeCampusActionsRuntimeGateway
                              ? _foruiButton(
        context,
                                  variant: FButtonVariant.ghost,
                                  size: FButtonSizeVariant.sm,
                                  onPress: () => _openReplyDialog(item),
                                  child: const Text('回复'),
                                )
                              : null,
                        );
                      },
                    ),
            ),
          ],
        ],
      ),
    ),
  );
}


class _NewDiscussionDialog extends StatefulWidget {
  const _NewDiscussionDialog();

  @override
  State<_NewDiscussionDialog> createState() => _NewDiscussionDialogState();
}

class _NewDiscussionDialogState extends State<_NewDiscussionDialog> {
  final TextEditingController _titleCtrl = TextEditingController();
  final TextEditingController _contentCtrl = TextEditingController();

  @override
  void dispose() {
    _titleCtrl.dispose();
    _contentCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ThudoDialog(
      title: const Text('发起课程讨论'),
      body: SizedBox(
        width: 440,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ThudoTextField(
                controller: _titleCtrl,
                label: const Text('讨论标题'),
              ),
              const SizedBox(height: 12),
              ThudoTextField(
                controller: _contentCtrl,
                maxLines: 5,
                label: const Text('讨论正文'),
              ),
            ],
          ),
        ),
      ),
      actions: [
        _foruiButton(
        context,
          variant: FButtonVariant.ghost,
          size: FButtonSizeVariant.sm,
          onPress: () => Navigator.of(context).pop(),
          child: const Text('取消'),
        ),
        _foruiButton(
        context,
          variant: FButtonVariant.primary,
          size: FButtonSizeVariant.sm,
          onPress: () {
            final title = _titleCtrl.text.trim();
            final content = _contentCtrl.text.trim();
            if (title.isEmpty || content.isEmpty) return;
            Navigator.of(context).pop((title: title, content: content));
          },
          child: const Text('发布'),
        ),
      ],
    );
  }
}

class _ReplyDiscussionDialog extends StatefulWidget {
  const _ReplyDiscussionDialog({required this.topicTitle});

  final String topicTitle;

  @override
  State<_ReplyDiscussionDialog> createState() => _ReplyDiscussionDialogState();
}

class _ReplyDiscussionDialogState extends State<_ReplyDiscussionDialog> {
  final TextEditingController _replyCtrl = TextEditingController();

  @override
  void dispose() {
    _replyCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ThudoDialog(
      title: Text('回复：${widget.topicTitle}'),
      body: SizedBox(
        width: 440,
        child: ThudoTextField(
          controller: _replyCtrl,
          maxLines: 4,
          label: const Text('回复内容'),
        ),
      ),
      actions: [
        _foruiButton(
        context,
          variant: FButtonVariant.ghost,
          size: FButtonSizeVariant.sm,
          onPress: () => Navigator.of(context).pop(),
          child: const Text('取消'),
        ),
        _foruiButton(
        context,
          variant: FButtonVariant.primary,
          size: FButtonSizeVariant.sm,
          onPress: () {
            final content = _replyCtrl.text.trim();
            if (content.isEmpty) return;
            Navigator.of(context).pop(content);
          },
          child: const Text('发送回复'),
        ),
      ],
    );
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
