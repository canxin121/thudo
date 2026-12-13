import 'dart:async';

import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:thudo/core/core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/campus_runtime.dart';
import '../../src/rust/api/runtime.dart' as runtime_api;
import '../../state/campus_auth_controller.dart';

/// Read-only native view for Tsinghua Hetang Yuketang (荷塘雨课堂).
///
/// Displays enrolled courses, classroom activities (replays, presentations,
/// cards/homework/quizzes), and centered [ThudoDialog] details. Interactive
/// actions stay in the authenticated WebView.
class YuketangReadPage extends ConsumerStatefulWidget {
  const YuketangReadPage({super.key, this.gateway});

  /// Optional gateway override for widget/unit tests.
  final P3CampusRuntimeGateway? gateway;

  @override
  ConsumerState<YuketangReadPage> createState() => _YuketangReadPageState();
}

class _YuketangReadPageState extends ConsumerState<YuketangReadPage> {
  static const int _pageSize = 20;

  runtime_api.YuketangUserInfoDto? _userInfo;
  bool _loadingCourses = false;
  String? _coursesError;
  List<runtime_api.YuketangCourseDto> _courses = const [];

  runtime_api.YuketangCourseDto? _selectedCourse;
  bool _loadingActivities = false;
  bool _loadingMoreActivities = false;
  String? _activitiesError;
  List<runtime_api.YuketangActivityDto> _activities = const [];
  int _activitiesPage = 1;
  bool _hasMoreActivities = false;
  BigInt _totalActivities = BigInt.zero;

  @override
  void initState() {
    super.initState();
    unawaited(_loadUserInfo());
    unawaited(_loadCourses());
  }

  Future<P3CampusRuntimeGateway?> _resolveGateway() async {
    if (widget.gateway != null) {
      return widget.gateway;
    }
    try {
      final gw = await ref.read(campusRuntimeProvider.future);
      return gw is P3CampusRuntimeGateway ? gw as P3CampusRuntimeGateway : null;
    } catch (_) {
      return null;
    }
  }

  Future<void> _loadUserInfo() async {
    final gw = await _resolveGateway();
    if (!mounted || gw == null) return;
    try {
      final res = await gw.loadYuketangUserInfo();
      if (!mounted) return;
      if (_normalizeError(res.error) != null ||
          res.user.name.trim().isEmpty) {
        return;
      }
      setState(() {
        _userInfo = res.user;
      });
    } catch (_) {
      // Silently degrade when user profile lookup fails so course loading is never blocked.
    }
  }

  Future<void> _loadCourses() async {
    if (!mounted) return;
    setState(() {
      _loadingCourses = true;
      _coursesError = null;
    });
    final gw = await _resolveGateway();
    if (!mounted) return;
    if (gw == null) {
      setState(() {
        _loadingCourses = false;
        _coursesError = '当前运行时未启用雨课堂只读服务，请点击右上角在浏览器中打开';
      });
      return;
    }
    try {
      final res = await gw.loadYuketangCourses();
      if (!mounted) return;
      setState(() {
        _loadingCourses = false;
        _courses = res.courses;
        _coursesError = _normalizeError(res.error);
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loadingCourses = false;
        _coursesError = '加载雨课堂课程失败：$e';
      });
    }
  }

  Future<void> _selectCourse(runtime_api.YuketangCourseDto course) async {
    if (!mounted) return;
    setState(() {
      _selectedCourse = course;
      _loadingActivities = true;
      _loadingMoreActivities = false;
      _activitiesError = null;
      _activities = const [];
      _activitiesPage = 1;
      _hasMoreActivities = false;
      _totalActivities = BigInt.zero;
    });
    await _fetchActivities(course: course, page: 1, append: false);
  }

  Future<void> _loadMoreActivities() async {
    final course = _selectedCourse;
    if (course == null || _loadingMoreActivities || !_hasMoreActivities) {
      return;
    }
    setState(() {
      _loadingMoreActivities = true;
    });
    await _fetchActivities(
      course: course,
      page: _activitiesPage + 1,
      append: true,
    );
  }

