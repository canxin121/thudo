import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:thudo/core/core.dart';
import 'package:thudo/core/refresh_policy.dart';
import 'package:thukit/core.dart' show ThuKitException;

import '../../../data/thukit_failure.dart';
import '../../../state/service_action_state.dart';
import 'service_feature_frame.dart';
import 'service_state_views.dart' show requiresServiceSecondFactor;

typedef ServiceActionLoader<T> = Future<T> Function();
typedef ServiceActionCachePeek<T> = Future<T?> Function();
typedef ServiceActionErrorMessage = String Function(Object error);

/// A real-data dialog used by read actions whose result is available from one
/// Rust gateway call.  It owns the first load as well as retries, so opening a
/// service never performs an invisible request before the user sees a loading
/// or error state.
class ServiceActionDialog<T> extends StatefulWidget {
  const ServiceActionDialog({
    super.key,
    required this.title,
    required this.load,
    this.peekCached,
    this.refresh,
    this.shouldRefreshCached,
    this.refreshPolicyKey,
    required this.contentBuilder,
    this.isEmpty,
    this.emptyTitle = '服务返回空结果',
    this.emptyMessage = '暂无记录',
    this.errorMessage,
    this.onError,
    this.onSessionExpired,
    this.actionsBuilder,
    this.width = 620,
    this.height,
    this.initialMessage,
    this.loadingView,
  });

  final String title;
  final ServiceActionLoader<T> load;
  final ServiceActionCachePeek<T>? peekCached;
  final ServiceActionLoader<T>? refresh;

  /// Optional freshness predicate evaluated when [peekCached] returns data.
  /// When `false`, the cached payload is displayed immediately without issuing
  /// an automatic live refresh; manual refresh still always runs [refresh].
  final bool Function(T cached)? shouldRefreshCached;

  /// Optional [ServiceRefreshCoordinator] key for backoff bookkeeping on
  /// manual refreshes and failures.
  final String? refreshPolicyKey;
  final Widget Function(BuildContext context, T value) contentBuilder;
  final bool Function(T value)? isEmpty;
  final String emptyTitle;
  final String emptyMessage;
  final ServiceActionErrorMessage? errorMessage;
  final void Function(Object error)? onError;
  final VoidCallback? onSessionExpired;
  final List<Widget> Function(BuildContext context, T value)? actionsBuilder;
  final double width;
  final double? height;
  final String? initialMessage;
  final Widget? loadingView;

  @override
  State<ServiceActionDialog<T>> createState() => _ServiceActionDialogState<T>();
}

