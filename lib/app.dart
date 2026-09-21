import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:forui/forui.dart';

import 'core/core.dart';
import 'data/campus_runtime.dart';
import 'data/registrar_repository.dart';
import 'data/service_catalog_repository.dart';
import 'features/auth/login_page.dart';
import 'features/auth/second_factor_page.dart';
import 'features/auth/session_lifecycle_observer.dart';
import 'features/learn_announcements/learn_announcements_page.dart';
import 'features/overview/overview_data.dart';
import 'features/registrar/registrar_read_pages.dart';
import 'features/schedule/semester_schedule_page.dart';
import 'features/services/service_models.dart';
import 'features/services/service_workspace_page.dart';
import 'features/services/widgets/service_feature_frame.dart';
import 'features/services/widgets/service_action_views.dart';
import 'features/shell/app_loading_state.dart';
import 'features/shell/app_shell.dart';
import 'state/campus_auth_controller.dart';
import 'state/overview_controller.dart';
import 'state/service_action_state.dart';

part 'features/services/service_workspace_content.dart';
part 'features/services/service_visual_components.dart';

final serviceCatalogRepositoryProvider = Provider<ServiceCatalogRepository>((
  ref,
) {
  final runtime = ref.watch(campusRuntimeProvider.future);
  return ServiceCatalogRepository(
    loadBridgeCatalog: () async {
      final gateway = await runtime;
      if (gateway
          case final CampusServiceSessionRuntimeGateway sessionRuntime) {
        return sessionRuntime.serviceCatalog();
      }
      throw StateError('当前 runtime 没有服务目录能力');
    },
  );
});

void _synchronizeServiceSession(WidgetRef ref) {
  if (!ref.context.mounted) return;
  ref.invalidate(serviceCatalogRepositoryProvider);
  unawaited(ref.read(campusAuthProvider.notifier).synchronizeFromRuntime());
}

/// Concrete Flutter-side destinations for the capabilities in the Rust
/// service catalog. Keeping this table pure makes it auditable in tests and
/// prevents a newly advertised key from silently falling through to a fake
/// acknowledgement.
enum CampusServiceActionRoute {
  authenticate,
  secondFactor,
  tunetLogin,
  useregLogin,
  establishIdentitySession,
  refresh,
  overview,
  learnCourses,
  grades,
  exams,
  learnAnnouncements,
  infoNews,
  useregAccount,
  useregBalance,
  useregDevices,
  tunetStatus,
  tunetDisconnect,
  libraryAreas,
  librarySeats,
  librarySocketStatus,
  classroom,
  electricityRemainder,
  electricityHistory,
  cardBalance,
  cardTransactions,
  unsupported,
}

CampusServiceActionRoute serviceActionRouteFor(
  String serviceId,
  String actionId,
) {
  // These are authentication lifecycle actions, not capabilities silently
  // added to every service. They are available for services that reuse the
  // primary identity boundary. A service-session or independent-login service
  // must use its explicitly mapped lifecycle action below.
  if (actionId == 'authenticate' &&
      (serviceId == 'identity' ||
          serviceId == 'learn' ||
          serviceId == 'registrar' ||
          serviceId == 'info' ||
          serviceId == 'classroom' ||
          serviceId == 'electricity' ||
          serviceId == 'library' ||
          serviceId == 'campus_card')) {
    return CampusServiceActionRoute.authenticate;
  }
  if (actionId == 'second_factor' &&
      (serviceId == 'identity' ||
          serviceId == 'learn' ||
          serviceId == 'registrar' ||
          serviceId == 'info' ||
          serviceId == 'classroom' ||
          serviceId == 'electricity' ||
          serviceId == 'library' ||
          serviceId == 'campus_card')) {
    return CampusServiceActionRoute.secondFactor;
  }

  return switch ((serviceId, actionId)) {
    ('tunet', 'login_service' || 'connect_network') =>
      CampusServiceActionRoute.tunetLogin,
    ('usereg', 'login_service') => CampusServiceActionRoute.useregLogin,
    (
      'learn' ||
          'registrar' ||
          'info' ||
          'classroom' ||
          'electricity' ||
          'library' ||
          'campus_card',
      'establish_identity_session',
    ) =>
      CampusServiceActionRoute.establishIdentitySession,
    (
      'learn' ||
          'registrar' ||
          'info' ||
          'classroom' ||
          'electricity' ||
          'usereg' ||
          'tunet' ||
          'library' ||
          'campus_card',
      'refresh',
    ) =>
      CampusServiceActionRoute.refresh,
    ('learn', 'read_courses') => CampusServiceActionRoute.learnCourses,
    ('learn', 'read_schedule') => CampusServiceActionRoute.overview,
    ('registrar', 'read_grades') => CampusServiceActionRoute.grades,
    ('registrar', 'read_exams') => CampusServiceActionRoute.exams,
    ('learn', 'read_announcements') =>
      CampusServiceActionRoute.learnAnnouncements,
    ('info', 'read_announcements') => CampusServiceActionRoute.infoNews,
    ('classroom', 'read_classroom_availability') =>
      CampusServiceActionRoute.classroom,
    ('electricity', 'read_electricity_remainder') =>
      CampusServiceActionRoute.electricityRemainder,
    ('electricity', 'read_electricity_history') =>
      CampusServiceActionRoute.electricityHistory,
    ('usereg', 'read_network_account') =>
      CampusServiceActionRoute.useregAccount,
    ('usereg', 'read_network_balance') =>
      CampusServiceActionRoute.useregBalance,
    ('usereg', 'manage_online_devices') =>
      CampusServiceActionRoute.useregDevices,
    ('tunet', 'read_network_status') => CampusServiceActionRoute.tunetStatus,
    ('tunet', 'disconnect_network') => CampusServiceActionRoute.tunetDisconnect,
    ('library', 'read_library_areas') => CampusServiceActionRoute.libraryAreas,
    ('library', 'read_library_seats') => CampusServiceActionRoute.librarySeats,
    ('library', 'read_library_socket_status') =>
      CampusServiceActionRoute.librarySocketStatus,
    ('campus_card', 'read_card_balance') =>
      CampusServiceActionRoute.cardBalance,
    ('campus_card', 'read_card_transactions') =>
      CampusServiceActionRoute.cardTransactions,
    _ => CampusServiceActionRoute.unsupported,
  };
}

/// Resolves the catalog-level `refresh` action to the primary verified read
/// operation for that service. A generic refresh button is still useful in
/// the catalog, but it must end at a concrete gateway call rather than an
/// overview fallback that silently requires a different service proof.
CampusServiceActionRoute serviceRefreshRouteFor(String serviceId) {
  return switch (serviceId) {
    'learn' => CampusServiceActionRoute.learnCourses,
    'registrar' => CampusServiceActionRoute.grades,
    'info' => CampusServiceActionRoute.infoNews,
    'classroom' => CampusServiceActionRoute.classroom,
    'electricity' => CampusServiceActionRoute.electricityRemainder,
    'usereg' => CampusServiceActionRoute.useregAccount,
    'tunet' => CampusServiceActionRoute.tunetStatus,
    'library' => CampusServiceActionRoute.libraryAreas,
    'campus_card' => CampusServiceActionRoute.cardBalance,
    _ => CampusServiceActionRoute.unsupported,
  };
}

/// Independent service login returns the primary runtime status as its DTO.
/// A primary `signed_out` state is therefore not evidence of failure. The
/// service catalog is the proof that the requested independent session was
/// actually established.
bool isCampusServiceLoginConfirmed(
  CampusRuntimeStatus status,
  ServiceItem? service,
) {
  final error = status.error?.trim();
  if (error != null && error.isNotEmpty) {
    return false;
  }
  return service != null &&
      (service.status == ServiceStatus.available ||
          service.status == ServiceStatus.degraded);
}

String _serviceActionErrorMessage(Object error) {
  final message = error.toString();
  if (message.contains('INFO 服务会话未建立')) {
    return 'INFO 服务会话未建立，请先建立服务会话';
  }
  if (message.contains('INFO 服务会话已过期')) {
    return 'INFO 服务会话已过期，请重新建立';
  }
  if (message.contains('INFO 新闻详情正文未确认')) {
    return '校园资讯详情暂时无法显示，请稍后重试';
  }
  if (message.contains('INFO 新闻列表响应未确认')) {
    return '校园资讯暂时无法显示，请重试';
  }
  if (message.contains('INFO 新闻列表')) {
    return '校园资讯暂时无法显示，请稍后重试';
  }
  if (message.contains('INFO 新闻详情')) {
    return '校园资讯详情加载失败，请稍后重试';
  }
  if (message.contains('INFO 新闻搜索')) {
    return 'INFO 新闻搜索失败，请稍后重试';
  }
  if (message.contains('INFO 新闻能力')) {
    return 'INFO 新闻服务暂时不可用，请稍后重试';
  }
  if (message.contains('教室服务会话')) {
    return message.contains('已过期') ? '教室服务会话已过期，请重新建立' : '教室服务会话未建立，请先建立服务会话';
  }
  if (message.contains('电费服务会话')) {
    return message.contains('已过期') ? '电费服务会话已过期，请重新建立' : '电费服务会话未建立，请先建立服务会话';
  }
  if (message.contains('电费缴费记录响应未确认')) {
    return '电费缴费记录暂时无法显示，请稍后重试';
  }
  if (message.contains('学习平台服务会话已过期') || message.contains('网络学堂服务会话已过期')) {
    return '网络学堂服务会话已过期，请重新建立';
  }
  if (message.contains('学习平台服务会话未建立')) {
    return '网络学堂服务会话未建立，请先建立服务会话';
  }
  if (message.contains('learn course list') || message.contains('课程列表响应未确认')) {
    return '网络学堂课程暂时无法显示，请稍后重试';
  }
  if (message.contains('learn announcement') || message.contains('公告响应未确认')) {
    return '网络学堂公告暂时无法显示，请稍后重试';
  }
  if (message.contains('研究生考试查询')) {
    return '研究生考试安排暂未开放，目前可查看本科考试安排';
  }
  if (message.contains('考试页面没有已确认的日期筛选语义')) {
    return '考试安排暂时无法查看，请重试';
  }
  if (message.contains('考试') || message.contains('exam')) {
    return '教务考试安排暂时无法显示，请稍后重试';
  }
  if (message.contains('服务会话结果未确认')) {
    return '服务连接状态暂时无法确认，请重试';
  }
  return runtimeErrorMessage(error);
}

class _ElectricityHistoryDisplay {
  const _ElectricityHistoryDisplay({
    required this.history,
    this.source,
    this.status,
    this.generatedAt,
    this.error,
  });

  final ElectricityPaymentHistory history;
  final String? source;
  final String? status;
  final String? generatedAt;
  final String? error;
}

class _ElectricityRemainderDisplay {
  const _ElectricityRemainderDisplay({
    required this.remainder,
    this.source,
    this.status,
    this.generatedAt,
    this.error,
  });

  final ElectricityRemainder remainder;
  final String? source;
  final String? status;
  final String? generatedAt;
  final String? error;
}

class _CampusCardTransactionsDisplay {
  const _CampusCardTransactionsDisplay({
    required this.report,
    this.source,
    this.status,
    this.generatedAt,
    this.error,
  });

  final CampusCardTransactionReport report;
  final String? source;
  final String? status;
  final String? generatedAt;
  final String? error;
}

class ThyouApp extends ConsumerWidget {
  const ThyouApp({super.key});

