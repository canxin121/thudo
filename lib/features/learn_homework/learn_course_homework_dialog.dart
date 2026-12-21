import 'dart:async';

import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';

import 'package:thudo/core/core.dart' hide ThudoSurface, ThudoSurfaceTone;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:thukit/learn.dart' as sdk;
import 'package:thukit/read.dart' as provenance;

import '../../data/thukit_failure.dart';
import '../../data/thukit_learn_read.dart';
import '../../state/thukit_learn_controller.dart';
import '../../data/campus_clock.dart';
import '../learn_files/learn_course_files_dialog.dart'
    show formatLearnFileSizeLabel, learnFileVisualStyle;
import '../overview/overview_data.dart';
import '../overview/widgets/overview_components.dart' hide ThudoStatusPill;
import '../overview/widgets/overview_freshness.dart';
import '../services/widgets/service_feature_frame.dart';

({String id, String title, String? code, sdk.LearnCourseReference? reference})
_extractHomeworkCourseMeta(Object course) {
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

String _homeworkStateKey(sdk.LearnHomeworkState state) => switch (state) {
  sdk.LearnHomeworkState.pending => 'pending',
  sdk.LearnHomeworkState.submitted => 'submitted',
  sdk.LearnHomeworkState.graded => 'graded',
  sdk.LearnHomeworkState.unknown => 'unknown',
};

String _homeworkKey(sdk.LearnHomework item) =>
    '${item.title}::${item.dueAt.toUtc().toIso8601String()}';

/// Read-only course homework. Rust owns assignment IDs, CSRF and both detail
/// requests; this view receives only opaque references and display fields.
class LearnCourseHomeworkDialog extends ConsumerStatefulWidget {
  const LearnCourseHomeworkDialog({
    super.key,
    required this.course,
    this.gateway,
    required this.onSessionExpired,
    this.onRequestError,
    this.embedded = false,
  });

  /// Accepts [sdk.LearnCourse] or legacy LearnCourseDto until Wave 3.
  final Object course;

  /// Deprecated: retained only for call-site compatibility until Wave 3.
  final Object? gateway;
  final VoidCallback onSessionExpired;
  final void Function(Object error)? onRequestError;
  final bool embedded;

  @override
  ConsumerState<LearnCourseHomeworkDialog> createState() =>
      _LearnCourseHomeworkDialogState();
}

class _LearnCourseHomeworkDialogState
    extends ConsumerState<LearnCourseHomeworkDialog> {
  sdk.LearnCourseReference? _resolvedCourseRef;
  sdk.LearnHomeworkList? _list;
  sdk.LearnHomeworkGradeReport? _gradeReport;
  provenance.ReadMetadata? _listMetadata;
  sdk.LearnHomework? _selected;
  sdk.LearnHomeworkDetail? _detail;
  String? _listError;
  String? _detailError;
  bool _listLoading = true;
  bool _detailLoading = false;
  bool _switchingCourse = false;

  /// Separate generation counters prevent list reloads and detail reloads from
  /// cancelling each other when returning from an authenticated WebView.
  int _listGeneration = 0;
  int _detailGeneration = 0;

  final TextEditingController _searchCtrl = TextEditingController();
  String _searchQuery = '';
  String _stateFilter = 'all';

  @override
  void initState() {
    super.initState();
    unawaited(Future<void>.microtask(_loadList));
  }

  String get _courseTitle => _extractHomeworkCourseMeta(widget.course).title;
  String get _courseId => _extractHomeworkCourseMeta(widget.course).id;

  String get _courseWebViewTarget {
    final courseRef =
        _resolvedCourseRef ?? _extractHomeworkCourseMeta(widget.course).reference;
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
    final meta = _extractHomeworkCourseMeta(widget.course);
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
    throw StateError('网络学堂课程不在当前真实课程列表中');
  }

  @override
  void didUpdateWidget(covariant LearnCourseHomeworkDialog oldWidget) {
    super.didUpdateWidget(oldWidget);
    final oldMeta = _extractHomeworkCourseMeta(oldWidget.course);
    final newMeta = _extractHomeworkCourseMeta(widget.course);
    if (oldMeta.id != newMeta.id ||
        oldMeta.title != newMeta.title ||
        oldMeta.reference != newMeta.reference) {
      _resolvedCourseRef = null;
      _searchCtrl.clear();
      _searchQuery = '';
      _stateFilter = 'all';
      unawaited(_loadList(switchingCourse: true));
    }
  }

  @override
  void dispose() {
    _listGeneration++;
    _detailGeneration++;
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadList({
    bool preserveSelection = false,
    bool switchingCourse = false,
  }) async {
    if (!mounted) return;
    final generation = ++_listGeneration;
    setState(() {
      _listLoading = true;
      _switchingCourse = switchingCourse;
      _listError = null;
      if (!preserveSelection) {
        _detailGeneration++;
        _selected = null;
        _detail = null;
        _detailError = null;
        _detailLoading = false;
      }
    });
    try {
      final read = await ref.read(thuKitLearnReadProvider.future);
      Future<
        ({
          sdk.LearnHomeworkList list,
          sdk.LearnHomeworkGradeReport? gradeReport,
          provenance.ReadMetadata metadata,
        })
      >
      fetchWithCourseRef(sdk.LearnCourseReference courseRef) async {
        try {
          final gradeResult = await read.homeworkGrades(courseRef);
          final report = gradeResult.data;
          return (
            list: sdk.LearnHomeworkList(items: report.items),
            gradeReport: report,
            metadata: gradeResult.metadata,
          );
        } on UnimplementedError {
          final readResult = await read.homework(courseRef);
          return (
            list: readResult.data,
            gradeReport: null,
            metadata: readResult.metadata,
          );
        } on UnsupportedError {
          final readResult = await read.homework(courseRef);
          return (
            list: readResult.data,
            gradeReport: null,
            metadata: readResult.metadata,
          );
        }
      }

      var courseRef = await _resolveCourseReference(read);
      ({
        sdk.LearnHomeworkList list,
        sdk.LearnHomeworkGradeReport? gradeReport,
        provenance.ReadMetadata metadata,
      })
      fetched;
      try {
        fetched = await fetchWithCourseRef(courseRef);
      } on ThuKitFailure catch (error) {
        if (error.code != 'context_mismatch') rethrow;
        _resolvedCourseRef = null;
        courseRef = await _resolveCourseReference(read, forceLookup: true);
        fetched = await fetchWithCourseRef(courseRef);
      }
      final result = fetched.list;
      final gradeReport = fetched.gradeReport;
      final metadata = fetched.metadata;
      if (!mounted || generation != _listGeneration) return;
      setState(() {
        _list = result;
        _gradeReport = gradeReport;
        _listMetadata = metadata;
        _listLoading = false;
        _switchingCourse = false;
        if (preserveSelection && _selected != null) {
          final prevKey = _homeworkKey(_selected!);
          final updated = result.items
              .where((item) => _homeworkKey(item) == prevKey)
              .firstOrNull;
          if (updated != null) {
            _selected = updated;
          }
        }
      });
    } on Object catch (error) {
      if (error is ThuKitFailure && error.code == 'context_mismatch') {
        _resolvedCourseRef = null;
      }
      widget.onRequestError?.call(error);
      if (!mounted || generation != _listGeneration) return;
      _notifyExpiry(error);
      setState(() {
        _listError = _message(error);
        _listLoading = false;
        _switchingCourse = false;
      });
    }
  }

  Future<void> _openDetail(sdk.LearnHomework item) async {
    final generation = ++_detailGeneration;
    final sameDetail =
        _detail != null &&
        _selected != null &&
        _homeworkKey(_selected!) == _homeworkKey(item);
    setState(() {
      _selected = item;
      if (!sameDetail) {
        _detail = null;
      }
      _detailError = null;
      _detailLoading = true;
    });
    try {
      final read = await ref.read(thuKitLearnReadProvider.future);
      sdk.LearnHomework resolvedItem = item;
      sdk.LearnHomeworkDetail result;
      try {
        result = (await read.homeworkDetail(item.reference)).data;
      } on ThuKitFailure catch (error) {
        if (error.code != 'context_mismatch') rethrow;
        _resolvedCourseRef = null;
        final freshCourseRef = await _resolveCourseReference(
          read,
          forceLookup: true,
        );
        List<sdk.LearnHomework> freshItems;
        try {
          freshItems = (await read.homeworkGrades(freshCourseRef)).data.items;
        } on UnimplementedError {
          freshItems = (await read.homework(freshCourseRef)).data.items;
        } on UnsupportedError {
          freshItems = (await read.homework(freshCourseRef)).data.items;
        }
        final targetKey = _homeworkKey(item);
        final matched = freshItems
            .where((candidate) => _homeworkKey(candidate) == targetKey)
            .firstOrNull;
        if (matched == null) rethrow;
        resolvedItem = matched;
        result = (await read.homeworkDetail(matched.reference)).data;
      }
      if (!mounted || generation != _detailGeneration) return;
      setState(() {
        _selected = resolvedItem;
        _detail = result;
        _detailLoading = false;
      });
    } on Object catch (error) {
      widget.onRequestError?.call(error);
      if (!mounted || generation != _detailGeneration) return;
      _notifyExpiry(error);
      setState(() {
        _detailError = _message(error);
        _detailLoading = false;
      });
    }
  }

  Future<void> _refreshAfterWebView(sdk.LearnHomework target) async {
    await _loadList(preserveSelection: true);
    if (!mounted) return;
    final current = _selected;
    if (current == null || _homeworkKey(current) != _homeworkKey(target)) {
      return;
    }
    await _openDetail(current);
  }

  void _notifyExpiry(Object error) {
    if (error is ThuKitFailure &&
        (error.code == 'session_expired' ||
            error.code == 'session_not_established' ||
            error.code == 'unauthenticated')) {
      widget.onSessionExpired();
      return;
    }
    final message = error.toString();
    if (message.contains('会话已过期') || message.contains('会话未建立')) {
      widget.onSessionExpired();
    }
  }

  String _message(Object error) {
    if (error is ThuKitFailure) return learnFailureMessage(error);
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
    if (message.contains('会话已过期')) return '学习平台服务会话已过期，请重新建立';
    if (message.contains('会话未建立')) return '学习平台服务会话未建立，请重新建立';
    return '网络学堂课程作业加载失败，请稍后重试';
  }

  OverviewSource get _listSource => switch (_listMetadata?.source) {
    provenance.ReadSource.live => OverviewSource.live,
    provenance.ReadSource.memoryCache ||
    provenance.ReadSource.clientCache ||
    provenance.ReadSource.persistentCache => OverviewSource.cache,
    _ => OverviewSource.unknown,
  };

  OverviewFreshness get _listFreshness =>
      _listMetadata?.freshness == provenance.CacheFreshness.stale
      ? OverviewFreshness.stale
      : OverviewFreshness.ready;

  DateTime? get _listGeneratedAt => _listMetadata?.observedAt;

  String _stateLabel(String value) => switch (value) {
    'pending' => '待提交',
    'submitted' => '已提交',
    'graded' => '已批改',
    _ => '状态未确认',
  };

  ({Color accent, ThudoStatusTone tone, IconData icon, int urgency}) _stateStyle(
    BuildContext context,
    sdk.LearnHomework item,
  ) {
    final scheme = Theme.of(context).colorScheme;
    final tokens = ThudoThemeExtension.of(context);
    switch (_homeworkStateKey(item.state)) {
      case 'pending':
        final due = item.dueAt.toLocal();
        {
          final diff = due.difference(DateTime.now());
          if (diff.isNegative) {
            return (
              accent: tokens.danger,
              tone: ThudoStatusTone.danger,
              icon: Icons.error_outline_rounded,
              urgency: 2,
            );
          }
          if (diff <= const Duration(hours: 48)) {
            return (
              accent: tokens.warning,
              tone: ThudoStatusTone.warning,
              icon: Icons.schedule_rounded,
              urgency: 1,
            );
          }
        }
        return (
          accent: tokens.info,
          tone: ThudoStatusTone.info,
          icon: Icons.assignment_outlined,
          urgency: 0,
        );
      case 'submitted':
        return (
          accent: tokens.success,
          tone: ThudoStatusTone.success,
          icon: Icons.check_circle_outline_rounded,
          urgency: 0,
        );
      case 'graded':
        return (
          accent: tokens.success,
          tone: ThudoStatusTone.success,
          icon: Icons.verified_outlined,
          urgency: 0,
        );
      default:
        return (
          accent: scheme.outlineVariant,
          tone: ThudoStatusTone.neutral,
          icon: Icons.help_outline_rounded,
          urgency: 0,
        );
    }
  }

  ({String label, ThudoStatusTone tone})? _countdownBadge(sdk.LearnHomework item) {
    final due = item.dueAt.toLocal();
    final now = DateTime.now();
    if (item.state == sdk.LearnHomeworkState.pending) {
      final diff = due.difference(now);
      if (diff.isNegative) {
        final overdue = now.difference(due);
        final label = overdue.inDays >= 1
            ? '已逾期 ${overdue.inDays} 天'
            : '已逾期';
        return (label: label, tone: ThudoStatusTone.danger);
      }
      if (diff.inMinutes < 60) {
        return (
          label: '剩 ${diff.inMinutes.clamp(1, 59)} 分钟',
          tone: ThudoStatusTone.danger,
        );
      }
      if (diff.inHours < 24) {
        return (label: '剩 ${diff.inHours} 小时', tone: ThudoStatusTone.warning);
      }
      if (diff.inDays < 3) {
        return (
          label: '剩 ${diff.inDays} 天 ${diff.inHours % 24} 小时',
          tone: ThudoStatusTone.warning,
        );
      }
      return (label: '剩 ${diff.inDays} 天', tone: ThudoStatusTone.info);
    }
    return null;
  }

  String _fileKind(sdk.LearnHomeworkAttachmentKind value) => switch (value) {
    sdk.LearnHomeworkAttachmentKind.assignment => '作业附件',
    sdk.LearnHomeworkAttachmentKind.answer => '参考答案附件',
    sdk.LearnHomeworkAttachmentKind.submitted => '提交附件',
    sdk.LearnHomeworkAttachmentKind.grade => '批改附件',
    sdk.LearnHomeworkAttachmentKind.unknown => '附件',
  };

  String _deadline(DateTime value) {
    return campusDeadlineLabel(value.toLocal(), DateTime.now());
  }

  String _formatNumericGrade(double value) {
    if ((value - value.roundToDouble()).abs() < 1e-6) {
      return value.round().toString();
    }
    return value.toStringAsFixed(2).replaceFirst(RegExp(r'\.?0+$'), '');
  }

  String? _formatGradeLabel({
    double? grade,
    String? gradeLevel,
    String? gradeDisplay,
  }) {
    final level = gradeLevel?.trim();
    if (grade != null && grade.isFinite) {
      final score = _formatNumericGrade(grade);
      if (level != null && level.isNotEmpty) {
        return '$score 分 · $level';
      }
      return '$score 分';
    }
    final display = gradeDisplay?.trim();
    if (display != null && display.isNotEmpty) {
      return display;
    }
    if (level != null && level.isNotEmpty) {
      return level;
    }
    return null;
  }

  Widget _buildGradeBadge(
    BuildContext context, {
    required Key key,
    required String label,
    required double? grade,
  }) {
    final theme = Theme.of(context);
    final tokens = ThudoThemeExtension.of(context);
    final scheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final accent = grade == null
        ? scheme.primary
        : (grade < 60 ? tokens.warning : tokens.success);
    return Container(
      key: key,
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: accent.withValues(alpha: isDark ? 0.22 : 0.12),
        borderRadius: BorderRadius.circular(ThudoRadius.pill),
        border: Border.all(
          color: accent.withValues(alpha: isDark ? 0.42 : 0.28),
        ),
      ),
      child: Text(
        label,
        style: theme.textTheme.labelMedium?.copyWith(
          color: accent,
          fontWeight: FontWeight.w700,
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
      ),
    );
  }

  String _buildListSummaryText(List<sdk.LearnHomework> items) {
    final sourceSuffix = switch (_listSource) {
      OverviewSource.live => ' · 实时读取',
      OverviewSource.cache => ' · 缓存数据',
      OverviewSource.unknown => '',
    };
    final report = _gradeReport;
    if (report != null) {
      if (report.numericGradedCount <= 0 ||
          report.averageGrade == null ||
          !report.averageGrade!.isFinite) {
        return '课程作业 ${report.totalCount} 项$sourceSuffix';
      }
      return '课程作业 ${report.totalCount} 项 · 已评分 ${report.numericGradedCount} 项 · 均分 ${_formatNumericGrade(report.averageGrade!)}$sourceSuffix';
    }
    final numericGrades = items
        .map((e) => e.grade)
        .whereType<double>()
        .where((g) => g.isFinite)
        .toList();
    if (numericGrades.isEmpty) {
      return '课程作业 ${items.length} 项$sourceSuffix';
    }
    final avg = numericGrades.reduce((a, b) => a + b) / numericGrades.length;
    return '课程作业 ${items.length} 项 · 已评分 ${numericGrades.length} 项 · 均分 ${_formatNumericGrade(avg)}$sourceSuffix';
  }

  List<sdk.LearnHomework> _filteredItems(List<sdk.LearnHomework> raw) {
    final q = _searchQuery.trim().toLowerCase();
    return raw.where((item) {
      if (_stateFilter != 'all' && _homeworkStateKey(item.state) != _stateFilter) return false;
      if (q.isNotEmpty && !item.title.toLowerCase().contains(q)) return false;
      return true;
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final screen = MediaQuery.sizeOf(context);
    final dialogWidth = (screen.width * 0.90).clamp(320.0, 920.0);
    final dialogHeight = (screen.height * 0.85).clamp(400.0, 720.0);

    final actions = <Widget>[
      _foruiButton(
        context,
        variant: FButtonVariant.outline,
        size: FButtonSizeVariant.sm,
        onPress: () => openAuthenticatedWebView(
          context,
          title: '$_courseTitle · 作业',
          url: CampusWebViewRegistry.learnCourseHomeworkListUrl(
            _courseWebViewTarget,
          ),
          subtitle: '网络学堂 · 免登录作业页',
          onClosed: () {
            if (!mounted) return;
            final current = _selected;
            if (current != null) {
              unawaited(_refreshAfterWebView(current));
            } else {
              unawaited(_loadList());
            }
          },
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
    ];

    final backButton = _selected == null
        ? null
        : _foruiButton(
            context,
            variant: FButtonVariant.ghost,
            size: FButtonSizeVariant.sm,
            onPress: () => setState(() {
              _detailGeneration++;
              _selected = null;
              _detail = null;
              _detailError = null;
              _detailLoading = false;
            }),
            prefix: const Icon(Icons.arrow_back, size: 16),
            child: const Text('返回作业列表'),
          );

    final switchedBody = ThudoAnimatedSwitcher(
      duration: ThudoMotion.normal,
      slideOffset: _selected != null
          ? const Offset(0.06, 0)
          : const Offset(-0.06, 0),
      child: _selected == null
          ? KeyedSubtree(
              key: const ValueKey<String>('learn-homework-list'),
              child: _listBody(),
            )
          : KeyedSubtree(
              key: ValueKey<String>(
                'learn-homework-detail-${_homeworkKey(_selected!)}',
              ),
              child: _detailBody(),
            ),
    );

    if (widget.embedded) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 8,
              runSpacing: 6,
              children: [?backButton, ...actions],
            ),
            const SizedBox(height: 6),
            ThudoFixedProgressSlot(
              active:
                  (_listLoading && _list != null) ||
                  (_detailLoading && _detail != null),
            ),
            Expanded(child: switchedBody),
          ],
        ),
      );
    }

    return ServiceFeatureFrame(
      title: const Text('网络学堂 · 课程作业'),
      actions: actions,
      content: SizedBox(
        width: dialogWidth,
        height: dialogHeight,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              _courseTitle,
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 8),
            if (backButton != null) ...[
              Align(alignment: Alignment.centerLeft, child: backButton),
              const SizedBox(height: 6),
            ],
            ThudoFixedProgressSlot(
              active:
                  (_listLoading && _list != null) ||
                  (_detailLoading && _detail != null),
            ),
            Expanded(child: switchedBody),
          ],
        ),
      ),
    );
  }

  Widget _listBody() {
    final list = _list;
    if (list == null) {
      if (_listLoading) {
        return const ThudoListSkeleton(itemCount: 5, showLeadingAccent: true);
      }
      if (_listError != null) {
        return _errorBody(_listError!, _loadList);
      }
      return const SizedBox.shrink();
    }

    final pendingCount = list.items.where((e) => e.state == sdk.LearnHomeworkState.pending).length;
    final submittedCount = list.items
        .where((e) => e.state == sdk.LearnHomeworkState.submitted)
        .length;
    final gradedCount = list.items.where((e) => e.state == sdk.LearnHomeworkState.graded).length;
    final visible = _filteredItems(list.items);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (list.items.isNotEmpty) ...[
          LayoutBuilder(
            builder: (context, constraints) {
              final searchRow = Row(
                children: [
                  Expanded(
                    child: ThudoTextField(
                      key: const ValueKey<String>('learn-homework-search'),
                      controller: _searchCtrl,
                      hint: '搜索作业标题…',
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
              final filterPills = Wrap(
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 6,
                runSpacing: 6,
                children: [
                  ThudoFilterPill(
                    label: '全部 (${list.items.length})',
                    selected: _stateFilter == 'all',
                    expand: false,
                    onPressed: () => setState(() => _stateFilter = 'all'),
                  ),
                  ThudoFilterPill(
                    label: '待提交 ($pendingCount)',
                    selected: _stateFilter == 'pending',
                    expand: false,
                    onPressed: () => setState(() => _stateFilter = 'pending'),
                  ),
                  ThudoFilterPill(
                    label: '已提交 ($submittedCount)',
                    selected: _stateFilter == 'submitted',
                    expand: false,
                    onPressed: () => setState(() => _stateFilter = 'submitted'),
                  ),
                  ThudoFilterPill(
                    label: '已批改 ($gradedCount)',
                    selected: _stateFilter == 'graded',
                    expand: false,
                    onPressed: () => setState(() => _stateFilter = 'graded'),
                  ),
                ],
              );
              if (constraints.maxWidth >= 720) {
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Expanded(child: searchRow),
                    const SizedBox(width: 8),
                    filterPills,
                  ],
                );
              }
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  searchRow,
                  const SizedBox(height: 8),
                  filterPills,
                ],
              );
            },
          ),
          const SizedBox(height: 6),
        ],
        Row(
          children: [
            Expanded(child: Text(_buildListSummaryText(list.items))),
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
        const SizedBox(height: 8),
        Expanded(
          child: ThudoStaleOverlay(
            stale: _listLoading && _switchingCourse,
            staleOpacity: 0.9,
            child: list.items.isEmpty
                ? const Center(child: Text('本课程暂无作业'))
                : visible.isEmpty
                ? Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Text('没有符合筛选条件的作业'),
                        const SizedBox(height: 8),
                        _foruiButton(
                          context,
                          variant: FButtonVariant.ghost,
                          size: FButtonSizeVariant.sm,
                          onPress: () {
                            _searchCtrl.clear();
                            setState(() {
                              _searchQuery = '';
                              _stateFilter = 'all';
                            });
                          },
                          child: const Text('重置筛选'),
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
                        for (final item in visible)
                          _buildHomeworkCard(context, item),
                      ],
                    ),
                  ),
          ),
        ),
      ],
    );
  }

  Widget _buildHomeworkCard(BuildContext context, sdk.LearnHomework item) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final stateStyle = _stateStyle(context, item);
    final countdown = _countdownBadge(item);
    final gradedHint = item.state == sdk.LearnHomeworkState.graded && item.gradedAt != null
        ? '已批改'
        : _stateLabel(_homeworkStateKey(item.state));
    final gradeLabel = _formatGradeLabel(
      grade: item.grade,
      gradeLevel: item.gradeLevel,
      gradeDisplay: item.gradeDisplay,
    );
    final isOverdue = stateStyle.urgency == 2;
    final isImminent = stateStyle.urgency == 1;
    final isHighContrast = isOverdue || isImminent;
    final deadlineColor = isHighContrast
        ? stateStyle.accent
        : scheme.onSurfaceVariant;

    final card = ThudoSurface(
      key: ValueKey(_homeworkKey(item)),
      onTap: item.detailAvailable ? () => _openDetail(item) : null,
      leadingAccentColor: stateStyle.accent,
      leadingAccentWidth: isHighContrast ? 3.0 : 2.5,
      padding: const EdgeInsets.fromLTRB(13, 9, 12, 9),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: isHighContrast
                        ? FontWeight.w700
                        : FontWeight.w600,
                    height: 1.3,
                  ),
                ),
                const SizedBox(height: 5),
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    ThudoStatusPill(
                      label: gradedHint,
                      tone: stateStyle.tone,
                      icon: stateStyle.icon,
                      compact: true,
                    ),
                    if (item.isLateSubmission)
                      const ThudoStatusPill(
                        label: '补交',
                        tone: ThudoStatusTone.warning,
                        icon: Icons.history_toggle_off_rounded,
                        compact: true,
                      ),
                    if (countdown != null)
                      ThudoStatusPill(
                        label: countdown.label,
                        tone: countdown.tone,
                        icon: Icons.timer_outlined,
                        compact: true,
                      ),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.event_outlined,
                          size: 13,
                          color: deadlineColor,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          '截止 ${_deadline(item.dueAt)}',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: deadlineColor,
                            fontWeight: isHighContrast
                                ? FontWeight.w600
                                : FontWeight.w400,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          if (gradeLabel != null) ...[
            _buildGradeBadge(
              context,
              key: ValueKey<String>('learn-homework-grade-${_homeworkKey(item)}'),
              label: gradeLabel,
              grade: item.grade,
            ),
            const SizedBox(width: 6),
          ],
          if (item.detailAvailable)
            Icon(
              Icons.chevron_right,
              size: 18,
              color: isHighContrast
                  ? stateStyle.accent
                  : scheme.onSurfaceVariant,
            )
          else
            ThudoStatusPill(
              label: '详情未提供',
              tone: ThudoStatusTone.neutral,
              compact: true,
            ),
        ],
      ),
    );

    if (!isHighContrast) return card;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: stateStyle.accent.withValues(
          alpha: isOverdue
              ? (isDark ? 0.12 : 0.06)
              : (isDark ? 0.09 : 0.045),
        ),
        borderRadius: ThudoRadius.large,
      ),
      child: card,
    );
  }

  Widget _detailBody() {
    if (_detailLoading && _detail == null) {
      return const ThudoDetailDialogSkeleton();
    }
    if (_detailError != null && _detail == null) {
      return _errorBody(_detailError!, () => _openDetail(_selected!));
    }
    final item = _selected;
    final detail = _detail;
    if (item == null || detail == null) return const SizedBox.shrink();
    final stateStyle = _stateStyle(context, item);
    final countdown = _countdownBadge(item);
    final resolvedGrade = detail.grade ?? item.grade;
    final resolvedGradeLevel = detail.gradeLevel ?? item.gradeLevel;
    final resolvedGradeDisplay = detail.gradeDisplay ?? item.gradeDisplay;
    final resolvedGraderName = detail.graderName ?? item.graderName;
    final resolvedGradeContent = detail.gradeContent ?? item.gradeContent;
    final resolvedGradedAt = detail.gradedAt ?? item.gradedAt;
    final detailGradeLabel = _formatGradeLabel(
      grade: resolvedGrade,
      gradeLevel: resolvedGradeLevel,
      gradeDisplay: resolvedGradeDisplay,
    );
    final tabularSmallStyle = Theme.of(context).textTheme.bodySmall?.copyWith(
      color: Theme.of(context).colorScheme.onSurfaceVariant,
      fontFeatures: const [FontFeature.tabularFigures()],
    );

    void openHomeworkWebView({String? attachmentName}) {
      final isGraded = item.state == sdk.LearnHomeworkState.graded;
      openAuthenticatedWebView(
        context,
        title: attachmentName == null
            ? item.title
            : '${item.title} · $attachmentName',
        url: CampusWebViewRegistry.learnHomeworkUrl(
          _courseWebViewTarget,
          sdk.LearnClient.homeworkWebViewToken(item.reference) ??
              _homeworkKey(item),
          state: _homeworkStateKey(item.state),
        ),
        subtitle: attachmentName == null
            ? (isGraded ? '网络学堂 · 作业批阅与成绩' : '网络学堂 · 作业提交页')
            : '网络学堂 · 作业附件查看与下载',
        onClosed: () {
          if (!mounted) return;
          unawaited(_refreshAfterWebView(item));
        },
      );
    }

    return ListView(
      children: [
        if (_detailError != null) ...[
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text(
              '更新未完成，正在显示上次读取的作业详情：$_detailError',
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ),
        ],
        ThudoSurface(
          leadingAccentColor: stateStyle.accent,
          padding: const EdgeInsets.fromLTRB(18, 16, 16, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                item.title,
                style: Theme.of(context).textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  ThudoStatusPill(
                    label: _stateLabel(_homeworkStateKey(item.state)),
                    tone: stateStyle.tone,
                    icon: stateStyle.icon,
                    compact: true,
                  ),
                  if (detailGradeLabel != null)
                    _buildGradeBadge(
                      context,
                      key: ValueKey<String>(
                        'learn-homework-detail-grade-${_homeworkKey(item)}',
                      ),
                      label: detailGradeLabel,
                      grade: resolvedGrade,
                    ),
                  if (countdown != null)
                    ThudoStatusPill(
                      label: countdown.label,
                      tone: countdown.tone,
                      icon: Icons.timer_outlined,
                      compact: true,
                    ),
                  Text(
                    '截止 ${_deadline(item.dueAt)}',
                    style: tabularSmallStyle,
                  ),
                  if (item.submittedAt != null)
                    Text(
                      '提交于 ${_deadline(item.submittedAt!)}',
                      style: tabularSmallStyle,
                    ),
                  if (resolvedGradedAt != null)
                    Text(
                      '批改于 ${_deadline(resolvedGradedAt)}',
                      style: tabularSmallStyle,
                    ),
                ],
              ),
              const SizedBox(height: 12),
              Align(
                alignment: Alignment.centerLeft,
                child: _foruiButton(
                  context,
                  variant: FButtonVariant.primary,
                  size: FButtonSizeVariant.sm,
                  onPress: () => openHomeworkWebView(),
                  prefix: const Icon(Icons.upload_file_outlined, size: 16),
                  child: const Text('在免登录学堂提交/查看'),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        _buildGradeDetailCard(
          context,
          gradeLabel: detailGradeLabel,
          grade: resolvedGrade,
          graderName: resolvedGraderName,
          gradedAt: resolvedGradedAt,
          gradeContent: resolvedGradeContent,
        ),
        _detailSection(
          context,
          title: '作业说明',
          icon: Icons.description_outlined,
          content: detail.description,
        ),
        _detailSection(
          context,
          title: '参考答案',
          icon: Icons.fact_check_outlined,
          content: detail.answerContent,
        ),
        _detailSection(
          context,
          title: '提交内容',
          icon: Icons.assignment_turned_in_outlined,
          content: detail.submittedContent,
        ),
        if (detail.attachments.isNotEmpty) ...[
          Text('附件', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 8),
          for (final file in detail.attachments) ...[
            Builder(
              builder: (context) {
                final visual = learnFileVisualStyle(file.name);
                final formattedSize = formatLearnFileSizeLabel(file.size);
                return Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: ThudoTile(
                    prefix: Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        color: visual.color.withValues(alpha: 0.12),
                        borderRadius: ThudoRadius.small,
                      ),
                      child: Icon(visual.icon, color: visual.color, size: 20),
                    ),
                    title: Text(file.name),
                    subtitle: Text(
                      [
                        _fileKind(file.kind),
                        ?formattedSize,
                      ].join(' · '),
                    ),
                    onTap: () =>
                        openHomeworkWebView(attachmentName: file.name),
                    suffix: ThudoIconButton(
                      tooltip: '下载或查看 ${file.name}',
                      onPressed: () =>
                          openHomeworkWebView(attachmentName: file.name),
                      icon: const Icon(Icons.download_outlined, size: 18),
                    ),
                  ),
                );
              },
            ),
          ],
        ],
      ],
    );
  }

  Widget _buildGradeDetailCard(
    BuildContext context, {
    required String? gradeLabel,
    required double? grade,
    required String? graderName,
    required DateTime? gradedAt,
    required String? gradeContent,
  }) {
    final cleanedComment =
        gradeContent == null ? '' : _cleanHomeworkHtml(gradeContent);
    final grader = graderName?.trim() ?? '';
    final hasAny =
        gradeLabel != null ||
        grader.isNotEmpty ||
        cleanedComment.isNotEmpty;
    if (!hasAny) return const SizedBox.shrink();

    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final tokens = ThudoThemeExtension.of(context);
    final accent = grade == null
        ? scheme.primary
        : (grade < 60 ? tokens.warning : tokens.success);

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: ThudoSurface(
        leadingAccentColor: accent,
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.grade_outlined, size: 17, color: accent),
                const SizedBox(width: 8),
                Text(
                  '批阅与成绩',
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const Spacer(),
                if (gradeLabel != null)
                  Text(
                    gradeLabel,
                    style: theme.textTheme.titleMedium?.copyWith(
                      color: accent,
                      fontWeight: FontWeight.w700,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
              ],
            ),
            if (grader.isNotEmpty || gradedAt != null) ...[
              const SizedBox(height: 8),
              Wrap(
                spacing: 12,
                runSpacing: 4,
                children: [
                  if (grader.isNotEmpty)
                    Text(
                      '批阅人：$grader',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  if (gradedAt != null)
                    Text(
                      '批改时间：${_deadline(gradedAt)}',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                ],
              ),
            ],
            if (cleanedComment.isNotEmpty) ...[
              const SizedBox(height: 10),
              _HomeworkStructuredContent(text: cleanedComment),
            ],
          ],
        ),
      ),
    );
  }

  Widget _detailSection(
    BuildContext context, {
    required String title,
    required IconData icon,
    required String? content,
  }) {
    if (content == null || content.trim().isEmpty) {
      return const SizedBox.shrink();
    }
    final cleaned = _cleanHomeworkHtml(content);
    if (cleaned.isEmpty) return const SizedBox.shrink();
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: ThudoSurface(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, size: 17, color: scheme.primary),
                const SizedBox(width: 8),
                Text(
                  title,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            _HomeworkStructuredContent(text: cleaned),
          ],
        ),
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

