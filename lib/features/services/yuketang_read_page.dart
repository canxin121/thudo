import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:thudo/core/core.dart' hide ThudoSurface, ThudoSurfaceTone;
import 'package:thudo/features/overview/widgets/overview_components.dart'
    show ThudoSurface, ThudoSurfaceTone;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:thukit/thukit.dart' as extra_sdk;

import '../../core/service_data_sync.dart';
import '../../data/thukit_failure.dart';
import '../../state/thukit_client_provider.dart';

/// Read-only native view for Tsinghua Hetang Yuketang (荷塘雨课堂).
///
/// Displays enrolled courses, classroom activities (replays, presentations,
/// cards/homework/quizzes), and centered [ThudoDialog] details. Interactive
/// actions stay in the authenticated WebView.
/// Abstraction over [extra_sdk.YuketangClient]'s QR code login endpoints.
abstract class YuketangQrLoginService {
  Future<extra_sdk.YuketangQrLoginSession> startQrLogin();

  Future<extra_sdk.YuketangQrLoginPoll> pollQrLogin({
    required String token,
    int timeoutSecs = 10,
  });

  Future<extra_sdk.YuketangLoginStatus> checkLoginStatus();
}

/// Abstraction over [extra_sdk.YuketangClient]'s read endpoints (injectable for tests).
abstract class YuketangReadDataSource {
  Future<Map<String, dynamic>> userInfo();

  Future<List<Map<String, dynamic>>> courses();

  Future<Map<String, dynamic>> learnLogs({
    required BigInt classroomId,
    required int page,
    required int offset,
  });

  Future<Map<String, dynamic>> cardDetail({
    required BigInt classroomId,
    required BigInt cardId,
  });

  Future<Map<String, dynamic>> presentation(BigInt presentationId);

  Future<Map<String, dynamic>> replayInfo(BigInt lessonId);
}

class YuketangReadPage extends ConsumerStatefulWidget {
  const YuketangReadPage({
    super.key,
    this.gateway,
    this.embedded = false,
    this.qrLoginService,
    this.dataSource,
    this.qrPollInterval = const Duration(milliseconds: 500),
  });

  /// Deprecated: retained only for call-site compatibility; Yuketang reads
  /// directly from [thuKitClientProvider].
  final Object? gateway;

  /// When true, renders without an outer [ThudoPageScaffold] so it can be
  /// embedded directly inside the main 课程 (learn) workspace.
  final bool embedded;

  /// Optional override for QR code login and session status checks (e.g. tests).
  final YuketangQrLoginService? qrLoginService;

  /// Optional override for Yuketang read endpoints (e.g. tests).
  final YuketangReadDataSource? dataSource;

  /// Delay between consecutive QR login polls while pending.
  final Duration qrPollInterval;

  @override
  ConsumerState<YuketangReadPage> createState() => _YuketangReadPageState();
}

class _YuketangReadPageState extends ConsumerState<YuketangReadPage> {
  static const int _pageSize = 20;

  _YuketangUserInfo? _userInfo;
  String? _userInfoError;
  extra_sdk.YuketangLoginStatus? _loginStatus;
  bool _loadingCourses = false;
  String? _coursesError;
  List<_YuketangCourse> _courses = const [];

  _YuketangCourse? _selectedCourse;
  bool _loadingActivities = false;
  bool _loadingMoreActivities = false;
  String? _activitiesError;
  List<_YuketangActivity> _activities = const [];
  int _activitiesPage = 0;
  bool _hasMoreActivities = false;
  BigInt _totalActivities = BigInt.zero;
  final TextEditingController _activitySearchController =
      TextEditingController();
  String _activitySearchQuery = '';
  String _activityKindFilter = 'all';
  bool _onlyActiveOrUnfinished = false;

  int _lastResetGeneration = 0;
  int _sessionGeneration = 0;

  @override
  void initState() {
    super.initState();
    _lastResetGeneration = ServiceDataSyncBus.instance.resetGeneration;
    ServiceDataSyncBus.instance.addListener(_handleSyncReset);
    unawaited(_checkLoginStatus());
    unawaited(_loadUserInfo());
    unawaited(_loadCourses());
  }

  @override
  void dispose() {
    ServiceDataSyncBus.instance.removeListener(_handleSyncReset);
    _activitySearchController.dispose();
    super.dispose();
  }

  void _handleSyncReset() {
    if (!mounted) return;
    final nextResetGen = ServiceDataSyncBus.instance.resetGeneration;
    if (nextResetGen == _lastResetGeneration) return;
    _lastResetGeneration = nextResetGen;
    _sessionGeneration++;
    _activitySearchController.clear();
    setState(() {
      _userInfo = null;
      _userInfoError = null;
      _loginStatus = null;
      _loadingCourses = false;
      _coursesError = null;
      _courses = const [];
      _selectedCourse = null;
      _loadingActivities = false;
      _loadingMoreActivities = false;
      _activitiesError = null;
      _activities = const [];
      _activitiesPage = 0;
      _hasMoreActivities = false;
      _totalActivities = BigInt.zero;
      _activitySearchQuery = '';
      _activityKindFilter = 'all';
      _onlyActiveOrUnfinished = false;
    });
    unawaited(_checkLoginStatus());
    unawaited(_loadUserInfo());
    unawaited(_loadCourses());
  }

  bool _isActivityActiveOrUnfinished(_YuketangActivity activity) {
    final status = (activity.status ?? '').trim().toLowerCase();
    const doneKeywords = [
      '已完成',
      '已提交',
      '已结束',
      '已关闭',
      '已作答',
      '已签',
      '已读',
      '已截止',
      'finished',
      'completed',
      'submitted',
      'closed',
    ];
    if (doneKeywords.any(status.contains)) {
      return false;
    }
    const activeKeywords = [
      '进行中',
      '直播',
      '上课中',
      '答题中',
      '未提交',
      '未完成',
      '未作答',
      '待提交',
      '待完成',
      '开放中',
      '未签',
      'live',
      'ongoing',
      'unsubmitted',
      'pending',
    ];
    if (activeKeywords.any(status.contains)) {
      return true;
    }
    final kind = activity.kind.toLowerCase();
    final hasDeadline = (activity.deadline ?? '').trim().isNotEmpty;
    return (kind == 'homework' || kind == 'quiz') && hasDeadline;
  }

  List<_YuketangActivity> get _filteredActivities {
    final query = _activitySearchQuery.trim().toLowerCase();
    return _activities.where((activity) {
      if (_onlyActiveOrUnfinished && !_isActivityActiveOrUnfinished(activity)) {
        return false;
      }
      final kind = activity.kind.toLowerCase();
      final matchesKind = switch (_activityKindFilter) {
        'presentation' => kind == 'presentation' || kind == 'card',
        'replay' => kind == 'replay' || kind == 'lesson',
        'problem' =>
          kind == 'homework' ||
              kind == 'quiz' ||
              (activity.problemCount != null && activity.problemCount! > 0),
        'announcement' => kind == 'announcement',
        _ => true,
      };
      if (!matchesKind) return false;
      if (query.isEmpty) return true;
      return activity.title.toLowerCase().contains(query) ||
          _activityKindLabel(activity.kind).toLowerCase().contains(query) ||
          (activity.status ?? '').toLowerCase().contains(query);
    }).toList();
  }

  Future<_YuketangSdkAdapter> _resolveGateway() async {
    final injected = widget.dataSource;
    if (injected != null) {
      return _YuketangSdkAdapter.fromDataSource(injected);
    }
    final client = await ref.read(thuKitClientProvider.future);
    return _YuketangSdkAdapter(client.yuketang);
  }

  Future<YuketangQrLoginService> _resolveQrLoginService() async {
    final injected = widget.qrLoginService;
    if (injected != null) return injected;
    return _resolveGateway();
  }

  Future<void> _checkLoginStatus() async {
    final generation = _sessionGeneration;
    try {
      final service = await _resolveQrLoginService();
      if (!mounted || generation != _sessionGeneration) return;
      final status = await service.checkLoginStatus();
      if (!mounted || generation != _sessionGeneration) return;
      setState(() {
          _loginStatus = status;
        final user = status.user;
        if (status.authenticated &&
            user != null &&
            user.name.trim().isNotEmpty) {
          _userInfo = _YuketangUserInfo(
            userId: user.userId,
            name: user.name,
            schoolNumber: user.schoolNumber,
            schoolName: user.schoolName,
            avatarUrl: user.avatarUrl,
            email: user.email,
          );
          _userInfoError = null;
        }
      });
    } on Object {
      // Login status check is best-effort; course/user requests surface errors.
    }
  }

  Future<void> _openQrLoginDialog() async {
    YuketangQrLoginService? service;
    String? initError;
    try {
      service = await _resolveQrLoginService();
    } on Object catch (error) {
      initError = '初始化雨课堂登录服务失败：${thuKitErrorMessage(error)}';
    }
    if (!mounted) return;
    final authenticated = await showThudoDialog<bool>(
      context: context,
      builder: (_) => YuketangQrLoginDialog(
        service: service,
        initialError: initError,
        pollInterval: widget.qrPollInterval,
        onOpenWebView: () => _openInWebView(),
      ),
    );
    if (!mounted || authenticated != true) return;
    showThudoToast(context, '荷塘雨课堂扫码登录成功，正在刷新课程数据…');
    await _refreshAll();
  }

  Future<void> _loadUserInfo() async {
    final generation = _sessionGeneration;
    if (mounted && _userInfoError != null) {
      setState(() => _userInfoError = null);
    }
    try {
      final gw = await _resolveGateway();
      if (!mounted || generation != _sessionGeneration) return;
      final res = await gw.loadYuketangUserInfo();
      if (!mounted || generation != _sessionGeneration) return;
      final normalizedError = _normalizeError(res.error);
      if (normalizedError != null) {
        setState(() {
          _userInfoError = '读取雨课堂用户信息失败：$normalizedError';
        });
        return;
      }
      if (res.user.name.trim().isEmpty) {
        return;
      }
      setState(() {
        _userInfo = res.user;
        _userInfoError = null;
      });
    } on Object catch (error) {
      if (!mounted || generation != _sessionGeneration) return;
      setState(() {
        _userInfoError = '读取雨课堂用户信息失败：${thuKitErrorMessage(error)}';
      });
    }
  }