  // `_homeForAuthentication` is evaluated while building the MaterialApp, so
  // its BuildContext is above the Navigator and root ScaffoldMessenger.  Keep
  // the two application-level keys here for actions that originate in a
  // service detail route but are owned by this root widget.
  static final _navigatorKey = GlobalKey<NavigatorState>();
  static final _scaffoldMessengerKey = GlobalKey<ScaffoldMessengerState>();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.listen<AsyncValue<CampusAuthState>>(campusAuthProvider, (
      previous,
      next,
    ) {
      if (next.isLoading) return;
      final old = previous?.value;
      final current = next.value;
      if (old == null || current == null) return;
      final changedAccount =
          old.username != null && current.username != old.username;
      final endedSession =
          (old.isAuthenticated || old.requiresSecondFactor) &&
          !current.isAuthenticated &&
          !current.requiresSecondFactor;
      final enteredVerification =
          !old.requiresSecondFactor && current.requiresSecondFactor;
      final beganAuthenticatedSession =
          !old.isAuthenticated && current.isAuthenticated;
      if (changedAccount || endedSession || beganAuthenticatedSession) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!context.mounted) return;
          ref.invalidate(overviewProvider);
          ref.invalidate(serviceCatalogRepositoryProvider);
        });
      }
      if (changedAccount || endedSession || enteredVerification) {
        // Rebuilding MaterialApp.home alone leaves pushed feature pages
        // above the new login/account screen. Dispose those page instances
        // and their loaded data without making any additional API request.
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!context.mounted) return;
          _navigatorKey.currentState?.popUntil((route) => route.isFirst);
          _scaffoldMessengerKey.currentState?.clearSnackBars();
        });
      }
    });
    final platform = _foruiPlatform;
    final theme = platform.desktop
        ? FTheme.neutral.light.desktop
        : FTheme.neutral.light.touch;
    final authentication = ref.watch(campusAuthProvider);
    final home = _homeForAuthentication(context, ref, authentication);

    return MaterialApp(
      title: 'THYou',
      debugShowCheckedModeBanner: false,
      navigatorKey: _navigatorKey,
      scaffoldMessengerKey: _scaffoldMessengerKey,
      theme: ThyouTheme.light(),
      darkTheme: ThyouTheme.dark(),
      locale: const Locale('zh', 'CN'),
      localizationsDelegates: [
        ...GlobalMaterialLocalizations.delegates,
        ...FLocalizations.localizationsDelegates,
      ],
      supportedLocales: const [Locale('zh', 'CN'), Locale('en', 'US')],
      builder: (context, child) => FTheme(
        data: theme,
        platform: platform,
        child: FTooltipGroup(
          child: FToaster(
            child: SessionLifecycleObserver(
              onResume: () => ref
                  .read(campusAuthProvider.notifier)
                  .synchronizeFromRuntime(),
              child: child ?? const SizedBox.shrink(),
            ),
          ),
        ),
      ),
      home: home,
    );
  }

  Widget _homeForAuthentication(
    BuildContext context,
    WidgetRef ref,
    AsyncValue<CampusAuthState> authentication,
  ) {
    if (authentication.isLoading) {
      return const ThyouLoadingState();
    }
    if (authentication.hasError) {
      return LoginPage(
        initialRememberCredentials: true,
        errorMessage: runtimeErrorMessage(authentication.error!),
        onRetry: () {
          ref.invalidate(campusRuntimeProvider);
          ref.invalidate(campusAuthProvider);
        },
        onInferAcademicStage: (username) =>
            ref.read(campusAuthProvider.notifier).inferAcademicStage(username),
        onSubmit:
            (
              username,
              password,
              graduate,
              stageSelectionExplicit,
              trustDevice,
              rememberCredentials,
            ) => ref
                .read(campusAuthProvider.notifier)
                .login(
                  username: username,
                  password: password,
                  graduate: graduate,
                  stageSelectionExplicit: stageSelectionExplicit,
                  trustDevice: trustDevice,
                  rememberCredentials: rememberCredentials,
                ),
      );
    }

    final session = authentication.requireValue;
    if (session.requiresSecondFactor) {
      return SecondFactorPage(
        state: session,
        onSendCode: (method) =>
            ref.read(campusAuthProvider.notifier).sendSecondFactorCode(method),
        onComplete: (method, code) => ref
            .read(campusAuthProvider.notifier)
            .completeSecondFactor(method: method, verificationCode: code),
        onLogout: () => ref.read(campusAuthProvider.notifier).logout(),
        onRetry: () => ref.invalidate(campusAuthProvider),
      );
    }
    final cacheOnly =
        session.phase == CampusAuthPhase.expired && session.username != null;
    if (session.isAuthenticated || cacheOnly) {
      final overview = ref.watch(overviewProvider);
      return ThyouAppShell(
        key: ValueKey('account-shell:${session.username}:$cacheOnly'),
        overview: overview,
        serviceCatalogRepository: ref.watch(serviceCatalogRepositoryProvider),
        accountLabel: session.username,
        cacheOnly: cacheOnly,
        onRetry: () => ref.read(overviewProvider.notifier).refresh(),
        onLogout: () => ref.read(campusAuthProvider.notifier).logout(),
        onRequestLogin: () =>
            ref.read(campusAuthProvider.notifier).requestLogin(),
        onServiceAction: (service, action) =>
            _handleServiceAction(ref, service, action),
        schedulePageBuilder: (_) =>
            _buildScheduleWorkspace(ref, embedded: true),
        coursesPageBuilder: (_) =>
            _buildCampusWorkspace(ref, 'learn', embedded: true),
        onNotifications: () => unawaited(_openCampusWorkspace(ref, 'info')),
        onTodos: () => unawaited(_openTodosWorkspace(ref)),
      );
    }

    return LoginPage(
      initialUsername: session.username,
      initialRememberCredentials:
          session.automaticRecoveryEnabled ||
          session.phase == CampusAuthPhase.signedOut,
      errorMessage: session.phase == CampusAuthPhase.expired
          ? (session.error ?? '统一认证已过期，请重新登录')
          : session.error,
      isSubmitting:
          session.isBusy || session.phase == CampusAuthPhase.authenticating,
      onInferAcademicStage: (username) =>
          ref.read(campusAuthProvider.notifier).inferAcademicStage(username),
      onSubmit:
          (
            username,
            password,
            graduate,
            stageSelectionExplicit,
            trustDevice,
            rememberCredentials,
          ) => ref
              .read(campusAuthProvider.notifier)
              .login(
                username: username,
                password: password,
                graduate: graduate,
                stageSelectionExplicit: stageSelectionExplicit,
                trustDevice: trustDevice,
                rememberCredentials: rememberCredentials,
              ),
    );
  }

  void _handleServiceAction(
    WidgetRef ref,
    ServiceItem service,
    ServiceAction action,
  ) {
    final actionContext = _navigatorKey.currentContext;
    if (actionContext == null) {
      return;
    }
    final features = serviceWorkspaceFeatures[service.id];
    if (features != null &&
        (action.id == 'open_page' ||
            action.id == 'refresh' ||
            action.id == 'disconnect_network' ||
            features.any((feature) => feature.key == action.id))) {
      unawaited(
        _openCampusWorkspace(
          ref,
          service.id,
          initialService: service,
          initialFeature: action.id == 'disconnect_network'
              ? 'read_network_status'
              : action.id,
        ),
      );
      return;
    }
    switch (serviceActionRouteFor(service.id, action.id)) {
      case CampusServiceActionRoute.authenticate:
        // The service detail is a pushed route.  Invalidating the provider
        // alone would rebuild the root home underneath that route, leaving
        // the newly-created LoginPage inaccessible and making the action look
        // like a dead button.  Return to the root first, then re-read the
        // opaque Rust runtime so the real login form is visible.
        _returnToAuthenticationFlow(ref);
        return;
      case CampusServiceActionRoute.secondFactor:
        _returnToAuthenticationFlow(ref);
        return;
      case CampusServiceActionRoute.tunetLogin:
        unawaited(_showTunetLoginDialog(actionContext, ref));
        return;
      case CampusServiceActionRoute.useregLogin:
        unawaited(_showUseregLoginDialog(actionContext, ref));
        return;
      case CampusServiceActionRoute.establishIdentitySession:
        unawaited(_establishServiceSession(actionContext, ref, service));
        return;
      case CampusServiceActionRoute.refresh:
        unawaited(_refreshService(actionContext, ref, service));
        return;
      case CampusServiceActionRoute.overview:
        // The schedule capability always opens the complete semester reader.
        // Keep this compatibility route aligned with the workspace entry so
        // it can never regress to the old one-day course list.
        unawaited(
          _openCampusWorkspace(
            ref,
            service.id,
            initialService: service,
            initialFeature: action.id,
          ),
        );
        return;
      case CampusServiceActionRoute.learnCourses:
        unawaited(_showLearnCourses(actionContext, ref, service));
        return;
      case CampusServiceActionRoute.grades:
        unawaited(_showGrades(actionContext, ref, service));
        return;
      case CampusServiceActionRoute.exams:
        unawaited(_showExams(actionContext, ref, service));
        return;
      case CampusServiceActionRoute.learnAnnouncements:
        unawaited(_showLearnAnnouncements(actionContext, ref, service));
        return;
      case CampusServiceActionRoute.infoNews:
        unawaited(_showInfoNews(actionContext, ref, service));
        return;
      case CampusServiceActionRoute.useregAccount:
        unawaited(_showUseregAccount(actionContext, ref, service));
        return;
      case CampusServiceActionRoute.useregBalance:
        unawaited(_showUseregBalance(actionContext, ref, service));
        return;
      case CampusServiceActionRoute.useregDevices:
        unawaited(_showUseregDevices(actionContext, ref, service));
        return;
      case CampusServiceActionRoute.tunetStatus:
        unawaited(_showTunetStatus(actionContext, ref, service));
        return;
      case CampusServiceActionRoute.tunetDisconnect:
        unawaited(
          _showTunetStatus(actionContext, ref, service, allowDisconnect: true),
        );
        return;
      case CampusServiceActionRoute.libraryAreas:
        unawaited(_showLibraryAreas(actionContext, ref, service));
        return;
      case CampusServiceActionRoute.librarySeats:
        unawaited(_showLibrarySeatDialog(actionContext, ref, service));
        return;
      case CampusServiceActionRoute.librarySocketStatus:
        unawaited(_showLibrarySocketStatus(actionContext, ref, service));
        return;
      case CampusServiceActionRoute.classroom:
        unawaited(_showClassroom(actionContext, ref, service));
        return;
      case CampusServiceActionRoute.electricityRemainder:
        unawaited(_showElectricityRemainder(actionContext, ref, service));
        return;
      case CampusServiceActionRoute.electricityHistory:
        unawaited(_showElectricityHistory(actionContext, ref, service));
        return;
      case CampusServiceActionRoute.cardBalance:
        unawaited(_showCampusCardAccount(actionContext, ref, service));
        return;
      case CampusServiceActionRoute.cardTransactions:
        unawaited(_showCampusCardTransactions(actionContext, ref, service));
        return;
      case CampusServiceActionRoute.unsupported:
        _showUnsupportedAction(service, action);
    }
  }

  void _returnToAuthenticationFlow(WidgetRef ref) {
    _navigatorKey.currentState?.popUntil((route) => route.isFirst);
    ref.read(campusAuthProvider.notifier).requestLogin();
  }

  void _returnToCacheShell(WidgetRef ref, CampusRuntimeStatus status) {
    final username = status.username?.trim();
    if (status.state != 'expired' || username == null || username.isEmpty) {
      _returnToAuthenticationFlow(ref);
      return;
    }
    _navigatorKey.currentState?.popUntil((route) => route.isFirst);
    ref.read(campusAuthProvider.notifier).updateFromStatus(status);
  }

  void _showUnsupportedAction(ServiceItem service, ServiceAction action) {
    _showMessage('这项功能暂时无法使用，请刷新服务状态后重试。');
  }

  Future<void> _refreshService(
    BuildContext context,
    WidgetRef ref,
    ServiceItem service,
  ) async {
    ref.invalidate(serviceCatalogRepositoryProvider);
    switch (serviceRefreshRouteFor(service.id)) {
      case CampusServiceActionRoute.learnCourses:
        await _showLearnCourses(context, ref, service);
        return;
      case CampusServiceActionRoute.grades:
        await _showGrades(context, ref, service);
        return;
      case CampusServiceActionRoute.infoNews:
        await _showInfoNews(context, ref, service);
        return;
      case CampusServiceActionRoute.classroom:
        await _showClassroom(context, ref, service);
        return;
      case CampusServiceActionRoute.electricityRemainder:
        await _showElectricityRemainder(context, ref, service);
        return;
      case CampusServiceActionRoute.useregAccount:
        await _showUseregAccount(context, ref, service);
        return;
      case CampusServiceActionRoute.tunetStatus:
        await _showTunetStatus(context, ref, service);
        return;
      case CampusServiceActionRoute.libraryAreas:
        await _showLibraryAreas(context, ref, service);
        return;
      case CampusServiceActionRoute.cardBalance:
        await _showCampusCardAccount(context, ref, service);
        return;
      default:
        _showUnsupportedAction(
          service,
          const ServiceAction(id: 'refresh', label: '刷新数据'),
        );
    }
  }

  Future<void> _showGrades(
    BuildContext context,
    WidgetRef ref,
    ServiceItem service,
  ) async {
    final repository = await _readRegistrarRepository(ref);
    if (repository == null || !context.mounted) {
      return;
    }
    await showServicePage<void>(
      context: context,
      builder: (_) => RegistrarGradesActionDialog(
        repository: repository,
        onSessionExpired: () =>
            unawaited(_establishServiceSession(context, ref, service)),
        onError: (_) => _synchronizeServiceSession(ref),
      ),
    );
  }

  Future<void> _showExams(
    BuildContext context,
    WidgetRef ref,
    ServiceItem service,
  ) async {
    final repository = await _readRegistrarRepository(ref);
    if (repository == null || !context.mounted) {
      return;
    }
    await showServicePage<void>(
      context: context,
      builder: (_) => RegistrarExamsActionDialog(
        repository: repository,
        onSessionExpired: () =>
            unawaited(_establishServiceSession(context, ref, service)),
        onError: (_) => _synchronizeServiceSession(ref),
      ),
    );
  }

  Future<void> _showUseregAccount(
    BuildContext context,
    WidgetRef ref,
    ServiceItem service,
  ) async {
    await showServicePage<void>(
      context: context,
      builder: (_) => ServiceActionDialog<UseregAccount>(
        title: '网络自助账户',
        width: 520,
        height: 360,
        load: () => _readNetworkRuntime(
          ref,
        ).then((runtime) => runtime.loadUseregAccount()),
        errorMessage: _serviceActionErrorMessage,
        onSessionExpired: () => unawaited(_showUseregLoginDialog(context, ref)),
        onError: (_) => _synchronizeServiceSession(ref),
        contentBuilder: (_, account) => _WorkspaceFacts(
          headline: account.username,
          caption: _displayWireStatus(account.status),
          facts: {
            '姓名': account.realName,
            '用户组': account.userGroup,
            '位置': account.location,
            '允许设备数': '${account.allowedDevices}',
            '邮箱': account.contactEmail,
            '手机': account.contactPhone,
            '座机': account.contactLandline,
          },
        ),
      ),
    );
  }

  Future<void> _showUseregBalance(
    BuildContext context,
    WidgetRef ref,
    ServiceItem service,
  ) async {
    await showServicePage<void>(
      context: context,
      builder: (_) => ServiceActionDialog<UseregBalance>(
        title: '网络自助用量与余额',
        width: 520,
        height: 260,
        load: () => _readNetworkRuntime(
          ref,
        ).then((runtime) => runtime.loadUseregBalance()),
        errorMessage: _serviceActionErrorMessage,
        onSessionExpired: () => unawaited(_showUseregLoginDialog(context, ref)),
        onError: (_) => _synchronizeServiceSession(ref),
        contentBuilder: (_, balance) => _WorkspaceFacts(
          headline: balance.accountBalance,
          caption: '网络账户余额',
          facts: {
            '套餐': balance.productName,
            '已用流量': balance.usedBytes,
            '已用时长': balance.usedSeconds,
            '结算日期': balance.settlementDate,
          },
        ),
      ),
    );
  }

  Future<void> _showUseregDevices(
    BuildContext context,
    WidgetRef ref,
    ServiceItem service,
  ) async {
    await showServicePage<void>(
      context: context,
      builder: (_) => _UseregDevicesDialog(
        runtimeFuture: _readNetworkRuntime(ref),
        onChanged: () => ref.invalidate(serviceCatalogRepositoryProvider),
        onSessionExpired: () => unawaited(_showUseregLoginDialog(context, ref)),
      ),
    );
  }

  Future<void> _showTunetStatus(
    BuildContext context,
    WidgetRef ref,
    ServiceItem service, {
    bool allowDisconnect = false,
  }) async {
    await showServicePage<void>(
      context: context,
      builder: (_) => _TunetStatusDialog(
        runtimeFuture: _readNetworkRuntime(ref),
        allowDisconnect: allowDisconnect,
        onChanged: () => ref.invalidate(serviceCatalogRepositoryProvider),
        onSessionExpired: () => unawaited(_showTunetLoginDialog(context, ref)),
      ),
    );
  }

  /// Reads the real INFO news feed through the authenticated Rust session.
  /// The article link and session cookies stay inside Rust; selecting an item
  /// asks Rust for the normalized detail record rather than opening an
  /// unauthenticated web page from Flutter.
  Future<void> _showInfoNews(
    BuildContext context,
    WidgetRef ref,
    ServiceItem service,
  ) async {
    await showServicePage<void>(
      context: context,
      builder: (_) => _InfoNewsDialog(
        gatewayFuture: _readInfoRuntime(ref),
        onRequestError: (_) => ref.invalidate(serviceCatalogRepositoryProvider),
        onSessionExpired: () =>
            unawaited(_establishServiceSession(context, ref, service)),
      ),
    );
  }

  /// Reads Learn's real course list first, then asks Rust for announcements
  /// using the selected ID returned by that list. This route is deliberately
  /// separate from INFO news because the two services have different sessions,
  /// CSRF contracts, and response DTOs.
  Future<void> _showLearnAnnouncements(
    BuildContext context,
    WidgetRef ref,
    ServiceItem service,
  ) async {
    await showServicePage<void>(
      context: context,
      builder: (_) => LearnAnnouncementsDialog(
        gatewayFuture: _readLearnAnnouncementsRuntime(ref),
        onRequestError: (_) => ref.invalidate(serviceCatalogRepositoryProvider),
        onSessionExpired: () =>
            unawaited(_establishServiceSession(context, ref, service)),
      ),
    );
  }

  Future<void> _showLearnCourses(
    BuildContext context,
    WidgetRef ref,
    ServiceItem service,
  ) async {
    await showServicePage<void>(
      context: context,
      builder: (_) => ServiceActionDialog<LearnCourseList>(
        title: '网络学堂课程',
        width: 620,
        height: 460,
        load: () => _readLearnAnnouncementsRuntime(ref).then((runtime) async {
          final payload = runtime is LearnCourseListRuntimeGateway
              ? await (runtime as LearnCourseListRuntimeGateway)
                    .loadLearnCourseList()
              : learnCourseListFromLegacy(await runtime.loadLearnCourses());
          return validateLearnCourseList(payload);
        }),
        errorMessage: _serviceActionErrorMessage,
        onSessionExpired: () =>
            unawaited(_establishServiceSession(context, ref, service)),
        onError: (_) => _synchronizeServiceSession(ref),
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
                      title: '当前没有课程',
                      message: '当前学期没有可显示的课程',
                    )
                  : _WorkspaceCourses(courses: payload.courses, onOpen: null),
            ),
          ],
        ),
      ),
    );
  }

  Future<InfoNewsRuntimeGateway> _readInfoRuntime(WidgetRef ref) async {
    final runtime = await ref.read(campusRuntimeProvider.future);
    if (runtime case final InfoNewsRuntimeGateway info) {
      return info;
    }
    throw StateError('当前 runtime 没有 INFO 新闻能力');
  }

  Future<LearnAnnouncementsRuntimeGateway> _readLearnAnnouncementsRuntime(
    WidgetRef ref,
  ) async {
    final runtime = await ref.read(campusRuntimeProvider.future);
    if (runtime case final LearnAnnouncementsRuntimeGateway learn) {
      return learn;
    }
    throw StateError('当前 runtime 没有网络学堂公告能力');
  }

  Future<NetworkRuntimeGateway> _readNetworkRuntime(WidgetRef ref) async {
    final runtime = await ref.read(campusRuntimeProvider.future);
    if (runtime case final NetworkRuntimeGateway network) {
      return network;
    }
    throw StateError('当前 runtime 没有网络服务能力');
  }

  Future<CampusServiceSessionRuntimeGateway> _readServiceSessionRuntime(
    WidgetRef ref,
  ) async {
    final runtime = await ref.read(campusRuntimeProvider.future);
    if (runtime case final CampusServiceSessionRuntimeGateway sessionRuntime) {
      return sessionRuntime;
    }
    throw StateError('当前 runtime 没有服务会话能力');
  }

  Future<ServiceItem?> _runtimeService(
    CampusServiceSessionRuntimeGateway runtime,
    String serviceId,
  ) async {
    final catalog = await runtime.serviceCatalog();
    for (final service in ServiceCatalogMapper.fromBridge(catalog)) {
      if (service.id == serviceId) {
        return service;
      }
    }
    return null;
  }

  bool _isUsableService(ServiceItem service) {
    return service.status == ServiceStatus.available ||
        service.status == ServiceStatus.degraded;
  }

  String _serviceNotReadyMessage(String title, ServiceItem? service) {
    if (service == null) {
      return '$title服务目录未返回该服务，会话结果无法确认';
    }
    return '$title当前状态为“${service.resolvedStatusLabel}”，服务会话结果未确认';
  }

  Widget _valueLine(String label, String? value) {
    final normalized = _trimmedText(value);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Text('$label：${normalized.isEmpty ? '未提供' : normalized}'),
    );
  }

  String _serviceAuthenticationLabel(String value) {
    return switch (value.trim()) {
      'identity_session' => '统一认证',
      'service_session' => '服务登录',
      'identity_and_service_session' => '统一认证与服务登录',
      'anonymous' => '无需登录',
      'adapter_unavailable' => '暂未开放',
      _ => '已确认',
    };
  }

  Future<void> _establishServiceSession(
    BuildContext context,
    WidgetRef ref,
    ServiceItem service,
  ) async {
    var confirmed = false;
    await showServicePage<void>(
      context: context,
      builder: (_) => ServiceActionDialog<ServiceItem>(
        title: '建立${service.title}服务会话',
        width: 500,
        height: 240,
        load: () async {
          final runtime = await _readServiceSessionRuntime(ref);
          // An automatic Rust-side recovery may have paused at the primary
          // second-factor boundary before this legacy service dialog gets its
          // explicit "re-establish" callback.  Move the user back to the
          // shared verification surface instead of trying the same handoff
          // again or showing a generic service error.
          if (runtime case final CampusRuntimeGateway primary) {
            final current = await primary.status();
            if (current.state == 'expired' && current.username != null) {
              _returnToCacheShell(ref, current);
              throw StateError('统一认证已过期，当前显示已验证缓存');
            }
            if (current.state == 'requires_second_factor') {
              _navigatorKey.currentState?.popUntil((route) => route.isFirst);
              ref.read(campusAuthProvider.notifier).updateFromStatus(current);
              throw StateError('统一认证自动续接需要交互认证，请完成当前验证');
            }
          }
          final result = await runtime.establishServiceSession(
            service: service.id,
          );
          if (result.state == 'requires_second_factor') {
            _navigatorKey.currentState?.popUntil((route) => route.isFirst);
            ref.read(campusAuthProvider.notifier).updateFromStatus(result);
            throw StateError('统一认证自动续接需要交互认证，请完成当前验证');
          }
          if (result.state == 'expired' && result.username != null) {
            _returnToCacheShell(ref, result);
            throw StateError('统一认证已过期，当前显示已验证缓存');
          }
          if (result.error case final error?
              when _trimmedText(error).isNotEmpty) {
            throw StateError(_trimmedText(error));
          }
          if (result.state != 'authenticated') {
            throw StateError('服务会话结果未确认，请重试');
          }
          final actual = await _runtimeService(runtime, service.id);
          if (actual == null || !_isUsableService(actual)) {
            throw StateError(_serviceNotReadyMessage(service.title, actual));
          }
          confirmed = true;
          ref.invalidate(serviceCatalogRepositoryProvider);
          ref.invalidate(overviewProvider);
          return actual;
        },
        errorMessage: _serviceActionErrorMessage,
        onError: (_) => _synchronizeServiceSession(ref),
        contentBuilder: (_, actual) => Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('${actual.title}服务会话已确认'),
            const SizedBox(height: 12),
            _valueLine('当前状态', actual.resolvedStatusLabel),
            _valueLine(
              '认证来源',
              _serviceAuthenticationLabel(actual.authenticationSource),
            ),
          ],
        ),
      ),
    );
    if (confirmed && context.mounted) {
      _showMessage('${service.title}服务会话已确认');
    }
  }

  Future<void> _showTunetLoginDialog(
    BuildContext context,
    WidgetRef ref,
  ) async {
    final usernameController = TextEditingController();
    final passwordController = TextEditingController();
    final status = await showServicePage<CampusRuntimeStatus>(
      context: context,
      builder: (dialogContext) {
        var isSubmitting = false;
        String? errorMessage;

        return StatefulBuilder(
          builder: (context, setState) {
            Future<void> submit() async {
              final username = usernameController.text.trim();
              final password = passwordController.text;
              if (username.isEmpty || password.isEmpty) {
                setState(() => errorMessage = '请输入校园网账号和密码');
                return;
              }
              setState(() {
                isSubmitting = true;
                errorMessage = null;
              });
              try {
                final runtime = await _readServiceSessionRuntime(ref);
                final result = await runtime.loginTunet(
                  username: username,
                  password: password,
                );
                if (result.error case final error?
                    when _trimmedText(error).isNotEmpty) {
                  ref.invalidate(serviceCatalogRepositoryProvider);
                  if (dialogContext.mounted) {
                    setState(() => errorMessage = runtimeErrorMessage(error));
                  }
                  return;
                }
                // `loginTunet` returns the primary runtime status.  TUNet is
                // an independent service, so a signed-out primary identity
                // is compatible with a successfully proven TUNet session.
                // The service catalog below is the success proof for this
                // action.
                final actual = await _runtimeService(runtime, 'tunet');
                if (!isCampusServiceLoginConfirmed(result, actual)) {
                  ref.invalidate(serviceCatalogRepositoryProvider);
                  if (dialogContext.mounted) {
                    setState(
                      () =>
                          errorMessage = _serviceNotReadyMessage('校园网', actual),
                    );
                  }
                  return;
                }
                if (dialogContext.mounted) {
                  Navigator.of(dialogContext).pop(result);
                }
              } on Object catch (error) {
                ref.invalidate(serviceCatalogRepositoryProvider);
                if (dialogContext.mounted) {
                  setState(() => errorMessage = runtimeErrorMessage(error));
                }
              } finally {
                if (dialogContext.mounted) {
                  setState(() => isSubmitting = false);
                }
              }
            }

            return ServiceFeatureFrame(
              title: const Text('登录校园网'),
              content: SizedBox(
                width: 360,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Align(
                      alignment: Alignment.centerLeft,
                      child: Text('校园网使用独立网络账号。统一认证会话会继续保留。'),
                    ),
                    const SizedBox(height: 18),
                    TextField(
                      controller: usernameController,
                      autofocus: true,
                      enabled: !isSubmitting,
                      decoration: const InputDecoration(labelText: '校园网账号'),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: passwordController,
                      enabled: !isSubmitting,
                      obscureText: true,
                      decoration: const InputDecoration(labelText: '校园网密码'),
                      onSubmitted: isSubmitting ? null : (_) => submit(),
                    ),
                    if (errorMessage case final message?) ...[
                      const SizedBox(height: 12),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: Text(
                          message,
                          style: TextStyle(
                            color: Theme.of(context).colorScheme.error,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: isSubmitting
                      ? null
                      : () => Navigator.of(dialogContext).pop(),
                  child: const Text('取消'),
                ),
                FilledButton(
                  onPressed: isSubmitting ? null : submit,
                  child: isSubmitting
                      ? const SizedBox.square(
                          dimension: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Text('登录'),
                ),
              ],
            );
          },
        );
      },
    );
    usernameController.dispose();
    passwordController.dispose();

    if (status != null) {
      ref.invalidate(serviceCatalogRepositoryProvider);
      if (context.mounted) {
        _showMessage('校园网登录状态已确认');
      }
    }
  }

  Future<void> _showUseregLoginDialog(
    BuildContext context,
    WidgetRef ref,
  ) async {
    final initialUsername =
        ref.read(campusAuthProvider).value?.username?.trim() ?? '';
    final status = await showServicePage<CampusRuntimeStatus>(
      context: context,
      builder: (_) => _UseregLoginDialog(initialUsername: initialUsername),
    );

    if (status == null || !context.mounted) {
      return;
    }
    // USEREG has its own service session.  The returned status describes the
    // primary identity runtime and may legitimately be `signed_out`; the
    // catalog proof below is the only success criterion for this action.
    try {
      final runtime = await _readServiceSessionRuntime(ref);
      final actual = await _runtimeService(runtime, 'usereg');
      if (!isCampusServiceLoginConfirmed(status, actual)) {
        ref.invalidate(serviceCatalogRepositoryProvider);
        _showMessage(_serviceNotReadyMessage('网络自助', actual));
        return;
      }
      ref.invalidate(serviceCatalogRepositoryProvider);
      _showMessage('网络自助登录状态已确认');
    } on Object catch (error) {
      _reportActionError(ref, error);
    }
  }

  Future<CampusReadRuntimeGateway> _readRuntime(WidgetRef ref) async {
    final runtime = await ref.read(campusRuntimeProvider.future);
    if (runtime case final CampusReadRuntimeGateway readRuntime) {
      return readRuntime;
    }
    throw UnsupportedError('当前 runtime 没有校园服务读取能力');
  }

  Future<RegistrarReadRepository?> _readRegistrarRepository(
    WidgetRef ref,
  ) async {
    try {
      final runtime = await ref.read(campusRuntimeProvider.future);
      if (runtime case final RegistrarRuntimeGateway registrarRuntime) {
        return RegistrarReadRepository(gateway: registrarRuntime);
      }
      throw UnsupportedError('当前 runtime 没有教务读取能力');
    } on Object catch (error) {
      _reportActionError(ref, error);
      return null;
    }
  }

  Future<ClassroomRuntimeGateway> _readClassroomRuntime(WidgetRef ref) async {
    final runtime = await ref.read(campusRuntimeProvider.future);
    if (runtime case final ClassroomRuntimeGateway classroom) {
      return classroom;
    }
    throw UnsupportedError('当前 runtime 没有教室查询能力');
  }

  Future<ElectricityRuntimeGateway> _readElectricityRuntime(
    WidgetRef ref,
  ) async {
    final runtime = await ref.read(campusRuntimeProvider.future);
    if (runtime case final ElectricityRuntimeGateway electricity) {
      return electricity;
    }
    throw UnsupportedError('当前 runtime 没有电费查询能力');
  }

  Future<void> _showLibraryAreas(
    BuildContext context,
    WidgetRef ref,
    ServiceItem service,
  ) async {
    final runtime = await _readRuntime(ref);
    if (!context.mounted) return;
    final sourceAware = runtime is LibraryDirectoryResultRuntimeGateway
        ? runtime as LibraryDirectoryResultRuntimeGateway
        : null;

    Widget buildAreaList(Iterable<LibraryArea> areas) {
      final lines = <String>[];
      void addAreas(Iterable<LibraryArea> current, int depth) {
        for (final area in current) {
          if (lines.length >= 100) {
            return;
          }
          final indent = List<String>.filled(depth, '  ').join();
          final name = _trimmedText(area.name).isEmpty
              ? '未命名区域'
              : _trimmedText(area.name);
          final count = area.availableCount == null
              ? ''
              : ' · 可用 ${area.availableCount} 个';
          lines.add('$indent$name（编号 ${area.id}$count）');
          addAreas(area.childAreas, depth + 1);
        }
      }

      addAreas(areas, 0);
      if (lines.isEmpty) {
        return const ServiceActionEmptyView(
          title: '当前没有可用区域',
          message: '图书馆服务已确认当前没有可查询的区域',
        );
      }
      return ListView.builder(
        itemCount: lines.length,
        itemBuilder: (_, index) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Text(lines[index]),
        ),
      );
    }

    await showServicePage<void>(
      context: context,
      builder: (_) {
        void onSessionExpired() {
          unawaited(_establishServiceSession(context, ref, service));
        }

        if (sourceAware != null) {
          return ServiceActionDialog<LibraryAreaTreeResult>(
            title: '图书馆区域',
            width: 520,
            height: 420,
            load: () async => validateLibraryAreaTreeResult(
              await sourceAware.loadLibraryAreaTreeResult(),
            ),
            // Keep an empty stale result in the content path so its source
            // and outage reason remain visible instead of becoming a generic
            // live-looking empty dialog.
            errorMessage: _serviceActionErrorMessage,
            onSessionExpired: onSessionExpired,
            onError: (_) => _synchronizeServiceSession(ref),
            contentBuilder: (_, result) => Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _WorkspaceProvenanceNotice(
                  source: result.source,
                  status: result.status,
                  prefix: '区域目录',
                  generatedAt: result.generatedAt,
                  error: result.error,
                ),
                Expanded(child: buildAreaList(result.areas)),
              ],
            ),
          );
        }
        return ServiceActionDialog<LibraryAreaTree>(
          title: '图书馆区域',
          width: 520,
          height: 420,
          load: runtime.loadLibraryAreaTree,
          isEmpty: (tree) => _libraryAreaChoices(tree.areas).isEmpty,
          emptyTitle: '当前没有可用区域',
          emptyMessage: '当前没有可查询的区域',
          errorMessage: _serviceActionErrorMessage,
          onSessionExpired: onSessionExpired,
          onError: (_) => _synchronizeServiceSession(ref),
          contentBuilder: (_, tree) => buildAreaList(tree.areas),
        );
      },
    );
  }

  List<_LibraryAreaChoice> _libraryAreaChoices(Iterable<LibraryArea> areas) {
    final choices = <_LibraryAreaChoice>[];
    final seen = <BigInt>{};

    void visit(Iterable<LibraryArea> current, String parentLabel) {
      for (final area in current) {
        if (area.id <= BigInt.zero || area.isValid == false) {
          continue;
        }
        final name = _trimmedText(area.name).isEmpty
            ? '未命名区域'
            : _trimmedText(area.name);
        final label = parentLabel.isEmpty ? name : '$parentLabel / $name';
        if (seen.add(area.id)) {
          choices.add(_LibraryAreaChoice(area: area, label: label));
        }
        visit(area.childAreas, label);
      }
    }

    visit(areas, '');
    return choices;
  }

  Future<void> _showLibrarySeatDialog(
    BuildContext context,
    WidgetRef ref,
    ServiceItem service,
  ) async {
    await showServicePage<void>(
      context: context,
      builder: (_) => _LibrarySeatDialog(
        runtimeFuture: _readRuntime(ref),
        onSessionChanged: () => _synchronizeServiceSession(ref),
        onSessionExpired: () =>
            unawaited(_establishServiceSession(context, ref, service)),
      ),
    );
  }

  Future<void> _showLibrarySocketStatus(
    BuildContext context,
    WidgetRef ref,
    ServiceItem service,
  ) async {
    await showServicePage<void>(
      context: context,
      builder: (_) => _LibrarySocketStatusDialog(
        runtimeFuture: _readRuntime(ref),
        onSessionChanged: () => _synchronizeServiceSession(ref),
        onSessionExpired: () =>
            unawaited(_establishServiceSession(context, ref, service)),
      ),
    );
  }

  Future<void> _showClassroom(
    BuildContext context,
    WidgetRef ref,
    ServiceItem service,
  ) async {
    await showServicePage<void>(
      context: context,
      builder: (_) => _ClassroomDialog(
        runtimeFuture: _readClassroomRuntime(ref),
        onSessionChanged: () => _synchronizeServiceSession(ref),
        onSessionExpired: () =>
            unawaited(_establishServiceSession(context, ref, service)),
      ),
    );
  }

  Future<void> _showElectricityRemainder(
    BuildContext context,
    WidgetRef ref,
    ServiceItem service,
  ) async {
    await showServicePage<void>(
      context: context,
      builder: (_) => ServiceActionDialog<_ElectricityRemainderDisplay>(
        title: '宿舍电费余额',
        width: 500,
        height: 260,
        load: () async {
          final runtime = await _readElectricityRuntime(ref);
          final sourceAware =
              runtime is ElectricityRemainderResultRuntimeGateway
              ? runtime as ElectricityRemainderResultRuntimeGateway
              : null;
          if (sourceAware != null) {
            final result = validateElectricityRemainderResult(
              await sourceAware.loadElectricityRemainderResult(),
            );
            return _ElectricityRemainderDisplay(
              remainder: ElectricityRemainder(
                remainder: result.remainder,
                updateTime: result.updateTime,
              ),
              source: result.source,
              status: result.status,
              generatedAt: result.generatedAt,
              error: result.error,
            );
          }
          return _ElectricityRemainderDisplay(
            remainder: await runtime.loadElectricityRemainder(),
          );
        },
        errorMessage: _serviceActionErrorMessage,
        onSessionExpired: () =>
            unawaited(_establishServiceSession(context, ref, service)),
        onError: (_) => _synchronizeServiceSession(ref),
        contentBuilder: (_, display) => _WorkspaceElectricityRemainder(
          remainder: display.remainder,
          source: display.source,
          status: display.status,
          generatedAt: display.generatedAt,
          error: display.error,
        ),
      ),
    );
  }

  Future<void> _showElectricityHistory(
    BuildContext context,
    WidgetRef ref,
    ServiceItem service,
  ) async {
    await showServicePage<void>(
      context: context,
      builder: (_) => ServiceActionDialog<_ElectricityHistoryDisplay>(
        title: '宿舍电费缴费记录',
        width: 620,
        height: 440,
        load: () async {
          final runtime = await _readElectricityRuntime(ref);
          final sourceAware =
              runtime is ElectricityPaymentHistoryResultRuntimeGateway
              ? runtime as ElectricityPaymentHistoryResultRuntimeGateway
              : null;
          if (sourceAware != null) {
            final result = validateElectricityPaymentHistoryResult(
              await sourceAware.loadElectricityPaymentHistoryResult(),
            );
            return _ElectricityHistoryDisplay(
              history: ElectricityPaymentHistory(
                records: result.records,
                empty: result.empty,
              ),
              source: result.source,
              status: result.status,
              generatedAt: result.generatedAt,
              error: result.error,
            );
          }
          final history = await runtime.loadElectricityPaymentHistory();
          if (history.records.isEmpty && !history.empty) {
            throw StateError('电费缴费记录响应未确认');
          }
          return _ElectricityHistoryDisplay(history: history);
        },
        errorMessage: _serviceActionErrorMessage,
        onSessionExpired: () =>
            unawaited(_establishServiceSession(context, ref, service)),
        onError: (_) => _synchronizeServiceSession(ref),
        contentBuilder: (_, display) => _WorkspaceElectricityHistory(
          history: display.history,
          source: display.source,
          status: display.status,
          generatedAt: display.generatedAt,
          error: display.error,
        ),
      ),
    );
  }

  Future<void> _showCampusCardAccount(
    BuildContext context,
    WidgetRef ref,
    ServiceItem service,
  ) async {
    await showServicePage<void>(
      context: context,
      builder: (_) {
        void onSessionExpired() {
          unawaited(_establishServiceSession(context, ref, service));
        }

        return FutureBuilder<CampusReadRuntimeGateway>(
          future: _readRuntime(ref),
          builder: (context, snapshot) {
            if (snapshot.hasError) {
              return ServiceActionErrorView(
                message: _serviceActionErrorMessage(snapshot.error!),
                onRetry: () => Navigator.of(context).maybePop(),
              );
            }
            if (!snapshot.hasData) {
              return const ServiceActionLoadingView();
            }
            final runtime = snapshot.requireData;
            final sourceAware = runtime is CampusCardAccountResultRuntimeGateway
                ? runtime as CampusCardAccountResultRuntimeGateway
                : null;
            if (sourceAware != null) {
              return ServiceActionDialog<CampusCardAccountResult>(
                title: '校园卡账户',
                width: 520,
                height: 340,
                load: () async => validateCampusCardAccountResult(
                  await sourceAware.loadCampusCardAccountResult(),
                ),
                errorMessage: _serviceActionErrorMessage,
                onSessionExpired: onSessionExpired,
                onError: (_) => _synchronizeServiceSession(ref),
                contentBuilder: (_, result) =>
                    _WorkspaceCampusCardAccount(result: result),
              );
            }
            return ServiceActionDialog<CampusCardAccount>(
              title: '校园卡账户',
              width: 520,
              height: 340,
              load: runtime.loadCampusCardAccount,
              errorMessage: _serviceActionErrorMessage,
              onSessionExpired: onSessionExpired,
              onError: (_) => _synchronizeServiceSession(ref),
              contentBuilder: (_, account) => _WorkspaceFacts(
                headline: _formatCents(account.balanceCents),
                caption: '账户余额',
                facts: {
                  '持卡人': account.displayName,
                  '部门': account.departmentName,
                  '卡状态': account.cardStatus,
                  '生效时间': account.effectiveAt,
                  '有效期至': account.validUntil,
                  '日限额': _formatCents(account.dailyLimitCents),
                  '单笔限额': _formatCents(account.oneTimeLimitCents),
                  '最近交易': account.lastTransactionAt,
                },
              ),
            );
          },
        );
      },
    );
  }

  Future<void> _showCampusCardTransactions(
    BuildContext context,
    WidgetRef ref,
    ServiceItem service,
  ) async {
    final end = DateTime.now();
    final start = end.subtract(const Duration(days: 7));
    final startDate = _dateText(start);
    final endDate = _dateText(end);
    await showServicePage<void>(
      context: context,
      builder: (_) => ServiceActionDialog<_CampusCardTransactionsDisplay>(
        title: '校园卡流水（$startDate 至 $endDate）',
        width: 560,
        height: 420,
        load: () async {
          final runtime = await _readRuntime(ref);
          final sourceAware =
              runtime is CampusCardTransactionsResultRuntimeGateway
              ? runtime as CampusCardTransactionsResultRuntimeGateway
              : null;
          if (sourceAware != null) {
            final result = validateCampusCardTransactionsResult(
              await sourceAware.loadCampusCardTransactionsResult(
                startDate: startDate,
                endDate: endDate,
              ),
              startDate: startDate,
              endDate: endDate,
            );
            return _CampusCardTransactionsDisplay(
              report: CampusCardTransactionReport(
                transactions: result.transactions,
              ),
              source: result.source,
              status: result.status,
              generatedAt: result.generatedAt,
              error: result.error,
            );
          }
          return _CampusCardTransactionsDisplay(
            report: await runtime.loadCampusCardTransactions(
              startDate: startDate,
              endDate: endDate,
            ),
          );
        },
        errorMessage: _serviceActionErrorMessage,
        onSessionExpired: () =>
            unawaited(_establishServiceSession(context, ref, service)),
        onError: (_) => _synchronizeServiceSession(ref),
        contentBuilder: (_, display) => _WorkspaceTransactionReport(
          report: display.report,
          source: display.source,
          status: display.status,
          generatedAt: display.generatedAt,
          error: display.error,
        ),
      ),
    );
  }

  void _showMessage(String message) {
    final messenger = _scaffoldMessengerKey.currentState;
    if (messenger == null) {
      return;
    }
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  void _reportActionError(WidgetRef ref, Object error) {
    // A failed read can also mean that Rust expired the service session. Ask
    // the catalog to re-read its coarse state before showing the sanitized
    // error, so the next detail view cannot keep advertising stale actions.
    _synchronizeServiceSession(ref);
    _showMessage(_serviceActionErrorMessage(error));
  }

  FPlatformVariant get _foruiPlatform {
    return switch (defaultTargetPlatform) {
      TargetPlatform.android => .android,
      TargetPlatform.iOS => .iOS,
      TargetPlatform.windows => .windows,
      TargetPlatform.linux => .linux,
      TargetPlatform.macOS => .macOS,
      TargetPlatform.fuchsia => .fuchsia,
    };
  }
}

