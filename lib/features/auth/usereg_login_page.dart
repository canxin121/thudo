import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../../data/campus_runtime.dart';
import '../../state/campus_auth_controller.dart' show runtimeErrorMessage;
import '../services/widgets/service_feature_frame.dart';

/// Navigation ownership, not an authentication decision. Only one form may
/// present the shared Rust runtime's unfinished network login at a time.
class UseregLoginRouteGuard {
  bool _open = false;

  Future<void> open(Future<void> Function() showPage) async {
    if (_open) return;
    _open = true;
    try {
      await showPage();
    } finally {
      _open = false;
    }
  }
}

/// Only presentation and explicit user actions live here. Rust retains the
/// login page, credentials, challenge lifetime and all request decisions.
class UseregLoginPage extends StatefulWidget {
  const UseregLoginPage({
    super.key,
    required this.runtime,
    required this.initialUsername,
    required this.onSessionChanged,
  });

  final Future<UseregRuntimeGateway> runtime;
  final String initialUsername;
  final VoidCallback onSessionChanged;

  @override
  State<UseregLoginPage> createState() => _UseregLoginPageState();
}

class _UseregLoginPageState extends State<UseregLoginPage> {
  late final _username = TextEditingController(text: widget.initialUsername);
  final _password = TextEditingController();
  final _code = TextEditingController();
  UseregRuntimeGateway? _gateway;
  UseregCaptcha? _captcha;
  String? _error;
  bool _pending = false;
  bool _started = false;
  bool _completed = false;
  bool _busy = false;

  UseregLoginLifecycleRuntimeGateway get _lifecycle {
    final gateway = _gateway;
    if (gateway is UseregLoginLifecycleRuntimeGateway) {
      return gateway as UseregLoginLifecycleRuntimeGateway;
    }
    throw StateError('网络自助登录状态未确认');
  }

  @override
  void dispose() {
    if (_started && !_completed && _gateway != null) {
      // The gateway serializes this local cleanup behind any in-flight
      // request; it cannot replay login or revoke an already proven session.
      unawaited(_lifecycle.cancelUseregLogin().catchError((Object _) {}));
    }
    _username.dispose();
    _password.dispose();
    _code.dispose();
    super.dispose();
  }

  Future<void> _showImage(UseregCaptcha image) async {
    // Rendering validation only: never parse protocol or fetch an image from
    // Flutter. Keep submit disabled if the supplied bytes cannot be displayed.
    final codec = await ui.instantiateImageCodec(image.bytes);
    try {
      final frame = await codec.getNextFrame();
      frame.image.dispose();
    } finally {
      codec.dispose();
    }
    if (!mounted) return;
    setState(() {
      _pending = true;
      _captcha = image;
    });
  }

  Future<void> _recoverPresentation(Object error) async {
    var phase = UseregLoginPhase.restartRequired;
    var stateConfirmed = true;
    try {
      if (_gateway != null) phase = await _lifecycle.useregLoginPhase();
    } on Object {
      stateConfirmed = false;
    }
    if (!mounted) return;
    setState(() {
      _captcha = null;
      _code.clear();
      _pending = stateConfirmed
          ? phase != UseregLoginPhase.restartRequired
          : _started;
      _error = stateConfirmed
          ? runtimeErrorMessage(error)
          : '${runtimeErrorMessage(error)}\n登录状态暂时无法确认，请取消后重新打开。';
      if (!_pending) _password.clear();
    });
    widget.onSessionChanged();
  }

