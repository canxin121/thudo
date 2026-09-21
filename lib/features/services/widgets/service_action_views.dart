import 'package:flutter/material.dart';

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
    this.emptyMessage = '服务已确认当前没有记录',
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
  ServiceRequestState<T> _state = const ServiceRequestState.loading();
  var _requestGeneration = 0;
  bool _inFlight = false;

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
    if (mounted) {
      setState(() => _state = const ServiceRequestState.loading());
    }

    try {
      final value = await widget.load();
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
      setState(
        () => _state = ServiceRequestState.error(
          message,
          sessionExpired: isServiceSessionProblem(message),
        ),
      );
    } finally {
      _inFlight = false;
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
      ),
      ServiceRequestPhase.ready => widget.contentBuilder(
        context,
        state.value as T,
      ),
    };

    final actions = <Widget>[
      if (state.phase == ServiceRequestPhase.error)
        TextButton(onPressed: _load, child: const Text('重试')),
      if (state.phase == ServiceRequestPhase.ready ||
          state.phase == ServiceRequestPhase.empty)
        TextButton(onPressed: _load, child: const Text('刷新')),
      if (state.sessionExpired && widget.onSessionExpired != null)
        TextButton(
          onPressed: () {
            recoverServiceSession(context, widget.onSessionExpired!);
          },
          child: const Text('重新建立会话'),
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
            if (state.isLoading) const LinearProgressIndicator(),
            if (state.isLoading) const SizedBox(height: 14),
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
      label: message,
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const CircularProgressIndicator(),
            const SizedBox(height: 14),
            Text(message),
          ],
        ),
      ),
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
    );
  }
}

class ServiceActionErrorView extends StatelessWidget {
  const ServiceActionErrorView({
    super.key,
    required this.message,
    required this.onRetry,
    this.sessionExpired = false,
  });

  final String message;
  final VoidCallback onRetry;
  final bool sessionExpired;

  @override
  Widget build(BuildContext context) {
    final title = sessionExpired ? '服务会话需要重新建立' : '数据加载失败';
    return Semantics(
      container: true,
      liveRegion: true,
      label: '$title。$message',
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              sessionExpired ? Icons.lock_clock_outlined : Icons.error_outline,
              size: 42,
              color: Theme.of(context).colorScheme.error,
            ),
            const SizedBox(height: 12),
            Text(title, style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 5),
            Text(message, textAlign: TextAlign.center),
            const SizedBox(height: 14),
            OutlinedButton.icon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh),
              label: const Text('重试'),
            ),
          ],
        ),
      ),
    );
  }
}