  Future<void> _fetchActivities({
    required runtime_api.YuketangCourseDto course,
    required int page,
    required bool append,
  }) async {
    final gw = await _resolveGateway();
    if (!mounted || _selectedCourse?.classroomId != course.classroomId) return;
    if (gw == null) {
      setState(() {
        _loadingActivities = false;
        _loadingMoreActivities = false;
        _activitiesError = '当前运行时未启用雨课堂只读服务';
      });
      return;
    }
    try {
      final res = await gw.loadYuketangActivities(
        classroomId: course.classroomId,
        page: page,
        offset: _pageSize,
      );
      if (!mounted || _selectedCourse?.classroomId != course.classroomId) {
        return;
      }
      setState(() {
        _loadingActivities = false;
        _loadingMoreActivities = false;
        _activities = append
            ? <runtime_api.YuketangActivityDto>[..._activities, ...res.activities]
            : res.activities;
        _activitiesPage = res.page;
        _hasMoreActivities = res.hasMore;
        _totalActivities = res.total;
        _activitiesError = _normalizeError(res.error);
      });
    } catch (e) {
      if (!mounted || _selectedCourse?.classroomId != course.classroomId) {
        return;
      }
      setState(() {
        _loadingActivities = false;
        _loadingMoreActivities = false;
        _activitiesError = '加载课堂活动失败：$e';
      });
    }
  }

  Future<void> _refreshAll() async {
    unawaited(_loadUserInfo());
    await _loadCourses();
    final selected = _selectedCourse;
    if (mounted && selected != null) {
      await _selectCourse(selected);
    }
  }

  void _openInWebView({String? url, String? title}) {
    final resolvedUrl =
        (url != null &&
            (url.startsWith('https://') || url.startsWith('http://')))
        ? url
        : CampusWebViewRegistry.rainClassroomUrl;
    unawaited(
      openAuthenticatedWebView(
        context,
        title: title ?? '荷塘雨课堂',
        url: resolvedUrl,
        subtitle: '清华大学荷塘雨课堂在线教学与课件互动平台',
      ),
    );
  }