class _TunetStatusDialog extends StatefulWidget {
  const _TunetStatusDialog({
    required this.runtimeFuture,
    required this.allowDisconnect,
    required this.onChanged,
    required this.onSessionExpired,
  });

  final Future<NetworkRuntimeGateway> runtimeFuture;
  final bool allowDisconnect;
  final VoidCallback onChanged;
  final VoidCallback onSessionExpired;

  @override
  State<_TunetStatusDialog> createState() => _TunetStatusDialogState();
}

class _TunetStatusDialogState extends State<_TunetStatusDialog> {
  NetworkRuntimeGateway? _runtime;
  TunetNetworkStatus? _status;
  String? _errorMessage;
  var _isBusy = false;
  var _generation = 0;

  @override
  void initState() {
    super.initState();
    Future<void>.microtask(_reload);
  }

  Future<void> _reload() async {
    if (_isBusy) {
      return;
    }
    final generation = ++_generation;
    setState(() {
      _isBusy = true;
      _status = null;
      _errorMessage = null;
    });
    try {
      _runtime ??= await widget.runtimeFuture;
      final status = await _runtime!.loadTunetStatus();
      if (!mounted || generation != _generation) {
        return;
      }
      setState(() {
        _status = status;
        _errorMessage = null;
      });
    } on Object catch (error) {
      widget.onChanged();
      if (!mounted || generation != _generation) {
        return;
      }
      setState(() => _errorMessage = runtimeErrorMessage(error));
    } finally {
      if (mounted && generation == _generation) {
        setState(() => _isBusy = false);
      }
    }
  }

