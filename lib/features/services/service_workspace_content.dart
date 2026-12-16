part of '../../app.dart';

Widget _buildCampusWorkspace(
  WidgetRef ref,
  String serviceId, {
  ServiceItem? initialService,
  String? initialFeature,
  bool embedded = false,
}) {
  final catalogRepo = ref.read(serviceCatalogRepositoryProvider);
  final resolvedInitial =
      initialService ??
      (catalogRepo is _RetainingServiceCatalogRepository
          ? catalogRepo.findLoaded(serviceId)
          : null);
  return ServiceWorkspacePage(
    serviceId: serviceId,
    initialService: resolvedInitial,
    initialFeature: initialFeature,
    embedded: embedded,
    loadCatalog: () => ref.read(serviceCatalogRepositoryProvider).load(),
    connect: (service) => _connectWorkspace(ref, service),
    connectFeature: (service, feature) =>
        _connectWorkspace(ref, service, feature: feature),
    buildFeature: (context, service, feature, recover, changed) =>
        _WorkspaceRuntime(
          future: ref.read(campusRuntimeProvider.future),
          builder: (gateway) =>
              _workspaceFeature(context, gateway, service, feature, recover, () {
                unawaited(
                  _workspaceSessionChanged(
                    ref,
                    gateway,
                    service.id,
                    feature.key,
                    changed,
                  ),
                );
              }),
        ),
  );
}

Future<void> _openCampusWorkspace(
  WidgetRef ref,
  String serviceId, {
  ServiceItem? initialService,
  String? initialFeature,
}) async {
  final navigator = ThudoApp._navigatorKey.currentState;
  if (navigator == null) return;
  await navigator.push<void>(
    MaterialPageRoute<void>(
      settings: RouteSettings(
        name: '/services/$serviceId/${initialFeature ?? ''}',
      ),
      builder: (_) => _buildCampusWorkspace(
        ref,
        serviceId,
        initialService: initialService,
        initialFeature: initialFeature,
      ),
    ),
  );
}

Future<void> _workspaceSessionChanged(
  WidgetRef ref,
  CampusRuntimeGateway gateway,
  String serviceId,
  String? feature,
  VoidCallback changed,
) async {
  changed();
  CampusRuntimeStatus status;
  try {
    status = await gateway.status();
  } on Object {
    // Keep the reader's original failure visible when status is unavailable.
    return;
  }
  if (!ref.context.mounted || serviceId == 'usereg' || serviceId == 'tunet') {
    return;
  }
  if (const {'expired', 'anonymous', 'signed_out'}.contains(status.state)) {
    _rememberCampusDestination(ref, serviceId, feature, status.username);
    const ThudoApp()._returnToLogin(ref, status);
  } else if (status.state == 'requires_second_factor') {
    _rememberCampusDestination(ref, serviceId, feature, status.username);
    ref.read(campusAuthProvider.notifier).updateFromStatus(status);
  }
}

Future<void> _connectWorkspace(
  WidgetRef ref,
  ServiceItem service, {
  String? feature,
}) async {
  final context = ThudoApp._navigatorKey.currentContext;
  if (context == null) return;
  final gateway = await ref.read(campusRuntimeProvider.future);
  if (!context.mounted) return;
  if (service.id == 'tunet') {
    await const ThudoApp()._showTunetLoginDialog(context, ref);
    return;
  }
  if (service.id == 'usereg') {
    await const ThudoApp()._showUseregLoginDialog(context, ref);
    return;
  }
  final initial = await gateway.status();
  if (!context.mounted) return;
  if (initial.state != 'authenticated' &&
      initial.state != 'requires_second_factor') {
    _rememberCampusDestination(ref, service.id, feature, initial.username);
    const ThudoApp()._returnToLogin(ref, initial);
    return;
  }
  Object? connectionError;
  if (initial.state != 'requires_second_factor') {
    try {
      if (gateway is! CampusServiceSessionRuntimeGateway) {
        throw UnsupportedError('当前 runtime 没有服务会话能力');
      }
      await (gateway as CampusServiceSessionRuntimeGateway)
          .establishServiceSession(service: service.id);
    } on Object catch (error) {
      connectionError = error;
    }
  }
  final status = await gateway.status();
  if (!context.mounted) return;
  if (status.state == 'expired' && status.username != null) {
    _rememberCampusDestination(ref, service.id, feature, status.username);
    const ThudoApp()._returnToLogin(ref, status);
    return;
  }
  if (status.state == 'requires_second_factor' &&
      gateway is CampusRuntimeStatusSource) {
    _rememberCampusDestination(ref, service.id, feature, status.username);
    ref.read(campusAuthProvider.notifier).updateFromStatus(status);
    return; // The shared auth root owns this exact pending challenge.
  }
  if (status.state == 'requires_second_factor') {
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        settings: const RouteSettings(name: '/services/verification'),
        builder: (_) => _WorkspaceVerificationPage(
          gateway: gateway,
          initial: status,
          onLogout: () => ref.read(campusAuthProvider.notifier).logout(),
          onRestart: () => const ThudoApp()._returnToAuthenticationFlow(ref),
        ),
      ),
    );
  } else if (connectionError != null) {
    throw StateError(runtimeErrorMessage(connectionError));
  }
  ref.invalidate(serviceCatalogRepositoryProvider);
  final actual = await ref.read(serviceCatalogRepositoryProvider).load();
  final updated = actual.where((item) => item.id == service.id).firstOrNull;
  if (updated == null ||
      (updated.status != ServiceStatus.available &&
          updated.status != ServiceStatus.degraded)) {
    throw StateError('服务会话结果未确认');
  }
  // The shell overview is a separate cache-backed projection. Refresh it
  // after a confirmed handoff so the home surface can expose the newly
  // available service without making the workspace replay its reader.
  ref.invalidate(overviewProvider);
}

class _WorkspaceVerificationPage extends StatefulWidget {
  const _WorkspaceVerificationPage({
    required this.gateway,
    required this.initial,
    required this.onLogout,
    required this.onRestart,
  });
  final CampusRuntimeGateway gateway;
  final CampusRuntimeStatus initial;
  final Future<void> Function() onLogout;
  final VoidCallback onRestart;
  @override
  State<_WorkspaceVerificationPage> createState() =>
      _WorkspaceVerificationPageState();
}

class _WorkspaceVerificationPageState
    extends State<_WorkspaceVerificationPage> {
  late CampusRuntimeStatus _status = widget.initial;
  bool _busy = false;
  String? _error;

  Future<void> _operate(
    Future<CampusRuntimeStatus> Function() operation,
  ) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final status = await operation();
      if (!mounted) return;
      setState(() => _status = status);
      if (status.state == 'authenticated') Navigator.of(context).pop();
    } on Object catch (error) {
      if (mounted) setState(() => _error = runtimeErrorMessage(error));
      try {
        final status = await widget.gateway.status();
        if (mounted) setState(() => _status = status);
      } on Object {
        /* Keep the explicit error; never invent a success. */
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => ThudoPageScaffold(
    title: const Text('服务验证'),
    child:
        _status.state != 'requires_second_factor' &&
            _status.state != 'authenticated'
        ? Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.lock_clock_outlined, size: 48),
                  const SizedBox(height: 16),
                  Text(
                    _error ?? '本次验证已经结束，请重新登录后继续。',
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 20),
                  ThudoButton(
                    variant: FButtonVariant.primary,
                    size: FButtonSizeVariant.sm,
                    onPress: widget.onRestart,
                    child: const Text('返回登录'),
                  ),
                ],
              ),
            ),
          )
        : SecondFactorPage(
            state: CampusAuthState.fromStatus(
              _status,
            ).copyWith(isBusy: _busy, error: _error),
            onSendCode: (method) => _operate(
              () => widget.gateway.sendSecondFactorCode(method: method),
            ),
            onComplete: (method, code) => _operate(
              () => widget.gateway.completeSecondFactor(
                method: method,
                verificationCode: code,
              ),
            ),
            onRetry: () => unawaited(_operate(widget.gateway.status)),
            onLogout: () async {
              await widget.onLogout();
              if (context.mounted) {
                Navigator.of(context).popUntil((route) => route.isFirst);
              }
            },
          ),
  );
}

class _WorkspaceRuntime extends StatelessWidget {
  const _WorkspaceRuntime({required this.future, required this.builder});
  final Future<CampusRuntimeGateway> future;
  final Widget Function(CampusRuntimeGateway gateway) builder;
  @override
  Widget build(BuildContext context) => FutureBuilder<CampusRuntimeGateway>(
    future: future,
    builder: (context, snapshot) {
      if (snapshot.hasError) {
        return ServiceActionErrorView(
          message: runtimeErrorMessage(snapshot.error!),
          onRetry: () => Navigator.of(context).maybePop(),
        );
      }
      if (!snapshot.hasData) return const ServiceActionLoadingView();
      return builder(snapshot.requireData);
    },
  );
}

Widget _workspaceFeature(
  BuildContext context,
  CampusRuntimeGateway gateway,
  ServiceItem service,
  ServiceFeature feature,
  VoidCallback recover,
  VoidCallback changed,
) {
  final key = feature.key;
  void error(Object _) => changed();
  if (service.id == 'learn' && key == 'read_yuketang') {
    return YuketangReadPage(
      embedded: true,
      gateway: gateway is P3CampusRuntimeGateway
          ? gateway as P3CampusRuntimeGateway
          : null,
    );
  }
  if (service.id == 'learn' &&
      key == 'read_schedule' &&
      gateway is SemesterScheduleRuntimeGateway) {
    return _WorkspaceSchedule(gateway: gateway, recover: recover);
  }
  if (service.id == 'learn' &&
      key == 'read_term_calendar' &&
      gateway is LearnCalendarRuntimeGateway) {
    return LearnTermCalendarDialog(
      gateway: gateway as LearnCalendarRuntimeGateway,
      onSessionExpired: recover,
      onRequestError: error,
    );
  }
  if (service.id == 'learn' &&
      key == 'read_school_calendar' &&
      gateway is SchoolCalendarRuntimeGateway) {
    return SchoolCalendarPage(
      gateway: gateway as SchoolCalendarRuntimeGateway,
      onSessionExpired: recover,
      onRequestError: error,
    );
  }
  if (service.id == 'learn' && gateway is LearnAnnouncementsRuntimeGateway) {
    if (key == 'read_courses') {
      final swrCourses = gateway is SwrPolicyRuntimeGateway
          ? gateway as SwrPolicyRuntimeGateway
          : null;
      final announcementsGatewayFuture = Future.value(
        gateway as LearnAnnouncementsRuntimeGateway,
      );
      return ServiceActionDialog<LearnCourseList>(
        title: '我的课程',
        loadingView: const SingleChildScrollView(
          padding: EdgeInsets.all(16),
          child: ThudoSplitPaneSkeleton(),
        ),
        load: () async {
          final learn = gateway as LearnAnnouncementsRuntimeGateway;
          final payload = learn is LearnCourseListRuntimeGateway
              ? await (learn as LearnCourseListRuntimeGateway)
                    .loadLearnCourseList()
              : learnCourseListFromLegacy(await learn.loadLearnCourses());
          return validateLearnCourseList(payload);
        },
        peekCached: swrCourses == null
            ? null
            : () async {
                try {
                  return validateLearnCourseList(
                    await swrCourses.loadLearnCoursesWithPolicy(
                      RuntimeReadPolicy.cacheOnly,
                    ),
                  );
                } on Object {
                  return null;
                }
              },
        refresh: swrCourses == null
            ? null
            : () async => validateLearnCourseList(
                await swrCourses.loadLearnCoursesWithPolicy(
                  RuntimeReadPolicy.refresh,
                ),
              ),
        refreshPolicyKey: 'learn',
        shouldRefreshCached: (payload) => ServiceRefreshCoordinator.instance
            .shouldRevalidateCached(
              'learn',
              status: payload.status,
              generatedAt: payload.generatedAt,
            ),
        errorMessage: _serviceActionErrorMessage,
        onError: error,
        onSessionExpired: recover,
        contentBuilder: (_, payload) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _WorkspaceProvenanceNotice(
              source: payload.source,
              status: payload.status,
              prefix: '课程列表',
              generatedAt: payload.generatedAt,
              error: payload.error,
            ),
            Expanded(
              child: payload.courses.isEmpty
                  ? const ServiceActionEmptyView(
                      title: '当前学期没有课程',
                      message: '当前学期暂无课程',
                    )
                  : _WorkspaceCourses(
                      courses: payload.courses,
                      onOpen: (course) => _openLearnCourseDetailPage(
                        context: context,
                        course: course,
                        gateway: gateway,
                        onSessionExpired: recover,
                        onRequestError: error,
                        initialTab: LearnCourseDetailTab.announcements,
                      ),
                      onOpenFiles: gateway is LearnFilesRuntimeGateway
                          ? (course) => _openLearnCourseDetailPage(
                              context: context,
                              course: course,
                              gateway: gateway,
                              onSessionExpired: recover,
                              onRequestError: error,
                              initialTab: LearnCourseDetailTab.files,
                            )
                          : null,
                      onOpenHomework: gateway is LearnHomeworkRuntimeGateway
                          ? (course) => _openLearnCourseDetailPage(
                              context: context,
                              course: course,
                              gateway: gateway,
                              onSessionExpired: recover,
                              onRequestError: error,
                              initialTab: LearnCourseDetailTab.homework,
                            )
                          : null,
                      onOpenDiscussions:
                          gateway is LearnDiscussionsRuntimeGateway
                          ? (course) => _openLearnCourseDetailPage(
                              context: context,
                              course: course,
                              gateway: gateway,
                              onSessionExpired: recover,
                              onRequestError: error,
                              initialTab: LearnCourseDetailTab.discussions,
                            )
                          : null,
                      homeworkBuilder: gateway is LearnHomeworkRuntimeGateway
                          ? (course) => LearnCourseHomeworkDialog(
                              key: ValueKey(
                                'course_detail_${course.courseId}_homework',
                              ),
                              course: course,
                              gateway: gateway as LearnHomeworkRuntimeGateway,
                              onSessionExpired: recover,
                              onRequestError: error,
                              embedded: true,
                            )
                          : null,
                      announcementsBuilder: (course) =>
                          LearnAnnouncementsDialog(
                            key: ValueKey(
                              'course_detail_${course.courseId}_announcements',
                            ),
                            gatewayFuture: announcementsGatewayFuture,
                            initialCourseId: course.courseId,
                            onSessionExpired: recover,
                            onRequestError: error,
                            embedded: true,
                          ),
                      filesBuilder: gateway is LearnFilesRuntimeGateway
                          ? (course) => LearnCourseFilesDialog(
                              key: ValueKey(
                                'course_detail_${course.courseId}_files',
                              ),
                              course: course,
                              gateway: gateway as LearnFilesRuntimeGateway,
                              onSessionExpired: recover,
                              onRequestError: error,
                              embedded: true,
                            )
                          : null,
                      discussionsBuilder:
                          gateway is LearnDiscussionsRuntimeGateway
                          ? (course) => LearnCourseDiscussionsDialog(
                              key: ValueKey(
                                'course_detail_${course.courseId}_discussions',
                              ),
                              course: course,
                              gateway:
                                  gateway as LearnDiscussionsRuntimeGateway,
                              onSessionExpired: recover,
                              onRequestError: error,
                              embedded: true,
                            )
                          : null,
                    ),
            ),
          ],
        ),
      );
    }
    if (key == 'read_announcements') {
      return LearnAnnouncementsDialog(
        gatewayFuture: Future.value(
          gateway as LearnAnnouncementsRuntimeGateway,
        ),
        onSessionExpired: recover,
        onRequestError: error,
      );
    }
  }
  if (service.id == 'registrar' && gateway is RegistrarRuntimeGateway) {
    final capabilities = service.capabilities.toSet();
    final repository = RegistrarReadRepository(
      gateway: gateway as RegistrarRuntimeGateway,
    );
    return _WorkspaceRegistrarOverview(
      repository: repository,
      canReadGrades: capabilities.contains('read_grades'),
      canReadExams: capabilities.contains('read_exams'),
      recover: recover,
      changed: changed,
    );
  }
  if (service.id == 'info' && gateway is InfoNewsRuntimeGateway) {
    if (gateway is InfoNewsMutationRuntimeGateway) {
      return WorkspaceInfoNewsView(
        gatewayFuture: Future.value(gateway as InfoNewsRuntimeGateway),
        onSessionExpired: recover,
        onRequestError: error,
      );
    }
    return _InfoNewsDialog(
      gatewayFuture: Future.value(gateway as InfoNewsRuntimeGateway),
      onSessionExpired: recover,
      onRequestError: error,
    );
  }
  if (service.id == 'classroom' && gateway is ClassroomRuntimeGateway) {
    return WorkspaceClassroomView(
      runtimeFuture: Future.value(gateway as ClassroomRuntimeGateway),
      onSessionChanged: changed,
      onSessionExpired: recover,
    );
  }
  if (service.id == 'library' && gateway is CampusReadRuntimeGateway) {
    if (key == 'read_library_seats') {
      if (gateway is LibrarySeatActionsRuntimeGateway) {
        return WorkspaceLibrarySeatView(
          runtimeFuture: Future.value(gateway as CampusReadRuntimeGateway),
          onSessionChanged: changed,
          onSessionExpired: recover,
        );
      }
      return _LibrarySeatDialog(
        runtimeFuture: Future.value(gateway as CampusReadRuntimeGateway),
        onSessionChanged: changed,
        onSessionExpired: recover,
      );
    }
  }
  if (service.id == 'campus_card' && gateway is CampusReadRuntimeGateway) {
    final capabilities = service.capabilities.toSet();
    return _WorkspaceCampusCardOverview(
      gateway: gateway as CampusReadRuntimeGateway,
      canReadBalance: capabilities.contains('read_card_balance'),
      canReadTransactions: capabilities.contains('read_card_transactions'),
      recover: recover,
      changed: changed,
    );
  }
  if (service.id == 'electricity' && gateway is ElectricityRuntimeGateway) {
    final capabilities = service.capabilities.toSet();
    return _WorkspaceElectricityOverview(
      gateway: gateway as ElectricityRuntimeGateway,
      canReadRemainder: capabilities.contains('read_electricity_remainder'),
      canReadHistory: capabilities.contains('read_electricity_history'),
      recover: recover,
      changed: changed,
    );
  }
  if (gateway is NetworkRuntimeGateway) {
    final glanceGateway = gateway is HomepageGlanceRuntimeGateway
        ? gateway as HomepageGlanceRuntimeGateway
        : null;
    if (service.id == 'tunet') {
      final tunetView = _TunetStatusDialog(
        runtimeFuture: Future.value(gateway as NetworkRuntimeGateway),
        allowDisconnect: service.capabilities.contains('disconnect_network'),
        onChanged: changed,
        onSessionExpired: recover,
      );
      if (glanceGateway != null) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            WorkspaceNetworkGlanceCard(
              serviceId: 'tunet',
              glanceGateway: glanceGateway,
            ),
            const SizedBox(height: 12),
            Expanded(child: tunetView),
          ],
        );
      }
      return tunetView;
    }
    if (service.id == 'usereg') {
      final capabilities = service.capabilities.toSet();
      var initialUsername = '';
      try {
        final authState = ProviderScope.containerOf(
          context,
          listen: false,
        ).read(campusAuthProvider).value;
        initialUsername = authState?.username?.trim() ?? '';
      } on Object {
        // Tests without a ProviderScope fall back to empty initialUsername.
      }
      return _WorkspaceUseregOverview(
        gateway: gateway as NetworkRuntimeGateway,
        glanceGateway: glanceGateway,
        initialUsername: initialUsername,
        canManageDevices: capabilities.contains('manage_online_devices'),
        canReadBalance: capabilities.contains('read_network_balance'),
        canReadAccount: capabilities.contains('read_network_account'),
        recover: recover,
        changed: changed,
      );
    }
  }
  return const ServiceActionEmptyView(
    title: '此功能暂未开放',
    message: '当前没有可用的数据入口，请稍后再试。',
  );
}

class _WorkspaceAccentSurface extends StatelessWidget {
  const _WorkspaceAccentSurface({
    super.key,
    required this.child,
    required this.leadingAccentColor,
    this.padding = ThudoSpacing.card,
    this.onTap,
  });

  final Widget child;
  final Color leadingAccentColor;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return ThudoSurface(
      padding: EdgeInsets.zero,
      borderRadius: ThudoRadius.large,
      onTap: onTap,
      child: ClipRRect(
        borderRadius: ThudoRadius.large,
        child: Stack(
          children: [
            Padding(padding: padding, child: child),
            Positioned(
              left: 0,
              top: 0,
              bottom: 0,
              width: 3.5,
              child: ColoredBox(color: leadingAccentColor),
            ),
          ],
        ),
      ),
    );
  }
}

({String topLabel, String dayText})? _parseNewsDateBadge(String raw) {
  final trimmed = raw.trim();
  if (trimmed.isEmpty) return null;
  final full = RegExp(
    r'(?:20\d{2}[-/.年])?(\d{1,2})[-/.月](\d{1,2})',
  ).firstMatch(trimmed);
  if (full == null) return null;
  final month = int.tryParse(full.group(1) ?? '');
  final day = int.tryParse(full.group(2) ?? '');
  if (month == null || day == null || month < 1 || month > 12 || day < 1 || day > 31) {
    return null;
  }
  return (topLabel: '$month月', dayText: day.toString().padLeft(2, '0'));
}

