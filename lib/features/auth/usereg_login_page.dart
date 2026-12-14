import 'dart:async';
import 'dart:ui' as ui;

import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/core.dart';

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
    this.initialCaptcha,
    this.onFinished,
  });

  final Future<UseregRuntimeGateway> runtime;
  final String initialUsername;
  final VoidCallback onSessionChanged;
  final UseregCaptcha? initialCaptcha;
  final ValueChanged<CampusRuntimeStatus?>? onFinished;

  @override
  State<UseregLoginPage> createState() => _UseregLoginPageState();
}

class _UseregLoginPageState extends State<UseregLoginPage> {
  late final _username = TextEditingController(text: widget.initialUsername);
  final _password = TextEditingController();
  final _code = TextEditingController();
  UseregRuntimeGateway? _gateway;
  UseregCaptcha? _captcha;
  int _captchaVersion = 0;
  String? _error;
  bool _pending = false;
  bool _started = false;
  bool _completed = false;
  bool _loadingCaptcha = false;
  bool _submitting = false;
  bool _closing = false;
  bool _obscurePassword = true;

  bool get _busy => _loadingCaptcha || _submitting || _closing;

  bool _credentialsValid() {
    final username = _username.text.trim();
    // Rust resolves an omitted password from the account-bound local store;
    // saved credentials never need to be exported into this text field.
    if (username.isEmpty) {
      setState(() => _error = '请输入网络自助账号');
      return false;
    }
    return true;
  }