class _HomeworkStructuredContent extends StatelessWidget {
  const _HomeworkStructuredContent({required this.text});

  final String text;

  static final RegExp _bulletPattern = RegExp(r'^[•\-*·▪◦]\s*(.+)$');
  static final RegExp _numberedPattern = RegExp(
    r'^(\d+[.、)）]|[（(]\d+[)）]|[一二三四五六七八九十]+[、.])\s*(.+)$',
  );

  bool _isHeadingLine(String line) {
    if (line.length > 28) return false;
    return line.endsWith('：') || line.endsWith(':');
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final bodyStyle = theme.textTheme.bodyMedium?.copyWith(
      height: 1.65,
      color: scheme.onSurface,
    );
    final headingStyle = theme.textTheme.titleSmall?.copyWith(
      fontWeight: FontWeight.w600,
      height: 1.45,
      color: scheme.onSurface,
    );

    final paragraphs = text
        .split(RegExp(r'\n\s*\n'))
        .map((p) => p.trim())
        .where((p) => p.isNotEmpty)
        .toList();

    if (paragraphs.length == 1 && !paragraphs.first.contains('\n')) {
      final single = paragraphs.first;
      if (!_bulletPattern.hasMatch(single) &&
          !_numberedPattern.hasMatch(single)) {
        return SelectionArea(child: Text(single, style: bodyStyle));
      }
    }

    final children = <Widget>[];
    for (var pIndex = 0; pIndex < paragraphs.length; pIndex++) {
      if (pIndex > 0) {
        children.add(const SizedBox(height: 10));
      }
      final lines = paragraphs[pIndex]
          .split('\n')
          .map((l) => l.trim())
          .where((l) => l.isNotEmpty)
          .toList();

      for (var lIndex = 0; lIndex < lines.length; lIndex++) {
        final line = lines[lIndex];
        final prevIsStructured = lIndex > 0 &&
            (_bulletPattern.hasMatch(lines[lIndex - 1]) ||
                _numberedPattern.hasMatch(lines[lIndex - 1]));
        final bulletMatch = _bulletPattern.firstMatch(line);
        final numberedMatch = _numberedPattern.firstMatch(line);

        if (lIndex > 0) {
          children.add(
            SizedBox(
              height: (bulletMatch != null ||
                      numberedMatch != null ||
                      prevIsStructured)
                  ? 5
                  : 6,
            ),
          );
        }

        if (bulletMatch != null) {
          final itemText = bulletMatch.group(1)!.trim();
          children.add(
            Padding(
              padding: const EdgeInsets.only(left: 8),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(top: 1, right: 8),
                    child: Text(
                      '•',
                      style: bodyStyle?.copyWith(
                        color: scheme.primary,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  Expanded(
                    child: Text(
                      itemText,
                      style: bodyStyle?.copyWith(height: 1.6),
                    ),
                  ),
                ],
              ),
            ),
          );
        } else if (numberedMatch != null) {
          final marker = numberedMatch.group(1)!.trim();
          final itemText = numberedMatch.group(2)!.trim();
          children.add(
            Padding(
              padding: const EdgeInsets.only(left: 4),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    margin: const EdgeInsets.only(top: 2, right: 8),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 5,
                      vertical: 1,
                    ),
                    decoration: BoxDecoration(
                      color: scheme.primary.withValues(alpha: 0.10),
                      borderRadius: BorderRadius.circular(5),
                    ),
                    child: Text(
                      marker,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: scheme.primary,
                        fontWeight: FontWeight.w700,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                  Expanded(
                    child: Text(
                      itemText,
                      style: bodyStyle?.copyWith(height: 1.6),
                    ),
                  ),
                ],
              ),
            ),
          );
        } else if (lines.length > 1 &&
            lIndex < lines.length - 1 &&
            _isHeadingLine(line)) {
          children.add(
            Padding(
              padding: EdgeInsets.only(top: lIndex > 0 ? 4 : 0),
              child: Text(line, style: headingStyle),
            ),
          );
        } else {
          children.add(Text(line, style: bodyStyle));
        }
      }
    }

    return SelectionArea(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: children,
      ),
    );
  }
}