class _WorkspaceFacts extends StatelessWidget {
  const _WorkspaceFacts({
    required this.headline,
    required this.caption,
    required this.facts,
    this.statusLabel,
    this.supportingLabel,
  });
  final String headline;
  final String caption;
  final Map<String, String?> facts;
  final String? statusLabel;
  final String? supportingLabel;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final tokens = ThudoThemeExtension.of(context);
    final hasStatus = statusLabel?.trim().isNotEmpty == true;
    final positive = hasStatus && _isPositiveStatus(statusLabel!);
    final accentColor = hasStatus
        ? (positive ? tokens.success : tokens.warning)
        : scheme.primary;
    return ListView(
      padding: const EdgeInsets.only(bottom: 12),
      children: [
        _WorkspaceAccentSurface(
          leadingAccentColor: accentColor,
          padding: const EdgeInsets.fromLTRB(18, 14, 16, 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Expanded(
                    child: Text(
                      caption,
                      style: theme.textTheme.labelLarge?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                  if (hasStatus) ...[
                    const SizedBox(width: 8),
                    ThudoStatusPill(
                      label: _displayWireStatus(statusLabel!.trim()),
                      tone: positive
                          ? ThudoStatusTone.success
                          : ThudoStatusTone.warning,
                      icon: positive
                          ? Icons.check_circle_outline
                          : Icons.info_outline,
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 6),
              SelectableText(
                headline,
                style: theme.textTheme.displaySmall?.copyWith(
                  color: scheme.onSurface,
                  fontWeight: FontWeight.w700,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
              if (supportingLabel?.trim().isNotEmpty == true) ...[
                const SizedBox(height: 6),
                Text(
                  supportingLabel!.trim(),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 16),
        ThudoCardGrid(
          minCardWidth: 240,
          maxColumns: 3,
          gap: 12,
          children: [
            for (final fact in facts.entries)
              _FactTile(label: fact.key, value: fact.value),
          ],
        ),
      ],
    );
  }
}

String _cardCalendarLabel(String value, {bool includeTime = false}) {
  final date = parseCampusLedgerTime(value);
  if (date == null) return value.trim();
  final day =
      '${date.year.toString().padLeft(4, '0')}.'
      '${date.month.toString().padLeft(2, '0')}.'
      '${date.day.toString().padLeft(2, '0')}';
  return includeTime
      ? '$day ${date.hour.toString().padLeft(2, '0')}:'
            '${date.minute.toString().padLeft(2, '0')}'
      : day;
}

class _WorkspaceCampusCardAccount extends StatelessWidget {
  const _WorkspaceCampusCardAccount({required this.result});

  final CampusCardAccountResult result;

  @override
  Widget build(BuildContext context) {
    final account = result.account;
    final generatedAt = result.generatedAt.trim();
    final cacheError = result.error?.trim();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _WorkspaceProvenanceNotice(
          source: result.source,
          status: result.status,
          prefix: '校园卡余额',
          generatedAt: generatedAt,
          error: result.status.trim() == 'stale' ? cacheError : null,
        ),
        Expanded(
          child: _WorkspaceFacts(
            headline: _formatCents(account.balanceCents),
            caption: '账户余额',
            statusLabel: account.cardStatus,
            supportingLabel: account.validUntil.trim().isEmpty
                ? null
                : '有效期至 ${_cardCalendarLabel(account.validUntil)}',
            facts: {
              '持卡人': account.displayName,
              '院系': account.departmentName,
              '日限额': _formatCents(account.dailyLimitCents),
              '单笔限额': _formatCents(account.oneTimeLimitCents),
              '开卡日期': _cardCalendarLabel(account.effectiveAt),
              '最近交易': _cardCalendarLabel(
                account.lastTransactionAt,
                includeTime: true,
              ),
            },
          ),
        ),
      ],
    );
  }
}

bool _isPositiveStatus(String value) {
  final normalized = value.trim().toLowerCase();
  return normalized.isNotEmpty &&
      (normalized.contains('正常') ||
          normalized.contains('有效') ||
          normalized.contains('已更新') ||
          normalized.contains('已确认') ||
          normalized.contains('在线') ||
          normalized.contains('success') ||
          normalized.contains('verified') ||
          normalized.contains('positive') ||
          normalized.contains('active'));
}

class _FactTile extends StatelessWidget {
  const _FactTile({required this.label, required this.value});

  final String label;
  final String? value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final text = value?.trim();
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: theme.textTheme.labelMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 5),
          Text(
            text == null || text.isEmpty ? '未提供' : text,
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.bodyLarge?.copyWith(
              fontWeight: FontWeight.w600,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }
}

enum LearnCourseDetailTab {
  announcements('公告', Icons.campaign_outlined),
  homework('作业', Icons.assignment_outlined),
  files('文件', Icons.folder_outlined),
  discussions('讨论', Icons.forum_outlined);

  const LearnCourseDetailTab(this.label, this.icon);
  final String label;
  final IconData icon;
}

Future<void> _openLearnCourseDetailPage({
  required BuildContext context,
  required LearnCourse course,
  required Object gateway,
  required VoidCallback onSessionExpired,
  required void Function(Object) onRequestError,
  LearnCourseDetailTab initialTab = LearnCourseDetailTab.announcements,
}) {
  final announcementsGatewayFuture = gateway is LearnAnnouncementsRuntimeGateway
      ? Future<LearnAnnouncementsRuntimeGateway>.value(gateway)
      : null;
  return showServicePage<void>(
    context: context,
    builder: (_) => LearnCourseDetailPage(
      course: course,
      initialTab: initialTab,
      announcementsBuilder: announcementsGatewayFuture != null
          ? (c) => LearnAnnouncementsDialog(
              key: ValueKey('course_detail_${c.courseId}_announcements'),
              gatewayFuture: announcementsGatewayFuture,
              initialCourseId: c.courseId,
              onSessionExpired: onSessionExpired,
              onRequestError: onRequestError,
              embedded: true,
            )
          : null,
      homeworkBuilder: gateway is LearnHomeworkRuntimeGateway
          ? (c) => LearnCourseHomeworkDialog(
              key: ValueKey('course_detail_${c.courseId}_homework'),
              course: c,
              gateway: gateway,
              onSessionExpired: onSessionExpired,
              onRequestError: onRequestError,
              embedded: true,
            )
          : null,
      filesBuilder: gateway is LearnFilesRuntimeGateway
          ? (c) => LearnCourseFilesDialog(
              key: ValueKey('course_detail_${c.courseId}_files'),
              course: c,
              gateway: gateway,
              onSessionExpired: onSessionExpired,
              onRequestError: onRequestError,
              embedded: true,
            )
          : null,
      discussionsBuilder: gateway is LearnDiscussionsRuntimeGateway
          ? (c) => LearnCourseDiscussionsDialog(
              key: ValueKey('course_detail_${c.courseId}_discussions'),
              course: c,
              gateway: gateway,
              onSessionExpired: onSessionExpired,
              onRequestError: onRequestError,
              embedded: true,
            )
          : null,
    ),
  );
}

class LearnCourseDetailPage extends StatefulWidget {
  const LearnCourseDetailPage({
    super.key,
    required this.course,
    this.initialTab = LearnCourseDetailTab.announcements,
    this.announcementsBuilder,
    this.homeworkBuilder,
    this.filesBuilder,
    this.discussionsBuilder,
  });

  final LearnCourse course;
  final LearnCourseDetailTab initialTab;
  final Widget Function(LearnCourse course)? announcementsBuilder;
  final Widget Function(LearnCourse course)? homeworkBuilder;
  final Widget Function(LearnCourse course)? filesBuilder;
  final Widget Function(LearnCourse course)? discussionsBuilder;

  @override
  State<LearnCourseDetailPage> createState() => _LearnCourseDetailPageState();
}

class _LearnCourseDetailPageState extends State<LearnCourseDetailPage> {
  late LearnCourseDetailTab _activeTab;
  final Set<LearnCourseDetailTab> _visitedTabs = <LearnCourseDetailTab>{};

  List<LearnCourseDetailTab> get _availableTabs => [
    if (widget.announcementsBuilder != null) LearnCourseDetailTab.announcements,
    if (widget.homeworkBuilder != null) LearnCourseDetailTab.homework,
    if (widget.filesBuilder != null) LearnCourseDetailTab.files,
    if (widget.discussionsBuilder != null) LearnCourseDetailTab.discussions,
  ];

  @override
  void initState() {
    super.initState();
    final tabs = _availableTabs;
    _activeTab = tabs.contains(widget.initialTab)
        ? widget.initialTab
        : (tabs.isNotEmpty ? tabs.first : LearnCourseDetailTab.announcements);
    _visitedTabs.add(_activeTab);
  }

  @override
  void didUpdateWidget(covariant LearnCourseDetailPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.course.courseId != widget.course.courseId) {
      _visitedTabs.clear();
    }
    final tabs = _availableTabs;
    if (tabs.isNotEmpty && !tabs.contains(_activeTab)) {
      _activeTab = tabs.first;
    }
    _visitedTabs.add(_activeTab);
  }

  Widget _buildTabContent(LearnCourseDetailTab tab) {
    return switch (tab) {
      LearnCourseDetailTab.announcements =>
        widget.announcementsBuilder?.call(widget.course) ??
            const SizedBox.shrink(),
      LearnCourseDetailTab.homework =>
        widget.homeworkBuilder?.call(widget.course) ?? const SizedBox.shrink(),
      LearnCourseDetailTab.files =>
        widget.filesBuilder?.call(widget.course) ?? const SizedBox.shrink(),
      LearnCourseDetailTab.discussions =>
        widget.discussionsBuilder?.call(widget.course) ??
            const SizedBox.shrink(),
    };
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final tokens = ThudoThemeExtension.of(context);
    final tabs = _availableTabs;
    final activeTab = tabs.contains(_activeTab)
        ? _activeTab
        : (tabs.isNotEmpty ? tabs.first : LearnCourseDetailTab.announcements);
    final instructor = widget.course.instructor?.trim() ?? '';
    final courseCode = widget.course.courseCode?.trim() ?? '';
    final semester = widget.course.semester?.trim() ?? '';
    final hasMeta =
        instructor.isNotEmpty || courseCode.isNotEmpty || semester.isNotEmpty;

    return ServiceFeatureFrame(
      title: Text(
        widget.course.title,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      content: Column(
        key: ValueKey('course-detail-page-${widget.course.courseId}'),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (hasMeta) ...[
            Wrap(
              spacing: 8,
              runSpacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                if (instructor.isNotEmpty)
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.person_outline,
                        size: 14,
                        color: scheme.onSurfaceVariant,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        instructor,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                if (courseCode.isNotEmpty)
                  ThudoStatusPill(
                    icon: Icons.tag_outlined,
                    label: courseCode,
                    tone: ThudoStatusTone.neutral,
                    compact: true,
                  ),
                if (semester.isNotEmpty)
                  ThudoStatusPill(
                    icon: Icons.calendar_today_outlined,
                    label: semester,
                    tone: ThudoStatusTone.neutral,
                    compact: true,
                  ),
              ],
            ),
            const SizedBox(height: 10),
          ],
          if (tabs.isNotEmpty) ...[
            Align(
              alignment: Alignment.centerLeft,
              child: Container(
                padding: const EdgeInsets.all(3),
                decoration: BoxDecoration(
                  color: tokens.surfaceSubtle,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: scheme.outlineVariant.withValues(alpha: 0.55),
                  ),
                ),
                child: ThudoEqualRow(
                  spacing: 4,
                  runSpacing: 4,
                  minItemWidth: 84,
                  children: [
                    for (final tab in tabs)
                      LearnCourseDetailTabChip(
                        key: ValueKey('course-detail-tab-${tab.name}'),
                        tab: tab,
                        selected: tab == activeTab,
                        onTap: () => setState(() {
                          _activeTab = tab;
                          _visitedTabs.add(tab);
                        }),
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 10),
            Container(
              height: 1,
              color: scheme.outlineVariant.withValues(alpha: 0.5),
            ),
          ],
          Expanded(
            child: tabs.isEmpty
                ? const Center(child: Text('暂无可用的课程内容'))
                : IndexedStack(
                    index: tabs.indexOf(activeTab).clamp(0, tabs.length - 1),
                    children: [
                      for (final tab in tabs)
                        TickerMode(
                          enabled: tab == activeTab,
                          child: ExcludeFocus(
                            excluding: tab != activeTab,
                            child: _visitedTabs.contains(tab)
                                ? _buildTabContent(tab)
                                : const SizedBox.shrink(),
                          ),
                        ),
                    ],
                  ),
          ),
        ],
      ),
    );
  }
}

String? _sharedCourseSemester(List<LearnCourse> courses) {
  final counts = <String, int>{};
  for (final course in courses) {
    final sem = course.semester?.trim() ?? '';
    if (sem.isNotEmpty) {
      counts[sem] = (counts[sem] ?? 0) + 1;
    }
  }
  if (counts.isEmpty) return null;
  String? best;
  var bestCount = -1;
  for (final entry in counts.entries) {
    if (entry.value > bestCount) {
      best = entry.key;
      bestCount = entry.value;
    }
  }
  return best;
}

Color _courseAccentColor(ColorScheme scheme, LearnCourse course) => [
  scheme.primary,
  scheme.secondary,
  scheme.tertiary,
][course.courseId.hashCode.abs() % 3];

class _WorkspaceCourses extends StatefulWidget {
  const _WorkspaceCourses({
    required this.courses,
    required this.onOpen,
    this.onOpenFiles,
    this.onOpenHomework,
    this.onOpenDiscussions,
    this.homeworkBuilder,
    this.announcementsBuilder,
    this.filesBuilder,
    this.discussionsBuilder,
  });
  final List<LearnCourse> courses;
  final void Function(LearnCourse)? onOpen;
  final void Function(LearnCourse)? onOpenFiles;
  final void Function(LearnCourse)? onOpenHomework;
  final void Function(LearnCourse)? onOpenDiscussions;
  final Widget Function(LearnCourse course)? homeworkBuilder;
  final Widget Function(LearnCourse course)? announcementsBuilder;
  final Widget Function(LearnCourse course)? filesBuilder;
  final Widget Function(LearnCourse course)? discussionsBuilder;

  @override
  State<_WorkspaceCourses> createState() => _WorkspaceCoursesState();
}

class _WorkspaceCoursesState extends State<_WorkspaceCourses> {
  static const _maxRetainedDetailPanes = 12;

  String _query = '';
  String? _selectedCourseId;
  LearnCourseDetailTab _activeTab = LearnCourseDetailTab.homework;
  final List<(String, LearnCourseDetailTab)> _visitedPanes =
      <(String, LearnCourseDetailTab)>[];

  List<LearnCourseDetailTab> get _availableTabs => [
    if (widget.homeworkBuilder != null) LearnCourseDetailTab.homework,
    if (widget.announcementsBuilder != null) LearnCourseDetailTab.announcements,
    if (widget.filesBuilder != null) LearnCourseDetailTab.files,
    if (widget.discussionsBuilder != null) LearnCourseDetailTab.discussions,
  ];

  void _touchPane(String courseId, LearnCourseDetailTab tab) {
    final pane = (courseId, tab);
    if (!_visitedPanes.contains(pane)) {
      _visitedPanes.add(pane);
      while (_visitedPanes.length > _maxRetainedDetailPanes) {
        _visitedPanes.removeAt(0);
      }
    }
  }

  @override
  void initState() {
    super.initState();
    if (widget.courses.isNotEmpty) {
      _selectedCourseId = widget.courses.first.courseId;
    }
    final tabs = _availableTabs;
    if (tabs.isNotEmpty && !tabs.contains(_activeTab)) {
      _activeTab = tabs.first;
    }
  }

  @override
  void didUpdateWidget(covariant _WorkspaceCourses oldWidget) {
    super.didUpdateWidget(oldWidget);
    final validCourseIds = <String>{
      for (final course in widget.courses) course.courseId,
    };
    final tabs = _availableTabs;
    _visitedPanes.removeWhere(
      (pane) => !validCourseIds.contains(pane.$1) || !tabs.contains(pane.$2),
    );
    if (widget.courses.isEmpty) {
      _selectedCourseId = null;
    } else if (_selectedCourseId == null ||
        !widget.courses.any((c) => c.courseId == _selectedCourseId)) {
      _selectedCourseId = widget.courses.first.courseId;
    }
    if (tabs.isNotEmpty && !tabs.contains(_activeTab)) {
      _activeTab = tabs.first;
    }
  }

  Widget _buildDetailContent(LearnCourse course, LearnCourseDetailTab tab) {
    return switch (tab) {
      LearnCourseDetailTab.homework =>
        widget.homeworkBuilder?.call(course) ?? const SizedBox.shrink(),
      LearnCourseDetailTab.announcements =>
        widget.announcementsBuilder?.call(course) ?? const SizedBox.shrink(),
      LearnCourseDetailTab.files =>
        widget.filesBuilder?.call(course) ?? const SizedBox.shrink(),
      LearnCourseDetailTab.discussions =>
        widget.discussionsBuilder?.call(course) ?? const SizedBox.shrink(),
    };
  }

  Widget _buildRetainedDetailStack(
    LearnCourse selectedCourse,
    LearnCourseDetailTab activeTab,
  ) {
    _touchPane(selectedCourse.courseId, activeTab);
    final coursesById = <String, LearnCourse>{
      for (final course in widget.courses) course.courseId: course,
    };
    final activePane = (selectedCourse.courseId, activeTab);
    final activeIndex = _visitedPanes.indexOf(activePane);
    return IndexedStack(
      index: activeIndex < 0 ? 0 : activeIndex,
      children: [
        for (final pane in _visitedPanes)
          TickerMode(
            key: ValueKey('course-pane-${pane.$1}-${pane.$2.name}'),
            enabled: pane == activePane,
            child: ExcludeFocus(
              excluding: pane != activePane,
              child: coursesById[pane.$1] != null
                  ? _buildDetailContent(coursesById[pane.$1]!, pane.$2)
                  : const SizedBox.shrink(),
            ),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final courses = widget.courses
        .where(
          (course) =>
              '${course.title} ${course.courseCode ?? ''} ${course.instructor ?? ''}'
                  .toLowerCase()
                  .contains(_query.toLowerCase()),
        )
        .toList();
    final sharedSemester = _sharedCourseSemester(widget.courses);

    return LayoutBuilder(
      builder: (context, constraints) {
        final tabs = _availableTabs;
        if (constraints.maxWidth >= 920 &&
            tabs.isNotEmpty &&
            widget.courses.isNotEmpty) {
          return _buildMasterDetail(
            context,
            courses: courses,
            sharedSemester: sharedSemester,
            tabs: tabs,
          );
        }
        return _buildNarrowGrid(
          context,
          courses: courses,
          sharedSemester: sharedSemester,
        );
      },
    );
  }

  Widget _buildMasterDetail(
    BuildContext context, {
    required List<LearnCourse> courses,
    required String? sharedSemester,
    required List<LearnCourseDetailTab> tabs,
  }) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final tokens = ThudoThemeExtension.of(context);

    final selectedCourse =
        widget.courses
            .where((c) => c.courseId == _selectedCourseId)
            .firstOrNull ??
        (courses.isNotEmpty ? courses.first : widget.courses.first);
    final activeTab = tabs.contains(_activeTab) ? _activeTab : tabs.first;
    final selectedAccent = _courseAccentColor(scheme, selectedCourse);
    final selectedCode = selectedCourse.courseCode?.trim() ?? '';
    final selectedInstructor = selectedCourse.instructor?.trim() ?? '';
    final selectedSemester =
        selectedCourse.semester?.trim().isNotEmpty == true
        ? selectedCourse.semester!.trim()
        : (sharedSemester ?? '');

    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          width: 320,
          child: Padding(
            padding: const EdgeInsets.only(right: 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                ThudoTextField(
                  key: const ValueKey('course-search'),
                  onChanged: (value) => setState(() => _query = value),
                  prefixIcon: const Icon(Icons.search, size: 18),
                  hint: '搜索课程、课程号或教师',
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    ThudoStatusPill(
                      label: '${courses.length}/${widget.courses.length} 门课程',
                      tone: ThudoStatusTone.primary,
                      compact: true,
                    ),
                    if (sharedSemester != null)
                      ThudoStatusPill(
                        icon: Icons.calendar_today_outlined,
                        label: sharedSemester,
                        tone: ThudoStatusTone.neutral,
                        compact: true,
                      ),
                  ],
                ),
                const SizedBox(height: 8),
                Expanded(
                  child: courses.isEmpty
                      ? const Center(child: Text('没有匹配的课程'))
                      : ListView.separated(
                          key: const PageStorageKey('course-master-list-scroll'),
                          padding: const EdgeInsets.only(bottom: 8),
                          itemCount: courses.length,
                          separatorBuilder: (_, _) => const SizedBox(height: 6),
                          itemBuilder: (context, index) {
                            final course = courses[index];
                            final selected =
                                course.courseId == selectedCourse.courseId;
                            return _MasterCourseListItem(
                              key: ValueKey('course-master-${course.courseId}'),
                              course: course,
                              selected: selected,
                              onTap: () => setState(
                                () => _selectedCourseId = course.courseId,
                              ),
                            );
                          },
                        ),
                ),
              ],
            ),
          ),
        ),
        Container(
          width: 1,
          color: scheme.outlineVariant.withValues(alpha: 0.65),
        ),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 2, 16, 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 4,
                          height: 20,
                          decoration: BoxDecoration(
                            color: selectedAccent,
                            borderRadius: BorderRadius.circular(2),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Tooltip(
                            message: selectedCourse.title,
                            child: Text(
                              selectedCourse.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.titleMedium?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        if (selectedInstructor.isNotEmpty)
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.person_outline,
                                size: 14,
                                color: scheme.onSurfaceVariant,
                              ),
                              const SizedBox(width: 4),
                              Text(
                                selectedInstructor,
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: scheme.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                        if (selectedCode.isNotEmpty)
                          ThudoStatusPill(
                            icon: Icons.tag_outlined,
                            label: selectedCode,
                            tone: ThudoStatusTone.neutral,
                            compact: true,
                          ),
                        if (selectedSemester.isNotEmpty)
                          ThudoStatusPill(
                            icon: Icons.calendar_today_outlined,
                            label: selectedSemester,
                            tone: ThudoStatusTone.primary,
                            compact: true,
                          ),
                      ],
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Container(
                    padding: const EdgeInsets.all(3),
                    decoration: BoxDecoration(
                      color: tokens.surfaceSubtle,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: scheme.outlineVariant.withValues(alpha: 0.55),
                      ),
                    ),
                    child: ThudoEqualRow(
                      spacing: 4,
                      runSpacing: 4,
                      minItemWidth: 84,
                      children: [
                        for (final tab in tabs)
                          LearnCourseDetailTabChip(
                            key: ValueKey(
                              'course-detail-tab-${tab.name}',
                            ),
                            tab: tab,
                            selected: tab == activeTab,
                            onTap: () =>
                                setState(() => _activeTab = tab),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
              Container(
                height: 1,
                color: scheme.outlineVariant.withValues(alpha: 0.5),
              ),
              Expanded(
                child: _buildRetainedDetailStack(selectedCourse, activeTab),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildNarrowGrid(
    BuildContext context, {
    required List<LearnCourse> courses,
    required String? sharedSemester,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: ThudoTextField(
                key: const ValueKey('course-search'),
                onChanged: (value) => setState(() => _query = value),
                prefixIcon: const Icon(Icons.search),
                hint: '搜索课程、课程号或教师',
              ),
            ),
            if (sharedSemester != null) ...[
              const SizedBox(width: 8),
              ThudoStatusPill(
                icon: Icons.calendar_today_outlined,
                label: sharedSemester,
                tone: ThudoStatusTone.neutral,
                compact: true,
              ),
            ],
            const SizedBox(width: 8),
            ThudoStatusPill(
              label: '${courses.length}/${widget.courses.length}',
              tone: ThudoStatusTone.primary,
            ),
          ],
        ),
        const SizedBox(height: 12),
        Expanded(
          child: courses.isEmpty
              ? const Center(child: Text('没有匹配的课程'))
              : SingleChildScrollView(
                  key: const PageStorageKey('course-grid-scroll'),
                  padding: const EdgeInsets.only(bottom: 8),
                  child: ThudoCardGrid(
                    minCardWidth: 320,
                    maxColumns: 3,
                    gap: 12,
                    equalHeights: true,
                    children: [
                      for (final course in courses)
                        _WorkspaceCourseCard(
                          key: ValueKey('course-card-${course.courseId}'),
                          course: course,
                          onOpen: widget.onOpen == null
                              ? null
                              : () => widget.onOpen!(course),
                          onFiles: widget.onOpenFiles == null
                              ? null
                              : () => widget.onOpenFiles!(course),
                          onHomework: widget.onOpenHomework == null
                              ? null
                              : () => widget.onOpenHomework!(course),
                          onDiscussions: widget.onOpenDiscussions == null
                              ? null
                              : () => widget.onOpenDiscussions!(course),
                        ),
                    ],
                  ),
                ),
        ),
      ],
    );
  }
}

class _MasterCourseListItem extends StatelessWidget {
  const _MasterCourseListItem({
    super.key,
    required this.course,
    required this.selected,
    required this.onTap,
  });

  final LearnCourse course;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final tokens = ThudoThemeExtension.of(context);
    final accent = _courseAccentColor(scheme, course);
    final instructor = course.instructor?.trim() ?? '';
    final courseCode = course.courseCode?.trim() ?? '';
    final meta = [
      if (instructor.isNotEmpty) instructor,
      if (courseCode.isNotEmpty) courseCode,
    ].join(' · ');

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: ThudoRadius.medium,
        child: AnimatedContainer(
          duration: ThudoMotion.durationOf(context, ThudoMotion.fast),
          curve: ThudoMotion.standard,
          decoration: BoxDecoration(
            color: selected
                ? scheme.primary.withValues(alpha: 0.11)
                : tokens.surfaceRaised,
            borderRadius: ThudoRadius.medium,
            border: Border.all(
              color: selected
                  ? scheme.primary.withValues(alpha: 0.45)
                  : scheme.outlineVariant.withValues(alpha: 0.55),
              width: selected ? 1.2 : 0.9,
            ),
          ),
          child: ClipRRect(
            borderRadius: ThudoRadius.medium,
            child: Stack(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(13, 10, 12, 10),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        course.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleSmall?.copyWith(
                          height: 1.28,
                          fontWeight: selected
                              ? FontWeight.w700
                              : FontWeight.w600,
                          color: selected ? scheme.primary : scheme.onSurface,
                        ),
                      ),
                      if (meta.isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Text(
                          meta,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: scheme.onSurfaceVariant,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                Positioned(
                  left: 0,
                  top: 0,
                  bottom: 0,
                  width: 3,
                  child: ColoredBox(color: accent),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class LearnCourseDetailTabChip extends StatelessWidget {
  const LearnCourseDetailTabChip({
    super.key,
    required this.tab,
    required this.selected,
    required this.onTap,
  });

  final LearnCourseDetailTab tab;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(7),
        child: AnimatedContainer(
          duration: ThudoMotion.durationOf(context, ThudoMotion.fast),
          curve: ThudoMotion.standard,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          decoration: BoxDecoration(
            color: selected ? scheme.surface : Colors.transparent,
            borderRadius: BorderRadius.circular(7),
            border: selected
                ? Border.all(
                    color: scheme.outlineVariant.withValues(alpha: 0.65),
                    width: 0.8,
                  )
                : null,
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            mainAxisSize: MainAxisSize.max,
            children: [
              Icon(
                tab.icon,
                size: 15,
                color: selected ? scheme.primary : scheme.onSurfaceVariant,
              ),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  tab.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelMedium?.copyWith(
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                    color: selected ? scheme.primary : scheme.onSurfaceVariant,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _WorkspaceCourseCard extends StatelessWidget {
  const _WorkspaceCourseCard({
    super.key,
    required this.course,
    this.onOpen,
    this.onFiles,
    this.onHomework,
    this.onDiscussions,
  });

  final LearnCourse course;
  final VoidCallback? onOpen, onFiles, onHomework, onDiscussions;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final accent = _courseAccentColor(scheme, course);
    final courseCode = course.courseCode?.trim() ?? '';
    return _WorkspaceAccentSurface(
      leadingAccentColor: accent,
      onTap: onOpen,
      padding: const EdgeInsets.fromLTRB(16, 14, 14, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Tooltip(
            message: course.title,
            child: Text(
              course.title,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.titleMedium,
            ),
          ),
          const SizedBox(height: 8),
          if (course.instructor?.trim().isNotEmpty == true)
            _CourseMetaLine(
              icon: Icons.person_outline,
              text: course.instructor!,
            ),
          if (courseCode.isNotEmpty) ...[
            const SizedBox(height: 6),
            Wrap(
              spacing: 6,
              runSpacing: 4,
              children: [
                ThudoStatusPill(
                  icon: Icons.tag_outlined,
                  label: courseCode,
                  tone: ThudoStatusTone.neutral,
                  compact: true,
                ),
              ],
            ),
          ],
          if (onOpen != null ||
              onFiles != null ||
              onHomework != null ||
              onDiscussions != null) ...[
            const SizedBox(height: 8),
            Row(
              children: [
                if (onOpen != null) _action('公告', '课程公告', onOpen!),
                if (onFiles != null) _action('资料', '课程资料', onFiles!),
                if (onHomework != null) _action('作业', '课程作业', onHomework!),
                if (onDiscussions != null)
                  _action('讨论', '课程讨论', onDiscussions!),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _action(String label, String description, VoidCallback onPressed) =>
      Expanded(
        child: Tooltip(
          message: description,
          child: ThudoButton(
            variant: FButtonVariant.ghost,
            size: FButtonSizeVariant.sm,
            onPress: onPressed,
            child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
          ),
        ),
      );
}

class _CourseMetaLine extends StatelessWidget {
  const _CourseMetaLine({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 5),
      child: Row(
        children: [
          Icon(
            icon,
            size: 14,
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
          const SizedBox(width: 7),
          Expanded(
            child: Text(
              text,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SectionState<T> {
  const _SectionState({
    this.phase = ServiceRequestPhase.loading,
    this.value,
    this.error,
    this.sessionExpired = false,
    this.refreshing = false,
    this.refreshError,
  });

  final ServiceRequestPhase phase;
  final T? value;
  final String? error;
  final bool sessionExpired;
  final bool refreshing;
  final String? refreshError;

  bool get isLoading => phase == ServiceRequestPhase.loading;
  bool get hasValue => phase == ServiceRequestPhase.ready && value != null;
  bool get hasDisplayable =>
      phase == ServiceRequestPhase.ready || phase == ServiceRequestPhase.empty;
  bool get canForegroundRefresh => hasDisplayable && refreshError == null;

  _SectionState<T> copyWith({
    ServiceRequestPhase? phase,
    T? value,
    String? error,
    bool clearError = false,
    bool? sessionExpired,
    bool? refreshing,
    String? refreshError,
    bool clearRefreshError = false,
  }) => _SectionState<T>(
    phase: phase ?? this.phase,
    value: value ?? this.value,
    error: clearError ? null : (error ?? this.error),
    sessionExpired: sessionExpired ?? this.sessionExpired,
    refreshing: refreshing ?? this.refreshing,
    refreshError: clearRefreshError
        ? null
        : (refreshError ?? this.refreshError),
  );
}

bool _isWorkspaceSessionError(Object error, String message) =>
    isServiceSessionProblem(message) ||
    isServiceSessionProblem(error.toString()) ||
    error.toString().contains('登录会话已') ||
    error.toString().contains('账号上下文');

class _CampusCardAccountDisplay {
  const _CampusCardAccountDisplay({
    required this.account,
    this.source,
    this.status,
    this.generatedAt,
    this.error,
  });

  final CampusCardAccount account;
  final String? source;
  final String? status;
  final String? generatedAt;
  final String? error;
}

class _WorkspaceElectricityOverview extends StatefulWidget {
  const _WorkspaceElectricityOverview({
    required this.gateway,
    required this.canReadRemainder,
    required this.canReadHistory,
    required this.recover,
    required this.changed,
  });

  final ElectricityRuntimeGateway gateway;
  final bool canReadRemainder;
  final bool canReadHistory;
  final VoidCallback recover;
  final VoidCallback changed;

  @override
  State<_WorkspaceElectricityOverview> createState() =>
      _WorkspaceElectricityOverviewState();
}

class _WorkspaceElectricityOverviewState
    extends State<_WorkspaceElectricityOverview> {
  final _readScope = RuntimeReadScope(
    priority: RuntimeOperationPriority.foreground,
  );
  _SectionState<_ElectricityRemainderDisplay> _remainder =
      const _SectionState();
  _SectionState<_ElectricityHistoryDisplay> _history = const _SectionState();
  int _remainderGen = 0;
  int _historyGen = 0;
  bool _remainderInFlight = false;
  bool _historyInFlight = false;
  int? _lastRefreshRevision;

  bool get _anyInFlight => _remainderInFlight || _historyInFlight;
  bool get _anyRefreshing =>
      (widget.canReadRemainder && _remainder.refreshing) ||
      (widget.canReadHistory && _history.refreshing);
  bool get _hasAnyDisplayable =>
      (widget.canReadRemainder && _remainder.hasDisplayable) ||
      (widget.canReadHistory && _history.hasDisplayable);
  bool get _allLoading =>
      (!widget.canReadRemainder || _remainder.isLoading) &&
      (!widget.canReadHistory || _history.isLoading);
  bool get _allSessionExpired {
    final active = <_SectionState<dynamic>>[
      if (widget.canReadRemainder) _remainder,
      if (widget.canReadHistory) _history,
    ];
    return active.isNotEmpty &&
        active.every(
          (state) =>
              state.phase == ServiceRequestPhase.error && state.sessionExpired,
        );
  }

  @override
  void initState() {
    super.initState();
    Future<void>.microtask(_initialLoad);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final revision = ServicePageScope.readRefreshOf(context);
    final previous = _lastRefreshRevision;
    _lastRefreshRevision = revision;
    if (previous != null && previous != revision && !_anyInFlight) {
      final refreshRem =
          widget.canReadRemainder && _remainder.canForegroundRefresh;
      final refreshHist =
          widget.canReadHistory && _history.canForegroundRefresh;
      if (refreshRem || refreshHist) {
        Future<void>.microtask(
          () => _refreshAll(
            includeRemainder: refreshRem,
            includeHistory: refreshHist,
            forceRefresh: false,
          ),
        );
      }
    }
  }

  @override
  void dispose() {
    _readScope.dispose();
    super.dispose();
  }

  _ElectricityRemainderDisplay _toRemainderDisplay(
    ElectricityRemainderResult result,
  ) => _ElectricityRemainderDisplay(
    remainder: ElectricityRemainder(
      remainder: result.remainder,
      updateTime: result.updateTime,
    ),
    source: result.source,
    status: result.status,
    generatedAt: result.generatedAt,
    error: result.error,
  );

  _ElectricityHistoryDisplay _toHistoryDisplay(
    ElectricityPaymentHistoryResult result,
  ) => _ElectricityHistoryDisplay(
    history: ElectricityPaymentHistory(
      records: result.records,
      empty: result.empty,
    ),
    source: result.source,
    status: result.status,
    generatedAt: result.generatedAt,
    error: result.error,
  );

  Future<void> _initialLoad() async {
    if (!mounted) return;
    final swr = widget.gateway is SwrPolicyRuntimeGateway
        ? widget.gateway as SwrPolicyRuntimeGateway
        : null;
    var remainderNeedsLive = true;
    var historyNeedsLive = true;
    var remainderCached = false;
    var historyCached = false;
    if (swr != null) {
      final results = await Future.wait<Object?>([
        if (widget.canReadRemainder)
          () async {
            try {
              return _toRemainderDisplay(
                validateElectricityRemainderResult(
                  await swr.loadElectricityRemainderWithPolicy(
                    RuntimeReadPolicy.cacheOnly,
                  ),
                ),
              );
            } on Object {
              return null;
            }
          }()
        else
          Future.value(null),
        if (widget.canReadHistory &&
            widget.gateway is ElectricityPaymentHistoryResultRuntimeGateway)
          () async {
            try {
              return _toHistoryDisplay(
                validateElectricityPaymentHistoryResult(
                  await swr.loadElectricityHistoryWithPolicy(
                    RuntimeReadPolicy.cacheOnly,
                  ),
                ),
              );
            } on Object {
              return null;
            }
          }()
        else
          Future.value(null),
      ]);
      if (!mounted) return;
      final cachedRem = results[0] as _ElectricityRemainderDisplay?;
      final cachedHist = results[1] as _ElectricityHistoryDisplay?;
      if (cachedRem != null || cachedHist != null) {
        setState(() {
          if (cachedRem != null) {
            remainderCached = true;
            remainderNeedsLive = ServiceRefreshCoordinator.instance
                .shouldRevalidateCached(
                  'electricity',
                  status: cachedRem.status,
                  generatedAt: cachedRem.generatedAt,
                );
            _remainder = _SectionState(
              phase: ServiceRequestPhase.ready,
              value: cachedRem,
            );
          }
          if (cachedHist != null) {
            historyCached = true;
            historyNeedsLive = ServiceRefreshCoordinator.instance
                .shouldRevalidateCached(
                  'electricity_history',
                  status: cachedHist.status,
                  generatedAt: cachedHist.generatedAt,
                );
            _history = _SectionState(
              phase: ServiceRequestPhase.ready,
              value: cachedHist,
            );
          }
        });
      }
    }
    await Future.wait<void>([
      if (widget.canReadRemainder && remainderNeedsLive)
        _loadRemainder(forceRefresh: remainderCached),
      if (widget.canReadHistory && historyNeedsLive)
        _loadHistory(forceRefresh: historyCached),
    ]);
  }

  Future<void> _refreshAll({
    bool includeRemainder = true,
    bool includeHistory = true,
    bool forceRefresh = true,
  }) async {
    if (forceRefresh) {
      if (includeRemainder) {
        ServiceRefreshCoordinator.instance.clearBackoff('electricity');
      }
      if (includeHistory) {
        ServiceRefreshCoordinator.instance.clearBackoff('electricity_history');
      }
    }
    await Future.wait<void>([
      if (widget.canReadRemainder && includeRemainder)
        _loadRemainder(forceRefresh: forceRefresh),
      if (widget.canReadHistory && includeHistory)
        _loadHistory(forceRefresh: forceRefresh),
    ]);
  }

  Future<void> _loadRemainder({bool forceRefresh = false}) async {
    if (!mounted || _remainderInFlight || !widget.canReadRemainder) return;
    _remainderInFlight = true;
    final generation = ++_remainderGen;
    final previous = _remainder;
    final retain = previous.hasDisplayable;
    setState(() {
      _remainder = retain
          ? previous.copyWith(refreshing: true, clearRefreshError: true)
          : const _SectionState(phase: ServiceRequestPhase.loading);
    });
    try {
      final value = await _readScope.run(() async {
        final swr = widget.gateway is SwrPolicyRuntimeGateway
            ? widget.gateway as SwrPolicyRuntimeGateway
            : null;
        if (forceRefresh && swr != null) {
          return _toRemainderDisplay(
            validateElectricityRemainderResult(
              await swr.loadElectricityRemainderWithPolicy(
                RuntimeReadPolicy.refresh,
              ),
            ),
          );
        }
        final sourceAware =
            widget.gateway is ElectricityRemainderResultRuntimeGateway
            ? widget.gateway as ElectricityRemainderResultRuntimeGateway
            : null;
        if (sourceAware != null) {
          return _toRemainderDisplay(
            validateElectricityRemainderResult(
              await sourceAware.loadElectricityRemainderResult(),
            ),
          );
        }
        return _ElectricityRemainderDisplay(
          remainder: await widget.gateway.loadElectricityRemainder(),
        );
      });
      if (!mounted || generation != _remainderGen) return;
      setState(() {
        _remainder = _SectionState(
          phase: ServiceRequestPhase.ready,
          value: value,
        );
      });
    } on Object catch (error) {
      if (!mounted || generation != _remainderGen) return;
      widget.changed();
      final raw = _serviceActionErrorMessage(error);
      final message = raw.trim().isEmpty ? '数据暂时无法确认，请重试' : raw;
      final sessionProblem = _isWorkspaceSessionError(error, message);
      setState(() {
        if (retain && !sessionProblem) {
          _remainder = previous.copyWith(
            refreshing: false,
            refreshError: '更新未完成，以下为上次读取的结果。$message',
          );
        } else {
          _remainder = _SectionState(
            phase: ServiceRequestPhase.error,
            error: message,
            sessionExpired: sessionProblem,
          );
        }
      });
    } finally {
      _remainderInFlight = false;
      if (mounted && generation == _remainderGen && _remainder.refreshing) {
        setState(() => _remainder = _remainder.copyWith(refreshing: false));
      }
    }
  }

  Future<void> _loadHistory({bool forceRefresh = false}) async {
    if (!mounted || _historyInFlight || !widget.canReadHistory) return;
    _historyInFlight = true;
    final generation = ++_historyGen;
    final previous = _history;
    final retain = previous.hasDisplayable;
    setState(() {
      _history = retain
          ? previous.copyWith(refreshing: true, clearRefreshError: true)
          : const _SectionState(phase: ServiceRequestPhase.loading);
    });
    try {
      final value = await _readScope.run(() async {
        final sourceAware =
            widget.gateway is ElectricityPaymentHistoryResultRuntimeGateway
            ? widget.gateway as ElectricityPaymentHistoryResultRuntimeGateway
            : null;
        final swr = widget.gateway is SwrPolicyRuntimeGateway
            ? widget.gateway as SwrPolicyRuntimeGateway
            : null;
        if (forceRefresh && sourceAware != null && swr != null) {
          return _toHistoryDisplay(
            validateElectricityPaymentHistoryResult(
              await swr.loadElectricityHistoryWithPolicy(
                RuntimeReadPolicy.refresh,
              ),
            ),
          );
        }
        if (sourceAware != null) {
          return _toHistoryDisplay(
            validateElectricityPaymentHistoryResult(
              await sourceAware.loadElectricityPaymentHistoryResult(),
            ),
          );
        }
        return _ElectricityHistoryDisplay(
          history: await widget.gateway.loadElectricityPaymentHistory(),
        );
      });
      if (!mounted || generation != _historyGen) return;
      setState(() {
        _history = _SectionState(
          phase: ServiceRequestPhase.ready,
          value: value,
        );
      });
    } on Object catch (error) {
      if (!mounted || generation != _historyGen) return;
      widget.changed();
      final raw = _serviceActionErrorMessage(error);
      final message = raw.trim().isEmpty ? '数据暂时无法确认，请重试' : raw;
      final sessionProblem = _isWorkspaceSessionError(error, message);
      setState(() {
        if (retain && !sessionProblem) {
          _history = previous.copyWith(
            refreshing: false,
            refreshError: '更新未完成，以下为上次读取的结果。$message',
          );
        } else {
          _history = _SectionState(
            phase: ServiceRequestPhase.error,
            error: message,
            sessionExpired: sessionProblem,
          );
        }
      });
    } finally {
      _historyInFlight = false;
      if (mounted && generation == _historyGen && _history.refreshing) {
        setState(() => _history = _history.copyWith(refreshing: false));
      }
    }
  }

  Widget _buildBody(BuildContext context) {
    if (_allLoading) {
      return const SingleChildScrollView(
        padding: EdgeInsets.only(bottom: 16),
        child: ThudoGaugeWorkspaceSkeleton(listCount: 3),
      );
    }
    if (_allSessionExpired) {
      final message =
          _remainder.error ?? _history.error ?? '电费服务会话已过期，请重新登录';
      return ServiceActionErrorView(
        message: message,
        sessionExpired: true,
        onRetry: _refreshAll,
        onLogin: () => recoverServiceSession(context, widget.recover),
      );
    }
    return RefreshIndicator(
      onRefresh: _refreshAll,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.only(bottom: 16),
        children: [
          if (widget.canReadRemainder) ...[
            if (_remainder.refreshError case final msg?)
              _WorkspaceRefreshErrorBanner(
                message: msg,
                busy: _remainderInFlight,
                onRetry: () => _loadRemainder(forceRefresh: true),
                onDismiss: () => setState(
                  () => _remainder = _remainder.copyWith(
                    clearRefreshError: true,
                  ),
                ),
              ),
            if (_remainder.isLoading)
              const ThudoGaugeWorkspaceSkeleton(listCount: 0)
            else if (_remainder.phase == ServiceRequestPhase.error)
              _WorkspaceSectionErrorCard(
                message: _remainder.error ?? '电费余额读取失败',
                sessionExpired: _remainder.sessionExpired,
                onRetry: () => _loadRemainder(forceRefresh: true),
                onLogin: () => recoverServiceSession(context, widget.recover),
              )
            else if (_remainder.value case final data?) ...[
              if (data.source != null && data.status != null)
                _WorkspaceProvenanceNotice(
                  source: data.source!,
                  status: data.status!,
                  prefix: '电费余额',
                  generatedAt: data.generatedAt,
                  error: data.error,
                ),
              _WorkspaceHeroCard(
                caption: '剩余电费',
                headline: formatYuanAmount(data.remainder.remainder),
                statusLabel: data.remainder.updateTime.trim().isEmpty
                    ? null
                    : '已更新',
                supportingLabel: data.remainder.updateTime.trim().isEmpty
                    ? null
                    : '数据时间 ${data.remainder.updateTime.trim()}',
              ),
            ],
            if (widget.canReadHistory) const SizedBox(height: 12),
          ],
          if (widget.canReadHistory) ...[
            _WorkspaceSectionHeader(
              icon: Icons.history_outlined,
              title: '缴费记录',
              trailing: _history.value != null
                  ? Text(
                      '${_history.value!.history.records.length} 条记录',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    )
                  : null,
            ),
            const SizedBox(height: 8),
            if (_history.refreshError case final msg?)
              _WorkspaceRefreshErrorBanner(
                message: msg,
                busy: _historyInFlight,
                onRetry: () => _loadHistory(forceRefresh: true),
                onDismiss: () => setState(
                  () => _history = _history.copyWith(clearRefreshError: true),
                ),
              ),
            if (_history.isLoading)
              const ThudoListSkeleton(itemCount: 3, dense: true)
            else if (_history.phase == ServiceRequestPhase.error)
              _WorkspaceSectionErrorCard(
                message: _history.error ?? '缴费记录读取失败',
                sessionExpired: _history.sessionExpired,
                onRetry: () => _loadHistory(forceRefresh: true),
                onLogin: () => recoverServiceSession(context, widget.recover),
              )
            else if (_history.value case final data?) ...[
              if (data.source != null && data.status != null)
                _WorkspaceProvenanceNotice(
                  source: data.source!,
                  status: data.status!,
                  prefix: '电费缴费记录',
                  generatedAt: data.generatedAt,
                  error: data.error,
                ),
              ..._buildElectricityHistoryWidgets(context, data.history),
            ],
          ],
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ServiceFeatureFrame(
      title: const Text('宿舍电费'),
      content: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ThudoFixedProgressSlot(
            active: _anyRefreshing && _hasAnyDisplayable,
            height: 2,
          ),
          Expanded(child: _buildBody(context)),
        ],
      ),
      actions: [
        ThudoButton(
          variant: FButtonVariant.secondary,
          size: FButtonSizeVariant.sm,
          onPress: () => openAuthenticatedWebView(
            context,
            title: '宿舍购电与家园网管理',
            url: CampusWebViewRegistry.dormElectricityPurchaseUrl,
            subtitle: '安全免登录页（购电 / 家园网密码）',
            onClosed: _refreshAll,
          ),
          prefix: const Icon(Icons.bolt_outlined, size: 16),
          child: const Text('购电/管理'),
        ),
        ThudoButton(
          variant: FButtonVariant.outline,
          size: FButtonSizeVariant.sm,
          onPress: () async {
            final repairUrl = await CampusWebViewRegistry.resolveHighRiskUrl(
              CampusWebViewRegistry.flowLogisticsRepair,
              fallbackUrl: CampusWebViewRegistry.logisticsRepairDirectUrl,
            );
            if (!context.mounted) return;
            await openAuthenticatedWebView(
              context,
              title: '网上报修',
              url: repairUrl,
              subtitle: '后勤 93001 · 免登录直达',
            );
          },
          prefix: const Icon(Icons.build_outlined, size: 16),
          child: const Text('报修'),
        ),
        if (_hasAnyDisplayable)
          ThudoButton(
            variant: FButtonVariant.ghost,
            size: FButtonSizeVariant.sm,
            onPress: _anyInFlight ? null : _refreshAll,
            prefix: _anyRefreshing
                ? const ThudoActivityIndicator(size: 16, label: '正在更新')
                : const Icon(Icons.refresh, size: 16),
            child: Text(_anyRefreshing ? '正在更新' : '刷新'),
          ),
        ServiceCloseButton(enabled: !_allLoading),
      ],
    );
  }
}

class _WorkspaceCampusCardOverview extends StatefulWidget {
  const _WorkspaceCampusCardOverview({
    required this.gateway,
    required this.canReadBalance,
    required this.canReadTransactions,
    required this.recover,
    required this.changed,
  });

  final CampusReadRuntimeGateway gateway;
  final bool canReadBalance;
  final bool canReadTransactions;
  final VoidCallback recover;
  final VoidCallback changed;

  @override
  State<_WorkspaceCampusCardOverview> createState() =>
      _WorkspaceCampusCardOverviewState();
}

class _WorkspaceCampusCardOverviewState
    extends State<_WorkspaceCampusCardOverview> {
  final _readScope = RuntimeReadScope(
    priority: RuntimeOperationPriority.foreground,
  );
  _SectionState<_CampusCardAccountDisplay> _balance = const _SectionState();
  _SectionState<_CampusCardTransactionsDisplay> _transactions =
      const _SectionState();
  final TextEditingController _merchantSearchController =
      TextEditingController();
  late DateTime _end = _campusToday();
  late DateTime _start = _end.subtract(const Duration(days: 6));
  String? _rangeError;
  String _merchantQuery = '';
  String _txTypeFilter = 'all';
  int _balanceGen = 0;
  int _txGen = 0;
  bool _balanceInFlight = false;
  bool _txInFlight = false;
  int? _lastRefreshRevision;

  static DateTime _campusToday() => DateUtils.dateOnly(
    DateTime.now().toUtc().add(const Duration(hours: 8)),
  );

  bool get _anyInFlight => _balanceInFlight || _txInFlight;
  bool get _anyRefreshing =>
      (widget.canReadBalance && _balance.refreshing) ||
      (widget.canReadTransactions && _transactions.refreshing);
  bool get _hasAnyDisplayable =>
      (widget.canReadBalance && _balance.hasDisplayable) ||
      (widget.canReadTransactions && _transactions.hasDisplayable);
  bool get _allLoading =>
      (!widget.canReadBalance || _balance.isLoading) &&
      (!widget.canReadTransactions || _transactions.isLoading);
  bool get _balanceSessionExpiredOnly =>
      widget.canReadBalance &&
      _balance.phase == ServiceRequestPhase.error &&
      _balance.sessionExpired &&
      (!widget.canReadTransactions ||
          !_transactions.hasDisplayable &&
              (_transactions.isLoading || _transactions.sessionExpired));
  bool get _allSessionExpired {
    if (_balanceSessionExpiredOnly) return true;
    final active = <_SectionState<dynamic>>[
      if (widget.canReadBalance) _balance,
      if (widget.canReadTransactions) _transactions,
    ];
    return active.isNotEmpty &&
        active.every(
          (state) =>
              state.phase == ServiceRequestPhase.error && state.sessionExpired,
        );
  }

  @override
  void initState() {
    super.initState();
    Future<void>.microtask(_initialLoad);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final revision = ServicePageScope.readRefreshOf(context);
    final previous = _lastRefreshRevision;
    _lastRefreshRevision = revision;
    if (previous != null && previous != revision && !_anyInFlight) {
      final refreshBal = widget.canReadBalance && _balance.canForegroundRefresh;
      final refreshTx =
          widget.canReadTransactions && _transactions.canForegroundRefresh;
      if (refreshBal || refreshTx) {
        Future<void>.microtask(
          () => _refreshAll(
            includeBalance: refreshBal,
            includeTransactions: refreshTx,
            forceRefresh: false,
          ),
        );
      }
    }
  }

  @override
  void dispose() {
    _merchantSearchController.dispose();
    _readScope.dispose();
    super.dispose();
  }

  _CampusCardAccountDisplay _toAccountDisplay(
    CampusCardAccountResult result,
  ) => _CampusCardAccountDisplay(
    account: result.account,
    source: result.source,
    status: result.status,
    generatedAt: result.generatedAt,
    error: result.error,
  );

  _CampusCardTransactionsDisplay _toTransactionsDisplay(
    CampusCardTransactionsResult result,
  ) => _CampusCardTransactionsDisplay(
    report: CampusCardTransactionReport(transactions: result.transactions),
    source: result.source,
    status: result.status,
    generatedAt: result.generatedAt,
    error: result.error,
  );

  Future<void> _initialLoad() async {
    if (!mounted) return;
    final swr = widget.gateway is SwrPolicyRuntimeGateway
        ? widget.gateway as SwrPolicyRuntimeGateway
        : null;
    final startDate = _dateText(_start);
    final endDate = _dateText(_end);
    var balanceNeedsLive = true;
    var txNeedsLive = true;
    var balanceCached = false;
    var txCached = false;
    if (swr != null) {
      final results = await Future.wait<Object?>([
        if (widget.canReadBalance &&
            widget.gateway is CampusCardAccountResultRuntimeGateway)
          () async {
            try {
              return _toAccountDisplay(
                validateCampusCardAccountResult(
                  await swr.loadCampusCardAccountWithPolicy(
                    RuntimeReadPolicy.cacheOnly,
                  ),
                ),
              );
            } on Object {
              return null;
            }
          }()
        else
          Future.value(null),
        if (widget.canReadTransactions &&
            widget.gateway is CampusCardTransactionsResultRuntimeGateway)
          () async {
            try {
              return _toTransactionsDisplay(
                validateCampusCardTransactionsResult(
                  await swr.loadCampusCardTransactionsWithPolicy(
                    startDate: startDate,
                    endDate: endDate,
                    policy: RuntimeReadPolicy.cacheOnly,
                  ),
                  startDate: startDate,
                  endDate: endDate,
                ),
              );
            } on Object {
              return null;
            }
          }()
        else
          Future.value(null),
      ]);
      if (!mounted) return;
      final cachedBal = results[0] as _CampusCardAccountDisplay?;
      final cachedTx = results[1] as _CampusCardTransactionsDisplay?;
      if (cachedBal != null || cachedTx != null) {
        setState(() {
          if (cachedBal != null) {
            balanceCached = true;
            balanceNeedsLive = ServiceRefreshCoordinator.instance
                .shouldRevalidateCached(
                  'campus_card',
                  status: cachedBal.status,
                  generatedAt: cachedBal.generatedAt,
                );
            _balance = _SectionState(
              phase: ServiceRequestPhase.ready,
              value: cachedBal,
            );
          }
          if (cachedTx != null) {
            txCached = true;
            txNeedsLive = ServiceRefreshCoordinator.instance
                .shouldRevalidateCached(
                  'campus_card_transactions',
                  status: cachedTx.status,
                  generatedAt: cachedTx.generatedAt,
                );
            _transactions = _SectionState(
              phase: ServiceRequestPhase.ready,
              value: cachedTx,
            );
          }
        });
      }
    }

    await Future.wait<void>([
      if (widget.canReadBalance && balanceNeedsLive)
        _loadBalance(forceRefresh: balanceCached),
      if (widget.canReadTransactions && txNeedsLive)
        _loadTransactions(forceRefresh: txCached),
    ]);
  }

  Future<void> _refreshAll({
    bool includeBalance = true,
    bool includeTransactions = true,
    bool forceRefresh = true,
  }) async {
    if (forceRefresh) {
      if (includeBalance) {
        ServiceRefreshCoordinator.instance.clearBackoff('campus_card');
      }
      if (includeTransactions) {
        ServiceRefreshCoordinator.instance.clearBackoff(
          'campus_card_transactions',
        );
      }
    }
    if (widget.canReadBalance && includeBalance) {
      await _loadBalance(forceRefresh: forceRefresh);
      if (!mounted) return;
      if (_balance.phase == ServiceRequestPhase.error &&
          _balance.sessionExpired) {
        return;
      }
    }
    if (widget.canReadTransactions && includeTransactions) {
      await _loadTransactions(forceRefresh: forceRefresh);
    }
  }

  Future<void> _loadBalance({bool forceRefresh = false}) async {
    if (!mounted || _balanceInFlight || !widget.canReadBalance) return;
    _balanceInFlight = true;
    final generation = ++_balanceGen;
    final previous = _balance;
    final retain = previous.hasDisplayable;
    setState(() {
      _balance = retain
          ? previous.copyWith(refreshing: true, clearRefreshError: true)
          : const _SectionState(phase: ServiceRequestPhase.loading);
    });
    try {
      final value = await _readScope.run(() async {
        final sourceAware =
            widget.gateway is CampusCardAccountResultRuntimeGateway
            ? widget.gateway as CampusCardAccountResultRuntimeGateway
            : null;
        final swr = widget.gateway is SwrPolicyRuntimeGateway
            ? widget.gateway as SwrPolicyRuntimeGateway
            : null;
        if (sourceAware != null) {
          if (forceRefresh && swr != null) {
            return _toAccountDisplay(
              validateCampusCardAccountResult(
                await readCampusCardWithVerification(
                  context,
                  widget.gateway,
                  () => swr.loadCampusCardAccountWithPolicy(
                    RuntimeReadPolicy.refresh,
                  ),
                ),
              ),
            );
          }
          return _toAccountDisplay(
            validateCampusCardAccountResult(
              await readCampusCardWithVerification(
                context,
                widget.gateway,
                sourceAware.loadCampusCardAccountResult,
              ),
            ),
          );
        }
        final account = await readCampusCardWithVerification(
          context,
          widget.gateway,
          widget.gateway.loadCampusCardAccount,
        );
        return _CampusCardAccountDisplay(account: account);
      });
      if (!mounted || generation != _balanceGen) return;
      setState(() {
        _balance = _SectionState(
          phase: ServiceRequestPhase.ready,
          value: value,
        );
      });
    } on Object catch (error) {
      if (!mounted || generation != _balanceGen) return;
      widget.changed();
      final raw = _serviceActionErrorMessage(error);
      final message = raw.trim().isEmpty ? '数据暂时无法确认，请重试' : raw;
      final sessionProblem = _isWorkspaceSessionError(error, message);
      setState(() {
        if (retain && !sessionProblem) {
          _balance = previous.copyWith(
            refreshing: false,
            refreshError: '更新未完成，以下为上次读取的结果。$message',
          );
        } else {
          _balance = _SectionState(
            phase: ServiceRequestPhase.error,
            error: message,
            sessionExpired: sessionProblem,
          );
        }
      });
    } finally {
      _balanceInFlight = false;
      if (mounted && generation == _balanceGen && _balance.refreshing) {
        setState(() => _balance = _balance.copyWith(refreshing: false));
      }
    }
  }

  Future<void> _loadTransactions({
    bool forceRefresh = false,
    bool resetExisting = false,
  }) async {
    if (!mounted || !widget.canReadTransactions) return;
    final generation = ++_txGen;
    _txInFlight = true;
    final previous = _transactions;
    final retain = !resetExisting && previous.hasDisplayable;
    final startDate = _dateText(_start);
    final endDate = _dateText(_end);
    setState(() {
      _transactions = retain
          ? previous.copyWith(refreshing: true, clearRefreshError: true)
          : const _SectionState(phase: ServiceRequestPhase.loading);
    });
    try {
      final value = await _readScope.run(() async {
        final sourceAware =
            widget.gateway is CampusCardTransactionsResultRuntimeGateway
            ? widget.gateway as CampusCardTransactionsResultRuntimeGateway
            : null;
        final swr = widget.gateway is SwrPolicyRuntimeGateway
            ? widget.gateway as SwrPolicyRuntimeGateway
            : null;
        if (sourceAware != null) {
          if (forceRefresh && swr != null) {
            return _toTransactionsDisplay(
              validateCampusCardTransactionsResult(
                await readCampusCardWithVerification(
                  context,
                  widget.gateway,
                  () => swr.loadCampusCardTransactionsWithPolicy(
                    startDate: startDate,
                    endDate: endDate,
                    policy: RuntimeReadPolicy.refresh,
                  ),
                ),
                startDate: startDate,
                endDate: endDate,
              ),
            );
          }
          return _toTransactionsDisplay(
            validateCampusCardTransactionsResult(
              await readCampusCardWithVerification(
                context,
                widget.gateway,
                () => sourceAware.loadCampusCardTransactionsResult(
                  startDate: startDate,
                  endDate: endDate,
                ),
              ),
              startDate: startDate,
              endDate: endDate,
            ),
          );
        }
        final report = await readCampusCardWithVerification(
          context,
          widget.gateway,
          () => widget.gateway.loadCampusCardTransactions(
            startDate: startDate,
            endDate: endDate,
          ),
        );
        return _CampusCardTransactionsDisplay(report: report);
      });
      if (!mounted || generation != _txGen) return;
      setState(() {
        _transactions = _SectionState(
          phase: ServiceRequestPhase.ready,
          value: value,
        );
      });
    } on Object catch (error) {
      if (!mounted || generation != _txGen) return;
      widget.changed();
      final raw = _serviceActionErrorMessage(error);
      final message = raw.trim().isEmpty ? '数据暂时无法确认，请重试' : raw;
      final sessionProblem = _isWorkspaceSessionError(error, message);
      setState(() {
        if (retain && !sessionProblem) {
          _transactions = previous.copyWith(
            refreshing: false,
            refreshError: '更新未完成，以下为上次读取的结果。$message',
          );
        } else {
          _transactions = _SectionState(
            phase: ServiceRequestPhase.error,
            error: message,
            sessionExpired: sessionProblem,
          );
        }
      });
    } finally {
      if (generation == _txGen) {
        _txInFlight = false;
        if (mounted && _transactions.refreshing) {
          setState(
            () => _transactions = _transactions.copyWith(refreshing: false),
          );
        }
      }
    }
  }

  Future<void> _reloadTransactionsForRange() async {
    final startDate = _dateText(_start);
    final endDate = _dateText(_end);
    final swr = widget.gateway is SwrPolicyRuntimeGateway
        ? widget.gateway as SwrPolicyRuntimeGateway
        : null;
    var hadCache = false;
    if (swr != null &&
        widget.gateway is CampusCardTransactionsResultRuntimeGateway) {
      final peekGen = ++_txGen;
      try {
        final cached = _toTransactionsDisplay(
          validateCampusCardTransactionsResult(
            await swr.loadCampusCardTransactionsWithPolicy(
              startDate: startDate,
              endDate: endDate,
              policy: RuntimeReadPolicy.cacheOnly,
            ),
            startDate: startDate,
            endDate: endDate,
          ),
        );
        if (!mounted || peekGen != _txGen) return;
        hadCache = true;
        setState(() {
          _transactions = _SectionState(
            phase: ServiceRequestPhase.ready,
            value: cached,
          );
        });
        if (!ServiceRefreshCoordinator.instance.shouldRevalidateCached(
          'campus_card_transactions',
          status: cached.status,
          generatedAt: cached.generatedAt,
        )) {
          return;
        }
      } on Object {
        // Cache miss for the newly chosen range; proceed with live read.
      }
    }
    await _loadTransactions(forceRefresh: hadCache, resetExisting: false);
  }

  Future<void> _chooseRange() async {
    final today = _campusToday();
    final earliest = DateTime(today.year - 2, 1, 1);
    final initialStart = _start.isBefore(earliest)
        ? earliest
        : _start.isAfter(today)
        ? today
        : _start;
    final initialEnd = _end.isAfter(today)
        ? today
        : _end.isBefore(initialStart)
        ? initialStart
        : _end;
    final range = await showDateRangePicker(
      context: context,
      firstDate: earliest,
      lastDate: today,
      initialDateRange: DateTimeRange(start: initialStart, end: initialEnd),
      helpText: '选择交易日期（单次最多 31 天）',
    );
    if (!mounted || range == null) return;
    if (range.end.difference(range.start).inDays > 30) {
      setState(() => _rangeError = '单次最多 31 天，请缩小日期范围。');
      return;
    }
    setState(() {
      _start = DateUtils.dateOnly(range.start);
      _end = DateUtils.dateOnly(range.end);
      _rangeError = null;
    });
    unawaited(_reloadTransactionsForRange());
  }

  void _selectPresetDays(int days) {
    final today = _campusToday();
    final nextStart = today.subtract(Duration(days: days - 1));
    if (_start == nextStart && _end == today && _rangeError == null) return;
    setState(() {
      _end = today;
      _start = nextStart;
      _rangeError = null;
    });
    unawaited(_reloadTransactionsForRange());
  }

  Widget _buildBalanceSection(BuildContext context) {
    if (_balance.isLoading) {
      return const ThudoGaugeWorkspaceSkeleton(listCount: 0);
    }
    if (_balance.phase == ServiceRequestPhase.error) {
      return _WorkspaceSectionErrorCard(
        message: _balance.error ?? '校园卡余额读取失败',
        sessionExpired: _balance.sessionExpired,
        onRetry: () => _loadBalance(forceRefresh: true),
        onLogin: () => recoverServiceSession(context, widget.recover),
      );
    }
    final data = _balance.value;
    if (data == null) return const SizedBox.shrink();
    final account = data.account;
    final generatedAt = data.generatedAt?.trim();
    final cacheError = data.error?.trim();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (data.source != null && data.status != null)
          _WorkspaceProvenanceNotice(
            source: data.source!,
            status: data.status!,
            prefix: '校园卡余额',
            generatedAt: generatedAt,
            error: data.status!.trim() == 'stale' ? cacheError : null,
          ),
        if (_balance.refreshError case final msg?)
          _WorkspaceRefreshErrorBanner(
            message: msg,
            busy: _balanceInFlight,
            onRetry: () => _loadBalance(forceRefresh: true),
            onDismiss: () => setState(
              () => _balance = _balance.copyWith(clearRefreshError: true),
            ),
          ),
        _WorkspaceHeroCard(
          caption: '账户余额',
          headline: _formatCents(account.balanceCents),
          statusLabel: account.cardStatus,
          supportingLabel: account.validUntil.trim().isEmpty
              ? null
              : '有效期至 ${_cardCalendarLabel(account.validUntil)}',
          footer: ThudoCardGrid(
            minCardWidth: 140,
            maxColumns: 4,
            gap: 8,
            children: [
              _CompactFactItem(label: '持卡人', value: account.displayName),
              _CompactFactItem(label: '院系', value: account.departmentName),
              _CompactFactItem(
                label: '日限额',
                value: _formatCents(account.dailyLimitCents),
              ),
              _CompactFactItem(
                label: '单笔限额',
                value: _formatCents(account.oneTimeLimitCents),
              ),
              _CompactFactItem(
                label: '开卡日期',
                value: _cardCalendarLabel(account.effectiveAt),
              ),
              _CompactFactItem(
                label: '最近交易',
                value: _cardCalendarLabel(
                  account.lastTransactionAt,
                  includeTime: true,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  List<Widget> _buildFilteredCampusCardTransactionWidgets(
    BuildContext context,
    CampusCardTransactionReport report,
  ) {
    final query = _merchantQuery.trim().toLowerCase();
    final filtered = report.transactions.where((item) {
      final amount = BigInt.tryParse(item.amountCents.toString()) ?? BigInt.zero;
      if (_txTypeFilter == 'expense' && !amount.isNegative) return false;
      if (_txTypeFilter == 'income' && amount.isNegative) return false;
      if (query.isEmpty) return true;
      final merchant = (item.merchantName ?? '').toLowerCase();
      final txName = item.transactionName.toLowerCase();
      final address = item.merchantAddress.toLowerCase();
      final summary = item.summary.toLowerCase();
      return merchant.contains(query) ||
          txName.contains(query) ||
          address.contains(query) ||
          summary.contains(query);
    }).toList(growable: false);

    var expenseTotal = BigInt.zero;
    var incomeTotal = BigInt.zero;
    for (final item in filtered) {
      final amount = BigInt.tryParse(item.amountCents.toString()) ?? BigInt.zero;
      if (amount.isNegative) {
        expenseTotal += -amount;
      } else {
        incomeTotal += amount;
      }
    }
    final netTotal = incomeTotal - expenseTotal;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final tokens = ThudoThemeExtension.of(context);

    final summaryBar = Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: ThudoSurface(
        key: const ValueKey('card-income-expense-summary'),
        tone: ThudoSurfaceTone.subtle,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        child: Wrap(
          spacing: 16,
          runSpacing: 6,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(
              expenseTotal > BigInt.zero
                  ? '消费 -${_formatCents(expenseTotal)}'
                  : '消费 ${_formatCents(BigInt.zero)}',
              style: theme.textTheme.bodySmall?.copyWith(
                color: expenseTotal > BigInt.zero
                    ? scheme.error
                    : scheme.onSurfaceVariant,
                fontWeight: FontWeight.w600,
              ),
            ),
            Text(
              incomeTotal > BigInt.zero
                  ? '充值 +${_formatCents(incomeTotal)}'
                  : '充值 ${_formatCents(BigInt.zero)}',
              style: theme.textTheme.bodySmall?.copyWith(
                color: incomeTotal > BigInt.zero
                    ? tokens.success
                    : scheme.onSurfaceVariant,
                fontWeight: FontWeight.w600,
              ),
            ),
            Text(
              netTotal < BigInt.zero
                  ? '净支出 -${_formatCents(-netTotal)}'
                  : netTotal > BigInt.zero
                  ? '本期结余 +${_formatCents(netTotal)}'
                  : '本期收支平衡 ${_formatCents(BigInt.zero)}',
              style: theme.textTheme.bodySmall?.copyWith(
                color: netTotal < BigInt.zero
                    ? scheme.error
                    : netTotal > BigInt.zero
                    ? tokens.success
                    : scheme.onSurfaceVariant,
                fontWeight: FontWeight.w600,
              ),
            ),
            Text(
              '共 ${filtered.length} 笔',
              style: theme.textTheme.bodySmall?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );

    if (filtered.isEmpty && report.transactions.isNotEmpty) {
      return [
        summaryBar,
        const _WorkspaceSectionEmptyBanner(
          icon: Icons.search_off_outlined,
          title: '没有匹配的交易记录',
          subtitle: '请调整商户关键词或收支筛选条件',
        ),
      ];
    }

    return [
      summaryBar,
      ..._buildCampusCardTransactionWidgets(
        context,
        CampusCardTransactionReport(transactions: filtered),
      ),
    ];
  }

  Widget _buildBody(BuildContext context) {
    if (_allLoading) {
      return const SingleChildScrollView(
        padding: EdgeInsets.only(bottom: 16),
        child: ThudoGaugeWorkspaceSkeleton(listCount: 3),
      );
    }
    if (_allSessionExpired) {
      final message =
          _balance.error ?? _transactions.error ?? '校园卡服务会话未建立，请先完成校园卡认证';
      return ServiceActionErrorView(
        message: message,
        sessionExpired: true,
        onRetry: _refreshAll,
        onLogin: () => recoverServiceSession(context, widget.recover),
      );
    }
    final startDate = _dateText(_start);
    final endDate = _dateText(_end);
    final today = _campusToday();
    final is7Days = _end == today && _end.difference(_start).inDays == 6;
    final is30Days = _end == today && _end.difference(_start).inDays == 29;
    return RefreshIndicator(
      onRefresh: _refreshAll,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.only(bottom: 16),
        children: [
          if (widget.canReadBalance) ...[
            _buildBalanceSection(context),
            if (widget.canReadTransactions) const SizedBox(height: 12),
          ],
          if (widget.canReadTransactions) ...[
            const _WorkspaceSectionHeader(
              icon: Icons.receipt_long_outlined,
              title: '交易明细',
            ),
            const SizedBox(height: 8),
            LayoutBuilder(
              builder: (context, constraints) {
                final searchField = ThudoTextField(
                  key: const ValueKey('card-merchant-search'),
                  controller: _merchantSearchController,
                  hint: '搜索商户、地点或摘要…',
                  prefixIcon: const Icon(Icons.search_rounded, size: 18),
                  onChanged: (value) => setState(() => _merchantQuery = value),
                );
                final dateRangeButton = ThudoButton(
                  key: const ValueKey('card-date-range'),
                  variant: FButtonVariant.outline,
                  size: FButtonSizeVariant.sm,
                  mainAxisSize: MainAxisSize.min,
                  onPress: _chooseRange,
                  prefix: const Icon(Icons.date_range, size: 16),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.center,
                    child: Text('$startDate 至 $endDate', maxLines: 1),
                  ),
                );
                final filterWrap = Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    ThudoFilterPill(
                      key: const ValueKey('card-filter-all'),
                      label: '全部',
                      selected: _txTypeFilter == 'all',
                      expand: false,
                      onPressed: () => setState(() => _txTypeFilter = 'all'),
                    ),
                    ThudoFilterPill(
                      key: const ValueKey('card-filter-expense'),
                      label: '消费',
                      selected: _txTypeFilter == 'expense',
                      expand: false,
                      onPressed: () =>
                          setState(() => _txTypeFilter = 'expense'),
                    ),
                    ThudoFilterPill(
                      key: const ValueKey('card-filter-income'),
                      label: '充值',
                      selected: _txTypeFilter == 'income',
                      expand: false,
                      onPressed: () => setState(() => _txTypeFilter = 'income'),
                    ),
                    ThudoFilterPill(
                      label: '最近7天',
                      selected: is7Days,
                      expand: false,
                      onPressed: () => _selectPresetDays(7),
                    ),
                    ThudoFilterPill(
                      label: '最近30天',
                      selected: is30Days,
                      expand: false,
                      onPressed: () => _selectPresetDays(30),
                    ),
                  ],
                );
                final wide = constraints.maxWidth >= 720;
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (wide)
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          Expanded(
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 400),
                              child: searchField,
                            ),
                          ),
                          const SizedBox(width: 10),
                          dateRangeButton,
                        ],
                      )
                    else ...[
                      searchField,
                      const SizedBox(height: 8),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: dateRangeButton,
                      ),
                    ],
                    const SizedBox(height: 8),
                    filterWrap,
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        Text(
                          '单次最多 31 天',
                          style: Theme.of(context).textTheme.bodySmall
                              ?.copyWith(
                                color: Theme.of(
                                  context,
                                ).colorScheme.onSurfaceVariant,
                              ),
                        ),
                        if (_rangeError != null) ...[
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              _rangeError!,
                              style: TextStyle(
                                color: Theme.of(context).colorScheme.error,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ],
                );
              },
            ),
            const SizedBox(height: 12),
            if (_transactions.refreshError case final msg?)
              _WorkspaceRefreshErrorBanner(
                message: msg,
                busy: _txInFlight,
                onRetry: () => _loadTransactions(forceRefresh: true),
                onDismiss: () => setState(
                  () => _transactions = _transactions.copyWith(
                    clearRefreshError: true,
                  ),
                ),
              ),
            if (_transactions.isLoading)
              const ThudoListSkeleton(itemCount: 4, dense: true)
            else if (_transactions.phase == ServiceRequestPhase.error)
              _WorkspaceSectionErrorCard(
                message: _transactions.error ?? '交易明细读取失败',
                sessionExpired: _transactions.sessionExpired,
                onRetry: () => _loadTransactions(forceRefresh: true),
                onLogin: () => recoverServiceSession(context, widget.recover),
              )
            else if (_transactions.value case final data?)
              Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (data.source != null && data.status != null)
                    _WorkspaceProvenanceNotice(
                      source: data.source!,
                      status: data.status!,
                      prefix: '校园卡流水',
                      generatedAt: data.generatedAt,
                      error: data.error,
                    ),
                  ..._buildFilteredCampusCardTransactionWidgets(
                    context,
                    data.report,
                  ),
                ],
              ),
          ],
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ServiceFeatureFrame(
      title: const Text('我的校园卡'),
      content: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ThudoFixedProgressSlot(
            active: _anyRefreshing && _hasAnyDisplayable,
            height: 2,
          ),
          Expanded(child: _buildBody(context)),
        ],
      ),
      actions: [
        ThudoButton(
          variant: FButtonVariant.secondary,
          size: FButtonSizeVariant.sm,
          onPress: () => openAuthenticatedWebView(
            context,
            title: '校园卡综合服务',
            url: CampusWebViewRegistry.campusCardServiceUrl,
            subtitle: '安全免登录页（充值 / 挂失 / 限额 / 改密）',
            onClosed: _refreshAll,
          ),
          prefix: const Icon(Icons.credit_card_outlined, size: 16),
          child: const Text('充值/挂失/改密'),
        ),
        ThudoButton(
          variant: FButtonVariant.outline,
          size: FButtonSizeVariant.sm,
          onPress: () => openAuthenticatedWebView(
            context,
            title: '校园卡门禁数据授权',
            url: CampusWebViewRegistry.campusCardAccessAuthUrl,
            subtitle: '信息门户 · 免登录直达',
          ),
          prefix: const Icon(Icons.badge_outlined, size: 16),
          child: const Text('门禁授权'),
        ),
        if (_hasAnyDisplayable)
          ThudoButton(
            variant: FButtonVariant.ghost,
            size: FButtonSizeVariant.sm,
            onPress: _anyInFlight ? null : _refreshAll,
            prefix: _anyRefreshing
                ? const ThudoActivityIndicator(size: 16, label: '正在更新')
                : const Icon(Icons.refresh, size: 16),
            child: Text(_anyRefreshing ? '正在更新' : '刷新'),
          ),
        ServiceCloseButton(enabled: !_allLoading),
      ],
    );
  }
}

class _WorkspaceUseregOverview extends StatefulWidget {
  const _WorkspaceUseregOverview({
    required this.gateway,
    this.glanceGateway,
    this.initialUsername = '',
    required this.canManageDevices,
    required this.canReadBalance,
    required this.canReadAccount,
    required this.recover,
    required this.changed,
  });

  final NetworkRuntimeGateway gateway;
  final HomepageGlanceRuntimeGateway? glanceGateway;
  final String initialUsername;
  final bool canManageDevices;
  final bool canReadBalance;
  final bool canReadAccount;
  final VoidCallback recover;
  final VoidCallback changed;

  @override
  State<_WorkspaceUseregOverview> createState() =>
      _WorkspaceUseregOverviewState();
}

class _WorkspaceUseregOverviewState extends State<_WorkspaceUseregOverview> {
  final _readScope = RuntimeReadScope(
    priority: RuntimeOperationPriority.foreground,
  );
  _SectionState<List<UseregDevice>> _devices = const _SectionState();
  _SectionState<UseregBalance> _balance = const _SectionState();
  _SectionState<UseregAccount> _account = const _SectionState();
  int _devicesGen = 0;
  int _balanceGen = 0;
  int _accountGen = 0;
  bool _devicesInFlight = false;
  bool _balanceInFlight = false;
  bool _accountInFlight = false;
  bool _disconnecting = false;
  String? _disconnectError;
  int? _lastRefreshRevision;

  bool get _anyInFlight =>
      _devicesInFlight || _balanceInFlight || _accountInFlight || _disconnecting;
  bool get _anyRefreshing =>
      (widget.canManageDevices && _devices.refreshing) ||
      (widget.canReadBalance && _balance.refreshing) ||
      (widget.canReadAccount && _account.refreshing);
  bool get _hasAnyDisplayable =>
      (widget.canManageDevices && _devices.hasDisplayable) ||
      (widget.canReadBalance && _balance.hasDisplayable) ||
      (widget.canReadAccount && _account.hasDisplayable);
  bool get _allLoading =>
      (!widget.canManageDevices || _devices.isLoading) &&
      (!widget.canReadBalance || _balance.isLoading) &&
      (!widget.canReadAccount || _account.isLoading);
  bool get _allSessionExpired {
    final active = <_SectionState<dynamic>>[
      if (widget.canManageDevices) _devices,
      if (widget.canReadBalance) _balance,
      if (widget.canReadAccount) _account,
    ];
    return active.isNotEmpty &&
        active.every(
          (state) =>
              state.phase == ServiceRequestPhase.error && state.sessionExpired,
        );
  }

  @override
  void initState() {
    super.initState();
    Future<void>.microtask(_refreshAll);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final revision = ServicePageScope.readRefreshOf(context);
    final previous = _lastRefreshRevision;
    _lastRefreshRevision = revision;
    if (previous != null && previous != revision && !_anyInFlight) {
      final refreshBal = widget.canReadBalance && _balance.canForegroundRefresh;
      final refreshAcc = widget.canReadAccount && _account.canForegroundRefresh;
      final refreshDev =
          widget.canManageDevices && _devices.canForegroundRefresh;
      if (refreshBal || refreshAcc || refreshDev) {
        Future<void>.microtask(
          () => _refreshAll(
            includeDevices: refreshDev,
            includeBalance: refreshBal,
            includeAccount: refreshAcc,
          ),
        );
      }
    }
  }

  @override
  void dispose() {
    _readScope.dispose();
    super.dispose();
  }

  Future<void> _refreshAll({
    bool includeDevices = true,
    bool includeBalance = true,
    bool includeAccount = true,
  }) async {
    await Future.wait<void>([
      if (widget.canManageDevices && includeDevices) _loadDevices(),
      if (widget.canReadBalance && includeBalance) _loadBalance(),
      if (widget.canReadAccount && includeAccount) _loadAccount(),
    ]);
  }

  Future<void> _loadDevices() async {
    if (!mounted || _devicesInFlight || !widget.canManageDevices) return;
    _devicesInFlight = true;
    final generation = ++_devicesGen;
    final previous = _devices;
    final retain = previous.hasDisplayable;
    setState(() {
      _disconnectError = null;
      _devices = retain
          ? previous.copyWith(refreshing: true, clearRefreshError: true)
          : const _SectionState(phase: ServiceRequestPhase.loading);
    });
    try {
      final list = await _readScope.run(widget.gateway.loadUseregDevices);
      if (!mounted || generation != _devicesGen) return;
      setState(() {
        _devices = _SectionState(
          phase: ServiceRequestPhase.ready,
          value: List<UseregDevice>.unmodifiable(list),
        );
      });
    } on Object catch (error) {
      if (!mounted || generation != _devicesGen) return;
      widget.changed();
      final raw = runtimeErrorMessage(error);
      final message = raw.trim().isEmpty ? '在线设备未确认，请重试' : raw;
      final sessionProblem = _isWorkspaceSessionError(error, message);
      setState(() {
        if (retain && !sessionProblem) {
          _devices = previous.copyWith(
            refreshing: false,
            refreshError: '更新未完成，以下为上次读取的结果。$message',
          );
        } else {
          _devices = _SectionState(
            phase: ServiceRequestPhase.error,
            error: message,
            sessionExpired: sessionProblem,
          );
        }
      });
    } finally {
      _devicesInFlight = false;
      if (mounted && generation == _devicesGen && _devices.refreshing) {
        setState(() => _devices = _devices.copyWith(refreshing: false));
      }
    }
  }

  Future<void> _loadBalance() async {
    if (!mounted || _balanceInFlight || !widget.canReadBalance) return;
    _balanceInFlight = true;
    final generation = ++_balanceGen;
    final previous = _balance;
    final retain = previous.hasDisplayable;
    setState(() {
      _balance = retain
          ? previous.copyWith(refreshing: true, clearRefreshError: true)
          : const _SectionState(phase: ServiceRequestPhase.loading);
    });
    try {
      final value = await _readScope.run(widget.gateway.loadUseregBalance);
      if (!mounted || generation != _balanceGen) return;
      setState(() {
        _balance = _SectionState(
          phase: ServiceRequestPhase.ready,
          value: value,
        );
      });
    } on Object catch (error) {
      if (!mounted || generation != _balanceGen) return;
      widget.changed();
      final raw = _serviceActionErrorMessage(error);
      final message = raw.trim().isEmpty ? '网络余额暂时无法确认，请重试' : raw;
      final sessionProblem = _isWorkspaceSessionError(error, message);
      setState(() {
        if (retain && !sessionProblem) {
          _balance = previous.copyWith(
            refreshing: false,
            refreshError: '更新未完成，以下为上次读取的结果。$message',
          );
        } else {
          _balance = _SectionState(
            phase: ServiceRequestPhase.error,
            error: message,
            sessionExpired: sessionProblem,
          );
        }
      });
    } finally {
      _balanceInFlight = false;
      if (mounted && generation == _balanceGen && _balance.refreshing) {
        setState(() => _balance = _balance.copyWith(refreshing: false));
      }
    }
  }

  Future<void> _loadAccount() async {
    if (!mounted || _accountInFlight || !widget.canReadAccount) return;
    _accountInFlight = true;
    final generation = ++_accountGen;
    final previous = _account;
    final retain = previous.hasDisplayable;
    setState(() {
      _account = retain
          ? previous.copyWith(refreshing: true, clearRefreshError: true)
          : const _SectionState(phase: ServiceRequestPhase.loading);
    });
    try {
      final value = await _readScope.run(widget.gateway.loadUseregAccount);
      if (!mounted || generation != _accountGen) return;
      setState(() {
        _account = _SectionState(
          phase: ServiceRequestPhase.ready,
          value: value,
        );
      });
    } on Object catch (error) {
      if (!mounted || generation != _accountGen) return;
      widget.changed();
      final raw = _serviceActionErrorMessage(error);
      final message = raw.trim().isEmpty ? '网络账户信息暂时无法确认，请重试' : raw;
      final sessionProblem = _isWorkspaceSessionError(error, message);
      setState(() {
        if (retain && !sessionProblem) {
          _account = previous.copyWith(
            refreshing: false,
            refreshError: '更新未完成，以下为上次读取的结果。$message',
          );
        } else {
          _account = _SectionState(
            phase: ServiceRequestPhase.error,
            error: message,
            sessionExpired: sessionProblem,
          );
        }
      });
    } finally {
      _accountInFlight = false;
      if (mounted && generation == _accountGen && _account.refreshing) {
        setState(() => _account = _account.copyWith(refreshing: false));
      }
    }
  }

  Future<void> _disconnect(UseregDevice device) async {
    if (_disconnecting || _devicesInFlight) return;
    final ip4 = _trimmedText(device.ip4);
    final ip6 = _trimmedText(device.ip6);
    final address = ip4.isEmpty ? ip6 : ip4;
    final confirmed = await showThudoDialog<bool>(
      context: context,
      builder: (confirmContext) => ThudoDialog(
        title: const Text('断开在线设备'),
        body: Text('确定断开 $address（${device.macSuffix}）吗？'),
        actions: [
          ThudoButton(
            variant: FButtonVariant.ghost,
            size: FButtonSizeVariant.sm,
            onPress: () => Navigator.of(confirmContext).pop(),
            child: const Text('取消'),
          ),
          ThudoButton(
            variant: FButtonVariant.destructive,
            size: FButtonSizeVariant.sm,
            onPress: () => Navigator.of(confirmContext).pop(true),
            child: const Text('断开'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() {
      _disconnecting = true;
      _disconnectError = null;
    });
    try {
      final result = await widget.gateway.disconnectUseregDevice(
        index: device.index,
      );
      if (result.error case final error? when _trimmedText(error).isNotEmpty) {
        throw StateError(_trimmedText(error));
      }
      final refreshed = await widget.gateway.loadUseregDevices();
      if (refreshed.any((candidate) => _sameUseregDevice(candidate, device))) {
        throw StateError('设备断开状态未确认，请刷新后重试');
      }
      if (mounted) {
        setState(() {
          _devices = _SectionState(
            phase: ServiceRequestPhase.ready,
            value: List<UseregDevice>.unmodifiable(refreshed),
          );
        });
        widget.changed();
      }
    } on Object catch (error) {
      widget.changed();
      if (mounted) {
        setState(() => _disconnectError = runtimeErrorMessage(error));
      }
    } finally {
      if (mounted) {
        setState(() => _disconnecting = false);
      }
    }
  }

  Widget _buildHeroSection(BuildContext context) {
    final bal = _balance.value;
    final acc = _account.value;
    final devs = _devices.value;
    final widgets = <Widget>[];
    if (widget.canReadBalance && _balance.refreshError != null) {
      widgets.add(
        _WorkspaceRefreshErrorBanner(
          message: _balance.refreshError!,
          busy: _balanceInFlight,
          onRetry: _loadBalance,
          onDismiss: () => setState(
            () => _balance = _balance.copyWith(clearRefreshError: true),
          ),
        ),
      );
    }
    if (bal != null) {
      final rawBalance = bal.accountBalance.trim();
      final balMatch = RegExp(r'(\d+(?:\.\d+)?)').firstMatch(rawBalance);
      final parsedBalance = balMatch == null
          ? null
          : double.tryParse(balMatch.group(1)!);
      final hasPositiveBalance = parsedBalance != null && parsedBalance > 0.005;
      final supporting = [
        if (bal.productName.trim().isNotEmpty) bal.productName.trim(),
        if (!hasPositiveBalance) '校园网免费',
        if (bal.settlementDate.trim().isNotEmpty)
          '下次结算 ${bal.settlementDate.trim()}',
      ].join(' · ');
      final onlineMetricValue = devs != null && acc != null
          ? '${devs.length} / ${acc.allowedDevices}'
          : devs != null
          ? '${devs.length}'
          : acc != null
          ? '允许 ${acc.allowedDevices} 台'
          : '—';
      widgets.add(
        _WorkspaceHeroCard(
          caption: '本月已用流量',
          headline: bal.usedBytes.trim().isEmpty ? '—' : bal.usedBytes.trim(),
          statusLabel: acc?.status,
          supportingLabel: supporting.isEmpty ? null : supporting,
        ),
      );
      widgets.add(const SizedBox(height: 12));
      widgets.add(
        _WorkspaceMetricStrip(
          items: [
            _WorkspaceMetricData(
              label: '已用时长',
              value: bal.usedSeconds.trim().isEmpty
                  ? '—'
                  : bal.usedSeconds.trim(),
              icon: Icons.schedule_outlined,
            ),
            _WorkspaceMetricData(
              label: '在线设备',
              value: onlineMetricValue,
              icon: Icons.devices_outlined,
              accent: ThudoThemeExtension.of(context).success,
            ),
            if (hasPositiveBalance)
              _WorkspaceMetricData(
                label: '账户余额',
                value: rawBalance,
                icon: Icons.account_balance_wallet_outlined,
              )
            else
              _WorkspaceMetricData(
                label: '计费状态',
                value: '免费使用',
                icon: Icons.verified_outlined,
                accent: ThudoThemeExtension.of(context).success,
              ),
          ],
        ),
      );
    } else if (widget.canReadBalance && _balance.isLoading) {
      widgets.add(
        const ThudoMetricGridSkeleton(metricCount: 3, listItemCount: 0),
      );
    } else if (widget.canReadBalance &&
        _balance.phase == ServiceRequestPhase.error) {
      widgets.add(
        _WorkspaceSectionErrorCard(
          message: _balance.error ?? '用量与余额读取失败',
          sessionExpired: _balance.sessionExpired,
          onRetry: _loadBalance,
          onLogin: () => recoverServiceSession(context, widget.recover),
        ),
      );
    } else if (acc != null) {
      widgets.add(
        _WorkspaceHeroCard(
          caption: _displayWireStatus(acc.status),
          headline: acc.username,
          statusLabel: acc.status,
          supportingLabel: acc.location.trim().isEmpty
              ? null
              : acc.location.trim(),
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: widgets,
    );
  }

  Widget _buildDevicesSection(BuildContext context) {
    final devices = _devices.value;
    final acc = _account.value;
    final countLabel = devices == null
        ? null
        : acc != null
        ? '${devices.length} / ${acc.allowedDevices} 台'
        : '${devices.length} 台';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _WorkspaceSectionHeader(
          icon: Icons.devices_outlined,
          title: '在线设备',
          trailing: countLabel == null
              ? null
              : ThudoStatusPill(
                  label: countLabel,
                  tone: devices != null && devices.isNotEmpty
                      ? ThudoStatusTone.success
                      : ThudoStatusTone.neutral,
                  compact: true,
                ),
        ),
        const SizedBox(height: 10),
        if (_devices.refreshError case final msg?)
          _WorkspaceRefreshErrorBanner(
            message: msg,
            busy: _devicesInFlight,
            onRetry: _loadDevices,
            onDismiss: () => setState(
              () => _devices = _devices.copyWith(clearRefreshError: true),
            ),
          ),
        ThudoFixedProgressSlot(active: _disconnecting),
        if (_disconnectError case final message?) ...[
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Text(
              message,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ),
        ],
        if (_devices.isLoading)
          const ThudoListSkeleton(itemCount: 3, dense: true)
        else if (_devices.phase == ServiceRequestPhase.error)
          _WorkspaceSectionErrorCard(
            message: _devices.error ?? '在线设备读取失败',
            sessionExpired: _devices.sessionExpired,
            onRetry: _loadDevices,
            onLogin: () => recoverServiceSession(context, widget.recover),
          )
        else if (devices == null || devices.isEmpty)
          const _WorkspaceSectionEmptyBanner(
            icon: Icons.devices_outlined,
            title: '当前没有在线设备',
            subtitle: '服务已确认当前没有在线设备',
          )
        else
          for (var index = 0; index < devices.length; index++) ...[
            if (index > 0) const SizedBox(height: 7),
            Builder(
              builder: (context) {
                final theme = Theme.of(context);
                final scheme = theme.colorScheme;
                final tokens = ThudoThemeExtension.of(context);
                final device = devices[index];
                final ip4 = _trimmedText(device.ip4);
                final ip6 = _trimmedText(device.ip6);
                final address = ip4.isEmpty ? ip6 : ip4;
                final loggedAt = _trimmedText(device.loggedAt);
                final authPermission = _trimmedText(device.authPermission);
                final macSuffix = _trimmedText(device.macSuffix);
                final secondaryDetails = [
                  if (ip4.isNotEmpty && ip6.isNotEmpty) ip6,
                  if (loggedAt.isNotEmpty) loggedAt,
                  if (macSuffix.isNotEmpty) 'MAC · $macSuffix',
                ].join(' · ');
                return _WorkspaceAccentSurface(
                  leadingAccentColor: tokens.success,
                  padding: const EdgeInsets.fromLTRB(14, 9, 12, 9),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          ThudoPulseDot(
                            color: tokens.success,
                            size: 8,
                            animate: false,
                          ),
                          const SizedBox(width: 8),
                          Icon(
                            Icons.devices_other_outlined,
                            size: 17,
                            color: tokens.success,
                          ),
                          const SizedBox(width: 6),
                          Flexible(
                            child: Text(
                              '设备 ${device.index + 1}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.titleSmall?.copyWith(
                                fontWeight: FontWeight.w700,
                                fontFeatures: const [
                                  FontFeature.tabularFigures(),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          const ThudoStatusPill(
                            label: '在线',
                            tone: ThudoStatusTone.success,
                            icon: Icons.wifi_rounded,
                            compact: true,
                          ),
                          const Spacer(),
                          ThudoButton(
                            variant: FButtonVariant.ghost,
                            size: FButtonSizeVariant.sm,
                            onPress: _disconnecting
                                ? null
                                : () => _disconnect(device),
                            child: const Text('断开'),
                          ),
                        ],
                      ),
                      if (address.isNotEmpty || authPermission.isNotEmpty) ...[
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: [
                            if (address.isNotEmpty)
                              ThudoStatusPill(
                                label: address,
                                icon: Icons.lan_outlined,
                                tone: ThudoStatusTone.info,
                                compact: true,
                              ),
                            if (authPermission.isNotEmpty)
                              ThudoStatusPill(
                                label: authPermission,
                                icon: Icons.verified_user_outlined,
                                tone: ThudoStatusTone.neutral,
                                compact: true,
                              ),
                          ],
                        ),
                      ],
                      if (secondaryDetails.isNotEmpty ||
                          (address.isEmpty && authPermission.isEmpty)) ...[
                        const SizedBox(height: 6),
                        Text(
                          secondaryDetails.isEmpty ? '在线设备' : secondaryDetails,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: scheme.onSurfaceVariant,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ],
                    ],
                  ),
                );
              },
            ),
          ],
      ],
    );
  }

  Widget _buildAccountSection(BuildContext context) {
    final acc = _account.value;
    final bal = _balance.value;
    if (!widget.canReadAccount && bal == null) {
      return const SizedBox.shrink();
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _WorkspaceSectionHeader(
          icon: Icons.manage_accounts_outlined,
          title: '账户与套餐',
        ),
        const SizedBox(height: 10),
        if (widget.canReadAccount && _account.refreshError != null)
          _WorkspaceRefreshErrorBanner(
            message: _account.refreshError!,
            busy: _accountInFlight,
            onRetry: _loadAccount,
            onDismiss: () => setState(
              () => _account = _account.copyWith(clearRefreshError: true),
            ),
          ),
        if (widget.canReadAccount && _account.isLoading && bal == null)
          const ThudoListSkeleton(itemCount: 2, dense: true)
        else if (widget.canReadAccount &&
            _account.phase == ServiceRequestPhase.error)
          _WorkspaceSectionErrorCard(
            message: _account.error ?? '网络账户读取失败',
            sessionExpired: _account.sessionExpired,
            onRetry: _loadAccount,
            onLogin: () => recoverServiceSession(context, widget.recover),
          )
        else
          ThudoSurface(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
            child: ThudoCardGrid(
              minCardWidth: 150,
              maxColumns: 3,
              gap: 10,
              children: [
                if (acc != null) ...[
                  _CompactFactItem(label: '用户名', value: acc.username),
                  if (acc.realName.trim().isNotEmpty)
                    _CompactFactItem(label: '姓名', value: acc.realName),
                  if (acc.userGroup.trim().isNotEmpty)
                    _CompactFactItem(label: '用户组', value: acc.userGroup),
                  _CompactFactItem(
                    label: '允许设备数',
                    value: '${acc.allowedDevices}',
                  ),
                  if (acc.location.trim().isNotEmpty)
                    _CompactFactItem(label: '位置', value: acc.location),
                  if (acc.contactEmail.trim().isNotEmpty)
                    _CompactFactItem(label: '邮箱', value: acc.contactEmail),
                  if (acc.contactPhone.trim().isNotEmpty)
                    _CompactFactItem(label: '电话', value: acc.contactPhone),
                ],
                if (bal != null) ...[
                  if (bal.productName.trim().isNotEmpty)
                    _CompactFactItem(label: '套餐', value: bal.productName),
                  if (bal.settlementDate.trim().isNotEmpty)
                    _CompactFactItem(label: '结算日期', value: bal.settlementDate),
                ],
              ],
            ),
          ),
      ],
    );
  }

  Widget _buildBody(BuildContext context) {
    if (_allLoading) {
      return const SingleChildScrollView(
        padding: EdgeInsets.only(bottom: 16),
        child: ThudoListSkeleton(itemCount: 4),
      );
    }
    if (_allSessionExpired) {
      if (widget.gateway is UseregRuntimeGateway) {
        return UseregLoginPage(
          key: const ValueKey<String>('usereg-inline-login'),
          embedded: true,
          runtime: Future<UseregRuntimeGateway>.value(
            widget.gateway as UseregRuntimeGateway,
          ),
          initialUsername: widget.initialUsername,
          onSessionChanged: widget.changed,
          onFinished: (status) {
            if (status != null) {
              widget.changed();
              unawaited(_refreshAll());
            }
          },
        );
      }
      final message =
          _devices.error ??
          _balance.error ??
          _account.error ??
          '请先登录校园网自助服务';
      return ServiceActionErrorView(
        message: message,
        sessionExpired: true,
        onRetry: _refreshAll,
        onLogin: () => recoverServiceSession(context, widget.recover),
      );
    }
    final showHero = widget.canReadBalance || widget.canReadAccount;
    final showAccountCard =
        widget.canReadAccount || (widget.canReadBalance && _balance.hasValue);
    final effectiveGlanceGateway =
        widget.glanceGateway ??
        (widget.gateway is HomepageGlanceRuntimeGateway
            ? widget.gateway as HomepageGlanceRuntimeGateway
            : null);
    return RefreshIndicator(
      onRefresh: _refreshAll,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.only(bottom: 16),
        children: [
          if (effectiveGlanceGateway != null) ...[
            WorkspaceNetworkGlanceCard(
              serviceId: 'usereg',
              glanceGateway: effectiveGlanceGateway,
            ),
            const SizedBox(height: 10),
          ],
          if (showHero) ...[
            _buildHeroSection(context),
            const SizedBox(height: 12),
          ],
          if (widget.canManageDevices) ...[
            _buildDevicesSection(context),
            if (showAccountCard) const SizedBox(height: 12),
          ],
          if (showAccountCard) _buildAccountSection(context),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ServiceFeatureFrame(
      title: const Text('网络自助'),
      content: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ThudoFixedProgressSlot(
            active: _anyRefreshing && _hasAnyDisplayable,
            height: 2,
          ),
          Expanded(child: _buildBody(context)),
        ],
      ),
      actions: [
        if (_hasAnyDisplayable)
          ThudoButton(
            variant: FButtonVariant.ghost,
            size: FButtonSizeVariant.sm,
            onPress: _anyInFlight ? null : _refreshAll,
            prefix: _anyRefreshing
                ? const ThudoActivityIndicator(size: 16, label: '正在更新')
                : const Icon(Icons.refresh, size: 16),
            child: Text(_anyRefreshing ? '正在更新' : '刷新'),
          ),
        ServiceCloseButton(enabled: !_allLoading),
      ],
    );
  }
}

class _WorkspaceRegistrarOverview extends StatefulWidget {
  const _WorkspaceRegistrarOverview({
    required this.repository,
    required this.canReadGrades,
    required this.canReadExams,
    required this.recover,
    required this.changed,
  });

  final RegistrarReadRepository repository;
  final bool canReadGrades;
  final bool canReadExams;
  final VoidCallback recover;
  final VoidCallback changed;

  @override
  State<_WorkspaceRegistrarOverview> createState() =>
      _WorkspaceRegistrarOverviewState();
}

class _WorkspaceRegistrarOverviewState
    extends State<_WorkspaceRegistrarOverview> {
  final _readScope = RuntimeReadScope(
    priority: RuntimeOperationPriority.foreground,
  );
  _SectionState<RegistrarExamReport> _exams = const _SectionState();
  _SectionState<RegistrarGradeReport> _grades = const _SectionState();
  int _examsGen = 0;
  int _gradesGen = 0;
  bool _examsInFlight = false;
  bool _gradesInFlight = false;
  bool _examsExpanded = true;
  String _gradeSortBy = 'semester';
  String _gradeQuery = '';
  String? _selectedSemester;
  int? _lastRefreshRevision;

  bool get _anyInFlight => _examsInFlight || _gradesInFlight;
  bool get _anyRefreshing =>
      (widget.canReadExams && _exams.refreshing) ||
      (widget.canReadGrades && _grades.refreshing);
  bool get _hasAnyDisplayable =>
      (widget.canReadExams && _exams.hasDisplayable) ||
      (widget.canReadGrades && _grades.hasDisplayable);
  bool get _allLoading =>
      (!widget.canReadExams || _exams.isLoading) &&
      (!widget.canReadGrades || _grades.isLoading);
  bool get _allSessionExpired {
    final active = <_SectionState<dynamic>>[
      if (widget.canReadExams) _exams,
      if (widget.canReadGrades) _grades,
    ];
    return active.isNotEmpty &&
        active.every(
          (state) =>
              state.phase == ServiceRequestPhase.error && state.sessionExpired,
        );
  }

  @override
  void initState() {
    super.initState();
    Future<void>.microtask(_initialLoad);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final revision = ServicePageScope.readRefreshOf(context);
    final previous = _lastRefreshRevision;
    _lastRefreshRevision = revision;
    if (previous != null && previous != revision && !_anyInFlight) {
      final refreshEx = widget.canReadExams && _exams.canForegroundRefresh;
      final refreshGr = widget.canReadGrades && _grades.canForegroundRefresh;
      if (refreshEx || refreshGr) {
        Future<void>.microtask(
          () => _refreshAll(
            includeExams: refreshEx,
            includeGrades: refreshGr,
            forceRefresh: false,
          ),
        );
      }
    }
  }

  @override
  void dispose() {
    _readScope.dispose();
    super.dispose();
  }

  Future<void> _initialLoad() async {
    if (!mounted) return;
    var examsNeedsLive = true;
    var gradesNeedsLive = true;
    var examsCached = false;
    var gradesCached = false;
    final peeks = await Future.wait<Object?>([
      if (widget.canReadExams)
        widget.repository.peekCachedExams()
      else
        Future.value(null),
      if (widget.canReadGrades)
        widget.repository.peekCachedGrades()
      else
        Future.value(null),
    ]);
    if (!mounted) return;
    final cachedExams = peeks[0] as RegistrarExamReport?;
    final cachedGrades = peeks[1] as RegistrarGradeReport?;
    if (cachedExams != null || cachedGrades != null) {
      setState(() {
        if (cachedExams != null) {
          examsCached = true;
          examsNeedsLive = ServiceRefreshCoordinator.instance
              .shouldRevalidateCached(
                'exams',
                status: cachedExams.status,
                generatedAt: cachedExams.generatedAt,
              );
          _exams = _SectionState(
            phase: ServiceRequestPhase.ready,
            value: cachedExams,
          );
        }
        if (cachedGrades != null) {
          gradesCached = true;
          gradesNeedsLive = ServiceRefreshCoordinator.instance
              .shouldRevalidateCached(
                'grades',
                status: cachedGrades.status,
                generatedAt: cachedGrades.generatedAt,
              );
          _grades = _SectionState(
            phase: ServiceRequestPhase.ready,
            value: cachedGrades,
          );
        }
      });
    }
    await Future.wait<void>([
      if (widget.canReadExams && examsNeedsLive)
        _loadExams(forceRefresh: examsCached),
      if (widget.canReadGrades && gradesNeedsLive)
        _loadGrades(forceRefresh: gradesCached),
    ]);
  }

  Future<void> _refreshAll({
    bool includeExams = true,
    bool includeGrades = true,
    bool forceRefresh = true,
  }) async {
    if (forceRefresh) {
      if (includeExams) {
        ServiceRefreshCoordinator.instance.clearBackoff('exams');
      }
      if (includeGrades) {
        ServiceRefreshCoordinator.instance.clearBackoff('grades');
      }
    }
    await Future.wait<void>([
      if (widget.canReadExams && includeExams)
        _loadExams(forceRefresh: forceRefresh),
      if (widget.canReadGrades && includeGrades)
        _loadGrades(forceRefresh: forceRefresh),
    ]);
  }

  Future<void> _loadExams({bool forceRefresh = false}) async {
    if (!mounted || _examsInFlight || !widget.canReadExams) return;
    _examsInFlight = true;
    final generation = ++_examsGen;
    final previous = _exams;
    final retain = previous.hasDisplayable;
    setState(() {
      _exams = retain
          ? previous.copyWith(refreshing: true, clearRefreshError: true)
          : const _SectionState(phase: ServiceRequestPhase.loading);
    });
    try {
      final report = await _readScope.run(
        forceRefresh
            ? widget.repository.refreshExams
            : widget.repository.loadExams,
      );
      if (!mounted || generation != _examsGen) return;
      setState(() {
        _exams = _SectionState(phase: ServiceRequestPhase.ready, value: report);
      });
      if (context.findAncestorWidgetOfExactType<UncontrolledProviderScope>() !=
          null) {
        final container = ProviderScope.containerOf(context, listen: false);
        activeWidgetCoordinatorOrNull(container)?.recordExamReport(report);
      }
    } on Object catch (error) {
      if (!mounted || generation != _examsGen) return;
      widget.changed();
      final message = registrarErrorMessage(error);
      final sessionProblem =
          isRegistrarSessionProblem(error) ||
          _isWorkspaceSessionError(error, message);
      setState(() {
        if (retain && !sessionProblem) {
          _exams = previous.copyWith(
            refreshing: false,
            refreshError: '更新未完成，以下为上次读取的结果。$message',
          );
        } else {
          _exams = _SectionState(
            phase: ServiceRequestPhase.error,
            error: message,
            sessionExpired: sessionProblem,
          );
        }
      });
    } finally {
      _examsInFlight = false;
      if (mounted && generation == _examsGen && _exams.refreshing) {
        setState(() => _exams = _exams.copyWith(refreshing: false));
      }
    }
  }

  Future<void> _loadGrades({bool forceRefresh = false}) async {
    if (!mounted || _gradesInFlight || !widget.canReadGrades) return;
    _gradesInFlight = true;
    final generation = ++_gradesGen;
    final previous = _grades;
    final retain = previous.hasDisplayable;
    setState(() {
      _grades = retain
          ? previous.copyWith(refreshing: true, clearRefreshError: true)
          : const _SectionState(phase: ServiceRequestPhase.loading);
    });
    try {
      final report = await _readScope.run(
        forceRefresh
            ? widget.repository.refreshGrades
            : widget.repository.loadGrades,
      );
      if (!mounted || generation != _gradesGen) return;
      setState(() {
        _grades = _SectionState(
          phase: ServiceRequestPhase.ready,
          value: report,
        );
      });
    } on Object catch (error) {
      if (!mounted || generation != _gradesGen) return;
      widget.changed();
      final message = registrarErrorMessage(error);
      final sessionProblem =
          isRegistrarSessionProblem(error) ||
          _isWorkspaceSessionError(error, message);
      setState(() {
        if (retain && !sessionProblem) {
          _grades = previous.copyWith(
            refreshing: false,
            refreshError: '更新未完成，以下为上次读取的结果。$message',
          );
        } else {
          _grades = _SectionState(
            phase: ServiceRequestPhase.error,
            error: message,
            sessionExpired: sessionProblem,
          );
        }
      });
    } finally {
      _gradesInFlight = false;
      if (mounted && generation == _gradesGen && _grades.refreshing) {
        setState(() => _grades = _grades.copyWith(refreshing: false));
      }
    }
  }

  Widget _buildExamsSection(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    if (_exams.isLoading) {
      return const ThudoListSkeleton(itemCount: 2, dense: true);
    }
    if (_exams.phase == ServiceRequestPhase.error) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const _WorkspaceSectionHeader(
            icon: Icons.event_note_outlined,
            title: '考试安排',
          ),
          const SizedBox(height: 10),
          _WorkspaceSectionErrorCard(
            message: _exams.error ?? '考试安排读取失败',
            sessionExpired: _exams.sessionExpired,
            onRetry: () => _loadExams(forceRefresh: true),
            onLogin: () => recoverServiceSession(context, widget.recover),
          ),
        ],
      );
    }
    final report = _exams.value;
    if (report == null) return const SizedBox.shrink();
    final exams = report.exams;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (report.source != null && report.status != null)
          _WorkspaceProvenanceNotice(
            source: report.source!,
            status: report.status!,
            prefix: '考试安排',
            generatedAt: report.generatedAt,
            error: report.error,
          ),
        if (_exams.refreshError case final msg?)
          _WorkspaceRefreshErrorBanner(
            message: msg,
            busy: _examsInFlight,
            onRetry: () => _loadExams(forceRefresh: true),
            onDismiss: () =>
                setState(() => _exams = _exams.copyWith(clearRefreshError: true)),
          ),
        if (exams.isEmpty)
          ThudoSurface(
            tone: ThudoSurfaceTone.subtle,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
            child: Row(
              children: [
                Icon(
                  Icons.event_available_outlined,
                  size: 18,
                  color: scheme.primary,
                ),
                const SizedBox(width: 8),
                Text(
                  '考试安排',
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const Spacer(),
                Text(
                  '近期暂无考试安排',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          )
        else ...[
          Builder(
            builder: (context) {
              final now = DateTime.now();
              final today = DateTime(now.year, now.month, now.day);
              int? nearestDays;
              for (final exam in exams) {
                var examDate = DateTime(
                  now.year,
                  exam.examMonth.clamp(1, 12),
                  exam.examDay.clamp(1, 31),
                );
                if (examDate.isBefore(
                  today.subtract(const Duration(days: 150)),
                )) {
                  examDate = DateTime(
                    now.year + 1,
                    exam.examMonth.clamp(1, 12),
                    exam.examDay.clamp(1, 31),
                  );
                }
                final diff = examDate.difference(today).inDays;
                if (diff >= 0 && (nearestDays == null || diff < nearestDays)) {
                  nearestDays = diff;
                }
              }
              return _WorkspaceSectionHeader(
                icon: Icons.event_note_outlined,
                title: '考试安排',
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (nearestDays != null) ...[
                      KeyedSubtree(
                        key: const ValueKey('registrar-exam-countdown-badge'),
                        child: _WorkspaceStatusPill(
                          label: nearestDays == 0
                              ? '今日开考'
                              : '距下场 $nearestDays 天',
                          warning: nearestDays <= 7,
                          positive: nearestDays > 7,
                          icon: Icons.timer_outlined,
                        ),
                      ),
                      const SizedBox(width: 6),
                    ],
                    _WorkspaceStatusPill(
                      label: '${exams.length} 场',
                      icon: Icons.event_note_outlined,
                    ),
                    if (exams.length > 2) ...[
                      const SizedBox(width: 4),
                      ThudoButton(
                        variant: FButtonVariant.ghost,
                        size: FButtonSizeVariant.sm,
                        suffix: ThudoExpandChevron(
                          expanded: _examsExpanded,
                          size: 16,
                        ),
                        onPress: () =>
                            setState(() => _examsExpanded = !_examsExpanded),
                        child: Text(_examsExpanded ? '收起' : '展开全部'),
                      ),
                    ],
                  ],
                ),
              );
            },
          ),
          const SizedBox(height: 10),
          for (
            var index = 0;
            index < (exams.length < 2 ? exams.length : 2);
            index++
          ) ...[
            if (index > 0) const SizedBox(height: 9),
            RegistrarExamCard(exam: exams[index]),
          ],
          if (exams.length > 2)
            ThudoCollapsibleSection(
              expanded: _examsExpanded,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (var index = 2; index < exams.length; index++) ...[
                    const SizedBox(height: 9),
                    RegistrarExamCard(exam: exams[index]),
                  ],
                ],
              ),
            ),
        ],
      ],
    );
  }

  List<Widget> _buildGradesWidgets(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    if (_grades.isLoading) {
      return const [ThudoGaugeWorkspaceSkeleton(listCount: 3)];
    }
    if (_grades.phase == ServiceRequestPhase.error) {
      return [
        const _WorkspaceSectionHeader(
          icon: Icons.school_outlined,
          title: '成绩查询',
        ),
        const SizedBox(height: 10),
        _WorkspaceSectionErrorCard(
          message: _grades.error ?? '成绩读取失败',
          sessionExpired: _grades.sessionExpired,
          onRetry: () => _loadGrades(forceRefresh: true),
          onLogin: () => recoverServiceSession(context, widget.recover),
        ),
      ];
    }
    final report = _grades.value;
    if (report == null) return const [];
    final stageLabel = report.stage.trim() == 'graduate' ? '研究生' : '本科生';
    final widgets = <Widget>[
      if (report.source != null && report.status != null)
        _WorkspaceProvenanceNotice(
          source: report.source!,
          status: report.status!,
          prefix: '成绩',
          generatedAt: report.generatedAt,
          error: report.error,
        ),
      if (_grades.refreshError case final msg?)
        _WorkspaceRefreshErrorBanner(
          message: msg,
          busy: _gradesInFlight,
          onRetry: () => _loadGrades(forceRefresh: true),
          onDismiss: () => setState(
            () => _grades = _grades.copyWith(clearRefreshError: true),
          ),
        ),
    ];
    if (report.courses.isEmpty) {
      widgets.addAll(const [
        _WorkspaceSectionHeader(
          icon: Icons.school_outlined,
          title: '成绩查询',
        ),
        SizedBox(height: 10),
        _WorkspaceSectionEmptyBanner(
          icon: Icons.school_outlined,
          title: '暂无成绩记录',
          subtitle: '暂无成绩',
        ),
      ]);
      return widgets;
    }

    final semesters =
        report.courses.map((row) => row.semester).toSet().toList()..sort();
    final activeSemester =
        _selectedSemester != null && semesters.contains(_selectedSemester)
        ? _selectedSemester
        : null;
    final rows = report.courses
        .where(
          (row) =>
              (activeSemester == null || row.semester == activeSemester) &&
              row.courseName.toLowerCase().contains(_gradeQuery.toLowerCase()),
        )
        .toList();
    switch (_gradeSortBy) {
      case 'gpa':
        rows.sort((a, b) {
          final gpCmp = (b.gradePoint ?? -1).compareTo(a.gradePoint ?? -1);
          if (gpCmp != 0) return gpCmp;
          return b.credit.compareTo(a.credit);
        });
      case 'credit':
        rows.sort((a, b) {
          final crCmp = b.credit.compareTo(a.credit);
          if (crCmp != 0) return crCmp;
          return (b.gradePoint ?? -1).compareTo(a.gradePoint ?? -1);
        });
      default:
        rows.sort((a, b) {
          final semCmp = b.semester.compareTo(a.semester);
          if (semCmp != 0) return semCmp;
          return a.courseName.compareTo(b.courseName);
        });
    }
    final weightedGraded = rows
        .where((row) => row.gradePoint != null && row.credit > 0)
        .toList();
    final weightedCredits = weightedGraded.fold<double>(
      0,
      (sum, row) => sum + row.credit,
    );
    final average = weightedCredits > 0
        ? weightedGraded.fold<double>(
                0,
                (sum, row) => sum + row.gradePoint! * row.credit,
              ) /
              weightedCredits
        : null;
    final credits = rows.fold<double>(0, (sum, row) => sum + row.credit);

    widgets.addAll([
      _WorkspaceSectionHeader(
        icon: Icons.school_outlined,
        title: '$stageLabel成绩',
        trailing: Text(
          '${report.courses.length} 门课程',
          style: theme.textTheme.bodySmall?.copyWith(
            color: scheme.onSurfaceVariant,
          ),
        ),
      ),
      const SizedBox(height: 12),
      LayoutBuilder(
        builder: (context, constraints) {
          final searchField = ThudoTextField(
            key: const ValueKey('grade-search'),
            onChanged: (v) => setState(() => _gradeQuery = v),
            prefixIcon: const Icon(Icons.search),
            hint: '搜索课程成绩',
          );
          final semesterSelect = ThudoSelect<String>(
            key: ValueKey('grade-semester-${semesters.length}'),
            hint: '全部学期',
            value: activeSemester ?? '__all__',
            options: [
              const ThudoSelectOption(value: '__all__', label: '全部学期'),
              for (final value in semesters)
                ThudoSelectOption(value: value, label: value),
            ],
            onChanged: (v) => setState(
              () => _selectedSemester = (v == null || v == '__all__') ? null : v,
            ),
          );
          if (constraints.maxWidth < 560) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                searchField,
                const SizedBox(height: 10),
                semesterSelect,
              ],
            );
          }
          return Row(
            children: [
              Expanded(flex: 3, child: searchField),
              const SizedBox(width: 12),
              Expanded(flex: 2, child: semesterSelect),
            ],
          );
        },
      ),
      const SizedBox(height: 10),
      Row(
        children: [
          Text(
            '排序：',
            style: theme.textTheme.bodySmall?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final entry in const [
                  ('semester', '按学期'),
                  ('gpa', '按绩点'),
                  ('credit', '按学分'),
                ])
                  ThudoFilterPill(
                    key: ValueKey('grade-sort-${entry.$1}'),
                    label: entry.$2,
                    selected: _gradeSortBy == entry.$1,
                    expand: false,
                    onPressed: () => setState(() => _gradeSortBy = entry.$1),
                  ),
              ],
            ),
          ),
        ],
      ),
      const SizedBox(height: 14),
      ThudoUniformGrid(
        minCardWidth: 160,
        maxColumns: 3,
        gap: 10,
        runGap: 10,
        children: [
          _GradeMetric(
            label: '已显示课程',
            value: '${rows.length}',
            icon: Icons.menu_book_outlined,
          ),
          _GradeMetric(
            label: '学分',
            value: credits.toStringAsFixed(1),
            icon: Icons.workspace_premium_outlined,
          ),
          _GradeMetric(
            label: '平均绩点',
            value: average == null ? '—' : average.toStringAsFixed(2),
            icon: Icons.insights_outlined,
          ),
        ],
      ),
      const SizedBox(height: 12),
      Text(
        '${rows.length} 门课程 · ${activeSemester ?? '全部学期'}',
        style: theme.textTheme.bodySmall?.copyWith(
          color: scheme.onSurfaceVariant,
        ),
      ),
      const SizedBox(height: 10),
      if (rows.isEmpty)
        const _WorkspaceSectionEmptyBanner(
          icon: Icons.search_off_outlined,
          title: '没有匹配的成绩',
        )
      else
        for (var i = 0; i < rows.length; i++) ...[
          if (i > 0) const SizedBox(height: 7),
          Builder(
            builder: (context) {
              final row = rows[i];
              final color = _gradeColor(context, row.grade);
              return ThudoSurface(
                padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
                child: Row(
                  children: [
                    DecoratedBox(
                      decoration: BoxDecoration(
                        color: color.withValues(alpha: 0.13),
                        borderRadius: ThudoRadius.medium,
                      ),
                      child: SizedBox(
                        width: 50,
                        height: 44,
                        child: Center(
                          child: Text(
                            row.grade,
                            style: theme.textTheme.titleLarge?.copyWith(
                              color: color,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            row.courseName,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.titleMedium,
                          ),
                          const SizedBox(height: 5),
                          Text(
                            '${row.semester} · ${_formatCredit(row.credit)} 学分 · 绩点 ${row.gradePoint?.toStringAsFixed(2) ?? '—'}',
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ],
    ]);
    return widgets;
  }

  Widget _buildBody(BuildContext context) {
    if (_allLoading) {
      return const SingleChildScrollView(
        padding: EdgeInsets.only(bottom: 16),
        child: ThudoGaugeWorkspaceSkeleton(listCount: 4),
      );
    }
    if (_allSessionExpired) {
      final message =
          _grades.error ?? _exams.error ?? '教务服务会话已过期，请重新建立';
      return ServiceActionErrorView(
        message: message,
        sessionExpired: true,
        onRetry: _refreshAll,
        onLogin: () => recoverServiceSession(context, widget.recover),
      );
    }
    return RefreshIndicator(
      onRefresh: _refreshAll,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.only(bottom: 16),
        children: [
          if (widget.canReadExams) ...[
            _buildExamsSection(context),
            if (widget.canReadGrades) const SizedBox(height: 12),
          ],
          if (widget.canReadGrades) ..._buildGradesWidgets(context),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ServiceFeatureFrame(
      title: const Text('教务系统'),
      content: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ThudoFixedProgressSlot(
            active: _anyRefreshing && _hasAnyDisplayable,
            height: 2,
          ),
          Expanded(child: _buildBody(context)),
        ],
      ),
      actions: [
        if (_hasAnyDisplayable)
          ThudoButton(
            variant: FButtonVariant.ghost,
            size: FButtonSizeVariant.sm,
            onPress: _anyInFlight ? null : _refreshAll,
            prefix: _anyRefreshing
                ? const ThudoActivityIndicator(size: 16, label: '正在更新')
                : const Icon(Icons.refresh, size: 16),
            child: Text(_anyRefreshing ? '正在更新' : '刷新'),
          ),
        ServiceCloseButton(enabled: !_allLoading),
      ],
    );
  }
}

class _GradeMetric extends StatelessWidget {
  const _GradeMetric({
    required this.label,
    required this.value,
    required this.icon,
  });

  final String label;
  final String value;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLow,
        borderRadius: ThudoRadius.medium,
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 10, 16, 10),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 19, color: scheme.primary),
            const SizedBox(width: 9),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: Theme.of(context).textTheme.labelSmall),
                const SizedBox(height: 2),
                Text(value, style: Theme.of(context).textTheme.titleMedium),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

String _formatCredit(double credit) {
  return credit == credit.roundToDouble()
      ? credit.toInt().toString()
      : credit.toStringAsFixed(1);
}

Color _gradeColor(BuildContext context, String grade) {
  final scheme = Theme.of(context).colorScheme;
  final normalized = grade.trim().toUpperCase();
  if (normalized == 'F' || normalized == 'D' || normalized == 'W') {
    return scheme.error;
  }
  if (normalized == 'A+' || normalized == 'A') return scheme.primary;
  if (normalized == 'P' || normalized == 'EX') {
    return ThudoThemeExtension.of(context).success;
  }
  return scheme.tertiary;
}



class _WorkspaceSchedule extends ConsumerWidget {
  const _WorkspaceSchedule({required this.gateway, required this.recover});

  final CampusRuntimeGateway gateway;
  final VoidCallback recover;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (gateway case final SemesterScheduleRuntimeGateway schedule) {
      return SemesterSchedulePage(
        gateway: schedule,
        onSessionExpired: recover,
        onReportLoaded: (report) => ref
            .read(thudoWidgetCoordinatorProvider.notifier)
            .recordSemesterSchedule(report),
        onChanged: () => unawaited(
          ref.read(overviewProvider.notifier).refresh(force: false),
        ),
        onOpenLearnCourse: (event, section) => unawaited(
          _openLearnCourseLink(
            ref,
            title: event.title,
            courseId: event.courseId,
            section: section,
          ),
        ),
        onOpenExams: () => unawaited(
          _openCampusWorkspace(
            ref,
            'registrar',
            initialFeature: 'read_exams',
          ),
        ),
      );
    }
    return const Center(child: Text('学期课表暂时无法使用，请更新应用后重试'));
  }
}

Widget _buildScheduleWorkspace(WidgetRef ref, {bool embedded = false}) =>
    ServicePageHost(
      title: const Text('课表'),
      showBack: !embedded,
      child: _WorkspaceRuntime(
        future: ref.read(campusRuntimeProvider.future),
        builder: (gateway) => _WorkspaceSchedule(
          gateway: gateway,
          recover: () {
            final username = ref.read(campusAuthProvider).value?.username;
            _rememberCampusDestination(ref, 'schedule', null, username);
            const ThudoApp()._returnToAuthenticationFlow(ref);
          },
        ),
      ),
    );

Future<void> _openTodosWorkspace(WidgetRef ref) async {
  final context = ThudoApp._navigatorKey.currentContext;
  if (context == null) return;
  await Navigator.of(context).push<void>(
    MaterialPageRoute<void>(
      builder: (_) => CampusTodosPage(
        onLogin: () => const ThudoApp()._returnToAuthenticationFlow(ref),
        onHomeworkTap: (item) => unawaited(_openHomeworkTodoLink(ref, item)),
      ),
    ),
  );
}

LearnCourse? _matchLearnCourse(
  List<LearnCourse> courses, {
  required String title,
  String? courseId,
}) {
  final targetId = courseId?.trim();
  if (targetId != null && targetId.isNotEmpty) {
    for (final course in courses) {
      if (course.courseId.trim() == targetId) {
        return course;
      }
    }
  }
  final normalizedTarget = normalizeCourseTitle(title);
  if (normalizedTarget.isEmpty) return null;
  for (final course in courses) {
    if (normalizeCourseTitle(course.title) == normalizedTarget) {
      return course;
    }
  }
  for (final course in courses) {
    final candidate = normalizeCourseTitle(course.title);
    if (candidate.isEmpty) continue;
    if (candidate.contains(normalizedTarget) ||
        normalizedTarget.contains(candidate)) {
      return course;
    }
  }
  return null;
}

Future<void> _openLearnCourseLink(
  WidgetRef ref, {
  required String title,
  String? courseId,
  required String section,
}) async {
  final context = ThudoApp._navigatorKey.currentContext;
  if (context == null) return;
  CampusRuntimeGateway gateway;
  try {
    gateway = await ref.read(campusRuntimeProvider.future);
  } on Object {
    await _openCampusWorkspace(ref, 'learn');
    return;
  }
  if (!context.mounted) return;
  if (gateway is! LearnAnnouncementsRuntimeGateway) {
    await _openCampusWorkspace(ref, 'learn');
    return;
  }

  LearnCourse? matched;
  try {
    LearnCourseList? list;
    if (gateway case final SwrPolicyRuntimeGateway swr) {
      try {
        list = validateLearnCourseList(
          await swr.loadLearnCoursesWithPolicy(RuntimeReadPolicy.cacheOnly),
        );
      } on Object {
        list = null;
      }
    }
    if (list == null || list.courses.isEmpty) {
      final raw = gateway is LearnCourseListRuntimeGateway
          ? await (gateway as LearnCourseListRuntimeGateway)
                .loadLearnCourseList()
          : learnCourseListFromLegacy(
              await (gateway as LearnAnnouncementsRuntimeGateway)
                  .loadLearnCourses(),
            );
      list = validateLearnCourseList(raw);
    }
    matched = _matchLearnCourse(
      list.courses,
      title: title,
      courseId: courseId,
    );
  } on Object {
    matched = null;
  }

  if (!context.mounted) return;
  if (matched == null) {
    await _openCampusWorkspace(ref, 'learn');
    return;
  }

  void recover() {
    final username = ref.read(campusAuthProvider).value?.username;
    _rememberCampusDestination(ref, 'learn', null, username);
    const ThudoApp()._returnToAuthenticationFlow(ref);
  }

  void onError(Object _) {
    ref.invalidate(serviceCatalogRepositoryProvider);
  }

  final initialTab = switch (section) {
    'homework' => LearnCourseDetailTab.homework,
    'files' => LearnCourseDetailTab.files,
    'discussions' => LearnCourseDetailTab.discussions,
    _ => LearnCourseDetailTab.announcements,
  };
  await _openLearnCourseDetailPage(
    context: context,
    course: matched,
    gateway: gateway,
    onSessionExpired: recover,
    onRequestError: onError,
    initialTab: initialTab,
  );
}

Future<void> _openTodayCourseLink(WidgetRef ref, Course course) async {
  if (course.isExam) {
    await _openCampusWorkspace(ref, 'registrar', initialFeature: 'read_exams');
    return;
  }
  await _openLearnCourseLink(
    ref,
    title: course.title,
    courseId: course.courseId,
    section: 'announcements',
  );
}

Future<void> _openHomeworkTodoLink(WidgetRef ref, TodoItem item) async {
  final courseTitle = extractCourseTitleFromTodoDescription(item.description);
  if (courseTitle == null) {
    await _openCampusWorkspace(ref, 'learn');
    return;
  }
  await _openLearnCourseLink(
    ref,
    title: courseTitle,
    section: 'homework',
  );
}


/// Library seat workspace view with native booking, cancellation, reservation
/// listing, and socket status reporting wired to
/// [LibrarySeatActionsRuntimeGateway].
class WorkspaceLibrarySeatView extends StatefulWidget {
  const WorkspaceLibrarySeatView({
    super.key,
    required this.runtimeFuture,
    required this.onSessionChanged,
    required this.onSessionExpired,
  });

  final Future<CampusReadRuntimeGateway> runtimeFuture;
  final VoidCallback onSessionChanged;
  final VoidCallback onSessionExpired;

  @override
  State<WorkspaceLibrarySeatView> createState() =>
      _WorkspaceLibrarySeatViewState();
}

class _WorkspaceLibrarySeatViewState extends State<WorkspaceLibrarySeatView> {
  CampusReadRuntimeGateway? _runtime;
  LibraryDirectoryResultRuntimeGateway? _directoryGateway;
  LibrarySeatDirectoryRuntimeGateway? _seatDirectoryGateway;
  LibraryAreaTreeResult? _areaResult;
  LibraryDaySegmentsResult? _segmentResult;
  List<_LibraryAreaChoice> _libraries = const [];
  _LibraryAreaChoice? _selectedLibrary;
  List<_LibraryAreaChoice> _floors = const [];
  _LibraryAreaChoice? _selectedFloor;
  int _dayOffset = 0;
  List<_LibraryAreaChoice> _choices = const [];
  _LibraryAreaChoice? _selectedArea;
  List<LibraryDaySegment> _segments = const [];
  LibraryDaySegment? _selectedSegment;
  LibrarySeatAvailability? _availability;
  LibrarySeatBrowseResult? _seatResult;
  LibrarySocketStatuses? _socketStatuses;
  var _socketsLoading = false;
  String? _socketsError;
  String? _errorMessage;
  String _errorScope = 'area';
  var _areaResponseReceived = false;
  var _segmentResponseReceived = false;
  var _isBusy = false;

  LibrarySeatActionsRuntimeGateway? get _actionsGateway =>
      _runtime is LibrarySeatActionsRuntimeGateway
      ? _runtime as LibrarySeatActionsRuntimeGateway
      : null;

  @override
  void initState() {
    super.initState();
    Future<void>.microtask(_initialize);
  }

  Future<void> _initialize() async {
    if (_isBusy) return;
    setState(() {
      _isBusy = true;
      _directoryGateway = null;
      _seatDirectoryGateway = null;
      _areaResult = null;
      _segmentResult = null;
      _libraries = const [];
      _selectedLibrary = null;
      _floors = const [];
      _selectedFloor = null;
      _choices = const [];
      _selectedArea = null;
      _segments = const [];
      _selectedSegment = null;
      _availability = null;
      _seatResult = null;
      _socketStatuses = null;
      _socketsLoading = false;
      _socketsError = null;
      _errorMessage = null;
      _areaResponseReceived = false;
      _segmentResponseReceived = false;
      _errorScope = 'area';
    });
    try {
      _runtime ??= await widget.runtimeFuture;
      final runtime = _runtime!;
      final sourceAware = runtime is LibraryDirectoryResultRuntimeGateway
          ? runtime as LibraryDirectoryResultRuntimeGateway
          : null;
      final swr = runtime is SwrPolicyRuntimeGateway
          ? runtime as SwrPolicyRuntimeGateway
          : null;
      LibraryAreaTreeResult? cachedAreaResult;
      if (swr != null) {
        try {
          cachedAreaResult = validateLibraryAreaTreeResult(
            await swr.loadLibraryAreaTreeWithPolicy(
              RuntimeReadPolicy.cacheOnly,
            ),
          );
        } on Object {
          cachedAreaResult = null;
        }
      }
      final useFreshCachedAreas =
          cachedAreaResult != null &&
          !ServiceRefreshCoordinator.instance.shouldRevalidateCached(
            'library',
            status: cachedAreaResult.status,
            generatedAt: cachedAreaResult.generatedAt,
          );
      final areaResult = useFreshCachedAreas
          ? cachedAreaResult
          : (sourceAware == null
                ? null
                : validateLibraryAreaTreeResult(
                    await sourceAware.loadLibraryAreaTreeResult(),
                  ));
      final areas =
          areaResult?.areas ?? (await runtime.loadLibraryAreaTree()).areas;
      final hierarchy = runtime is LibrarySeatDirectoryRuntimeGateway
          ? runtime as LibrarySeatDirectoryRuntimeGateway
          : null;
      final choices = hierarchy == null
          ? _flattenLibraryAreaChoices(areas)
          : _directLibraryAreaChoices(areas);
      if (!mounted) return;
      setState(() {
        _directoryGateway = sourceAware;
        _seatDirectoryGateway = hierarchy;
        _areaResult = areaResult;
        if (hierarchy == null) {
          _choices = List<_LibraryAreaChoice>.unmodifiable(choices);
          _selectedArea = choices.isEmpty ? null : choices.first;
        } else {
          _libraries = List<_LibraryAreaChoice>.unmodifiable(choices);
          _selectedLibrary = choices.isEmpty ? null : choices.first;
        }
        _areaResponseReceived = true;
      });
      if (choices.isEmpty) return;

      if (hierarchy == null) {
        try {
          final areaId = choices.first.area.id;
          final segmentResult = sourceAware == null
              ? null
              : validateLibraryDaySegmentsResult(
                  await sourceAware.loadLibraryDaySegmentsResult(
                    sectionId: areaId,
                  ),
                  areaId,
                );
          final segments =
              segmentResult?.segments ??
              (await runtime.loadLibraryDaySegments(
                sectionId: areaId,
              )).segments;
          if (!mounted) return;
          setState(() {
            _segmentResult = segmentResult;
            _segments = List<LibraryDaySegment>.unmodifiable(segments);
            _selectedSegment = segments.isEmpty ? null : segments.first;
            _segmentResponseReceived = true;
            _errorScope = 'segments';
            _errorMessage = null;
          });
        } on Object catch (error) {
          if (mounted) {
            setState(() {
              _errorScope = 'segments';
              _errorMessage = runtimeErrorMessage(error);
            });
            widget.onSessionChanged();
          }
        }
      }
    } on Object catch (error) {
      if (mounted) {
        setState(() {
          _errorScope = 'area';
          _errorMessage = runtimeErrorMessage(error);
        });
        widget.onSessionChanged();
      }
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
    if (mounted &&
        _errorMessage == null &&
        _seatDirectoryGateway != null &&
        _selectedLibrary != null) {
      await _loadFloors();
      return;
    }
    if (mounted && _errorMessage == null && _selectedSegment != null) {
      await _loadSeats();
    }
  }

  Future<void> _loadFloors() async {
    final gateway = _seatDirectoryGateway;
    final library = _selectedLibrary;
    if (_isBusy || gateway == null || library == null) return;
    setState(() {
      _isBusy = true;
      _floors = const [];
      _selectedFloor = null;
      _choices = const [];
      _selectedArea = null;
      _segments = const [];
      _selectedSegment = null;
      _segmentResult = null;
      _segmentResponseReceived = false;
      _errorMessage = null;
      _errorScope = 'floor';
    });
    try {
      final result = await gateway.loadLibraryFloors(
        libraryId: library.area.id,
      );
      final floors = _directLibraryAreaChoices(result.areas);
      if (!mounted) return;
      setState(() {
        _floors = List<_LibraryAreaChoice>.unmodifiable(floors);
        _selectedFloor = floors.firstOrNull;
        if (floors.isEmpty) {
          _availability = null;
          _seatResult = null;
        }
      });
    } on Object catch (error) {
      if (mounted) {
        setState(() => _errorMessage = runtimeErrorMessage(error));
        widget.onSessionChanged();
      }
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
    if (mounted && _errorMessage == null && _selectedFloor != null) {
      await _loadSections();
    }
  }

  Future<void> _loadSections() async {
    final gateway = _seatDirectoryGateway;
    final floor = _selectedFloor;
    if (_isBusy || gateway == null || floor == null) return;
    setState(() {
      _isBusy = true;
      _choices = const [];
      _selectedArea = null;
      _segments = const [];
      _selectedSegment = null;
      _segmentResult = null;
      _segmentResponseReceived = false;
      _errorMessage = null;
      _errorScope = 'section';
    });
    try {
      final result = await gateway.loadLibrarySectionsForDay(
        floorId: floor.area.id,
        dayOffset: _dayOffset,
      );
      final sections = _flattenLibraryAreaChoices(result.areas);
      if (!mounted) return;
      setState(() {
        _choices = List<_LibraryAreaChoice>.unmodifiable(sections);
        _selectedArea = sections.firstOrNull;
        if (sections.isEmpty) {
          _availability = null;
          _seatResult = null;
        }
      });
    } on Object catch (error) {
      if (mounted) {
        setState(() => _errorMessage = runtimeErrorMessage(error));
        widget.onSessionChanged();
      }
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
    if (mounted && _errorMessage == null && _selectedArea != null) {
      await _loadSegments();
    }
  }

  Future<void> _loadSegments() async {
    final runtime = _runtime;
    final area = _selectedArea;
    if (_isBusy || runtime == null || area == null) return;
    setState(() {
      _isBusy = true;
      _segments = const [];
      _selectedSegment = null;
      _segmentResult = null;
      _segmentResponseReceived = false;
      _errorMessage = null;
    });
    try {
      final sourceAware = _directoryGateway;
      final hierarchy = _seatDirectoryGateway;
      final segmentResult = hierarchy != null
          ? validateLibraryDaySegmentsResult(
              await hierarchy.loadLibraryDaySegmentsForDayResult(
                sectionId: area.area.id,
                dayOffset: _dayOffset,
              ),
              area.area.id,
            )
          : sourceAware == null
          ? null
          : validateLibraryDaySegmentsResult(
              await sourceAware.loadLibraryDaySegmentsResult(
                sectionId: area.area.id,
              ),
              area.area.id,
            );
      final segments =
          segmentResult?.segments ??
          (await runtime.loadLibraryDaySegments(
            sectionId: area.area.id,
          )).segments;
      if (mounted) {
        setState(() {
          _segmentResult = segmentResult;
          _segments = List<LibraryDaySegment>.unmodifiable(segments);
          _selectedSegment = segments.isEmpty ? null : segments.first;
          if (segments.isEmpty) {
            _availability = null;
            _seatResult = null;
          }
          _segmentResponseReceived = true;
          _errorScope = 'segments';
        });
      }
    } on Object catch (error) {
      if (mounted) {
        setState(() {
          _errorScope = 'segments';
          _errorMessage = runtimeErrorMessage(error);
        });
        widget.onSessionChanged();
      }
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
    if (mounted && _errorMessage == null && _selectedSegment != null) {
      await _loadSeats();
    }
  }

  Future<void> _loadSeats() async {
    final runtime = _runtime;
    final area = _selectedArea;
    final segment = _selectedSegment;
    if (_isBusy || runtime == null || area == null || segment == null) {
      if (segment == null && mounted) {
        setState(() => _errorMessage = '请先等待可用时间段返回');
      }
      return;
    }
    setState(() {
      _isBusy = true;
      _socketsError = null;
      _errorScope = 'seats';
      _errorMessage = null;
    });
    var seatsLoaded = false;
    try {
      if (runtime is LibrarySeatBrowseRuntimeGateway) {
        final result = await (runtime as LibrarySeatBrowseRuntimeGateway)
            .loadLibrarySeatsWithSockets(
              areaId: area.area.id,
              segmentId: segment.id,
              day: segment.day,
              startTime: segment.startTime,
              endTime: segment.endTime,
            );
        if (mounted) {
          setState(() {
            _seatResult = result;
            _availability = null;
          });
          seatsLoaded = true;
        }
      } else {
        final result = await runtime.loadLibrarySeats(
          areaId: area.area.id,
          segmentId: segment.id,
          day: segment.day,
          startTime: segment.startTime,
          endTime: segment.endTime,
        );
        if (mounted) {
          setState(() {
            _availability = result;
            _seatResult = null;
          });
          seatsLoaded = true;
        }
      }
    } on Object catch (error) {
      if (mounted) {
        setState(() => _errorMessage = runtimeErrorMessage(error));
        widget.onSessionChanged();
      }
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
    if (mounted && seatsLoaded) {
      await _loadSocketStatuses(silentError: true);
    }
  }

  Future<void> _loadSocketStatuses({bool silentError = false}) async {
    final runtime = _runtime;
    final area = _selectedArea;
    if (_socketsLoading || runtime == null || area == null) return;
    setState(() {
      _socketsLoading = true;
      if (!silentError) _socketsError = null;
    });
    try {
      final statuses = await runtime.loadLibrarySocketStatus(
        sectionId: area.area.id,
      );
      if (!mounted || _selectedArea?.area.id != area.area.id) return;
      setState(() {
        _socketStatuses = statuses;
        _socketsError = null;
      });
    } on Object catch (error) {
      if (!mounted) return;
      if (!silentError) {
        setState(() => _socketsError = runtimeErrorMessage(error));
      }
    } finally {
      if (mounted) setState(() => _socketsLoading = false);
    }
  }

  Future<void> _retry() {
    if (_errorScope == 'area' || !_areaResponseReceived) {
      return _initialize();
    }
    if (_errorScope == 'floor') return _loadFloors();
    if (_errorScope == 'section') return _loadSections();
    if (_errorScope == 'segments' || !_segmentResponseReceived) {
      return _loadSegments();
    }
    return _loadSeats();
  }

  Future<void> _bookSeat(BigInt seatId, String seatName) async {
    final actions = _actionsGateway;
    final area = _selectedArea;
    final segment = _selectedSegment;
    if (actions == null || area == null || segment == null) {
      throw StateError('请先选择有效区域与开放时段');
    }
    final status = await actions.bookLibrarySeat(
      sectionId: area.area.id,
      segmentId: segment.id,
      seatId: seatId,
    );
    if (status.error != null && status.error!.trim().isNotEmpty) {
      throw StateError(status.error!.trim());
    }
    if (mounted) {
      unawaited(_loadSeats());
    }
  }

  Future<void> _reportSocket(
    BigInt seatId,
    String seatName,
    bool isAvailable,
  ) async {
    final actions = _actionsGateway;
    final area = _selectedArea;
    if (actions == null || area == null) {
      throw StateError('请先选择有效区域');
    }
    final status = await actions.setLibrarySocketState(
      sectionId: area.area.id,
      seatId: seatId,
      isAvailable: isAvailable,
    );
    if (status.error != null && status.error!.trim().isNotEmpty) {
      throw StateError(status.error!.trim());
    }
    if (mounted) {
      unawaited(_loadSeats());
    }
  }

  void _openMyReservations() {
    final actions = _actionsGateway;
    if (actions == null) return;
    unawaited(
      showThudoDialog<void>(
        context: context,
        builder: (_) => _LibraryMyReservationsDialog(
          actionsGateway: actions,
          onChanged: () {
            if (mounted && _selectedSegment != null) {
              unawaited(_loadSeats());
            }
          },
        ),
      ),
    );
  }

  List<Widget> _seatDirectorySelectors() {
    if (_seatDirectoryGateway == null || _libraries.isEmpty) return const [];
    return [
      ThudoSelect<_LibraryAreaChoice>(
        key: ValueKey('ws-library-${_selectedLibrary?.area.id}'),
        label: '图书馆',
        value: _selectedLibrary,
        enabled: !_isBusy,
        options: [
          for (final choice in _libraries)
            ThudoSelectOption(value: choice, label: choice.label),
        ],
        onChanged: _isBusy
            ? null
            : (value) {
                if (value == null) return;
                setState(() => _selectedLibrary = value);
                unawaited(_loadFloors());
              },
      ),
      ThudoSelect<_LibraryAreaChoice>(
        key: ValueKey(
          'ws-floor-${_selectedLibrary?.area.id}-${_selectedFloor?.area.id}',
        ),
        label: '楼层',
        value: _selectedFloor,
        enabled: !_isBusy && _floors.isNotEmpty,
        options: [
          for (final choice in _floors)
            ThudoSelectOption(value: choice, label: choice.label),
        ],
        onChanged: _isBusy || _floors.isEmpty
            ? null
            : (value) {
                if (value == null) return;
                setState(() => _selectedFloor = value);
                unawaited(_loadSections());
              },
      ),
      ThudoSelect<int>(
        key: ValueKey('ws-library-day-$_dayOffset'),
        label: '日期',
        value: _dayOffset,
        enabled: !_isBusy,
        options: const [
          ThudoSelectOption(value: 0, label: '今天'),
          ThudoSelectOption(value: 1, label: '明天'),
        ],
        onChanged: _isBusy
            ? null
            : (value) {
                if (value == null || value == _dayOffset) return;
                setState(() => _dayOffset = value);
                unawaited(_loadSections());
              },
      ),
    ];
  }

  String _socketStatusSummaryText() {
    if (_socketsLoading) return '正在读取插座状态…';
    if (_socketsError != null) return '插座状态读取失败：$_socketsError';
    final records = _socketStatuses?.records;
    if (records != null) {
      if (records.isEmpty) return '插座状态：当前区域暂无已上报插座记录';
      final available = records
          .where((r) => r.status == LibrarySocketState.available)
          .length;
      final unavailable = records
          .where((r) => r.status == LibrarySocketState.unavailable)
          .length;
      return '插座状态：可用 $available · 不可用 $unavailable（共 ${records.length} 条记录）';
    }
    final seats = _seatResult?.seats;
    if (seats != null && seats.isNotEmpty) {
      final available = seats
          .where((s) => s.socketStatus == LibrarySocketState.available)
          .length;
      final unavailable = seats
          .where((s) => s.socketStatus == LibrarySocketState.unavailable)
          .length;
      if (available > 0 || unavailable > 0) {
        return '插座状态：可用 $available · 不可用 $unavailable';
      }
    }
    return '插座状态：点击右侧刷新读取当前区域插座信息';
  }

  @override
  Widget build(BuildContext context) {
    final summaryParts = <String>[
      if (_selectedLibrary != null) _selectedLibrary!.label,
      if (_selectedFloor != null) _selectedFloor!.label,
      if (_selectedArea != null) _selectedArea!.label,
      if (_selectedSegment != null)
        '${_selectedSegment!.day} ${_selectedSegment!.startTime}–${_selectedSegment!.endTime}',
    ];
    final summary = summaryParts.join(' · ');
    final filters = <Widget>[
      ..._seatDirectorySelectors(),
      if (_choices.isNotEmpty)
        ThudoSelect<_LibraryAreaChoice>(
          key: ValueKey('ws-area-${_selectedArea?.area.id}'),
          label: '区域',
          value: _selectedArea,
          enabled: !_isBusy,
          options: [
            for (final choice in _choices)
              ThudoSelectOption(value: choice, label: choice.label),
          ],
          onChanged: _isBusy
              ? null
              : (value) {
                  if (value == null) return;
                  setState(() => _selectedArea = value);
                  unawaited(_loadSegments());
                },
        ),
      if (_segments.isNotEmpty)
        ThudoSelect<LibraryDaySegment>(
          key: ValueKey('ws-segment-${_selectedSegment?.id}'),
          label: '开放时段',
          value: _selectedSegment,
          enabled: !_isBusy,
          options: [
            for (final segment in _segments)
              ThudoSelectOption(
                value: segment,
                label: '${segment.startTime}–${segment.endTime}',
              ),
          ],
          onChanged: _isBusy
              ? null
              : (value) {
                  if (value == null) return;
                  setState(() => _selectedSegment = value);
                  unawaited(_loadSeats());
                },
        ),
    ];

    final message = _errorMessage ??
        (!_isBusy && _areaResponseReceived && _choices.isEmpty
            ? '当前没有可预约的图书馆区域'
            : !_isBusy && _segmentResponseReceived && _segments.isEmpty
            ? '当前区域暂无开放预约时段'
            : null);

    return ServiceFeatureFrame(
      title: const Text('图书馆座位'),
      content: SizedBox(
        width: 800,
        height: 580,
        child: Column(
          children: [
            if (_areaResult case final value?)
              _WorkspaceProvenanceNotice(
                source: value.source,
                status: value.status,
                prefix: '区域目录',
                generatedAt: value.generatedAt,
                error: value.error,
              ),
            if (_segmentResult case final value?)
              _WorkspaceProvenanceNotice(
                source: value.source,
                status: value.status,
                prefix: '开放时段',
                generatedAt: value.generatedAt,
                error: value.error,
              ),
            if (_selectedArea != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(
                  key: const ValueKey('library-socket-status-bar'),
                  children: [
                    Icon(
                      Icons.power_outlined,
                      size: 16,
                      color: Theme.of(context).colorScheme.primary,
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        _socketStatusSummaryText(),
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: _socketsError != null
                              ? Theme.of(context).colorScheme.error
                              : Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                    ThudoButton(
                      key: const ValueKey('library-socket-refresh'),
                      variant: FButtonVariant.ghost,
                      size: FButtonSizeVariant.sm,
                      onPress: _socketsLoading || _isBusy
                          ? null
                          : () => _loadSocketStatuses(),
                      prefix: const Icon(Icons.refresh_rounded, size: 15),
                      child: const Text('刷新插座'),
                    ),
                  ],
                ),
              ),
            Expanded(
              child: LibrarySeatBrowser(
                summary: summary,
                filters: filters,
                availability: _availability,
                result: _seatResult,
                loading: _isBusy,
                message: message,
                onRetry: _errorMessage == null ? null : _retry,
                onRefresh: _selectedSegment == null ? _retry : _loadSeats,
                onBookSeat:
                    _actionsGateway != null &&
                        _selectedArea != null &&
                        _selectedSegment != null
                    ? _bookSeat
                    : null,
                onReportSocket:
                    _actionsGateway != null && _selectedArea != null
                    ? _reportSocket
                    : null,
                onOpenMyReservations: _actionsGateway != null
                    ? _openMyReservations
                    : null,
              ),
            ),
          ],
        ),
      ),
      actions: [
        if (isServiceSessionProblem(_errorMessage ?? ''))
          ThudoButton(
            variant: FButtonVariant.ghost,
            size: FButtonSizeVariant.sm,
            onPress: _isBusy
                ? null
                : () => recoverServiceSession(context, widget.onSessionExpired),
            child: const Text('登录'),
          ),
        ThudoIconButton(
          tooltip: '刷新座位',
          onPressed: _isBusy
              ? null
              : _selectedSegment == null
              ? _retry
              : _loadSeats,
          icon: const Icon(Icons.refresh),
        ),
        const ServiceCloseButton(),
      ],
    );
  }
}

class _LibraryMyReservationsDialog extends StatefulWidget {
  const _LibraryMyReservationsDialog({
    required this.actionsGateway,
    required this.onChanged,
  });

  final LibrarySeatActionsRuntimeGateway actionsGateway;
  final VoidCallback onChanged;

  @override
  State<_LibraryMyReservationsDialog> createState() =>
      _LibraryMyReservationsDialogState();
}

class _LibraryMyReservationsDialogState
    extends State<_LibraryMyReservationsDialog> {
  LibraryReservations? _reservations;
  String? _error;
  bool _loading = true;
  String? _cancellingSelector;

  @override
  void initState() {
    super.initState();
    Future<void>.microtask(_load);
  }

  Future<void> _load() async {
    if (!mounted) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final result = await widget.actionsGateway.loadLibraryReservations();
      if (!mounted) return;
      setState(() {
        _reservations = result;
        _loading = false;
      });
    } on Object catch (error) {
      if (!mounted) return;
      setState(() {
        _error = runtimeErrorMessage(error);
        _loading = false;
      });
    }
  }

  Future<void> _confirmCancelReservation(LibraryReservation item) async {
    final selector = item.selector?.trim();
    if (selector == null || selector.isEmpty || _cancellingSelector != null) {
      return;
    }
    final confirmed = await showThudoDialog<bool>(
      context: context,
      builder: (dialogContext) => ThudoDialog(
        title: const Text('确认取消预约'),
        body: Text(
          '确定要取消「${item.position}」（${item.time}）的座位预约吗？取消后该时段座位将立即释放。',
        ),
        actions: [
          ThudoButton(
            variant: FButtonVariant.ghost,
            size: FButtonSizeVariant.sm,
            onPress: () => Navigator.of(dialogContext).pop(false),
            child: const Text('保留预约'),
          ),
          ThudoButton(
            key: const ValueKey('library-reservation-cancel-confirm'),
            variant: FButtonVariant.destructive,
            size: FButtonSizeVariant.sm,
            onPress: () => Navigator.of(dialogContext).pop(true),
            child: const Text('确认取消'),
          ),
        ],
      ),
    );
    if (confirmed == true && mounted) {
      await _cancelReservation(item);
    }
  }

  Future<void> _cancelReservation(LibraryReservation item) async {
    final selector = item.selector?.trim();
    if (selector == null || selector.isEmpty || _cancellingSelector != null) {
      return;
    }
    setState(() {
      _cancellingSelector = selector;
      _error = null;
    });
    try {
      final status = await widget.actionsGateway.cancelLibraryBooking(
        selector: selector,
      );
      if (status.error != null && status.error!.trim().isNotEmpty) {
        throw StateError(status.error!.trim());
      }
      if (!mounted) return;
      setState(() => _cancellingSelector = null);
      widget.onChanged();
      showThudoToast(context, '已取消 ${item.position} 预约');
      await _load();
    } on Object catch (error) {
      if (!mounted) return;
      setState(() {
        _cancellingSelector = null;
        _error = runtimeErrorMessage(error);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final items = _reservations?.reservations ?? const [];
    return ThudoDialog(
      title: const Text('我的座位预约'),
      body: SizedBox(
        width: 480,
        height: 360,
        child: _loading && _reservations == null
            ? const SingleChildScrollView(
                child: ThudoListSkeleton(itemCount: 3, dense: true),
              )
            : Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  ThudoFixedProgressSlot(
                    active: _loading && _reservations != null,
                    height: 2,
                  ),
                  if (_error != null) ...[
                    const SizedBox(height: 6),
                    Text(
                      _error!,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                    const SizedBox(height: 10),
                  ],
                  Expanded(
                    child: items.isEmpty
                        ? const Center(child: Text('暂无座位预约记录'))
                        : ListView.separated(
                            itemCount: items.length,
                            separatorBuilder: (_, _) =>
                                const SizedBox(height: 10),
                            itemBuilder: (context, index) {
                              final item = items[index];
                              final selector = item.selector?.trim();
                              final canCancel =
                                  selector != null && selector.isNotEmpty;
                              final isCancelling =
                                  _cancellingSelector == selector;
                              return ThudoSurface(
                                tone: ThudoSurfaceTone.subtle,
                                padding: const EdgeInsets.all(12),
                                child: Row(
                                  crossAxisAlignment: CrossAxisAlignment.center,
                                  children: [
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            item.position,
                                            style: Theme.of(context)
                                                .textTheme
                                                .titleSmall
                                                ?.copyWith(
                                                  fontWeight: FontWeight.w600,
                                                ),
                                          ),
                                          const SizedBox(height: 4),
                                          Text(
                                            item.time,
                                            style: Theme.of(
                                              context,
                                            ).textTheme.bodySmall,
                                          ),
                                          const SizedBox(height: 2),
                                          Text(
                                            '状态：${item.status}',
                                            style: Theme.of(
                                              context,
                                            ).textTheme.labelSmall,
                                          ),
                                        ],
                                      ),
                                    ),
                                    if (canCancel)
                                      ThudoButton(
                                        key: ValueKey(
                                          'library-reservation-cancel-$selector',
                                        ),
                                        variant: FButtonVariant.ghost,
                                        size: FButtonSizeVariant.sm,
                                        onPress: _cancellingSelector != null
                                            ? null
                                            : () => unawaited(
                                                _confirmCancelReservation(item),
                                              ),
                                        child: Text(
                                          isCancelling ? '取消中…' : '取消预约',
                                        ),
                                      ),
                                  ],
                                ),
                              );
                            },
                          ),
                  ),
                ],
              ),
      ),
      actions: [
        ThudoButton(
          variant: FButtonVariant.ghost,
          size: FButtonSizeVariant.sm,
          onPress: _loading ? null : _load,
          child: const Text('刷新'),
        ),
        ThudoButton(
          variant: FButtonVariant.primary,
          size: FButtonSizeVariant.sm,
          onPress: () => Navigator.of(context).pop(),
          child: const Text('关闭'),
        ),
      ],
    );
  }
}

/// INFO news workspace view with native favorite and subscription mutations
/// wired to [InfoNewsMutationRuntimeGateway].
class WorkspaceInfoNewsView extends StatefulWidget {
  const WorkspaceInfoNewsView({
    super.key,
    required this.gatewayFuture,
    this.onRequestError,
    required this.onSessionExpired,
  });

  final Future<InfoNewsRuntimeGateway> gatewayFuture;
  final void Function(Object error)? onRequestError;
  final VoidCallback onSessionExpired;

  @override
  State<WorkspaceInfoNewsView> createState() => _WorkspaceInfoNewsViewState();
}

class _WorkspaceInfoNewsViewState extends State<WorkspaceInfoNewsView> {
  static const _listPageSize = 20;

  late final TextEditingController _searchController;
  InfoNewsRuntimeGateway? _gateway;
  InfoNewsPage? _page;
  InfoNewsCatalog? _catalog;
  InfoNewsFavorites? _favorites;
  InfoNewsSubscriptions? _subscriptions;
  InfoNewsPage? _subscriptionPage;
  String? _subscriptionSelector;
  String? _subscriptionTitle;
  int _subscriptionPageNumber = 1;
  _InfoNewsView _view = _InfoNewsView.news;
  String? _personalError;
  String _activeKeyword = '';
  String? _sourceId;
  String? _channelId;
  int _pageNumber = 1;
  String? _errorMessage;
  String? _catalogError;
  var _isBusy = false;
  var _catalogBusy = false;
  var _initialized = false;
  BigInt _linkGeneration = BigInt.zero;
  final Map<String, bool> _favoritedOverrides = <String, bool>{};
  final Set<String> _pendingFavoriteIds = <String>{};

  InfoNewsMutationRuntimeGateway? get _mutationGateway =>
      _gateway is InfoNewsMutationRuntimeGateway
      ? _gateway as InfoNewsMutationRuntimeGateway
      : null;

  bool _isFavorited(InfoNewsItem item) =>
      _favoritedOverrides[item.id] ?? item.favorited;

  @override
  void initState() {
    super.initState();
    _searchController = TextEditingController();
    Future<void>.microtask(_initialize);
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _initialize() async {
    if (_isBusy || _initialized) return;
    setState(() {
      _isBusy = true;
      _page = null;
      _errorMessage = null;
    });
    try {
      _gateway = await widget.gatewayFuture;
      final gateway = _gateway!;
      InfoNewsPage? cachedPage;
      if (gateway is SwrPolicyRuntimeGateway) {
        try {
          cachedPage = validateInfoNewsPage(
            await (gateway as SwrPolicyRuntimeGateway).loadInfoNewsWithPolicy(
              page: 1,
              pageSize: _listPageSize,
              policy: RuntimeReadPolicy.cacheOnly,
            ),
          );
        } on Object {
          cachedPage = null;
        }
      }
      if (!mounted) return;
      if (cachedPage != null) {
        final needsLive = ServiceRefreshCoordinator.instance
            .shouldRevalidateCached(
              'info',
              status: cachedPage.status,
              generatedAt: cachedPage.generatedAt,
            );
        _initialized = true;
        setState(() {
          _page = cachedPage;
          _linkGeneration += BigInt.one;
          _pageNumber = 1;
          _activeKeyword = '';
          _errorMessage = null;
          _isBusy = false;
        });
        unawaited(_loadCatalog());
        if (needsLive) {
          unawaited(
            () async {
              try {
                final live = validateInfoNewsPage(
                  await (gateway as SwrPolicyRuntimeGateway)
                      .loadInfoNewsWithPolicy(
                        page: 1,
                        pageSize: _listPageSize,
                        policy: RuntimeReadPolicy.refresh,
                      ),
                );
                if (!mounted ||
                    _pageNumber != 1 ||
                    _activeKeyword.isNotEmpty ||
                    _sourceId != null ||
                    _channelId != null) {
                  return;
                }
                setState(() {
                  _page = live;
                  _linkGeneration += BigInt.one;
                  _errorMessage = null;
                });
              } on Object {
                // Keep validated cached news visible on background failure.
              }
            }(),
          );
        }
        return;
      }
      final result = validateInfoNewsPage(
        await gateway.loadInfoNews(page: 1, pageSize: _listPageSize),
      );
      if (!mounted) return;
      _initialized = true;
      setState(() {
        _page = result;
        _linkGeneration += BigInt.one;
        _pageNumber = 1;
        _activeKeyword = '';
        _errorMessage = null;
        _isBusy = false;
      });
      unawaited(_loadCatalog());
    } on Object catch (error) {
      widget.onRequestError?.call(error);
      if (!mounted) return;
      setState(() {
        _page = null;
        _errorMessage = _serviceActionErrorMessage(error);
        _isBusy = false;
      });
    }
  }

  Future<void> _loadCatalog() async {
    final gateway = _gateway;
    if (gateway is! InfoNewsCatalogRuntimeGateway || _catalogBusy) return;
    final catalogGateway = gateway as InfoNewsCatalogRuntimeGateway;
    setState(() {
      _catalogBusy = true;
      _catalogError = null;
    });
    try {
      final catalog = validateInfoNewsCatalog(
        await catalogGateway.loadInfoNewsCatalog(),
      );
      if (mounted) {
        setState(() {
          _catalog = catalog;
          // Upstream INFO channel directory endpoint is permanently 404;
          // channels are already derived gracefully from latest news items,
          // so suppress the permanent partial-degradation banner in the UI.
          _catalogError = null;
        });
      }
    } on Object catch (error) {
      widget.onRequestError?.call(error);
      if (mounted) {
        setState(() {
          _catalog = null;
          _catalogError = _serviceActionErrorMessage(error);
        });
      }
    } finally {
      if (mounted) setState(() => _catalogBusy = false);
    }
  }

  Future<void> _loadPage({
    required int page,
    required String keyword,
    bool forceRefresh = false,
  }) async {
    if (_isBusy) return;
    final gateway = _gateway;
    if (gateway == null) {
      await _initialize();
      return;
    }
    final normalizedKeyword = keyword.trim();
    setState(() {
      _isBusy = true;
      _errorMessage = null;
      _pageNumber = page;
      _activeKeyword = normalizedKeyword;
    });
    try {
      final result = validateInfoNewsPage(
        normalizedKeyword.isEmpty
            ? (forceRefresh && gateway is SwrPolicyRuntimeGateway
                  ? await (gateway as SwrPolicyRuntimeGateway)
                        .loadInfoNewsWithPolicy(
                          page: page,
                          pageSize: _listPageSize,
                          sourceId: _sourceId,
                          channelId: _channelId,
                          policy: RuntimeReadPolicy.refresh,
                        )
                  : await gateway.loadInfoNews(
                      page: page,
                      pageSize: _listPageSize,
                      sourceId: _sourceId,
                      channelId: _channelId,
                    ))
            : await gateway.searchInfoNews(
                page: page,
                keyword: normalizedKeyword,
                exactMatch: false,
              ),
      );
      if (!mounted) return;
      setState(() {
        _page = result;
        _linkGeneration += BigInt.one;
        _errorMessage = null;
        _isBusy = false;
      });
    } on Object catch (error) {
      widget.onRequestError?.call(error);
      if (!mounted) return;
      setState(() {
        _errorMessage = _serviceActionErrorMessage(error);
        _isBusy = false;
      });
    }
  }

  Future<void> _loadPersonal(_InfoNewsView view) async {
    if (_isBusy ||
        view == _InfoNewsView.news ||
        view == _InfoNewsView.subscriptionFeed) {
      return;
    }
    final gateway = _gateway;
    if (gateway is! InfoNewsPersonalRuntimeGateway) return;
    final personalGateway = gateway as InfoNewsPersonalRuntimeGateway;
    setState(() {
      _view = view;
      _isBusy = true;
      _personalError = null;
    });
    try {
      if (view == _InfoNewsView.favorites) {
        final result = validateInfoNewsFavorites(
          await personalGateway.loadInfoNewsFavorites(),
        );
        if (mounted) {
          setState(() {
            _favorites = result;
            _linkGeneration += BigInt.one;
          });
        }
      } else {
        final result = validateInfoNewsSubscriptions(
          await personalGateway.loadInfoNewsSubscriptions(),
        );
        if (mounted) setState(() => _subscriptions = result);
      }
    } on Object catch (error) {
      widget.onRequestError?.call(error);
      if (mounted) {
        setState(() => _personalError = _serviceActionErrorMessage(error));
      }
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  Future<void> _loadSubscriptionPage({
    required String selector,
    required String title,
    required int page,
  }) async {
    if (_isBusy) return;
    final gateway = _gateway;
    if (gateway is! InfoNewsPersonalRuntimeGateway) return;
    final personalGateway = gateway as InfoNewsPersonalRuntimeGateway;
    final switchingSelector = _subscriptionSelector != selector;
    setState(() {
      _view = _InfoNewsView.subscriptionFeed;
      _subscriptionSelector = selector;
      _subscriptionTitle = title;
      _subscriptionPageNumber = page;
      if (switchingSelector) _subscriptionPage = null;
      _personalError = null;
      _isBusy = true;
    });
    try {
      final result = validateInfoNewsPage(
        await personalGateway.loadInfoNewsSubscriptionPage(
          selector: selector,
          page: page,
        ),
      );
      if (mounted) {
        setState(() {
          _subscriptionPage = result;
          _linkGeneration += BigInt.one;
        });
      }
    } on Object catch (error) {
      widget.onRequestError?.call(error);
      if (mounted) {
        setState(() => _personalError = _serviceActionErrorMessage(error));
      }
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  Future<bool?> _toggleFavorite(InfoNewsItem item) async {
    final mutation = _mutationGateway;
    if (mutation == null || _pendingFavoriteIds.contains(item.id)) {
      return null;
    }
    final currentlyFavorited = _isFavorited(item);
    final generation = _linkGeneration == BigInt.zero
        ? BigInt.one
        : _linkGeneration;
    setState(() => _pendingFavoriteIds.add(item.id));
    try {
      final status = currentlyFavorited
          ? await mutation.removeInfoNewsFavorite(
              generation: generation,
              articleId: item.id,
            )
          : await mutation.addInfoNewsFavorite(
              generation: generation,
              articleId: item.id,
            );
      if (status.error != null && status.error!.trim().isNotEmpty) {
        throw StateError(status.error!.trim());
      }
      final nextState = !currentlyFavorited;
      if (!mounted) return nextState;
      setState(() {
        _favoritedOverrides[item.id] = nextState;
        _pendingFavoriteIds.remove(item.id);
      });
      showThudoToast(context, nextState ? '已添加到收藏' : '已取消收藏');
      if (_view == _InfoNewsView.favorites) {
        unawaited(_loadPersonal(_InfoNewsView.favorites));
      }
      return nextState;
    } on Object catch (error) {
      widget.onRequestError?.call(error);
      if (mounted) {
        setState(() => _pendingFavoriteIds.remove(item.id));
        showThudoToast(context, _serviceActionErrorMessage(error), isError: true);
      }
      return null;
    }
  }

  Future<void> _openAddSubscriptionDialog() async {
    final mutation = _mutationGateway;
    if (mutation == null) return;
    final added = await showThudoDialog<bool>(
      context: context,
      builder: (_) => _AddInfoSubscriptionDialog(
        mutation: mutation,
        channels: _catalog?.channels ?? const <InfoNewsFilter>[],
        sources: _catalog?.sources ?? const <InfoNewsFilter>[],
      ),
    );
    if (added == true && mounted) {
      showThudoToast(context, '已添加新闻订阅规则');
      unawaited(_loadPersonal(_InfoNewsView.subscriptions));
    }
  }

  Future<void> _confirmRemoveSubscription(InfoNewsSubscription rule) async {
    final mutation = _mutationGateway;
    if (mutation == null) return;
    await showThudoDialog<void>(
      context: context,
      builder: (dialogContext) {
        var submitting = false;
        String? errorText;
        return StatefulBuilder(
          builder: (context, setDialogState) {
            Future<void> remove() async {
              if (submitting) return;
              setDialogState(() {
                submitting = true;
                errorText = null;
              });
              try {
                final status = await mutation.removeInfoNewsSubscription(
                  selector: rule.selector,
                );
                if (status.error != null && status.error!.trim().isNotEmpty) {
                  throw StateError(status.error!.trim());
                }
                if (!dialogContext.mounted) return;
                Navigator.of(dialogContext).pop();
                if (mounted) {
                  showThudoToast(this.context, '已删除订阅「${rule.title}」');
                  unawaited(_loadPersonal(_InfoNewsView.subscriptions));
                }
              } on Object catch (error) {
                if (!dialogContext.mounted) return;
                setDialogState(() {
                  submitting = false;
                  errorText = _serviceActionErrorMessage(error);
                });
              }
            }

            return ThudoDialog(
              title: const Text('删除订阅规则'),
              body: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('确认删除订阅「${rule.title}」？'),
                  const SizedBox(height: 10),
                  ThudoFixedProgressSlot(active: submitting, height: 2),
                  if (errorText != null) ...[
                    const SizedBox(height: 10),
                    Text(
                      errorText!,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                  ],
                ],
              ),
              actions: [
                ThudoButton(
                  variant: FButtonVariant.ghost,
                  size: FButtonSizeVariant.sm,
                  onPress: submitting
                      ? null
                      : () => Navigator.of(dialogContext).pop(),
                  child: const Text('取消'),
                ),
                ThudoButton(
                  key: const ValueKey('info-remove-subscription-confirm'),
                  variant: FButtonVariant.destructive,
                  size: FButtonSizeVariant.sm,
                  onPress: submitting ? null : remove,
                  child: const Text('确认删除'),
                ),
              ],
            );
          },
        );
      },
    );
  }

  Future<void> _openDetail(InfoNewsItem item) async {
    var gateway = _gateway;
    if (gateway == null) {
      await _initialize();
      gateway = _gateway;
      if (gateway == null || !mounted) return;
    }
    final activeGateway = gateway;
    await showServicePage<void>(
      context: context,
      builder: (_) => _InfoNewsDetailPage(
        item: item,
        gateway: activeGateway,
        initialFavorited: _isFavorited(item),
        onToggleFavorite: _mutationGateway == null
            ? null
            : () => _toggleFavorite(item),
        onRequestError: widget.onRequestError,
        cleanHtml: _cleanInfoHtmlContent,
      ),
    );
  }

  Widget _buildNewsItemRow(InfoNewsItem item) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final tokens = ThudoThemeExtension.of(context);
    final favorited = _isFavorited(item);
    final pending = _pendingFavoriteIds.contains(item.id);
    final source = _trimmedText(item.source);
    final channel = _trimmedText(item.channel);
    final date = _trimmedText(item.publishedAt);
    final badgeDate = _parseNewsDateBadge(date);
    final accentColor = item.topped
        ? tokens.warning
        : favorited
        ? tokens.success
        : scheme.primary;

    return _WorkspaceAccentSurface(
      leadingAccentColor: accentColor,
      onTap: () => unawaited(_openDetail(item)),
      padding: const EdgeInsets.fromLTRB(14, 10, 12, 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (badgeDate != null) ...[
            ThudoTearOffDateBadge(
              topLabel: badgeDate.topLabel,
              dayText: badgeDate.dayText,
              accentColor: accentColor,
              width: 44,
              compact: true,
            ),
            const SizedBox(width: 12),
          ],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Text(
                        item.title.trim(),
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                          height: 1.32,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    if (_mutationGateway != null) ...[
                      SizedBox(
                        width: 28,
                        height: 28,
                        child: ThudoIconButton(
                          key: ValueKey('info-favorite-toggle-${item.id}'),
                          tooltip: favorited ? '取消收藏' : '收藏',
                          onPressed: pending
                              ? null
                              : () => unawaited(_toggleFavorite(item)),
                          icon: Icon(
                            favorited
                                ? Icons.star_rounded
                                : Icons.star_border_rounded,
                            size: 18,
                            color: favorited
                                ? scheme.primary
                                : scheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                      const SizedBox(width: 4),
                    ],
                    DecoratedBox(
                      decoration: BoxDecoration(
                        color: scheme.surfaceContainerHigh,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.all(5),
                        child: Icon(
                          Icons.chevron_right_rounded,
                          size: 16,
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ],
                ),
                if (item.topped ||
                    channel.isNotEmpty ||
                    source.isNotEmpty ||
                    date.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      if (item.topped)
                        const ThudoStatusPill(
                          label: '置顶',
                          icon: Icons.push_pin_rounded,
                          tone: ThudoStatusTone.warning,
                          compact: true,
                        ),
                      if (channel.isNotEmpty)
                        ThudoStatusPill(
                          label: channel,
                          icon: Icons.label_outline_rounded,
                          tone: ThudoStatusTone.primary,
                          compact: true,
                        ),
                      if (source.isNotEmpty)
                        ThudoStatusPill(
                          label: source,
                          icon: Icons.apartment_outlined,
                          tone: ThudoStatusTone.info,
                          compact: true,
                        ),
                      if (date.isNotEmpty)
                        ThudoStatusPill(
                          label: date,
                          icon: Icons.schedule_rounded,
                          tone: ThudoStatusTone.neutral,
                          compact: true,
                        ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  String _cleanInfoHtmlContent(String rawHtml) {
    var text = rawHtml;
    text = text.replaceAll(RegExp(r'<!--[\s\S]*?-->'), '');
    text = text.replaceAll(
      RegExp(r'<head\b[^>]*>[\s\S]*?</head>', caseSensitive: false),
      '',
    );
    text = text.replaceAll(
      RegExp(r'<style\b[^>]*>[\s\S]*?</style>', caseSensitive: false),
      '',
    );
    text = text.replaceAll(
      RegExp(r'<script\b[^>]*>[\s\S]*?</script>', caseSensitive: false),
      '',
    );
    text = text.replaceAll(RegExp(r'<br\s*/?>', caseSensitive: false), '\n');
    text = text.replaceAll(
      RegExp(r'</(p|h[1-6]|blockquote|section|article)\s*>', caseSensitive: false),
      '\n\n',
    );
    text = text.replaceAll(
      RegExp(r'</(div|tr|li|dd|dt)\s*>', caseSensitive: false),
      '\n',
    );
    text = text.replaceAll(RegExp(r'<li\b[^>]*>', caseSensitive: false), '\n• ');
    text = text.replaceAll(RegExp(r'<[^>]+>'), '');
    const entities = <String, String>{
      '&nbsp;': ' ',
      '&ensp;': ' ',
      '&emsp;': '  ',
      '&amp;': '&',
      '&lt;': '<',
      '&gt;': '>',
      '&quot;': '"',
      '&apos;': "'",
      '&#39;': "'",
      '&mdash;': '—',
      '&ndash;': '–',
      '&hellip;': '…',
      '&ldquo;': '“',
      '&rdquo;': '”',
      '&middot;': '·',
    };
    entities.forEach((entity, replacement) {
      text = text.replaceAll(entity, replacement);
    });
    text = text.replaceAllMapped(RegExp(r'&#(\d+);'), (match) {
      final code = int.tryParse(match.group(1) ?? '');
      if (code == null || code <= 0 || code > 0x10FFFF) return match.group(0)!;
      return String.fromCharCode(code);
    });
    text = text.replaceAllMapped(RegExp(r'&#[xX]([0-9a-fA-F]+);'), (match) {
      final code = int.tryParse(match.group(1) ?? '', radix: 16);
      if (code == null || code <= 0 || code > 0x10FFFF) return match.group(0)!;
      return String.fromCharCode(code);
    });
    text = text.replaceAll('\r\n', '\n').replaceAll('\r', '\n');
    final lines = text
        .split('\n')
        .map((line) => line.replaceAll(RegExp(r'[ \t\u00A0]+'), ' ').trim())
        .toList();
    final buffer = StringBuffer();
    var emptyCount = 0;
    for (final line in lines) {
      if (line.isEmpty) {
        emptyCount += 1;
        if (emptyCount <= 1 && buffer.isNotEmpty) buffer.writeln();
      } else {
        emptyCount = 0;
        buffer.writeln(line);
      }
    }
    return buffer.toString().trim();
  }

  Widget _buildPersonalContent(BuildContext context) {
    final favorites = _favorites;
    final subscriptions = _subscriptions;
    final subscriptionPage = _subscriptionPage;
    final error = _personalError;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_view == _InfoNewsView.subscriptionFeed) ...[
          Row(
            children: [
              ThudoButton(
                key: const ValueKey('info-back-to-subscriptions'),
                variant: FButtonVariant.ghost,
                size: FButtonSizeVariant.sm,
                onPress: () =>
                    setState(() => _view = _InfoNewsView.subscriptions),
                prefix: const Icon(Icons.arrow_back_rounded, size: 16),
                child: const Text('返回订阅列表'),
              ),
              if ((_subscriptionTitle ?? '').trim().isNotEmpty) ...[
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    _subscriptionTitle!.trim(),
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 10),
        ],
        if (_view == _InfoNewsView.subscriptions &&
            _mutationGateway != null) ...[
          Align(
            alignment: Alignment.centerRight,
            child: ThudoButton(
              key: const ValueKey('info-add-subscription'),
              variant: FButtonVariant.secondary,
              size: FButtonSizeVariant.sm,
              onPress: _isBusy ? null : _openAddSubscriptionDialog,
              prefix: const Icon(Icons.add, size: 16),
              child: const Text('新增订阅'),
            ),
          ),
          const SizedBox(height: 10),
        ],
        if (error != null) ...[
          Text(
            error,
            key: const ValueKey<String>('info-personal-error'),
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
          const SizedBox(height: 12),
        ],
        ThudoFixedProgressSlot(active: _isBusy, height: 2),
        const SizedBox(height: 6),
        Expanded(
          child: _view == _InfoNewsView.subscriptionFeed
              ? (_isBusy && subscriptionPage == null)
                    ? const SingleChildScrollView(
                        child: ThudoNewsFeedSkeleton(itemCount: 4),
                      )
                    : subscriptionPage == null
                    ? Center(
                        child: ThudoButton(
                          variant: FButtonVariant.secondary,
                          size: FButtonSizeVariant.sm,
                          onPress: _subscriptionSelector == null
                              ? null
                              : () => unawaited(
                                  _loadSubscriptionPage(
                                    selector: _subscriptionSelector!,
                                    title: _subscriptionTitle ?? '',
                                    page: _subscriptionPageNumber,
                                  ),
                                ),
                          child: const Text('重试订阅新闻'),
                        ),
                      )
                    : subscriptionPage.empty
                    ? const Center(child: Text('本页没有订阅新闻'))
                    : ListView.separated(
                        key: const ValueKey<String>(
                          'info-subscription-feed-list',
                        ),
                        itemCount: subscriptionPage.items.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 9),
                        itemBuilder: (_, index) =>
                            _buildNewsItemRow(subscriptionPage.items[index]),
                      )
              : _view == _InfoNewsView.favorites
              ? (_isBusy && favorites == null)
                    ? const SingleChildScrollView(
                        child: ThudoNewsFeedSkeleton(itemCount: 4),
                      )
                    : favorites == null
                    ? Center(
                        child: ThudoButton(
                          variant: FButtonVariant.secondary,
                          size: FButtonSizeVariant.sm,
                          onPress: () => unawaited(_loadPersonal(_view)),
                          child: const Text('重试收藏'),
                        ),
                      )
                    : favorites.empty
                    ? const Center(child: Text('暂无收藏新闻'))
                    : ListView.separated(
                        key: const ValueKey<String>('info-favorites-list'),
                        itemCount: favorites.items.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 9),
                        itemBuilder: (_, index) =>
                            _buildNewsItemRow(favorites.items[index]),
                      )
              : (_isBusy && subscriptions == null)
              ? const SingleChildScrollView(
                  child: ThudoListSkeleton(itemCount: 4),
                )
              : subscriptions == null
              ? Center(
                  child: ThudoButton(
                    variant: FButtonVariant.secondary,
                    size: FButtonSizeVariant.sm,
                    onPress: () => unawaited(_loadPersonal(_view)),
                    child: const Text('重试订阅'),
                  ),
                )
              : subscriptions.rules.isEmpty
              ? const Center(child: Text('暂无新闻订阅规则'))
              : ListView.separated(
                  key: const ValueKey<String>('info-subscriptions-list'),
                  itemCount: subscriptions.rules.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 9),
                  itemBuilder: (_, index) {
                    final rule = subscriptions.rules[index];
                    final descriptions = [
                      if (rule.channels.isNotEmpty)
                        '栏目：${rule.channels.join('、')}',
                      if (rule.sources.isNotEmpty)
                        '来源：${rule.sources.join('、')}',
                      if (rule.keyword.trim().isNotEmpty) '关键词：${rule.keyword}',
                    ];
                    return _WorkspaceAccentSurface(
                      leadingAccentColor: Theme.of(context).colorScheme.primary,
                      padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            rule.title,
                            style: Theme.of(context).textTheme.titleMedium
                                ?.copyWith(fontWeight: FontWeight.w700),
                          ),
                          if (descriptions.isNotEmpty) ...[
                            const SizedBox(height: 8),
                            Wrap(
                              spacing: 6,
                              runSpacing: 6,
                              children: [
                                if (rule.channels.isNotEmpty)
                                  ThudoStatusPill(
                                    icon: Icons.label_outline_rounded,
                                    label: '栏目：${rule.channels.join('、')}',
                                    tone: ThudoStatusTone.primary,
                                    compact: true,
                                  ),
                                if (rule.sources.isNotEmpty)
                                  ThudoStatusPill(
                                    icon: Icons.apartment_outlined,
                                    label: '来源：${rule.sources.join('、')}',
                                    tone: ThudoStatusTone.info,
                                    compact: true,
                                  ),
                                if (rule.keyword.trim().isNotEmpty)
                                  ThudoStatusPill(
                                    icon: Icons.search_rounded,
                                    label: '关键词：${rule.keyword}',
                                    tone: ThudoStatusTone.neutral,
                                    compact: true,
                                  ),
                              ],
                            ),
                          ],
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              ThudoButton(
                                variant: FButtonVariant.ghost,
                                size: FButtonSizeVariant.sm,
                                mainAxisSize: MainAxisSize.min,
                                onPress: () => unawaited(
                                  _loadSubscriptionPage(
                                    selector: rule.selector,
                                    title: rule.title,
                                    page: 1,
                                  ),
                                ),
                                child: const Text('查看订阅新闻'),
                              ),
                              if (_mutationGateway != null)
                                ThudoButton(
                                  key: ValueKey(
                                    'info-remove-subscription-${rule.selector}',
                                  ),
                                  variant: FButtonVariant.ghost,
                                  size: FButtonSizeVariant.sm,
                                  mainAxisSize: MainAxisSize.min,
                                  onPress: () => unawaited(
                                    _confirmRemoveSubscription(rule),
                                  ),
                                  child: const Text('删除订阅'),
                                ),
                            ],
                          ),
                        ],
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final page = _page;
    final canPersonal = _gateway is InfoNewsPersonalRuntimeGateway;
    return ServiceFeatureFrame(
      title: const Text('校园新闻'),
      content: SizedBox(
        width: 760,
        height: 560,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (canPersonal) ...[
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  ThudoFilterPill(
                    label: '全部新闻',
                    selected: _view == _InfoNewsView.news,
                    expand: false,
                    onPressed: () => setState(() => _view = _InfoNewsView.news),
                  ),
                  ThudoFilterPill(
                    key: const ValueKey('info-tab-favorites'),
                    label: '我的收藏',
                    selected: _view == _InfoNewsView.favorites,
                    expand: false,
                    onPressed: () =>
                        unawaited(_loadPersonal(_InfoNewsView.favorites)),
                  ),
                  ThudoFilterPill(
                    key: const ValueKey('info-tab-subscriptions'),
                    label: '我的订阅',
                    selected:
                        _view == _InfoNewsView.subscriptions ||
                        _view == _InfoNewsView.subscriptionFeed,
                    expand: false,
                    onPressed: () =>
                        unawaited(_loadPersonal(_InfoNewsView.subscriptions)),
                  ),
                ],
              ),
              const SizedBox(height: 12),
            ],
            if (_view == _InfoNewsView.news) ...[
              Row(
                children: [
                  Expanded(
                    child: ThudoTextField(
                      controller: _searchController,
                      hint: '搜索校园新闻关键词',
                      prefixIcon: const Icon(Icons.search),
                      onSubmitted: (_) => unawaited(
                        _loadPage(page: 1, keyword: _searchController.text),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  ThudoButton(
                    variant: FButtonVariant.secondary,
                    size: FButtonSizeVariant.sm,
                    onPress: _isBusy
                        ? null
                        : () => unawaited(
                            _loadPage(page: 1, keyword: _searchController.text),
                          ),
                    child: const Text('搜索'),
                  ),
                ],
              ),
              if (_catalogError != null) ...[
                const SizedBox(height: 6),
                Text(
                  _catalogError!,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
              if (_catalog != null && _catalog!.channels.isNotEmpty) ...[
                const SizedBox(height: 10),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    ThudoFilterPill(
                      key: const ValueKey('info-channel-all'),
                      label: '全部栏目',
                      selected: _channelId == null,
                      expand: false,
                      onPressed: _isBusy
                          ? null
                          : () {
                              if (_channelId == null) return;
                              setState(() => _channelId = null);
                              unawaited(
                                _loadPage(
                                  page: 1,
                                  keyword: _activeKeyword,
                                ),
                              );
                            },
                    ),
                    for (final channel in _catalog!.channels)
                      ThudoFilterPill(
                        key: ValueKey('info-channel-${channel.id}'),
                        label: channel.label,
                        selected: _channelId == channel.id,
                        expand: false,
                        onPressed: _isBusy
                            ? null
                            : () {
                                final next = _channelId == channel.id
                                    ? null
                                    : channel.id;
                                setState(() => _channelId = next);
                                unawaited(
                                  _loadPage(
                                    page: 1,
                                    keyword: _activeKeyword,
                                  ),
                                );
                              },
                      ),
                  ],
                ),
              ],
              if (_catalog != null && _catalog!.sources.isNotEmpty) ...[
                const SizedBox(height: 10),
                ThudoSelect<String>(
                  key: const ValueKey('info-source-select'),
                  label: '来源筛选',
                  value: _sourceId ?? '__all__',
                  enabled: !_isBusy,
                  options: [
                    const ThudoSelectOption(
                      value: '__all__',
                      label: '全部来源',
                    ),
                    for (final source in _catalog!.sources)
                      ThudoSelectOption(
                        value: source.id,
                        label: source.label,
                      ),
                  ],
                  onChanged: _isBusy
                      ? null
                      : (value) {
                          final next =
                              (value == null || value == '__all__')
                                  ? null
                                  : value;
                          if (next == _sourceId) return;
                          setState(() => _sourceId = next);
                          unawaited(
                            _loadPage(page: 1, keyword: _activeKeyword),
                          );
                        },
                ),
              ],
              const SizedBox(height: 12),
              if (_errorMessage != null) ...[
                Text(
                  _errorMessage!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
                const SizedBox(height: 10),
              ],
              ThudoFixedProgressSlot(active: _isBusy, height: 2),
              const SizedBox(height: 6),
              Expanded(
                child: (_isBusy && page == null)
                    ? const SingleChildScrollView(
                        child: ThudoNewsFeedSkeleton(itemCount: 5),
                      )
                    : page == null
                    ? Center(
                        child: ThudoButton(
                          variant: FButtonVariant.secondary,
                          size: FButtonSizeVariant.sm,
                          onPress: () => unawaited(
                            _initialized
                                ? _loadPage(
                                    page: _pageNumber,
                                    keyword: _activeKeyword,
                                    forceRefresh: true,
                                  )
                                : _initialize(),
                          ),
                          child: const Text('重试'),
                        ),
                      )
                    : page.empty
                    ? const Center(child: Text('本页没有新闻'))
                    : ListView.separated(
                        key: const ValueKey<String>('info-news-list'),
                        itemCount: page.items.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 9),
                        itemBuilder: (_, index) =>
                            _buildNewsItemRow(page.items[index]),
                      ),
              ),
              if (page != null && (_pageNumber > 1 || !page.empty)) ...[
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: ThudoButton(
                        key: const ValueKey('info-prev-page'),
                        variant: FButtonVariant.outline,
                        size: FButtonSizeVariant.sm,
                        mainAxisSize: MainAxisSize.max,
                        onPress: _isBusy || _pageNumber <= 1
                            ? null
                            : () => unawaited(
                                _loadPage(
                                  page: _pageNumber - 1,
                                  keyword: _activeKeyword,
                                ),
                              ),
                        prefix: const Icon(Icons.chevron_left, size: 16),
                        child: const Text('上一页'),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      child: Text(
                        '第 $_pageNumber 页',
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    Expanded(
                      child: ThudoButton(
                        key: const ValueKey('info-next-page'),
                        variant: FButtonVariant.secondary,
                        size: FButtonSizeVariant.sm,
                        mainAxisSize: MainAxisSize.max,
                        onPress: _isBusy || page.empty
                            ? null
                            : () => unawaited(
                                _loadPage(
                                  page: _pageNumber + 1,
                                  keyword: _activeKeyword,
                                ),
                              ),
                        suffix: const Icon(Icons.chevron_right, size: 16),
                        child: const Text('下一页'),
                      ),
                    ),
                  ],
                ),
              ],
            ] else
              Expanded(child: _buildPersonalContent(context)),
          ],
        ),
      ),
      actions: [
        if (isServiceSessionProblem(_errorMessage ?? ''))
          ThudoButton(
            variant: FButtonVariant.ghost,
            size: FButtonSizeVariant.sm,
            onPress: _isBusy
                ? null
                : () => recoverServiceSession(context, widget.onSessionExpired),
            child: const Text('登录'),
          ),
        ThudoIconButton(
          tooltip: '刷新',
          onPressed: _isBusy
              ? null
              : () => unawaited(
                  _view == _InfoNewsView.news
                      ? _loadPage(
                          page: _pageNumber,
                          keyword: _activeKeyword,
                          forceRefresh: true,
                        )
                      : _loadPersonal(_view),
                ),
          icon: const Icon(Icons.refresh),
        ),
        const ServiceCloseButton(),
      ],
    );
  }
}


class _InfoNewsDetailPage extends StatefulWidget {
  const _InfoNewsDetailPage({
    required this.item,
    required this.gateway,
    required this.initialFavorited,
    required this.cleanHtml,
    this.onToggleFavorite,
    this.onRequestError,
  });

  final InfoNewsItem item;
  final InfoNewsRuntimeGateway gateway;
  final bool initialFavorited;
  final String Function(String rawHtml) cleanHtml;
  final Future<bool?> Function()? onToggleFavorite;
  final void Function(Object error)? onRequestError;

  @override
  State<_InfoNewsDetailPage> createState() => _InfoNewsDetailPageState();
}

class _InfoNewsDetailPageState extends State<_InfoNewsDetailPage> {
  late bool _favorited = widget.initialFavorited;
  late String _detailTitle = _trimmedText(widget.item.title);
  String? _content;
  List<dynamic> _attachments = const [];
  String? _error;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    Future<void>.microtask(_loadDetail);
  }

  Future<void> _loadDetail() async {
    if (!mounted) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final gateway = widget.gateway;
      InfoNewsDetail? legacyDetail;
      InfoNewsDetailResult? sourceAwareDetail;
      if (gateway case final InfoNewsDetailResultRuntimeGateway sourceAware) {
        sourceAwareDetail = await sourceAware.loadInfoNewsDetailResult(
          articleId: widget.item.id,
        );
      } else {
        legacyDetail = await gateway.loadInfoNewsDetail(
          articleId: widget.item.id,
        );
      }
      final title = _trimmedText(
        sourceAwareDetail?.title ?? legacyDetail?.title ?? widget.item.title,
      );
      final contentHtml = _trimmedText(
        sourceAwareDetail?.contentHtml ?? legacyDetail?.contentHtml ?? '',
      );
      final summary = _trimmedText(
        sourceAwareDetail?.summary ?? legacyDetail?.summary ?? '',
      );
      final attachments =
          sourceAwareDetail?.attachments ??
          legacyDetail?.attachments ??
          const [];
      final rawDetailContent = contentHtml.isEmpty ? summary : contentHtml;
      final cleanedContent = widget.cleanHtml(rawDetailContent);
      final content = cleanedContent.isNotEmpty
          ? cleanedContent
          : _plainInfoContent(rawDetailContent);
      if (content.isEmpty) {
        throw StateError('INFO 新闻详情正文未确认');
      }
      if (!mounted) return;
      setState(() {
        _detailTitle = title.isEmpty ? widget.item.title : title;
        _content = content;
        _attachments = attachments;
        _loading = false;
        _error = null;
      });
    } on Object catch (error) {
      widget.onRequestError?.call(error);
      if (!mounted) return;
      setState(() {
        _error = _serviceActionErrorMessage(error);
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final item = widget.item;
    final articleUrl = item.link.trim();
    final titleText = _detailTitle.isEmpty ? item.title : _detailTitle;
    return ServiceFeatureFrame(
      title: Text(titleText),
      content: SizedBox(
        width: 680,
        height: 480,
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ThudoSurface(
                tone: ThudoSurfaceTone.subtle,
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
                child: Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    if (_trimmedText(item.source).isNotEmpty)
                      _WorkspaceStatusPill(
                        label: _trimmedText(item.source),
                        icon: Icons.account_balance_outlined,
                      ),
                    if (_trimmedText(item.channel).isNotEmpty)
                      _WorkspaceStatusPill(
                        label: _trimmedText(item.channel),
                        icon: Icons.tag_outlined,
                      ),
                    if (_trimmedText(item.publishedAt).isNotEmpty)
                      _WorkspaceStatusPill(
                        label: _shortDate(item.publishedAt),
                        icon: Icons.schedule_outlined,
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              ThudoFixedProgressSlot(
                active: _loading && _content != null,
                height: 2,
              ),
              const SizedBox(height: 6),
              ThudoAnimatedSwitcher(
                child: _loading && _content == null
                    ? const KeyedSubtree(
                        key: ValueKey('info-detail-loading'),
                        child: ThudoDetailDialogSkeleton(
                          minHeight: 240,
                          lineCount: 6,
                        ),
                      )
                    : _error != null && _content == null
                    ? KeyedSubtree(
                        key: const ValueKey('info-detail-error'),
                        child: ServiceActionErrorView(
                          message: _error!,
                          sessionExpired: isServiceSessionProblem(_error!),
                          onRetry: _loadDetail,
                        ),
                      )
                    : KeyedSubtree(
                        key: const ValueKey('info-detail-ready'),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (_error != null) ...[
                              Text(
                                _error!,
                                style: Theme.of(context).textTheme.bodySmall
                                    ?.copyWith(
                                      color: Theme.of(
                                        context,
                                      ).colorScheme.error,
                                    ),
                              ),
                              const SizedBox(height: 10),
                            ],
                            SelectableText(
                              _content ?? '',
                              style: Theme.of(
                                context,
                              ).textTheme.bodyMedium?.copyWith(height: 1.65),
                            ),
                            if (_attachments.isNotEmpty) ...[
                              const SizedBox(height: 20),
                              Text(
                                '附件（${_attachments.length}）',
                                style: Theme.of(context).textTheme.titleMedium,
                              ),
                              const SizedBox(height: 8),
                              for (final attachment in _attachments)
                                Padding(
                                  padding: const EdgeInsets.only(bottom: 8),
                                  child: ThudoSurface(
                                    tone: ThudoSurfaceTone.subtle,
                                    padding: EdgeInsets.zero,
                                    child: ThudoTappable(
                                      onTap: () {
                                        final targetUrl = articleUrl.isNotEmpty
                                            ? articleUrl
                                            : 'https://info.tsinghua.edu.cn/';
                                        final name =
                                            (attachment.name as String? ?? '')
                                                .trim();
                                        unawaited(
                                          openAuthenticatedWebView(
                                            context,
                                            title: name.isNotEmpty
                                                ? name
                                                : titleText,
                                            url: targetUrl,
                                            subtitle: 'INFO 原文页（下载附件）',
                                          ),
                                        );
                                      },
                                      child: Padding(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 13,
                                          vertical: 12,
                                        ),
                                        child: Row(
                                          children: [
                                            Icon(
                                              Icons.attach_file_outlined,
                                              size: 19,
                                              color: Theme.of(
                                                context,
                                              ).colorScheme.primary,
                                            ),
                                            const SizedBox(width: 9),
                                            Expanded(
                                              child: Column(
                                                crossAxisAlignment:
                                                    CrossAxisAlignment.start,
                                                children: [
                                                  Text(
                                                    '${attachment.name}',
                                                    style: Theme.of(context)
                                                        .textTheme
                                                        .bodyMedium
                                                        ?.copyWith(
                                                          fontWeight:
                                                              FontWeight.w500,
                                                        ),
                                                  ),
                                                  const SizedBox(height: 2),
                                                  Text(
                                                    articleUrl.isNotEmpty
                                                        ? '点击直达原文页面下载附件'
                                                        : '点击前往 INFO 门户查看附件',
                                                    style: Theme.of(context)
                                                        .textTheme
                                                        .labelSmall
                                                        ?.copyWith(
                                                          color: Theme.of(
                                                            context,
                                                          )
                                                              .colorScheme
                                                              .onSurfaceVariant,
                                                        ),
                                                  ),
                                                ],
                                              ),
                                            ),
                                            const SizedBox(width: 8),
                                            Icon(
                                              Icons.open_in_new_rounded,
                                              size: 16,
                                              color: Theme.of(
                                                context,
                                              ).colorScheme.primary,
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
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
      actions: [
        if (widget.onToggleFavorite != null)
          ThudoIconButton(
            key: ValueKey('info-detail-favorite-${item.id}'),
            tooltip: _favorited ? '取消收藏' : '收藏',
            icon: Icon(
              _favorited ? Icons.star_rounded : Icons.star_border_rounded,
              color: _favorited ? Theme.of(context).colorScheme.primary : null,
            ),
            onPressed: () async {
              final updated = await widget.onToggleFavorite!();
              if (updated != null && mounted) {
                setState(() => _favorited = updated);
              }
            },
          ),
        const ServiceCloseButton(),
      ],
    );
  }
}

class _AddInfoSubscriptionDialog extends StatefulWidget {
  const _AddInfoSubscriptionDialog({
    required this.mutation,
    required this.channels,
    required this.sources,
  });

  final InfoNewsMutationRuntimeGateway mutation;
  final List<InfoNewsFilter> channels;
  final List<InfoNewsFilter> sources;

  @override
  State<_AddInfoSubscriptionDialog> createState() =>
      _AddInfoSubscriptionDialogState();
}

class _AddInfoSubscriptionDialogState
    extends State<_AddInfoSubscriptionDialog> {
  late final TextEditingController _keywordController;
  String? _selectedChannelId;
  String? _selectedSourceId;
  var _submitting = false;
  String? _errorText;

  @override
  void initState() {
    super.initState();
    _keywordController = TextEditingController();
  }

  @override
  void dispose() {
    _keywordController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_submitting) return;
    final keyword = _keywordController.text.trim();
    if (_selectedChannelId == null && _selectedSourceId == null) {
      setState(() => _errorText = '请至少选择一个栏目或信息来源');
      return;
    }
    setState(() {
      _submitting = true;
      _errorText = null;
    });
    try {
      final status = await widget.mutation.addInfoNewsSubscription(
        channelId: _selectedChannelId,
        sourceId: _selectedSourceId,
        keyword: keyword.isEmpty ? null : keyword,
      );
      if (status.error != null && status.error!.trim().isNotEmpty) {
        throw StateError(status.error!.trim());
      }
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } on Object catch (error) {
      if (!mounted) return;
      setState(() {
        _submitting = false;
        _errorText = _serviceActionErrorMessage(error);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return ThudoDialog(
      title: const Text('新增新闻订阅'),
      body: SizedBox(
        width: 400,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (widget.channels.isNotEmpty) ...[
              ThudoSelect<String>(
                label: '栏目（可选）',
                value: _selectedChannelId ?? '__all__',
                enabled: !_submitting,
                options: [
                  const ThudoSelectOption(value: '__all__', label: '不限栏目'),
                  for (final channel in widget.channels)
                    ThudoSelectOption(value: channel.id, label: channel.label),
                ],
                onChanged: _submitting
                    ? null
                    : (value) => setState(
                        () => _selectedChannelId =
                            (value == null || value == '__all__') ? null : value,
                      ),
              ),
              const SizedBox(height: 10),
            ],
            if (widget.sources.isNotEmpty) ...[
              ThudoSelect<String>(
                label: '来源（可选）',
                value: _selectedSourceId ?? '__all__',
                enabled: !_submitting,
                options: [
                  const ThudoSelectOption(value: '__all__', label: '不限来源'),
                  for (final source in widget.sources)
                    ThudoSelectOption(value: source.id, label: source.label),
                ],
                onChanged: _submitting
                    ? null
                    : (value) => setState(
                        () => _selectedSourceId =
                            (value == null || value == '__all__') ? null : value,
                      ),
              ),
              const SizedBox(height: 10),
            ],
            ThudoTextField(
              controller: _keywordController,
              enabled: !_submitting,
              label: const Text('关键词（可选）'),
            ),
            const SizedBox(height: 10),
            ThudoFixedProgressSlot(active: _submitting, height: 2),
            if (_errorText != null) ...[
              const SizedBox(height: 10),
              Text(
                _errorText!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ],
          ],
        ),
      ),
      actions: [
        ThudoButton(
          variant: FButtonVariant.ghost,
          size: FButtonSizeVariant.sm,
          onPress: _submitting ? null : () => Navigator.of(context).pop(false),
          child: const Text('取消'),
        ),
        ThudoButton(
          key: const ValueKey('info-add-subscription-confirm'),
          variant: FButtonVariant.primary,
          size: FButtonSizeVariant.sm,
          onPress: _submitting ? null : _submit,
          child: const Text('保存订阅'),
        ),
      ],
    );
  }
}


/// Maps [now] (local time) to Tsinghua University's standard 1–6 big class
/// periods, or returns `null` when outside scheduled class hours.
int? currentTsinghuaClassPeriod(DateTime now) {
  final minutes = now.hour * 60 + now.minute;
  const ranges = <(int, int, int)>[
    (1, 8 * 60, 9 * 60 + 35),
    (2, 9 * 60 + 50, 12 * 60 + 15),
    (3, 13 * 60 + 30, 15 * 60 + 5),
    (4, 15 * 60 + 20, 16 * 60 + 55),
    (5, 17 * 60 + 5, 18 * 60 + 40),
    (6, 19 * 60 + 20, 21 * 60 + 45),
  ];
  for (final (period, start, end) in ranges) {
    if (minutes >= start && minutes <= end) return period;
  }
  return null;
}

/// Extracts the status slot for [period] (1..6) on [now]'s weekday from a
/// classroom's status list (supports both 42-slot weekly matrices and 6-slot
/// or shorter daily lists).
String? classroomStatusForPeriod(
  List<String> statuses,
  DateTime now,
  int period,
) {
  if (statuses.isEmpty || period < 1 || period > 6) return null;
  if (statuses.length >= 42) {
    final index = (now.weekday - 1) * 6 + (period - 1);
    if (index >= 0 && index < statuses.length) {
      return statuses[index];
    }
  }
  final directIndex = period - 1;
  if (directIndex >= 0 && directIndex < statuses.length) {
    return statuses[directIndex];
  }
  return null;
}

/// Returns true if a classroom is available during [period] (when non-null),
/// falling back to overall availability when outside class hours or when the
/// slot is absent.
bool classroomIsFreeInPeriod(
  List<String> statuses,
  DateTime now,
  int? period,
) {
  if (period != null) {
    final slot = classroomStatusForPeriod(statuses, now, period);
    if (slot != null) {
      return _classroomLooksAvailable([slot]);
    }
  }
  return _classroomLooksAvailable(statuses);
}

/// Empty classroom workspace view with Tsinghua 1–6 big-period "此刻空闲"
/// one-tap filtering and current-period slot highlighting.
class WorkspaceClassroomView extends StatefulWidget {
  const WorkspaceClassroomView({
    super.key,
    required this.runtimeFuture,
    required this.onSessionChanged,
    required this.onSessionExpired,
    this.nowProvider,
  });

  final Future<ClassroomRuntimeGateway> runtimeFuture;
  final VoidCallback onSessionChanged;
  final VoidCallback onSessionExpired;

  /// Optional clock override for deterministic tests; defaults to `DateTime.now`.
  final DateTime Function()? nowProvider;

  @override
  State<WorkspaceClassroomView> createState() => _WorkspaceClassroomViewState();
}

class _WorkspaceClassroomViewState extends State<WorkspaceClassroomView> {
  final TextEditingController _roomSearchController = TextEditingController();
  ClassroomRuntimeGateway? _runtime;
  List<ClassroomBuilding> _buildings = const [];
  ClassroomBuilding? _selectedBuilding;
  List<int> _weeks = const [];
  int? _selectedWeek;
  ClassroomStateResult? _result;
  String? _directorySource;
  String? _directoryStatus;
  String? _errorMessage;
  var _buildingsResponseReceived = false;
  var _stateResponseReceived = false;
  var _isBusy = false;
  var _onlyFreeNow = false;
  int? _selectedPeriodFilter;
  String _roomSearchQuery = '';
  final Set<String> _expandedRooms = <String>{};

  DateTime _now() => (widget.nowProvider ?? DateTime.now)();

  @override
  void initState() {
    super.initState();
    Future<void>.microtask(_initialize);
  }

  @override
  void dispose() {
    _roomSearchController.dispose();
    super.dispose();
  }

  Future<void> _initialize() async {
    if (_isBusy) return;
    setState(() {
      _isBusy = true;
      _buildings = const [];
      _selectedBuilding = null;
      _weeks = const [];
      _selectedWeek = null;
      _result = null;
      _directorySource = null;
      _directoryStatus = null;
      _errorMessage = null;
      _buildingsResponseReceived = false;
      _stateResponseReceived = false;
    });
    try {
      _runtime ??= await widget.runtimeFuture;
      final sourceAware = _runtime is ClassroomBuildingsResultRuntimeGateway
          ? _runtime as ClassroomBuildingsResultRuntimeGateway
          : null;
      final swr = _runtime is SwrPolicyRuntimeGateway
          ? _runtime as SwrPolicyRuntimeGateway
          : null;
      ClassroomBuildingsResult? cachedResult;
      if (swr != null) {
        try {
          cachedResult = validateClassroomBuildingsResult(
            await swr.loadClassroomBuildingsWithPolicy(
              RuntimeReadPolicy.cacheOnly,
            ),
          );
        } on Object {
          cachedResult = null;
        }
      }
      final useFreshCachedBuildings =
          cachedResult != null &&
          !ServiceRefreshCoordinator.instance.shouldRevalidateCached(
            'classroom',
            status: cachedResult.status,
            generatedAt: cachedResult.generatedAt,
          );
      final sourceResult = useFreshCachedBuildings
          ? cachedResult
          : (sourceAware == null
                ? null
                : validateClassroomBuildingsResult(
                    await sourceAware.loadClassroomBuildingsResult(),
                  ));
      final buildings =
          sourceResult?.buildings ?? await _runtime!.loadClassroomBuildings();
      if (!mounted) return;
      final normalized = buildings
          .where((building) => building.name.trim().isNotEmpty)
          .toList(growable: false);
      if (buildings.isNotEmpty && normalized.isEmpty) {
        throw StateError('教室楼栋响应未确认');
      }
      setState(() {
        _buildings = List<ClassroomBuilding>.unmodifiable(normalized);
        _selectedBuilding = normalized.isEmpty ? null : normalized.first;
        _directorySource = sourceResult?.source;
        _directoryStatus = sourceResult?.status;
        _buildingsResponseReceived = true;
        _errorMessage = null;
      });
      if (normalized.isNotEmpty) {
        await _loadState();
      }
    } on Object catch (error) {
      widget.onSessionChanged();
      if (mounted) {
        setState(() {
          _errorMessage = runtimeErrorMessage(error);
          _buildingsResponseReceived = false;
        });
      }
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  Future<void> _loadState() async {
    final runtime = _runtime;
    final building = _selectedBuilding;
    if (_isBusy && _stateResponseReceived) return;
    if (runtime == null || building == null) return;

    final requestedWeek =
        _selectedWeek ?? (building.weekNumber > 0 ? building.weekNumber : 1);
    setState(() {
      _isBusy = true;
      _errorMessage = null;
      _stateResponseReceived = false;
    });
    try {
      final result = await runtime.loadClassroomState(
        buildingIndex: _buildings.indexOf(building),
        weekNumber: requestedWeek,
      );
      if (!mounted) return;
      final weeks = result.validWeekNumbers.toSet().toList()..sort();
      final selected = weeks.contains(result.currentWeekNumber)
          ? result.currentWeekNumber
          : weeks.contains(requestedWeek)
          ? requestedWeek
          : weeks.isEmpty
          ? requestedWeek
          : weeks.first;
      setState(() {
        _result = result;
        _weeks = List<int>.unmodifiable(weeks);
        _selectedWeek = selected;
        _stateResponseReceived = true;
        _errorMessage = null;
      });
    } on Object catch (error) {
      widget.onSessionChanged();
      if (mounted) {
        final message = runtimeErrorMessage(error);
        final sessionProblem = isServiceSessionProblem(message);
        setState(() {
          if (sessionProblem || _result == null) {
            _result = null;
            _stateResponseReceived = false;
          }
          _errorMessage = message;
        });
      }
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  void _resetClassroomFilters() {
    _roomSearchController.clear();
    setState(() {
      _onlyFreeNow = false;
      _selectedPeriodFilter = null;
      _roomSearchQuery = '';
    });
  }

  Widget _buildPeriodBlockBar(
    BuildContext context, {
    required ClassroomState classroom,
    required DateTime now,
    required int? currentPeriod,
  }) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final tokens = ThudoThemeExtension.of(context);
    final periodSegments = <ThudoSegment>[];
    for (var period = 1; period <= 6; period++) {
      final slot = classroomStatusForPeriod(classroom.statuses, now, period);
      final isFree = slot != null
          ? _classroomLooksAvailable([slot])
          : classroomIsFreeInPeriod(classroom.statuses, now, period);
      final isUnknown = slot == null && classroom.statuses.isEmpty;
      periodSegments.add(
        ThudoSegment(
          value: 1,
          color: isUnknown
              ? tokens.warning.withValues(alpha: 0.45)
              : isFree
              ? tokens.success
              : scheme.outlineVariant.withValues(alpha: 0.45),
        ),
      );
    }
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ThudoSegmentedBar(
          segments: periodSegments,
          height: 5,
          gap: 3,
          borderRadius: 3,
        ),
        const SizedBox(height: 6),
        Row(
          children: [
            for (var period = 1; period <= 6; period++) ...[
              if (period > 1) const SizedBox(width: 6),
              Expanded(
                child: Builder(
                  builder: (context) {
                    final slot = classroomStatusForPeriod(
                      classroom.statuses,
                      now,
                      period,
                    );
                    final isFree = slot != null
                        ? _classroomLooksAvailable([slot])
                        : classroomIsFreeInPeriod(
                            classroom.statuses,
                            now,
                            period,
                          );
                    final isUnknown = slot == null && classroom.statuses.isEmpty;
                    final isCurrent =
                        period == currentPeriod ||
                        period == _selectedPeriodFilter;
                    final bgColor = isFree
                        ? tokens.success.withValues(alpha: 0.16)
                        : scheme.surfaceContainerHighest;
                    final fgColor = isFree
                        ? tokens.success
                        : scheme.onSurfaceVariant;
                    final borderColor = isCurrent
                        ? scheme.primary
                        : isFree
                        ? tokens.success.withValues(alpha: 0.45)
                        : scheme.outlineVariant;
                    return Container(
                      padding: const EdgeInsets.symmetric(
                        vertical: 6,
                        horizontal: 4,
                      ),
                      decoration: BoxDecoration(
                        color: bgColor,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color: borderColor,
                          width: isCurrent ? 2 : 1,
                        ),
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            '第$period节',
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: isCurrent
                                  ? scheme.primary
                                  : scheme.onSurface,
                              fontWeight: isCurrent
                                  ? FontWeight.w700
                                  : FontWeight.w500,
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            isUnknown ? '未知' : (isFree ? '空闲' : '已占'),
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: fgColor,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ),
            ],
          ],
        ),
      ],
    );
  }

  Widget _buildWeeklyHeatmapMatrix(
    BuildContext context, {
    required ClassroomState classroom,
    required DateTime now,
    required int? currentPeriod,
  }) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final tokens = ThudoThemeExtension.of(context);
    final statuses = classroom.statuses;
    if (statuses.isEmpty) {
      return Text(
        '暂无本周时段详情',
        style: theme.textTheme.bodySmall?.copyWith(
          color: scheme.onSurfaceVariant,
        ),
      );
    }

    const dayLabels = ['周一', '周二', '周三', '周四', '周五', '周六', '周日'];
    final isFullWeek = statuses.length >= 42;
    final rowCount = isFullWeek ? 7 : ((statuses.length + 5) ~/ 6).clamp(1, 7);
    final todayIndex = now.weekday - 1;
    final freeSlots = statuses
        .where((slot) => _classroomLooksAvailable([slot]))
        .length;

    return Column(
      key: ValueKey('classroom-heatmap-${classroom.name}'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Text(
              isFullWeek
                  ? '本周 7×6 时段热力图'
                  : '时段状态（${statuses.length} 节）',
              style: theme.textTheme.labelMedium?.copyWith(
                fontWeight: FontWeight.w700,
                color: scheme.onSurface,
              ),
            ),
            const Spacer(),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(
                    color: tokens.success,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                const SizedBox(width: 4),
                Text(
                  '空闲 $freeSlots/${statuses.length}',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: tokens.success,
                    fontWeight: FontWeight.w600,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(
                    color: scheme.outlineVariant.withValues(alpha: 0.75),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                const SizedBox(width: 4),
                Text(
                  '已占',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ],
        ),
        const SizedBox(height: 6),
        // Column headers: 第1–6大节
        Row(
          children: [
            SizedBox(
              width: 34,
              child: Text(
                '周/节',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                  fontSize: 10,
                ),
              ),
            ),
            for (var period = 1; period <= 6; period++) ...[
              if (period > 1) const SizedBox(width: 4),
              Expanded(
                child: Center(
                  child: Text(
                    '第$period节',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.labelSmall?.copyWith(
                      fontSize: 10,
                      color:
                          period == currentPeriod ||
                              period == _selectedPeriodFilter
                          ? scheme.primary
                          : scheme.onSurfaceVariant,
                      fontWeight:
                          period == currentPeriod ||
                              period == _selectedPeriodFilter
                          ? FontWeight.w700
                          : FontWeight.w500,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
        const SizedBox(height: 4),
        for (var day = 0; day < rowCount; day++) ...[
          if (day > 0) const SizedBox(height: 4),
          Builder(
            builder: (context) {
              final isToday = isFullWeek && day == todayIndex;
              final rowLabel = isFullWeek
                  ? dayLabels[day]
                  : (rowCount == 1 ? '今日' : dayLabels[day]);
              return Row(
                children: [
                  SizedBox(
                    width: 34,
                    child: Text(
                      rowLabel,
                      style: theme.textTheme.labelSmall?.copyWith(
                        fontSize: 11,
                        color: isToday
                            ? scheme.primary
                            : scheme.onSurfaceVariant,
                        fontWeight: isToday ? FontWeight.w700 : FontWeight.w500,
                      ),
                    ),
                  ),
                  for (var period = 1; period <= 6; period++) ...[
                    if (period > 1) const SizedBox(width: 4),
                    Expanded(
                      child: Builder(
                        builder: (context) {
                          final idx = day * 6 + (period - 1);
                          if (idx >= statuses.length) {
                            return const SizedBox(height: 22);
                          }
                          final slot = statuses[idx];
                          final isFree = _classroomLooksAvailable([slot]);
                          final isCurrentCell =
                              isToday && period == currentPeriod;
                          final cellBg = isFree
                              ? tokens.success.withValues(
                                  alpha: isCurrentCell ? 0.30 : 0.16,
                                )
                              : scheme.surfaceContainerHighest.withValues(
                                  alpha: isToday ? 0.9 : 0.6,
                                );
                          final cellFg = isFree
                              ? tokens.success
                              : scheme.onSurfaceVariant.withValues(alpha: 0.72);
                          final borderColor = isCurrentCell
                              ? scheme.primary
                              : isFree
                              ? tokens.success.withValues(alpha: 0.38)
                              : scheme.outlineVariant.withValues(alpha: 0.45);
                          return Tooltip(
                            message:
                                '$rowLabel 第$period大节 · ${_classroomSlotDisplayLabel(slot)}',
                            child: Container(
                              height: 22,
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                color: cellBg,
                                borderRadius: BorderRadius.circular(5),
                                border: Border.all(
                                  color: borderColor,
                                  width: isCurrentCell ? 1.8 : 0.8,
                                ),
                              ),
                              child: Text(
                                isFree ? '空' : '占',
                                style: theme.textTheme.labelSmall?.copyWith(
                                  fontSize: 10,
                                  height: 1.0,
                                  color: isCurrentCell && !isFree
                                      ? scheme.primary
                                      : cellFg,
                                  fontWeight: isCurrentCell || isFree
                                      ? FontWeight.w700
                                      : FontWeight.w500,
                                ),
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                  ],
                ],
              );
            },
          ),
        ],
      ],
    );
  }

  Widget _stateContent(ClassroomStateResult result) {
    if (result.classroomStates.isEmpty) {
      return const ServiceActionEmptyView(
        title: '当前没有教室状态记录',
        message: '服务已确认当前楼栋和周次没有可显示的教室记录',
      );
    }
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final tokens = ThudoThemeExtension.of(context);
    final now = _now();
    final currentPeriod = currentTsinghuaClassPeriod(now);
    final freeNowList = result.classroomStates
        .where(
          (classroom) =>
              classroomIsFreeInPeriod(classroom.statuses, now, currentPeriod),
        )
        .toList(growable: false);
    final activePeriod = _selectedPeriodFilter ?? (_onlyFreeNow ? currentPeriod : null);
    final query = _roomSearchQuery.trim().toLowerCase();
    final displayed = result.classroomStates
        .where((classroom) {
          if (query.isNotEmpty &&
              !classroom.name.toLowerCase().contains(query)) {
            return false;
          }
          if (_selectedPeriodFilter != null) {
            return classroomIsFreeInPeriod(
              classroom.statuses,
              now,
              _selectedPeriodFilter,
            );
          }
          if (_onlyFreeNow) {
            return classroomIsFreeInPeriod(
              classroom.statuses,
              now,
              currentPeriod,
            );
          }
          return true;
        })
        .toList(growable: false);
    final availableCount = result.classroomStates
        .where((classroom) => _classroomLooksAvailable(classroom.statuses))
        .length;
    final chipLabel = currentPeriod != null
        ? '此刻空闲 · 第$currentPeriod大节（${freeNowList.length}）'
        : '此刻空闲（${freeNowList.length}）';
    final hasActiveFilter =
        _onlyFreeNow || _selectedPeriodFilter != null || query.isNotEmpty;

    final totalCount = result.classroomStates.length;
    final occupiedCount = (totalCount - availableCount).clamp(0, totalCount);
    final buildingName = _selectedBuilding?.name.trim() ?? '';

    return ListView(
      children: [
        _WorkspaceMetricStrip(
          items: [
            _WorkspaceMetricData(
              label: '教室总数',
              value: '$totalCount',
              icon: Icons.meeting_room_outlined,
            ),
            _WorkspaceMetricData(
              label: '可用教室',
              value: '$availableCount',
              icon: Icons.check_circle_outline,
              accent: tokens.success,
            ),
            _WorkspaceMetricData(
              label: '查询周次',
              value: '第${_selectedWeek ?? result.currentWeekNumber}周',
              icon: Icons.calendar_view_week_outlined,
            ),
          ],
        ),
        const SizedBox(height: 10),
        _WorkspaceAccentSurface(
          leadingAccentColor: availableCount > 0
              ? tokens.success
              : tokens.warning,
          padding: const EdgeInsets.fromLTRB(16, 10, 14, 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  if (buildingName.isNotEmpty)
                    ThudoStatusPill(
                      icon: Icons.apartment_rounded,
                      label: buildingName,
                      tone: ThudoStatusTone.primary,
                      compact: true,
                    ),
                  ThudoStatusPill(
                    icon: Icons.check_circle_outline,
                    label: '可用 $availableCount / $totalCount',
                    tone: availableCount > 0
                        ? ThudoStatusTone.success
                        : ThudoStatusTone.warning,
                    compact: true,
                  ),
                  if (currentPeriod != null)
                    ThudoStatusPill(
                      icon: Icons.schedule_rounded,
                      label: '此刻空闲 ${freeNowList.length} 间',
                      tone: freeNowList.isNotEmpty
                          ? ThudoStatusTone.info
                          : ThudoStatusTone.neutral,
                      compact: true,
                    ),
                ],
              ),
              const SizedBox(height: 8),
              ThudoSegmentedBar(
                height: 7,
                gap: 3,
                borderRadius: 4,
                showLegend: true,
                segments: [
                  ThudoSegment(
                    value: availableCount.toDouble(),
                    color: tokens.success,
                    label: '可用 $availableCount',
                  ),
                  ThudoSegment(
                    value: occupiedCount.toDouble(),
                    color: scheme.outlineVariant.withValues(alpha: 0.55),
                    label: '已占 $occupiedCount',
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              flex: 2,
              child: ThudoTextField(
                key: const ValueKey('classroom-search-field'),
                controller: _roomSearchController,
                hint: '搜索教室号（如 6A101）…',
                prefixIcon: const Icon(Icons.search_rounded, size: 18),
                onChanged: (value) => setState(() => _roomSearchQuery = value),
              ),
            ),
            const SizedBox(width: 8),
            DecoratedBox(
              decoration: BoxDecoration(
                color: _onlyFreeNow && _selectedPeriodFilter == null
                    ? tokens.success.withValues(alpha: 0.12)
                    : scheme.surfaceContainerLow,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: _onlyFreeNow && _selectedPeriodFilter == null
                      ? tokens.success.withValues(alpha: 0.45)
                      : scheme.outlineVariant.withValues(alpha: 0.55),
                ),
              ),
              child: Padding(
                padding: const EdgeInsets.only(left: 10, right: 4),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      '仅看此刻空闲',
                      style: theme.textTheme.labelMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                        color: _onlyFreeNow && _selectedPeriodFilter == null
                            ? tokens.success
                            : scheme.onSurface,
                      ),
                    ),
                    Transform.scale(
                      scale: 0.78,
                      child: Switch.adaptive(
                        key: const ValueKey('classroom-free-now-switch'),
                        value: _onlyFreeNow && _selectedPeriodFilter == null,
                        onChanged: (value) => setState(() {
                          _onlyFreeNow = value;
                          if (value) _selectedPeriodFilter = null;
                        }),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            if (hasActiveFilter) ...[
              const SizedBox(width: 6),
              ThudoButton(
                key: const ValueKey('classroom-show-all-button'),
                variant: FButtonVariant.ghost,
                size: FButtonSizeVariant.sm,
                onPress: _resetClassroomFilters,
                child: const Text('查看全部'),
              ),
            ],
          ],
        ),
        const SizedBox(height: 6),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            ThudoFilterPill(
              key: const ValueKey('classroom-free-now-chip'),
              icon: Icons.schedule_rounded,
              label: chipLabel,
              selected: _onlyFreeNow && _selectedPeriodFilter == null,
              expand: false,
              onPressed: () => setState(() {
                _onlyFreeNow = !_onlyFreeNow;
                if (_onlyFreeNow) _selectedPeriodFilter = null;
              }),
            ),
            for (var period = 1; period <= 6; period++)
              ThudoFilterPill(
                key: ValueKey('classroom-period-chip-$period'),
                label: '第$period大节',
                selected: _selectedPeriodFilter == period,
                expand: false,
                onPressed: () => setState(() {
                  if (_selectedPeriodFilter == period) {
                    _selectedPeriodFilter = null;
                  } else {
                    _selectedPeriodFilter = period;
                    _onlyFreeNow = false;
                  }
                }),
              ),
          ],
        ),
        const SizedBox(height: 10),
        if (displayed.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 32),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  activePeriod != null
                      ? '当前第$activePeriod大节暂无符合条件的空闲教室'
                      : '当前暂无符合条件的教室',
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 8),
                Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(minWidth: 112),
                    child: ThudoButton(
                      variant: FButtonVariant.outline,
                      size: FButtonSizeVariant.sm,
                      mainAxisSize: MainAxisSize.min,
                      onPress: _resetClassroomFilters,
                      child: const Text('切换为全部教室'),
                    ),
                  ),
                ),
              ],
            ),
          )
        else
          for (var index = 0; index < displayed.length; index++) ...[
            if (index > 0) const SizedBox(height: 7),
            Builder(
              builder: (_) {
                    final classroom = displayed[index];
                    final targetPeriod = _selectedPeriodFilter ?? currentPeriod;
                    final targetSlot = targetPeriod == null
                        ? null
                        : classroomStatusForPeriod(
                            classroom.statuses,
                            now,
                            targetPeriod,
                          );
                    final available = _onlyFreeNow ||
                            _selectedPeriodFilter != null
                        ? true
                        : targetSlot != null
                        ? _classroomLooksAvailable([targetSlot])
                        : _classroomLooksAvailable(classroom.statuses);
                    final stateLabel = targetSlot != null
                        ? _classroomStateLabel([targetSlot])
                        : _classroomStateLabel(classroom.statuses);
                    final isExpanded = _expandedRooms.contains(classroom.name);
                    final cardAccent = available
                        ? tokens.success
                        : stateLabel == '未知'
                        ? tokens.warning
                        : scheme.outlineVariant;
                    return _WorkspaceAccentSurface(
                      leadingAccentColor: cardAccent,
                      padding: const EdgeInsets.fromLTRB(14, 10, 12, 10),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            children: [
                              Icon(
                                Icons.meeting_room_outlined,
                                size: 18,
                                color: available
                                    ? tokens.success
                                    : scheme.primary,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  classroom.name,
                                  style: theme.textTheme.titleSmall?.copyWith(
                                    fontWeight: FontWeight.w700,
                                    fontFeatures: const [
                                      FontFeature.tabularFigures(),
                                    ],
                                  ),
                                ),
                              ),
                              ThudoStatusPill(
                                label: available
                                    ? (_selectedPeriodFilter != null
                                          ? '第$_selectedPeriodFilter大节空闲'
                                          : currentPeriod != null
                                          ? '此刻空闲'
                                          : '可使用')
                                    : stateLabel == '未知'
                                    ? '状态未知'
                                    : '已有安排',
                                tone: available
                                    ? ThudoStatusTone.success
                                    : stateLabel == '未知'
                                    ? ThudoStatusTone.warning
                                    : ThudoStatusTone.neutral,
                                icon: available
                                    ? Icons.check_circle_outline
                                    : stateLabel == '未知'
                                    ? Icons.help_outline
                                    : Icons.event_busy_outlined,
                                compact: true,
                              ),
                              const SizedBox(width: 6),
                              ThudoButton(
                                variant: FButtonVariant.ghost,
                                size: FButtonSizeVariant.sm,
                                onPress: () => setState(() {
                                  if (isExpanded) {
                                    _expandedRooms.remove(classroom.name);
                                  } else {
                                    _expandedRooms.add(classroom.name);
                                  }
                                }),
                                suffix: ThudoExpandChevron(
                                  expanded: isExpanded,
                                  size: 16,
                                ),
                                child: Text(isExpanded ? '收起本周' : '本周状态'),
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          _buildPeriodBlockBar(
                            context,
                            classroom: classroom,
                            now: now,
                            currentPeriod: currentPeriod,
                          ),
                          ThudoCollapsibleSection(
                            expanded: isExpanded,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                const SizedBox(height: 8),
                                const ThudoDivider(),
                                const SizedBox(height: 8),
                                _buildWeeklyHeatmapMatrix(
                                  context,
                                  classroom: classroom,
                                  now: now,
                                  currentPeriod: currentPeriod,
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    );
              },
            ),
          ],
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final result = _result;
    final body = !_buildingsResponseReceived && _errorMessage == null
        ? const SingleChildScrollView(child: ThudoClassroomMatrixSkeleton())
        : !_buildingsResponseReceived
        ? ServiceActionErrorView(
            message: _errorMessage ?? '教室楼栋暂时无法显示，请重试',
            sessionExpired: isServiceSessionProblem(_errorMessage ?? ''),
            onRetry: _initialize,
          )
        : _buildings.isEmpty
        ? const ServiceActionEmptyView(
            title: '当前没有可查询楼栋',
            message: '当前没有可查询的楼栋',
          )
        : Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (_directorySource != null && _directoryStatus != null)
                _WorkspaceProvenanceNotice(
                  source: _directorySource!,
                  status: _directoryStatus!,
                  prefix: '教室楼栋',
                ),
              ThudoEqualRow(
                spacing: 10,
                runSpacing: 10,
                minItemWidth: 180,
                children: [
                  ThudoSelect<ClassroomBuilding>(
                    label: '楼栋',
                    value: _selectedBuilding,
                    enabled: !_isBusy,
                    options: [
                      for (final building in _buildings)
                        ThudoSelectOption(
                          value: building,
                          label: building.name,
                        ),
                    ],
                    onChanged: _isBusy
                        ? null
                        : (value) {
                            if (value == null) return;
                            setState(() {
                              _selectedBuilding = value;
                              _selectedWeek = value.weekNumber > 0
                                  ? value.weekNumber
                                  : null;
                            });
                            unawaited(_loadState());
                          },
                  ),
                  if (_weeks.isNotEmpty)
                    ThudoSelect<int>(
                      label: '周次',
                      value: _selectedWeek,
                      enabled: !_isBusy,
                      options: [
                        for (final week in _weeks)
                          ThudoSelectOption(value: week, label: '第 $week 周'),
                      ],
                      onChanged: _isBusy
                          ? null
                          : (value) {
                              if (value == null) return;
                              setState(() => _selectedWeek = value);
                              unawaited(_loadState());
                            },
                    ),
                ],
              ),
              const SizedBox(height: 6),
              ThudoFixedProgressSlot(active: _isBusy, height: 2),
              if (_errorMessage != null && result != null) ...[
                const SizedBox(height: 6),
                Text(
                  _errorMessage!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ],
              const SizedBox(height: 6),
              Expanded(
                child: _isBusy && result == null
                    ? const SingleChildScrollView(
                        child: ThudoClassroomMatrixSkeleton(),
                      )
                    : _errorMessage != null && result == null
                    ? ServiceActionErrorView(
                        message: _errorMessage!,
                        sessionExpired: isServiceSessionProblem(_errorMessage!),
                        onRetry: _loadState,
                      )
                    : result == null
                    ? const ServiceActionEmptyView(
                        title: '尚未读取教室状态',
                        message: '选择楼栋和周次后即可查看实时空闲状态',
                      )
                    : _stateContent(result),
              ),
            ],
          );

    return ServiceFeatureFrame(
      title: const Text('空教室查询'),
      content: SizedBox(width: 780, height: 580, child: body),
      actions: [
        if (isServiceSessionProblem(_errorMessage ?? ''))
          ThudoButton(
            variant: FButtonVariant.ghost,
            size: FButtonSizeVariant.sm,
            onPress: _isBusy
                ? null
                : () => recoverServiceSession(context, widget.onSessionExpired),
            child: const Text('登录'),
          ),
        ThudoIconButton(
          tooltip: '刷新教室状态',
          onPressed: _isBusy
              ? null
              : _buildingsResponseReceived
              ? _loadState
              : _initialize,
          icon: const Icon(Icons.refresh),
        ),
        const ServiceCloseButton(),
      ],
    );
  }
}


/// Campus network glance metric card backed by [HomepageGlanceRuntimeGateway.loadServiceGlance]
/// (which routes `tunet` and `usereg` directly to Rust `loadNetworkGlance(service: ...)`).
class WorkspaceNetworkGlanceCard extends StatefulWidget {
  const WorkspaceNetworkGlanceCard({
    super.key,
    required this.serviceId,
    required this.glanceGateway,
    this.title = '校园网速览',
  });

  final String serviceId;
  final HomepageGlanceRuntimeGateway glanceGateway;
  final String title;

  @override
  State<WorkspaceNetworkGlanceCard> createState() =>
      _WorkspaceNetworkGlanceCardState();
}

class _WorkspaceNetworkGlanceCardState
    extends State<WorkspaceNetworkGlanceCard> {
  ServiceGlanceData? _glance;
  String? _error;
  bool _loading = true;
  int _generation = 0;

  @override
  void initState() {
    super.initState();
    Future<void>.microtask(_load);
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
      final result = await widget.glanceGateway.loadServiceGlance(
        widget.serviceId,
      );
      if (!mounted || generation != _generation) return;
      setState(() {
        _glance = result;
        _error = null;
        _loading = false;
      });
    } on Object catch (error) {
      if (!mounted || generation != _generation) return;
      setState(() {
        _error = runtimeErrorMessage(error);
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final tokens = ThudoThemeExtension.of(context);
    final glance = _glance;
    final serviceLabel = widget.serviceId == 'tunet' ? 'TUNet' : '网络自助';
    final hasGlanceStatus =
        glance != null && glance.status.trim().isNotEmpty;
    final statusPositive =
        hasGlanceStatus && _isPositiveStatus(glance.status);
    final accentColor = _error != null && glance == null
        ? scheme.error
        : hasGlanceStatus
        ? (statusPositive ? tokens.success : tokens.warning)
        : scheme.primary;

    return _WorkspaceAccentSurface(
      key: ValueKey('network-glance-card-${widget.serviceId}'),
      leadingAccentColor: accentColor,
      padding: const EdgeInsets.fromLTRB(18, 12, 16, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.wifi_tethering_rounded, size: 18, color: accentColor),
              const SizedBox(width: 8),
              Text(
                widget.title,
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(width: 8),
              ThudoStatusPill(
                label: serviceLabel,
                tone: ThudoStatusTone.primary,
                compact: true,
              ),
              if (hasGlanceStatus) ...[
                const SizedBox(width: 6),
                ThudoStatusPill(
                  label: _displayWireStatus(glance.status.trim()),
                  tone: statusPositive
                      ? ThudoStatusTone.success
                      : ThudoStatusTone.warning,
                  compact: true,
                ),
              ],
              const Spacer(),
              ThudoIconButton(
                tooltip: '刷新校园网速览',
                onPressed: _loading ? null : () => unawaited(_load()),
                icon: _loading
                    ? const ThudoActivityIndicator(size: 14, label: '正在刷新校园网速览')
                    : const Icon(Icons.refresh_rounded, size: 18),
              ),
            ],
          ),
          const SizedBox(height: 6),
          if (_loading && glance == null)
            Text(
              '正在读取校园网速览…',
              style: theme.textTheme.bodySmall?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            )
          else if (_error != null && glance == null)
            Row(
              children: [
                Expanded(
                  child: Text(
                    _error!,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: scheme.error,
                    ),
                  ),
                ),
                ThudoButton(
                  variant: FButtonVariant.ghost,
                  size: FButtonSizeVariant.sm,
                  onPress: () => unawaited(_load()),
                  child: const Text('重试'),
                ),
              ],
            )
          else if (glance != null) ...[
            Text(
              glance.headline,
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
                color: scheme.onSurface,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
            if (glance.detail.trim().isNotEmpty) ...[
              const SizedBox(height: 3),
              Text(
                glance.detail.trim(),
                style: theme.textTheme.bodySmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ],
        ],
      ),
    );
  }
}
