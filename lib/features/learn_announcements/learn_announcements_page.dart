import '../services/widgets/service_feature_frame.dart';
import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/core.dart';
import '../../data/campus_runtime.dart';
import '../services/widgets/service_action_views.dart';

/// Converts only the known public Learn failure categories to UI text. Raw FFI
/// diagnostics are never rendered in the dialog.
String learnAnnouncementsErrorMessage(Object error) {
  final message = error.toString();
  final normalized = message.toLowerCase();
  final runtimeMessage = learnRuntimeErrorMessage(error);
  if (runtimeMessage != null) {
    if (runtimeMessage.contains('服务会话已过期')) {
      return '网络学堂服务会话已过期，请重新建立';
    }
    if (runtimeMessage.contains('服务会话未建立')) {
      return '网络学堂服务会话未建立，请重新建立';
    }
    return runtimeMessage;
  }
  if (message.contains('没有网络学堂公告能力')) {
    return '网络学堂公告服务暂时不可用，请稍后重试';
  }
  if (message.contains('服务会话未建立') || message.contains('请先完成登录')) {
    return '网络学堂服务会话未建立，请重新建立';
  }
  if (message.contains('服务会话已过期')) {
    return '网络学堂服务会话已过期，请重新建立';
  }
  if (message.contains('课程列表响应未确认')) {
    return '网络学堂课程暂时无法显示，请稍后重试';
  }
  if (message.contains('公告响应未确认')) {
    return '网络学堂公告暂时无法显示，请稍后重试';
  }
  if (normalized.contains('session has expired') ||
      normalized.contains('session expired')) {
    return '网络学堂服务会话已过期，请重新建立';
  }
  if (message.contains('服务会话未建立') ||
      message.contains('请先完成登录') ||
      normalized.contains('session is not established') ||
      normalized.contains('session not established')) {
    return '网络学堂服务会话未建立，请重新建立';
  }
  if (normalized.contains('learning course') ||
      normalized.contains('learn course')) {
    return '网络学堂课程暂时无法显示，请稍后重试';
  }
  if (normalized.contains('learning announcement') ||
      normalized.contains('learn announcement')) {
    return '网络学堂公告暂时无法显示，请稍后重试';
  }
  if (normalized.contains('network') ||
      normalized.contains('transport') ||
      normalized.contains('http request failed') ||
      message.contains('网络连接失败')) {
    return '网络学堂网络连接失败，请稍后重试';
  }
  return '网络学堂公告加载失败，请稍后重试';
}

class LearnAnnouncementsDialog extends StatefulWidget {
  const LearnAnnouncementsDialog({
    super.key,
    required this.gatewayFuture,
    required this.onSessionExpired,
    this.onRequestError,
    this.initialCourseId,
  });

  final Future<LearnAnnouncementsRuntimeGateway> gatewayFuture;
  final VoidCallback onSessionExpired;
  final void Function(Object error)? onRequestError;
  final String? initialCourseId;

  @override
  State<LearnAnnouncementsDialog> createState() =>
      _LearnAnnouncementsDialogState();
}

enum _LearnAnnouncementsPhase {
  loadingCourses,
  loadingAnnouncements,
  ready,
  emptyCourses,
  emptyAnnouncements,
  error,
}

class _LearnAnnouncementsDialogState extends State<LearnAnnouncementsDialog> {
  LearnAnnouncementsRuntimeGateway? _gateway;
  List<LearnCourse> _courses = const [];
  String? _courseSource;
  String? _courseStatus;
  List<LearnAnnouncement> _announcements = const [];
  String? _announcementSource;
  String? _announcementStatus;
  String? _selectedCourseId;
  String? _errorMessage;
  String? _refreshError;
  bool _refreshing = false;
  _LearnAnnouncementsPhase _phase = _LearnAnnouncementsPhase.loadingCourses;
  var _generation = 0;

  bool get _isBusy =>
      _phase == _LearnAnnouncementsPhase.loadingCourses ||
      _phase == _LearnAnnouncementsPhase.loadingAnnouncements;

  bool get _hasSessionProblem {
    final message = _errorMessage;
    return message != null &&
        (message.contains('服务会话已过期') || message.contains('服务会话未建立'));
  }

