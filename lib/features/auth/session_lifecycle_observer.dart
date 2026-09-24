import 'dart:async';
import 'package:flutter/widgets.dart';

/// Foreground events request Rust-owned session reconciliation. This widget
/// never handles credentials or implements network/authentication retries.
class SessionLifecycleObserver extends StatefulWidget {
  const SessionLifecycleObserver({
    super.key,
    required this.onResume,
    this.onBackground,
    required this.child,
  });
  final Future<void> Function() onResume;
  final VoidCallback? onBackground;
  final Widget child;
  @override
  State<SessionLifecycleObserver> createState() =>
      _SessionLifecycleObserverState();
}

class _SessionLifecycleObserverState extends State<SessionLifecycleObserver>
    with WidgetsBindingObserver {
  bool _backgrounded = false;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden ||
        state == AppLifecycleState.detached) {
      _backgrounded = true;
      widget.onBackground?.call();
    } else if (state == AppLifecycleState.resumed && _backgrounded) {
      _backgrounded = false;
      // Always report the visibility transition, even if the prior native
      // reconciliation is still pending. The auth controller shares that
      // operation; skipping this callback would leave it marked backgrounded.
      unawaited(widget.onResume().catchError((Object _) {}));
    }
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
