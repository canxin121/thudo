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
    final repository = RegistrarReadRepository(
      gateway: gateway as RegistrarRuntimeGateway,
    );
    if (key == 'read_grades') {
      return ServiceActionDialog<RegistrarGradeReport>(
        title: '成绩查询',
        load: repository.loadGrades,
        peekCached: repository.peekCachedGrades,
        refresh: repository.refreshGrades,
        errorMessage: registrarErrorMessage,
        onError: error,
        onSessionExpired: recover,
        contentBuilder: (context, report) => report.courses.isEmpty
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _WorkspaceProvenanceNotice(
                    source: report.source ?? 'live',
                    status: report.status ?? 'ready',
                    prefix: '成绩',
                    generatedAt: report.generatedAt,
                    error: report.error,
                  ),
                  const Expanded(
                    child: ServiceActionEmptyView(
                      title: '暂无成绩记录',
                      message: '暂无成绩',
                    ),
                  ),
                ],
              )
            : _WorkspaceGrades(report: report),
      );
    }
    if (key == 'read_exams') {
      return RegistrarExamsActionDialog(
        repository: repository,
        onSessionExpired: recover,
        onError: error,
      );
    }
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
    if (key == 'read_card_transactions') {
      return _WorkspaceCardTransactions(
        gateway: gateway as CampusReadRuntimeGateway,
        recover: recover,
        changed: changed,
      );
    }
    final legacy = gateway as CampusReadRuntimeGateway;
    final sourceAware = gateway is CampusCardAccountResultRuntimeGateway
        ? gateway as CampusCardAccountResultRuntimeGateway
        : null;
    if (sourceAware != null) {
      final swrCard = gateway is SwrPolicyRuntimeGateway
          ? gateway as SwrPolicyRuntimeGateway
          : null;
      return ServiceActionDialog<CampusCardAccountResult>(
        title: '我的校园卡',
        load: () async => validateCampusCardAccountResult(
          await readCampusCardWithVerification(
            context,
            gateway,
            sourceAware.loadCampusCardAccountResult,
          ),
        ),
        peekCached: swrCard == null
            ? null
            : () async {
                try {
                  return validateCampusCardAccountResult(
                    await swrCard.loadCampusCardAccountWithPolicy(
                      RuntimeReadPolicy.cacheOnly,
                    ),
                  );
                } on Object {
                  return null;
                }
              },
        refresh: swrCard == null
            ? null
            : () async => validateCampusCardAccountResult(
                await readCampusCardWithVerification(
                  context,
                  gateway,
                  () => swrCard.loadCampusCardAccountWithPolicy(
                    RuntimeReadPolicy.refresh,
                  ),
                ),
              ),
        errorMessage: _serviceActionErrorMessage,
        onError: error,
        onSessionExpired: recover,
        contentBuilder: (_, result) =>
            _WorkspaceCampusCardAccount(result: result),
      );
    }
    return ServiceActionDialog<CampusCardAccount>(
      title: '我的校园卡',
      load: () => readCampusCardWithVerification(
        context,
        gateway,
        legacy.loadCampusCardAccount,
      ),
      errorMessage: _serviceActionErrorMessage,
      onError: error,
      onSessionExpired: recover,
      contentBuilder: (_, account) => _WorkspaceFacts(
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
    );
  }
  if (service.id == 'electricity' && gateway is ElectricityRuntimeGateway) {
    if (key == 'read_electricity_remainder') {
      final swrElec = gateway is SwrPolicyRuntimeGateway
          ? gateway as SwrPolicyRuntimeGateway
          : null;
      _ElectricityRemainderDisplay toDisplay(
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
      return ServiceActionDialog<_ElectricityRemainderDisplay>(
        title: '宿舍电费',
        load: () async {
          final legacy = gateway as ElectricityRuntimeGateway;
          final sourceAware =
              gateway is ElectricityRemainderResultRuntimeGateway
              ? gateway as ElectricityRemainderResultRuntimeGateway
              : null;
          if (sourceAware != null) {
            return toDisplay(
              validateElectricityRemainderResult(
                await sourceAware.loadElectricityRemainderResult(),
              ),
            );
          }
          return _ElectricityRemainderDisplay(
            remainder: await legacy.loadElectricityRemainder(),
          );
        },
        peekCached: swrElec == null
            ? null
            : () async {
                try {
                  return toDisplay(
                    validateElectricityRemainderResult(
                      await swrElec.loadElectricityRemainderWithPolicy(
                        RuntimeReadPolicy.cacheOnly,
                      ),
                    ),
                  );
                } on Object {
                  return null;
                }
              },
        refresh: swrElec == null
            ? null
            : () async => toDisplay(
                validateElectricityRemainderResult(
                  await swrElec.loadElectricityRemainderWithPolicy(
                    RuntimeReadPolicy.refresh,
                  ),
                ),
              ),
        errorMessage: _serviceActionErrorMessage,
        onError: error,
        onSessionExpired: recover,
        contentBuilder: (_, data) => _WorkspaceElectricityRemainder(
          remainder: data.remainder,
          source: data.source,
          status: data.status,
          generatedAt: data.generatedAt,
          error: data.error,
        ),
      );
    }
    if (gateway is ElectricityPaymentHistoryResultRuntimeGateway) {
      final sourceAware =
          gateway as ElectricityPaymentHistoryResultRuntimeGateway;
      final swrElecHist = gateway is SwrPolicyRuntimeGateway
          ? gateway as SwrPolicyRuntimeGateway
          : null;
      return ServiceActionDialog<ElectricityPaymentHistoryResult>(
        title: '缴费记录',
        load: () async => validateElectricityPaymentHistoryResult(
          await sourceAware.loadElectricityPaymentHistoryResult(),
        ),
        peekCached: swrElecHist == null
            ? null
            : () async {
                try {
                  return validateElectricityPaymentHistoryResult(
                    await swrElecHist.loadElectricityHistoryWithPolicy(
                      RuntimeReadPolicy.cacheOnly,
                    ),
                  );
                } on Object {
                  return null;
                }
              },
        refresh: swrElecHist == null
            ? null
            : () async => validateElectricityPaymentHistoryResult(
                await swrElecHist.loadElectricityHistoryWithPolicy(
                  RuntimeReadPolicy.refresh,
                ),
              ),
        errorMessage: _serviceActionErrorMessage,
        onError: error,
        onSessionExpired: recover,
        contentBuilder: (_, data) => _WorkspaceElectricityHistory(
          history: ElectricityPaymentHistory(
            records: data.records,
            empty: data.empty,
          ),
          source: data.source,
          status: data.status,
          generatedAt: data.generatedAt,
          error: data.error,
        ),
      );
    }
    return ServiceActionDialog<ElectricityPaymentHistory>(
      title: '缴费记录',
      load:
          (gateway as ElectricityRuntimeGateway).loadElectricityPaymentHistory,
      isEmpty: (data) => data.empty && data.records.isEmpty,
      emptyTitle: '暂无缴费记录',
      errorMessage: _serviceActionErrorMessage,
      onError: error,
      onSessionExpired: recover,
      contentBuilder: (_, data) => _WorkspaceElectricityHistory(history: data),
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
      if (key == 'manage_online_devices') {
        return _UseregDevicesDialog(
          runtimeFuture: Future.value(gateway as NetworkRuntimeGateway),
          onChanged: changed,
          onSessionExpired: recover,
        );
      }
      if (key == 'read_network_balance') {
        return ServiceActionDialog<UseregBalance>(
          title: '用量与余额',
          load: (gateway as NetworkRuntimeGateway).loadUseregBalance,
          errorMessage: _serviceActionErrorMessage,
          onError: error,
          onSessionExpired: recover,
          contentBuilder: (_, data) => _WorkspaceFacts(
            headline: data.accountBalance,
            caption: '网络账户余额',
            supportingLabel: data.settlementDate.trim().isEmpty
                ? null
                : '下次结算 ${data.settlementDate.trim()}',
            facts: {
              '套餐': data.productName,
              '已用流量': data.usedBytes,
              '已用时长': data.usedSeconds,
              '结算日期': data.settlementDate,
            },
          ),
        );
      }
      return ServiceActionDialog<UseregAccount>(
        title: '网络账户',
        load: (gateway as NetworkRuntimeGateway).loadUseregAccount,
        errorMessage: _serviceActionErrorMessage,
        onError: error,
        onSessionExpired: recover,
        contentBuilder: (_, data) => _WorkspaceFacts(
          headline: data.username,
          caption: _displayWireStatus(data.status),
          statusLabel: _displayWireStatus(data.status),
          supportingLabel: data.location.trim().isEmpty
              ? null
              : data.location.trim(),
          facts: {
            '姓名': data.realName,
            '用户组': data.userGroup,
            '允许设备数': '${data.allowedDevices}',
            '邮箱': data.contactEmail,
            '电话': data.contactPhone,
            '位置': data.location,
          },
        ),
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

class _WorkspaceGrades extends StatefulWidget {
  const _WorkspaceGrades({required this.report});
  final RegistrarGradeReport report;
  @override
  State<_WorkspaceGrades> createState() => _WorkspaceGradesState();
}

class _WorkspaceGradesState extends State<_WorkspaceGrades> {
  String _query = '';
  String? _semester;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final stageLabel = widget.report.stage.trim() == 'graduate' ? '研究生' : '本科生';
    final semesters =
        widget.report.courses.map((row) => row.semester).toSet().toList()
          ..sort();
    final rows = widget.report.courses
        .where(
          (row) =>
              (_semester == null || row.semester == _semester) &&
              row.courseName.toLowerCase().contains(_query.toLowerCase()),
        )
        .toList();
    final graded = rows.where((row) => row.gradePoint != null).toList();
    final average = graded.isEmpty
        ? null
        : graded.map((row) => row.gradePoint!).reduce((a, b) => a + b) /
              graded.length;
    final credits = rows.fold<double>(0, (sum, row) => sum + row.credit);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (widget.report.source != null && widget.report.status != null)
          _WorkspaceProvenanceNotice(
            source: widget.report.source!,
            status: widget.report.status!,
            prefix: '成绩',
            generatedAt: widget.report.generatedAt,
            error: widget.report.error,
          ),
        Row(
          children: [
            Icon(Icons.school_outlined, size: 18, color: scheme.primary),
            const SizedBox(width: 7),
            Text(
              '$stageLabel成绩',
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const Spacer(),
            Text(
              '${widget.report.courses.length} 门课程',
              style: theme.textTheme.bodySmall?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
          ],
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
                onChanged: (v) => setState(() => _query = v),
                decoration: const InputDecoration(
                  prefixIcon: Icon(Icons.search),
                  hintText: '搜索课程成绩',
                ),
              ),
            ),
            SizedBox(
              width: 240,
              child: DropdownButtonFormField<String>(
                initialValue: _semester,
                isExpanded: true,
                decoration: const InputDecoration(labelText: '学期'),
                items: [
                  const DropdownMenuItem(value: null, child: Text('全部学期')),
                  for (final value in semesters)
                    DropdownMenuItem(value: value, child: Text(value)),
                ],
                onChanged: (v) => setState(() => _semester = v),
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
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
        const SizedBox(height: 14),
        Text(
          '${rows.length} 门课程 · ${_semester ?? '全部学期'}',
          style: theme.textTheme.bodySmall?.copyWith(
            color: scheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 10),
        Expanded(
          child: rows.isEmpty
              ? const Center(child: Text('没有匹配的成绩'))
              : ListView.builder(
                  itemCount: rows.length,
                  itemBuilder: (_, i) {
                    final row = rows[i];
                    final color = _gradeColor(context, row.grade);
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: ThudoSurface(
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
                      ),
                    );
                  },
                ),
        ),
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

class _WorkspaceCardTransactions extends StatefulWidget {
  const _WorkspaceCardTransactions({
    required this.gateway,
    required this.recover,
    required this.changed,
  });
  final CampusReadRuntimeGateway gateway;
  final VoidCallback recover;
  final VoidCallback changed;
  @override
  State<_WorkspaceCardTransactions> createState() =>
      _WorkspaceCardTransactionsState();
}

class _WorkspaceCardTransactionsState
    extends State<_WorkspaceCardTransactions> {
  late DateTime _end = DateUtils.dateOnly(
    DateTime.now().toUtc().add(const Duration(hours: 8)),
  );
  late DateTime _start = _end.subtract(const Duration(days: 6));
  int _revision = 0;
  String? _inputError;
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
      setState(() => _inputError = '单次最多查询31天，请缩小日期范围。');
      return;
    }
    setState(() {
      _start = range.start;
      _end = range.end;
      _revision++;
      _inputError = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final startDate = _dateText(_start);
    final endDate = _dateText(_end);
    final sourceAware =
        widget.gateway is CampusCardTransactionsResultRuntimeGateway
        ? widget.gateway as CampusCardTransactionsResultRuntimeGateway
        : null;
    final dialog = sourceAware == null
        ? ServiceActionDialog<CampusCardTransactionReport>(
            key: ValueKey('card-transactions-$_revision'),
            title: '交易明细',
            load: () => readCampusCardWithVerification(
              context,
              widget.gateway,
              () => widget.gateway.loadCampusCardTransactions(
                startDate: startDate,
                endDate: endDate,
              ),
            ),
            isEmpty: (r) => r.transactions.isEmpty,
            emptyTitle: '该日期范围没有交易',
            errorMessage: _serviceActionErrorMessage,
            onError: (_) => widget.changed(),
            onSessionExpired: widget.recover,
            contentBuilder: (_, report) =>
                _WorkspaceTransactionReport(report: report),
          )
        : ServiceActionDialog<CampusCardTransactionsResult>(
            key: ValueKey('card-transactions-$_revision'),
            title: '交易明细',
            load: () async => validateCampusCardTransactionsResult(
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
            peekCached: widget.gateway is SwrPolicyRuntimeGateway
                ? () async {
                    try {
                      return validateCampusCardTransactionsResult(
                        await (widget.gateway as SwrPolicyRuntimeGateway)
                            .loadCampusCardTransactionsWithPolicy(
                              startDate: startDate,
                              endDate: endDate,
                              policy: RuntimeReadPolicy.cacheOnly,
                            ),
                        startDate: startDate,
                        endDate: endDate,
                      );
                    } on Object {
                      return null;
                    }
                  }
                : null,
            refresh: widget.gateway is SwrPolicyRuntimeGateway
                ? () async => validateCampusCardTransactionsResult(
                    await readCampusCardWithVerification(
                      context,
                      widget.gateway,
                      () => (widget.gateway as SwrPolicyRuntimeGateway)
                          .loadCampusCardTransactionsWithPolicy(
                            startDate: startDate,
                            endDate: endDate,
                            policy: RuntimeReadPolicy.refresh,
                          ),
                    ),
                    startDate: startDate,
                    endDate: endDate,
                  )
                : null,
            errorMessage: _serviceActionErrorMessage,
            onError: (_) => widget.changed(),
            onSessionExpired: widget.recover,
            contentBuilder: (_, result) => _WorkspaceTransactionReport(
              report: CampusCardTransactionReport(
                transactions: result.transactions,
              ),
              source: result.source,
              status: result.status,
              generatedAt: result.generatedAt,
              error: result.error,
            ),
          );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
          child: Wrap(
            spacing: 10,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              OutlinedButton.icon(
                key: const ValueKey('card-date-range'),
                onPressed: _chooseRange,
                icon: const Icon(Icons.date_range),
                label: Text('$startDate 至 $endDate'),
              ),
              TextButton(
                onPressed: () {
                  setState(() {
                    _start = _end.subtract(const Duration(days: 29));
                    _revision++;
                    _inputError = null;
                  });
                },
                child: const Text('最近30天'),
              ),
              if (_inputError != null)
                Text(
                  _inputError!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
            ],
          ),
        ),
        Expanded(child: dialog),
      ],
    );
  }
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
