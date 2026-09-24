import 'package:flutter/material.dart';
import '../../core/core.dart';
import 'app_loading_state.dart';

/// Paints a frame before native initialization. Failure stays visible and
/// retryable; no auth provider is created until the bridge is ready.
class ThyouBootstrap extends StatefulWidget {
  const ThyouBootstrap({
    super.key,
    required this.initialize,
    required this.child,
  });
  final Future<void> Function() initialize;
  final Widget child;
  @override
  State<ThyouBootstrap> createState() => _ThyouBootstrapState();
}

class _ThyouBootstrapState extends State<ThyouBootstrap> {
  bool _ready = false;
  bool _running = false;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _initialize();
    });
  }

  Future<void> _initialize() async {
    if (_running || _ready) return;
    setState(() {
      _running = true;
      _failed = false;
    });
    try {
      await widget.initialize();
      if (mounted) setState(() => _ready = true);
    } on Object {
      if (mounted) setState(() => _failed = true);
    } finally {
      if (mounted) setState(() => _running = false);
    }
  }

  @override
  Widget build(BuildContext context) => _ready
      ? widget.child
      : MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: ThyouTheme.light(),
          home: _failed
              ? Scaffold(
                  body: SafeArea(
                    child: Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Text('启动未完成，请重试'),
                            const SizedBox(height: 16),
                            FilledButton(
                              onPressed: _initialize,
                              child: const Text('重新启动'),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                )
              : const ThyouLoadingState(),
        );
}
