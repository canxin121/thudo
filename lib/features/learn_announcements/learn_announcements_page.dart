import 'dart:async';

import 'package:file_selector/file_selector.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter/gestures.dart';
import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../../core/core.dart';
import '../../core/refresh_policy.dart';
import '../../data/campus_runtime.dart';
import '../../state/thukit_learn_controller.dart';
import '../learn_files/learn_course_files_dialog.dart'
    show openSavedLearnFileOnDesktop;
import '../overview/widgets/overview_components.dart' as overview;
import '../services/widgets/service_action_views.dart';
import '../services/widgets/service_feature_frame.dart';
import '../widgets/thudo_widget_coordinator.dart';
import '../widgets/widget_snapshot.dart' show ThudoWidgetDataSource;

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
    this.savePathPicker,
    this.fileOpener,
    this.p3Gateway,
    this.learnActions,
    this.embedded = false,
  });

  final Future<LearnAnnouncementsRuntimeGateway> gatewayFuture;
  final VoidCallback onSessionExpired;
  final void Function(Object error)? onRequestError;
  final String? initialCourseId;

  /// Override only for deterministic widget tests; production uses `file_selector`.
  final Future<String?> Function(String suggestedName)? savePathPicker;

  /// Override only for deterministic widget tests; production opens via host OS.
  final Future<bool> Function(String filePath)? fileOpener;

  /// Optional P3 gateway override for direct announcement attachment download.
  final P3CampusRuntimeGateway? p3Gateway;

  /// Optional `package:thukit/learn.dart` action surface for mark-read and
  /// favorite mutations (overrides provider lookup in tests).
  final ThuKitLearnActions? learnActions;
  final bool embedded;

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
  bool _switchingCourse = false;
  _LearnAnnouncementsPhase _phase = _LearnAnnouncementsPhase.loadingCourses;
  var _generation = 0;
  final TextEditingController _searchCtrl = TextEditingController();
  String _searchQuery = '';
  String _filter = 'all';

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

  @override
  void didUpdateWidget(covariant LearnAnnouncementsDialog oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.gatewayFuture != widget.gatewayFuture) {
      _searchCtrl.clear();
      _searchQuery = '';
      _filter = 'all';
      unawaited(_loadCourses());
      return;
    }
    final nextCourseId = widget.initialCourseId?.trim();
    final prevCourseId = oldWidget.initialCourseId?.trim();
    if (nextCourseId != prevCourseId &&
        nextCourseId != null &&
        nextCourseId.isNotEmpty &&
        nextCourseId != _selectedCourseId) {
      _searchCtrl.clear();
      _searchQuery = '';
      _filter = 'all';
      final hasExisting =
          _phase == _LearnAnnouncementsPhase.ready ||
          _phase == _LearnAnnouncementsPhase.emptyAnnouncements;
      setState(() {
        _selectedCourseId = nextCourseId;
        _errorMessage = null;
        _refreshError = null;
        if (hasExisting) {
          _switchingCourse = true;
          _refreshing = true;
        } else {
          _phase = _LearnAnnouncementsPhase.loadingAnnouncements;
        }
      });
      if (_gateway != null) {
        unawaited(_loadSelectedAnnouncements(retainList: hasExisting));
      } else {
        unawaited(_loadCourses());
      }
    }
  }

  @override
  void dispose() {
    _generation++;
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<
    ({
      List<LearnCourse> courses,
      String source,
      String status,
      String? generatedAt,
    })
  >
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
        generatedAt: payload.generatedAt,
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
        generatedAt: payload.generatedAt,
      );
    }
    final courses = _validatedCourses(await gateway.loadLearnCourses());
    // Older deterministic gateways expose only a live list.  The
    // production gateway implements the source-aware capability above.
    return (
      courses: courses,
      source: 'live',
      status: 'ready',
      generatedAt: null,
    );
  }

  String _courseTitleForId(String courseId) {
    for (final course in _courses) {
      if (course.courseId == courseId) {
        return course.title;
      }
    }
    return '';
  }

  void _recordAnnouncementsToWidget({
    required String courseId,
    required List<LearnAnnouncement> announcements,
    required ThudoWidgetDataSource source,
  }) {
    if (!mounted) return;
    if (context.findAncestorWidgetOfExactType<UncontrolledProviderScope>() ==
        null) {
      return;
    }
    final container = ProviderScope.containerOf(context, listen: false);
    activeWidgetCoordinatorOrNull(container)?.recordLearnAnnouncements(
      courseName: _courseTitleForId(courseId),
      announcements: announcements,
      source: source,
    );
  }

  Future<
    ({
      List<LearnAnnouncement> announcements,
      String source,
      String status,
      String? generatedAt,
    })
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
        generatedAt: payload.generatedAt,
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
        generatedAt: payload.generatedAt,
      );
    }
    final announcements = _validatedAnnouncements(
      await gateway.loadLearnAnnouncements(courseId: courseId),
      courseId: courseId,
    );
    return (
      announcements: announcements,
      source: 'live',
      status: 'ready',
      generatedAt: null,
    );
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

      final embeddedCourseId = widget.initialCourseId?.trim();
      if (widget.embedded &&
          embeddedCourseId != null &&
          embeddedCourseId.isNotEmpty) {
        _selectedCourseId = embeddedCourseId;
        setState(() {
          _phase = _LearnAnnouncementsPhase.loadingAnnouncements;
          _errorMessage = null;
        });
        await _loadSelectedAnnouncements(
          generation: generation,
          forceRefresh: forceRefresh,
        );
        return;
      }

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
            final needsCoursesRefresh = ServiceRefreshCoordinator.instance
                .shouldRevalidateCached(
                  'learn',
                  status: cachedCourses.status,
                  generatedAt: cachedCourses.generatedAt,
                );
            await _loadSelectedAnnouncements(
              generation: generation,
              refreshCoursesInBackground: needsCoursesRefresh,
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
    bool retainList = false,
  }) async {
    final gateway = _gateway;
    final courseId = _selectedCourseId;
    if (gateway == null || courseId == null || courseId.trim().isEmpty) {
      await _loadCourses(forceRefresh: forceRefresh);
      return;
    }

    final requestGeneration = generation ?? ++_generation;
    final retainExisting =
        (forceRefresh || retainList) &&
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
          _switchingCourse = false;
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
        final needsAnnouncementsRefresh = ServiceRefreshCoordinator.instance
            .shouldRevalidateCached(
              'learn_announcements',
              status: cached.status,
              generatedAt: cached.generatedAt,
            );
        final shouldRefresh =
            refreshCoursesInBackground || needsAnnouncementsRefresh;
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
          _refreshing = shouldRefresh;
          _switchingCourse = false;
        });
        _recordAnnouncementsToWidget(
          courseId: courseId,
          announcements: cached.announcements,
          source: ThudoWidgetDataSource.cache,
        );
        if (shouldRefresh) {
          await _refreshLiveInBackground(
            gateway: gateway,
            courseId: courseId,
            generation: requestGeneration,
            refreshCourses: refreshCoursesInBackground,
            refreshAnnouncements: needsAnnouncementsRefresh,
          );
        }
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
        _switchingCourse = false;
        _phase = fetched.announcements.isEmpty
            ? _LearnAnnouncementsPhase.emptyAnnouncements
            : _LearnAnnouncementsPhase.ready;
      });
      _recordAnnouncementsToWidget(
        courseId: courseId,
        announcements: fetched.announcements,
        source: fetched.source == 'cache'
            ? ThudoWidgetDataSource.cache
            : ThudoWidgetDataSource.live,
      );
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
      if (retainExisting && !retainList) {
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
      _switchingCourse = false;
      _announcements = const [];
      _announcementSource = null;
      _announcementStatus = null;
    });
  }

  Future<void> _retry() async {
    if (_gateway == null ||
        (_courses.isEmpty &&
            (_selectedCourseId == null || _selectedCourseId!.trim().isEmpty))) {
      await _loadCourses(forceRefresh: true);
    } else {
      await _loadSelectedAnnouncements(forceRefresh: true);
    }
  }

  void _selectCourse(String? courseId) {
    if (_isBusy || courseId == null || courseId == _selectedCourseId) {
      return;
    }
    final hasExisting =
        _phase == _LearnAnnouncementsPhase.ready ||
        _phase == _LearnAnnouncementsPhase.emptyAnnouncements;
    setState(() {
      _selectedCourseId = courseId;
      _errorMessage = null;
      _refreshError = null;
      if (hasExisting) {
        _switchingCourse = true;
        _refreshing = true;
      } else {
        _announcementSource = null;
        _announcementStatus = null;
        _phase = _LearnAnnouncementsPhase.loadingAnnouncements;
        _announcements = const [];
      }
    });
    unawaited(_loadSelectedAnnouncements(retainList: hasExisting));
  }

  void _applyAnnouncementStateChange(
    String announcementId, {
    bool? read,
    bool? favorited,
  }) {
    if (!mounted || (read == null && favorited == null)) {
      return;
    }
    final index = _announcements.indexWhere(
      (item) => item.announcementId == announcementId,
    );
    if (index == -1) {
      return;
    }
    final current = _announcements[index];
    final nextRead = read ?? current.read;
    final nextFavorited = favorited ?? current.favorited;
    if (nextRead == current.read && nextFavorited == current.favorited) {
      return;
    }
    final updated = List<LearnAnnouncement>.of(_announcements);
    updated[index] = LearnAnnouncement(
      courseId: current.courseId,
      announcementId: current.announcementId,
      title: current.title,
      publisher: current.publisher,
      content: current.content,
      publishedAt: current.publishedAt,
      expiresAt: current.expiresAt,
      read: nextRead,
      important: current.important,
      favorited: nextFavorited,
      expired: current.expired,
      attachmentName: current.attachmentName,
    );
    setState(() {
      _announcements = List<LearnAnnouncement>.unmodifiable(updated);
    });
  }

  Future<void> _openDetail(LearnAnnouncement announcement) async {
    if (_isBusy) {
      return;
    }
    final gateway = _gateway;
    await showServicePage<void>(
      context: context,
      builder: (_) => LearnAnnouncementDetailDialog(
        announcement: announcement,
        source: _announcementSource,
        status: _announcementStatus,
        runtime: gateway is CampusRuntimeGateway
            ? gateway as CampusRuntimeGateway
            : null,
        detailGateway: gateway is LearnAnnouncementDetailRuntimeGateway
            ? gateway as LearnAnnouncementDetailRuntimeGateway
            : null,
        p3Gateway:
            widget.p3Gateway ??
            (gateway is P3CampusRuntimeGateway
                ? gateway as P3CampusRuntimeGateway
                : null),
        onStateChanged: ({bool? read, bool? favorited}) =>
            _applyAnnouncementStateChange(
              announcement.announcementId,
              read: read,
              favorited: favorited,
            ),
        onSessionExpired: widget.onSessionExpired,
        onRequestError: widget.onRequestError,
        savePathPicker: widget.savePathPicker,
        fileOpener: widget.fileOpener,
        learnActions: widget.learnActions,
      ),
    );
  }

  List<LearnAnnouncement> get _filteredAnnouncements {
    final q = _searchQuery.trim().toLowerCase();
    return _announcements.where((item) {
      if (_filter == 'unread' && item.read != false) return false;
      if (_filter == 'important' && item.important != true) return false;
      if (q.isNotEmpty) {
        final haystack =
            '${item.title} ${item.publisher ?? ''} ${item.content ?? ''} ${item.attachmentName ?? ''}'
                .toLowerCase();
        if (!haystack.contains(q)) return false;
      }
      return true;
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final showCourseSelector = !widget.embedded && _courses.isNotEmpty;
    final screen = MediaQuery.sizeOf(context);
    final dialogWidth = (screen.width * 0.90).clamp(320.0, 920.0);
    final dialogHeight = (screen.height * 0.85).clamp(400.0, 720.0);
    final isWide = widget.embedded ? screen.width >= 960 : dialogWidth >= 680;
    final unreadCount = _announcements.where((a) => a.read == false).length;
    final importantCount = _announcements
        .where((a) => a.important == true)
        .length;

    Widget buildSearchRow() => Row(
      children: [
        Expanded(
          child: ThudoTextField(
            key: const ValueKey<String>('learn-announcements-search'),
            controller: _searchCtrl,
            hint: '搜索公告标题、发布者或正文…',
            prefixIcon: const Icon(Icons.search, size: 18),
            onChanged: (value) => setState(() => _searchQuery = value),
          ),
        ),
        if (_searchQuery.isNotEmpty) ...[
          const SizedBox(width: 4),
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

    Widget buildFilterPills() => Wrap(
      spacing: 6,
      runSpacing: 6,
      children: [
        ThudoFilterPill(
          label: '全部 (${_announcements.length})',
          selected: _filter == 'all',
          expand: false,
          onPressed: () => setState(() => _filter = 'all'),
        ),
        ThudoFilterPill(
          label: '未读 ($unreadCount)',
          selected: _filter == 'unread',
          expand: false,
          onPressed: () => setState(() => _filter = 'unread'),
        ),
        ThudoFilterPill(
          label: '重要 ($importantCount)',
          selected: _filter == 'important',
          expand: false,
          onPressed: () => setState(() => _filter = 'important'),
        ),
      ],
    );

    final actionButtons = <Widget>[
      if (_hasSessionProblem)
        _foruiButton(
          context,
          variant: FButtonVariant.ghost,
          size: FButtonSizeVariant.sm,
          onPress: _isBusy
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
        _foruiButton(
          context,
          variant: FButtonVariant.ghost,
          size: FButtonSizeVariant.sm,
          onPress: _refreshing ? null : _retry,
          prefix: _refreshing
              ? const ThudoActivityIndicator(size: 16)
              : const Icon(Icons.refresh, size: 16),
          child: Text(_refreshing ? '正在更新' : '刷新'),
        ),
      if (_phase == _LearnAnnouncementsPhase.error)
        _foruiButton(
          context,
          variant: FButtonVariant.ghost,
          size: FButtonSizeVariant.sm,
          onPress: _retry,
          child: const Text('重试'),
        ),
    ];

    final showToolbar =
        _phase == _LearnAnnouncementsPhase.ready && _announcements.isNotEmpty;
    final inlineEmbeddedActions =
        widget.embedded && actionButtons.isNotEmpty && isWide && showToolbar;

    final bodyColumn = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (widget.embedded &&
            actionButtons.isNotEmpty &&
            !inlineEmbeddedActions) ...[
          Align(
            alignment: Alignment.centerRight,
            child: Wrap(
              spacing: 8,
              runSpacing: 6,
              alignment: WrapAlignment.end,
              children: actionButtons,
            ),
          ),
          const SizedBox(height: 6),
        ],
        ThudoFixedProgressSlot(active: _isBusy || _refreshing),
        if (_refreshError != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text(
              _refreshError!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ),
        if (showCourseSelector) ...[
          ThudoSelect<String>(
            key: const ValueKey<String>('learn-announcements-course'),
            label: '课程',
            value: _selectedCourseId,
            enabled: !_isBusy,
            options: [
              for (final course in _courses)
                ThudoSelectOption<String>(
                  value: course.courseId,
                  label: _courseLabel(course),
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
          const SizedBox(height: 6),
        ],
        if (showToolbar) ...[
          if (isWide)
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Expanded(child: buildSearchRow()),
                const SizedBox(width: 8),
                buildFilterPills(),
                if (inlineEmbeddedActions) ...[
                  const SizedBox(width: 8),
                  Wrap(spacing: 6, runSpacing: 6, children: actionButtons),
                ],
              ],
            )
          else ...[
            buildSearchRow(),
            const SizedBox(height: 6),
            buildFilterPills(),
          ],
          const SizedBox(height: 6),
        ],
        Expanded(child: _buildBody()),
      ],
    );

    if (widget.embedded) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
        child: bodyColumn,
      );
    }

    return ServiceFeatureFrame(
      title: const Text('网络学堂公告'),
      content: SizedBox(
        width: dialogWidth,
        height: dialogHeight,
        child: bodyColumn,
      ),
      actions: [
        ...actionButtons,
        ServiceCloseButton(enabled: !_isBusy),
      ],
    );
  }

  Widget _buildBody() {
    final child = switch (_phase) {
      _LearnAnnouncementsPhase.loadingCourses ||
      _LearnAnnouncementsPhase.loadingAnnouncements => const KeyedSubtree(
        key: ValueKey<String>('learn-announcements-loading'),
        child: ThudoListSkeleton(itemCount: 5, showLeadingAccent: true),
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
      _LearnAnnouncementsPhase.emptyAnnouncements => KeyedSubtree(
        key: const ValueKey<String>('learn-announcements-empty'),
        child: ThudoStaleOverlay(
          stale: _switchingCourse,
          staleOpacity: 0.9,
          child: const ServiceActionEmptyView(
            title: '当前课程暂无公告',
            message: '该课程暂无公告',
          ),
        ),
      ),
      _LearnAnnouncementsPhase.ready => KeyedSubtree(
        key: const ValueKey<String>('learn-announcements-ready'),
        child: ThudoStaleOverlay(
          stale: _switchingCourse,
          staleOpacity: 0.9,
          child: _announcementList(),
        ),
      ),
    };
    return ThudoAnimatedSwitcher(
      duration: ThudoMotion.normal,
      child: child,
    );
  }

  Widget _announcementList() {
    final visible = _filteredAnnouncements;
    if (visible.isEmpty) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('没有符合筛选条件的公告'),
            const SizedBox(height: 8),
            _foruiButton(
              context,
              variant: FButtonVariant.ghost,
              size: FButtonSizeVariant.sm,
              onPress: () {
                _searchCtrl.clear();
                setState(() {
                  _searchQuery = '';
                  _filter = 'all';
                });
              },
              child: const Text('重置筛选'),
            ),
          ],
        ),
      );
    }
    return RefreshIndicator(
      onRefresh: _retry,
      child: ListView.separated(
        physics: const AlwaysScrollableScrollPhysics(),
        itemCount: visible.length,
        separatorBuilder: (_, _) => const SizedBox(height: 6),
        itemBuilder: (_, index) {
          final item = visible[index];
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

  ({IconData icon, Color color}) _attachmentStyle(
    BuildContext context,
    String filename,
  ) {
    final scheme = Theme.of(context).colorScheme;
    final tokens = ThudoThemeExtension.of(context);
    final lower = filename.toLowerCase();
    if (lower.endsWith('.pdf')) {
      return (icon: Icons.picture_as_pdf_outlined, color: tokens.danger);
    }
    if (lower.endsWith('.doc') || lower.endsWith('.docx')) {
      return (icon: Icons.description_outlined, color: tokens.info);
    }
    if (lower.endsWith('.xls') || lower.endsWith('.xlsx') || lower.endsWith('.csv')) {
      return (icon: Icons.table_chart_outlined, color: tokens.success);
    }
    if (lower.endsWith('.ppt') || lower.endsWith('.pptx')) {
      return (icon: Icons.slideshow_outlined, color: tokens.warning);
    }
    if (lower.endsWith('.zip') ||
        lower.endsWith('.rar') ||
        lower.endsWith('.7z') ||
        lower.endsWith('.tar') ||
        lower.endsWith('.gz')) {
      return (icon: Icons.folder_zip_outlined, color: scheme.primary);
    }
    return (icon: Icons.insert_drive_file_outlined, color: scheme.primary);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final tokens = ThudoThemeExtension.of(context);
    final unread = announcement.read == false;
    final important = announcement.important == true;
    final favorited = announcement.favorited == true;
    final rawAttachment = announcement.attachmentName;
    final hasAttachment = _hasValidAttachmentName(rawAttachment);
    final attachmentLabel = _trimmed(rawAttachment).isNotEmpty
        ? _trimmed(rawAttachment)
        : '附件';
    final leadingAccent = important
        ? tokens.danger
        : unread
        ? scheme.primary
        : null;
    final accent = important
        ? tokens.danger
        : unread
        ? scheme.primary
        : scheme.onSurfaceVariant.withValues(alpha: 0.72);
    final starColor = _favoriteStarColor(context);
    final publisher = _trimmed(announcement.publisher);
    final dateText = _formatDate(announcement.publishedAt);
    final metaLine = [
      if (publisher.isNotEmpty) publisher,
      if (dateText.isNotEmpty) dateText,
    ].join(' · ');
    final attachmentStyle = _attachmentStyle(context, attachmentLabel);

    return Opacity(
      opacity: enabled ? 1 : 0.6,
      child: overview.ThudoSurface(
        onTap: enabled ? onTap : null,
        radius: 13,
        leadingAccentColor: leadingAccent,
        leadingAccentWidth: 3.0,
        padding: const EdgeInsets.fromLTRB(12, 9, 12, 9),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                DecoratedBox(
                  decoration: BoxDecoration(
                    color: accent.withValues(alpha: unread || important ? 0.13 : 0.08),
                    borderRadius: ThudoRadius.small,
                  ),
                  child: SizedBox.square(
                    dimension: 34,
                    child: Icon(
                      important
                          ? Icons.priority_high_rounded
                          : unread
                          ? Icons.markunread_outlined
                          : Icons.notifications_none_outlined,
                      color: accent,
                      size: 18,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (unread)
                            Padding(
                              padding: const EdgeInsets.only(top: 5, right: 6),
                              child: DecoratedBox(
                                key: ValueKey<String>(
                                  'learn-announcement-unread-${announcement.announcementId}',
                                ),
                                decoration: BoxDecoration(
                                  color: scheme.primary,
                                  shape: BoxShape.circle,
                                ),
                                child: const SizedBox.square(dimension: 7),
                              ),
                            ),
                          Expanded(
                            child: Text(
                              announcement.title,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.titleSmall?.copyWith(
                                height: 1.3,
                                fontWeight: unread
                                    ? FontWeight.w700
                                    : FontWeight.w500,
                                color: unread || important
                                    ? scheme.onSurface
                                    : scheme.onSurface.withValues(alpha: 0.78),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          if (metaLine.isNotEmpty)
                            Expanded(
                              child: Text(
                                metaLine,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: scheme.onSurfaceVariant,
                                  fontFeatures: const [
                                    FontFeature.tabularFigures(),
                                  ],
                                ),
                              ),
                            ),
                          if (important) ...[
                            const SizedBox(width: 6),
                            const ThudoStatusPill(
                              label: '重要',
                              icon: Icons.priority_high_rounded,
                              tone: ThudoStatusTone.danger,
                              compact: true,
                            ),
                          ],
                          if (announcement.expired) ...[
                            const SizedBox(width: 6),
                            const ThudoStatusPill(
                              label: '已过期',
                              icon: Icons.history_outlined,
                              tone: ThudoStatusTone.neutral,
                              compact: true,
                            ),
                          ],
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.arrow_outward_rounded, size: 17, color: accent),
                    if (favorited) ...[
                      const SizedBox(height: 6),
                      Icon(
                        Icons.star_rounded,
                        key: ValueKey<String>(
                          'learn-announcement-favorite-${announcement.announcementId}',
                        ),
                        size: 18,
                        color: starColor,
                        semanticLabel: '已收藏',
                      ),
                    ],
                  ],
                ),
              ],
            ),
            if (hasAttachment) ...[
              const SizedBox(height: 7),
              Container(
                key: ValueKey<String>(
                  'learn-announcement-attachment-${announcement.announcementId}',
                ),
                padding: const EdgeInsets.symmetric(
                  horizontal: 8,
                  vertical: 5,
                ),
                decoration: BoxDecoration(
                  color: tokens.surfaceSubtle,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: scheme.outlineVariant.withValues(alpha: 0.65),
                    width: 0.8,
                  ),
                ),
                child: Row(
                  children: [
                    Icon(
                      attachmentStyle.icon,
                      size: 16,
                      color: attachmentStyle.color,
                    ),
                    const SizedBox(width: 7),
                    Expanded(
                      child: Text(
                        attachmentLabel,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: scheme.onSurface,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Icon(
                      Icons.attach_file_rounded,
                      size: 14,
                      color: scheme.onSurfaceVariant,
                    ),
                  ],
                ),
              ),
            ],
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
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 260),
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                color: foreground,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

typedef LearnAnnouncementStateChanged =
    void Function({bool? read, bool? favorited});

class LearnAnnouncementDetailDialog extends StatefulWidget {
  const LearnAnnouncementDetailDialog({
    super.key,
    required this.announcement,
    this.source,
    this.status,
    this.runtime,
    this.detailGateway,
    this.p3Gateway,
    this.onStateChanged,
    this.onSessionExpired,
    this.onRequestError,
    this.savePathPicker,
    this.fileOpener,
    this.onBack,
    this.learnActions,
  });

  final LearnAnnouncement announcement;
  final String? source;
  final String? status;
  final CampusRuntimeGateway? runtime;
  final LearnAnnouncementDetailRuntimeGateway? detailGateway;
  final P3CampusRuntimeGateway? p3Gateway;
  final LearnAnnouncementStateChanged? onStateChanged;
  final VoidCallback? onSessionExpired;
  final void Function(Object error)? onRequestError;

  /// Override only for deterministic widget tests; production uses `file_selector`.
  final Future<String?> Function(String suggestedName)? savePathPicker;

  /// Override only for deterministic widget tests; production opens via host OS.
  final Future<bool> Function(String filePath)? fileOpener;

  /// When rendered inline inside [LearnAnnouncementsDialog], returns to the list
  /// without stacking a nested modal dialog.
  final VoidCallback? onBack;

  /// Optional `package:thukit/learn.dart` action surface for mark-read and
  /// favorite mutations.
  final ThuKitLearnActions? learnActions;

  @override
  State<LearnAnnouncementDetailDialog> createState() =>
      _LearnAnnouncementDetailDialogState();
}

class _LearnAnnouncementDetailDialogState
    extends State<LearnAnnouncementDetailDialog> {
  LearnAnnouncementDetail? _detail;
  bool _loadingDetail = false;
  String? _detailError;
  bool _detailSessionProblem = false;
  int _detailGeneration = 0;

  bool? _read;
  bool _favorited = false;
  bool _togglingFavorite = false;
  bool _markingRead = false;
  String? _favoriteError;

  bool _downloadingAttachment = false;
  String? _downloadNotice;
  String? _downloadError;
  String? _lastSavedAttachmentPath;
  int _downloadGeneration = 0;

  LearnAnnouncementDetailRuntimeGateway? get _detailGateway {
    final direct = widget.detailGateway;
    if (direct != null) {
      return direct;
    }
    final runtime = widget.runtime;
    if (runtime case final LearnAnnouncementDetailRuntimeGateway gateway) {
      return gateway;
    }
    return null;
  }

  P3CampusRuntimeGateway? get _p3Gateway {
    final direct = widget.p3Gateway;
    if (direct != null) {
      return direct;
    }
    final runtime = widget.runtime;
    if (runtime case final P3CampusRuntimeGateway gateway) {
      return gateway;
    }
    final detail = widget.detailGateway;
    if (detail case final P3CampusRuntimeGateway gateway) {
      return gateway;
    }
    return null;
  }

  Future<ThuKitLearnActions?> _resolveLearnActions() async {
    if (widget.learnActions != null) {
      return widget.learnActions;
    }
    if (!mounted) return null;
    try {
      final container = ProviderScope.containerOf(context, listen: false);
      return await container.read(thuKitLearnActionsProvider.future);
    } on Object {
      return null;
    }
  }

  @override
  void initState() {
    super.initState();
    _read = widget.announcement.read;
    _favorited = widget.announcement.favorited == true;
    if (_detailGateway != null) {
      _loadingDetail = true;
      unawaited(Future<void>.microtask(_loadDetail));
    } else if (_read != true && widget.learnActions != null) {
      unawaited(Future<void>.microtask(_autoMarkRead));
    }
  }

  Future<void> _autoMarkRead() async {
    if (!mounted || _read == true || _markingRead) return;
    final actions = await _resolveLearnActions();
    if (!mounted || actions == null || _read == true) return;
    try {
      await actions.markAnnouncementRead(
        courseId: widget.announcement.courseId,
        announcementId: widget.announcement.announcementId,
      );
      if (!mounted || _read == true) return;
      setState(() => _read = true);
      widget.onStateChanged?.call(read: true);
    } on Object {
      // Auto-mark is best-effort; users can retry via the explicit button.
    }
  }

  Future<void> _markAsRead() async {
    if (_read == true || _markingRead) return;
    setState(() => _markingRead = true);
    try {
      final actions = widget.learnActions;
      final gateway = _detailGateway;
      if (actions != null) {
        await actions.markAnnouncementRead(
          courseId: widget.announcement.courseId,
          announcementId: widget.announcement.announcementId,
        );
      } else if (gateway is SafeCampusActionsRuntimeGateway) {
        await (gateway as SafeCampusActionsRuntimeGateway)
            .markLearnAnnouncementRead(
              courseId: widget.announcement.courseId,
              announcementId: widget.announcement.announcementId,
            );
      } else {
        final resolved = await _resolveLearnActions();
        if (resolved == null) {
          if (mounted) setState(() => _markingRead = false);
          return;
        }
        await resolved.markAnnouncementRead(
          courseId: widget.announcement.courseId,
          announcementId: widget.announcement.announcementId,
        );
      }
      if (!mounted) return;
      setState(() {
        _read = true;
        _markingRead = false;
      });
      widget.onStateChanged?.call(read: true);
      _showSnackBar('已标记为已读');
    } on Object catch (error) {
      widget.onRequestError?.call(error);
      if (!mounted) return;
      setState(() => _markingRead = false);
      _showSnackBar(
        _announcementDetailErrorMessage(error, fallback: '标记已读失败，请重试'),
        isError: true,
      );
    }
  }

  @override
  void dispose() {
    _detailGeneration++;
    _downloadGeneration++;
    super.dispose();
  }

  Future<void> _loadDetail() async {
    final gateway = _detailGateway;
    if (gateway == null) {
      return;
    }
    final generation = ++_detailGeneration;
    if (mounted) {
      setState(() {
        _loadingDetail = true;
        _detailError = null;
        _detailSessionProblem = false;
      });
    }
    try {
      final detail = _validateAnnouncementDetail(
        await gateway.loadLearnAnnouncementDetail(
          courseId: widget.announcement.courseId,
          announcementId: widget.announcement.announcementId,
          fallbackBodyHtml: widget.announcement.content,
          fallbackAttachmentName: widget.announcement.attachmentName,
        ),
        courseId: widget.announcement.courseId,
        announcementId: widget.announcement.announcementId,
      );
      if (!mounted || generation != _detailGeneration) {
        return;
      }
      if (_read != true) {
        if (widget.learnActions != null) {
          unawaited(_autoMarkRead());
        } else if (gateway is SafeCampusActionsRuntimeGateway) {
          unawaited(
            (gateway as SafeCampusActionsRuntimeGateway)
                .markLearnAnnouncementRead(
                  courseId: widget.announcement.courseId,
                  announcementId: widget.announcement.announcementId,
                )
                .then((res) {
                  if (mounted && res.read && _read != true) {
                    setState(() => _read = true);
                    widget.onStateChanged?.call(read: true);
                  }
                })
                .catchError((_) {}),
          );
        } else {
          unawaited(_autoMarkRead());
        }
      }
      final markedRead = detail.markedRead;
      setState(() {
        _detail = detail;
        _loadingDetail = false;
        _detailError = null;
        _detailSessionProblem = false;
        if (markedRead) {
          _read = true;
        }
      });
      if (markedRead) {
        widget.onStateChanged?.call(read: true);
      }
    } on Object catch (error) {
      widget.onRequestError?.call(error);
      if (!mounted || generation != _detailGeneration) {
        return;
      }
      final message = _announcementDetailErrorMessage(
        error,
        fallback: '公告详情加载失败，请重试',
      );
      setState(() {
        _loadingDetail = false;
        _detailError = message;
        _detailSessionProblem = _isSessionProblemMessage(message);
      });
    }
  }

  Future<void> _toggleFavorite() async {
    if (_togglingFavorite) {
      return;
    }
    final gateway = _detailGateway;
    final directActions = widget.learnActions;
    if (directActions == null && gateway == null) {
      final resolved = await _resolveLearnActions();
      if (resolved == null) return;
    }
    final desired = !_favorited;
    setState(() {
      _togglingFavorite = true;
      _favoriteError = null;
    });
    try {
      final bool confirmed;
      if (directActions != null) {
        confirmed = await directActions.setAnnouncementFavorite(
          announcementId: widget.announcement.announcementId,
          favorited: desired,
        );
      } else if (gateway != null) {
        confirmed = await gateway.setLearnAnnouncementFavorite(
          courseId: widget.announcement.courseId,
          announcementId: widget.announcement.announcementId,
          favorited: desired,
        );
      } else {
        final resolved = await _resolveLearnActions();
        if (resolved == null) {
          if (mounted) setState(() => _togglingFavorite = false);
          return;
        }
        confirmed = await resolved.setAnnouncementFavorite(
          announcementId: widget.announcement.announcementId,
          favorited: desired,
        );
      }
      if (!mounted) {
        return;
      }
      setState(() {
        _favorited = confirmed;
        _togglingFavorite = false;
        _favoriteError = null;
      });
      widget.onStateChanged?.call(favorited: confirmed);
      _showSnackBar(confirmed ? '已收藏公告' : '已取消收藏');
    } on Object catch (error) {
      widget.onRequestError?.call(error);
      if (!mounted) {
        return;
      }
      final message = _announcementDetailErrorMessage(
        error,
        fallback: '收藏状态更新失败，请重试',
      );
      setState(() {
        _togglingFavorite = false;
        _favoriteError = message;
      });
      _showSnackBar(message, isError: true);
    }
  }

  Future<void> _downloadAttachment({
    LearnAnnouncementAttachment? attachment,
    String? fallbackName,
  }) async {
    final detailGateway = _detailGateway;
    final p3Gateway = _p3Gateway;
    if ((p3Gateway == null && (detailGateway == null || attachment == null)) ||
        _downloadingAttachment) {
      return;
    }
    final trimmedFallback = _trimmed(fallbackName);
    final suggestedName =
        attachment?.suggestedFilename ??
        (trimmedFallback.isNotEmpty ? trimmedFallback : 'announcement_attachment');
    final displayName =
        attachment?.name ??
        (trimmedFallback.isNotEmpty ? trimmedFallback : '附件');
    final generation = ++_downloadGeneration;
    var choosingLocation = true;
    setState(() {
      _downloadingAttachment = true;
      _downloadNotice = null;
      _downloadError = null;
      _lastSavedAttachmentPath = null;
    });
    try {
      final path = widget.savePathPicker != null
          ? await widget.savePathPicker!(suggestedName)
          : (await getSaveLocation(suggestedName: suggestedName))?.path;
      if (!mounted || generation != _downloadGeneration) {
        return;
      }
      if (path == null || path.trim().isEmpty) {
        setState(() => _downloadingAttachment = false);
        return;
      }
      choosingLocation = false;
      final String savedPath;
      final BigInt bytesWritten;
      final String resolvedName;
      if (p3Gateway != null) {
        final dto = await p3Gateway.downloadLearnAnnouncementAttachmentById(
          courseId: widget.announcement.courseId,
          announcementId: widget.announcement.announcementId,
          savePath: path,
        );
        savedPath = dto.savePath.trim().isNotEmpty ? dto.savePath.trim() : path;
        bytesWritten = dto.bytesWritten;
        resolvedName = dto.fileName.trim().isNotEmpty
            ? dto.fileName.trim()
            : displayName;
      } else {
        final result = validateLearnFileDownload(
          await detailGateway!.downloadLearnAnnouncementAttachment(
            selector: attachment!.selector,
            outputPath: path,
          ),
          courseId: widget.announcement.courseId,
          fileId: widget.announcement.announcementId,
        );
        savedPath = path;
        bytesWritten = result.bytesWritten;
        resolvedName = displayName;
      }
      if (!mounted || generation != _downloadGeneration) {
        return;
      }
      final notice =
          '已保存附件（$resolvedName · ${_formatBytes(bytesWritten)}）';
      setState(() {
        _downloadingAttachment = false;
        _downloadNotice = notice;
        _downloadError = null;
        _lastSavedAttachmentPath = savedPath;
      });
      _showSnackBar(notice);
    } on Object catch (error) {
      if (!mounted || generation != _downloadGeneration) {
        return;
      }
      final message = choosingLocation
          ? '无法选择保存位置，请重试'
          : _announcementDetailErrorMessage(error, fallback: '附件下载失败，请重试');
      widget.onRequestError?.call(
        choosingLocation ? StateError(message) : error,
      );
      setState(() {
        _downloadingAttachment = false;
        _downloadError = message;
      });
      _showSnackBar(message, isError: true);
    }
  }

  Future<void> _openSavedAttachment() async {
    final savedPath = _lastSavedAttachmentPath;
    if (savedPath == null || savedPath.isEmpty) {
      return;
    }
    final opener = widget.fileOpener ?? openSavedLearnFileOnDesktop;
    final opened = await opener(savedPath);
    if (!mounted) {
      return;
    }
    if (!opened) {
      setState(() {
        _downloadError = '无法直接拉起默认应用打开文件，请使用「复制路径」手动查看';
      });
    } else {
      setState(() {
        _downloadError = null;
      });
    }
  }

  Future<void> _copySavedAttachmentPath() async {
    final savedPath = _lastSavedAttachmentPath;
    if (savedPath == null || savedPath.isEmpty) {
      return;
    }
    await Clipboard.setData(ClipboardData(text: savedPath));
    if (!mounted) {
      return;
    }
    _showSnackBar('已复制保存路径');
  }

  Future<void> _copyLink(String url) async {
    await Clipboard.setData(ClipboardData(text: url));
    _showSnackBar('已复制链接');
  }

  void _showSnackBar(String message, {bool isError = false}) {
    if (!mounted) {
      return;
    }
    showThudoToast(context, message, isError: isError);
  }

  @override
  Widget build(BuildContext context) {
    final announcement = widget.announcement;
    final scheme = Theme.of(context).colorScheme;
    final starColor = _favoriteStarColor(context);
    final hasDetailGateway = _detailGateway != null;
    final metadata = <String>[
      if (_trimmed(announcement.publisher).isNotEmpty)
        '发布者：${_trimmed(announcement.publisher)}',
      '发布时间：${_formatDate(announcement.publishedAt)}',
      if (_trimmed(announcement.expiresAt).isNotEmpty)
        '截止时间：${_formatDate(announcement.expiresAt!)}',
    ];

    final screen = MediaQuery.sizeOf(context);
    final dialogWidth = (screen.width * 0.90).clamp(320.0, 920.0);
    final dialogHeight = (screen.height * 0.85).clamp(400.0, 740.0);

    return ServiceFeatureFrame(
      key: const ValueKey<String>('learn-announcement-detail'),
      title: Text(announcement.title),
      actions: [
        if (widget.onBack != null)
          _foruiButton(
            context,
            key: const ValueKey<String>('learn-announcement-detail-back'),
            variant: FButtonVariant.ghost,
            size: FButtonSizeVariant.sm,
            onPress: widget.onBack,
            prefix: const Icon(Icons.arrow_back, size: 16),
            child: const Text('返回列表'),
          ),
        if (_read == false &&
            (widget.learnActions != null ||
                _detailGateway is SafeCampusActionsRuntimeGateway))
          ThudoIconButton(
            key: const ValueKey<String>('learn-announcement-mark-read-button'),
            tooltip: '标记已读',
            onPressed: _markingRead ? null : _markAsRead,
            icon: _markingRead
                ? const ThudoActivityIndicator(size: 18)
                : const Icon(Icons.mark_email_read_outlined),
          ),
        if (hasDetailGateway || widget.learnActions != null)
          ThudoIconButton(
            key: const ValueKey<String>('learn-announcement-favorite-button'),
            tooltip: _favorited ? '取消收藏' : '收藏公告',
            onPressed: _togglingFavorite ? null : _toggleFavorite,
            icon: _togglingFavorite
                ? const ThudoActivityIndicator(size: 18)
                : Icon(
                    _favorited
                        ? Icons.star_rounded
                        : Icons.star_outline_rounded,
                    color: _favorited ? starColor : null,
                  ),
          ),
        const ServiceCloseButton(),
      ],
      content: SizedBox(
        width: dialogWidth,
        height: dialogHeight,
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (_read != null ||
                  announcement.important == true ||
                  announcement.expired ||
                  metadata.isNotEmpty) ...[
                ThudoSurface(
                  tone: ThudoSurfaceTone.subtle,
                  padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (_read != null ||
                          announcement.important == true ||
                          announcement.expired) ...[
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: [
                            if (_read == true)
                              _LearnAnnouncementPill(
                                label: '已读',
                                icon: Icons.mark_email_read_outlined,
                                color: scheme.primary,
                              )
                            else if (_read == false)
                              _LearnAnnouncementPill(
                                label: '未读',
                                icon: Icons.markunread_outlined,
                                color: scheme.tertiary,
                              ),
                            if (announcement.important == true)
                              _LearnAnnouncementPill(
                                label: '重要',
                                icon: Icons.priority_high_rounded,
                                color: scheme.error,
                              ),
                            if (announcement.expired)
                              _LearnAnnouncementPill(
                                label: '已过期',
                                icon: Icons.history_outlined,
                                color: scheme.onSurfaceVariant,
                              ),
                          ],
                        ),
                        if (metadata.isNotEmpty) const SizedBox(height: 8),
                      ],
                      if (metadata.isNotEmpty)
                        Wrap(
                          spacing: 14,
                          runSpacing: 4,
                          children: [
                            for (final line in metadata)
                              Text(
                                line,
                                style: Theme.of(context).textTheme.bodySmall
                                    ?.copyWith(
                                      color: scheme.onSurfaceVariant,
                                      fontFeatures: const [
                                        FontFeature.tabularFigures(),
                                      ],
                                    ),
                              ),
                          ],
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
              ],
              if (_favoriteError != null) ...[
                _buildInlineErrorBanner(
                  context,
                  message: _favoriteError!,
                  onDismiss: () => setState(() => _favoriteError = null),
                ),
                const SizedBox(height: 12),
              ],
              _buildBodySection(context),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildBodySection(BuildContext context) {
    final gateway = _detailGateway;
    final fallbackContent = _trimmed(widget.announcement.content);
    final rawFallbackAttachmentName = _trimmed(
      widget.announcement.attachmentName,
    );
    final fallbackAttachmentName =
        _hasValidAttachmentName(rawFallbackAttachmentName)
        ? rawFallbackAttachmentName
        : '';
    final detail = _detail;

    if (gateway == null) {
      final missingContentMessage = widget.source == 'cache'
          ? '联网后刷新以查看公告正文。'
          : '网络学堂没有提供这条公告的正文';
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('正文', style: Theme.of(context).textTheme.titleSmall),
          const SizedBox(height: 8),
          SelectableText(
            fallbackContent.isEmpty ? missingContentMessage : fallbackContent,
            key: const ValueKey<String>('learn-announcement-content'),
          ),
          if (fallbackAttachmentName.isNotEmpty) ...[
            const SizedBox(height: 18),
            _buildAttachmentCard(
              context,
              attachment: null,
              fallbackName: fallbackAttachmentName,
              statusHint: '请从已登录的网络学堂会话打开详情以下载附件',
            ),
          ],
        ],
      );
    }

    if (_loadingDetail && detail == null) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Padding(
            key: ValueKey<String>('learn-announcement-detail-loading'),
            padding: EdgeInsets.symmetric(vertical: 8),
            child: ThudoDetailDialogSkeleton(),
          ),
          if (fallbackAttachmentName.isNotEmpty) ...[
            const SizedBox(height: 12),
            _buildAttachmentCard(
              context,
              attachment: null,
              fallbackName: fallbackAttachmentName,
              statusHint: '正在读取附件信息…',
              loadingMetadata: true,
            ),
          ],
        ],
      );
    }

    if (_detailError != null && detail == null) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _buildInlineErrorBanner(
            context,
            key: const ValueKey<String>('learn-announcement-detail-error'),
            message: _detailError!,
            onRetry: _loadDetail,
            onLogin: _detailSessionProblem && widget.onSessionExpired != null
                ? () => recoverServiceSession(context, widget.onSessionExpired!)
                : null,
          ),
          if (fallbackContent.isNotEmpty) ...[
            const SizedBox(height: 16),
            Text(
              '正文预览（详情与附件未加载）',
              style: Theme.of(context).textTheme.titleSmall,
            ),
            const SizedBox(height: 8),
            SelectableText(
              fallbackContent,
              key: const ValueKey<String>('learn-announcement-content'),
            ),
          ],
          if (fallbackAttachmentName.isNotEmpty) ...[
            const SizedBox(height: 16),
            _buildAttachmentCard(
              context,
              attachment: null,
              fallbackName: fallbackAttachmentName,
              statusHint: '详情加载失败，点击上方重试后可下载附件',
            ),
          ],
        ],
      );
    }

    final liveDetail = detail!;
    final validAttachment = _resolveValidAnnouncementAttachment(
      liveDetail.attachment,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ThudoFixedProgressSlot(active: _loadingDetail),
        if (_detailError != null) ...[
          _buildInlineErrorBanner(
            context,
            key: const ValueKey<String>('learn-announcement-detail-error'),
            message: _detailError!,
            onRetry: _loadDetail,
            onLogin: _detailSessionProblem && widget.onSessionExpired != null
                ? () => recoverServiceSession(context, widget.onSessionExpired!)
                : null,
          ),
          const SizedBox(height: 12),
        ],
        Text('正文', style: Theme.of(context).textTheme.titleSmall),
        const SizedBox(height: 10),
        if (liveDetail.blocks.isEmpty)
          SelectableText(
            validAttachment != null
                ? '该公告无正文文本，请查看下方附件。'
                : '网络学堂没有提供这条公告的正文',
            key: const ValueKey<String>('learn-announcement-content'),
          )
        else
          Column(
            key: const ValueKey<String>('learn-announcement-content'),
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var i = 0; i < liveDetail.blocks.length; i++) ...[
                if (i > 0)
                  SizedBox(
                    height: _blockGap(
                      liveDetail.blocks[i - 1],
                      liveDetail.blocks[i],
                    ),
                  ),
                _buildBlock(context, liveDetail.blocks[i], gateway),
              ],
            ],
          ),
        if (validAttachment != null) ...[
          const SizedBox(height: 20),
          _buildAttachmentCard(context, attachment: validAttachment),
        ],
      ],
    );
  }

  double _blockGap(
    LearnAnnouncementBlock previous,
    LearnAnnouncementBlock current,
  ) {
    if (previous.kind == 'list_item' && current.kind == 'list_item') {
      return 6;
    }
    if (previous.kind == 'image' || current.kind == 'image') {
      return 14;
    }
    return 12;
  }

  bool _isHeadingParagraph(LearnAnnouncementBlock block) {
    if (block.kind != 'paragraph') return false;
    if (block.spans.any((span) => span.kind == 'link')) return false;
    final plain = block.spans.map((span) => span.text).join().trim();
    if (plain.isEmpty || plain.length > 28 || plain.contains('\n')) {
      return false;
    }
    return plain.endsWith('：') ||
        plain.endsWith(':') ||
        RegExp(r'^[一二三四五六七八九十]+[、.]').hasMatch(plain);
  }

  Widget _buildBlock(
    BuildContext context,
    LearnAnnouncementBlock block,
    LearnAnnouncementDetailRuntimeGateway gateway,
  ) {
    final scheme = Theme.of(context).colorScheme;
    switch (block.kind) {
      case 'paragraph':
        return _AnnouncementRichTextBlock(
          spans: block.spans,
          onCopyLink: _copyLink,
          isHeading: _isHeadingParagraph(block),
        );
      case 'list_item':
        return Padding(
          padding: const EdgeInsets.only(left: 10, right: 4),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 1, right: 8),
                child: Text(
                  '•',
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: scheme.primary,
                    fontWeight: FontWeight.w700,
                    height: 1.6,
                  ),
                ),
              ),
              Expanded(
                child: _AnnouncementRichTextBlock(
                  spans: block.spans,
                  onCopyLink: _copyLink,
                ),
              ),
            ],
          ),
        );
      case 'image':
        final selector = block.imageSelector!;
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 2),
          child: _AnnouncementInlineImage(
            key: ValueKey<String>('learn-announcement-image-$selector'),
            gateway: gateway,
            selector: selector,
            alt: block.imageAlt,
            onRequestError: widget.onRequestError,
          ),
        );
      default:
        return const SizedBox.shrink();
    }
  }

  Widget _buildAttachmentCard(
    BuildContext context, {
    required LearnAnnouncementAttachment? attachment,
    String? fallbackName,
    String? statusHint,
    bool loadingMetadata = false,
  }) {
    final scheme = Theme.of(context).colorScheme;
    final displayName = attachment != null
        ? (!_isPlaceholderAttachmentName(attachment.name)
              ? attachment.name.trim()
              : attachment.suggestedFilename.trim())
        : (fallbackName ?? '附件');
    final sizeText = _trimmed(attachment?.size);

    return ThudoSurface(
      key: const ValueKey<String>('learn-announcement-attachment-card'),
      tone: ThudoSurfaceTone.subtle,
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              DecoratedBox(
                decoration: BoxDecoration(
                  color: scheme.primary.withValues(alpha: 0.12),
                  borderRadius: ThudoRadius.medium,
                ),
                child: SizedBox.square(
                  dimension: 40,
                  child: Icon(
                    Icons.attach_file_rounded,
                    color: scheme.primary,
                    size: 20,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      displayName,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    if (sizeText.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        sizeText,
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ] else if (statusHint != null) ...[
                      const SizedBox(height: 2),
                      Text(
                        statusHint,
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 12),
              if (attachment != null ||
                  (_p3Gateway != null && _trimmed(fallbackName).isNotEmpty))
                _foruiButton(
        context,
                  key: const ValueKey<String>(
                    'learn-announcement-attachment-download',
                  ),
                  variant: FButtonVariant.secondary,
                  size: FButtonSizeVariant.sm,
                  onPress: _downloadingAttachment
                      ? null
                      : () => _downloadAttachment(
                          attachment: attachment,
                          fallbackName: fallbackName,
                        ),
                  prefix: _downloadingAttachment
                      ? const ThudoActivityIndicator(size: 16)
                      : const Icon(Icons.download_rounded, size: 16),
                  child: Text(_downloadingAttachment ? '保存中…' : '下载保存'),
                )
              else if (loadingMetadata)
                const ThudoActivityIndicator(size: 18),
            ],
          ),
          if (_downloadNotice != null) ...[
            const SizedBox(height: 10),
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  _downloadNotice!,
                  style: Theme.of(
                    context,
                  ).textTheme.bodySmall?.copyWith(color: scheme.primary),
                ),
                if (_lastSavedAttachmentPath != null) ...[
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      _foruiButton(
                        context,
                        key: const ValueKey<String>(
                          'learn-announcement-attachment-open',
                        ),
                        variant: FButtonVariant.secondary,
                        size: FButtonSizeVariant.sm,
                        onPress: _openSavedAttachment,
                        prefix: const Icon(
                          Icons.open_in_new_rounded,
                          size: 16,
                        ),
                        child: const Text('打开文件'),
                      ),
                      _foruiButton(
                        context,
                        key: const ValueKey<String>(
                          'learn-announcement-attachment-copy-path',
                        ),
                        variant: FButtonVariant.outline,
                        size: FButtonSizeVariant.sm,
                        onPress: _copySavedAttachmentPath,
                        prefix: const Icon(Icons.copy_rounded, size: 16),
                        child: const Text('复制路径'),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ],
          if (_downloadError != null) ...[
            const SizedBox(height: 10),
            Text(
              _downloadError!,
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(color: scheme.error),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildInlineErrorBanner(
    BuildContext context, {
    Key? key,
    required String message,
    VoidCallback? onRetry,
    VoidCallback? onLogin,
    VoidCallback? onDismiss,
  }) {
    final scheme = Theme.of(context).colorScheme;
    return Material(
      key: key,
      color: scheme.errorContainer.withValues(alpha: 0.45),
      shape: RoundedRectangleBorder(
        borderRadius: ThudoRadius.medium,
        side: BorderSide(color: scheme.error.withValues(alpha: 0.3)),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Icon(Icons.error_outline, size: 18, color: scheme.error),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                message,
                style: Theme.of(
                  context,
                ).textTheme.bodySmall?.copyWith(color: scheme.error),
              ),
            ),
            if (onLogin != null) ...[
              const SizedBox(width: 6),
              _foruiButton(
        context,
                variant: FButtonVariant.ghost,
                size: FButtonSizeVariant.sm,
                onPress: onLogin,
                child: const Text('登录'),
              ),
            ],
            if (onRetry != null) ...[
              const SizedBox(width: 6),
              _foruiButton(
        context,
                variant: FButtonVariant.outline,
                size: FButtonSizeVariant.sm,
                onPress: onRetry,
                prefix: const Icon(Icons.refresh, size: 16),
                child: const Text('重试'),
              ),
            ],
            if (onDismiss != null)
              ThudoIconButton(
                tooltip: '关闭提示',
                onPressed: onDismiss,
                icon: const Icon(Icons.close, size: 16),
              ),
          ],
        ),
      ),
    );
  }
}

class _AnnouncementRichTextBlock extends StatefulWidget {
  const _AnnouncementRichTextBlock({
    required this.spans,
    required this.onCopyLink,
    this.isHeading = false,
  });

  final List<LearnAnnouncementSpan> spans;
  final ValueChanged<String> onCopyLink;
  final bool isHeading;

  @override
  State<_AnnouncementRichTextBlock> createState() =>
      _AnnouncementRichTextBlockState();
}

class _AnnouncementRichTextBlockState
    extends State<_AnnouncementRichTextBlock> {
  final List<TapGestureRecognizer> _recognizers = <TapGestureRecognizer>[];

  @override
  void initState() {
    super.initState();
    _rebuildRecognizers();
  }

  @override
  void didUpdateWidget(covariant _AnnouncementRichTextBlock oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.spans != widget.spans) {
      _rebuildRecognizers();
    }
  }

  @override
  void dispose() {
    _disposeRecognizers();
    super.dispose();
  }

  void _disposeRecognizers() {
    for (final recognizer in _recognizers) {
      recognizer.dispose();
    }
    _recognizers.clear();
  }

  void _rebuildRecognizers() {
    _disposeRecognizers();
    for (final span in widget.spans) {
      final url = span.url?.trim();
      if (span.kind == 'link' && url != null && url.isNotEmpty) {
        final recognizer = TapGestureRecognizer()
          ..onTap = () => widget.onCopyLink(url);
        _recognizers.add(recognizer);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final bodyStyle = widget.isHeading
        ? theme.textTheme.titleSmall?.copyWith(
            fontWeight: FontWeight.w600,
            height: 1.45,
            color: scheme.onSurface,
          )
        : theme.textTheme.bodyMedium?.copyWith(
            height: 1.65,
            color: scheme.onSurface,
          );
    final linkStyle = bodyStyle?.copyWith(
      color: scheme.primary,
      decoration: TextDecoration.underline,
      decorationColor: scheme.primary,
    );

    final textSpans = <InlineSpan>[];
    final linkEntries = <({String label, String url})>[];
    final seenUrls = <String>{};
    var recognizerIndex = 0;

    for (final span in widget.spans) {
      final url = span.url?.trim();
      if (span.kind == 'link' && url != null && url.isNotEmpty) {
        final recognizer = recognizerIndex < _recognizers.length
            ? _recognizers[recognizerIndex++]
            : null;
        textSpans.add(
          TextSpan(text: span.text, style: linkStyle, recognizer: recognizer),
        );
        if (seenUrls.add(url)) {
          linkEntries.add((label: span.text.trim(), url: url));
        }
      } else {
        textSpans.add(TextSpan(text: span.text));
      }
    }

    final plainText = widget.spans.map((span) => span.text).join().trim();

    String linkChipLabel(({String label, String url}) entry) {
      if (plainText == entry.url) return '复制链接';
      final isWebVpnMapped = entry.url.contains('webvpn.tsinghua.edu.cn/');
      if (isWebVpnMapped &&
          entry.label.isNotEmpty &&
          entry.label != entry.url) {
        return '复制「${entry.label}」链接';
      }
      return entry.url;
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SelectableText.rich(TextSpan(style: bodyStyle, children: textSpans)),
        if (linkEntries.isNotEmpty) ...[
          const SizedBox(height: 6),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final entry in linkEntries)
                Tooltip(
                  message: '复制链接：${entry.url}',
                  child: ThudoTappable(
                    onTap: () => widget.onCopyLink(entry.url),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: scheme.primary.withValues(alpha: 0.08),
                        borderRadius: ThudoRadius.pillRadius,
                        border: Border.all(
                          color: scheme.primary.withValues(alpha: 0.25),
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.link_rounded,
                            size: 14,
                            color: scheme.primary,
                          ),
                          const SizedBox(width: 5),
                          ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 360),
                            child: Text(
                              linkChipLabel(entry),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context).textTheme.labelSmall
                                  ?.copyWith(color: scheme.primary),
                            ),
                          ),
                          const SizedBox(width: 5),
                          Icon(
                            Icons.content_copy_rounded,
                            size: 12,
                            color: scheme.primary,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ],
      ],
    );
  }
}

class _AnnouncementInlineImage extends StatefulWidget {
  const _AnnouncementInlineImage({
    super.key,
    required this.gateway,
    required this.selector,
    this.alt,
    this.onRequestError,
  });

  final LearnAnnouncementDetailRuntimeGateway gateway;
  final String selector;
  final String? alt;
  final void Function(Object error)? onRequestError;

  @override
  State<_AnnouncementInlineImage> createState() =>
      _AnnouncementInlineImageState();
}

class _AnnouncementInlineImageState extends State<_AnnouncementInlineImage> {
  LearnAnnouncementImage? _image;
  bool _loading = true;
  String? _error;
  int _generation = 0;

  @override
  void initState() {
    super.initState();
    unawaited(Future<void>.microtask(_load));
  }

  @override
  void didUpdateWidget(covariant _AnnouncementInlineImage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.selector != widget.selector ||
        oldWidget.gateway != widget.gateway) {
      unawaited(_load());
    }
  }

  @override
  void dispose() {
    _generation++;
    super.dispose();
  }

  Future<void> _load() async {
    final generation = ++_generation;
    if (mounted) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final image = await widget.gateway.loadLearnAnnouncementImage(
        selector: widget.selector,
      );
      if (!mounted || generation != _generation) {
        return;
      }
      if (image.bytes.isEmpty || image.mimeType.trim().isEmpty) {
        throw StateError('公告内嵌图片内容未确认，无法显示');
      }
      setState(() {
        _image = image;
        _loading = false;
        _error = null;
      });
    } on Object catch (error) {
      widget.onRequestError?.call(error);
      if (!mounted || generation != _generation) {
        return;
      }
      setState(() {
        _loading = false;
        _error = _announcementDetailErrorMessage(
          error,
          fallback: '图片加载失败，请重试',
        );
      });
    }
  }

  Future<void> _openZoomDialog(
    BuildContext context,
    LearnAnnouncementImage image,
  ) async {
    final alt = _trimmed(widget.alt);
    await showThudoDialog<void>(
      context: context,
      builder: (dialogContext) {
        final size = MediaQuery.sizeOf(dialogContext);
        return Dialog(
          key: const ValueKey<String>('learn-announcement-image-zoom-dialog'),
          insetPadding: const EdgeInsets.all(20),
          clipBehavior: Clip.antiAlias,
          child: SizedBox(
            width: (size.width - 40).clamp(320.0, 960.0),
            height: (size.height - 40).clamp(320.0, 760.0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 10, 8, 10),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          alt.isEmpty ? '图片预览' : alt,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(dialogContext).textTheme.titleMedium,
                        ),
                      ),
                      ThudoIconButton(
                        tooltip: '关闭预览',
                        onPressed: () => Navigator.of(dialogContext).pop(),
                        icon: const Icon(Icons.close),
                      ),
                    ],
                  ),
                ),
                const ThudoDivider(),
                Expanded(
                  child: ColoredBox(
                    color: Colors.white,
                    child: InteractiveViewer(
                      minScale: 0.5,
                      maxScale: 5.0,
                      child: Center(
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Image.memory(
                            image.bytes,
                            fit: BoxFit.contain,
                            gaplessPlayback: true,
                            frameBuilder: thudoImageFrameBuilder(),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final alt = _trimmed(widget.alt);

    final Widget content;
    if (_loading) {
      content = Container(
        key: const ValueKey<String>('inline-image-loading'),
        height: 140,
        decoration: BoxDecoration(
          color: scheme.surfaceContainerHighest.withValues(alpha: 0.4),
          borderRadius: ThudoRadius.medium,
          border: Border.all(color: scheme.outlineVariant),
        ),
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const ThudoActivityIndicator(size: 24),
              const SizedBox(height: 10),
              Text(
                alt.isEmpty ? '正在加载图片…' : '正在加载图片：$alt',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      );
    } else if (_error != null || _image == null) {
      final error = _error;
      content = Container(
        key: const ValueKey<String>('inline-image-error'),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: scheme.errorContainer.withValues(alpha: 0.35),
          borderRadius: ThudoRadius.medium,
          border: Border.all(color: scheme.error.withValues(alpha: 0.35)),
        ),
        child: Row(
          children: [
            Icon(Icons.broken_image_outlined, color: scheme.error, size: 22),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                error ?? '图片加载失败，请重试',
                style: Theme.of(
                  context,
                ).textTheme.bodySmall?.copyWith(color: scheme.error),
              ),
            ),
            const SizedBox(width: 8),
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
      );
    } else {
      final image = _image!;
      content = Material(
        key: const ValueKey<String>('inline-image-ready'),
        color: Colors.transparent,
        child: ThudoTappable(
          onTap: () => _openZoomDialog(context, image),
          child: Container(
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              borderRadius: ThudoRadius.medium,
              border: Border.all(color: scheme.outlineVariant),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Clean white backdrop keeps transparent-background QR codes
                // crisp and scannable even in dark theme.
                Container(
                  color: Colors.white,
                  padding: const EdgeInsets.all(10),
                  constraints: const BoxConstraints(maxHeight: 360),
                  child: Center(
                    child: Image.memory(
                      image.bytes,
                      fit: BoxFit.contain,
                      gaplessPlayback: true,
                      frameBuilder: thudoImageFrameBuilder(),
                      semanticLabel: alt.isEmpty ? '公告图片' : alt,
                      errorBuilder: (_, _, _) => Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.broken_image_outlined,
                            color: scheme.error,
                            size: 24,
                          ),
                          const SizedBox(height: 6),
                          Text(
                            '图片无法解码，请重试',
                            style: Theme.of(
                              context,
                            ).textTheme.bodySmall?.copyWith(color: scheme.error),
                          ),
                          const SizedBox(height: 6),
                          _foruiButton(
                            context,
                            variant: FButtonVariant.outline,
                            size: FButtonSizeVariant.sm,
                            onPress: _load,
                            child: const Text('重试'),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                Container(
                  color: scheme.surfaceContainerHighest.withValues(alpha: 0.55),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          alt.isEmpty ? '公告图片' : alt,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.labelSmall
                              ?.copyWith(color: scheme.onSurfaceVariant),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Icon(
                        Icons.zoom_in_rounded,
                        size: 14,
                        color: scheme.primary,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        '点击放大',
                        style: Theme.of(
                          context,
                        ).textTheme.labelSmall?.copyWith(color: scheme.primary),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return AnimatedSize(
      duration: ThudoMotion.durationOf(context, ThudoMotion.medium),
      curve: ThudoMotion.standard,
      alignment: Alignment.topCenter,
      child: content,
    );
  }
}

Color _favoriteStarColor(BuildContext context) {
  return Theme.of(context).brightness == Brightness.dark
      ? Colors.amber.shade400
      : Colors.amber.shade700;
}

const _knownSafeAnnouncementErrors = <String>[
  '仅学生角色支持收藏或取消收藏课程公告',
  '目标文件已存在，请另选保存位置',
  '所选保存位置无法写入，请重新选择',
  '网络学堂公告附件保存路径无效，请重新选择',
  '公告内嵌图片超过 12 MB 大小上限',
  '公告内嵌图片内容未确认，无法显示',
  '公告附件超过 512 MB 下载上限',
  '网络学堂公告附件返回内容未确认，已停止保存',
  '公告图片选择无效，请重新打开公告详情',
  '公告附件选择无效，请重新打开公告详情',
  '公告图片链接已过期，请重新打开公告详情',
  '公告附件链接已过期，请重新打开公告详情',
  '网络学堂账号会话已变更，请重新打开公告详情',
  '网络学堂账号会话未确认，请重新登录',
  '网络学堂拒绝了本次公告收藏操作',
  '网络学堂公告收藏结果未确认，请刷新后查看',
  '网络学堂公告收藏来源路径未确认，已停止操作',
  '网络学堂公告收藏网络连接失败，请稍后重试',
  '网络学堂公告收藏请求失败，请稍后重试',
  '网络学堂课程不在当前真实课程列表中',
  '网络学堂公告来源路径未确认，已停止读取',
  '网络学堂公告响应来源未确认，已停止读取',
  '网络学堂公告数据格式未确认，请稍后重试',
  '网络学堂公告网络连接失败，请稍后重试',
  '网络学堂公告请求失败，请稍后重试',
  '网络学堂资料下载结果未确认，请检查所选文件',
  '学习平台 CSRF 未确认，请重新建立会话',
];

bool _isSessionProblemMessage(String message) =>
    message.contains('服务会话已过期') ||
    message.contains('服务会话未建立') ||
    message.contains('重新建立会话') ||
    message.contains('重新登录');

String _announcementDetailErrorMessage(
  Object error, {
  required String fallback,
}) {
  final message = error.toString();
  final normalized = message.toLowerCase();
  for (final known in _knownSafeAnnouncementErrors) {
    if (message.contains(known)) {
      return known;
    }
  }
  if (normalized.contains('session has expired') ||
      normalized.contains('session expired') ||
      message.contains('服务会话已过期') ||
      message.contains('会话已过期')) {
    return '网络学堂服务会话已过期，请重新建立';
  }
  if (message.contains('服务会话未建立') ||
      message.contains('请先完成登录') ||
      normalized.contains('session is not established') ||
      normalized.contains('session not established')) {
    return '网络学堂服务会话未建立，请重新建立';
  }
  if (normalized.contains('network') ||
      normalized.contains('transport') ||
      normalized.contains('http request failed') ||
      message.contains('网络连接失败')) {
    return '网络学堂网络连接失败，请稍后重试';
  }
  return fallback;
}

LearnAnnouncementDetail _validateAnnouncementDetail(
  LearnAnnouncementDetail detail, {
  required String courseId,
  required String announcementId,
}) {
  if (detail.courseId.trim() != courseId.trim() ||
      detail.announcementId.trim() != announcementId.trim()) {
    throw StateError('网络学堂公告数据格式未确认，请稍后重试');
  }
  for (final block in detail.blocks) {
    if (!const {'paragraph', 'list_item', 'image'}.contains(block.kind)) {
      throw StateError('网络学堂公告数据格式未确认，请稍后重试');
    }
    if (block.kind == 'image') {
      final selector = block.imageSelector?.trim();
      if (selector == null || selector.isEmpty || !_isSafeText(selector)) {
        throw StateError('网络学堂公告数据格式未确认，请稍后重试');
      }
      final alt = block.imageAlt;
      if (alt != null && !_isSafeMultilineText(alt)) {
        throw StateError('网络学堂公告数据格式未确认，请稍后重试');
      }
    } else {
      for (final span in block.spans) {
        if (!const {'text', 'link'}.contains(span.kind)) {
          throw StateError('网络学堂公告数据格式未确认，请稍后重试');
        }
        if (!_isSafeMultilineText(span.text)) {
          throw StateError('网络学堂公告数据格式未确认，请稍后重试');
        }
        if (span.kind == 'link') {
          final url = span.url?.trim();
          if (url == null || url.isEmpty || !_isSafeAnnouncementUrl(url)) {
            throw StateError('网络学堂公告数据格式未确认，请稍后重试');
          }
        }
      }
    }
  }
  final attachment = detail.attachment;
  if (attachment != null) {
    final selector = attachment.selector.trim();
    final name = attachment.name.trim();
    final suggested = attachment.suggestedFilename.trim();
    if (suggested == '.' ||
        suggested == '..' ||
        suggested.contains(RegExp(r'[/\\]')) ||
        !_isSafeText(selector, name, suggested) ||
        (attachment.size != null && !_isSafeText(attachment.size!))) {
      throw StateError('网络学堂公告数据格式未确认，请稍后重试');
    }
  }
  return detail;
}

const Set<String> _placeholderAttachmentNames = <String>{
  '下载',
  '下载保存',
  '下载附件',
  '附件',
  '附件下载',
  '点击下载',
  '无',
  '无附件',
  '暂无',
  '暂无附件',
  'download',
  'attachment',
  'announcement_attachment',
  'none',
  'null',
  'undefined',
  '-',
  '--',
  '—',
};

final RegExp _attachmentFileExtensionPattern = RegExp(
  r'^[^./\\][^/\\]*\.[A-Za-z0-9]{1,10}$',
);

bool _isPlaceholderAttachmentName(String? raw) {
  final normalized = raw?.trim().toLowerCase() ?? '';
  if (normalized.isEmpty) {
    return true;
  }
  return _placeholderAttachmentNames.contains(normalized);
}

bool _hasValidAttachmentName(String? raw) => !_isPlaceholderAttachmentName(raw);

bool _hasAttachmentFileExtension(String filename) =>
    _attachmentFileExtensionPattern.hasMatch(filename.trim());

bool _isValidAttachmentSelector(String selector) {
  final trimmed = selector.trim();
  if (trimmed.isEmpty) {
    return false;
  }
  final lower = trimmed.toLowerCase();
  if (trimmed == '#' ||
      lower == 'null' ||
      lower == 'undefined' ||
      lower.startsWith('javascript:') ||
      lower.startsWith('data:') ||
      lower.startsWith('about:')) {
    return false;
  }
  if (trimmed.contains('://')) {
    final uri = Uri.tryParse(trimmed);
    if (uri == null || uri.host.isEmpty) {
      return false;
    }
    final scheme = uri.scheme.toLowerCase();
    return scheme == 'http' || scheme == 'https';
  }
  return true;
}

LearnAnnouncementAttachment? _resolveValidAnnouncementAttachment(
  LearnAnnouncementAttachment? attachment,
) {
  if (attachment == null) {
    return null;
  }
  final selector = attachment.selector.trim();
  final name = attachment.name.trim();
  final suggested = attachment.suggestedFilename.trim();
  if (!_isValidAttachmentSelector(selector)) {
    return null;
  }
  if (suggested.isEmpty ||
      suggested == '.' ||
      suggested == '..' ||
      suggested.contains(RegExp(r'[/\\]'))) {
    return null;
  }
  if (_isPlaceholderAttachmentName(name)) {
    if (_isPlaceholderAttachmentName(suggested) ||
        !_hasAttachmentFileExtension(suggested)) {
      return null;
    }
  }
  return attachment;
}

bool _isSafeAnnouncementUrl(String url) {
  if (!_isSafeText(url)) {
    return false;
  }
  final uri = Uri.tryParse(url);
  if (uri == null) {
    return false;
  }
  final scheme = uri.scheme.toLowerCase();
  if (scheme == 'http' || scheme == 'https') {
    return uri.host.isNotEmpty;
  }
  if (scheme == 'mailto') {
    return uri.path.trim().isNotEmpty;
  }
  return false;
}

bool _isSafeMultilineText(String value) {
  return !value.contains(
    RegExp(r'[\u0000-\u0008\u000B\u000C\u000E-\u001F\u007F]'),
  );
}

String _formatBytes(BigInt bytes) {
  final value = bytes.toDouble();
  if (value < 1024) {
    return '$bytes B';
  }
  if (value < 1024 * 1024) {
    return '${(value / 1024).toStringAsFixed(1)} KB';
  }
  return '${(value / (1024 * 1024)).toStringAsFixed(1)} MB';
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
    final attachmentName = announcement.attachmentName?.trim();
    if (announcement.courseId.trim() != courseId ||
        announcementId.isEmpty ||
        title.isEmpty ||
        publishedAt.isEmpty ||
        DateTime.tryParse(publishedAt) == null ||
        (expiresAt != null &&
            expiresAt.isNotEmpty &&
            DateTime.tryParse(expiresAt) == null) ||
        !_isSafeText(announcementId, title, publishedAt) ||
        (attachmentName != null &&
            attachmentName.isNotEmpty &&
            !_isSafeText(attachmentName))) {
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
