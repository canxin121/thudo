import 'dart:async';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:thukit/auth.dart';

import '../../core/core.dart';
import '../../data/thukit_failure.dart';
import '../../state/campus_auth_controller.dart' show runtimeErrorMessage;
import '../../state/thukit_client_provider.dart';
import '../services/widgets/service_feature_frame.dart';

/// Minimal self-service (USEREG) login surface backed by [ThuKitClient].
///
/// Offline widget tests may implement this interface directly and pass it via
/// [UseregLoginPage.runtime].
abstract interface class UseregSelfServiceGateway {
  Future<SelfServiceLoginPhase> phase();
  Future<SelfServiceCaptcha> startLogin({
    required String username,
    required String password,
    bool rememberCredentials = false,
  });
  Future<SelfServiceCaptcha> startSavedLogin({required String username});
  Future<SelfServiceCaptcha> refreshCaptcha();
  Future<SelfServiceLoginResult> submitCaptcha({
    required String answer,
    String? smsCode,
  });
  Future<void> cancelLogin();
}

class _ThuKitSelfServiceAdapter implements UseregSelfServiceGateway {
  const _ThuKitSelfServiceAdapter(this._client);

  final SelfServiceAuthClient _client;

  @override
  Future<SelfServiceLoginPhase> phase() =>
      ThuKitFailure.guard(() => _client.phase());

  @override
  Future<SelfServiceCaptcha> startLogin({
    required String username,
    required String password,
    bool rememberCredentials = false,
  }) => ThuKitFailure.guard(
    () => _client.startLogin(
      username: username,
      password: password,
      rememberCredentials: rememberCredentials,
    ),
  );

  @override
  Future<SelfServiceCaptcha> startSavedLogin({required String username}) =>
      ThuKitFailure.guard(() => _client.startSavedLogin(username: username));

  @override
  Future<SelfServiceCaptcha> refreshCaptcha() =>
      ThuKitFailure.guard(() => _client.refreshCaptcha());

  @override
  Future<SelfServiceLoginResult> submitCaptcha({
    required String answer,
    String? smsCode,
  }) => ThuKitFailure.guard(
    () => _client.submitCaptcha(answer: answer, smsCode: smsCode),
  );

  @override
  Future<void> cancelLogin() => ThuKitFailure.guard(() => _client.cancelLogin());
}

SelfServiceCaptcha? _coerceCaptcha(Object? raw) {
  if (raw == null) return null;
  if (raw is SelfServiceCaptcha) return raw;
  try {
    final dynamic candidate = raw;
    final bytes = candidate.bytes;
    final contentType = candidate.contentType;
    if (bytes is Uint8List && contentType is String) {
      return SelfServiceCaptcha(contentType: contentType, bytes: bytes);
    }
  } on Object {
    return null;
  }
  return null;
}

/// Navigation ownership, not an authentication decision. Only one form may
/// present the shared SDK client's unfinished network login at a time.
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
class UseregLoginPage extends ConsumerStatefulWidget {
  const UseregLoginPage({
    super.key,
    this.runtime,
    required this.initialUsername,
    required this.onSessionChanged,
    this.autoFetchCaptcha = true,
    this.initialCaptcha,
    this.onFinished,
    this.embedded = false,
    this.rememberCredentials = false,
  });

  /// Optional test or caller-supplied runtime future. When it resolves to a
  /// [UseregSelfServiceGateway], [SelfServiceAuthClient], or [ThuKitClient],
  /// that instance is used; otherwise [thuKitClientProvider] is resolved.
  final Future<Object>? runtime;
  final String initialUsername;
  final VoidCallback onSessionChanged;
  final bool autoFetchCaptcha;
  final Object? initialCaptcha;
  final ValueChanged<AuthStatus?>? onFinished;
  final bool embedded;
  final bool rememberCredentials;

  @override
  ConsumerState<UseregLoginPage> createState() => _UseregLoginPageState();
}

class _UseregLoginPageState extends ConsumerState<UseregLoginPage> {
  late final _username = TextEditingController(text: widget.initialUsername);
  final _password = TextEditingController();
  final _code = TextEditingController();
  final _smsCode = TextEditingController();
  UseregSelfServiceGateway? _gateway;
  SelfServiceCaptcha? _captcha;
  String? _activeUsername;
  String? _activePassword;
  int _captchaVersion = 0;
  String? _error;
  bool _pending = false;
  bool _started = false;
  bool _completed = false;
  bool _loadingCaptcha = false;
  bool _submitting = false;
  bool _closing = false;
  bool _obscurePassword = true;
  bool _needsSmsCode = false;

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