  @override
  void initState() {
    super.initState();
    Future<void>.microtask(_loadCourses);
  }

  Future<({List<LearnCourse> courses, String source, String status})>
  _fetchCourses(
    LearnAnnouncementsRuntimeGateway gateway, {
    RuntimeReadPolicy? policy,
  }) async {
    if (policy != null && gateway is SwrPolicyRuntimeGateway) {
      final payload = validateLearnCourseList(
        await (gateway as SwrPolicyRuntimeGateway).loadLearnCoursesWithPolicy(
          policy,
        ),
      );
      return (
        courses: payload.courses,
        source: payload.source,
        status: payload.status,
      );
    }
    if (gateway case final LearnCourseListRuntimeGateway sourceAware) {
      final payload = validateLearnCourseList(
        await sourceAware.loadLearnCourseList(),
      );
      return (
        courses: payload.courses,
        source: payload.source,
        status: payload.status,
      );
    }
    final courses = _validatedCourses(await gateway.loadLearnCourses());
    // Older deterministic gateways expose only a live list.  The
    // production gateway implements the source-aware capability above.
    return (courses: courses, source: 'live', status: 'ready');
  }

  Future<
    ({List<LearnAnnouncement> announcements, String source, String status})
  >
  _fetchAnnouncements(
    LearnAnnouncementsRuntimeGateway gateway,
    String courseId, {
    RuntimeReadPolicy? policy,
  }) async {
    if (policy != null && gateway is SwrPolicyRuntimeGateway) {
      final payload = validateLearnAnnouncementList(
        await (gateway as SwrPolicyRuntimeGateway)
            .loadLearnAnnouncementListWithPolicy(
              courseId: courseId,
              policy: policy,
            ),
        courseId: courseId,
      );
      return (
        announcements: payload.announcements,
        source: payload.source,
        status: payload.status,
      );
    }
    if (gateway case final LearnAnnouncementListRuntimeGateway sourceAware) {
      final payload = validateLearnAnnouncementList(
        await sourceAware.loadLearnAnnouncementList(courseId: courseId),
        courseId: courseId,
      );
      return (
        announcements: payload.announcements,
        source: payload.source,
        status: payload.status,
      );
    }
    final announcements = _validatedAnnouncements(
      await gateway.loadLearnAnnouncements(courseId: courseId),
      courseId: courseId,
    );
    return (announcements: announcements, source: 'live', status: 'ready');
  }

  Future<void> _loadCourses({bool forceRefresh = false}) async {
    final generation = ++_generation;
    if (mounted) {
      setState(() {
        _phase = _LearnAnnouncementsPhase.loadingCourses;
        _courses = const [];
        _courseSource = null;
        _courseStatus = null;
        _announcements = const [];
        _announcementSource = null;
        _announcementStatus = null;
        _selectedCourseId = null;
        _errorMessage = null;
        _refreshError = null;
        _refreshing = false;
      });
    }

    try {
      final gateway = await widget.gatewayFuture;
      if (!mounted || generation != _generation) {
        return;
      }
      _gateway = gateway;

      if (!forceRefresh && gateway is SwrPolicyRuntimeGateway) {
        try {
          final cachedCourses = await _fetchCourses(
            gateway,
            policy: RuntimeReadPolicy.cacheOnly,
          );
          if (!mounted || generation != _generation) {
            return;
          }
          _courses = List<LearnCourse>.unmodifiable(cachedCourses.courses);
          _courseSource = cachedCourses.source;
          _courseStatus = cachedCourses.status;
          if (cachedCourses.courses.isNotEmpty) {
            _selectedCourseId =
                cachedCourses.courses.any(
                  (course) => course.courseId == widget.initialCourseId,
                )
                ? widget.initialCourseId
                : cachedCourses.courses.first.courseId;
            await _loadSelectedAnnouncements(
              generation: generation,
              refreshCoursesInBackground: true,
            );
            return;
          }
        } on Object {
          // Cache miss: fall through to normal load.
        }
      }

      final fetched = await _fetchCourses(
        gateway,
        policy: gateway is SwrPolicyRuntimeGateway
            ? (forceRefresh
                  ? RuntimeReadPolicy.refresh
                  : RuntimeReadPolicy.preferFreshCache)
            : null,
      );
      if (!mounted || generation != _generation) {
        return;
      }
      _courses = List<LearnCourse>.unmodifiable(fetched.courses);
      _courseSource = fetched.source;
      _courseStatus = fetched.status;
      if (fetched.courses.isEmpty) {
        setState(() => _phase = _LearnAnnouncementsPhase.emptyCourses);
        return;
      }
      _selectedCourseId =
          fetched.courses.any(
            (course) => course.courseId == widget.initialCourseId,
          )
          ? widget.initialCourseId
          : fetched.courses.first.courseId;
      setState(() {
        _phase = _LearnAnnouncementsPhase.loadingAnnouncements;
        _errorMessage = null;
      });
      await _loadSelectedAnnouncements(
        generation: generation,
        forceRefresh: forceRefresh,
      );
    } on Object catch (error) {
      _reportError(error, generation);
    }
  }

