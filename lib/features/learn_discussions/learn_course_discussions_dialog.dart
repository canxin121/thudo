import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';

import 'package:thudo/core/core.dart' hide ThudoSurface, ThudoSurfaceTone;

import '../../data/campus_runtime.dart';
import '../../state/thukit_learn_controller.dart';
import '../overview/widgets/overview_components.dart' hide ThudoStatusPill;
import '../services/widgets/service_feature_frame.dart';

enum _DiscussionSortMode { latestReply, latestPublished, mostReplies }

class _LocalReplyEntry {
  const _LocalReplyEntry({
    required this.author,
    required this.content,
    required this.sentAt,
  });

  final String author;
  final String content;
  final String sentAt;
}

/// Live topics from one proven Learn course. Topic/board IDs stay in Rust.
class LearnCourseDiscussionsDialog extends StatefulWidget {
  const LearnCourseDiscussionsDialog({
    super.key,
    required this.course,
    required this.gateway,
    required this.onSessionExpired,
    this.onRequestError,
    this.learnActions,
    this.embedded = false,
  });

  final LearnCourse course;
  final LearnDiscussionsRuntimeGateway gateway;
  final VoidCallback onSessionExpired;
  final void Function(Object error)? onRequestError;

  /// Optional `package:thukit/learn.dart` action surface for creating posts
  /// and replying to discussions.
  final ThuKitLearnActions? learnActions;
  final bool embedded;

  @override
  State<LearnCourseDiscussionsDialog> createState() =>
      _LearnCourseDiscussionsDialogState();
}

