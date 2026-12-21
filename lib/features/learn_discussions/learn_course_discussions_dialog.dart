import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:thukit/learn.dart' as sdk;
import 'package:thukit/read.dart' as provenance;
import 'package:thukit/thukit.dart'
    show LearnDiscussionDetail, LearnDiscussionReply;

import 'package:thudo/core/core.dart' hide ThudoSurface, ThudoSurfaceTone;

import '../../data/thukit_failure.dart';
import '../../data/thukit_learn_read.dart';
import '../../state/thukit_learn_controller.dart';
import '../overview/widgets/overview_components.dart' hide ThudoStatusPill;
import '../services/widgets/service_feature_frame.dart';

enum _DiscussionSortMode { latestReply, latestPublished, mostReplies }

({String id, String title, String? code, sdk.LearnCourseReference? reference})
_extractDiscussionCourseMeta(Object course) {
  if (course is sdk.LearnCourse) {
    final codeTrim = course.code?.trim();
    final titleTrim = course.title.trim();
    return (
      id: (codeTrim != null && codeTrim.isNotEmpty) ? codeTrim : titleTrim,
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
  final rawId = (tryStr(() => raw.courseId as String?) ?? '').trim();
  final title = tryStr(() => raw.title as String?) ?? '';
  final code = tryStr(() => raw.courseCode as String?) ??
      tryStr(() => raw.code as String?);
  final codeTrim = code?.trim() ?? '';
  final titleTrim = title.trim();
  final effectiveId = rawId.isNotEmpty
      ? rawId
      : (codeTrim.isNotEmpty ? codeTrim : titleTrim);
  return (id: effectiveId, title: title, code: code, reference: null);
}

String _discussionKey(sdk.LearnCourseDiscussion item) {
  final selector = item.selector.trim();
  if (selector.isNotEmpty) return selector;
  return '${item.title}::${item.publisher}::${item.publishedAtLabel}';
}

/// Live topics from one proven Learn course. Topic/board IDs stay in Rust.
class LearnCourseDiscussionsDialog extends ConsumerStatefulWidget {
  const LearnCourseDiscussionsDialog({
    super.key,
    required this.course,
    this.gateway,
    required this.onSessionExpired,
    this.onRequestError,
    this.learnActions,
    this.embedded = false,
  });

  /// Accepts [sdk.LearnCourse] or legacy LearnCourseDto until Wave 3.
  final Object course;

  /// Deprecated: retained only for call-site compatibility until Wave 3.
  final Object? gateway;
  final VoidCallback onSessionExpired;
  final void Function(Object error)? onRequestError;

  /// Optional `package:thukit/learn.dart` action surface for creating posts
  /// and replying to discussions.
  final ThuKitLearnActions? learnActions;
  final bool embedded;

  @override
  ConsumerState<LearnCourseDiscussionsDialog> createState() =>
      _LearnCourseDiscussionsDialogState();
}

class _LearnCourseDiscussionsDialogState
    extends ConsumerState<LearnCourseDiscussionsDialog> {
  sdk.LearnCourseDiscussions? _result;
  sdk.LearnCourseDiscussion? _selected;
  LearnDiscussionDetail? _detail;
  String? _detailError;
  bool _detailLoading = false;
  int _detailGeneration = 0;
  String? _error;
  bool _loading = true;
  bool _switchingCourse = false;
  int _generation = 0;

  final TextEditingController _searchCtrl = TextEditingController();
  String _searchQuery = '';
  _DiscussionSortMode _sortMode = _DiscussionSortMode.latestReply;

  final Set<String> _visitedSelectors = <String>{};

  @override
  void initState() {
    super.initState();
    unawaited(Future<void>.microtask(_load));
  }

  String get _courseId => _extractDiscussionCourseMeta(widget.course).id;
  String get _courseTitle => _extractDiscussionCourseMeta(widget.course).title;

  Future<sdk.LearnCourseReference> _resolveCourseReference(
    ThuKitLearnRead read, {
    bool forceLookup = false,
  }) async {
    final meta = _extractDiscussionCourseMeta(widget.course);
    if (!forceLookup && meta.reference != null) return meta.reference!;
    final catalog = (await read.courses()).data;
    final titleTrim = meta.title.trim();
    final codeTrim = meta.code?.trim();
    for (final c in catalog.courses) {
      if (codeTrim != null &&
          codeTrim.isNotEmpty &&
          c.code?.trim() == codeTrim &&
          c.title.trim() == titleTrim) {
        return c.reference;
      }
    }
    for (final c in catalog.courses) {
      if (c.title.trim() == titleTrim) return c.reference;
    }
    if (catalog.courses.length == 1) {
      return catalog.courses.first.reference;
    }
    throw StateError('网络学堂课程不在当前真实课程列表中');
  }

  @override
  void didUpdateWidget(covariant LearnCourseDiscussionsDialog oldWidget) {
    super.didUpdateWidget(oldWidget);
    final oldMeta = _extractDiscussionCourseMeta(oldWidget.course);
    final newMeta = _extractDiscussionCourseMeta(widget.course);
    if (oldMeta.id != newMeta.id ||
        oldMeta.title != newMeta.title ||
        oldMeta.reference != newMeta.reference) {
      _searchCtrl.clear();
      _searchQuery = '';
      _detailGeneration++;
      _detail = null;
      _detailError = null;
      _detailLoading = false;
      unawaited(_load(switchingCourse: true));
    }
  }

  @override
  void dispose() {
    _generation++;
    _detailGeneration++;
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _load({
    bool preserveSelection = false,
    bool switchingCourse = false,
  }) async {
    final generation = ++_generation;
    final previousKey = preserveSelection && _selected != null
        ? _discussionKey(_selected!)
        : null;
    setState(() {
      _loading = true;
      _switchingCourse = switchingCourse;
      if (!preserveSelection) {
        _detailGeneration++;
        _selected = null;
        _detail = null;
        _detailError = null;
        _detailLoading = false;
      }
      _error = null;
    });
    try {
      final read = await ref.read(thuKitLearnReadProvider.future);
      var courseRef = await _resolveCourseReference(read);
      provenance.ReadResult<sdk.LearnCourseDiscussions> readResult;
      try {
        readResult = await read.discussions(courseRef);
      } on ThuKitFailure catch (error) {
        if (error.code != 'context_mismatch') rethrow;
        courseRef = await _resolveCourseReference(read, forceLookup: true);
        readResult = await read.discussions(courseRef);
      }
      final result = readResult.data;
      if (result.coverage == provenance.ReadCoverage.unknown) {
        throw StateError('网络学堂课程讨论数据格式未确认，请稍后重试');
      }
      if (!mounted || generation != _generation) return;
      sdk.LearnCourseDiscussion? nextSelected;
      if (previousKey != null) {
        nextSelected = result.items
            .where((item) => _discussionKey(item) == previousKey)
            .firstOrNull;
      }
      final activeSelected = preserveSelection ? (nextSelected ?? _selected) : null;
      setState(() {
        _result = result;
        if (preserveSelection) {
          _selected = activeSelected;
        }
        _loading = false;
        _switchingCourse = false;
      });
      if (preserveSelection && activeSelected != null) {
        unawaited(_loadDetail(activeSelected));
      }
    } on Object catch (error) {
      if (!mounted || generation != _generation) return;
      widget.onRequestError?.call(error);
      final message = _errorMessage(error);
      final isSessionFailure = error is ThuKitFailure &&
          (error.code == 'session_expired' ||
              error.code == 'session_not_established' ||
              error.code == 'unauthenticated');
      if (isSessionFailure ||
          message.contains('会话已过期') ||
          message.contains('会话未建立')) {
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
    if (error is ThuKitFailure) {
      return learnFailureMessage(error);
    }
    final message = error.toString();
    for (final known in [
      '网络学堂课程讨论数据格式未确认，请稍后重试',
      '网络学堂课程讨论来源路径未确认，已停止读取',
      '网络学堂课程讨论网络连接失败，请稍后重试',
      '网络学堂课程讨论请求失败，请稍后重试',
      '网络学堂课程不在当前真实课程列表中',
      '网络学堂讨论主题不在当前课程讨论列表中',
      '网络学堂讨论主题标识无效',
      '网络学堂课程 ID 无效',
      '网络学堂账号会话未确认，请重新登录',
    ]) {
      if (message.contains(known)) return known;
    }
    if (message.contains('会话已过期')) return '学习平台服务会话已过期，请重新建立';
    if (message.contains('会话未建立')) return '学习平台服务会话未建立，请重新建立';
    return '网络学堂课程讨论加载失败，请稍后重试';
  }

  Future<void> _openLearnWebView() async {
    await openAuthenticatedWebView(
      context,
      title: '$_courseTitle · 网络学堂',
      url: CampusWebViewRegistry.learnHomeUrl,
    );
  }

  void _openDetail(sdk.LearnCourseDiscussion item) {
    setState(() {
      _visitedSelectors.add(_discussionKey(item));
      _selected = item;
      _detail = null;
      _detailError = null;
      _detailLoading = true;
    });
    unawaited(_loadDetail(item));
  }

  void _closeDetail() {
    _detailGeneration++;
    setState(() {
      _selected = null;
      _detail = null;
      _detailError = null;
      _detailLoading = false;
    });
  }

  Future<void> _loadDetail(sdk.LearnCourseDiscussion item) async {
    final generation = ++_detailGeneration;
    setState(() {
      _detailLoading = true;
      _detailError = null;
    });
    final courseId = _courseId.trim();
    final selector = item.selector.trim();
    if (courseId.isEmpty || selector.isEmpty) {
      if (!mounted || generation != _detailGeneration) return;
      setState(() {
        _detailLoading = false;
        _detailError = '该讨论缺少有效的主题标识，无法加载详情';
      });
      return;
    }
    try {
      final read = await ref.read(thuKitLearnReadProvider.future);
      final detail = await read.discussionDetail(
        courseId: courseId,
        discussionSelector: selector,
      );
      if (!mounted || generation != _detailGeneration) return;
      setState(() {
        _detail = detail;
        _detailLoading = false;
        _detailError = null;
      });
    } on Object catch (error) {
      if (!mounted || generation != _detailGeneration) return;
      widget.onRequestError?.call(error);
      final message = _errorMessage(error);
      final isSessionFailure = error is ThuKitFailure &&
          (error.code == 'session_expired' ||
              error.code == 'session_not_established' ||
              error.code == 'unauthenticated');
      if (isSessionFailure ||
          message.contains('会话已过期') ||
          message.contains('会话未建立')) {
        widget.onSessionExpired();
        if (!mounted || generation != _detailGeneration) return;
      }
      setState(() {
        _detailError = message;
        _detailLoading = false;
      });
    }
  }

  bool _isPinned(sdk.LearnCourseDiscussion item) {
    final lower = item.title.toLowerCase();
    return item.title.contains('置顶') || lower.contains('[pin]');
  }

  bool _isUnreadRecent(sdk.LearnCourseDiscussion item) {
    if (_visitedSelectors.contains(_discussionKey(item))) return false;
    final raw = (item.lastReplyAtLabel?.trim().isNotEmpty == true)
        ? item.lastReplyAtLabel!.trim()
        : item.publishedAtLabel.trim();
    if (raw.isEmpty) return false;
    final parsed = DateTime.tryParse(raw.replaceFirst(' ', 'T'));
    if (parsed == null) return false;
    final diff = DateTime.now().difference(parsed);
    return !diff.isNegative && diff.inHours <= 72;
  }

  Color _leadingAccentFor(BuildContext context, sdk.LearnCourseDiscussion item) {
    final scheme = Theme.of(context).colorScheme;
    final tokens = ThudoThemeExtension.of(context);
    if (_isPinned(item)) return tokens.warning;
    if (_isUnreadRecent(item)) return scheme.primary;
    if (item.replyCount > 0) return tokens.info;
    return scheme.outlineVariant;
  }

  List<sdk.LearnCourseDiscussion> get _visibleItems {
    final raw = _result?.items ?? const <sdk.LearnCourseDiscussion>[];
    final q = _searchQuery.trim().toLowerCase();
    final filtered = q.isEmpty
        ? List<sdk.LearnCourseDiscussion>.of(raw)
        : raw
              .where(
                (item) =>
                    item.title.toLowerCase().contains(q) ||
                    item.publisher.toLowerCase().contains(q),
              )
              .toList();
    switch (_sortMode) {
      case _DiscussionSortMode.latestReply:
        filtered.sort((a, b) {
          final bKey = b.lastReplyAtLabel ?? b.publishedAtLabel;
          final aKey = a.lastReplyAtLabel ?? a.publishedAtLabel;
          return bKey.compareTo(aKey);
        });
      case _DiscussionSortMode.latestPublished:
        filtered.sort((a, b) => b.publishedAtLabel.compareTo(a.publishedAtLabel));
      case _DiscussionSortMode.mostReplies:
        filtered.sort((a, b) {
          final cmp = b.replyCount.compareTo(a.replyCount);
          return cmp != 0 ? cmp : b.publishedAtLabel.compareTo(a.publishedAtLabel);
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
      _foruiButton(
        context,
        variant: FButtonVariant.secondary,
        size: FButtonSizeVariant.sm,
        onPress: _openLearnWebView,
        prefix: const Icon(Icons.open_in_new_rounded, size: 15),
        child: const Text('前往网络学堂'),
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
                crossAxisAlignment: WrapCrossAlignment.center,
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
                          'learn-discussion-detail-${_discussionKey(_selected!)}',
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
                crossAxisAlignment: WrapCrossAlignment.center,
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
          _result!.coverage == provenance.ReadCoverage.complete
              ? '课程讨论 ${_result!.items.length} 项 · 实时读取'
              : '已读取 ${_result!.items.length} 项 · 结果可能未完整',
          style: Theme.of(context).textTheme.bodySmall,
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
              : SingleChildScrollView(
                  child: ThudoCardGrid(
                    minCardWidth: 320,
                    maxColumns: 3,
                    gap: 10,
                    equalHeights: true,
                    perRowHeights: true,
                    children: [
                      for (final item in items)
                        _buildDiscussionCard(context, item),
                    ],
                  ),
                ),
        ),
      ],
    );
  }

  Widget _buildDiscussionCard(BuildContext context, sdk.LearnCourseDiscussion item) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final pinned = _isPinned(item);
    final unread = _isUnreadRecent(item);
    final accent = _leadingAccentFor(context, item);

    return ThudoSurface(
      key: ValueKey(_discussionKey(item)),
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
          _AuthorMonogramAvatar(name: item.publisher, size: 32),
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
                  item.lastReplyAtLabel != null &&
                          item.lastReplyAtLabel!.trim().isNotEmpty &&
                          item.lastReplyAtLabel!.trim() !=
                              item.publishedAtLabel.trim()
                      ? '${item.publisher} · ${item.publishedAtLabel} · 最新回复 ${item.lastReplyAtLabel} · ${item.replyCount} 条回复'
                      : '${item.publisher} · ${item.publishedAtLabel} · ${item.replyCount} 条回复',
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

  Widget _buildDetailView(BuildContext context, sdk.LearnCourseDiscussion item) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final detail = _detail;
    final displayTitle =
        (detail != null && detail.title.trim().isNotEmpty)
            ? detail.title
            : item.title;
    final displayAuthor =
        (detail != null && detail.authorName.trim().isNotEmpty)
            ? detail.authorName
            : item.publisher;
    final displayPublishedAt =
        (detail != null && detail.publishedAt.trim().isNotEmpty)
            ? detail.publishedAt
            : item.publishedAtLabel;
    final displayReplyCount = detail?.replyCount ?? item.replyCount;
    final boardName = detail?.boardName?.trim();

    return Column(
      key: const ValueKey<String>('learn-discussion-detail-view'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            _foruiButton(
              context,
              variant: FButtonVariant.ghost,
              size: FButtonSizeVariant.sm,
              onPress: _closeDetail,
              prefix: const Icon(Icons.arrow_back, size: 16),
              child: const Text('返回讨论列表'),
            ),
            const Spacer(),
            _foruiButton(
              context,
              key: const ValueKey<String>('learn-discussion-detail-refresh'),
              variant: FButtonVariant.ghost,
              size: FButtonSizeVariant.sm,
              onPress: _detailLoading ? null : () => _loadDetail(item),
              prefix: const Icon(Icons.refresh, size: 15),
              child: const Text('刷新详情'),
            ),
          ],
        ),
        ThudoFixedProgressSlot(active: _detailLoading && detail != null),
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
                          name: displayAuthor,
                          size: 36,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            displayTitle,
                            style: theme.textTheme.titleLarge?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      crossAxisAlignment: WrapCrossAlignment.center,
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
                        if (boardName != null && boardName.isNotEmpty)
                          ThudoStatusPill(
                            icon: Icons.folder_outlined,
                            label: boardName,
                            tone: ThudoStatusTone.info,
                            compact: true,
                          ),
                        ThudoStatusPill(
                          icon: Icons.person_outline,
                          label: displayAuthor,
                          tone: ThudoStatusTone.neutral,
                          compact: true,
                        ),
                        ThudoStatusPill(
                          icon: Icons.schedule_outlined,
                          label: '发布于 $displayPublishedAt',
                          tone: ThudoStatusTone.neutral,
                          compact: true,
                        ),
                        if (item.lastReplyAtLabel != null &&
                            item.lastReplyAtLabel!.trim().isNotEmpty)
                          ThudoStatusPill(
                            icon: Icons.update_outlined,
                            label: '最新回复 ${item.lastReplyAtLabel}',
                            tone: ThudoStatusTone.neutral,
                            compact: true,
                          ),
                        if (detail != null)
                          ThudoStatusPill(
                            icon: Icons.visibility_outlined,
                            label: '${detail.viewCount} 次浏览',
                            tone: ThudoStatusTone.neutral,
                            compact: true,
                          ),
                        ThudoStatusPill(
                          icon: Icons.chat_bubble_outline,
                          label: '$displayReplyCount 条回复',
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
                    const SizedBox(height: 8),
                    if (_detailLoading && detail == null)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        child: Row(
                          children: [
                            const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            ),
                            const SizedBox(width: 10),
                            Text(
                              '正在加载讨论详情与回复…',
                              style: theme.textTheme.bodyMedium?.copyWith(
                                color: scheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      )
                    else if (_detailError != null && detail == null)
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _detailError!,
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: scheme.error,
                            ),
                          ),
                          const SizedBox(height: 10),
                          _foruiButton(
                            context,
                            key: const ValueKey<String>(
                              'learn-discussion-detail-retry',
                            ),
                            variant: FButtonVariant.outline,
                            size: FButtonSizeVariant.sm,
                            onPress: () => _loadDetail(item),
                            prefix: const Icon(Icons.refresh, size: 15),
                            child: const Text('重试'),
                          ),
                        ],
                      )
                    else if (detail != null) ...[
                      if (_detailError != null) ...[
                        Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: Text(
                            '详情刷新失败，正在显示上次读取的内容：$_detailError',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: scheme.error,
                            ),
                          ),
                        ),
                      ],
                      SelectableText(
                        detail.content.trim().isNotEmpty
                            ? detail.content.trim()
                            : '（无正文内容）',
                        style: theme.textTheme.bodyMedium?.copyWith(
                          height: 1.65,
                          color: detail.content.trim().isNotEmpty
                              ? scheme.onSurface
                              : scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              if (detail != null) ...[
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
                      detail.replyCount > detail.replies.length
                          ? '回复列表（已加载 ${detail.replies.length} / ${detail.replyCount} 条）'
                          : '回复列表（共 ${detail.replies.length} 条）',
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                if (detail.replies.isEmpty)
                  ThudoSurface(
                    key: const ValueKey<String>(
                      'learn-discussion-empty-replies',
                    ),
                    padding: const EdgeInsets.all(14),
                    child: Text(
                      '暂无回复',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  )
                else
                  ...List<Widget>.generate(detail.replies.length, (index) {
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: _buildReplyCard(
                        context,
                        detail.replies[index],
                        index,
                      ),
                    );
                  }),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildReplyCard(
    BuildContext context,
    LearnDiscussionReply reply,
    int index,
  ) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final floorNumber = reply.floor ?? (index + 1);
    final replyContent = reply.content.trim();

    return ThudoSurface(
      key: ValueKey<String>(
        'learn-discussion-reply-${reply.selector.isNotEmpty ? reply.selector : index}',
      ),
      leadingAccentColor: scheme.outlineVariant,
      leadingAccentWidth: 2.5,
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              _AuthorMonogramAvatar(name: reply.authorName, size: 28),
              const SizedBox(width: 8),
              Expanded(
                child: Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      reply.authorName.trim().isNotEmpty
                          ? reply.authorName
                          : '匿名用户',
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    ThudoStatusPill(
                      label: '$floorNumber楼',
                      tone: ThudoStatusTone.neutral,
                      compact: true,
                    ),
                  ],
                ),
              ),
              if (reply.publishedAt.trim().isNotEmpty)
                Text(
                  reply.publishedAt,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
            ],
          ),
          const SizedBox(height: 8),
          SelectableText(
            replyContent.isNotEmpty ? replyContent : '（无回复内容）',
            style: theme.textTheme.bodyMedium?.copyWith(
              height: 1.6,
              color: replyContent.isNotEmpty
                  ? scheme.onSurface
                  : scheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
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