  Future<void> _loadSelectedAnnouncements({
    int? generation,
    bool forceRefresh = false,
    bool refreshCoursesInBackground = false,
  }) async {
    final gateway = _gateway;
    final courseId = _selectedCourseId;
    if (gateway == null || courseId == null || courseId.trim().isEmpty) {
      await _loadCourses(forceRefresh: forceRefresh);
      return;
    }

    final requestGeneration = generation ?? ++_generation;
    final retainExisting =
        forceRefresh &&
        (_phase == _LearnAnnouncementsPhase.ready ||
            _phase == _LearnAnnouncementsPhase.emptyAnnouncements);

    if (mounted) {
      if (retainExisting) {
        setState(() {
          _refreshing = true;
          _refreshError = null;
        });
      } else if (generation == null) {
        setState(() {
          _phase = _LearnAnnouncementsPhase.loadingAnnouncements;
          _announcements = const [];
          _errorMessage = null;
          _refreshError = null;
          _refreshing = false;
        });
      }
    }

    if (!forceRefresh && gateway is SwrPolicyRuntimeGateway) {
      try {
        final cached = await _fetchAnnouncements(
          gateway,
          courseId,
          policy: RuntimeReadPolicy.cacheOnly,
        );
        if (!mounted || requestGeneration != _generation) {
          return;
        }
        setState(() {
          _announcements = List<LearnAnnouncement>.unmodifiable(
            cached.announcements,
          );
          _announcementSource = cached.source;
          _announcementStatus = cached.status;
          _errorMessage = null;
          _refreshError = null;
          _phase = cached.announcements.isEmpty
              ? _LearnAnnouncementsPhase.emptyAnnouncements
              : _LearnAnnouncementsPhase.ready;
          _refreshing = true;
        });
        await _refreshLiveInBackground(
          gateway: gateway,
          courseId: courseId,
          generation: requestGeneration,
          refreshCourses: refreshCoursesInBackground,
        );
        return;
      } on Object {
        // Cache miss: fall through to preferFreshCache load.
      }
    }

    try {
      final fetched = await _fetchAnnouncements(
        gateway,
        courseId,
        policy: gateway is SwrPolicyRuntimeGateway
            ? (forceRefresh
                  ? RuntimeReadPolicy.refresh
                  : RuntimeReadPolicy.preferFreshCache)
            : null,
      );
      if (!mounted || requestGeneration != _generation) {
        return;
      }
      setState(() {
        _announcements = List<LearnAnnouncement>.unmodifiable(
          fetched.announcements,
        );
        _announcementSource = fetched.source;
        _announcementStatus = fetched.status;
        _errorMessage = null;
        _refreshError = null;
        _refreshing = false;
        _phase = fetched.announcements.isEmpty
            ? _LearnAnnouncementsPhase.emptyAnnouncements
            : _LearnAnnouncementsPhase.ready;
      });
      if (refreshCoursesInBackground && gateway is SwrPolicyRuntimeGateway) {
        unawaited(
          _refreshLiveInBackground(
            gateway: gateway,
            courseId: courseId,
            generation: requestGeneration,
            refreshCourses: true,
            refreshAnnouncements: false,
          ),
        );
      }
    } on Object catch (error) {
      if (retainExisting) {
        _reportRefreshError(error, requestGeneration);
      } else {
        _reportError(error, requestGeneration);
      }
    }
  }