  @override
  void initState() {
    super.initState();
    if (widget.initialCaptcha != null) {
      _started = true;
      _pending = true;
      _loadingCaptcha = true;
      unawaited(_attachPreparedLogin());
    } else if (_username.text.trim().isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _captcha == null && !_busy) {
          unawaited(_getImage());
        }
      });
    }
  }

  Future<void> _attachPreparedLogin() async {
    try {
      _gateway = await widget.runtime;
      if (!mounted) return;
      await _showImage(widget.initialCaptcha!);
    } on Object catch (error) {
      if (mounted) await _recoverPresentation(error);
    } finally {
      if (mounted) setState(() => _loadingCaptcha = false);
    }
  }

  void _finish(CampusRuntimeStatus? status) {
    if (widget.onFinished case final onFinished?) {
      onFinished(status);
    } else {
      Navigator.of(context).pop(status);
    }
  }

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
      _captchaVersion++;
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
    });
    widget.onSessionChanged();
  }

  Future<void> _getImage() async {
    if (_busy) return;
    if (!_credentialsValid()) return;
    final username = _username.text.trim();
    final password = _password.text;
    setState(() {
      _loadingCaptcha = true;
      _error = null;
      _code.clear();
    });
    try {
      _gateway ??= await widget.runtime;
      if (!mounted) return;
      final _ = _lifecycle;
      _started = true;
      if (_pending) await _updateCredentials();
      final image = _pending
          ? await _gateway!.refreshUseregCaptcha()
          : await _gateway!.startUseregLogin(
              username: username,
              password: password,
            );
      if (!mounted) return;
      _pending = true;
      try {
        await _showImage(image);
      } on Object {
        throw const FormatException('网络自助验证码响应格式异常');
      }
    } on Object catch (error) {
      await _recoverPresentation(error);
    } finally {
      if (mounted) setState(() => _loadingCaptcha = false);
    }
  }

  Future<void> _close() async {
    if (_busy) return;
    setState(() => _closing = true);
    try {
      if (_started && !_completed) await _lifecycle.cancelUseregLogin();
      if (!mounted) return;
      _started = false;
      setState(() => _closing = false);
      widget.onSessionChanged();
      _finish(null);
    } on Object catch (error) {
      if (mounted) {
        setState(() {
          _closing = false;
          _error = runtimeErrorMessage(error);
        });
      }
    }
  }

  Future<void> _updateCredentials() async {
    final gateway = _gateway;
    if (gateway is UseregEditableLoginRuntimeGateway) {
      await (gateway as UseregEditableLoginRuntimeGateway)
          .updateUseregLoginCredentials(
            username: _username.text.trim(),
            password: _password.text.isEmpty ? null : _password.text,
          );
    }
  }

  Future<void> _submit() async {
    if (_busy || _captcha == null) return;
    if (!_credentialsValid()) return;
    final code = _code.text.trim();
    if (code.isEmpty) {
      setState(() => _error = '请输入网络自助验证码');
      return;
    }
    setState(() {
      _submitting = true;
      _error = null;
    });
    try {
      await _updateCredentials();
      final status = await _gateway!.completeUseregLogin(verifyCode: code);
      if (!mounted) return;
      if (status.error case final error? when error.trim().isNotEmpty) {
        await _recoverPresentation(error);
        return;
      }
      _completed = true;
      _password.clear();
      _code.clear();
      setState(() => _submitting = false);
      widget.onSessionChanged();
      // The parent verifies the actual USEREG catalog proof, not merely the
      // primary identity state carried by this return value.
      _finish(status);
    } on Object catch (error) {
      await _recoverPresentation(error);
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = ThudoThemeExtension.of(context);
    return thudoEnsureForuiTheme(
      context,
      PopScope(
        canPop: !_busy,
        child: ServiceFeatureFrame(
        title: const Text('登录网络自助'),
        content: SizedBox(
          width: 440,
          child: SingleChildScrollView(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 460),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(
                        horizontal: ThudoSpacing.sm,
                        vertical: 10,
                      ),
                      decoration: BoxDecoration(
                        color: tokens.surfaceSunken,
                        borderRadius: ThudoRadius.medium,
                        border: Border.all(
                          color: theme.colorScheme.outlineVariant.withValues(
                            alpha: 0.65,
                          ),
                        ),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Padding(
                            padding: const EdgeInsets.only(top: 1),
                            child: Icon(
                              Icons.wifi_outlined,
                              size: 16,
                              color: theme.colorScheme.primary,
                            ),
                          ),
                          const SizedBox(width: ThudoSpacing.xs),
                          Expanded(
                            child: Text(
                              widget.initialCaptcha != null && _pending
                                  ? '校园账号已登录，输入图片验证码即可完成网络自助登录。'
                                  : '请使用校园网络账号；如果与学号不同，请修改。',
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant,
                                height: 1.45,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: ThudoSpacing.md),
                    ThudoTextField(
                      controller: _username,
                      enabled: !_busy,
                      label: const Text('网络自助账号'),
                    ),
                    const SizedBox(height: ThudoSpacing.sm),
                    ThudoTextField(
                      controller: _password,
                      enabled: !_busy,
                      obscureText: _obscurePassword,
                      label: const Text('网络自助密码'),
                      hint: _pending ? '留空使用已填写的密码，或输入新密码' : '留空使用本机已保存的密码',
                      onSubmitted: (_) =>
                          _captcha == null ? _getImage() : _submit(),
                      suffixIcon: ThudoIconButton(
                        key: const ValueKey('usereg-password-visibility-toggle'),
                        tooltip: _obscurePassword ? '显示密码' : '隐藏密码',
                        onPressed: _busy
                            ? null
                            : () => setState(
                                () => _obscurePassword = !_obscurePassword,
                              ),
                        icon: Icon(
                          _obscurePassword
                              ? Icons.visibility_outlined
                              : Icons.visibility_off_outlined,
                          size: 18,
                        ),
                      ),
                    ),
                    const SizedBox(height: ThudoSpacing.md),
                    Row(
                      children: [
                        Expanded(
                          child: ThudoTappable(
                            key: const ValueKey('usereg-captcha-tappable'),
                            semanticsLabel: _pending ? '点击刷新验证码' : '点击获取验证码',
                            onTap: _busy ? null : _getImage,
                            child: Container(
                              height: 68,
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                color: tokens.surfaceSunken,
                                borderRadius: ThudoRadius.medium,
                                border: Border.all(
                                  color: theme.colorScheme.outlineVariant
                                      .withValues(alpha: 0.75),
                                ),
                              ),
                                child: ThudoAnimatedSwitcher(
                                  duration: ThudoMotion.fast,
                                  alignment: Alignment.center,
                                  child: _captcha != null
                                      ? Stack(
                                          key: ValueKey<String>(
                                            'usereg-captcha-$_captchaVersion',
                                          ),
                                          fit: StackFit.expand,
                                          alignment: Alignment.center,
                                          children: [
                                            Center(
                                              child: ClipRRect(
                                                borderRadius: ThudoRadius.small,
                                                child: Image.memory(
                                                  _captcha!.bytes,
                                                  fit: BoxFit.contain,
                                                  gaplessPlayback: true,
                                                ),
                                              ),
                                            ),
                                            if (_loadingCaptcha)
                                              Positioned.fill(
                                                child: Container(
                                                  decoration: BoxDecoration(
                                                    color: theme
                                                        .colorScheme
                                                        .surface
                                                        .withValues(
                                                          alpha: 0.68,
                                                        ),
                                                    borderRadius:
                                                        ThudoRadius.medium,
                                                  ),
                                                  alignment: Alignment.center,
                                                  child:
                                                      const ThudoActivityIndicator(
                                                        size: 18,
                                                        label: '正在刷新验证码',
                                                      ),
                                                ),
                                              ),
                                          ],
                                        )
                                      : _loadingCaptcha
                                      ? const Row(
                                          key: ValueKey<String>(
                                            'usereg-captcha-loading',
                                          ),
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            ThudoActivityIndicator(
                                              size: 16,
                                              label: '正在获取验证码',
                                            ),
                                            SizedBox(width: ThudoSpacing.xs),
                                            Text('正在获取验证码…'),
                                          ],
                                        )
                                      : Text(
                                          _pending ? '点击刷新验证码' : '点击获取验证码',
                                          key: const ValueKey<String>(
                                            'usereg-captcha-empty',
                                          ),
                                          style: theme.textTheme.bodySmall
                                              ?.copyWith(
                                                color: theme
                                                    .colorScheme
                                                    .onSurfaceVariant,
                                              ),
                                        ),
                                ),
                            ),
                          ),
                        ),
                        const SizedBox(width: ThudoSpacing.sm),
                        ThudoButton(
                          variant: FButtonVariant.ghost,
                          size: FButtonSizeVariant.sm,
                          loading: _loadingCaptcha,
                          loadingLabel: '正在获取验证码',
                          onPress: _busy ? null : _getImage,
                          prefix: const Icon(Icons.refresh, size: 16),
                          child: Text(_pending ? '刷新验证码' : '获取验证码'),
                        ),
                      ],
                    ),
                    const SizedBox(height: ThudoSpacing.sm),
                    ThudoTextField(
                      controller: _code,
                      enabled: !_busy && _captcha != null,
                      label: const Text('图片验证码'),
                      textInputAction: TextInputAction.done,
                      onSubmitted: (_) => _submit(),
                    ),
                    ThudoAnimatedReveal(
                      visible: _error != null,
                      child: Padding(
                        padding: const EdgeInsets.only(top: ThudoSpacing.sm),
                        child: _error != null
                            ? ThudoAlertBanner(
                                title: Text(_error!),
                                destructive: true,
                              )
                            : const SizedBox.shrink(),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        actions: [
          ThudoButton(
            variant: FButtonVariant.ghost,
            size: FButtonSizeVariant.sm,
            loading: _closing,
            loadingLabel: '正在关闭',
            onPress: _busy ? null : _close,
            child: Text(widget.onFinished == null ? '取消' : '稍后登录网络自助'),
          ),
          ThudoButton(
            variant: FButtonVariant.primary,
            size: FButtonSizeVariant.sm,
            loading: _submitting,
            loadingLabel: '正在登录',
            onPress: _busy || _captcha == null ? null : _submit,
            child: const Text('登录'),
          ),
        ],
      ),
      ),
    );
  }
}