  Future<void> _openActivityDetail(runtime_api.YuketangActivityDto activity) async {
    final gw = await _resolveGateway();
    if (!mounted) return;
    await showThudoDialog<void>(
      context: context,
      builder: (_) => _YuketangActivityDetailDialog(
        activity: activity,
        gateway: gw,
        onOpenWebView: (url) => _openInWebView(
          url: url,
          title: activity.title.isNotEmpty ? activity.title : '荷塘雨课堂',
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final wide = MediaQuery.sizeOf(context).width >= 760;

    return ThudoPageScaffold(
      title: const Text('荷塘雨课堂'),
      actions: [
        ThudoIconButton(
          tooltip: '刷新',
          onPressed: _loadingCourses ? null : () => unawaited(_refreshAll()),
          icon: const Icon(Icons.refresh_outlined),
        ),
        _foruiButton(
          context,
          variant: FButtonVariant.secondary,
          size: FButtonSizeVariant.sm,
          onPress: () => _openInWebView(),
          prefix: const Icon(Icons.open_in_browser_outlined, size: 16),
          child: const Text('在浏览器中打开雨课堂'),
        ),
      ],
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (_userInfo != null) ...[
                _buildUserInfoBanner(theme, _userInfo!),
                const SizedBox(height: 12),
              ],
              Expanded(
                child: wide
                    ? Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          SizedBox(
                            width: 320,
                            child: _buildCoursePane(theme),
                          ),
                          const SizedBox(width: 16),
                          Expanded(
                            child: _buildActivityPane(theme, showBack: false),
                          ),
                        ],
                      )
                    : (_selectedCourse == null
                          ? _buildCoursePane(theme)
                          : _buildActivityPane(theme, showBack: true)),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildUserInfoBanner(
    ThemeData theme,
    runtime_api.YuketangUserInfoDto user,
  ) {
    final tags = <String>[
      if ((user.schoolName ?? '').trim().isNotEmpty) user.schoolName!.trim(),
      if ((user.schoolNumber ?? '').trim().isNotEmpty)
        '学号：${user.schoolNumber!.trim()}',
      if ((user.email ?? '').trim().isNotEmpty) user.email!.trim(),
    ];
    return ThudoSurface(
      key: const ValueKey<String>('yuketang-user-info-banner'),
      tone: ThudoSurfaceTone.subtle,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      child: Row(
        children: [
          CircleAvatar(
            radius: 16,
            backgroundColor: theme.colorScheme.primaryContainer,
            child: Icon(
              Icons.person_outline,
              size: 18,
              color: theme.colorScheme.onPrimaryContainer,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Wrap(
              spacing: 10,
              runSpacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  user.name.trim(),
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                for (final tag in tags)
                  Text(
                    tag,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCoursePane(ThemeData theme) {
    return ThudoSurface(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Text('我的课程', style: theme.textTheme.titleMedium),
              const Spacer(),
              if (_courses.isNotEmpty)
                Text(
                  '${_courses.length} 门',
                  style: theme.textTheme.bodySmall,
                ),
            ],
          ),
          const SizedBox(height: 12),
          Expanded(
            child: _loadingCourses
                ? const Center(child: ThudoActivityIndicator(size: 24))
                : _coursesError != null
                ? Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(_coursesError!, textAlign: TextAlign.center),
                        const SizedBox(height: 12),
                        _foruiButton(
          context,
                          variant: FButtonVariant.outline,
                          size: FButtonSizeVariant.sm,
                          onPress: () => unawaited(_loadCourses()),
                          prefix: const Icon(Icons.refresh_outlined, size: 16),
                          child: const Text('重试'),
                        ),
                      ],
                    ),
                  )
                : _courses.isEmpty
                ? const Center(child: Text('暂无荷塘雨课堂课程'))
                : ListView.separated(
                    itemCount: _courses.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 8),
                    itemBuilder: (context, index) {
                      final course = _courses[index];
                      final selected =
                          _selectedCourse?.classroomId == course.classroomId;
                      final metaParts = <String>[
                        if (course.classroomName.trim().isNotEmpty)
                          course.classroomName.trim(),
                        if ((course.teacherName ?? '').trim().isNotEmpty)
                          course.teacherName!.trim(),
                        if ((course.term ?? '').trim().isNotEmpty)
                          course.term!.trim(),
                      ];
                      return DecoratedBox(
                        decoration: BoxDecoration(
                          color: selected
                              ? theme.colorScheme.primaryContainer.withValues(
                                  alpha: 0.45,
                                )
                              : theme.colorScheme.surfaceContainerLow,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: selected
                                ? theme.colorScheme.primary.withValues(alpha: 0.55)
                                : theme.colorScheme.outlineVariant.withValues(
                                    alpha: 0.65,
                                  ),
                          ),
                        ),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(11),
                          child: ThudoTappable(
                            onTap: () => unawaited(_selectCourse(course)),
                            child: IntrinsicHeight(
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  Container(
                                    width: 4,
                                    color: selected
                                        ? theme.colorScheme.primary
                                        : theme.colorScheme.primary.withValues(
                                            alpha: 0.25,
                                          ),
                                  ),
                                  Expanded(
                                    child: Padding(
                                      padding: const EdgeInsets.fromLTRB(
                                        12,
                                        11,
                                        12,
                                        11,
                                      ),
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            course.courseName.isNotEmpty
                                                ? course.courseName
                                                : course.classroomName,
                                            style: theme.textTheme.titleSmall
                                                ?.copyWith(
                                                  fontWeight: FontWeight.w700,
                                                ),
                                          ),
                                          if (metaParts.isNotEmpty) ...[
                                            const SizedBox(height: 4),
                                            Text(
                                              metaParts.join(' · '),
                                              style: theme.textTheme.bodySmall
                                                  ?.copyWith(
                                                    color: theme
                                                        .colorScheme
                                                        .onSurfaceVariant,
                                                  ),
                                            ),
                                          ],
                                        ],
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildActivityPane(ThemeData theme, {required bool showBack}) {
    final selected = _selectedCourse;
    return ThudoSurface(
      padding: const EdgeInsets.all(16),
      child: selected == null
          ? const Center(child: Text('点击左侧课程查看课堂活动、课件与回放'))
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    if (showBack) ...[
                      ThudoIconButton(
                        tooltip: '返回课程列表',
                        onPressed: () => setState(() {
                          _selectedCourse = null;
                          _activities = const [];
                          _activitiesError = null;
                        }),
                        icon: const Icon(Icons.arrow_back_outlined),
                      ),
                      const SizedBox(width: 4),
                    ],
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            selected.courseName.isNotEmpty
                                ? selected.courseName
                                : selected.classroomName,
                            style: theme.textTheme.titleMedium,
                          ),
                          if (selected.classroomName.trim().isNotEmpty ||
                              (selected.teacherName ?? '').trim().isNotEmpty)
                            Text(
                              [
                                if (selected.classroomName.trim().isNotEmpty)
                                  selected.classroomName.trim(),
                                if ((selected.teacherName ?? '')
                                    .trim()
                                    .isNotEmpty)
                                  selected.teacherName!.trim(),
                              ].join(' · '),
                              style: theme.textTheme.bodySmall,
                            ),
                        ],
                      ),
                    ),
                    if (_totalActivities > BigInt.zero)
                      Text(
                        '共 $_totalActivities 项',
                        style: theme.textTheme.bodySmall,
                      ),
                  ],
                ),
                const SizedBox(height: 12),
                Expanded(
                  child: _loadingActivities
                      ? const Center(child: ThudoActivityIndicator(size: 24))
                      : _activitiesError != null
                      ? Center(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                _activitiesError!,
                                textAlign: TextAlign.center,
                              ),
                              const SizedBox(height: 12),
                              _foruiButton(
          context,
                                variant: FButtonVariant.outline,
                                size: FButtonSizeVariant.sm,
                                onPress: () =>
                                    unawaited(_selectCourse(selected)),
                                prefix: const Icon(
                                  Icons.refresh_outlined,
                                  size: 16,
                                ),
                                child: const Text('重试'),
                              ),
                            ],
                          ),
                        )
                      : _activities.isEmpty
                      ? const Center(child: Text('该课程暂无课堂活动'))
                      : ListView.separated(
                          itemCount:
                              _activities.length + (_hasMoreActivities ? 1 : 0),
                          separatorBuilder: (_, _) => const SizedBox(height: 8),
                          itemBuilder: (context, index) {
                            if (index >= _activities.length) {
                              return Center(
                                child: _foruiButton(
          context,
                                  variant: FButtonVariant.ghost,
                                  size: FButtonSizeVariant.sm,
                                  onPress: _loadingMoreActivities
                                      ? null
                                      : () => unawaited(_loadMoreActivities()),
                                  child: Text(
                                    _loadingMoreActivities
                                        ? '正在加载更多...'
                                        : '加载更多活动',
                                  ),
                                ),
                              );
                            }
                            final activity = _activities[index];
                            final meta = <String>[
                              _activityKindLabel(activity.kind),
                              if ((activity.status ?? '').trim().isNotEmpty)
                                activity.status!.trim(),
                              if (activity.problemCount != null &&
                                  activity.problemCount! > 0)
                                '${activity.problemCount} 题',
                              if ((activity.createdAt ?? '').trim().isNotEmpty)
                                activity.createdAt!.trim(),
                              if ((activity.deadline ?? '').trim().isNotEmpty)
                                '截止 ${activity.deadline!.trim()}',
                            ];
                            return Material(
                              color: theme.colorScheme.surfaceContainerLow,
                              borderRadius: BorderRadius.circular(12),
                              child: ThudoTappable(
                                onTap: () =>
                                    unawaited(_openActivityDetail(activity)),
                                child: Padding(
                                  padding: const EdgeInsets.all(12),
                                  child: Row(
                                    children: [
                                      Icon(
                                        _activityKindIcon(activity.kind),
                                        size: 20,
                                        color: theme.colorScheme.primary,
                                      ),
                                      const SizedBox(width: 12),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              activity.title,
                                              style: theme.textTheme.titleSmall,
                                            ),
                                            const SizedBox(height: 4),
                                            Text(
                                              meta.join(' · '),
                                              style: theme.textTheme.bodySmall,
                                            ),
                                          ],
                                        ),
                                      ),
                                      const Icon(
                                        Icons.chevron_right_outlined,
                                        size: 18,
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            );
                          },
                        ),
                ),
              ],
            ),
    );
  }
}

class _YuketangActivityDetailDialog extends StatefulWidget {
  const _YuketangActivityDetailDialog({
    required this.activity,
    required this.gateway,
    required this.onOpenWebView,
  });

  final runtime_api.YuketangActivityDto activity;
  final P3CampusRuntimeGateway? gateway;
  final void Function(String? url) onOpenWebView;

  @override
  State<_YuketangActivityDetailDialog> createState() =>
      _YuketangActivityDetailDialogState();
}

class _YuketangActivityDetailDialogState
    extends State<_YuketangActivityDetailDialog> {
  bool _loading = true;
  String? _error;
  runtime_api.YuketangReplayInfoDto? _replay;
  runtime_api.YuketangPresentationDetailDto? _presentation;
  runtime_api.YuketangCardDetailDto? _card;
  runtime_api.YuketangPresentationDetailDto? _lessonPresentation;
  bool _loadingLessonPresentation = false;
  String? _lessonPresentationError;

  @override
  void initState() {
    super.initState();
    unawaited(_loadDetail());
  }

  BigInt? _parsePositiveBigInt(String? raw) {
    final trimmed = raw?.trim();
    if (trimmed == null || trimmed.isEmpty) return null;
    final parsed = BigInt.tryParse(trimmed);
    if (parsed == null || parsed <= BigInt.zero) return null;
    return parsed;
  }

  Future<void> _loadLessonPresentation({
    required BigInt lessonId,
    required BigInt presentationId,
  }) async {
    final gw = widget.gateway;
    if (gw == null) return;
    if (!mounted) return;
    setState(() {
      _loadingLessonPresentation = true;
      _lessonPresentationError = null;
    });
    try {
      final res = await gw.loadYuketangLessonPresentationDetail(
        lessonId: lessonId,
        presentationId: presentationId,
      );
      if (!mounted) return;
      final error = _normalizeError(res.error);
      setState(() {
        _loadingLessonPresentation = false;
        _lessonPresentation = error == null ? res.presentation : null;
        _lessonPresentationError = error;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loadingLessonPresentation = false;
        _lessonPresentationError = '加载单节课件失败：$e';
      });
    }
  }

  Future<void> _loadDetail() async {
    final gw = widget.gateway;
    if (gw == null) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = '当前运行时未启用雨课堂详情读取';
      });
      return;
    }
    final kind = widget.activity.kind.toLowerCase();
    final linkedId = _parsePositiveBigInt(widget.activity.coursewareId);
    try {
      if (kind == 'replay' || kind == 'lesson') {
        final res = await gw.loadYuketangReplayInfo(
          lessonId: widget.activity.id,
        );
        if (!mounted) return;
        setState(() {
          _loading = false;
          _replay = res.replay;
          _error = _normalizeError(res.error);
        });
        if (linkedId != null) {
          unawaited(
            _loadLessonPresentation(
              lessonId: widget.activity.id,
              presentationId: linkedId,
            ),
          );
        }
      } else if (kind == 'lesson_presentation' && linkedId != null) {
        final res = await gw.loadYuketangLessonPresentationDetail(
          lessonId: widget.activity.id,
          presentationId: linkedId,
        );
        if (!mounted) return;
        setState(() {
          _loading = false;
          _presentation = res.presentation;
          _error = _normalizeError(res.error);
        });
      } else if (kind == 'presentation') {
        runtime_api.YuketangPresentationDetailResultDto? lessonResult;
        if (linkedId != null) {
          try {
            final res = await gw.loadYuketangLessonPresentationDetail(
              lessonId: linkedId,
              presentationId: widget.activity.id,
            );
            if (_normalizeError(res.error) == null) {
              lessonResult = res;
            }
          } catch (_) {
            // Fall back to standard presentation detail when lesson endpoint fails.
          }
        }
        final res =
            lessonResult ??
            await gw.loadYuketangPresentationDetail(
              presentationId: widget.activity.id,
            );
        if (!mounted) return;
        setState(() {
          _loading = false;
          _presentation = res.presentation;
          _error = _normalizeError(res.error);
        });
      } else {
        final res = await gw.loadYuketangCardDetail(
          classroomId: widget.activity.classroomId,
          cardId: widget.activity.id,
        );
        if (!mounted) return;
        setState(() {
          _loading = false;
          _card = res.card;
          _error = _normalizeError(res.error);
        });
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = '加载活动详情失败：$e';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final videoUrl = _replay?.videoUrl;

    return ThudoDialog(
      title: Text(
        widget.activity.title.isNotEmpty
            ? widget.activity.title
            : _activityKindLabel(widget.activity.kind),
      ),
      body: SizedBox(
        width: 480,
        child: _loading
            ? const Padding(
                padding: EdgeInsets.symmetric(vertical: 24),
                child: Center(child: ThudoActivityIndicator(size: 24)),
              )
            : _error != null
            ? Text(_error!)
            : SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '类型：${_activityKindLabel(widget.activity.kind)}',
                      style: theme.textTheme.bodySmall,
                    ),
                    const SizedBox(height: 12),
                    if (_replay != null) ..._buildReplayContent(theme, _replay!),
                    if (_loadingLessonPresentation ||
                        _lessonPresentation != null ||
                        _lessonPresentationError != null) ...[
                      const SizedBox(height: 16),
                      _buildLessonPresentationSection(theme),
                    ],
                    if (_presentation != null)
                      ..._buildPresentationContent(theme, _presentation!),
                    if (_card != null) ..._buildCardContent(theme, _card!),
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
          child: const Text('关闭'),
        ),
        _foruiButton(
          context,
          variant: FButtonVariant.secondary,
          size: FButtonSizeVariant.sm,
          onPress: () => widget.onOpenWebView(videoUrl),
          prefix: const Icon(Icons.open_in_browser_outlined, size: 16),
          child: const Text('在 WebView 中打开'),
        ),
      ],
    );
  }