/// Cleans raw HTML fragments commonly returned by Learn homework descriptions
/// into readable plain text with preserved paragraphs and list items.
String _cleanHomeworkHtml(String raw) {
  var text = raw;
  text = text.replaceAll(RegExp(r'<br\s*/?>', caseSensitive: false), '\n');
  text = text.replaceAll(
    RegExp(r'</(p|div|tr|h[1-6]|blockquote)>', caseSensitive: false),
    '\n',
  );
  text = text.replaceAll(RegExp(r'<li[^>]*>', caseSensitive: false), '• ');
  text = text.replaceAll(RegExp(r'</li>', caseSensitive: false), '\n');
  text = text.replaceAll(RegExp(r'<[^>]+>'), '');
  text = text
      .replaceAll('&nbsp;', ' ')
      .replaceAll('&lt;', '<')
      .replaceAll('&gt;', '>')
      .replaceAll('&amp;', '&')
      .replaceAll('&quot;', '"')
      .replaceAll('&#39;', "'")
      .replaceAll('&ldquo;', '“')
      .replaceAll('&rdquo;', '”')
      .replaceAll('&mdash;', '—');
  text = text.replaceAllMapped(RegExp(r'&#(\d+);'), (m) {
    final code = int.tryParse(m.group(1) ?? '');
    return code == null ? m.group(0)! : String.fromCharCode(code);
  });
  text = text.replaceAll(RegExp(r'\r\n?'), '\n');
  text = text.replaceAll(RegExp(r'[ \t]+\n'), '\n');
  text = text.replaceAll(RegExp(r'\n{3,}'), '\n\n');
  return text.trim();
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