class _LearnCourseDiscussionsDialogState
    extends State<LearnCourseDiscussionsDialog> {
  LearnDiscussionList? _result;
  LearnDiscussion? _selected;
  String? _error;
  bool _loading = true;
  bool _switchingCourse = false;
  int _generation = 0;

  final TextEditingController _searchCtrl = TextEditingController();
  String _searchQuery = '';
  _DiscussionSortMode _sortMode = _DiscussionSortMode.latestReply;

  final TextEditingController _inlineReplyCtrl = TextEditingController();
  String? _inlineReplyError;
  bool _sendingInlineReply = false;

  /// Remembers post bodies and replies submitted in this session so users can
  /// immediately see them in the in-page thread view.
  final Map<String, String> _localPostBodiesByTitle = <String, String>{};
  final Map<String, List<_LocalReplyEntry>> _localRepliesBySelector =
      <String, List<_LocalReplyEntry>>{};
  final Set<String> _visitedSelectors = <String>{};

  @override
  void initState() {
    super.initState();
    unawaited(Future<void>.microtask(_load));
  }

  @override
  void didUpdateWidget(covariant LearnCourseDiscussionsDialog oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.course.courseId != widget.course.courseId ||
        oldWidget.gateway != widget.gateway) {
      final switchedCourse = oldWidget.course.courseId != widget.course.courseId;
      _searchCtrl.clear();
      _searchQuery = '';
      _inlineReplyCtrl.clear();
      _inlineReplyError = null;
      unawaited(_load(switchingCourse: switchedCourse));
    }
  }

  @override
  void dispose() {
    _generation++;
    _searchCtrl.dispose();
    _inlineReplyCtrl.dispose();
    super.dispose();
  }

  Future<void> _load({
    bool preserveSelection = false,
    bool switchingCourse = false,
  }) async {
    final generation = ++_generation;
    final previousSelector = preserveSelection ? _selected?.selector : null;
    setState(() {
      _loading = true;
      _switchingCourse = switchingCourse;
      if (!preserveSelection) {
        _selected = null;
      }
      _error = null;
    });
    try {
      final result = validateLearnDiscussionList(
        await widget.gateway.loadLearnDiscussions(
          courseId: widget.course.courseId,
        ),
        courseId: widget.course.courseId,
      );
      if (!mounted || generation != _generation) return;
      LearnDiscussion? nextSelected;
      if (previousSelector != null) {
        nextSelected = result.items
            .where((item) => item.selector == previousSelector)
            .firstOrNull;
      }
      setState(() {
        _result = result;
        if (preserveSelection) {
          _selected = nextSelected ?? _selected;
        }
        _loading = false;
        _switchingCourse = false;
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
        _switchingCourse = false;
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

  bool get _canWrite =>
      widget.learnActions != null ||
      widget.gateway is SafeCampusActionsRuntimeGateway;

  Future<ThuKitLearnActions?> _resolveLearnActions() async {
    if (widget.learnActions != null) return widget.learnActions;
    if (!mounted) return null;
    try {
      final container = ProviderScope.containerOf(context, listen: false);
      return await container.read(thuKitLearnActionsProvider.future);
    } on Object {
      return null;
    }
  }

  Future<String?> _submitCreatePost(String title, String content) async {
    try {
      final actions = widget.learnActions;
      final gateway = widget.gateway;
      if (actions != null) {
        await actions.createDiscussionPost(
          courseId: widget.course.courseId,
          title: title,
          content: content,
        );
      } else if (gateway is SafeCampusActionsRuntimeGateway) {
        final result = await (gateway as SafeCampusActionsRuntimeGateway)
            .createLearnDiscussionPost(
              courseId: widget.course.courseId,
              title: title,
              content: content,
            );
        if (result.error != null) {
          return result.error!;
        }
      } else {
        final resolved = await _resolveLearnActions();
        if (resolved == null) {
          return '当前会话未启用发起讨论能力，请重新登录后重试';
        }
        await resolved.createDiscussionPost(
          courseId: widget.course.courseId,
          title: title,
          content: content,
        );
      }
      if (!mounted) return null;
      _localPostBodiesByTitle[title] = content;
      showThudoToast(context, '已发布讨论「$title」');
      unawaited(_load());
      return null;
    } on Object catch (error) {
      return '发布讨论失败：${learnFailureMessage(error)}';
    }
  }

  Future<void> _openCreatePostDialog() async {
    if (!_canWrite) return;
    await showThudoDialog<bool>(
      context: context,
      builder: (_) => _NewDiscussionDialog(onSubmit: _submitCreatePost),
    );
  }

  Future<void> _openReplyDialog(LearnDiscussion item) async {
    if (!_canWrite) return;
    await showThudoDialog<bool>(
      context: context,
      builder: (_) => _ReplyDiscussionDialog(
        topicTitle: item.title,
        onSubmit: (content) =>
            _submitReply(item, content, preserveDetail: _selected != null),
      ),
    );
  }

  Future<void> _submitInlineReply(LearnDiscussion item) async {
    if (!_canWrite || _sendingInlineReply) {
      return;
    }
    final content = _inlineReplyCtrl.text.trim();
    if (content.isEmpty) {
      setState(() => _inlineReplyError = '请输入回复内容后再发送');
      return;
    }
    setState(() {
      _inlineReplyError = null;
      _sendingInlineReply = true;
    });
    final error = await _submitReply(
      item,
      content,
      preserveDetail: true,
    );
    if (!mounted) return;
    setState(() {
      _sendingInlineReply = false;
      if (error == null) {
        _inlineReplyCtrl.clear();
        _inlineReplyError = null;
      } else {
        _inlineReplyError = error;
      }
    });
  }

  Future<String?> _submitReply(
    LearnDiscussion item,
    String content, {
    required bool preserveDetail,
  }) async {
    try {
      final actions = widget.learnActions;
      final gateway = widget.gateway;
      String? errorMsg;
      if (actions != null) {
        await actions.replyDiscussion(
          courseId: widget.course.courseId,
          topicId: item.selector,
          content: content,
        );
      } else if (gateway is SafeCampusActionsRuntimeGateway) {
        final result = await (gateway as SafeCampusActionsRuntimeGateway)
            .replyLearnDiscussion(
              courseId: widget.course.courseId,
              topicId: item.selector,
              content: content,
            );
        errorMsg = result.error;
      } else {
        final resolved = await _resolveLearnActions();
        if (resolved == null) {
          return '当前会话未启用讨论回复能力，请重新登录后重试';
        }
        await resolved.replyDiscussion(
          courseId: widget.course.courseId,
          topicId: item.selector,
          content: content,
        );
      }
      if (errorMsg != null) {
        return errorMsg;
      }
      if (!mounted) return null;
      final now = DateTime.now();
      final ts =
          '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')} '
          '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}';
      (_localRepliesBySelector[item.selector] ??= <_LocalReplyEntry>[]).add(
        _LocalReplyEntry(author: '我', content: content, sentAt: ts),
      );
      showThudoToast(context, '已回复「${item.title}」');
      unawaited(_load(preserveSelection: preserveDetail));
      return null;
    } on Object catch (error) {
      return '回复失败：${learnFailureMessage(error)}';
    }
  }

  void _openDetail(LearnDiscussion item) {
    setState(() {
      _visitedSelectors.add(item.selector);
      _selected = item;
      _inlineReplyCtrl.clear();
      _inlineReplyError = null;
    });
  }

  bool _isPinned(LearnDiscussion item) {
    final lower = item.title.toLowerCase();
    return item.title.contains('置顶') || lower.contains('[pin]');
  }

  bool _isUnreadRecent(LearnDiscussion item) {
    if (_visitedSelectors.contains(item.selector)) return false;
    final raw = (item.lastReplyAt?.trim().isNotEmpty == true)
        ? item.lastReplyAt!.trim()
        : item.publishedAt.trim();
    if (raw.isEmpty) return false;
    final parsed = DateTime.tryParse(raw.replaceFirst(' ', 'T'));
    if (parsed == null) return false;
    final diff = DateTime.now().difference(parsed);
    return !diff.isNegative && diff.inHours <= 72;
  }

  Color _leadingAccentFor(BuildContext context, LearnDiscussion item) {
    final scheme = Theme.of(context).colorScheme;
    final tokens = ThudoThemeExtension.of(context);
    if (_isPinned(item)) return tokens.warning;
    if (_isUnreadRecent(item)) return scheme.primary;
    if (item.replyCount > 0) return tokens.info;
    return scheme.outlineVariant;
  }

  List<LearnDiscussion> get _visibleItems {
    final raw = _result?.items ?? const <LearnDiscussion>[];
    final q = _searchQuery.trim().toLowerCase();
    final filtered = q.isEmpty
        ? List<LearnDiscussion>.of(raw)
        : raw
              .where(
                (item) =>
                    item.title.toLowerCase().contains(q) ||
                    item.publisherName.toLowerCase().contains(q),
              )
              .toList();
    switch (_sortMode) {
      case _DiscussionSortMode.latestReply:
        filtered.sort((a, b) {
          final bKey = b.lastReplyAt ?? b.publishedAt;
          final aKey = a.lastReplyAt ?? a.publishedAt;
          return bKey.compareTo(aKey);
        });
      case _DiscussionSortMode.latestPublished:
        filtered.sort((a, b) => b.publishedAt.compareTo(a.publishedAt));
      case _DiscussionSortMode.mostReplies:
        filtered.sort((a, b) {
          final cmp = b.replyCount.compareTo(a.replyCount);
          return cmp != 0 ? cmp : b.publishedAt.compareTo(a.publishedAt);
        });
    }
    return filtered;
  }

  @override
  Widget build(BuildContext context) {
    final screen = MediaQuery.sizeOf(context);
    final dialogWidth = (screen.width * 0.90).clamp(320.0, 920.0);
    final dialogHeight = (screen.height * 0.85).clamp(400.0, 720.0);

    final actions = <Widget>[
      if (_canWrite)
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
          onPress: () => _load(preserveSelection: _selected != null),
          prefix: const Icon(Icons.refresh, size: 16),
          child: const Text('刷新讨论'),
        ),
    ];

    final bodyColumn = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (widget.embedded) ...[
          if (actions.isNotEmpty) ...[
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
            widget.course.title,
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 8),
        ],
        ThudoFixedProgressSlot(active: _loading && _result != null),
        if (_loading && _result == null)
          const Expanded(
            child: ThudoListSkeleton(itemCount: 5, showLeadingAccent: true),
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
              '更新未完成，正在显示上次读取的讨论：$_error',
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
            const SizedBox(height: 6),
          ],
          Expanded(
            child: ThudoStaleOverlay(
              stale: _loading && _switchingCourse,
              staleOpacity: 0.9,
              child: ThudoAnimatedSwitcher(
                duration: ThudoMotion.normal,
                slideOffset: _selected != null
                    ? const Offset(0.06, 0)
                    : const Offset(-0.06, 0),
                child: _selected != null
                    ? KeyedSubtree(
                        key: ValueKey<String>(
                          'learn-discussion-detail-${_selected!.selector}',
                        ),
                        child: _buildDetailView(context, _selected!),
                      )
                    : KeyedSubtree(
                        key: const ValueKey<String>('learn-discussion-list'),
                        child: _buildListView(context),
                      ),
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
      title: const Text('网络学堂 · 课程讨论'),
      actions: actions,
      content: SizedBox(
        width: dialogWidth,
        height: dialogHeight,
        child: bodyColumn,
      ),
    );
  }

  Widget _buildListView(BuildContext context) {
    final items = _visibleItems;
    final hasAny = _result!.items.isNotEmpty;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (hasAny) ...[
          LayoutBuilder(
            builder: (context, constraints) {
              final searchRow = Row(
                children: [
                  Expanded(
                    child: ThudoTextField(
                      key: const ValueKey<String>('learn-discussions-search'),
                      controller: _searchCtrl,
                      hint: '搜索讨论标题或发帖人…',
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
              final sortPills = Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  ThudoFilterPill(
                    label: '最新回复',
                    selected: _sortMode == _DiscussionSortMode.latestReply,
                    expand: false,
                    onPressed: () => setState(
                      () => _sortMode = _DiscussionSortMode.latestReply,
                    ),
                  ),
                  ThudoFilterPill(
                    label: '最新发布',
                    selected: _sortMode == _DiscussionSortMode.latestPublished,
                    expand: false,
                    onPressed: () => setState(
                      () => _sortMode = _DiscussionSortMode.latestPublished,
                    ),
                  ),
                  ThudoFilterPill(
                    label: '最多回复',
                    selected: _sortMode == _DiscussionSortMode.mostReplies,
                    expand: false,
                    onPressed: () => setState(
                      () => _sortMode = _DiscussionSortMode.mostReplies,
                    ),
                  ),
                ],
              );
              if (constraints.maxWidth >= 720) {
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Expanded(child: searchRow),
                    const SizedBox(width: 8),
                    sortPills,
                  ],
                );
              }
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  searchRow,
                  const SizedBox(height: 8),
                  sortPills,
                ],
              );
            },
          ),
          const SizedBox(height: 6),
        ],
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
        const SizedBox(height: 8),
        Expanded(
          child: !hasAny
              ? const Center(child: Text('本课程暂无讨论'))
              : items.isEmpty
              ? Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Text('未找到匹配的讨论'),
                      const SizedBox(height: 8),
                      _foruiButton(
                        context,
                        variant: FButtonVariant.ghost,
                        size: FButtonSizeVariant.sm,
                        onPress: () {
                          _searchCtrl.clear();
                          setState(() => _searchQuery = '');
                        },
                        child: const Text('清空搜索'),
                      ),
                    ],
                  ),
                )
              : ListView.separated(
                  itemCount: items.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 6),
                  itemBuilder: (context, index) {
                    final item = items[index];
                    return _buildDiscussionCard(context, item);
                  },
                ),
        ),
      ],
    );
  }

  Widget _buildDiscussionCard(BuildContext context, LearnDiscussion item) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final pinned = _isPinned(item);
    final unread = _isUnreadRecent(item);
    final accent = _leadingAccentFor(context, item);

    return ThudoSurface(
      key: ValueKey(item.selector),
      leadingAccentColor: accent,
      leadingAccentWidth: pinned
          ? 4.0
          : unread
          ? 3.5
          : 2.5,
      onTap: () => _openDetail(item),
      padding: const EdgeInsets.fromLTRB(12, 9, 10, 9),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          _AuthorMonogramAvatar(name: item.publisherName, size: 32),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    if (unread) ...[
                      ThudoPulseDot(
                        color: scheme.primary,
                        size: 6,
                        animate: false,
                      ),
                      const SizedBox(width: 5),
                    ],
                    if (pinned) ...[
                      const ThudoStatusPill(
                        label: '置顶',
                        icon: Icons.push_pin_rounded,
                        tone: ThudoStatusTone.warning,
                        compact: true,
                      ),
                      const SizedBox(width: 6),
                    ],
                    Expanded(
                      child: Text(
                        item.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: (unread || pinned)
                              ? FontWeight.w700
                              : FontWeight.w500,
                          color: (unread || pinned)
                              ? scheme.onSurface
                              : scheme.onSurface.withValues(alpha: 0.84),
                          height: 1.3,
                        ),
                      ),
                    ),
                    if (unread) ...[
                      const SizedBox(width: 6),
                      const ThudoStatusPill(
                        label: '未读',
                        tone: ThudoStatusTone.primary,
                        compact: true,
                      ),
                    ],
                    const SizedBox(width: 6),
                    ThudoStatusPill(
                      label: '${item.replyCount} 回复',
                      icon: Icons.chat_bubble_outline_rounded,
                      tone: item.replyCount > 0
                          ? ThudoStatusTone.primary
                          : ThudoStatusTone.neutral,
                      compact: true,
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  '${item.publisherName} · ${item.publishedAt} · ${item.replyCount} 条回复',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 4),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (_canWrite)
                _foruiButton(
                  context,
                  variant: FButtonVariant.ghost,
                  size: FButtonSizeVariant.sm,
                  onPress: () => _openReplyDialog(item),
                  child: const Text('回复'),
                ),
              Icon(
                Icons.chevron_right,
                size: 18,
                color: scheme.onSurfaceVariant,
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildDetailView(BuildContext context, LearnDiscussion item) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final localBody = _localPostBodiesByTitle[item.title];
    final localReplies =
        _localRepliesBySelector[item.selector] ?? const <_LocalReplyEntry>[];
    final canReply = _canWrite;

    return Column(
      key: const ValueKey<String>('learn-discussion-detail-view'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Align(
          alignment: Alignment.centerLeft,
          child: _foruiButton(
            context,
            variant: FButtonVariant.ghost,
            size: FButtonSizeVariant.sm,
            onPress: () => setState(() {
              _selected = null;
              _inlineReplyCtrl.clear();
              _inlineReplyError = null;
            }),
            prefix: const Icon(Icons.arrow_back, size: 16),
            child: const Text('返回讨论列表'),
          ),
        ),
        const SizedBox(height: 8),
        Expanded(
          child: ListView(
            children: [
              ThudoSurface(
                leadingAccentColor: _leadingAccentFor(context, item),
                padding: const EdgeInsets.fromLTRB(18, 16, 16, 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        _AuthorMonogramAvatar(
                          name: item.publisherName,
                          size: 36,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            item.title,
                            style: theme.textTheme.titleLarge?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: [
                        if (_isPinned(item))
                          const ThudoStatusPill(
                            icon: Icons.push_pin_outlined,
                            label: '置顶',
                            tone: ThudoStatusTone.warning,
                            compact: true,
                          ),
                        ThudoStatusPill(
                          icon: Icons.person_outline,
                          label: item.publisherName,
                          tone: ThudoStatusTone.neutral,
                          compact: true,
                        ),
                        ThudoStatusPill(
                          icon: Icons.schedule_outlined,
                          label: '发布于 ${item.publishedAt}',
                          tone: ThudoStatusTone.neutral,
                          compact: true,
                        ),
                        if (item.lastReplyAt != null &&
                            item.lastReplyAt!.trim().isNotEmpty)
                          ThudoStatusPill(
                            icon: Icons.update_outlined,
                            label: '最新回复 ${item.lastReplyAt}',
                            tone: ThudoStatusTone.neutral,
                            compact: true,
                          ),
                        ThudoStatusPill(
                          icon: Icons.chat_bubble_outline,
                          label: '${item.replyCount} 条回复',
                          tone: ThudoStatusTone.primary,
                          compact: true,
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    const ThudoDivider(),
                    const SizedBox(height: 12),
                    Text(
                      '帖子内容',
                      style: theme.textTheme.labelLarge?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 6),
                    SelectableText(
                      localBody ??
                          '主题「${item.title}」由 ${item.publisherName} 于 ${item.publishedAt} 发起。'
                              '当前课程讨论列表返回主题概览信息，下方可查看最新回复动态并直接参与讨论。',
                      style: theme.textTheme.bodyMedium?.copyWith(height: 1.65),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Icon(
                    Icons.forum_outlined,
                    size: 16,
                    color: scheme.primary,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    '回复流（共 ${item.replyCount} 条）',
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              if (localReplies.isEmpty && item.replyCount == 0)
                ThudoSurface(
                  padding: const EdgeInsets.all(14),
                  child: Text(
                    '暂无回复，欢迎在下方发表第一条回复。',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                )
              else ...[
                if (item.replyCount > localReplies.length)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: ThudoSurface(
                      leadingAccentColor: scheme.outlineVariant,
                      leadingAccentWidth: 3.0,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 10,
                      ),
                      child: Row(
                        children: [
                          Icon(
                            Icons.history_rounded,
                            size: 16,
                            color: scheme.onSurfaceVariant,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              item.lastReplyAt != null &&
                                      item.lastReplyAt!.trim().isNotEmpty
                                  ? '该讨论已有 ${item.replyCount} 条回复，最近活跃于 ${item.lastReplyAt}'
                                  : '该讨论已有 ${item.replyCount} 条历史回复',
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: scheme.onSurfaceVariant,
                                fontFeatures: const [
                                  FontFeature.tabularFigures(),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                for (var i = 0; i < localReplies.length; i++)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: ThudoSurface(
                      leadingAccentColor: scheme.primary.withValues(alpha: 0.45),
                      leadingAccentWidth: 3.0,
                      padding: const EdgeInsets.fromLTRB(14, 11, 14, 12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              _AuthorMonogramAvatar(
                                name: localReplies[i].author,
                                size: 24,
                              ),
                              const SizedBox(width: 8),
                              Text(
                                localReplies[i].author,
                                style: theme.textTheme.labelMedium?.copyWith(
                                  fontWeight: FontWeight.w700,
                                  color: scheme.primary,
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  localReplies[i].sentAt,
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    color: scheme.onSurfaceVariant,
                                    fontFeatures: const [
                                      FontFeature.tabularFigures(),
                                    ],
                                  ),
                                ),
                              ),
                              ThudoStatusPill(
                                label: '#${i + 1}',
                                tone: ThudoStatusTone.neutral,
                                compact: true,
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          const ThudoDivider(),
                          const SizedBox(height: 8),
                          SelectableText(
                            localReplies[i].content,
                            style: theme.textTheme.bodyMedium?.copyWith(
                              height: 1.6,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ],
          ),
        ),
        if (canReply) ...[
          const SizedBox(height: 10),
          const ThudoDivider(),
          const SizedBox(height: 10),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    ThudoTextField(
                      key: const ValueKey<String>(
                        'learn-discussion-inline-reply-field',
                      ),
                      controller: _inlineReplyCtrl,
                      enabled: !_sendingInlineReply,
                      maxLines: 2,
                      hint: '输入快速回复内容…',
                      onChanged: (value) {
                        if (_inlineReplyError != null &&
                            value.trim().isNotEmpty) {
                          setState(() => _inlineReplyError = null);
                        }
                      },
                    ),
                    if (_inlineReplyError != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Text(
                          _inlineReplyError!,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: scheme.error,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              _foruiButton(
                context,
                key: const ValueKey<String>(
                  'learn-discussion-inline-reply-submit',
                ),
                variant: FButtonVariant.primary,
                size: FButtonSizeVariant.sm,
                onPress: _sendingInlineReply
                    ? null
                    : () => _submitInlineReply(item),
                prefix: _sendingInlineReply
                    ? const ThudoActivityIndicator(size: 14)
                    : const Icon(Icons.send_rounded, size: 15),
                child: Text(_sendingInlineReply ? '发送中…' : '发送回复'),
              ),
            ],
          ),
        ],
      ],
    );
  }
}

class _AuthorMonogramAvatar extends StatelessWidget {
  const _AuthorMonogramAvatar({required this.name, this.size = 38});

  final String name;
  final double size;

  static const List<Color> _palette = [
    Color(0xFF6D28D9),
    Color(0xFF2563EB),
    Color(0xFF0D9488),
    Color(0xFFD97706),
    Color(0xFFDB2777),
    Color(0xFF059669),
    Color(0xFF4F46E5),
  ];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final trimmed = name.trim();
    final initial = trimmed.isEmpty
        ? '?'
        : String.fromCharCode(trimmed.runes.first).toUpperCase();
    final seed = trimmed.codeUnits.fold<int>(0, (acc, c) => acc * 31 + c);
    final accent = _palette[seed.abs() % _palette.length];

    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: accent.withValues(alpha: isDark ? 0.24 : 0.13),
        shape: BoxShape.circle,
        border: Border.all(
          color: accent.withValues(alpha: isDark ? 0.42 : 0.24),
        ),
      ),
      child: Text(
        initial,
        maxLines: 1,
        style: theme.textTheme.titleSmall?.copyWith(
          color: accent,
          fontWeight: FontWeight.w700,
          fontSize: size * 0.40,
          height: 1.0,
        ),
      ),
    );
  }
}

class _NewDiscussionDialog extends StatefulWidget {
  const _NewDiscussionDialog({required this.onSubmit});

  final Future<String?> Function(String title, String content) onSubmit;

  @override
  State<_NewDiscussionDialog> createState() => _NewDiscussionDialogState();
}

class _NewDiscussionDialogState extends State<_NewDiscussionDialog> {
  final TextEditingController _titleCtrl = TextEditingController();
  final TextEditingController _contentCtrl = TextEditingController();
  String? _titleError;
  String? _contentError;
  String? _submitError;
  bool _submittedOnce = false;
  bool _submitting = false;

  @override
  void dispose() {
    _titleCtrl.dispose();
    _contentCtrl.dispose();
    super.dispose();
  }

  void _validate({bool force = false}) {
    if (!force && !_submittedOnce) return;
    setState(() {
      _titleError = _titleCtrl.text.trim().isEmpty ? '请填写讨论标题' : null;
      _contentError = _contentCtrl.text.trim().isEmpty ? '请填写讨论正文' : null;
    });
  }

  Future<void> _submit() async {
    if (_submitting) return;
    _submittedOnce = true;
    final title = _titleCtrl.text.trim();
    final content = _contentCtrl.text.trim();
    _validate(force: true);
    if (title.isEmpty || content.isEmpty) return;
    setState(() {
      _submitting = true;
      _submitError = null;
    });
    final error = await widget.onSubmit(title, content);
    if (!mounted) return;
    if (error == null) {
      Navigator.of(context).pop(true);
    } else {
      setState(() {
        _submitting = false;
        _submitError = error;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final errorStyle = Theme.of(context).textTheme.bodySmall?.copyWith(
      color: Theme.of(context).colorScheme.error,
    );
    return PopScope(
      canPop: !_submitting,
      child: ThudoDialog(
        title: const Text('发起课程讨论'),
        body: SizedBox(
          width: 440,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ThudoTextField(
                  controller: _titleCtrl,
                  enabled: !_submitting,
                  label: const Text('讨论标题'),
                  onChanged: (_) => _validate(),
                ),
                if (_titleError != null) ...[
                  const SizedBox(height: 4),
                  Text(_titleError!, style: errorStyle),
                ],
                const SizedBox(height: 12),
                ThudoTextField(
                  controller: _contentCtrl,
                  enabled: !_submitting,
                  maxLines: 5,
                  label: const Text('讨论正文'),
                  onChanged: (_) => _validate(),
                ),
                if (_contentError != null) ...[
                  const SizedBox(height: 4),
                  Text(_contentError!, style: errorStyle),
                ],
                if (_submitError != null) ...[
                  const SizedBox(height: 10),
                  Text(_submitError!, style: errorStyle),
                ],
              ],
            ),
          ),
        ),
        actions: [
          _foruiButton(
            context,
            variant: FButtonVariant.ghost,
            size: FButtonSizeVariant.sm,
            onPress: _submitting ? null : () => Navigator.of(context).pop(),
            child: const Text('取消'),
          ),
          ThudoButton(
            variant: FButtonVariant.primary,
            size: FButtonSizeVariant.sm,
            loading: _submitting,
            loadingLabel: '发布中…',
            onPress: _submitting ? null : _submit,
            child: const Text('发布'),
          ),
        ],
      ),
    );
  }
}

class _ReplyDiscussionDialog extends StatefulWidget {
  const _ReplyDiscussionDialog({
    required this.topicTitle,
    required this.onSubmit,
  });

  final String topicTitle;
  final Future<String?> Function(String content) onSubmit;

  @override
  State<_ReplyDiscussionDialog> createState() => _ReplyDiscussionDialogState();
}

class _ReplyDiscussionDialogState extends State<_ReplyDiscussionDialog> {
  final TextEditingController _replyCtrl = TextEditingController();
  String? _replyError;
  String? _submitError;
  bool _submittedOnce = false;
  bool _submitting = false;

  @override
  void dispose() {
    _replyCtrl.dispose();
    super.dispose();
  }

  void _validate({bool force = false}) {
    if (!force && !_submittedOnce) return;
    setState(() {
      _replyError = _replyCtrl.text.trim().isEmpty ? '请填写回复内容' : null;
    });
  }

  Future<void> _submit() async {
    if (_submitting) return;
    _submittedOnce = true;
    final content = _replyCtrl.text.trim();
    _validate(force: true);
    if (content.isEmpty) return;
    setState(() {
      _submitting = true;
      _submitError = null;
    });
    final error = await widget.onSubmit(content);
    if (!mounted) return;
    if (error == null) {
      Navigator.of(context).pop(true);
    } else {
      setState(() {
        _submitting = false;
        _submitError = error;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final errorStyle = Theme.of(context).textTheme.bodySmall?.copyWith(
      color: Theme.of(context).colorScheme.error,
    );
    return PopScope(
      canPop: !_submitting,
      child: ThudoDialog(
        title: Text('回复：${widget.topicTitle}'),
        body: SizedBox(
          width: 440,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ThudoTextField(
                controller: _replyCtrl,
                enabled: !_submitting,
                maxLines: 4,
                label: const Text('回复内容'),
                onChanged: (_) => _validate(),
              ),
              if (_replyError != null) ...[
                const SizedBox(height: 4),
                Text(_replyError!, style: errorStyle),
              ],
              if (_submitError != null) ...[
                const SizedBox(height: 10),
                Text(_submitError!, style: errorStyle),
              ],
            ],
          ),
        ),
        actions: [
          _foruiButton(
            context,
            variant: FButtonVariant.ghost,
            size: FButtonSizeVariant.sm,
            onPress: _submitting ? null : () => Navigator.of(context).pop(),
            child: const Text('取消'),
          ),
          ThudoButton(
            variant: FButtonVariant.primary,
            size: FButtonSizeVariant.sm,
            loading: _submitting,
            loadingLabel: '发送中…',
            onPress: _submitting ? null : _submit,
            child: const Text('发送回复'),
          ),
        ],
      ),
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
