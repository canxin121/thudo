import 'package:flutter/material.dart';
import '../../../core/widgets/shuimuli_activity_indicator.dart';
import '../../../data/runtime_lifecycle.dart';

import '../../../state/service_action_state.dart';
import 'service_feature_frame.dart';

typedef ServiceActionLoader<T> = Future<T> Function();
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
  });

  final String title;
  final ServiceActionLoader<T> load;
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

  @override
  State<ServiceActionDialog<T>> createState() => _ServiceActionDialogState<T>();
}

class _ServiceActionDialogState<T> extends State<ServiceActionDialog<T>> {
  final _readScope = RuntimeReadScope(
    priority: RuntimeOperationPriority.foreground,
  );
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
      Future<void>.microtask(_load);
    }
  }

  @override
  void dispose() {
    _readScope.dispose();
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
    Future<void>.microtask(_load);
  }

  Future<void> _load() async {
    if (!mounted || _inFlight) return;
    _inFlight = true;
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

    try {
      final value = await _readScope.run(widget.load);
      if (!mounted || generation != _requestGeneration) {
        return;
      }
      final empty = widget.isEmpty?.call(value) ?? false;
      setState(
        () => _state = empty
            ? const ServiceRequestState.empty()
            : ServiceRequestState.ready(value),
      );
    } on Object catch (error) {
      if (!mounted || generation != _requestGeneration) {
        return;
      }
      widget.onError?.call(error);
      final rawMessage = widget.errorMessage?.call(error) ?? '服务暂时无法显示，请重试';
      final message = rawMessage.trim().isEmpty ? '数据暂时无法确认，请重试' : rawMessage;
      final sessionProblem =
          isServiceSessionProblem(message) ||
          isServiceSessionProblem(error.toString()) ||
          error.toString().contains('登录会话已') ||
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
      ServiceRequestPhase.loading => const ServiceActionLoadingView(),
      ServiceRequestPhase.empty => ServiceActionEmptyView(
        title: widget.emptyTitle,
        message: widget.emptyMessage,
      ),
      ServiceRequestPhase.error => ServiceActionErrorView(
        message: state.message ?? '服务暂时无法显示，请重试',
        sessionExpired: state.sessionExpired,
        onRetry: _load,
        onLogin: widget.onSessionExpired == null
            ? null
            : () => recoverServiceSession(context, widget.onSessionExpired!),
      ),
      ServiceRequestPhase.ready => widget.contentBuilder(
        context,
        state.value as T,
      ),
    };

    final actions = <Widget>[
      if (state.phase == ServiceRequestPhase.ready ||
          state.phase == ServiceRequestPhase.empty)
        TextButton.icon(
          onPressed: _inFlight ? null : _load,
          icon: _refreshing
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.refresh),
          label: Text(_refreshing ? '正在更新' : '刷新'),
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
            if (_refreshError != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Text(
                  _refreshError!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ),
            Expanded(child: content),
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
      child: Center(child: ShuimuliActivityIndicator(size: 30, label: message)),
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
    final title = sessionExpired ? '登录后继续查看' : '数据加载失败';
    final login = onLogin ?? ServicePageScope.loginOf(context);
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
                sessionExpired
                    ? Icons.lock_clock_outlined
                    : Icons.error_outline,
                size: 42,
                color: Theme.of(context).colorScheme.error,
              ),
              const SizedBox(height: 12),
              Text(title, style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 5),
              if (!sessionExpired || login == null)
                Text(message, textAlign: TextAlign.center),
              const SizedBox(height: 14),
              if (sessionExpired && login != null)
                FilledButton.icon(
                  onPressed: login,
                  icon: const Icon(Icons.login),
                  label: const Text('登录'),
                )
              else
                OutlinedButton.icon(
                  onPressed: onRetry,
                  icon: const Icon(Icons.refresh),
                  label: const Text('重试'),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
