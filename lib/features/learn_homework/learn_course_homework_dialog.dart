import 'dart:async';

import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';

import 'package:thudo/core/core.dart';

import '../../data/campus_runtime.dart';
import '../../data/campus_clock.dart';
import '../overview/overview_data.dart';
import '../overview/widgets/overview_freshness.dart';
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
    // The list itself has no persistent cache behind it, so a reload keeps the
    // rows that are already on screen and only adds an "updating" note.  An
    // empty dialog stays empty until the read actually succeeds.
    setState(() {
      _listLoading = true;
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

  /// The Rust list read is live-only today, but the label is derived from the
  /// fields the validator actually verified instead of assuming it.
  OverviewSource get _listSource => switch (_list?.source) {
    'cache' => OverviewSource.cache,
    'live' => OverviewSource.live,
    _ => OverviewSource.unknown,
  };

  OverviewFreshness get _listFreshness => _list?.status == 'stale'
      ? OverviewFreshness.stale
      : OverviewFreshness.ready;

  DateTime? get _listGeneratedAt {
    final raw = _list?.generatedAt;
    return raw == null ? null : parseCampusInstant(raw);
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
      _foruiButton(
        context,
        variant: FButtonVariant.outline,
        size: FButtonSizeVariant.sm,
        onPress: () => openAuthenticatedWebView(
          context,
          title: '${widget.course.title} · 作业',
          url: CampusWebViewRegistry.learnCourseHomeworkListUrl(
            widget.course.courseId,
          ),
          subtitle: '网络学堂 · 免登录作业页',
          onClosed: _loadList,
        ),
        prefix: const Icon(Icons.open_in_browser_outlined, size: 16),
        child: const Text('学堂作业页'),
      ),
      if (_selected == null &&
          _listError == null &&
          (_list != null || _listLoading))
        _foruiButton(
        context,
          variant: FButtonVariant.ghost,
          size: FButtonSizeVariant.sm,
          onPress: _listLoading ? null : _loadList,
          prefix: _listLoading
              ? const ThudoActivityIndicator(size: 16)
              : const Icon(Icons.refresh, size: 16),
          child: Text(_listLoading ? '正在更新' : '刷新作业'),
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
              child: _foruiButton(
        context,
                variant: FButtonVariant.ghost,
                size: FButtonSizeVariant.sm,
                onPress: () => setState(() {
                  _generation++;
                  _selected = null;
                  _detail = null;
                  _detailError = null;
                  _detailLoading = false;
                }),
                prefix: const Icon(Icons.arrow_back, size: 16),
                child: const Text('返回作业列表'),
              ),
            ),
          Expanded(child: _selected == null ? _listBody() : _detailBody()),
        ],
      ),
    ),
  );

  Widget _listBody() {
    final list = _list;
    if (list == null) {
      if (_listLoading) {
        return const Center(child: ThudoActivityIndicator());
      }
      if (_listError != null) {
        return _errorBody(_listError!, _loadList);
      }
      return const SizedBox.shrink();
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(child: Text('课程作业 ${list.items.length} 项 · 实时读取')),
            if (_listLoading)
              Text('正在更新', style: Theme.of(context).textTheme.bodySmall),
            OverviewFreshnessBadge(
              scope: '课程作业',
              source: _listSource,
              freshness: _listFreshness,
              generatedAt: _listGeneratedAt,
            ),
          ],
        ),
        if (_listError != null) ...[
          const SizedBox(height: 8),
          Text(
            '更新未完成，正在显示上次读取的作业：$_listError',
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
        ],
        const SizedBox(height: 12),
        Expanded(
          child: list.items.isEmpty
              ? const Center(child: Text('本课程暂无作业'))
              : ListView.builder(
                  itemCount: list.items.length,
                  itemBuilder: (context, index) {
                    final item = list.items[index];
                    return ThudoTile(
                      key: ValueKey(item.selector),
                      title: Text(item.title),
                      subtitle: Text(
                        '${_stateLabel(item.state)} · 截止 ${_deadline(item.dueAt)}',
                      ),
                      suffix: item.detailAvailable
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
    if (_detailLoading) return const Center(child: ThudoActivityIndicator());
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
        const SizedBox(height: 12),
        Align(
          alignment: Alignment.centerLeft,
          child: _foruiButton(
        context,
            variant: FButtonVariant.primary,
            size: FButtonSizeVariant.sm,
            onPress: () => openAuthenticatedWebView(
              context,
              title: item.title,
              url: CampusWebViewRegistry.learnHomeworkUrl(
                widget.course.courseId,
                item.selector,
              ),
              subtitle: '网络学堂 · 作业提交页',
              onClosed: () {
                _loadList();
                if (_selected != null) {
                  _openDetail(_selected!);
                }
              },
            ),
            prefix: const Icon(Icons.upload_file_outlined, size: 16),
            child: const Text('在免登录学堂提交/查看'),
          ),
        ),
        const SizedBox(height: 18),
        _detailSection('作业说明', detail.description),
        _detailSection('参考答案', detail.answerContent),
        _detailSection('提交内容', detail.submittedContent),
        if (detail.attachments.isNotEmpty) ...[
          Text('附件', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 8),
          for (final file in detail.attachments)
            ThudoTile(
              prefix: const Icon(Icons.attach_file),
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
        _foruiButton(
        context,
          variant: FButtonVariant.outline,
          size: FButtonSizeVariant.sm,
          onPress: retry,
          prefix: const Icon(Icons.refresh, size: 16),
          child: const Text('重试'),
        ),
      ],
    ),
  );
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