  Future<void> _refreshLiveInBackground({
    required LearnAnnouncementsRuntimeGateway gateway,
    required String courseId,
    required int generation,
    bool refreshCourses = false,
    bool refreshAnnouncements = true,
  }) async {
    try {
      if (refreshCourses) {
        final liveCourses = await _fetchCourses(
          gateway,
          policy: RuntimeReadPolicy.refresh,
        );
        if (!mounted || generation != _generation) return;
        setState(() {
          _courses = List<LearnCourse>.unmodifiable(liveCourses.courses);
          _courseSource = liveCourses.source;
          _courseStatus = liveCourses.status;
        });
      }
      if (refreshAnnouncements) {
        final liveAnnouncements = await _fetchAnnouncements(
          gateway,
          courseId,
          policy: RuntimeReadPolicy.refresh,
        );
        if (!mounted || generation != _generation) return;
        setState(() {
          _announcements = List<LearnAnnouncement>.unmodifiable(
            liveAnnouncements.announcements,
          );
          _announcementSource = liveAnnouncements.source;
          _announcementStatus = liveAnnouncements.status;
          _refreshError = null;
          _phase = liveAnnouncements.announcements.isEmpty
              ? _LearnAnnouncementsPhase.emptyAnnouncements
              : _LearnAnnouncementsPhase.ready;
        });
      }
    } on Object catch (error) {
      _reportRefreshError(error, generation);
    } finally {
      if (mounted && generation == _generation) {
        setState(() => _refreshing = false);
      }
    }
  }

  void _reportRefreshError(Object error, int generation) {
    widget.onRequestError?.call(error);
    if (!mounted || generation != _generation) {
      return;
    }
    final message = learnAnnouncementsErrorMessage(error);
    final isSession =
        message.contains('服务会话已过期') || message.contains('服务会话未建立');
    setState(() {
      _refreshing = false;
      if (isSession) {
        _phase = _LearnAnnouncementsPhase.error;
        _errorMessage = message;
        _refreshError = null;
      } else {
        _refreshError = '更新未完成，以下为上次读取的结果。$message';
      }
    });
  }

  void _reportError(Object error, int generation) {
    widget.onRequestError?.call(error);
    if (!mounted || generation != _generation) {
      return;
    }
    setState(() {
      _phase = _LearnAnnouncementsPhase.error;
      _errorMessage = learnAnnouncementsErrorMessage(error);
      _refreshError = null;
      _refreshing = false;
      _announcements = const [];
      _announcementSource = null;
      _announcementStatus = null;
    });
  }

  Future<void> _retry() async {
    if (_courses.isEmpty || _gateway == null) {
      await _loadCourses(forceRefresh: true);
    } else {
      await _loadSelectedAnnouncements(forceRefresh: true);
    }
  }

  void _selectCourse(String? courseId) {
    if (_isBusy || courseId == null || courseId == _selectedCourseId) {
      return;
    }
    setState(() {
      _selectedCourseId = courseId;
      _errorMessage = null;
      _announcementSource = null;
      _announcementStatus = null;
      _phase = _LearnAnnouncementsPhase.loadingAnnouncements;
      _announcements = const [];
    });
    unawaited(_loadSelectedAnnouncements());
  }