class _ServiceActionDialogState<T> extends State<ServiceActionDialog<T>> {
  ServiceRequestState<T> _state = const ServiceRequestState.loading();
  var _requestGeneration = 0;
  bool _inFlight = false;
  bool _refreshing = false;
  String? _refreshError;
  int? _lastRefreshRevision;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final revision = ServicePageScope.readRefreshOf(context);
    final previous = _lastRefreshRevision;
    _lastRefreshRevision = revision;
    if (previous != null &&
        previous != revision &&
        !_inFlight &&
        _refreshError == null &&
        (_state.hasValue || _state.phase == ServiceRequestPhase.empty)) {
      // Foreground resume uses the cache-aware loader (`preferFreshCache`) so
      // Rust returns fresh disk caches directly without forcing live reloads.
      Future<void>.microtask(() => _load(forceRefresh: false));
    }
  }

  @override
  void dispose() {
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    final initialMessage = widget.initialMessage;
    if (initialMessage != null) {
      _state = ServiceRequestState.error(
        initialMessage,
        sessionExpired: isServiceSessionProblem(initialMessage),
      );
      // An explicitly supplied error is already the result of a real
      // request made by the caller.  Starting another request here would
      // immediately erase the error state and could make a failed action look
      // like a successful retry.  The visible retry button owns the next
      // request.
      return;
    }
    Future<void>.microtask(_initialLoad);
  }

  Future<void> _initialLoad() async {
    if (!mounted || _inFlight) return;
    final peek = widget.peekCached;
    if (peek != null) {
      T? cached;
      try {
        cached = await peek();
      } on Object {
        cached = null;
      }
      if (!mounted) return;
      if (cached != null) {
        final empty = widget.isEmpty?.call(cached) ?? false;
        setState(() {
          _state = empty
              ? const ServiceRequestState.empty()
              : ServiceRequestState.ready(cached as T);
        });
        if (widget.shouldRefreshCached == null ||
            widget.shouldRefreshCached!(cached)) {
          await _load(forceRefresh: true);
        }
        return;
      }
    }
    await _load(forceRefresh: false);
  }

  Future<void> _load({bool forceRefresh = false, bool manual = false}) async {
    if (!mounted || _inFlight) return;
    _inFlight = true;
    final policyKey = widget.refreshPolicyKey;
    if (manual && policyKey != null) {
      ServiceRefreshCoordinator.instance.clearBackoff(policyKey);
    }
    final generation = ++_requestGeneration;
    final previous = _state;
    final retainContent =
        previous.hasValue || previous.phase == ServiceRequestPhase.empty;
    if (mounted) {
      setState(() {
        _refreshError = null;
        _refreshing = retainContent;
        if (!retainContent) _state = const ServiceRequestState.loading();
      });
    }

    final loader = forceRefresh ? (widget.refresh ?? widget.load) : widget.load;
    try {
      final value = await loader();
      if (!mounted || generation != _requestGeneration) {
        return;
      }
      if (forceRefresh && policyKey != null) {
        ServiceRefreshCoordinator.instance.recordSuccess(policyKey);
      }
      final empty = widget.isEmpty?.call(value) ?? false;
      setState(
        () => _state = empty
            ? const ServiceRequestState.empty()
            : ServiceRequestState.ready(value),
      );
    } on Object catch (error) {
      if (policyKey != null) {
        ServiceRefreshCoordinator.instance.recordFailure(policyKey);
      }
      if (!mounted || generation != _requestGeneration) {
        return;
      }
      widget.onError?.call(error);
      final rawMessage =
          widget.errorMessage?.call(error) ??
          ((error is ThuKitFailure || error is ThuKitException)
              ? thuKitErrorMessage(error)
              : '服务暂时无法显示，请重试');
      final message = rawMessage.trim().isEmpty ? '数据暂时无法确认，请重试' : rawMessage;
      final sessionProblem =
          isServiceSessionProblem(message) ||
          isServiceSessionError(error) ||
          error.toString().contains('账号上下文');
      setState(() {
        if (retainContent && !sessionProblem) {
          _state = previous;
          _refreshError = '更新未完成，以下为上次读取的结果。$message';
        } else {
          _state = ServiceRequestState.error(
            message,
            sessionExpired: sessionProblem,
          );
        }
      });
    } finally {
      _inFlight = false;
      if (mounted && generation == _requestGeneration) {
        setState(() => _refreshing = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = _state;
    final content = switch (state.phase) {
      ServiceRequestPhase.loading =>
        widget.loadingView ?? const ServiceActionLoadingView(),
      ServiceRequestPhase.empty => ServiceActionEmptyView(
        title: widget.emptyTitle,
        message: widget.emptyMessage,
      ),
      ServiceRequestPhase.error => ServiceActionErrorView(
        message: state.message ?? '服务暂时无法显示，请重试',
        sessionExpired: state.sessionExpired,
        onRetry: () => _load(forceRefresh: true, manual: true),
        onLogin: widget.onSessionExpired == null
            ? null
            : () => recoverServiceSession(context, widget.onSessionExpired!),
      ),
      ServiceRequestPhase.ready => widget.contentBuilder(
        context,
        state.value as T,
      ),
    };

    final hasDisplayableContent =
        state.phase == ServiceRequestPhase.ready ||
        state.phase == ServiceRequestPhase.empty;
    final body = ThudoAnimatedSwitcher(
      duration: ThudoMotion.normal,
      alignment: Alignment.topCenter,
      child: KeyedSubtree(
        key: ValueKey<ServiceRequestPhase>(state.phase),
        child: hasDisplayableContent
            ? RefreshIndicator(
                onRefresh: () => _load(forceRefresh: true, manual: true),
                child: content,
              )
            : content,
      ),
    );
    final scheme = Theme.of(context).colorScheme;

    final actions = <Widget>[
      if (hasDisplayableContent)
        ThudoButton(
          variant: FButtonVariant.ghost,
          size: FButtonSizeVariant.sm,
          onPress: _inFlight ? null : () => _load(forceRefresh: true, manual: true),
          prefix: _refreshing
              ? const ThudoActivityIndicator(size: 16, label: '正在更新')
              : const Icon(Icons.refresh, size: 16),
          child: Text(_refreshing ? '正在更新' : '刷新'),
        ),
      if (state.phase == ServiceRequestPhase.ready &&
          state.value != null &&
          widget.actionsBuilder != null)
        ...widget.actionsBuilder!(context, state.value as T),
      ServiceCloseButton(enabled: !state.isLoading),
    ];

    return ServiceFeatureFrame(
      title: Text(widget.title),
      content: SizedBox(
        width: widget.width,
        height: widget.height,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ThudoFixedProgressSlot(
              active: _refreshing && hasDisplayableContent,
              height: 2,
            ),
            ThudoAnimatedReveal(
              visible: _refreshError != null,
              child: _refreshError == null
                  ? const SizedBox.shrink()
                  : Padding(
                      padding: const EdgeInsets.only(top: 6, bottom: 10),
                      child: Material(
                        color: scheme.errorContainer.withValues(alpha: 0.45),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                          side: BorderSide(
                            color: scheme.error.withValues(alpha: 0.28),
                          ),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 8,
                          ),
                          child: Row(
                            children: [
                              Icon(
                                Icons.warning_amber_rounded,
                                size: 18,
                                color: scheme.error,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  _refreshError!,
                                  style: Theme.of(context).textTheme.bodySmall
                                      ?.copyWith(color: scheme.error),
                                ),
                              ),
                              ThudoButton(
                                variant: FButtonVariant.ghost,
                                size: FButtonSizeVariant.sm,
                                onPress: _inFlight
                                    ? null
                                    : () => _load(
                                        forceRefresh: true,
                                        manual: true,
                                      ),
                                child: const Text('重试'),
                              ),
                              ThudoIconButton(
                                tooltip: '关闭提示',
                                onPressed: () =>
                                    setState(() => _refreshError = null),
                                icon: const Icon(Icons.close, size: 16),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
            ),
            Expanded(child: body),
          ],
        ),
      ),
      actions: actions,
    );
  }
}

class ServiceActionLoadingView extends StatelessWidget {
  const ServiceActionLoadingView({super.key, this.message = '正在读取数据…'});

  final String message;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      container: true,
      liveRegion: true,
      child: Center(child: ThudoActivityIndicator(size: 30, label: message)),
    );
  }
}

class ServiceActionEmptyView extends StatelessWidget {
  const ServiceActionEmptyView({
    super.key,
    required this.title,
    required this.message,
  });

  final String title;
  final String message;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      container: true,
      label: '$title。$message',
      child: Center(
        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.inbox_outlined,
                size: 42,
                color: Theme.of(context).colorScheme.outline,
              ),
              const SizedBox(height: 12),
              Text(title, style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 5),
              Text(
                message,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodyMedium,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class ServiceActionErrorView extends StatelessWidget {
  const ServiceActionErrorView({
    super.key,
    required this.message,
    required this.onRetry,
    this.sessionExpired = false,
    this.onLogin,
  });

  final VoidCallback? onLogin;
  final String message;
  final VoidCallback onRetry;
  final bool sessionExpired;

  @override
  Widget build(BuildContext context) {
    final needsVerification = requiresServiceSecondFactor(message);
    final login = onLogin ?? ServicePageScope.loginOf(context);
    final showIndependentLogin = sessionExpired && !needsVerification && login != null;
    final title = needsVerification
        ? '需要完成二次验证'
        : (showIndependentLogin ? '需要连接服务账号' : '数据加载失败');
    return Semantics(
      container: true,
      liveRegion: true,
      label: '$title。$message',
      child: Center(
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                needsVerification
                    ? Icons.verified_user_outlined
                    : (showIndependentLogin
                          ? Icons.lock_clock_outlined
                          : Icons.error_outline),
                size: 42,
                color: Theme.of(context).colorScheme.error,
              ),
              const SizedBox(height: 12),
              Text(title, style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 5),
              Text(message, textAlign: TextAlign.center),
              const SizedBox(height: 14),
              Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minWidth: 112),
                  child: needsVerification && login != null
                      ? ThudoButton(
                          variant: FButtonVariant.primary,
                          size: FButtonSizeVariant.sm,
                          mainAxisSize: MainAxisSize.min,
                          onPress: login,
                          prefix: const Icon(
                            Icons.verified_user_outlined,
                            size: 16,
                          ),
                          child: const Text('完成验证'),
                        )
                      : showIndependentLogin
                      ? ThudoButton(
                          variant: FButtonVariant.primary,
                          size: FButtonSizeVariant.sm,
                          mainAxisSize: MainAxisSize.min,
                          onPress: login,
                          prefix: const Icon(Icons.login, size: 16),
                          child: const Text('登录网络自助'),
                        )
                      : ThudoButton(
                          variant: FButtonVariant.outline,
                          size: FButtonSizeVariant.sm,
                          mainAxisSize: MainAxisSize.min,
                          onPress: onRetry,
                          prefix: const Icon(Icons.refresh, size: 16),
                          child: const Text('重试'),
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
