import 'dart:async';
import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

/// Root-level [TickerMode] gate that suspends all Flutter VSync tickers
/// whenever the application is backgrounded/hidden or (on macOS) when the
/// native [NSWindow] is occluded, minimized, hidden, or closed.
///
/// This prevents idle/background CPU, GPU, and WindowServer overhead when
/// animations (e.g., loading indicators or shimmers) are mounted while the
/// window is not visible on screen.
class AppVisibilityTickerGate extends StatefulWidget {
  const AppVisibilityTickerGate({
    super.key,
    required this.child,
    this.channel = defaultChannel,
    this.enableNativeVisibilityChannel,
  });

  static const MethodChannel defaultChannel = MethodChannel(
    'thudo/window_visibility',
  );

  /// Observable aggregate visibility flag (lifecycle visible AND native window
  /// visible) for controllers that want to avoid work while the window is off
  /// screen.
  static final ValueNotifier<bool> visibilityNotifier = ValueNotifier<bool>(
    true,
  );

  static bool get isWindowVisible => visibilityNotifier.value;

  final Widget child;
  final MethodChannel channel;

  /// Overrides whether the macOS native visibility channel is bound. Defaults
  /// to `true` on macOS (outside web) and `false` elsewhere.
  final bool? enableNativeVisibilityChannel;

  @override
  State<AppVisibilityTickerGate> createState() =>
      _AppVisibilityTickerGateState();
}

class _AppVisibilityTickerGateState extends State<AppVisibilityTickerGate>
    with WidgetsBindingObserver {
  bool _lifecycleVisible = true;
  bool _nativeWindowVisible = true;
  bool _channelBound = false;

  bool get _shouldBindNativeChannel {
    final override = widget.enableNativeVisibilityChannel;
    if (override != null) return override;
    if (kIsWeb) return false;
    try {
      return Platform.isMacOS;
    } on Object {
      return false;
    }
  }

  static bool _isLifecycleVisible(AppLifecycleState? state) {
    if (state == null) return true;
    return state != AppLifecycleState.paused &&
        state != AppLifecycleState.hidden &&
        state != AppLifecycleState.detached;
  }

  bool get _tickersEnabled => _lifecycleVisible && _nativeWindowVisible;

  void _syncNotifier() {
    final next = _tickersEnabled;
    if (AppVisibilityTickerGate.visibilityNotifier.value != next) {
      AppVisibilityTickerGate.visibilityNotifier.value = next;
    }
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _lifecycleVisible = _isLifecycleVisible(
      WidgetsBinding.instance.lifecycleState,
    );
    if (_shouldBindNativeChannel) {
      _bindChannel();
    }
    _syncNotifier();
  }

  void _bindChannel() {
    _channelBound = true;
    widget.channel.setMethodCallHandler(_handleNativeCall);
    unawaited(_queryInitialVisibility());
  }

  Future<void> _queryInitialVisibility() async {
    try {
      final result = await widget.channel.invokeMethod<bool>('isVisible');
      if (!mounted || result == null) return;
      if (result != _nativeWindowVisible) {
        setState(() {
          _nativeWindowVisible = result;
          _syncNotifier();
        });
      }
    } on MissingPluginException {
      // Tests or non-macOS runners without the native channel fall back to
      // AppLifecycleState alone.
    } on PlatformException {
      // Keep default visible state if native query fails.
    }
  }

  Future<dynamic> _handleNativeCall(MethodCall call) async {
    if (call.method == 'visibilityChanged') {
      final visible = call.arguments is bool ? call.arguments as bool : true;
      if (!mounted) return;
      if (visible != _nativeWindowVisible) {
        setState(() {
          _nativeWindowVisible = visible;
          _syncNotifier();
        });
      }
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final nextVisible = _isLifecycleVisible(state);
    if (nextVisible != _lifecycleVisible) {
      setState(() {
        _lifecycleVisible = nextVisible;
        _syncNotifier();
      });
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    if (_channelBound) {
      widget.channel.setMethodCallHandler(null);
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return TickerMode(
      enabled: _tickersEnabled,
      child: widget.child,
    );
  }
}