  Future<void> _disconnect() async {
    final status = _status;
    final runtime = _runtime;
    if (_isBusy ||
        status == null ||
        runtime == null ||
        !status.online ||
        status.state != 'online') {
      return;
    }
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (confirmContext) => AlertDialog(
        title: const Text('断开校园网'),
        content: const Text('确定断开当前校园网连接吗？'),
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
    if (confirmed != true || !mounted) {
      return;
    }
    setState(() {
      _isBusy = true;
      _status = null;
      _errorMessage = null;
    });
    try {
      final disconnected = await runtime.disconnectTunet();
      if (!disconnected.online && disconnected.state == 'offline') {
        if (mounted) {
          setState(() => _status = disconnected);
          widget.onChanged();
        }
        return;
      }
      if (mounted) {
        setState(() => _errorMessage = '校园网断开状态未确认，请刷新后重试');
      }
      widget.onChanged();
    } on Object catch (error) {
      widget.onChanged();
      if (mounted) {
        setState(() => _errorMessage = runtimeErrorMessage(error));
      }
    } finally {
      if (mounted) {
        setState(() => _isBusy = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final status = _status;
    final content = status == null && _errorMessage == null
        ? const ServiceActionLoadingView(message: '正在读取校园网状态…')
        : status == null
        ? ServiceActionErrorView(
            message: _errorMessage ?? '校园网状态未确认，请重试',
            sessionExpired: isServiceSessionProblem(_errorMessage ?? ''),
            onRetry: _reload,
          )
        : _WorkspaceNetworkStatusCard(
            status: status,
            busy: _isBusy,
            errorMessage: _errorMessage,
          );

    return ServiceFeatureFrame(
      title: const Text('校园网状态'),
      content: SizedBox(width: 620, height: 330, child: content),
      actions: [
        if (isServiceSessionProblem(_errorMessage ?? ''))
          TextButton(
            onPressed: _isBusy
                ? null
                : () {
                    recoverServiceSession(context, widget.onSessionExpired);
                  },
            child: const Text('重新登录'),
          ),
        TextButton(
          onPressed: _isBusy ? null : _reload,
          child: const Text('刷新'),
        ),
        if (widget.allowDisconnect && status?.online == true)
          FilledButton.tonal(
            onPressed: _isBusy ? null : _disconnect,
            child: const Text('断开'),
          ),
        const ServiceCloseButton(),
      ],
    );
  }
}

class _UseregDevicesDialog extends StatefulWidget {
  const _UseregDevicesDialog({
    required this.runtimeFuture,
    required this.onChanged,
    required this.onSessionExpired,
  });

  final Future<NetworkRuntimeGateway> runtimeFuture;
  final VoidCallback onChanged;
  final VoidCallback onSessionExpired;

  @override
  State<_UseregDevicesDialog> createState() => _UseregDevicesDialogState();
}

class _UseregDevicesDialogState extends State<_UseregDevicesDialog> {
  NetworkRuntimeGateway? _runtime;
  List<UseregDevice>? _devices;
  String? _errorMessage;
  var _isBusy = false;

  @override
  void initState() {
    super.initState();
    Future<void>.microtask(_reload);
  }

  Future<void> _reload() async {
    if (_isBusy) {
      return;
    }
    setState(() {
      _isBusy = true;
      _devices = null;
      _errorMessage = null;
    });
    try {
      _runtime ??= await widget.runtimeFuture;
      final devices = await _runtime!.loadUseregDevices();
      if (!mounted) {
        return;
      }
      setState(() {
        _devices = List<UseregDevice>.unmodifiable(devices);
        _errorMessage = null;
      });
    } on Object catch (error) {
      widget.onChanged();
      if (mounted) {
        setState(() => _errorMessage = runtimeErrorMessage(error));
      }
    } finally {
      if (mounted) {
        setState(() => _isBusy = false);
      }
    }
  }

  Future<void> _disconnect(UseregDevice device) async {
    final runtime = _runtime;
    if (_isBusy || runtime == null) {
      return;
    }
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
    if (confirmed != true || !mounted) {
      return;
    }
    setState(() {
      _isBusy = true;
      _devices = null;
      _errorMessage = null;
    });
    try {
      final disconnectResult = await runtime.disconnectUseregDevice(
        index: device.index,
      );
      if (disconnectResult.error case final error?
          when _trimmedText(error).isNotEmpty) {
        throw StateError(_trimmedText(error));
      }
      final refreshed = await runtime.loadUseregDevices();
      if (refreshed.any((candidate) => _sameUseregDevice(candidate, device))) {
        throw StateError('设备断开状态未确认，请刷新后重试');
      }
      if (mounted) {
        setState(() => _devices = List<UseregDevice>.unmodifiable(refreshed));
        widget.onChanged();
      }
    } on Object catch (error) {
      widget.onChanged();
      if (mounted) {
        setState(() => _errorMessage = runtimeErrorMessage(error));
      }
    } finally {
      if (mounted) {
        setState(() => _isBusy = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final devices = _devices;
    final body = devices == null && _errorMessage == null
        ? const ServiceActionLoadingView(message: '正在读取在线设备…')
        : devices == null
        ? ServiceActionErrorView(
            message: _errorMessage ?? '在线设备未确认，请重试',
            sessionExpired: isServiceSessionProblem(_errorMessage ?? ''),
            onRetry: _reload,
          )
        : devices.isEmpty
        ? const ServiceActionEmptyView(
            title: '当前没有在线设备',
            message: '服务已确认当前没有在线设备',
          )
        : Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _WorkspaceMetricStrip(
                items: [
                  _WorkspaceMetricData(
                    label: '在线设备',
                    value: '${devices.length}',
                    icon: Icons.devices_outlined,
                    accent: ThyouThemeExtension.of(context).success,
                  ),
                  _WorkspaceMetricData(
                    label: '可断开设备',
                    value: '${devices.length}',
                    icon: Icons.power_settings_new_outlined,
                  ),
                ],
              ),
              const SizedBox(height: 14),
              if (_isBusy) const LinearProgressIndicator(),
              if (_isBusy) const SizedBox(height: 12),
              Expanded(
                child: ListView.separated(
                  itemCount: devices.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 9),
                  itemBuilder: (_, index) {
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
                        onPressed: _isBusy ? null : () => _disconnect(device),
                        child: const Text('断开'),
                      ),
                    );
                  },
                ),
              ),
              if (_errorMessage case final message?) ...[
                const SizedBox(height: 12),
                Text(
                  message,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ],
            ],
          );

    return ServiceFeatureFrame(
      title: const Text('网络自助在线设备'),
      content: SizedBox(width: 680, height: 460, child: body),
      actions: [
        if (isServiceSessionProblem(_errorMessage ?? ''))
          TextButton(
            onPressed: _isBusy
                ? null
                : () {
                    recoverServiceSession(context, widget.onSessionExpired);
                  },
            child: const Text('重新登录'),
          ),
        TextButton(
          onPressed: _isBusy ? null : _reload,
          child: const Text('刷新'),
        ),
        const ServiceCloseButton(),
      ],
    );
  }
}

bool _sameUseregDevice(UseregDevice left, UseregDevice right) {
  return _trimmedText(left.ip4) == _trimmedText(right.ip4) &&
      _trimmedText(left.ip6) == _trimmedText(right.ip6) &&
      _trimmedText(left.loggedAt) == _trimmedText(right.loggedAt) &&
      _trimmedText(left.authPermission) == _trimmedText(right.authPermission) &&
      _trimmedText(left.macSuffix) == _trimmedText(right.macSuffix);
}

String _trimmedText(String? value) => value?.trim() ?? '';

List<_LibraryAreaChoice> _flattenLibraryAreaChoices(
  Iterable<LibraryArea> areas,
) {
  final choices = <_LibraryAreaChoice>[];
  final seen = <BigInt>{};

  void visit(Iterable<LibraryArea> current, String parentLabel) {
    for (final area in current) {
      if (area.id <= BigInt.zero || area.isValid == false) {
        continue;
      }
      final name = _trimmedText(area.name).isEmpty
          ? '未命名区域'
          : _trimmedText(area.name);
      final label = parentLabel.isEmpty ? name : '$parentLabel / $name';
      if (seen.add(area.id)) {
        choices.add(_LibraryAreaChoice(area: area, label: label));
      }
      visit(area.childAreas, label);
    }
  }

  visit(areas, '');
  return choices;
}

class _LibrarySeatDialog extends StatefulWidget {
  const _LibrarySeatDialog({
    required this.runtimeFuture,
    required this.onSessionChanged,
    required this.onSessionExpired,
  });

  final Future<CampusReadRuntimeGateway> runtimeFuture;
  final VoidCallback onSessionChanged;
  final VoidCallback onSessionExpired;

  @override
  State<_LibrarySeatDialog> createState() => _LibrarySeatDialogState();
}

class _LibrarySeatDialogState extends State<_LibrarySeatDialog> {
  CampusReadRuntimeGateway? _runtime;
  LibraryDirectoryResultRuntimeGateway? _directoryGateway;
  LibraryAreaTreeResult? _areaResult;
  LibraryDaySegmentsResult? _segmentResult;
  List<_LibraryAreaChoice> _choices = const [];
  _LibraryAreaChoice? _selectedArea;
  List<LibraryDaySegment> _segments = const [];
  LibraryDaySegment? _selectedSegment;
  LibrarySeatAvailability? _availability;
  String? _errorMessage;
  String _errorScope = 'area';
  var _areaResponseReceived = false;
  var _segmentResponseReceived = false;
  var _isBusy = false;

  @override
  void initState() {
    super.initState();
    Future<void>.microtask(_initialize);
  }

  Future<void> _initialize() async {
    if (_isBusy) {
      return;
    }
    setState(() {
      _isBusy = true;
      _directoryGateway = null;
      _areaResult = null;
      _segmentResult = null;
      _choices = const [];
      _selectedArea = null;
      _segments = const [];
      _selectedSegment = null;
      _availability = null;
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
      final areaResult = sourceAware == null
          ? null
          : validateLibraryAreaTreeResult(
              await sourceAware.loadLibraryAreaTreeResult(),
            );
      final areas =
          areaResult?.areas ?? (await runtime.loadLibraryAreaTree()).areas;
      final choices = _flattenLibraryAreaChoices(areas);
      if (!mounted) {
        return;
      }
      setState(() {
        _directoryGateway = sourceAware;
        _areaResult = areaResult;
        _choices = List<_LibraryAreaChoice>.unmodifiable(choices);
        _selectedArea = choices.isEmpty ? null : choices.first;
        _areaResponseReceived = true;
      });
      if (choices.isEmpty) {
        return;
      }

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
            (await runtime.loadLibraryDaySegments(sectionId: areaId)).segments;
        if (!mounted) {
          return;
        }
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
    } on Object catch (error) {
      if (mounted) {
        setState(() {
          _errorScope = 'area';
          _errorMessage = runtimeErrorMessage(error);
        });
        widget.onSessionChanged();
      }
    } finally {
      if (mounted) {
        setState(() => _isBusy = false);
      }
    }
  }

  Future<void> _loadSegments() async {
    final runtime = _runtime;
    final area = _selectedArea;
    if (_isBusy || runtime == null || area == null) {
      return;
    }
    setState(() {
      _isBusy = true;
      _segments = const [];
      _selectedSegment = null;
      _segmentResult = null;
      _availability = null;
      _segmentResponseReceived = false;
      _errorMessage = null;
    });
    try {
      final sourceAware = _directoryGateway;
      final segmentResult = sourceAware == null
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
      if (mounted) {
        setState(() => _isBusy = false);
      }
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
      _availability = null;
      _errorScope = 'seats';
      _errorMessage = null;
    });
    try {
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
          _errorMessage = null;
        });
      }
    } on Object catch (error) {
      if (mounted) {
        setState(() => _errorMessage = runtimeErrorMessage(error));
        widget.onSessionChanged();
      }
    } finally {
      if (mounted) {
        setState(() => _isBusy = false);
      }
    }
  }