  Future<UseregSelfServiceGateway> _resolveGateway() async {
    if (_gateway case final existing?) return existing;
    if (widget.runtime case final supplied?) {
      try {
        final resolved = await supplied;
        if (resolved is UseregSelfServiceGateway) {
          _gateway = resolved;
          return resolved;
        }
        if (resolved is SelfServiceAuthClient) {
          final adapter = _ThuKitSelfServiceAdapter(resolved);
          _gateway = adapter;
          return adapter;
        }
        if (resolved is ThuKitClient) {
          final adapter = _ThuKitSelfServiceAdapter(resolved.auth.selfService);
          _gateway = adapter;
          return adapter;
        }
      } on Object {
        // Fall through to thuKitClientProvider when legacy runtime is absent.
      }
    }
    final client = await ref.read(thuKitClientProvider.future);
    final adapter = _ThuKitSelfServiceAdapter(client.auth.selfService);
    _gateway = adapter;
    return adapter;
  }

  @override
  void initState() {
    super.initState();
    if (_coerceCaptcha(widget.initialCaptcha) != null) {
      _started = true;
      _pending = true;
      _loadingCaptcha = true;
      unawaited(_attachPreparedLogin());
    } else if (widget.autoFetchCaptcha && _username.text.trim().isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _captcha == null && !_busy) {
          unawaited(_getImage());
        }
      });
    }
  }

  Future<void> _attachPreparedLogin() async {
    try {
      await _resolveGateway();
      if (!mounted) return;
      final captcha = _coerceCaptcha(widget.initialCaptcha);
      if (captcha != null) {
        _activeUsername = _username.text.trim();
        _activePassword = _password.text;
        await _showImage(captcha);
      }
    } on Object catch (error) {
      if (mounted) await _recoverPresentation(error);
    } finally {
      if (mounted) setState(() => _loadingCaptcha = false);
    }
  }

  void _finish(AuthStatus? status) {
    if (widget.onFinished case final onFinished?) {
      onFinished(status);
    } else {
      Navigator.of(context).pop(status);
    }
  }

  @override
  void dispose() {
    if (_started && !_completed && _gateway != null) {
      // Local cleanup behind any in-flight request; it cannot replay login
      // or revoke an already proven session.
      unawaited(_gateway!.cancelLogin().catchError((Object _) {}));
    }
    _username.dispose();
    _password.dispose();
    _code.dispose();
    _smsCode.dispose();
    super.dispose();
  }

  Future<void> _showImage(SelfServiceCaptcha image) async {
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
    await _recoverPresentationWithMessage(runtimeErrorMessage(error));
  }

  Future<void> _recoverPresentationWithMessage(
    String message, {
    bool? needsSmsCode,
  }) async {
    var phase = SelfServiceLoginPhase.restartRequired;
    var stateConfirmed = true;
    try {
      if (_gateway != null) phase = await _gateway!.phase();
    } on Object {
      stateConfirmed = false;
    }
    if (!mounted) return;
    setState(() {
      _captcha = null;
      _code.clear();
      _pending = stateConfirmed
          ? phase != SelfServiceLoginPhase.restartRequired
          : _started;
      if (needsSmsCode != null) {
        _needsSmsCode = needsSmsCode;
      }
      _error = stateConfirmed
          ? message
          : '$message\n登录状态暂时无法确认，请取消后重新打开。';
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
      _captcha = null;
      _code.clear();
    });
    try {
      final gateway = await _resolveGateway();
      if (!mounted) return;
      _started = true;
      final credentialsChanged =
          _pending &&
          (_activeUsername != username || _activePassword != password);
      if (credentialsChanged) {
        await gateway.cancelLogin();
        _pending = false;
        _needsSmsCode = false;
        _smsCode.clear();
      }
      final SelfServiceCaptcha image;
      if (_pending) {
        image = await gateway.refreshCaptcha();
      } else if (password.isEmpty) {
        image = await gateway.startSavedLogin(username: username);
      } else {
        image = await gateway.startLogin(
          username: username,
          password: password,
          rememberCredentials: widget.rememberCredentials,
        );
      }
      if (!mounted) return;
      _activeUsername = username;
      _activePassword = password;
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
      if (_started && !_completed && _gateway != null) {
        await _gateway!.cancelLogin();
      }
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

  Future<void> _submit() async {
    if (_busy || _captcha == null) return;
    if (!_credentialsValid()) return;
    final code = _code.text.trim();
    if (code.isEmpty) {
      setState(() => _error = '请输入网络自助验证码');
      return;
    }
    final smsCode = _needsSmsCode ? _smsCode.text.trim() : '';
    if (_needsSmsCode && smsCode.isEmpty) {
      setState(() => _error = '请输入网络自助短信验证码');
      return;
    }
    setState(() {
      _submitting = true;
      _error = null;
    });
    try {
      final gateway = await _resolveGateway();
      final result = await gateway.submitCaptcha(
        answer: code,
        smsCode: smsCode.isEmpty ? null : smsCode,
      );
      if (!mounted) return;
      if (result.requiresInteraction) {
        await _recoverPresentationWithMessage(
          '网络自助登录需要短信验证码，请刷新图片验证码并输入短信验证码后重试',
          needsSmsCode: true,
        );
        return;
      }
      if (result.status.selfService.state != AccountState.authenticated) {
        await _recoverPresentationWithMessage(
          '网络自助登录未完成，请检查验证码后重试',
        );
        return;
      }
      _completed = true;
      _needsSmsCode = false;
      _password.clear();
      _code.clear();
      _smsCode.clear();
      setState(() => _submitting = false);
      widget.onSessionChanged();
      _finish(result.status);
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
    final formBody = SingleChildScrollView(
      padding: widget.embedded
          ? const EdgeInsets.symmetric(vertical: 8)
          : EdgeInsets.zero,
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
                                  : '请使用校园网络自助账号登录（非学号）。',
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
                      hint: '输入网络自助账号（非学号）',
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
                              height: 80,
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                color: tokens.surfaceSunken,
                                borderRadius: ThudoRadius.medium,
                                border: Border.all(
                                  color: theme.colorScheme.outlineVariant
                                      .withValues(alpha: 0.75),
                                ),
                              ),
                              child: _captcha != null
                                  ? ThudoAnimatedSwitcher(
                                      duration: ThudoMotion.fast,
                                      alignment: Alignment.center,
                                      child: Padding(
                                        key: ValueKey<String>(
                                          'usereg-captcha-$_captchaVersion',
                                        ),
                                        padding: const EdgeInsets.all(4),
                                        child: ClipRRect(
                                          borderRadius: ThudoRadius.small,
                                          child: Image.memory(
                                            _captcha!.bytes,
                                            width: double.infinity,
                                            height: double.infinity,
                                            fit: BoxFit.contain,
                                            filterQuality: FilterQuality.medium,
                                            gaplessPlayback: true,
                                          ),
                                        ),
                                      ),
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
                      textInputAction: _needsSmsCode
                          ? TextInputAction.next
                          : TextInputAction.done,
                      onSubmitted: (_) => _submit(),
                    ),
                    if (_needsSmsCode) ...[
                      const SizedBox(height: ThudoSpacing.sm),
                      ThudoTextField(
                        controller: _smsCode,
                        enabled: !_busy && _captcha != null,
                        label: const Text('短信验证码'),
                        hint: '输入收到的短信验证码',
                        textInputAction: TextInputAction.done,
                        onSubmitted: (_) => _submit(),
                      ),
                    ],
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
                    if (widget.embedded) ...[
                      const SizedBox(height: ThudoSpacing.md),
                      SizedBox(
                        width: double.infinity,
                        child: ThudoButton(
                          variant: FButtonVariant.primary,
                          size: FButtonSizeVariant.md,
                          loading: _submitting,
                          loadingLabel: '正在登录',
                          onPress: _busy || _captcha == null ? null : _submit,
                          child: const Text('登录网络自助'),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          );
    if (widget.embedded) {
      return thudoEnsureForuiTheme(context, formBody);
    }
    return thudoEnsureForuiTheme(
      context,
      PopScope(
        canPop: !_busy,
        child: ServiceFeatureFrame(
          title: const Text('登录网络自助'),
          content: SizedBox(width: 440, child: formBody),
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