  List<Widget> _buildReplayContent(
    ThemeData theme,
    runtime_api.YuketangReplayInfoDto replay,
  ) {
    return [
      Text(replay.title, style: theme.textTheme.titleSmall),
      const SizedBox(height: 8),
      if (replay.durationSeconds != null)
        Text('时长：${_formatDuration(replay.durationSeconds!)}'),
      if ((replay.createdAt ?? '').trim().isNotEmpty)
        Text('录制时间：${replay.createdAt!.trim()}'),
      if ((replay.videoUrl ?? '').trim().isNotEmpty) ...[
        const SizedBox(height: 8),
        Text(
          '回放地址：${replay.videoUrl!.trim()}',
          style: theme.textTheme.bodySmall,
        ),
      ],
    ];
  }

  Widget _buildLessonPresentationSection(ThemeData theme) {
    final linkedId = _parsePositiveBigInt(widget.activity.coursewareId);
    return ThudoSurface(
      key: const ValueKey<String>('yuketang-lesson-presentation-section'),
      tone: ThudoSurfaceTone.subtle,
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('单节课件详情', style: theme.textTheme.titleSmall),
          const SizedBox(height: 8),
          if (_loadingLessonPresentation)
            const Row(
              children: [
                ThudoActivityIndicator(size: 14, label: '正在加载单节课件'),
                SizedBox(width: 8),
                Text('正在加载单节课件…'),
              ],
            )
          else if (_lessonPresentation != null)
            ..._buildPresentationContent(theme, _lessonPresentation!)
          else if (_lessonPresentationError != null) ...[
            Text(
              _lessonPresentationError!,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.error,
              ),
            ),
            if (linkedId != null) ...[
              const SizedBox(height: 6),
              _foruiButton(
          context,
                variant: FButtonVariant.ghost,
                size: FButtonSizeVariant.sm,
                onPress: () => unawaited(
                  _loadLessonPresentation(
                    lessonId: widget.activity.id,
                    presentationId: linkedId,
                  ),
                ),
                prefix: const Icon(Icons.refresh_outlined, size: 16),
                child: const Text('重试加载单节课件'),
              ),
            ],
          ],
        ],
      ),
    );
  }

  List<Widget> _buildPresentationContent(
    ThemeData theme,
    runtime_api.YuketangPresentationDetailDto presentation,
  ) {
    return [
      Text(presentation.title, style: theme.textTheme.titleSmall),
      const SizedBox(height: 8),
      Text('共 ${presentation.slides.length} 页课件'),
      const SizedBox(height: 8),
      ..._buildSlidesList(presentation.slides),
    ];
  }

  List<Widget> _buildCardContent(
    ThemeData theme,
    runtime_api.YuketangCardDetailDto card,
  ) {
    return [
      Text(card.title, style: theme.textTheme.titleSmall),
      const SizedBox(height: 8),
      Text('共 ${card.slideCount} 页内容'),
      const SizedBox(height: 8),
      ..._buildSlidesList(card.slides),
    ];
  }

  List<Widget> _buildSlidesList(List<runtime_api.YuketangSlideDto> slides) {
    if (slides.isEmpty) {
      return const [Text('暂无页面预览信息')];
    }
    return [
      for (final slide in slides)
        Padding(
          padding: const EdgeInsets.only(bottom: 4),
          child: Text(
            slide.hasProblem
                ? '第 ${slide.index + 1} 页 · 含随堂习题'
                : '第 ${slide.index + 1} 页',
          ),
        ),
    ];
  }
}

