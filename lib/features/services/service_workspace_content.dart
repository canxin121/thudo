part of '../../app.dart';

Widget _buildCampusWorkspace(
  WidgetRef ref,
  String serviceId, {
  ServiceItem? initialService,
  String? initialFeature,
  bool embedded = false,
}) => ServiceWorkspacePage(
  serviceId: serviceId,
  initialService: initialService,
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
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('服务验证')),
    body:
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
                  FilledButton(
                    onPressed: widget.onRestart,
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
      return ServiceActionDialog<LearnCourseList>(
        title: '我的课程',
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
                      onOpen: (course) => showServicePage<void>(
                        context: context,
                        builder: (_) => LearnAnnouncementsDialog(
                          gatewayFuture: Future.value(
                            gateway as LearnAnnouncementsRuntimeGateway,
                          ),
                          initialCourseId: course.courseId,
                          onSessionExpired: recover,
                          onRequestError: error,
                        ),
                      ),
                      onOpenFiles: gateway is LearnFilesRuntimeGateway
                          ? (course) => showServicePage<void>(
                              context: context,
                              builder: (_) => LearnCourseFilesDialog(
                                course: course,
                                gateway: gateway as LearnFilesRuntimeGateway,
                                onSessionExpired: recover,
                                onRequestError: error,
                              ),
                            )
                          : null,
                      onOpenHomework: gateway is LearnHomeworkRuntimeGateway
                          ? (course) => showServicePage<void>(
                              context: context,
                              builder: (_) => LearnCourseHomeworkDialog(
                                course: course,
                                gateway: gateway as LearnHomeworkRuntimeGateway,
                                onSessionExpired: recover,
                                onRequestError: error,
                              ),
                            )
                          : null,
                      onOpenDiscussions:
                          gateway is LearnDiscussionsRuntimeGateway
                          ? (course) => showServicePage<void>(
                              context: context,
                              builder: (_) => LearnCourseDiscussionsDialog(
                                course: course,
                                gateway:
                                    gateway as LearnDiscussionsRuntimeGateway,
                                onSessionExpired: recover,
                                onRequestError: error,
                              ),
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
    return _InfoNewsDialog(
      gatewayFuture: Future.value(gateway as InfoNewsRuntimeGateway),
      onSessionExpired: recover,
      onRequestError: error,
    );
  }
  if (service.id == 'classroom' && gateway is ClassroomRuntimeGateway) {
    return _ClassroomDialog(
      runtimeFuture: Future.value(gateway as ClassroomRuntimeGateway),
      onSessionChanged: changed,
      onSessionExpired: recover,
    );
  }
  if (service.id == 'library' && gateway is CampusReadRuntimeGateway) {
    if (key == 'read_library_seats') {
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
    if (service.id == 'tunet') {
      return _TunetStatusDialog(
        runtimeFuture: Future.value(gateway as NetworkRuntimeGateway),
        allowDisconnect: service.capabilities.contains('disconnect_network'),
        onChanged: changed,
        onSessionExpired: recover,
      );
    }
    if (service.id == 'usereg') {
      final capabilities = service.capabilities.toSet();
      return _WorkspaceUseregOverview(
        gateway: gateway as NetworkRuntimeGateway,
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
    return ListView(
      padding: const EdgeInsets.only(bottom: 12),
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 8, 4, 0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Text(
                      caption,
                      style: theme.textTheme.labelLarge?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                  if (statusLabel?.trim().isNotEmpty == true) ...[
                    const SizedBox(width: 8),
                    _WorkspaceStatusPill(
                      label: _displayWireStatus(statusLabel!.trim()),
                      positive: _isPositiveStatus(statusLabel!),
                      warning: !_isPositiveStatus(statusLabel!),
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 5),
              SelectableText(
                headline,
                style: theme.textTheme.displaySmall?.copyWith(
                  color: scheme.onSurface,
                  fontWeight: FontWeight.w700,
                ),
              ),
              if (supportingLabel?.trim().isNotEmpty == true) ...[
                const SizedBox(height: 4),
                Text(
                  supportingLabel!.trim(),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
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
              '有效期': _cardCalendarLabel(account.validUntil),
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
            ),
          ),
        ],
      ),
    );
  }
}

class _WorkspaceCourses extends StatefulWidget {
  const _WorkspaceCourses({
    required this.courses,
    required this.onOpen,
    this.onOpenFiles,
    this.onOpenHomework,
    this.onOpenDiscussions,
  });
  final List<LearnCourse> courses;
  final void Function(LearnCourse)? onOpen;
  final void Function(LearnCourse)? onOpenFiles;
  final void Function(LearnCourse)? onOpenHomework;
  final void Function(LearnCourse)? onOpenDiscussions;
  @override
  State<_WorkspaceCourses> createState() => _WorkspaceCoursesState();
}

class _WorkspaceCoursesState extends State<_WorkspaceCourses> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final courses = widget.courses
        .where(
          (course) =>
              '${course.title} ${course.courseCode ?? ''} ${course.instructor ?? ''}'
                  .toLowerCase()
                  .contains(_query.toLowerCase()),
        )
        .toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: TextField(
                key: const ValueKey('course-search'),
                onChanged: (value) => setState(() => _query = value),
                decoration: const InputDecoration(
                  prefixIcon: Icon(Icons.search),
                  hintText: '搜索课程、课程号或教师',
                ),
              ),
            ),
            const SizedBox(width: 12),
            DecoratedBox(
              decoration: BoxDecoration(
                color: scheme.primaryContainer,
                borderRadius: ThudoRadius.pillRadius,
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 9,
                ),
                child: Text(
                  '${courses.length}/${widget.courses.length}',
                  style: theme.textTheme.labelLarge?.copyWith(
                    color: scheme.onPrimaryContainer,
                  ),
                ),
              ),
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
    final accent = [
      scheme.primary,
      scheme.secondary,
      scheme.tertiary,
    ][course.courseId.hashCode.abs() % 3];
    final reference = [
      if (course.courseCode?.trim().isNotEmpty == true) course.courseCode!,
      if (course.semester?.trim().isNotEmpty == true) course.semester!,
    ].join(' · ');
    return ThudoSurface(
      onTap: onOpen,
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 3,
                height: 22,
                decoration: BoxDecoration(
                  color: accent,
                  borderRadius: ThudoRadius.pillRadius,
                ),
              ),
              const SizedBox(width: 9),
              Expanded(
                child: Tooltip(
                  message: course.title,
                  child: Text(
                    course.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleMedium,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          if (course.instructor?.trim().isNotEmpty == true)
            _CourseMetaLine(
              icon: Icons.person_outline,
              text: course.instructor!,
            ),
          if (reference.isNotEmpty)
            _CourseMetaLine(icon: Icons.tag_outlined, text: reference),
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
          child: TextButton(
            onPressed: onPressed,
            style: TextButton.styleFrom(
              minimumSize: const Size(0, 36),
              padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 8),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            child: Text(label, maxLines: 1),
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
              style: Theme.of(context).textTheme.bodySmall,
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
            _remainder = _SectionState(
              phase: ServiceRequestPhase.ready,
              value: cachedRem,
            );
          }
          if (cachedHist != null) {
            historyCached = true;
            _history = _SectionState(
              phase: ServiceRequestPhase.ready,
              value: cachedHist,
            );
          }
        });
      }
    }
    await Future.wait<void>([
      if (widget.canReadRemainder) _loadRemainder(forceRefresh: remainderCached),
      if (widget.canReadHistory) _loadHistory(forceRefresh: historyCached),
    ]);
  }

  Future<void> _refreshAll({
    bool includeRemainder = true,
    bool includeHistory = true,
  }) async {
    await Future.wait<void>([
      if (widget.canReadRemainder && includeRemainder)
        _loadRemainder(forceRefresh: true),
      if (widget.canReadHistory && includeHistory)
        _loadHistory(forceRefresh: true),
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
      return const ServiceActionLoadingView(message: '正在读取宿舍电费…');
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
              const _WorkspaceSectionLoadingCard(label: '正在读取电费余额…')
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
            if (widget.canReadHistory) const SizedBox(height: 18),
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
            const SizedBox(height: 10),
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
              const _WorkspaceSectionLoadingCard(label: '正在读取缴费记录…')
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
          if (_anyRefreshing && _hasAnyDisplayable)
            const Padding(
              padding: EdgeInsets.only(bottom: 8),
              child: LinearProgressIndicator(
                minHeight: 2,
                semanticsLabel: '正在同步最新数据…',
              ),
            ),
          Expanded(child: _buildBody(context)),
        ],
      ),
      actions: [
        if (_hasAnyDisplayable)
          TextButton.icon(
            onPressed: _anyInFlight ? null : _refreshAll,
            icon: _anyRefreshing
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.refresh),
            label: Text(_anyRefreshing ? '正在更新' : '刷新'),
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
  late DateTime _end = _campusToday();
  late DateTime _start = _end.subtract(const Duration(days: 6));
  String? _rangeError;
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
            _balance = _SectionState(
              phase: ServiceRequestPhase.ready,
              value: cachedBal,
            );
          }
          if (cachedTx != null) {
            txCached = true;
            _transactions = _SectionState(
              phase: ServiceRequestPhase.ready,
              value: cachedTx,
            );
          }
        });
      }
    }

    if (widget.canReadBalance) {
      await _loadBalance(forceRefresh: balanceCached);
      if (!mounted) return;
      if (_balance.phase == ServiceRequestPhase.error &&
          _balance.sessionExpired) {
        return;
      }
    }
    if (widget.canReadTransactions) {
      await _loadTransactions(forceRefresh: txCached);
    }
  }

  Future<void> _refreshAll({
    bool includeBalance = true,
    bool includeTransactions = true,
  }) async {
    if (widget.canReadBalance && includeBalance) {
      await _loadBalance(forceRefresh: true);
      if (!mounted) return;
      if (_balance.phase == ServiceRequestPhase.error &&
          _balance.sessionExpired) {
        return;
      }
    }
    if (widget.canReadTransactions && includeTransactions) {
      await _loadTransactions(forceRefresh: true);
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
      } on Object {
        // Cache miss for the newly chosen range; proceed with live read.
      }
    }
    await _loadTransactions(forceRefresh: hadCache, resetExisting: !hadCache);
  }

  Future<void> _chooseRange() async {
    final range = await showDateRangePicker(
      context: context,
      firstDate: DateTime(1900),
      lastDate: DateTime(2200),
      initialDateRange: DateTimeRange(start: _start, end: _end),
      helpText: '选择交易日期（最多31天）',
    );
    if (!mounted || range == null) return;
    if (range.end.difference(range.start).inDays > 30) {
      setState(() => _rangeError = '单次最多查询31天，请缩小日期范围。');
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
      return const _WorkspaceSectionLoadingCard(label: '正在读取校园卡余额…');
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
                label: '有效期',
                value: _cardCalendarLabel(account.validUntil),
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

  Widget _buildBody(BuildContext context) {
    if (_allLoading) {
      return const ServiceActionLoadingView(message: '正在读取校园卡信息…');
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
            if (widget.canReadTransactions) const SizedBox(height: 18),
          ],
          if (widget.canReadTransactions) ...[
            const _WorkspaceSectionHeader(
              icon: Icons.receipt_long_outlined,
              title: '交易明细',
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                OutlinedButton.icon(
                  key: const ValueKey('card-date-range'),
                  onPressed: _chooseRange,
                  icon: const Icon(Icons.date_range, size: 18),
                  label: Text('$startDate 至 $endDate'),
                ),
                ChoiceChip(
                  label: const Text('最近7天'),
                  selected: is7Days,
                  onSelected: (_) => _selectPresetDays(7),
                ),
                ChoiceChip(
                  label: const Text('最近30天'),
                  selected: is30Days,
                  onSelected: (_) => _selectPresetDays(30),
                ),
                if (_rangeError != null)
                  Text(
                    _rangeError!,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
              ],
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
              const _WorkspaceSectionLoadingCard(label: '正在读取交易明细…')
            else if (_transactions.phase == ServiceRequestPhase.error)
              _WorkspaceSectionErrorCard(
                message: _transactions.error ?? '交易明细读取失败',
                sessionExpired: _transactions.sessionExpired,
                onRetry: () => _loadTransactions(forceRefresh: true),
                onLogin: () => recoverServiceSession(context, widget.recover),
              )
            else if (_transactions.value case final data?) ...[
              if (data.source != null && data.status != null)
                _WorkspaceProvenanceNotice(
                  source: data.source!,
                  status: data.status!,
                  prefix: '校园卡流水',
                  generatedAt: data.generatedAt,
                  error: data.error,
                ),
              ..._buildCampusCardTransactionWidgets(context, data.report),
            ],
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
          if (_anyRefreshing && _hasAnyDisplayable)
            const Padding(
              padding: EdgeInsets.only(bottom: 8),
              child: LinearProgressIndicator(
                minHeight: 2,
                semanticsLabel: '正在同步最新数据…',
              ),
            ),
          Expanded(child: _buildBody(context)),
        ],
      ),
      actions: [
        if (_hasAnyDisplayable)
          TextButton.icon(
            onPressed: _anyInFlight ? null : _refreshAll,
            icon: _anyRefreshing
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.refresh),
            label: Text(_anyRefreshing ? '正在更新' : '刷新'),
          ),
        ServiceCloseButton(enabled: !_allLoading),
      ],
    );
  }
}