  Future<void> _openDetail(LearnAnnouncement announcement) async {
    if (_isBusy) {
      return;
    }
    await showServicePage<void>(
      context: context,
      builder: (_) => LearnAnnouncementDetailDialog(
        announcement: announcement,
        source: _announcementSource,
        status: _announcementStatus,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final showCourseSelector = _courses.isNotEmpty;
    return ServiceFeatureFrame(
      title: const Text('网络学堂公告'),
      content: SizedBox(
        width: 760,
        height: 600,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (_isBusy || _refreshing) const LinearProgressIndicator(),
            if (_isBusy || _refreshing) const SizedBox(height: 14),
            if (_refreshError != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Text(
                  _refreshError!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ),
            if (showCourseSelector) ...[
              DropdownButtonFormField<String>(
                isExpanded: true,
                key: const ValueKey<String>('learn-announcements-course'),
                initialValue: _selectedCourseId,
                decoration: const InputDecoration(labelText: '课程'),
                items: [
                  for (final course in _courses)
                    DropdownMenuItem<String>(
                      value: course.courseId,
                      child: Text(_courseLabel(course)),
                    ),
                ],
                onChanged: _isBusy ? null : _selectCourse,
              ),
              if (_courseSource == 'cache')
                ServiceReadMetadata(
                  label: _courseStatus == 'stale'
                      ? '课程列表：已验证缓存（实时服务暂不可用）'
                      : '课程列表：缓存数据',
                ),
              if (_announcementSource == 'cache')
                ServiceReadMetadata(
                  key: const ValueKey<String>(
                    'learn-announcements-cache-provenance',
                  ),
                  label: _announcementStatus == 'stale'
                      ? '公告列表：已验证过期缓存（实时服务暂时不可用）'
                      : '公告列表：已验证缓存',
                ),
              const SizedBox(height: 14),
            ],
            Expanded(child: _buildBody()),
          ],
        ),
      ),
      actions: [
        if (_hasSessionProblem)
          TextButton(
            onPressed: _isBusy
                ? null
                : () {
                    recoverServiceSession(context, widget.onSessionExpired);
                  },
            child: const Text('登录'),
          ),
        if (!_isBusy &&
            (_phase == _LearnAnnouncementsPhase.ready ||
                _phase == _LearnAnnouncementsPhase.emptyAnnouncements ||
                _phase == _LearnAnnouncementsPhase.emptyCourses))
          TextButton.icon(
            onPressed: _refreshing ? null : _retry,
            icon: _refreshing
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.refresh),
            label: Text(_refreshing ? '正在更新' : '刷新'),
          ),
        if (_phase == _LearnAnnouncementsPhase.error)
          TextButton(onPressed: _retry, child: const Text('重试')),
        ServiceCloseButton(enabled: !_isBusy),
      ],
    );
  }

  Widget _buildBody() {
    return switch (_phase) {
      _LearnAnnouncementsPhase.loadingCourses ||
      _LearnAnnouncementsPhase.loadingAnnouncements => const KeyedSubtree(
        key: ValueKey<String>('learn-announcements-loading'),
        child: ServiceActionLoadingView(message: '正在读取网络学堂公告…'),
      ),
      _LearnAnnouncementsPhase.error => KeyedSubtree(
        key: const ValueKey<String>('learn-announcements-error'),
        child: ServiceActionErrorView(
          message: _errorMessage ?? '网络学堂公告未确认，请重试',
          sessionExpired: _hasSessionProblem,
          onLogin: () =>
              recoverServiceSession(context, widget.onSessionExpired),
          onRetry: _retry,
        ),
      ),
      _LearnAnnouncementsPhase.emptyCourses => const KeyedSubtree(
        key: ValueKey<String>('learn-announcements-empty-courses'),
        child: ServiceActionEmptyView(
          title: '当前没有课程',
          message: '当前账户没有可读取公告的课程',
        ),
      ),
      _LearnAnnouncementsPhase.emptyAnnouncements => const KeyedSubtree(
        key: ValueKey<String>('learn-announcements-empty'),
        child: ServiceActionEmptyView(title: '当前课程暂无公告', message: '该课程暂无公告'),
      ),
      _LearnAnnouncementsPhase.ready => KeyedSubtree(
        key: const ValueKey<String>('learn-announcements-ready'),
        child: _announcementList(),
      ),
    };
  }

  Widget _announcementList() {
    return RefreshIndicator(
      onRefresh: _retry,
      child: ListView.separated(
        physics: const AlwaysScrollableScrollPhysics(),
        itemCount: _announcements.length,
        separatorBuilder: (_, _) => const SizedBox(height: 9),
        itemBuilder: (_, index) {
          final item = _announcements[index];
          return _LearnAnnouncementCard(
            key: ValueKey<String>('learn-announcement-${item.announcementId}'),
            announcement: item,
            enabled: !_isBusy,
            onTap: () => unawaited(_openDetail(item)),
          );
        },
      ),
    );
  }