  Future<void> _getImage() async {
    if (_busy) return;
    final username = _username.text.trim();
    final password = _password.text;
    if (!_pending && (username.isEmpty || password.isEmpty)) {
      setState(() => _error = username.isEmpty ? '请输入网络自助账号' : '请输入网络自助密码');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
      _captcha = null;
      _code.clear();
    });
    try {
      _gateway ??= await widget.runtime;
      if (!mounted) return;
      final _ = _lifecycle;
      _started = true;
      _password.clear();
      final image = _pending
          ? await _gateway!.refreshUseregCaptcha()
          : await _gateway!.startUseregLogin(
              username: username,
              password: password,
            );
      if (!mounted) return;
      _password.clear();
      _pending = true;
      try {
        await _showImage(image);
      } on Object {
        throw const FormatException('网络自助验证码响应格式异常');
      }
    } on Object catch (error) {
      await _recoverPresentation(error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _close() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      if (_started && !_completed) await _lifecycle.cancelUseregLogin();
      if (!mounted) return;
      _started = false;
      setState(() => _busy = false);
      widget.onSessionChanged();
      Navigator.of(context).pop();
    } on Object catch (error) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = runtimeErrorMessage(error);
        });
      }
    }
  }

  Future<void> _restart() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await _lifecycle.cancelUseregLogin();
      if (!mounted) return;
      setState(() {
        _pending = false;
        _started = false;
        _captcha = null;
        _code.clear();
        _password.clear();
        _error = null;
      });
      widget.onSessionChanged();
    } on Object catch (error) {
      await _recoverPresentation(error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _submit() async {
    if (_busy || _captcha == null) return;
    final code = _code.text.trim();
    if (code.isEmpty) {
      setState(() => _error = '请输入网络自助验证码');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final status = await _gateway!.completeUseregLogin(verifyCode: code);
      if (!mounted) return;
      if (status.error case final error? when error.trim().isNotEmpty) {
        await _recoverPresentation(error);
        return;
      }
      _completed = true;
      _code.clear();
      setState(() => _busy = false);
      widget.onSessionChanged();
      // The parent verifies the actual USEREG catalog proof, not merely the
      // primary identity state carried by this return value.
      Navigator.of(context).pop(status);
    } on Object catch (error) {
      await _recoverPresentation(error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !_busy,
      child: ServiceFeatureFrame(
        title: const Text('登录网络自助'),
        content: SizedBox(
          width: 440,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('请使用校园网络账号；如果与学号不同，请修改。'),
                const SizedBox(height: 16),
                TextField(
                  controller: _username,
                  enabled: !_busy && !_pending,
                  autocorrect: false,
                  decoration: const InputDecoration(labelText: '网络自助账号'),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _password,
                  enabled: !_busy && !_pending,
                  obscureText: true,
                  enableSuggestions: false,
                  autocorrect: false,
                  decoration: InputDecoration(
                    labelText: _pending ? '密码已交由后端临时保管' : '网络自助密码',
                  ),
                  onSubmitted: (_) => _getImage(),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: SizedBox(
                        height: 72,
                        child: _captcha == null
                            ? Center(
                                child: Text(
                                  _pending ? '请手动刷新验证码图片' : '填写账号和密码后获取图片',
                                ),
                              )
                            : Image.memory(
                                _captcha!.bytes,
                                fit: BoxFit.contain,
                                gaplessPlayback: false,
                              ),
                      ),
                    ),
                    TextButton.icon(
                      onPressed: _busy ? null : _getImage,
                      icon: const Icon(Icons.refresh),
                      label: Text(_pending ? '刷新验证码' : '获取验证码'),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _code,
                  enabled: !_busy && _captcha != null,
                  autocorrect: false,
                  enableSuggestions: false,
                  decoration: const InputDecoration(labelText: '图片验证码'),
                  textInputAction: TextInputAction.done,
                  onSubmitted: (_) => _submit(),
                ),
                if (_pending)
                  TextButton(
                    onPressed: _busy ? null : _restart,
                    child: const Text('重新输入账号密码'),
                  ),
                if (_error case final error?) ...[
                  const SizedBox(height: 12),
                  Text(
                    error,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
        actions: [
          TextButton(onPressed: _busy ? null : _close, child: const Text('取消')),
          FilledButton(
            onPressed: _busy || _captcha == null ? null : _submit,
            child: _busy
                ? const SizedBox.square(
                    dimension: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Text('登录'),
          ),
        ],
      ),
    );
  }
}