String? _normalizeError(String? error) {
  final trimmed = error?.trim();
  return (trimmed == null || trimmed.isEmpty) ? null : trimmed;
}

String _activityKindLabel(String kind) => switch (kind.toLowerCase()) {
  'replay' || 'lesson' => '课堂回放',
  'presentation' => '教学课件',
  'homework' => '课后作业',
  'quiz' => '随堂测验',
  'announcement' => '课程公告',
  'card' => '教学卡片',
  _ => '课堂活动',
};

IconData _activityKindIcon(String kind) => switch (kind.toLowerCase()) {
  'replay' || 'lesson' => Icons.ondemand_video_outlined,
  'presentation' => Icons.slideshow_outlined,
  'homework' => Icons.assignment_outlined,
  'quiz' => Icons.quiz_outlined,
  'announcement' => Icons.campaign_outlined,
  _ => Icons.article_outlined,
};

String _formatDuration(BigInt seconds) {
  final total = seconds.toInt();
  if (total < 0) return '00:00';
  final hours = total ~/ 3600;
  final minutes = (total % 3600) ~/ 60;
  final secs = total % 60;
  final mm = minutes.toString().padLeft(2, '0');
  final ss = secs.toString().padLeft(2, '0');
  if (hours > 0) {
    return '${hours.toString().padLeft(2, '0')}:$mm:$ss';
  }
  return '$mm:$ss';
}


Widget _foruiButton(
  BuildContext context, {
  Key? key,
  FButtonVariant variant = FButtonVariant.primary,
  FButtonSizeVariant size = FButtonSizeVariant.sm,
  required VoidCallback? onPress,
  Widget? prefix,
  required Widget child,
}) {
  final button = ThudoButton(
    key: key,
    variant: variant,
    size: size,
    onPress: onPress,
    prefix: prefix,
    child: child,
  );
  if (hasForuiTheme(context)) return button;
  final isDark = Theme.of(context).brightness == Brightness.dark;
  return FTheme(
    data: isDark ? FTheme.neutral.dark.desktop : FTheme.neutral.light.desktop,
    child: button,
  );
}