  Future<void> _loadCourses() async {
    if (!mounted) return;
    final generation = _sessionGeneration;
    setState(() {
      _loadingCourses = true;
      _coursesError = null;
    });
    try {
      final gw = await _resolveGateway();
      if (!mounted || generation != _sessionGeneration) return;
      final res = await gw.loadYuketangCourses();
      if (!mounted || generation != _sessionGeneration) return;
      setState(() {
        _loadingCourses = false;
        _courses = res.courses;
        _coursesError = _normalizeError(res.error);
      });
    } on Object catch (e) {
      if (!mounted || generation != _sessionGeneration) return;
      setState(() {
        _loadingCourses = false;
        _coursesError = '加载雨课堂课程失败：${thuKitErrorMessage(e)}';
      });
    }
  }

  Future<void> _selectCourse(_YuketangCourse course) async {
    if (!mounted) return;
    _activitySearchController.clear();
    setState(() {
      _selectedCourse = course;
      _loadingActivities = true;
      _loadingMoreActivities = false;
      _activitiesError = null;
      _activities = const [];
      _activitiesPage = 0;
      _hasMoreActivities = false;
      _totalActivities = BigInt.zero;
      _activitySearchQuery = '';
      _activityKindFilter = 'all';
    });
    // Yuketang's /v2/api/web/logs/learn/{classroom_id} endpoint is 0-indexed.
    await _fetchActivities(course: course, page: 0, append: false);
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
    required _YuketangCourse course,
    required int page,
    required bool append,
  }) async {
    final generation = _sessionGeneration;
    try {
      final gw = await _resolveGateway();
      if (!mounted ||
          generation != _sessionGeneration ||
          _selectedCourse?.classroomId != course.classroomId) {
        return;
      }
      final res = await gw.loadYuketangActivities(
        classroomId: course.classroomId,
        page: page,
        offset: _pageSize,
      );
      if (!mounted ||
          generation != _sessionGeneration ||
          _selectedCourse?.classroomId != course.classroomId) {
        return;
      }
      setState(() {
        _loadingActivities = false;
        _loadingMoreActivities = false;
        final nextActivities = append
            ? <_YuketangActivity>[..._activities, ...res.activities]
            : res.activities;
        _activities = nextActivities;
        _activitiesPage = res.page;
        _hasMoreActivities = res.hasMore;
        _totalActivities = !res.hasMore
            ? (res.total > BigInt.from(nextActivities.length)
                  ? res.total
                  : BigInt.from(nextActivities.length))
            : res.total;
        _activitiesError = _normalizeError(res.error);
      });
    } on Object catch (e) {
      if (!mounted || _selectedCourse?.classroomId != course.classroomId) {
        return;
      }
      setState(() {
        _loadingActivities = false;
        _loadingMoreActivities = false;
        _activitiesError = '加载课堂活动失败：${thuKitErrorMessage(e)}';
      });
    }
  }

  Future<void> _refreshAll() async {
    unawaited(_checkLoginStatus());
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

  Future<void> _openActivityDetail(_YuketangActivity activity) async {
    _YuketangSdkAdapter? gw;
    String? gatewayError;
    try {
      gw = await _resolveGateway();
    } on Object catch (error) {
      gatewayError = '初始化雨课堂服务失败：${thuKitErrorMessage(error)}';
    }
    if (!mounted) return;
    await showThudoDialog<void>(
      context: context,
      builder: (_) => _YuketangActivityDetailDialog(
        activity: activity,
        gateway: gw,
        gatewayError: gatewayError,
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

    final innerBody = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (widget.embedded)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Row(
              children: [
                Text(
                  '荷塘雨课堂',
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                if (_loginStatus != null) ...[
                  const SizedBox(width: 8),
                  ThudoStatusPill(
                    key: const ValueKey<String>('yuketang-login-status-pill'),
                    label: _loginStatus!.authenticated ? '已登录' : '未登录',
                    tone: _loginStatus!.authenticated
                        ? ThudoStatusTone.success
                        : ThudoStatusTone.warning,
                    compact: true,
                  ),
                ],
                const Spacer(),
                ThudoIconButton(
                  tooltip: '刷新',
                  onPressed:
                      _loadingCourses ? null : () => unawaited(_refreshAll()),
                  icon: const Icon(Icons.refresh_outlined, size: 18),
                ),
                const SizedBox(width: 6),
                _foruiButton(
                  context,
                  key: const ValueKey<String>('yuketang-qr-login-button'),
                  variant:
                      (_loginStatus != null && !_loginStatus!.authenticated) ||
                          _coursesError != null
                      ? FButtonVariant.primary
                      : FButtonVariant.secondary,
                  size: FButtonSizeVariant.sm,
                  onPress: () => unawaited(_openQrLoginDialog()),
                  prefix: const Icon(Icons.qr_code_2_rounded, size: 15),
                  child: const Text('扫码登录'),
                ),
                const SizedBox(width: 6),
                _foruiButton(
                  context,
                  variant: FButtonVariant.secondary,
                  size: FButtonSizeVariant.sm,
                  onPress: () => _openInWebView(),
                  prefix: const Icon(Icons.open_in_browser_outlined, size: 15),
                  child: const Text('打开网页'),
                ),
              ],
            ),
          ),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ThudoAnimatedReveal(
                visible: _userInfo != null,
                child: _userInfo == null
                    ? const SizedBox.shrink()
                    : Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: _buildUserInfoBanner(theme, _userInfo!),
                      ),
              ),
              if (_loginStatus != null && !_loginStatus!.authenticated)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: ThudoSurface(
                    key: const ValueKey<String>('yuketang-unauthenticated-banner'),
                    tone: ThudoSurfaceTone.subtle,
                    radius: 12,
                    leadingAccentColor: theme.colorScheme.primary,
                    padding: const EdgeInsets.fromLTRB(14, 10, 12, 10),
                    child: Row(
                      children: [
                        Icon(
                          Icons.qr_code_scanner_rounded,
                          size: 18,
                          color: theme.colorScheme.primary,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            '当前未登录荷塘雨课堂或登录已过期，请使用微信或雨课堂 App 扫码登录。',
                            style: theme.textTheme.bodySmall,
                          ),
                        ),
                        const SizedBox(width: 10),
                        _foruiButton(
                          context,
                          key: const ValueKey<String>(
                            'yuketang-banner-qr-login-button',
                          ),
                          variant: FButtonVariant.primary,
                          size: FButtonSizeVariant.sm,
                          onPress: () => unawaited(_openQrLoginDialog()),
                          prefix: const Icon(Icons.qr_code_2_rounded, size: 15),
                          child: const Text('微信 / 雨课堂扫码登录'),
                        ),
                      ],
                    ),
                  ),
                ),
              if (_userInfo == null &&
                  _userInfoError != null &&
                  (_loginStatus == null || _loginStatus!.authenticated))
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: ThudoSurface(
                    tone: ThudoSurfaceTone.subtle,
                    radius: 12,
                    leadingAccentColor: theme.colorScheme.error,
                    padding: const EdgeInsets.fromLTRB(14, 8, 10, 8),
                    child: Row(
                      children: [
                        Icon(
                          Icons.warning_amber_rounded,
                          size: 16,
                          color: theme.colorScheme.error,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            _userInfoError!,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.error,
                            ),
                          ),
                        ),
                        _foruiButton(
                          context,
                          variant: FButtonVariant.secondary,
                          size: FButtonSizeVariant.sm,
                          onPress: () => unawaited(_openQrLoginDialog()),
                          prefix: const Icon(Icons.qr_code_2_rounded, size: 15),
                          child: const Text('扫码登录'),
                        ),
                        const SizedBox(width: 6),
                        _foruiButton(
                          context,
                          variant: FButtonVariant.ghost,
                          size: FButtonSizeVariant.sm,
                          onPress: () => unawaited(_loadUserInfo()),
                          child: const Text('重试'),
                        ),
                      ],
                    ),
                  ),
                ),
              ThudoFixedProgressSlot(
                active:
                    (_loadingCourses && _courses.isNotEmpty) ||
                    (_loadingActivities && _activities.isNotEmpty),
                borderRadius: BorderRadius.circular(999),
              ),
              const SizedBox(height: 6),
              Expanded(
                child: _loadingCourses && _courses.isEmpty
                    ? const SingleChildScrollView(
                        child: ThudoSplitPaneSkeleton(wideBreakpoint: 760),
                      )
                    : wide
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
                    : ThudoAnimatedSwitcher(
                        slideOffset: _selectedCourse == null
                            ? const Offset(-0.04, 0)
                            : const Offset(0.04, 0),
                        alignment: Alignment.topCenter,
                        child: _selectedCourse == null
                            ? SizedBox.expand(
                                key: const ValueKey<String>(
                                  'yuketang-course-pane',
                                ),
                                child: _buildCoursePane(theme),
                              )
                            : SizedBox.expand(
                                key: ValueKey<String>(
                                  'yuketang-activity-pane-${_selectedCourse!.classroomId}',
                                ),
                                child: _buildActivityPane(
                                  theme,
                                  showBack: true,
                                ),
                              ),
                      ),
              ),
            ],
          ),
        ),
      ],
    );

    if (widget.embedded) {
      return innerBody;
    }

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
          key: const ValueKey<String>('yuketang-qr-login-button'),
          variant:
              (_loginStatus != null && !_loginStatus!.authenticated) ||
                  _coursesError != null
              ? FButtonVariant.primary
              : FButtonVariant.secondary,
          size: FButtonSizeVariant.sm,
          onPress: () => unawaited(_openQrLoginDialog()),
          prefix: const Icon(Icons.qr_code_2_rounded, size: 16),
          child: const Text('微信 / 雨课堂扫码登录'),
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
          child: innerBody,
        ),
      ),
    );
  }

  Widget _buildUserInfoBanner(
    ThemeData theme,
    _YuketangUserInfo user,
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
      radius: 14,
      leadingAccentColor: theme.colorScheme.primary,
      padding: const EdgeInsets.fromLTRB(16, 10, 14, 10),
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
                if (_loginStatus?.authenticated == true)
                  const ThudoStatusPill(
                    label: '已登录',
                    tone: ThudoStatusTone.success,
                    compact: true,
                  ),
                for (final tag in tags)
                  Text(
                    tag,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                      fontFeatures: const [FontFeature.tabularFigures()],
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
      radius: 16,
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Text('我的课程', style: theme.textTheme.titleMedium),
              const Spacer(),
              if (_courses.isNotEmpty)
                ThudoStatusPill(
                  label: '${_courses.length} 门',
                  tone: ThudoStatusTone.primary,
                  compact: true,
                ),
            ],
          ),
          const SizedBox(height: 8),
          Expanded(
            child: _loadingCourses && _courses.isEmpty
                ? const SingleChildScrollView(
                    child: ThudoListSkeleton(itemCount: 5, dense: true),
                  )
                : _coursesError != null && _courses.isEmpty
                ? Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(_coursesError!, textAlign: TextAlign.center),
                        const SizedBox(height: 12),
                        Wrap(
                          crossAxisAlignment: WrapCrossAlignment.center,
                          spacing: 8,
                          runSpacing: 8,
                          alignment: WrapAlignment.center,
                          children: [
                            _foruiButton(
                              context,
                              variant: FButtonVariant.primary,
                              size: FButtonSizeVariant.sm,
                              onPress: () => unawaited(_openQrLoginDialog()),
                              prefix: const Icon(
                                Icons.qr_code_2_rounded,
                                size: 16,
                              ),
                              child: const Text('扫码登录'),
                            ),
                            _foruiButton(
                              context,
                              variant: FButtonVariant.outline,
                              size: FButtonSizeVariant.sm,
                              onPress: () => unawaited(_loadCourses()),
                              prefix: const Icon(
                                Icons.refresh_outlined,
                                size: 16,
                              ),
                              child: const Text('重试'),
                            ),
                          ],
                        ),
                      ],
                    ),
                  )
                : _courses.isEmpty
                ? const Center(child: Text('暂无荷塘雨课堂课程'))
                : ListView.separated(
                    itemCount: _courses.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 6),
                    itemBuilder: (context, index) {
                      final course = _courses[index];
                      final selected =
                          _selectedCourse?.classroomId == course.classroomId;
                      final metaParts = <String>[
                        if (course.classroomName.trim().isNotEmpty)
                          course.classroomName.trim(),
                        if ((course.teacherName ?? '').trim().isNotEmpty)
                          course.teacherName!.trim(),
                      ];
                      final term = (course.term ?? '').trim();
                      final accentColor = theme.colorScheme.primary;
                      return ThudoSurface(
                        radius: 12,
                        tone: selected
                            ? ThudoSurfaceTone.subtle
                            : ThudoSurfaceTone.raised,
                        borderColor: selected
                            ? accentColor.withValues(alpha: 0.55)
                            : null,
                        leadingAccentColor: selected
                            ? accentColor
                            : accentColor.withValues(alpha: 0.30),
                        leadingAccentWidth: selected ? 3.0 : 2.5,
                        padding: const EdgeInsets.fromLTRB(12, 9, 10, 9),
                        onTap: () => unawaited(_selectCourse(course)),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Expanded(
                                  child: Text(
                                    course.courseName.isNotEmpty
                                        ? course.courseName
                                        : course.classroomName,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: theme.textTheme.titleSmall?.copyWith(
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                                if (selected) ...[
                                  const SizedBox(width: 6),
                                  Icon(
                                    Icons.chevron_right_rounded,
                                    size: 18,
                                    color: accentColor,
                                  ),
                                ],
                              ],
                            ),
                            if (metaParts.isNotEmpty || term.isNotEmpty) ...[
                              const SizedBox(height: 6),
                              Wrap(
                                spacing: 6,
                                runSpacing: 4,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                children: [
                                  if (metaParts.isNotEmpty)
                                    Text(
                                      metaParts.join(' · '),
                                      style: theme.textTheme.bodySmall
                                          ?.copyWith(
                                            color: theme
                                                .colorScheme
                                                .onSurfaceVariant,
                                          ),
                                    ),
                                  if (term.isNotEmpty)
                                    ThudoStatusPill(
                                      label: term,
                                      tone: selected
                                          ? ThudoStatusTone.primary
                                          : ThudoStatusTone.neutral,
                                      compact: true,
                                    ),
                                ],
                              ),
                            ],
                          ],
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
    final tokens = ThudoThemeExtension.of(context);
    final scheme = theme.colorScheme;

    var presentationCount = 0;
    var replayCount = 0;
    var problemCount = 0;
    var announcementCount = 0;
    var otherCount = 0;
    for (final activity in _activities) {
      final kind = activity.kind.toLowerCase();
      if (kind == 'presentation' || kind == 'card') {
        presentationCount++;
      } else if (kind == 'replay' || kind == 'lesson') {
        replayCount++;
      } else if (kind == 'homework' ||
          kind == 'quiz' ||
          (activity.problemCount != null && activity.problemCount! > 0)) {
        problemCount++;
      } else if (kind == 'announcement') {
        announcementCount++;
      } else {
        otherCount++;
      }
    }

    return ThudoSurface(
      radius: 16,
      padding: const EdgeInsets.all(12),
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
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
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
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: scheme.onSurfaceVariant,
                              ),
                            ),
                        ],
                      ),
                    ),
                    if (_totalActivities > BigInt.zero) ...[
                      const SizedBox(width: 8),
                      ThudoStatusPill(
                        label: '共 $_totalActivities 项',
                        tone: ThudoStatusTone.neutral,
                        compact: true,
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 8),
                LayoutBuilder(
                  builder: (context, constraints) {
                    final searchField = ThudoTextField(
                      controller: _activitySearchController,
                      hint: '搜索课件、回放、习题或公告…',
                      prefixIcon: const Icon(Icons.search_rounded, size: 18),
                      onChanged: (value) =>
                          setState(() => _activitySearchQuery = value),
                    );
                    final filterWrap = Wrap(
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        for (final entry in const [
                          ('all', '全部'),
                          ('presentation', '课件'),
                          ('replay', '回放'),
                          ('problem', '习题'),
                          ('announcement', '公告'),
                        ])
                          ThudoFilterPill(
                            label: entry.$2,
                            selected: _activityKindFilter == entry.$1,
                            expand: false,
                            onPressed: () =>
                                setState(() => _activityKindFilter = entry.$1),
                          ),
                        ThudoFilterPill(
                          icon: Icons.pending_actions_rounded,
                          label: '仅看进行中/未完成',
                          selected: _onlyActiveOrUnfinished,
                          expand: false,
                          onPressed: () => setState(
                            () => _onlyActiveOrUnfinished =
                                !_onlyActiveOrUnfinished,
                          ),
                        ),
                      ],
                    );
                    if (constraints.maxWidth >= 720) {
                      return Row(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 360),
                            child: searchField,
                          ),
                          const SizedBox(width: 12),
                          Expanded(child: filterWrap),
                        ],
                      );
                    }
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        searchField,
                        const SizedBox(height: 8),
                        filterWrap,
                      ],
                    );
                  },
                ),
                if (_activities.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  ThudoSegmentedBar(
                    height: 6,
                    showLegend: true,
                    segments: [
                      if (presentationCount > 0)
                        ThudoSegment(
                          value: presentationCount.toDouble(),
                          color: scheme.primary,
                          label: '课件 $presentationCount',
                          onTap: () => setState(
                            () => _activityKindFilter = 'presentation',
                          ),
                        ),
                      if (replayCount > 0)
                        ThudoSegment(
                          value: replayCount.toDouble(),
                          color: tokens.info,
                          label: '回放 $replayCount',
                          onTap: () =>
                              setState(() => _activityKindFilter = 'replay'),
                        ),
                      if (problemCount > 0)
                        ThudoSegment(
                          value: problemCount.toDouble(),
                          color: tokens.warning,
                          label: '习题 $problemCount',
                          onTap: () =>
                              setState(() => _activityKindFilter = 'problem'),
                        ),
                      if (announcementCount > 0)
                        ThudoSegment(
                          value: announcementCount.toDouble(),
                          color: tokens.success,
                          label: '公告 $announcementCount',
                          onTap: () => setState(
                            () => _activityKindFilter = 'announcement',
                          ),
                        ),
                      if (otherCount > 0)
                        ThudoSegment(
                          value: otherCount.toDouble(),
                          color: scheme.onSurfaceVariant,
                          label: '其他 $otherCount',
                          onTap: () =>
                              setState(() => _activityKindFilter = 'all'),
                        ),
                    ],
                  ),
                ],
                const SizedBox(height: 12),
                Expanded(
                  child: _loadingActivities && _activities.isEmpty
                      ? const SingleChildScrollView(
                          child: ThudoListSkeleton(itemCount: 5),
                        )
                      : _activitiesError != null && _activities.isEmpty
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
                      : Builder(
                          builder: (context) {
                            final visibleActivities = _filteredActivities;
                            if (visibleActivities.isEmpty) {
                              return const Center(
                                child: Text('没有符合筛选条件的课堂活动'),
                              );
                            }
                            final showLoadMore =
                                _hasMoreActivities &&
                                _activityKindFilter == 'all' &&
                                !_onlyActiveOrUnfinished &&
                                _activitySearchQuery.trim().isEmpty;
                            return NotificationListener<ScrollNotification>(
                              onNotification: (notification) {
                                if (showLoadMore &&
                                    !_loadingMoreActivities &&
                                    (notification is ScrollUpdateNotification ||
                                        notification is OverscrollNotification) &&
                                    notification.metrics.maxScrollExtent > 0 &&
                                    notification.metrics.pixels >=
                                        notification.metrics.maxScrollExtent -
                                            160) {
                                  unawaited(_loadMoreActivities());
                                }
                                return false;
                              },
                              child: ListView.separated(
                                itemCount:
                                    visibleActivities.length +
                                    (showLoadMore ? 1 : 0),
                                separatorBuilder: (_, _) =>
                                    const SizedBox(height: 6),
                              itemBuilder: (context, index) {
                                if (index >= visibleActivities.length) {
                                  return Center(
                                    child: _foruiButton(
                                      context,
                                      variant: FButtonVariant.ghost,
                                      size: FButtonSizeVariant.sm,
                                      onPress: _loadingMoreActivities
                                          ? null
                                          : () => unawaited(
                                              _loadMoreActivities(),
                                            ),
                                      child: Text(
                                        _loadingMoreActivities
                                            ? '正在加载更多...'
                                            : '加载更多活动',
                                      ),
                                    ),
                                  );
                                }
                                final activity = visibleActivities[index];
                                final (kindAccent, kindTone) =
                                    _activityKindVisual(context, activity.kind);
                                final statusText =
                                    (activity.status ?? '').trim();
                                final (
                                  statusAccent,
                                  statusTone,
                                  showDot,
                                  shouldPulse,
                                ) = _activityStatusVisual(context, statusText);
                                final createdAt =
                                    (activity.createdAt ?? '').trim();
                                final deadline =
                                    (activity.deadline ?? '').trim();
                                final problems = activity.problemCount;

                                return ThudoSurface(
                                  radius: 12,
                                  tone: ThudoSurfaceTone.subtle,
                                  leadingAccentColor: showDot
                                      ? statusAccent
                                      : kindAccent,
                                  padding: const EdgeInsets.fromLTRB(
                                    12,
                                    9,
                                    10,
                                    9,
                                  ),
                                  onTap: () => unawaited(
                                    _openActivityDetail(activity),
                                  ),
                                  child: Row(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.center,
                                    children: [
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Row(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.center,
                                              children: [
                                                if (showDot) ...[
                                                  ThudoPulseDot(
                                                    color: statusAccent,
                                                    size: 6.5,
                                                    animate: shouldPulse,
                                                  ),
                                                  const SizedBox(width: 4),
                                                ],
                                                Expanded(
                                                  child: Text(
                                                    activity.title,
                                                    maxLines: 2,
                                                    overflow:
                                                        TextOverflow.ellipsis,
                                                    style: theme
                                                        .textTheme
                                                        .titleSmall
                                                        ?.copyWith(
                                                          fontWeight:
                                                              FontWeight.w600,
                                                        ),
                                                  ),
                                                ),
                                              ],
                                            ),
                                            const SizedBox(height: 6),
                                            Wrap(
                                              spacing: 6,
                                              runSpacing: 5,
                                              crossAxisAlignment:
                                                  WrapCrossAlignment.center,
                                              children: [
                                                ThudoStatusPill(
                                                  icon: _activityKindIcon(
                                                    activity.kind,
                                                  ),
                                                  label: _activityKindLabel(
                                                    activity.kind,
                                                  ),
                                                  tone: kindTone,
                                                  compact: true,
                                                ),
                                                if (statusText.isNotEmpty)
                                                  ThudoStatusPill(
                                                    label: statusText,
                                                    tone: statusTone,
                                                    variant: showDot
                                                        ? ThudoPillVariant.solid
                                                        : ThudoPillVariant
                                                              .tonal,
                                                    compact: true,
                                                  ),
                                                if (problems != null &&
                                                    problems > 0)
                                                  ThudoStatusPill(
                                                    icon: Icons.quiz_outlined,
                                                    label: '$problems 题',
                                                    tone:
                                                        ThudoStatusTone.primary,
                                                    variant: ThudoPillVariant
                                                        .outlined,
                                                    compact: true,
                                                  ),
                                              ],
                                            ),
                                            if (createdAt.isNotEmpty ||
                                                deadline.isNotEmpty) ...[
                                              const SizedBox(height: 6),
                                              Wrap(
                                                crossAxisAlignment: WrapCrossAlignment.center,
                                                spacing: 12,
                                                runSpacing: 4,
                                                children: [
                                                  if (createdAt.isNotEmpty)
                                                    Row(
                                                      mainAxisSize:
                                                          MainAxisSize.min,
                                                      children: [
                                                        Icon(
                                                          Icons
                                                              .schedule_rounded,
                                                          size: 13,
                                                          color: scheme
                                                              .onSurfaceVariant,
                                                        ),
                                                        const SizedBox(
                                                          width: 4,
                                                        ),
                                                        Text(
                                                          createdAt,
                                                          style: theme
                                                              .textTheme
                                                              .labelSmall
                                                              ?.copyWith(
                                                                color: scheme
                                                                    .onSurfaceVariant,
                                                                fontFeatures:
                                                                    const [
                                                                      FontFeature.tabularFigures(),
                                                                    ],
                                                              ),
                                                        ),
                                                      ],
                                                    ),
                                                  if (deadline.isNotEmpty)
                                                    Row(
                                                      mainAxisSize:
                                                          MainAxisSize.min,
                                                      children: [
                                                        Icon(
                                                          Icons
                                                              .event_busy_outlined,
                                                          size: 13,
                                                          color: tokens.warning,
                                                        ),
                                                        const SizedBox(
                                                          width: 4,
                                                        ),
                                                        Text(
                                                          '截止 $deadline',
                                                          style: theme
                                                              .textTheme
                                                              .labelSmall
                                                              ?.copyWith(
                                                                color: tokens
                                                                    .warning,
                                                                fontWeight:
                                                                    FontWeight
                                                                        .w600,
                                                                fontFeatures:
                                                                    const [
                                                                      FontFeature.tabularFigures(),
                                                                    ],
                                                              ),
                                                        ),
                                                      ],
                                                    ),
                                                ],
                                              ),
                                            ],
                                          ],
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      Icon(
                                        Icons.chevron_right_outlined,
                                        size: 18,
                                        color: scheme.onSurfaceVariant,
                                      ),
                                    ],
                                  ),
                                );
                              },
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
    this.gatewayError,
    required this.onOpenWebView,
  });

  final _YuketangActivity activity;
  final _YuketangSdkAdapter? gateway;
  final String? gatewayError;
  final void Function(String? url) onOpenWebView;

  @override
  State<_YuketangActivityDetailDialog> createState() =>
      _YuketangActivityDetailDialogState();
}

class _YuketangActivityDetailDialogState
    extends State<_YuketangActivityDetailDialog> {
  bool _loading = true;
  String? _error;
  _YuketangReplayInfo? _replay;
  _YuketangPresentationDetail? _presentation;
  _YuketangCardDetail? _card;
  _YuketangPresentationDetail? _lessonPresentation;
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
    } on Object catch (e) {
      if (!mounted) return;
      setState(() {
        _loadingLessonPresentation = false;
        _lessonPresentationError = '加载单节课件失败：${thuKitErrorMessage(e)}';
      });
    }
  }

  Future<void> _loadDetail() async {
    final gw = widget.gateway;
    if (gw == null) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = widget.gatewayError ?? '当前运行时未启用雨课堂详情读取';
      });
      return;
    }
    final kind = widget.activity.kind.toLowerCase();
    final rawType = widget.activity.rawType;
    final linkedId = _parsePositiveBigInt(widget.activity.coursewareId);
    // MOOC online study packages (type 15), MOOC online exams (type 20), and
    // announcements (type 5 / 9) do not back slide-card detail endpoints.
    if (rawType == 15 ||
        rawType == 20 ||
        kind == 'announcement' ||
        kind == 'other') {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = null;
      });
      return;
    }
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
        _YuketangPresentationDetailResult? lessonResult;
        String? lessonPresentationFallbackError;
        if (linkedId != null) {
          try {
            final res = await gw.loadYuketangLessonPresentationDetail(
              lessonId: linkedId,
              presentationId: widget.activity.id,
            );
            final normalizedErr = _normalizeError(res.error);
            if (normalizedErr == null) {
              lessonResult = res;
            } else {
              lessonPresentationFallbackError = normalizedErr;
            }
          } on Object catch (error) {
            lessonPresentationFallbackError = thuKitErrorMessage(error);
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
          _error = _normalizeError(res.error) ??
              (res.presentation.slides.isEmpty
                  ? lessonPresentationFallbackError
                  : null);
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
    } on Object catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = '加载活动详情失败：${thuKitErrorMessage(e)}';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final videoUrl = _replay?.videoUrl;
    final courseWebUrl =
        'https://pro.yuketang.cn/v2/web/studentLog/${widget.activity.classroomId}';
    final createdAtText = (widget.activity.createdAt ?? '').trim();
    final deadlineText = (widget.activity.deadline ?? '').trim();
    final isSummaryOnly =
        _replay == null && _presentation == null && _card == null;

    final viewport = MediaQuery.sizeOf(context);
    final dialogWidth = (viewport.width - 48).clamp(320.0, 640.0);
    final maxBodyHeight = (viewport.height - 160).clamp(320.0, 600.0);
    return ThudoDialog(
      constraints: BoxConstraints(minWidth: 320, maxWidth: dialogWidth + 40),
      title: Text(
        widget.activity.title.isNotEmpty
            ? widget.activity.title
            : _activityKindLabel(widget.activity.kind),
      ),
      body: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: maxBodyHeight),
        child: SizedBox(
          width: dialogWidth,
          child: _loading
            ? const SingleChildScrollView(
                child: ThudoDetailDialogSkeleton(minHeight: 220, lineCount: 5),
              )
            : _error != null
            ? Text(_error!)
            : SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        ThudoStatusPill(
                          icon: _activityKindIcon(widget.activity.kind),
                          label: '类型：${_activityKindLabel(widget.activity.kind)}',
                          tone: _activityKindVisual(
                            context,
                            widget.activity.kind,
                          ).$2,
                          compact: true,
                        ),
                        if ((widget.activity.status ?? '').trim().isNotEmpty)
                          ThudoStatusPill(
                            label: widget.activity.status!.trim(),
                            tone: _activityStatusVisual(
                              context,
                              widget.activity.status!.trim(),
                            ).$2,
                            compact: true,
                          ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    if (_replay != null) ..._buildReplayContent(theme, _replay!),
                    ThudoAnimatedReveal(
                      visible:
                          _loadingLessonPresentation ||
                          _lessonPresentation != null ||
                          _lessonPresentationError != null,
                      child: Padding(
                        padding: const EdgeInsets.only(top: 16),
                        child: _buildLessonPresentationSection(theme),
                      ),
                    ),
                    if (_presentation != null)
                      ..._buildPresentationContent(theme, _presentation!),
                    if (_card != null) ..._buildCardContent(theme, _card!),
                    if (isSummaryOnly) ...[
                      if (createdAtText.isNotEmpty)
                        Text(
                          '发布时间：$createdAtText',
                          style: theme.textTheme.bodyMedium?.copyWith(
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      if (deadlineText.isNotEmpty) ...[
                        const SizedBox(height: 6),
                        Text(
                          '截止时间：$deadlineText',
                          style: theme.textTheme.bodyMedium?.copyWith(
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ],
                      const SizedBox(height: 10),
                      Text(
                        '该项为线上学习、测验或课程公告内容，请点击下方按钮在雨课堂网页中查看或作答。',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ],
                ),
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
          onPress: () => widget.onOpenWebView(videoUrl ?? courseWebUrl),
          prefix: const Icon(Icons.open_in_browser_outlined, size: 16),
          child: const Text('在 WebView 中打开'),
        ),
      ],
    );
  }

  List<Widget> _buildReplayContent(
    ThemeData theme,
    _YuketangReplayInfo replay,
  ) {
    final trimmedUrl = (replay.videoUrl ?? '').trim();
    final tabularStyle = theme.textTheme.bodyMedium?.copyWith(
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    return [
      Text(replay.title, style: theme.textTheme.titleSmall),
      const SizedBox(height: 8),
      if (replay.durationSeconds != null)
        Text(
          '时长：${_formatDuration(replay.durationSeconds!)}',
          style: tabularStyle,
        ),
      if ((replay.createdAt ?? '').trim().isNotEmpty)
        Text('录制时间：${replay.createdAt!.trim()}', style: tabularStyle),
      if (trimmedUrl.isNotEmpty) ...[
        const SizedBox(height: 10),
        Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 8,
          runSpacing: 8,
          children: [
            ThudoButton(
              variant: FButtonVariant.primary,
              size: FButtonSizeVariant.sm,
              mainAxisSize: MainAxisSize.min,
              onPress: () => widget.onOpenWebView(trimmedUrl),
              prefix: const Icon(Icons.play_circle_outline_rounded, size: 16),
              child: const Text('打开回放'),
            ),
            ThudoButton(
              variant: FButtonVariant.secondary,
              size: FButtonSizeVariant.sm,
              mainAxisSize: MainAxisSize.min,
              onPress: () async {
                await Clipboard.setData(ClipboardData(text: trimmedUrl));
                if (!mounted) return;
                showThudoToast(context, '已复制回放链接');
              },
              prefix: const Icon(Icons.copy_rounded, size: 15),
              child: const Text('复制链接'),
            ),
          ],
        ),
      ],
    ];
  }

  Widget _buildLessonPresentationSection(ThemeData theme) {
    final linkedId = _parsePositiveBigInt(widget.activity.coursewareId);
    return ThudoSurface(
      key: const ValueKey<String>('yuketang-lesson-presentation-section'),
      tone: ThudoSurfaceTone.subtle,
      radius: 12,
      leadingAccentColor: theme.colorScheme.primary,
      padding: const EdgeInsets.fromLTRB(15, 12, 12, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('单节课件详情', style: theme.textTheme.titleSmall),
          const SizedBox(height: 8),
          if (_loadingLessonPresentation && _lessonPresentation == null)
            const ThudoDetailDialogSkeleton(minHeight: 110, lineCount: 3)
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
    _YuketangPresentationDetail presentation,
  ) {
    return [
      Text(presentation.title, style: theme.textTheme.titleSmall),
      const SizedBox(height: 8),
      Text(
        '共 ${presentation.slides.length} 页课件',
        style: theme.textTheme.bodyMedium?.copyWith(
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
      ),
      const SizedBox(height: 8),
      ..._buildSlidesList(presentation.slides),
    ];
  }

  List<Widget> _buildCardContent(
    ThemeData theme,
    _YuketangCardDetail card,
  ) {
    return [
      Text(card.title, style: theme.textTheme.titleSmall),
      const SizedBox(height: 8),
      Text(
        '共 ${card.slideCount} 页内容',
        style: theme.textTheme.bodyMedium?.copyWith(
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
      ),
      const SizedBox(height: 8),
      ..._buildSlidesList(card.slides),
    ];
  }

  List<Widget> _buildSlidesList(List<_YuketangSlide> slides) {
    if (slides.isEmpty) {
      return const [Text('暂无页面预览信息')];
    }
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final problemSlides = slides.where((s) => s.hasProblem).toList();
    final normalSlideCount = slides.length - problemSlides.length;
    final activityStatus = (widget.activity.status ?? '').trim();

    return [
      ThudoSurface(
        tone: ThudoSurfaceTone.subtle,
        radius: 12,
        leadingAccentColor: problemSlides.isNotEmpty
            ? scheme.primary
            : scheme.outlineVariant,
        padding: const EdgeInsets.fromLTRB(15, 12, 12, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Wrap(
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 12,
                    runSpacing: 6,
                    children: [
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.slideshow_outlined,
                            size: 16,
                            color: scheme.primary,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            '总页数：${slides.length} 页',
                            style: theme.textTheme.labelMedium?.copyWith(
                              fontWeight: FontWeight.w600,
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                            ),
                          ),
                        ],
                      ),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.quiz_outlined,
                            size: 16,
                            color: problemSlides.isNotEmpty
                                ? scheme.primary
                                : scheme.onSurfaceVariant,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            '含随堂习题：${problemSlides.length} 页',
                            style: theme.textTheme.labelMedium?.copyWith(
                              color: problemSlides.isNotEmpty
                                  ? scheme.primary
                                  : scheme.onSurfaceVariant,
                              fontWeight: FontWeight.w600,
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
                _foruiButton(
                  context,
                  variant: FButtonVariant.secondary,
                  size: FButtonSizeVariant.sm,
                  onPress: () => widget.onOpenWebView(null),
                  prefix: const Icon(Icons.open_in_browser_outlined, size: 15),
                  child: const Text('打开雨课堂网页'),
                ),
              ],
            ),
            if (problemSlides.isNotEmpty) ...[
              const SizedBox(height: 8),
              ThudoSegmentedBar(
                height: 6,
                segments: [
                  ThudoSegment(
                    value: problemSlides.length.toDouble(),
                    color: scheme.primary,
                  ),
                  if (normalSlideCount > 0)
                    ThudoSegment(
                      value: normalSlideCount.toDouble(),
                      color: scheme.outlineVariant.withValues(alpha: 0.6),
                    ),
                ],
              ),
            ],
            if (problemSlides.isEmpty) ...[
              const SizedBox(height: 8),
              Text(
                '本课件暂无随堂习题，点击上方按钮可在雨课堂网页浏览完整课件。',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ] else ...[
              const SizedBox(height: 10),
              for (final slide in problemSlides)
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: ThudoSurface(
                    radius: 10,
                    tone: ThudoSurfaceTone.raised,
                    leadingAccentColor: scheme.primary,
                    leadingAccentWidth: 3,
                    padding: const EdgeInsets.fromLTRB(13, 8, 10, 8),
                    child: Row(
                      children: [
                        Icon(
                          Icons.help_outline_rounded,
                          size: 16,
                          color: scheme.primary,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '第 ${slide.index + 1} 页 · 含随堂习题',
                                style: theme.textTheme.bodySmall?.copyWith(
                                  fontWeight: FontWeight.w600,
                                  fontFeatures: const [
                                    FontFeature.tabularFigures(),
                                  ],
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                activityStatus.isNotEmpty
                                    ? '题干与作答状态：$activityStatus（完整题目请在雨课堂网页查看）'
                                    : '请在雨课堂网页查看完整题干与作答状态',
                                style: theme.textTheme.labelSmall?.copyWith(
                                  color: scheme.onSurfaceVariant,
                                ),
                              ),
                            ],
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
    ];
  }
}

String? _normalizeError(String? error) {
  final trimmed = error?.trim();
  return (trimmed == null || trimmed.isEmpty) ? null : trimmed;
}

(Color, ThudoStatusTone) _activityKindVisual(
  BuildContext context,
  String kind,
) {
  final scheme = Theme.of(context).colorScheme;
  final tokens = ThudoThemeExtension.of(context);
  return switch (kind.toLowerCase()) {
    'replay' || 'lesson' => (tokens.info, ThudoStatusTone.info),
    'presentation' || 'card' => (scheme.primary, ThudoStatusTone.primary),
    'homework' || 'quiz' => (tokens.warning, ThudoStatusTone.warning),
    'announcement' => (tokens.success, ThudoStatusTone.success),
    'checkin' || 'sign' || 'attendance' => (
      tokens.success,
      ThudoStatusTone.success,
    ),
    _ => (scheme.primary, ThudoStatusTone.neutral),
  };
}

(Color, ThudoStatusTone, bool, bool) _activityStatusVisual(
  BuildContext context,
  String status,
) {
  final scheme = Theme.of(context).colorScheme;
  final tokens = ThudoThemeExtension.of(context);
  final lower = status.trim().toLowerCase();
  if (lower.isEmpty) {
    return (scheme.onSurfaceVariant, ThudoStatusTone.neutral, false, false);
  }
  if (lower.contains('进行中') ||
      lower.contains('上课中') ||
      lower.contains('签到中') ||
      lower.contains('live') ||
      lower.contains('ongoing') ||
      lower.contains('in_progress')) {
    return (tokens.danger, ThudoStatusTone.danger, true, true);
  }
  if (lower.contains('未读') ||
      lower.contains('未完成') ||
      lower.contains('待提交') ||
      lower.contains('未提交') ||
      lower.contains('unread') ||
      lower.contains('active') ||
      lower.contains('open')) {
    return (tokens.warning, ThudoStatusTone.warning, true, false);
  }
  if (lower.contains('已完成') ||
      lower.contains('已提交') ||
      lower.contains('已签到') ||
      lower.contains('已读') ||
      lower.contains('done') ||
      lower.contains('submitted') ||
      lower.contains('completed')) {
    return (tokens.success, ThudoStatusTone.success, false, false);
  }
  return (scheme.onSurfaceVariant, ThudoStatusTone.neutral, false, false);
}

String _activityKindLabel(String kind) => switch (kind.toLowerCase()) {
  'replay' || 'lesson' => '课堂回放',
  'presentation' => '教学课件',
  'homework' => '课后作业',
  'quiz' => '随堂测验',
  'announcement' => '课程公告',
  'card' => '教学卡片',
  'checkin' || 'sign' || 'attendance' => '课堂签到',
  _ => '课堂活动',
};

IconData _activityKindIcon(String kind) => switch (kind.toLowerCase()) {
  'replay' || 'lesson' => Icons.ondemand_video_outlined,
  'presentation' => Icons.slideshow_outlined,
  'homework' => Icons.assignment_outlined,
  'quiz' => Icons.quiz_outlined,
  'announcement' => Icons.campaign_outlined,
  'checkin' || 'sign' || 'attendance' => Icons.how_to_reg_outlined,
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


BigInt _ykBigInt(dynamic value, [BigInt? fallback]) {
  if (value is BigInt) return value;
  if (value is int) return BigInt.from(value);
  if (value is num) return BigInt.from(value.toInt());
  if (value is String) {
    final parsed = BigInt.tryParse(value.trim());
    if (parsed != null) return parsed;
  }
  return fallback ?? BigInt.zero;
}

int? _ykIntOrNull(dynamic value) {
  if (value is int) return value;
  if (value is num) return value.toInt();
  if (value is String) return int.tryParse(value.trim());
  return null;
}

String? _ykStrOrNull(dynamic value) {
  if (value == null) return null;
  final text = value.toString().trim();
  return text.isEmpty ? null : text;
}

List<_YuketangSlide> _parseYkSlides(dynamic rawSlides) {
  if (rawSlides is! List<dynamic>) return const [];
  final out = <_YuketangSlide>[];
  for (var i = 0; i < rawSlides.length; i++) {
    final item = rawSlides[i];
    if (item is! Map<String, dynamic>) continue;
    out.add(
      _YuketangSlide(
        index: _ykIntOrNull(item['index']) ?? (i + 1),
        coverUrl: _ykStrOrNull(item['cover_url'] ?? item['coverUrl'] ?? item['cover']),
        thumbnailUrl: _ykStrOrNull(
          item['thumbnail_url'] ?? item['thumbnailUrl'] ?? item['thumbnail'],
        ),
        hasProblem: item['has_problem'] == true || item['hasProblem'] == true,
      ),
    );
  }
  return out;
}

/// Adapts [extra_sdk.YuketangClient] (`package:thukit/extra_services.dart`)
/// into typed Yuketang DTOs for [YuketangReadPage].
/// Dialog for WeChat / Yuketang app QR code login (`pro.yuketang.cn`).
class YuketangQrLoginDialog extends StatefulWidget {
  const YuketangQrLoginDialog({
    super.key,
    required this.service,
    this.initialError,
    this.pollTimeoutSecs = 10,
    this.pollInterval = const Duration(milliseconds: 500),
    this.onOpenWebView,
  });

  final YuketangQrLoginService? service;
  final String? initialError;
  final int pollTimeoutSecs;
  final Duration pollInterval;
  final VoidCallback? onOpenWebView;

  @override
  State<YuketangQrLoginDialog> createState() => _YuketangQrLoginDialogState();
}

class _YuketangQrLoginDialogState extends State<YuketangQrLoginDialog> {
  extra_sdk.YuketangQrLoginSession? _session;
  extra_sdk.YuketangQrLoginPoll? _poll;
  bool _loadingSession = false;
  bool _polling = false;
  String? _error;

  int _generation = 0;
  bool _disposed = false;
  Timer? _retryTimer;
  Completer<void>? _retryCompleter;

  @override
  void initState() {
    super.initState();
    if (widget.initialError != null) {
      _error = widget.initialError;
    } else if (widget.service == null) {
      _error = '雨课堂登录服务不可用';
    } else {
      unawaited(_startSession());
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _generation++;
    _cancelRetryDelay();
    super.dispose();
  }

  void _cancelRetryDelay() {
    _retryTimer?.cancel();
    _retryTimer = null;
    final completer = _retryCompleter;
    _retryCompleter = null;
    if (completer != null && !completer.isCompleted) {
      completer.complete();
    }
  }

  Future<void> _cancellableDelay(Duration duration, int generation) {
    _cancelRetryDelay();
    if (_disposed || generation != _generation || duration <= Duration.zero) {
      return Future<void>.value();
    }
    final completer = Completer<void>();
    _retryCompleter = completer;
    _retryTimer = Timer(duration, () {
      _retryTimer = null;
      if (_retryCompleter == completer) {
        _retryCompleter = null;
      }
      if (!completer.isCompleted) {
        completer.complete();
      }
    });
    return completer.future;
  }

  Future<void> _startSession() async {
    final service = widget.service;
    if (service == null) return;
    final generation = ++_generation;
    _cancelRetryDelay();
    setState(() {
      _loadingSession = true;
      _polling = false;
      _error = null;
      _poll = null;
    });
    try {
      final session = await service.startQrLogin();
      if (_disposed || !mounted || generation != _generation) return;
      setState(() {
        _session = session;
        _loadingSession = false;
        _polling = true;
        _error = null;
      });
      unawaited(
        _pollLoop(
          service: service,
          session: session,
          generation: generation,
        ),
      );
    } on Object catch (error) {
      if (_disposed || !mounted || generation != _generation) return;
      setState(() {
        _loadingSession = false;
        _polling = false;
        _error = '获取登录二维码失败：${thuKitErrorMessage(error)}';
      });
    }
  }

  Future<void> _pollLoop({
    required YuketangQrLoginService service,
    required extra_sdk.YuketangQrLoginSession session,
    required int generation,
  }) async {
    while (!_disposed && mounted && generation == _generation) {
      try {
        final poll = await service.pollQrLogin(
          token: session.token,
          timeoutSecs: widget.pollTimeoutSecs,
        );
        if (_disposed || !mounted || generation != _generation) return;
        if (poll.isAuthenticated) {
          setState(() {
            _poll = poll;
            _polling = false;
            _error = null;
          });
          Navigator.of(context).pop(true);
          return;
        }
        if (poll.isExpired || poll.isTotpRequired) {
          setState(() {
            _poll = poll;
            _polling = false;
            _error = null;
          });
          return;
        }
        setState(() {
          _poll = poll;
          _error = null;
        });
        await _cancellableDelay(widget.pollInterval, generation);
      } on Object catch (error) {
        if (_disposed || !mounted || generation != _generation) return;
        setState(() {
          _polling = false;
          _error = '轮询扫码状态失败：${thuKitErrorMessage(error)}';
        });
        return;
      }
    }
  }

  Uint8List? _decodeDataUriImage(String uri) {
    final commaIdx = uri.indexOf(',');
    if (commaIdx < 0 || commaIdx + 1 >= uri.length) return null;
    try {
      return base64Decode(uri.substring(commaIdx + 1).trim());
    } on Object {
      return null;
    }
  }

  Widget _buildQrPainter(String content) {
    return QrImageView(
      key: const ValueKey<String>('yuketang-qr-image-view'),
      data: content,
      version: QrVersions.auto,
      size: 200,
      backgroundColor: Colors.white,
      eyeStyle: const QrEyeStyle(
        eyeShape: QrEyeShape.square,
        color: Colors.black,
      ),
      dataModuleStyle: const QrDataModuleStyle(
        dataModuleShape: QrDataModuleShape.square,
        color: Colors.black,
      ),
    );
  }

  Widget _buildQrVisual(
    ThemeData theme,
    extra_sdk.YuketangQrLoginSession session,
  ) {
    final qrImage = (session.qrImage ?? '').trim();
    Widget qrChild;
    if (qrImage.startsWith('data:image/')) {
      final bytes = _decodeDataUriImage(qrImage);
      qrChild = bytes != null
          ? Image.memory(
              bytes,
              key: const ValueKey<String>('yuketang-qr-memory-image'),
              width: 200,
              height: 200,
              fit: BoxFit.contain,
              errorBuilder: (_, _, _) => _buildQrPainter(session.qrContent),
            )
          : _buildQrPainter(session.qrContent);
    } else if (qrImage.startsWith('https://') ||
        qrImage.startsWith('http://')) {
      qrChild = Image.network(
        qrImage,
        key: const ValueKey<String>('yuketang-qr-network-image'),
        width: 200,
        height: 200,
        fit: BoxFit.contain,
        errorBuilder: (_, _, _) => _buildQrPainter(session.qrContent),
      );
    } else {
      qrChild = _buildQrPainter(session.qrContent);
    }

    final expired = _poll?.isExpired == true;
    return Center(
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: theme.colorScheme.outlineVariant),
        ),
        child: SizedBox(
          width: 200,
          height: 200,
          child: Stack(
            alignment: Alignment.center,
            children: [
              qrChild,
              if (expired)
                Positioned.fill(
                  child: Container(
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.90),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          Icons.timer_off_outlined,
                          size: 30,
                          color: theme.colorScheme.error,
                        ),
                        const SizedBox(height: 8),
                        Text(
                          '二维码已过期',
                          style: theme.textTheme.titleSmall?.copyWith(
                            color: Colors.black87,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 10),
                        _foruiButton(
                          context,
                          variant: FButtonVariant.primary,
                          size: FButtonSizeVariant.sm,
                          onPress: _loadingSession
                              ? null
                              : () => unawaited(_startSession()),
                          prefix: const Icon(Icons.refresh_outlined, size: 15),
                          child: const Text('刷新二维码'),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  String _formatExpiry(DateTime dt) {
    final local = dt.toLocal();
    final hh = local.hour.toString().padLeft(2, '0');
    final mm = local.minute.toString().padLeft(2, '0');
    final ss = local.second.toString().padLeft(2, '0');
    return '$hh:$mm:$ss';
  }

  Widget _buildStatusLine(ThemeData theme) {
    final poll = _poll;
    if (poll != null && poll.isExpired) {
      return Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const ThudoStatusPill(
            key: ValueKey<String>('yuketang-qr-status-pill'),
            icon: Icons.timer_off_outlined,
            label: '二维码已过期，请刷新二维码',
            tone: ThudoStatusTone.warning,
            compact: true,
          ),
        ],
      );
    }
    if (poll != null && poll.isTotpRequired) {
      final msg = (poll.message ?? '').trim();
      return Column(
        children: [
          const ThudoStatusPill(
            key: ValueKey<String>('yuketang-qr-status-pill'),
            icon: Icons.verified_user_outlined,
            label: '需要二次验证（TOTP）',
            tone: ThudoStatusTone.warning,
            compact: true,
          ),
          if (msg.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              msg,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ],
      );
    }
    if (_polling) {
      final expiryText = _session?.expiresAt != null
          ? ' · 有效期至 ${_formatExpiry(_session!.expiresAt!)}'
          : '';
      return Row(
        mainAxisAlignment: MainAxisAlignment.center,
        mainAxisSize: MainAxisSize.min,
        children: [
          const SizedBox(
            width: 14,
            height: 14,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
          const SizedBox(width: 8),
          Flexible(
            child: Text(
              '等待微信 / 雨课堂扫码确认…$expiryText',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
        ],
      );
    }
    return const SizedBox.shrink();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final viewport = MediaQuery.sizeOf(context);
    final dialogWidth = (viewport.width - 48).clamp(320.0, 440.0);
    final session = _session;
    final needsRefreshPrimary =
        _poll?.isExpired == true || _error != null;

    return ThudoDialog(
      constraints: BoxConstraints(minWidth: 320, maxWidth: dialogWidth + 40),
      title: const Text('微信 / 雨课堂扫码登录'),
      body: SizedBox(
        width: dialogWidth,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                '请使用微信或雨课堂 App 扫描下方二维码，登录清华大学荷塘雨课堂（pro.yuketang.cn）。',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 16),
              if (_loadingSession && session == null)
                const SizedBox(
                  height: 228,
                  child: Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        CircularProgressIndicator(),
                        SizedBox(height: 12),
                        Text('正在获取登录二维码…'),
                      ],
                    ),
                  ),
                )
              else if (session != null) ...[
                _buildQrVisual(theme, session),
                const SizedBox(height: 12),
                _buildStatusLine(theme),
                if (session.qrContent.trim().isNotEmpty) ...[
                  const SizedBox(height: 12),
                  ThudoSurface(
                    tone: ThudoSurfaceTone.subtle,
                    radius: 10,
                    padding: const EdgeInsets.fromLTRB(10, 8, 8, 8),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            session.qrContent.trim(),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        _foruiButton(
                          context,
                          key: const ValueKey<String>(
                            'yuketang-qr-copy-link-button',
                          ),
                          variant: FButtonVariant.ghost,
                          size: FButtonSizeVariant.sm,
                          onPress: () async {
                            await Clipboard.setData(
                              ClipboardData(text: session.qrContent.trim()),
                            );
                            if (!context.mounted) return;
                            showThudoToast(context, '已复制扫码登录链接');
                          },
                          prefix: const Icon(Icons.copy_rounded, size: 14),
                          child: const Text('复制链接'),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
              if (_error != null) ...[
                const SizedBox(height: 12),
                ThudoSurface(
                  tone: ThudoSurfaceTone.subtle,
                  radius: 10,
                  leadingAccentColor: theme.colorScheme.error,
                  padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
                  child: Text(
                    _error!,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.error,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        _foruiButton(
          context,
          key: const ValueKey<String>('yuketang-qr-close-button'),
          variant: FButtonVariant.ghost,
          size: FButtonSizeVariant.sm,
          onPress: () => Navigator.of(context).pop(false),
          child: const Text('关闭'),
        ),
        if (_poll?.isTotpRequired == true && widget.onOpenWebView != null)
          _foruiButton(
            context,
            variant: FButtonVariant.secondary,
            size: FButtonSizeVariant.sm,
            onPress: () {
              Navigator.of(context).pop(false);
              widget.onOpenWebView?.call();
            },
            prefix: const Icon(Icons.open_in_browser_outlined, size: 15),
            child: const Text('浏览器验证'),
          ),
        if (widget.service != null)
          _foruiButton(
            context,
            key: const ValueKey<String>('yuketang-qr-refresh-button'),
            variant: needsRefreshPrimary
                ? FButtonVariant.primary
                : FButtonVariant.secondary,
            size: FButtonSizeVariant.sm,
            onPress: _loadingSession ? null : () => unawaited(_startSession()),
            prefix: const Icon(Icons.refresh_outlined, size: 15),
            child: const Text('刷新二维码'),
          ),
      ],
    );
  }
}

class _YuketangClientDataSource implements YuketangReadDataSource {
  const _YuketangClientDataSource(this._client);

  final extra_sdk.YuketangClient _client;

  @override
  Future<Map<String, dynamic>> userInfo() =>
      ThuKitFailure.guard(_client.userInfo);

  @override
  Future<List<Map<String, dynamic>>> courses() =>
      ThuKitFailure.guard(_client.courses);

  @override
  Future<Map<String, dynamic>> learnLogs({
    required BigInt classroomId,
    required int page,
    required int offset,
  }) => ThuKitFailure.guard(
    () => _client.learnLogs(
      classroomId: classroomId,
      page: page,
      offset: offset,
    ),
  );

  @override
  Future<Map<String, dynamic>> cardDetail({
    required BigInt classroomId,
    required BigInt cardId,
  }) => ThuKitFailure.guard(
    () => _client.cardDetail(classroomId: classroomId, cardId: cardId),
  );

  @override
  Future<Map<String, dynamic>> presentation(BigInt presentationId) =>
      ThuKitFailure.guard(() => _client.presentation(presentationId));

  @override
  Future<Map<String, dynamic>> replayInfo(BigInt lessonId) =>
      ThuKitFailure.guard(() => _client.replayInfo(lessonId));
}

class _YuketangSdkAdapter implements YuketangQrLoginService {
  _YuketangSdkAdapter(extra_sdk.YuketangClient client)
    : _client = client,
      _source = _YuketangClientDataSource(client);

  const _YuketangSdkAdapter.fromDataSource(YuketangReadDataSource source)
    : _client = null,
      _source = source;

  final extra_sdk.YuketangClient? _client;
  final YuketangReadDataSource _source;

  String get _now => DateTime.now().toUtc().toIso8601String();

  @override
  Future<extra_sdk.YuketangQrLoginSession> startQrLogin() {
    final client = _client;
    if (client == null) {
      throw StateError('QR login requires a live YuketangClient');
    }
    return ThuKitFailure.guard(client.startQrLogin);
  }

  @override
  Future<extra_sdk.YuketangQrLoginPoll> pollQrLogin({
    required String token,
    int timeoutSecs = 10,
  }) {
    final client = _client;
    if (client == null) {
      throw StateError('QR login requires a live YuketangClient');
    }
    return ThuKitFailure.guard(
      () => client.pollQrLogin(token: token, timeoutSecs: timeoutSecs),
    );
  }

  @override
  Future<extra_sdk.YuketangLoginStatus> checkLoginStatus() {
    final client = _client;
    if (client == null) {
      throw StateError('Login status check requires a live YuketangClient');
    }
    return ThuKitFailure.guard(client.checkLoginStatus);
  }

  Future<_YuketangUserInfoResult> loadYuketangUserInfo() async {
    final map = await _source.userInfo();
    return _YuketangUserInfoResult(
      user: _YuketangUserInfo(
        userId: _ykBigInt(map['user_id'] ?? map['userId'] ?? map['id']),
        name: (map['name'] ?? '').toString(),
        schoolNumber: _ykStrOrNull(map['school_number'] ?? map['schoolNumber']),
        schoolName: _ykStrOrNull(map['school_name'] ?? map['schoolName']),
        avatarUrl: _ykStrOrNull(map['avatar_url'] ?? map['avatarUrl'] ?? map['avatar']),
        email: _ykStrOrNull(map['email']),
      ),
      generatedAt: _now,
      source: 'live',
      status: 'ready',
    );
  }

  Future<_YuketangCoursesResult> loadYuketangCourses() async {
    final list = await _source.courses();
    final courses = list
        .map(
          (map) => _YuketangCourse(
            classroomId: _ykBigInt(map['classroom_id'] ?? map['classroomId']),
            courseId: _ykBigInt(map['course_id'] ?? map['courseId']),
            classroomName: (map['classroom_name'] ?? map['classroomName'] ?? '').toString(),
            courseName: (map['course_name'] ?? map['courseName'] ?? map['name'] ?? '').toString(),
            teacherName: _ykStrOrNull(map['teacher_name'] ?? map['teacherName']),
            term: _ykStrOrNull(map['term'] ?? map['term_name']),
            coverUrl: _ykStrOrNull(map['cover_url'] ?? map['coverUrl'] ?? map['cover']),
            universityId: map['university_id'] != null || map['universityId'] != null
                ? _ykBigInt(map['university_id'] ?? map['universityId'])
                : null,
          ),
        )
        .toList(growable: false);
    return _YuketangCoursesResult(
      courses: courses,
      generatedAt: _now,
      source: 'live',
      status: 'ready',
    );
  }

  Future<_YuketangActivitiesResult> loadYuketangActivities({
    required BigInt classroomId,
    required int page,
    required int offset,
  }) async {
    final map = await _source.learnLogs(
      classroomId: classroomId,
      page: page,
      offset: offset,
    );
    final rawItems = map['activities'] ?? map['results'] ?? map['list'] ?? const [];
    final activities = <_YuketangActivity>[];
    if (rawItems is List<dynamic>) {
      for (final item in rawItems.whereType<Map<String, dynamic>>()) {
        activities.add(
          _YuketangActivity(
            id: _ykBigInt(item['id'] ?? item['activity_id']),
            classroomId: _ykBigInt(
              item['classroom_id'] ?? item['classroomId'],
              classroomId,
            ),
            coursewareId: _ykStrOrNull(
              item['courseware_id'] ?? item['coursewareId'],
            ),
            kind: (item['kind'] ?? item['type_name'] ?? 'card').toString(),
            rawType: _ykIntOrNull(item['raw_type'] ?? item['type']) ?? 0,
            title: (item['title'] ?? '').toString(),
            createdAt: _ykStrOrNull(item['created_at'] ?? item['create_time']),
            deadline: _ykStrOrNull(item['deadline']),
            status: _ykStrOrNull(item['status']),
            problemCount: _ykIntOrNull(item['problem_count'] ?? item['problemCount']),
          ),
        );
      }
    }
    final hasMore = map['has_more'] == true || map['hasMore'] == true;
    final rawTotal = _ykBigInt(map['total']);
    final total = rawTotal > BigInt.zero
        ? rawTotal
        : (hasMore ? BigInt.zero : BigInt.from(activities.length));
    return _YuketangActivitiesResult(
      classroomId: classroomId,
      page: _ykIntOrNull(map['page']) ?? page,
      offset: _ykIntOrNull(map['offset']) ?? offset,
      total: total,
      hasMore: hasMore,
      activities: activities,
      generatedAt: _now,
      source: 'live',
      status: 'ready',
    );
  }

  Future<_YuketangCardDetailResult> loadYuketangCardDetail({
    required BigInt classroomId,
    required BigInt cardId,
  }) async {
    final map = await _source.cardDetail(
      classroomId: classroomId,
      cardId: cardId,
    );
    final slides = _parseYkSlides(map['slides']);
    return _YuketangCardDetailResult(
      card: _YuketangCardDetail(
        cardId: _ykBigInt(map['card_id'] ?? map['cardId'], cardId),
        classroomId: _ykBigInt(
          map['classroom_id'] ?? map['classroomId'],
          classroomId,
        ),
        title: (map['title'] ?? '').toString(),
        slideCount: _ykIntOrNull(map['slide_count'] ?? map['slideCount']) ??
            slides.length,
        slides: slides,
      ),
      generatedAt: _now,
      source: 'live',
      status: 'ready',
    );
  }

  Future<_YuketangPresentationDetailResult>
  loadYuketangPresentationDetail({required BigInt presentationId}) async {
    final map = await _source.presentation(presentationId);
    final slides = _parseYkSlides(map['slides']);
    return _YuketangPresentationDetailResult(
      presentation: _YuketangPresentationDetail(
        presentationId: _ykBigInt(
          map['presentation_id'] ?? map['presentationId'],
          presentationId,
        ),
        title: (map['title'] ?? '').toString(),
        slides: slides,
      ),
      generatedAt: _now,
      source: 'live',
      status: 'ready',
    );
  }

  Future<_YuketangPresentationDetailResult>
  loadYuketangLessonPresentationDetail({
    required BigInt lessonId,
    required BigInt presentationId,
  }) => loadYuketangPresentationDetail(presentationId: presentationId);

  Future<_YuketangReplayInfoResult> loadYuketangReplayInfo({
    required BigInt lessonId,
  }) async {
    final map = await _source.replayInfo(lessonId);
    return _YuketangReplayInfoResult(
      replay: _YuketangReplayInfo(
        lessonId: _ykBigInt(map['lesson_id'] ?? map['lessonId'], lessonId),
        title: (map['title'] ?? '').toString(),
        durationSeconds: map['duration_seconds'] != null ||
                map['durationSeconds'] != null
            ? _ykBigInt(map['duration_seconds'] ?? map['durationSeconds'])
            : null,
        videoUrl: _ykStrOrNull(map['video_url'] ?? map['videoUrl']),
        createdAt: _ykStrOrNull(map['created_at'] ?? map['createdAt']),
      ),
      generatedAt: _now,
      source: 'live',
      status: 'ready',
    );
  }

}


class _YuketangUserInfo {
  const _YuketangUserInfo({
    required this.userId,
    required this.name,
    this.schoolNumber,
    this.schoolName,
    this.avatarUrl,
    this.email,
  });

  final BigInt userId;
  final String name;
  final String? schoolNumber;
  final String? schoolName;
  final String? avatarUrl;
  final String? email;
}

class _YuketangUserInfoResult {
  const _YuketangUserInfoResult({
    required this.user,
    required this.generatedAt,
    required this.source,
    required this.status,
  });

  final _YuketangUserInfo user;
  final String generatedAt;
  final String source;
  final String status;
  String? get error => null;
}

class _YuketangCourse {
  const _YuketangCourse({
    required this.classroomId,
    required this.courseId,
    required this.classroomName,
    required this.courseName,
    this.teacherName,
    this.term,
    this.coverUrl,
    this.universityId,
  });

  final BigInt classroomId;
  final BigInt courseId;
  final String classroomName;
  final String courseName;
  final String? teacherName;
  final String? term;
  final String? coverUrl;
  final BigInt? universityId;
}

class _YuketangCoursesResult {
  const _YuketangCoursesResult({
    required this.courses,
    required this.generatedAt,
    required this.source,
    required this.status,
  });

  final List<_YuketangCourse> courses;
  final String generatedAt;
  final String source;
  final String status;
  String? get error => null;
}

class _YuketangActivity {
  const _YuketangActivity({
    required this.id,
    required this.classroomId,
    this.coursewareId,
    required this.kind,
    required this.rawType,
    required this.title,
    this.createdAt,
    this.deadline,
    this.status,
    this.problemCount,
  });

  final BigInt id;
  final BigInt classroomId;
  final String? coursewareId;
  final String kind;
  final int rawType;
  final String title;
  final String? createdAt;
  final String? deadline;
  final String? status;
  final int? problemCount;
}

class _YuketangActivitiesResult {
  const _YuketangActivitiesResult({
    required this.classroomId,
    required this.page,
    required this.offset,
    required this.total,
    required this.hasMore,
    required this.activities,
    required this.generatedAt,
    required this.source,
    required this.status,
  });

  final BigInt classroomId;
  final int page;
  final int offset;
  final BigInt total;
  final bool hasMore;
  final List<_YuketangActivity> activities;
  final String generatedAt;
  final String source;
  final String status;
  String? get error => null;
}

class _YuketangSlide {
  const _YuketangSlide({
    required this.index,
    this.coverUrl,
    this.thumbnailUrl,
    required this.hasProblem,
  });

  final int index;
  final String? coverUrl;
  final String? thumbnailUrl;
  final bool hasProblem;
}

class _YuketangCardDetail {
  const _YuketangCardDetail({
    required this.cardId,
    required this.classroomId,
    required this.title,
    required this.slideCount,
    required this.slides,
  });

  final BigInt cardId;
  final BigInt classroomId;
  final String title;
  final int slideCount;
  final List<_YuketangSlide> slides;
}

class _YuketangCardDetailResult {
  const _YuketangCardDetailResult({
    required this.card,
    required this.generatedAt,
    required this.source,
    required this.status,
  });

  final _YuketangCardDetail card;
  final String generatedAt;
  final String source;
  final String status;
  String? get error => null;
}

class _YuketangPresentationDetail {
  const _YuketangPresentationDetail({
    required this.presentationId,
    required this.title,
    required this.slides,
  });

  final BigInt presentationId;
  final String title;
  final List<_YuketangSlide> slides;
}

class _YuketangPresentationDetailResult {
  const _YuketangPresentationDetailResult({
    required this.presentation,
    required this.generatedAt,
    required this.source,
    required this.status,
  });

  final _YuketangPresentationDetail presentation;
  final String generatedAt;
  final String source;
  final String status;
  String? get error => null;
}

class _YuketangReplayInfo {
  const _YuketangReplayInfo({
    required this.lessonId,
    required this.title,
    this.durationSeconds,
    this.videoUrl,
    this.createdAt,
  });

  final BigInt lessonId;
  final String title;
  final BigInt? durationSeconds;
  final String? videoUrl;
  final String? createdAt;
}

class _YuketangReplayInfoResult {
  const _YuketangReplayInfoResult({
    required this.replay,
    required this.generatedAt,
    required this.source,
    required this.status,
  });

  final _YuketangReplayInfo replay;
  final String generatedAt;
  final String source;
  final String status;
  String? get error => null;
}
