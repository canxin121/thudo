import 'dart:async';
import 'package:flutter/widgets.dart';

/// Foreground reconciliation reads only Rust's local status. It never logs in,
/// renews a credential or starts a business read from Flutter.
class SessionLifecycleObserver extends StatefulWidget {
  const SessionLifecycleObserver({
    super.key,
    required this.onResume,
    required this.child,
  });
  final Future<void> Function() onResume;
  final Widget child;
  @override
  State<SessionLifecycleObserver> createState() =>
      _SessionLifecycleObserverState();
}

class _SessionLifecycleObserverState extends State<SessionLifecycleObserver>
    with WidgetsBindingObserver {
  bool _backgrounded = false;
  bool _inFlight = false;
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
    } else if (state == AppLifecycleState.resumed &&
        _backgrounded &&
        !_inFlight) {
      _backgrounded = false;
      _inFlight = true;
      unawaited(
        widget.onResume().whenComplete(() {
          _inFlight = false;
        }),
      );
    }
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