  Future<void> _retry() {
    if (_errorScope == 'area' || !_areaResponseReceived) {
      return _initialize();
    }
    if (_errorScope == 'segments' || !_segmentResponseReceived) {
      return _loadSegments();
    }
    return _loadSeats();
  }

  Widget _resultContent() {
    final availability = _availability;
    if (availability == null) {
      return const SizedBox.shrink();
    }
    if (availability.seats.isEmpty) {
      return const ServiceActionEmptyView(
        title: '该时间段没有座位',
        message: '服务已确认当前区域和时间段没有可显示的座位',
      );
    }
    final available = availability.seats.where((seat) => seat.isValid).length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _WorkspaceMetricStrip(
          items: [
            _WorkspaceMetricData(
              label: '座位总数',
              value: '${availability.seats.length}',
              icon: Icons.event_seat_outlined,
            ),
            _WorkspaceMetricData(
              label: '当前可用',
              value: '$available',
              icon: Icons.check_circle_outline,
              accent: ThyouThemeExtension.of(context).success,
            ),
          ],
        ),
        const SizedBox(height: 14),
        Expanded(
          child: ListView.separated(
            itemCount: availability.seats.length,
            separatorBuilder: (_, _) => const SizedBox(height: 9),
            itemBuilder: (_, index) {
              final seat = availability.seats[index];
              return _WorkspaceRecordCard(
                icon: Icons.event_seat_outlined,
                title: seat.name,
                subtitle: '座位编号 ${seat.id} · 区域类型 ${seat.areaType}',
                trailing: seat.isValid ? '可用' : '不可用',
                trailingColor: seat.isValid
                    ? ThyouThemeExtension.of(context).success
                    : Theme.of(context).colorScheme.onSurfaceVariant,
                badge: _WorkspaceStatusPill(
                  label: seat.isValid ? '可使用' : '暂不可用',
                  positive: seat.isValid,
                  icon: seat.isValid
                      ? Icons.check_circle_outline
                      : Icons.block_outlined,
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
    final choices = _choices;
    final selectedArea = _selectedArea;
    final selectedSegment = _selectedSegment;
    final areaResult = _areaResult;
    final segmentResult = _segmentResult;
    final body = !_areaResponseReceived && _errorMessage == null
        ? const ServiceActionLoadingView(message: '正在读取图书馆区域…')
        : !_areaResponseReceived
        ? ServiceActionErrorView(
            message: _errorMessage ?? '图书馆区域未确认，请重试',
            sessionExpired: isServiceSessionProblem(_errorMessage ?? ''),
            onRetry: _retry,
          )
        : choices.isEmpty
        ? Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (areaResult != null)
                _WorkspaceProvenanceNotice(
                  source: areaResult.source,
                  status: areaResult.status,
                  prefix: '区域目录',
                  generatedAt: areaResult.generatedAt,
                  error: areaResult.error,
                ),
              const Expanded(
                child: ServiceActionEmptyView(
                  title: '当前没有可查询区域',
                  message: '当前没有可查询的区域',
                ),
              ),
            ],
          )
        : Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (areaResult != null)
                _WorkspaceProvenanceNotice(
                  source: areaResult.source,
                  status: areaResult.status,
                  prefix: '区域目录',
                  generatedAt: areaResult.generatedAt,
                  error: areaResult.error,
                ),
              DropdownButtonFormField<_LibraryAreaChoice>(
                isExpanded: true,
                initialValue: selectedArea,
                decoration: const InputDecoration(labelText: '图书馆区域'),
                items: [
                  for (final choice in choices)
                    DropdownMenuItem<_LibraryAreaChoice>(
                      value: choice,
                      child: Text(choice.label),
                    ),
                ],
                onChanged: _isBusy
                    ? null
                    : (value) {
                        if (value == null) {
                          return;
                        }
                        setState(() {
                          _selectedArea = value;
                          _errorMessage = null;
                        });
                        unawaited(_loadSegments());
                      },
              ),
              const SizedBox(height: 12),
              if (!_segmentResponseReceived && _isBusy)
                const LinearProgressIndicator(),
              if (!_segmentResponseReceived && _isBusy)
                const SizedBox(height: 12),
              if (_segmentResponseReceived && _segments.isEmpty)
                Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (segmentResult != null)
                      _WorkspaceProvenanceNotice(
                        source: segmentResult.source,
                        status: segmentResult.status,
                        prefix: '开放时段',
                        generatedAt: segmentResult.generatedAt,
                        error: segmentResult.error,
                      ),
                    const ServiceActionEmptyView(
                      title: '该区域没有开放时间段',
                      message: '当前区域没有可查询的时间段',
                    ),
                  ],
                )
              else ...[
                if (segmentResult != null)
                  _WorkspaceProvenanceNotice(
                    source: segmentResult.source,
                    status: segmentResult.status,
                    prefix: '开放时段',
                    generatedAt: segmentResult.generatedAt,
                    error: segmentResult.error,
                  ),
                DropdownButtonFormField<LibraryDaySegment>(
                  isExpanded: true,
                  initialValue: selectedSegment,
                  decoration: const InputDecoration(labelText: '开放时间段'),
                  items: [
                    for (final segment in _segments)
                      DropdownMenuItem<LibraryDaySegment>(
                        value: segment,
                        child: Text(
                          '${segment.day} ${segment.startTime}–${segment.endTime}（${segment.id}）',
                        ),
                      ),
                  ],
                  onChanged: _isBusy || _segments.isEmpty
                      ? null
                      : (value) => setState(() {
                          _selectedSegment = value;
                          _availability = null;
                          _errorMessage = null;
                        }),
                ),
                const SizedBox(height: 8),
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                    onPressed: _isBusy ? null : _loadSegments,
                    icon: const Icon(Icons.sync),
                    label: const Text('重新读取时间段'),
                  ),
                ),
                if (_availability != null) ...[
                  const SizedBox(height: 12),
                  Text('服务返回 ${_availability!.seats.length} 个座位'),
                  const SizedBox(height: 4),
                  Expanded(child: _resultContent()),
                ] else if (_errorMessage == null)
                  const Expanded(child: Center(child: Text('选择时间段后查询座位'))),
              ],
              if (_errorMessage case final message?) ...[
                const SizedBox(height: 10),
                Text(
                  message,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
                OutlinedButton.icon(
                  onPressed: _isBusy ? null : _retry,
                  icon: const Icon(Icons.refresh),
                  label: const Text('重试当前请求'),
                ),
              ],
            ],
          );

    return ServiceFeatureFrame(
      title: const Text('查询图书馆座位'),
      content: SizedBox(width: 600, height: 520, child: body),
      actions: [
        if (isServiceSessionProblem(_errorMessage ?? ''))
          TextButton(
            onPressed: _isBusy
                ? null
                : () {
                    recoverServiceSession(context, widget.onSessionExpired);
                  },
            child: const Text('重新建立会话'),
          ),
        FilledButton(
          onPressed: _isBusy || selectedSegment == null ? null : _loadSeats,
          child: _isBusy
              ? const SizedBox.square(
                  dimension: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Text('查询座位'),
        ),
        const ServiceCloseButton(),
      ],
    );
  }
}