class _WorkspaceUseregOverview extends StatefulWidget {
  const _WorkspaceUseregOverview({
    required this.gateway,
    required this.canManageDevices,
    required this.canReadBalance,
    required this.canReadAccount,
    required this.recover,
    required this.changed,
  });

  final NetworkRuntimeGateway gateway;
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
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (confirmContext) => AlertDialog(
        title: const Text('断开在线设备'),
        content: Text('确定断开 $address（${device.macSuffix}）吗？'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(confirmContext).pop(),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(confirmContext).pop(true),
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
      final supporting = [
        if (bal.productName.trim().isNotEmpty) bal.productName.trim(),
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
          caption: '网络账户余额',
          headline: bal.accountBalance,
          statusLabel: acc?.status,
          supportingLabel: supporting.isEmpty ? null : supporting,
        ),
      );
      widgets.add(const SizedBox(height: 12));
      widgets.add(
        _WorkspaceMetricStrip(
          items: [
            _WorkspaceMetricData(
              label: '已用流量',
              value: bal.usedBytes.trim().isEmpty ? '—' : bal.usedBytes.trim(),
              icon: Icons.data_usage_outlined,
            ),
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
          ],
        ),
      );
    } else if (widget.canReadBalance && _balance.isLoading) {
      widgets.add(const _WorkspaceSectionLoadingCard(label: '正在读取用量与余额…'));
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
              : Text(
                  countLabel,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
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
        if (_disconnecting) ...[
          const LinearProgressIndicator(),
          const SizedBox(height: 10),
        ],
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
          const _WorkspaceSectionLoadingCard(label: '正在读取在线设备…')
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
            if (index > 0) const SizedBox(height: 9),
            Builder(
              builder: (context) {
                final device = devices[index];
                final ip4 = _trimmedText(device.ip4);
                final ip6 = _trimmedText(device.ip6);
                final address = ip4.isEmpty ? ip6 : ip4;
                final metadata = [
                  if (address.isNotEmpty) address,
                  if (_trimmedText(device.loggedAt).isNotEmpty)
                    _trimmedText(device.loggedAt),
                  if (_trimmedText(device.authPermission).isNotEmpty)
                    _trimmedText(device.authPermission),
                  if (_trimmedText(device.macSuffix).isNotEmpty)
                    'MAC · ${_trimmedText(device.macSuffix)}',
                ].join(' · ');
                return _WorkspaceRecordCard(
                  icon: Icons.devices_other_outlined,
                  title: '设备 ${device.index + 1}',
                  subtitle: metadata.isEmpty ? '在线设备' : metadata,
                  trailing: '',
                  badge: const _WorkspaceStatusPill(
                    label: '在线',
                    positive: true,
                    icon: Icons.wifi_rounded,
                  ),
                  trailingWidget: TextButton(
                    onPressed: _disconnecting
                        ? null
                        : () => _disconnect(device),
                    child: const Text('断开'),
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
          const _WorkspaceSectionLoadingCard(label: '正在读取账户信息…')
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
      return const ServiceActionLoadingView(message: '正在读取网络自助信息…');
    }
    if (_allSessionExpired) {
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
    return RefreshIndicator(
      onRefresh: _refreshAll,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.only(bottom: 16),
        children: [
          if (showHero) ...[
            _buildHeroSection(context),
            const SizedBox(height: 18),
          ],
          if (widget.canManageDevices) ...[
            _buildDevicesSection(context),
            if (showAccountCard) const SizedBox(height: 18),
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
          if (_anyRefreshing && _hasAnyDisplayable)
            const Padding(
              padding: EdgeInsets.only(bottom: 8),
              child: LinearProgressIndicator(
                minHeight: 2,
                semanticsLabel: '正在同步最新数据…',
              ),
            ),
          Expanded(child: _buildBody(context)),
        ],
      ),
      actions: [
        if (_hasAnyDisplayable)
          TextButton.icon(
            onPressed: _anyInFlight ? null : _refreshAll,
            icon: _anyRefreshing
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.refresh),
            label: Text(_anyRefreshing ? '正在更新' : '刷新'),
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
          () => _refreshAll(includeExams: refreshEx, includeGrades: refreshGr),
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
          _exams = _SectionState(
            phase: ServiceRequestPhase.ready,
            value: cachedExams,
          );
        }
        if (cachedGrades != null) {
          gradesCached = true;
          _grades = _SectionState(
            phase: ServiceRequestPhase.ready,
            value: cachedGrades,
          );
        }
      });
    }
    await Future.wait<void>([
      if (widget.canReadExams) _loadExams(forceRefresh: examsCached),
      if (widget.canReadGrades) _loadGrades(forceRefresh: gradesCached),
    ]);
  }

  Future<void> _refreshAll({
    bool includeExams = true,
    bool includeGrades = true,
  }) async {
    await Future.wait<void>([
      if (widget.canReadExams && includeExams) _loadExams(forceRefresh: true),
      if (widget.canReadGrades && includeGrades)
        _loadGrades(forceRefresh: true),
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
      return const _WorkspaceSectionLoadingCard(label: '正在读取考试安排…');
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
          _WorkspaceSectionHeader(
            icon: Icons.event_note_outlined,
            title: '考试安排',
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                _WorkspaceStatusPill(
                  label: '${exams.length} 场',
                  icon: Icons.event_note_outlined,
                ),
                if (exams.length > 2) ...[
                  const SizedBox(width: 4),
                  TextButton(
                    onPressed: () =>
                        setState(() => _examsExpanded = !_examsExpanded),
                    style: TextButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                    ),
                    child: Text(_examsExpanded ? '收起' : '展开全部'),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 10),
          for (
            var index = 0;
            index < (_examsExpanded ? exams.length : 2.clamp(0, exams.length));
            index++
          ) ...[
            if (index > 0) const SizedBox(height: 9),
            RegistrarExamCard(exam: exams[index]),
          ],
        ],
      ],
    );
  }

  List<Widget> _buildGradesWidgets(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    if (_grades.isLoading) {
      return const [_WorkspaceSectionLoadingCard(label: '正在读取成绩…')];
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
    final graded = rows.where((row) => row.gradePoint != null).toList();
    final average = graded.isEmpty
        ? null
        : graded.map((row) => row.gradePoint!).reduce((a, b) => a + b) /
              graded.length;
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
      Wrap(
        spacing: 12,
        runSpacing: 12,
        children: [
          SizedBox(
            width: 260,
            child: TextField(
              key: const ValueKey('grade-search'),
              onChanged: (v) => setState(() => _gradeQuery = v),
              decoration: const InputDecoration(
                prefixIcon: Icon(Icons.search),
                hintText: '搜索课程成绩',
              ),
            ),
          ),
          SizedBox(
            width: 240,
            child: DropdownButtonFormField<String>(
              key: ValueKey('grade-semester-${semesters.length}'),
              initialValue: activeSemester,
              isExpanded: true,
              decoration: const InputDecoration(labelText: '学期'),
              items: [
                const DropdownMenuItem(value: null, child: Text('全部学期')),
                for (final value in semesters)
                  DropdownMenuItem(value: value, child: Text(value)),
              ],
              onChanged: (v) => setState(() => _selectedSemester = v),
            ),
          ),
        ],
      ),
      const SizedBox(height: 14),
      Wrap(
        spacing: 10,
        runSpacing: 10,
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
          if (i > 0) const SizedBox(height: 10),
          Builder(
            builder: (context) {
              final row = rows[i];
              final color = _gradeColor(context, row.grade);
              return ThudoSurface(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
                child: Row(
                  children: [
                    DecoratedBox(
                      decoration: BoxDecoration(
                        color: color.withValues(alpha: 0.13),
                        borderRadius: ThudoRadius.medium,
                      ),
                      child: SizedBox(
                        width: 58,
                        height: 52,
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
      return const ServiceActionLoadingView(message: '正在读取教务信息…');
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
            if (widget.canReadGrades) const SizedBox(height: 18),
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
          if (_anyRefreshing && _hasAnyDisplayable)
            const Padding(
              padding: EdgeInsets.only(bottom: 8),
              child: LinearProgressIndicator(
                minHeight: 2,
                semanticsLabel: '正在同步最新数据…',
              ),
            ),
          Expanded(child: _buildBody(context)),
        ],
      ),
      actions: [
        if (_hasAnyDisplayable)
          TextButton.icon(
            onPressed: _anyInFlight ? null : _refreshAll,
            icon: _anyRefreshing
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.refresh),
            label: Text(_anyRefreshing ? '正在更新' : '刷新'),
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
        onChanged: () => unawaited(
          ref.read(overviewProvider.notifier).refresh(force: false),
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
      ),
    ),
  );
}