  String _courseLabel(LearnCourse course) {
    final code = _trimmed(course.courseCode);
    return code.isEmpty ? course.title : '${course.title} · $code';
  }
}

class _LearnAnnouncementCard extends StatelessWidget {
  const _LearnAnnouncementCard({
    super.key,
    required this.announcement,
    required this.enabled,
    required this.onTap,
  });

  final LearnAnnouncement announcement;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final unread = announcement.read == false;
    final accent = announcement.important == true
        ? scheme.error
        : unread
        ? scheme.primary
        : scheme.onSurfaceVariant;
    return Opacity(
      opacity: enabled ? 1 : 0.6,
      child: ThudoSurface(
        onTap: enabled ? onTap : null,
        padding: const EdgeInsets.fromLTRB(15, 14, 14, 14),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            DecoratedBox(
              decoration: BoxDecoration(
                color: accent.withValues(alpha: 0.13),
                borderRadius: ThudoRadius.medium,
              ),
              child: SizedBox.square(
                dimension: 42,
                child: Icon(
                  announcement.important == true
                      ? Icons.priority_high_rounded
                      : unread
                      ? Icons.markunread_outlined
                      : Icons.notifications_none_outlined,
                  color: accent,
                  size: 21,
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    announcement.title,
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.titleSmall?.copyWith(
                      fontWeight: unread ? FontWeight.w700 : FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 9),
                  Wrap(
                    spacing: 7,
                    runSpacing: 7,
                    children: [
                      if (_trimmed(announcement.publisher).isNotEmpty)
                        _LearnAnnouncementPill(
                          label: _trimmed(announcement.publisher),
                          icon: Icons.person_outline,
                        ),
                      _LearnAnnouncementPill(
                        label: _formatDate(announcement.publishedAt),
                        icon: Icons.schedule_outlined,
                      ),
                      if (announcement.important == true)
                        _LearnAnnouncementPill(
                          label: '重要',
                          color: scheme.error,
                          icon: Icons.priority_high_rounded,
                        ),
                      if (announcement.expired)
                        _LearnAnnouncementPill(
                          label: '已过期',
                          color: scheme.onSurfaceVariant,
                          icon: Icons.history_outlined,
                        ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Icon(Icons.arrow_outward_rounded, size: 18, color: accent),
          ],
        ),
      ),
    );
  }
}

class _LearnAnnouncementPill extends StatelessWidget {
  const _LearnAnnouncementPill({
    required this.label,
    required this.icon,
    this.color,
  });

  final String label;
  final IconData icon;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final foreground = color ?? Theme.of(context).colorScheme.onSurfaceVariant;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
      decoration: BoxDecoration(
        color: foreground.withValues(alpha: 0.1),
        borderRadius: ThudoRadius.pillRadius,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: foreground),
          const SizedBox(width: 5),
          Text(
            label,
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: foreground,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

class LearnAnnouncementDetailDialog extends StatelessWidget {
  const LearnAnnouncementDetailDialog({
    super.key,
    required this.announcement,
    this.source,
    this.status,
  });

  final LearnAnnouncement announcement;
  final String? source;
  final String? status;

  @override
  Widget build(BuildContext context) {
    final content = _announcementPlainText(announcement.content);
    final missingContentMessage = source == 'cache'
        ? (status == 'stale' ? '联网后刷新以查看公告正文。' : '联网后刷新以查看公告正文。')
        : '网络学堂没有提供这条公告的正文';
    final metadata = <String>[
      if (_trimmed(announcement.publisher).isNotEmpty)
        '发布者：${_trimmed(announcement.publisher)}',
      '发布时间：${_formatDate(announcement.publishedAt)}',
      if (_trimmed(announcement.expiresAt).isNotEmpty)
        '截止时间：${_formatDate(announcement.expiresAt!)}',
    ];
    return ServiceFeatureFrame(
      key: const ValueKey<String>('learn-announcement-detail'),
      title: Text(announcement.title),
      content: SizedBox(
        width: 700,
        height: 500,
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final line in metadata) ...[
                Text(line, style: Theme.of(context).textTheme.bodySmall),
                const SizedBox(height: 4),
              ],
              if (metadata.isNotEmpty) const Divider(height: 24),
              Text('正文', style: Theme.of(context).textTheme.titleSmall),
              const SizedBox(height: 8),
              SelectableText(
                content.isEmpty ? missingContentMessage : content,
                key: const ValueKey<String>('learn-announcement-content'),
              ),
              const SizedBox(height: 24),
              const _LearnUnavailableCapabilitiesNotice(),
            ],
          ),
        ),
      ),
      actions: [const ServiceCloseButton()],
    );
  }
}

String _trimmed(String? value) => value?.trim() ?? '';

String _formatDate(String value) {
  final parsed = DateTime.tryParse(value)?.toLocal();
  if (parsed == null) {
    return value.trim();
  }
  String twoDigits(int number) => number.toString().padLeft(2, '0');
  return '${parsed.year}-${twoDigits(parsed.month)}-${twoDigits(parsed.day)} '
      '${twoDigits(parsed.hour)}:${twoDigits(parsed.minute)}';
}

String _announcementPlainText(String? value) {
  final source = _trimmed(value);
  if (source.isEmpty) {
    return '';
  }
  return source
      .replaceAll(RegExp(r'<\s*br\s*/?\s*>', caseSensitive: false), '\n')
      .replaceAll(RegExp(r'</\s*p\s*>', caseSensitive: false), '\n\n')
      .replaceAll(RegExp(r'<[^>]*>'), '')
      .replaceAll('&nbsp;', ' ')
      .replaceAll('&amp;', '&')
      .replaceAll('&lt;', '<')
      .replaceAll('&gt;', '>')
      .replaceAll('&quot;', '"')
      .trim();
}

List<LearnCourse> _validatedCourses(Iterable<LearnCourse> values) {
  final courses = <LearnCourse>[];
  final ids = <String>{};
  for (final course in values) {
    final courseId = course.courseId.trim();
    final title = course.title.trim();
    if (courseId.isEmpty || title.isEmpty || !_isSafeText(courseId, title)) {
      throw StateError('网络学堂课程列表响应未确认，请稍后重试');
    }
    if (!ids.add(courseId)) {
      throw StateError('网络学堂课程列表响应未确认，请稍后重试');
    }
    courses.add(course);
  }
  return List<LearnCourse>.unmodifiable(courses);
}

List<LearnAnnouncement> _validatedAnnouncements(
  Iterable<LearnAnnouncement> values, {
  required String courseId,
}) {
  final announcements = <LearnAnnouncement>[];
  final ids = <String>{};
  for (final announcement in values) {
    final announcementId = announcement.announcementId.trim();
    final title = announcement.title.trim();
    final publishedAt = announcement.publishedAt.trim();
    final expiresAt = announcement.expiresAt?.trim();
    if (announcement.courseId.trim() != courseId ||
        announcementId.isEmpty ||
        title.isEmpty ||
        publishedAt.isEmpty ||
        DateTime.tryParse(publishedAt) == null ||
        (expiresAt != null &&
            expiresAt.isNotEmpty &&
            DateTime.tryParse(expiresAt) == null) ||
        !_isSafeText(announcementId, title, publishedAt)) {
      throw StateError('网络学堂公告响应未确认，请稍后重试');
    }
    if (!ids.add(announcementId)) {
      throw StateError('网络学堂公告响应未确认，请稍后重试');
    }
    announcements.add(announcement);
  }
  return List<LearnAnnouncement>.unmodifiable(announcements);
}

bool _isSafeText(String first, [String? second, String? third]) {
  return [first, second, third].whereType<String>().every(
    (value) => !value.contains(RegExp(r'[\u0000-\u001F\u007F]')),
  );
}

class _LearnUnavailableCapabilitiesNotice extends StatelessWidget {
  const _LearnUnavailableCapabilitiesNotice();

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(
              Icons.info_outline,
              size: 18,
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                '当前公告支持阅读；收藏、已读和附件功能暂不可用。',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