class _LibrarySocketStatusDialog extends StatefulWidget {
  const _LibrarySocketStatusDialog({
    required this.runtimeFuture,
    required this.onSessionChanged,
    required this.onSessionExpired,
  });

  final Future<CampusReadRuntimeGateway> runtimeFuture;
  final VoidCallback onSessionChanged;
  final VoidCallback onSessionExpired;

  @override
  State<_LibrarySocketStatusDialog> createState() =>
      _LibrarySocketStatusDialogState();
}

class _LibrarySocketStatusDialogState
    extends State<_LibrarySocketStatusDialog> {
  CampusReadRuntimeGateway? _runtime;
  LibraryAreaTreeResult? _areaResult;
  List<_LibraryAreaChoice> _choices = const [];
  _LibraryAreaChoice? _selectedArea;
  LibrarySocketStatuses? _statuses;
  String? _errorMessage;
  var _areaResponseReceived = false;
  var _isBusy = false;

  @override
  void initState() {
    super.initState();
    Future<void>.microtask(_initialize);
  }

  Future<void> _initialize() async {
    if (_isBusy) {
      return;
    }
    setState(() {
      _isBusy = true;
      _areaResult = null;
      _choices = const [];
      _selectedArea = null;
      _statuses = null;
      _errorMessage = null;
      _areaResponseReceived = false;
    });
    try {
      _runtime ??= await widget.runtimeFuture;
      final runtime = _runtime!;
      final sourceAware = runtime is LibraryDirectoryResultRuntimeGateway
          ? runtime as LibraryDirectoryResultRuntimeGateway
          : null;
      final areaResult = sourceAware == null
          ? null
          : validateLibraryAreaTreeResult(
              await sourceAware.loadLibraryAreaTreeResult(),
            );
      final areas =
          areaResult?.areas ?? (await runtime.loadLibraryAreaTree()).areas;
      final choices = _flattenLibraryAreaChoices(areas);
      if (!mounted) {
        return;
      }
      setState(() {
        _areaResult = areaResult;
        _choices = List<_LibraryAreaChoice>.unmodifiable(choices);
        _selectedArea = choices.isEmpty ? null : choices.first;
        _areaResponseReceived = true;
      });
      if (choices.isNotEmpty) {
        await _loadStatusFor(choices.first.area.id);
      }
    } on Object catch (error) {
      if (mounted) {
        setState(() => _errorMessage = _serviceActionErrorMessage(error));
        widget.onSessionChanged();
      }
    } finally {
      if (mounted) {
        setState(() => _isBusy = false);
      }
    }
  }

  Future<void> _loadStatusFor(BigInt sectionId) async {
    final runtime = _runtime;
    if (runtime == null) {
      return;
    }
    if (mounted) {
      setState(() {
        _isBusy = true;
        _statuses = null;
        _errorMessage = null;
      });
    }
    try {
      final statuses = await runtime.loadLibrarySocketStatus(
        sectionId: sectionId,
      );
      if (mounted) {
        setState(() {
          _statuses = statuses;
          _errorMessage = null;
        });
      }
    } on Object catch (error) {
      if (mounted) {
        setState(() => _errorMessage = _serviceActionErrorMessage(error));
        widget.onSessionChanged();
      }
    } finally {
      if (mounted) {
        setState(() => _isBusy = false);
      }
    }
  }

  Future<void> _loadSelectedStatus() async {
    final area = _selectedArea;
    if (_isBusy || area == null) {
      return;
    }
    await _loadStatusFor(area.area.id);
  }

  Widget _resultContent() {
    final statuses = _statuses;
    if (statuses == null) {
      return const SizedBox.shrink();
    }
    if (statuses.records.isEmpty) {
      return const ServiceActionEmptyView(
        title: '当前没有插座状态记录',
        message: '图书馆服务已确认该区域暂时没有插座记录',
      );
    }
    final available = statuses.records
        .where((record) => record.status == LibrarySocketState.available)
        .length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _WorkspaceMetricStrip(
          items: [
            _WorkspaceMetricData(
              label: '检测插座',
              value: '${statuses.records.length}',
              icon: Icons.power_outlined,
            ),
            _WorkspaceMetricData(
              label: '当前可用',
              value: '$available',
              icon: Icons.power_rounded,
              accent: ThyouThemeExtension.of(context).success,
            ),
          ],
        ),
        const SizedBox(height: 14),
        Expanded(
          child: ListView.separated(
            itemCount: statuses.records.length,
            separatorBuilder: (_, _) => const SizedBox(height: 9),
            itemBuilder: (_, index) {
              final record = statuses.records[index];
              final state = _librarySocketStateLabel(record.status);
              final isAvailable = record.status == LibrarySocketState.available;
              return _WorkspaceRecordCard(
                icon: Icons.power_outlined,
                title: '座位 ${record.seatId}',
                subtitle: '插座状态',
                trailing: state,
                trailingColor: isAvailable
                    ? ThyouThemeExtension.of(context).success
                    : Theme.of(context).colorScheme.onSurfaceVariant,
                badge: _WorkspaceStatusPill(
                  label: state,
                  positive: isAvailable,
                  warning: record.status == LibrarySocketState.unknown,
                  icon: isAvailable
                      ? Icons.check_circle_outline
                      : record.status == LibrarySocketState.unknown
                      ? Icons.help_outline
                      : Icons.power_off_outlined,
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
    final choices = _choices;
    final selectedArea = _selectedArea;
    final areaResult = _areaResult;
    final body = !_areaResponseReceived && _errorMessage == null
        ? const ServiceActionLoadingView(message: '正在读取图书馆区域…')
        : !_areaResponseReceived
        ? ServiceActionErrorView(
            message: _errorMessage ?? '图书馆区域未确认，请重试',
            sessionExpired: isServiceSessionProblem(_errorMessage ?? ''),
            onRetry: _initialize,
          )
        : choices.isEmpty
        ? Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (areaResult != null)
                _WorkspaceProvenanceNotice(
                  source: areaResult.source,
                  status: areaResult.status,
                  prefix: '区域目录',
                  generatedAt: areaResult.generatedAt,
                  error: areaResult.error,
                ),
              const Expanded(
                child: ServiceActionEmptyView(
                  title: '当前没有可查询区域',
                  message: '当前没有可查询的区域',
                ),
              ),
            ],
          )
        : Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (areaResult != null)
                _WorkspaceProvenanceNotice(
                  source: areaResult.source,
                  status: areaResult.status,
                  prefix: '区域目录',
                  generatedAt: areaResult.generatedAt,
                  error: areaResult.error,
                ),
              DropdownButtonFormField<_LibraryAreaChoice>(
                isExpanded: true,
                initialValue: selectedArea,
                decoration: const InputDecoration(labelText: '图书馆区域'),
                items: [
                  for (final choice in choices)
                    DropdownMenuItem<_LibraryAreaChoice>(
                      value: choice,
                      child: Text(choice.label),
                    ),
                ],
                onChanged: _isBusy
                    ? null
                    : (value) {
                        if (value == null) {
                          return;
                        }
                        setState(() {
                          _selectedArea = value;
                          _statuses = null;
                          _errorMessage = null;
                        });
                        unawaited(_loadSelectedStatus());
                      },
              ),
              const SizedBox(height: 12),
              if (_errorMessage case final message?) ...[
                Text(
                  message,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  onPressed: _isBusy ? null : _loadSelectedStatus,
                  icon: const Icon(Icons.refresh),
                  label: const Text('重试当前请求'),
                ),
              ] else if (_statuses == null && _isBusy)
                const Expanded(child: ServiceActionLoadingView())
              else if (_statuses == null)
                const Expanded(child: Center(child: Text('正在读取插座状态…')))
              else ...[
                Text('已确认 ${_statuses!.records.length} 条插座状态记录'),
                const SizedBox(height: 4),
                Expanded(child: _resultContent()),
              ],
            ],
          );

    return ServiceFeatureFrame(
      title: const Text('图书馆插座状态'),
      content: SizedBox(width: 560, height: 460, child: body),
      actions: [
        if (isServiceSessionProblem(_errorMessage ?? ''))
          TextButton(
            onPressed: _isBusy
                ? null
                : () {
                    recoverServiceSession(context, widget.onSessionExpired);
                  },
            child: const Text('重新建立会话'),
          ),
        if (_areaResponseReceived && choices.isNotEmpty)
          TextButton(
            onPressed: _isBusy ? null : _loadSelectedStatus,
            child: const Text('刷新'),
          ),
        const ServiceCloseButton(),
      ],
    );
  }
}

String _librarySocketStateLabel(LibrarySocketState state) {
  return switch (state) {
    LibrarySocketState.available => '可用',
    LibrarySocketState.unavailable => '不可用',
    LibrarySocketState.unknown => '未知（服务返回）',
  };
}

class _InfoNewsDialog extends StatefulWidget {
  const _InfoNewsDialog({
    required this.gatewayFuture,
    this.onRequestError,
    required this.onSessionExpired,
  });

  final Future<InfoNewsRuntimeGateway> gatewayFuture;
  final void Function(Object error)? onRequestError;
  final VoidCallback onSessionExpired;

  @override
  State<_InfoNewsDialog> createState() => _InfoNewsDialogState();
}

class _InfoNewsDialogState extends State<_InfoNewsDialog> {
  static const _listPageSize = 30;

  late final TextEditingController _searchController;
  InfoNewsRuntimeGateway? _gateway;
  InfoNewsPage? _page;
  String _activeKeyword = '';
  int _pageNumber = 1;
  String? _errorMessage;
  var _isBusy = false;
  var _initialized = false;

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
    if (_isBusy || _initialized) {
      return;
    }
    setState(() {
      _isBusy = true;
      _page = null;
      _errorMessage = null;
    });
    try {
      _gateway = await widget.gatewayFuture;
      final result = validateInfoNewsPage(
        await _gateway!.loadInfoNews(page: 1, pageSize: _listPageSize),
      );
      if (!mounted) {
        return;
      }
      _initialized = true;
      setState(() {
        _page = result;
        _pageNumber = 1;
        _activeKeyword = '';
        _errorMessage = null;
        _isBusy = false;
      });
    } on Object catch (error) {
      widget.onRequestError?.call(error);
      if (!mounted) {
        return;
      }
      setState(() {
        _page = null;
        _errorMessage = _serviceActionErrorMessage(error);
        _isBusy = false;
      });
    }
  }

  Future<void> _loadPage({required int page, required String keyword}) async {
    if (_isBusy) {
      return;
    }
    final gateway = _gateway;
    if (gateway == null) {
      await _initialize();
      return;
    }
    final normalizedKeyword = keyword.trim();
    setState(() {
      _isBusy = true;
      _errorMessage = null;
      // A request in flight has no data for the requested page yet. Keeping
      // the old page visible here would make a failed search look successful.
      _page = null;
      _pageNumber = page;
      _activeKeyword = normalizedKeyword;
    });

    try {
      final result = validateInfoNewsPage(
        normalizedKeyword.isEmpty
            ? await gateway.loadInfoNews(page: page, pageSize: _listPageSize)
            : await gateway.searchInfoNews(
                page: page,
                keyword: normalizedKeyword,
                exactMatch: false,
              ),
      );
      if (!mounted) {
        return;
      }
      setState(() {
        _page = result;
        _errorMessage = null;
        _isBusy = false;
      });
    } on Object catch (error) {
      widget.onRequestError?.call(error);
      if (!mounted) {
        return;
      }
      setState(() {
        _page = null;
        _errorMessage = _serviceActionErrorMessage(error);
        _isBusy = false;
      });
    }
  }

  Future<void> _submitSearch() =>
      _loadPage(page: 1, keyword: _searchController.text);

  Future<void> _clearSearch() {
    _searchController.clear();
    return _loadPage(page: 1, keyword: '');
  }

  Future<void> _retry() =>
      _loadPage(page: _pageNumber, keyword: _activeKeyword);

  Future<void> _openDetail(InfoNewsItem item) async {
    if (_isBusy) {
      return;
    }
    setState(() {
      _isBusy = true;
      _errorMessage = null;
    });
    try {
      final gateway = _gateway;
      if (gateway == null) {
        await _initialize();
        return;
      }
      InfoNewsDetail? legacyDetail;
      InfoNewsDetailResult? sourceAwareDetail;
      if (gateway case final InfoNewsDetailResultRuntimeGateway sourceAware) {
        sourceAwareDetail = await sourceAware.loadInfoNewsDetailResult(
          articleId: item.id,
        );
      } else {
        legacyDetail = await gateway.loadInfoNewsDetail(articleId: item.id);
      }
      final detailTitle = _trimmedText(
        sourceAwareDetail?.title ?? legacyDetail?.title ?? item.title,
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
      final content = _plainInfoContent(
        contentHtml.isEmpty ? summary : contentHtml,
      );
      if (content.isEmpty) {
        throw StateError('INFO 新闻详情正文未确认');
      }
      if (!mounted) {
        return;
      }
      await showServicePage<void>(
        context: context,
        builder: (detailContext) {
          return ServiceFeatureFrame(
            title: Text(detailTitle.isEmpty ? item.title : detailTitle),
            content: SizedBox(
              width: 680,
              height: 480,
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    ThyouSurface(
                      tone: ThyouSurfaceTone.subtle,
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
                          if (item.topped)
                            const _WorkspaceStatusPill(
                              label: '置顶',
                              warning: true,
                              icon: Icons.push_pin_outlined,
                            ),
                          if (sourceAwareDetail?.source == 'cache')
                            _WorkspaceStatusPill(
                              label: sourceAwareDetail?.status == 'stale'
                                  ? '已验证过期缓存'
                                  : '已验证缓存',
                              warning: sourceAwareDetail?.status == 'stale',
                              icon: Icons.cached_outlined,
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 18),
                    SelectableText(content),
                    if (attachments.isNotEmpty) ...[
                      const SizedBox(height: 20),
                      Text(
                        '附件',
                        style: Theme.of(detailContext).textTheme.titleMedium,
                      ),
                      const SizedBox(height: 8),
                      for (final attachment in attachments)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: ThyouSurface(
                            tone: ThyouSurfaceTone.subtle,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 13,
                              vertical: 12,
                            ),
                            child: Row(
                              children: [
                                const Icon(
                                  Icons.attach_file_outlined,
                                  size: 19,
                                ),
                                const SizedBox(width: 9),
                                Expanded(child: Text(attachment.name)),
                              ],
                            ),
                          ),
                        ),
                    ],
                  ],
                ),
              ),
            ),
            actions: [const ServiceCloseButton()],
          );
        },
      );
    } on Object catch (error) {
      widget.onRequestError?.call(error);
      if (mounted) {
        setState(() => _errorMessage = _serviceActionErrorMessage(error));
      }
    } finally {
      if (mounted) {
        setState(() => _isBusy = false);
      }
    }
  }

  bool get _canLoadNextPage {
    final page = _page;
    if (page == null || page.items.isEmpty) {
      return false;
    }
    // The list endpoint has an explicit page size. The search endpoint only
    // exposes its page number, so a non-empty search page permits one more
    // real server request; an empty response then becomes the authoritative
    // end-of-results state.
    return _activeKeyword.isNotEmpty || page.items.length == _listPageSize;
  }

  @override
  Widget build(BuildContext context) {
    final page = _page;
    final errorMessage = _errorMessage;
    final hasSearch = _activeKeyword.isNotEmpty;

    return ServiceFeatureFrame(
      title: Text(hasSearch ? '公告搜索' : '校园公告'),
      content: SizedBox(
        width: 720,
        height: 560,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: TextField(
                    key: const ValueKey<String>('info-news-search-field'),
                    controller: _searchController,
                    enabled: !_isBusy,
                    decoration: const InputDecoration(
                      labelText: '搜索公告',
                      hintText: '输入标题或关键词',
                    ),
                    onSubmitted: (_) => unawaited(_submitSearch()),
                  ),
                ),
                const SizedBox(width: 12),
                FilledButton(
                  onPressed: _isBusy ? null : () => unawaited(_submitSearch()),
                  child: const Text('搜索'),
                ),
              ],
            ),
            if (page?.source == 'cache') ...[
              const SizedBox(height: 10),
              Text(
                page?.status == 'stale' ? '公告列表：已验证缓存（实时服务暂时不可用）' : '公告列表：缓存数据',
                key: const ValueKey<String>('info-news-cache-provenance'),
              ),
            ],
            if (errorMessage case final message?) ...[
              const SizedBox(height: 12),
              Text(
                message,
                key: const ValueKey<String>('info-news-error'),
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ],
            if (_isBusy && page != null) ...[
              const SizedBox(height: 12),
              const LinearProgressIndicator(),
            ],
            const SizedBox(height: 12),
            Expanded(
              child: _isBusy && page == null
                  ? const Center(child: CircularProgressIndicator())
                  : page == null
                  ? Center(
                      child: FilledButton.tonal(
                        onPressed: () => unawaited(_retry()),
                        child: const Text('重试'),
                      ),
                    )
                  : page.items.isEmpty
                  ? Center(
                      child: Text(
                        page.empty
                            ? hasSearch
                                  ? '没有匹配公告'
                                  : '暂无公告'
                            : '公告暂时无法显示，请刷新重试',
                      ),
                    )
                  : ListView.separated(
                      itemCount: page.items.length,
                      padding: const EdgeInsets.only(bottom: 4),
                      separatorBuilder: (_, _) => const SizedBox(height: 9),
                      itemBuilder: (_, index) {
                        final item = page.items[index];
                        return Opacity(
                          opacity: _isBusy ? 0.6 : 1,
                          child: IgnorePointer(
                            ignoring: _isBusy,
                            child: _WorkspaceNewsCard(
                              item: item,
                              onTap: () => unawaited(_openDetail(item)),
                            ),
                          ),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
      actions: [
        if (isServiceSessionProblem(_errorMessage ?? ''))
          TextButton(
            onPressed: _isBusy
                ? null
                : () {
                    recoverServiceSession(context, widget.onSessionExpired);
                  },
            child: const Text('重新建立会话'),
          ),
        if (hasSearch)
          TextButton(
            onPressed: _isBusy ? null : () => unawaited(_clearSearch()),
            child: const Text('清除搜索'),
          ),
        TextButton(
          onPressed: _isBusy ? null : () => unawaited(_retry()),
          child: const Text('刷新'),
        ),
        if (_pageNumber > 1)
          TextButton(
            onPressed: _isBusy
                ? null
                : () => unawaited(
                    _loadPage(page: _pageNumber - 1, keyword: _activeKeyword),
                  ),
            child: const Text('上一页'),
          ),
        if (_canLoadNextPage)
          TextButton(
            onPressed: _isBusy
                ? null
                : () => unawaited(
                    _loadPage(page: _pageNumber + 1, keyword: _activeKeyword),
                  ),
            child: const Text('下一页'),
          ),
        ServiceCloseButton(enabled: !_isBusy),
      ],
    );
  }
}

String _plainInfoContent(String? value) {
  return _trimmedText(value)
      .replaceAll(RegExp(r'<br\s*/?>', caseSensitive: false), '\n')
      .replaceAll(RegExp(r'</p\s*>', caseSensitive: false), '\n\n')
      .replaceAll(RegExp(r'<[^>]*>'), '')
      .replaceAll(RegExp(r'&nbsp;', caseSensitive: false), ' ')
      .replaceAll(RegExp(r'&amp;', caseSensitive: false), '&')
      .replaceAll(RegExp(r'&lt;', caseSensitive: false), '<')
      .replaceAll(RegExp(r'&gt;', caseSensitive: false), '>')
      .trim();
}

bool _classroomLooksAvailable(Iterable<String> statuses) {
  final value = statuses.join(' ').trim().toLowerCase();
  return value.contains('空闲') ||
      value.contains('可用') ||
      value.contains('free') ||
      value.contains('available');
}

String _classroomStateLabel(Iterable<String> statuses) {
  if (_classroomLooksAvailable(statuses)) return '空闲';
  final value = statuses.join(' ').trim().toLowerCase();
  if (value.isEmpty) return '未知';
  if (value.contains('disabled') || value.contains('维护')) return '不可用';
  if (value.contains('占用') ||
      value.contains('使用') ||
      value.contains('busy') ||
      value.contains('occupied') ||
      value.contains('exam') ||
      value.contains('borrowed')) {
    return '有安排';
  }
  return '未知';
}

String _classroomSlotDisplayLabel(String value) {
  final trimmed = value.trim();
  final normalized = trimmed.toLowerCase();
  return switch (normalized) {
    '' || 'unknown' => '状态未知',
    'free' || 'available' => '空闲',
    'occupied' || 'busy' => '有安排',
    'exam' => '考试占用',
    'borrowed' => '借用中',
    'disabled' => '不可用',
    _ when normalized.startsWith('unknown:') => '状态未确认',
    _ => trimmed,
  };
}

String _dateText(DateTime value) {
  final month = value.month.toString().padLeft(2, '0');
  final day = value.day.toString().padLeft(2, '0');
  return '${value.year}-$month-$day';
}

String _formatCents(Object value) {
  final cents = BigInt.tryParse(value.toString());
  if (cents == null) {
    return value.toString();
  }
  final negative = cents.isNegative;
  final absolute = cents.abs();
  final yuan = absolute ~/ BigInt.from(100);
  final remainder = (absolute % BigInt.from(100)).toString().padLeft(2, '0');
  return '${negative ? '-' : ''}¥$yuan.$remainder';
}

class _LibraryAreaChoice {
  const _LibraryAreaChoice({required this.area, required this.label});

  final LibraryArea area;
  final String label;
}

class _UseregLoginDialog extends ConsumerStatefulWidget {
  const _UseregLoginDialog({required this.initialUsername});

  final String initialUsername;

  @override
  ConsumerState<_UseregLoginDialog> createState() => _UseregLoginDialogState();
}

class _UseregLoginDialogState extends ConsumerState<_UseregLoginDialog> {
  late final TextEditingController _usernameController;
  late final TextEditingController _passwordController;
  late final TextEditingController _verifyCodeController;
  late final TextEditingController _smsCodeController;

  UseregCaptcha? _captcha;
  String? _errorMessage;
  bool _isBusy = false;

  @override
  void initState() {
    super.initState();
    _usernameController = TextEditingController(text: widget.initialUsername);
    _passwordController = TextEditingController();
    _verifyCodeController = TextEditingController();
    _smsCodeController = TextEditingController();
  }

  @override
  void dispose() {
    _usernameController.dispose();
    _passwordController.dispose();
    _verifyCodeController.dispose();
    _smsCodeController.dispose();
    super.dispose();
  }

  Future<void> _startLogin() async {
    final username = _usernameController.text.trim();
    final password = _passwordController.text;
    if (username.isEmpty) {
      setState(() => _errorMessage = '请输入网络自助账号');
      return;
    }
    if (password.isEmpty) {
      setState(() => _errorMessage = '请输入网络自助密码');
      return;
    }

    setState(() {
      _isBusy = true;
      _errorMessage = null;
    });
    try {
      final captcha = await ref
          .read(campusAuthProvider.notifier)
          .startUseregLogin(username: username, password: password);
      if (mounted) {
        setState(() => _captcha = captcha);
      }
    } on Object catch (error) {
      ref.invalidate(serviceCatalogRepositoryProvider);
      if (mounted) {
        setState(() => _errorMessage = runtimeErrorMessage(error));
      }
    } finally {
      if (mounted) {
        setState(() => _isBusy = false);
      }
    }
  }

  Future<void> _refreshCaptcha() async {
    if (_captcha == null) {
      await _startLogin();
      return;
    }
    setState(() {
      _isBusy = true;
      _errorMessage = null;
    });
    try {
      final captcha = await ref
          .read(campusAuthProvider.notifier)
          .refreshUseregCaptcha();
      if (mounted) {
        setState(() => _captcha = captcha);
      }
    } on Object catch (error) {
      ref.invalidate(serviceCatalogRepositoryProvider);
      if (mounted) {
        setState(() => _errorMessage = runtimeErrorMessage(error));
      }
    } finally {
      if (mounted) {
        setState(() => _isBusy = false);
      }
    }
  }

  Future<void> _completeLogin() async {
    if (_captcha == null) {
      setState(() => _errorMessage = '请先获取验证码');
      return;
    }
    final verifyCode = _verifyCodeController.text.trim();
    if (verifyCode.isEmpty) {
      setState(() => _errorMessage = '请输入网络自助验证码');
      return;
    }

    setState(() {
      _isBusy = true;
      _errorMessage = null;
    });
    try {
      final status = await ref
          .read(campusAuthProvider.notifier)
          .completeUseregLogin(
            verifyCode: verifyCode,
            smsCode: _smsCodeController.text,
          );
      if (!mounted) {
        return;
      }
      if (status.error case final error? when _trimmedText(error).isNotEmpty) {
        ref.invalidate(serviceCatalogRepositoryProvider);
        setState(() => _errorMessage = runtimeErrorMessage(error));
        return;
      }
      // This DTO reports the primary identity state.  USEREG owns an
      // independent session, so its service proof is checked by the parent
      // after this dialog closes instead of requiring primary identity to be
      // authenticated.
      Navigator.of(context).pop(status);
    } on Object catch (error) {
      ref.invalidate(serviceCatalogRepositoryProvider);
      if (mounted) {
        setState(() => _errorMessage = runtimeErrorMessage(error));
      }
    } finally {
      if (mounted) {
        setState(() => _isBusy = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final hasCaptcha = _captcha != null;
    return ServiceFeatureFrame(
      title: const Text('登录网络自助'),
      content: SizedBox(
        width: 440,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('账号默认使用当前统一认证用户名，也可以修改。'),
              const SizedBox(height: 16),
              TextField(
                controller: _usernameController,
                enabled: !_isBusy,
                autofocus: true,
                decoration: const InputDecoration(labelText: '网络自助账号'),
                onChanged: (_) {
                  if (_captcha != null) {
                    setState(() => _captcha = null);
                  }
                },
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _passwordController,
                enabled: !_isBusy,
                obscureText: true,
                decoration: const InputDecoration(labelText: '网络自助密码'),
                onChanged: (_) {
                  if (_captcha != null) {
                    setState(() => _captcha = null);
                  }
                },
                onSubmitted: _isBusy ? null : (_) => _startLogin(),
              ),
              const SizedBox(height: 12),
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Expanded(
                    child: hasCaptcha
                        ? DecoratedBox(
                            decoration: BoxDecoration(
                              border: Border.all(
                                color: theme.colorScheme.outlineVariant,
                              ),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: SizedBox(
                              height: 72,
                              child: Image.memory(
                                _captcha!.bytes,
                                fit: BoxFit.contain,
                                gaplessPlayback: true,
                                errorBuilder: (_, _, _) =>
                                    const Center(child: Text('验证码图片无法显示')),
                              ),
                            ),
                          )
                        : const Text('先填写账号和密码，再获取验证码图片'),
                  ),
                  const SizedBox(width: 12),
                  TextButton.icon(
                    onPressed: _isBusy ? null : _refreshCaptcha,
                    icon: const Icon(Icons.refresh),
                    label: Text(hasCaptcha ? '刷新' : '获取验证码'),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _verifyCodeController,
                enabled: !_isBusy && hasCaptcha,
                decoration: const InputDecoration(labelText: '图片验证码'),
                textInputAction: TextInputAction.next,
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _smsCodeController,
                enabled: !_isBusy && hasCaptcha,
                decoration: const InputDecoration(labelText: '短信验证码（可选）'),
                keyboardType: TextInputType.number,
                onSubmitted: _isBusy ? null : (_) => _completeLogin(),
              ),
              if (_errorMessage case final message?) ...[
                const SizedBox(height: 12),
                Text(message, style: TextStyle(color: theme.colorScheme.error)),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _isBusy ? null : () => Navigator.of(context).pop(),
          child: const Text('取消'),
        ),
        FilledButton(
          onPressed: _isBusy || !hasCaptcha ? null : _completeLogin,
          child: _isBusy
              ? const SizedBox.square(
                  dimension: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Text('登录'),
        ),
      ],
    );
  }
}

/// Queries the real classroom directory first and then uses only the returned
/// building index and validated week list for the matrix request. Keeping this
/// as a stateful dialog prevents a stale or guessed selector from reaching the
/// Rust adapter and makes an empty response distinguishable from an unmade
/// request.
class _ClassroomDialog extends StatefulWidget {
  const _ClassroomDialog({
    required this.runtimeFuture,
    required this.onSessionChanged,
    required this.onSessionExpired,
  });

  final Future<ClassroomRuntimeGateway> runtimeFuture;
  final VoidCallback onSessionChanged;
  final VoidCallback onSessionExpired;

  @override
  State<_ClassroomDialog> createState() => _ClassroomDialogState();
}

class _ClassroomDialogState extends State<_ClassroomDialog> {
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

  @override
  void initState() {
    super.initState();
    Future<void>.microtask(_initialize);
  }

  Future<void> _initialize() async {
    if (_isBusy) {
      return;
    }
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
      final sourceResult = sourceAware == null
          ? null
          : validateClassroomBuildingsResult(
              await sourceAware.loadClassroomBuildingsResult(),
            );
      final buildings =
          sourceResult?.buildings ?? await _runtime!.loadClassroomBuildings();
      if (!mounted) {
        return;
      }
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
      if (mounted) {
        setState(() => _isBusy = false);
      }
    }
  }

  Future<void> _loadState() async {
    final runtime = _runtime;
    final building = _selectedBuilding;
    if (_isBusy && _stateResponseReceived) {
      return;
    }
    if (runtime == null || building == null) {
      return;
    }

    final requestedWeek =
        _selectedWeek ?? (building.weekNumber > 0 ? building.weekNumber : 1);
    setState(() {
      _isBusy = true;
      _result = null;
      _errorMessage = null;
      _stateResponseReceived = false;
    });
    try {
      final result = await runtime.loadClassroomState(
        buildingIndex: _buildings.indexOf(building),
        weekNumber: requestedWeek,
      );
      if (!mounted) {
        return;
      }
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
        setState(() {
          _result = null;
          _errorMessage = runtimeErrorMessage(error);
          _stateResponseReceived = false;
        });
      }
    } finally {
      if (mounted) {
        setState(() => _isBusy = false);
      }
    }
  }

  Widget _stateContent(ClassroomStateResult result) {
    if (result.classroomStates.isEmpty) {
      return const ServiceActionEmptyView(
        title: '当前没有教室状态记录',
        message: '服务已确认当前楼栋和周次没有可显示的教室记录',
      );
    }
    final availableCount = result.classroomStates
        .where((classroom) => _classroomLooksAvailable(classroom.statuses))
        .length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _WorkspaceMetricStrip(
          items: [
            _WorkspaceMetricData(
              label: '教室总数',
              value: '${result.classroomStates.length}',
              icon: Icons.meeting_room_outlined,
            ),
            _WorkspaceMetricData(
              label: '可用教室',
              value: '$availableCount',
              icon: Icons.check_circle_outline,
              accent: ThyouThemeExtension.of(context).success,
            ),
            _WorkspaceMetricData(
              label: '查询周次',
              value: '第${_selectedWeek ?? result.currentWeekNumber}周',
              icon: Icons.calendar_view_week_outlined,
            ),
          ],
        ),
        const SizedBox(height: 14),
        Expanded(
          child: ListView.separated(
            itemCount: result.classroomStates.length,
            separatorBuilder: (_, _) => const SizedBox(height: 9),
            itemBuilder: (_, index) {
              final classroom = result.classroomStates[index];
              final statuses = classroom.statuses.isEmpty
                  ? '暂无时段状态'
                  : classroom.statuses
                        .map(_classroomSlotDisplayLabel)
                        .join(' · ');
              final available = _classroomLooksAvailable(classroom.statuses);
              return _WorkspaceRecordCard(
                icon: Icons.meeting_room_outlined,
                title: classroom.name,
                subtitle: statuses,
                trailing: _classroomStateLabel(classroom.statuses),
                trailingColor: available
                    ? ThyouThemeExtension.of(context).success
                    : Theme.of(context).colorScheme.onSurfaceVariant,
                badge: _WorkspaceStatusPill(
                  label: available
                      ? '可使用'
                      : _classroomStateLabel(classroom.statuses) == '未知'
                      ? '状态未知'
                      : '已有安排',
                  positive: available,
                  warning:
                      !available &&
                      _classroomStateLabel(classroom.statuses) == '未知',
                  icon: available
                      ? Icons.check_circle_outline
                      : _classroomStateLabel(classroom.statuses) == '未知'
                      ? Icons.help_outline
                      : Icons.event_busy_outlined,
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
    final result = _result;
    final body = !_buildingsResponseReceived && _errorMessage == null
        ? const ServiceActionLoadingView(message: '正在读取教室楼栋…')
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
              DropdownButtonFormField<ClassroomBuilding>(
                isExpanded: true,
                initialValue: _selectedBuilding,
                decoration: const InputDecoration(labelText: '楼栋'),
                items: [
                  for (final building in _buildings)
                    DropdownMenuItem<ClassroomBuilding>(
                      value: building,
                      child: Text(
                        building.weekNumber > 0
                            ? '${building.name}（第${building.weekNumber}周）'
                            : building.name,
                      ),
                    ),
                ],
                onChanged: _isBusy
                    ? null
                    : (value) {
                        if (value == null) {
                          return;
                        }
                        setState(() {
                          _selectedBuilding = value;
                          _selectedWeek = value.weekNumber > 0
                              ? value.weekNumber
                              : null;
                          _weeks = const [];
                          _result = null;
                          _stateResponseReceived = false;
                        });
                        unawaited(_loadState());
                      },
              ),
              const SizedBox(height: 12),
              if (_weeks.isNotEmpty)
                DropdownButtonFormField<int>(
                  isExpanded: true,
                  initialValue: _weeks.contains(_selectedWeek)
                      ? _selectedWeek
                      : null,
                  decoration: const InputDecoration(labelText: '周次'),
                  items: [
                    for (final week in _weeks)
                      DropdownMenuItem<int>(
                        value: week,
                        child: Text('第$week周'),
                      ),
                  ],
                  onChanged: _isBusy
                      ? null
                      : (value) {
                          if (value == null) {
                            return;
                          }
                          setState(() {
                            _selectedWeek = value;
                            _result = null;
                            _stateResponseReceived = false;
                          });
                          unawaited(_loadState());
                        },
                ),
              if (_weeks.isNotEmpty) const SizedBox(height: 8),
              if (_stateResponseReceived && result != null)
                Expanded(child: _stateContent(result))
              else if (_errorMessage == null)
                const Expanded(child: Center(child: Text('正在读取教室状态…')))
              else
                Expanded(
                  child: ServiceActionErrorView(
                    message: _errorMessage!,
                    sessionExpired: isServiceSessionProblem(_errorMessage!),
                    onRetry: _loadState,
                  ),
                ),
            ],
          );

    return ServiceFeatureFrame(
      title: const Text('查询教室状态'),
      content: SizedBox(width: 620, height: 520, child: body),
      actions: [
        if (isServiceSessionProblem(_errorMessage ?? ''))
          TextButton(
            onPressed: _isBusy
                ? null
                : () {
                    recoverServiceSession(context, widget.onSessionExpired);
                  },
            child: const Text('重新建立会话'),
          ),
        FilledButton(
          onPressed: _isBusy || _selectedBuilding == null ? null : _loadState,
          child: _isBusy
              ? const SizedBox.square(
                  dimension: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Text('刷新状态'),
        ),
        const ServiceCloseButton(),
      ],
    );
  }
}
