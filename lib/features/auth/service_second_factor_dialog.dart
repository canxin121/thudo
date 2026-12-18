import 'dart:async';

import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:thukit/auth.dart';

import '../../core/service_data_sync.dart';
import '../../data/service_glance_service.dart' show thuKitServiceGlanceProvider;
import '../../data/thukit_failure.dart';
import '../../state/campus_auth_controller.dart';
import '../../state/overview_controller.dart';
import '../../state/thos_controller.dart';
import '../../state/thukit_client_provider.dart';

/// Displays a centered [ThudoDialog] for per-service second-factor verification
/// (分服务二次验证).
///
/// Returns `true` when verification succeeds, `false` when cancelled, or `null`
/// if dismissed.
Future<bool?> showServiceSecondFactorDialog(
  BuildContext context,
  WidgetRef ref, {
  required String serviceTitle,
  Object? gateway,
}) {
  return showThudoDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (_) => _ServiceSecondFactorDialog(
      ref: ref,
      serviceTitle: serviceTitle,
      gateway: gateway,
    ),
  );
}

class _ServiceSecondFactorDialog extends StatefulWidget {
  const _ServiceSecondFactorDialog({
    required this.ref,
    required this.serviceTitle,
    this.gateway,
  });

  final WidgetRef ref;
  final String serviceTitle;
  final Object? gateway;

  @override
  State<_ServiceSecondFactorDialog> createState() =>
      _ServiceSecondFactorDialogState();
}

class _ServiceSecondFactorDialogState
    extends State<_ServiceSecondFactorDialog> {
  static const List<String> _defaultMethods = <String>['sms', 'totp', 'wechat'];
  static const int _sendCooldownDurationSeconds = 60;

  final TextEditingController _codeController = TextEditingController();
  String _selectedMethod = 'sms';
  List<String> _availableMethods = _defaultMethods;
  String? _maskedPhone;
  bool _sending = false;
  bool _submitting = false;
  String? _statusMessage;
  bool _statusIsError = false;
  Timer? _cooldownTimer;
  int _cooldownSeconds = 0;

  bool get _busy => _sending || _submitting;
  bool get _isTotp => _selectedMethod.toLowerCase() == 'totp';
  bool get _isUnknownMethod =>
      _parseMethod(_selectedMethod) == SecondFactorMethod.unknown;

  @override
  void initState() {
    super.initState();
    unawaited(_loadInitialInteraction());
  }

  Future<void> _loadInitialInteraction() async {
    final client = await _resolveClient();
    if (!mounted || client == null) return;
    try {
      final interaction = await ThuKitFailure.guard(
        client.auth.identity.interaction,
      );
      if (!mounted || interaction == null) return;
      final methods = interaction.methods
          .where((m) => m != SecondFactorMethod.unknown)
          .map(_methodWireName)
          .toList(growable: false);
      setState(() {
        if (methods.isNotEmpty) {
          _availableMethods = methods;
          if (!_availableMethods.contains(_selectedMethod)) {
            _selectedMethod = _availableMethods.first;
          }
        }
        _maskedPhone = _trimOrNull(interaction.maskedPhone) ?? _maskedPhone;
      });
    } on Object {
      // Initial interaction hydration is best-effort; defaults remain usable.
    }
  }

  Future<void> _cancelAndClose() async {
    final client = await _resolveClient();
    if (client != null) {
      try {
        await client.auth.identity.cancelServiceSecondFactor();
      } on Object {
        // Best-effort cancellation never blocks dismissing the dialog.
      }
    }
    if (mounted) {
      Navigator.of(context).pop(false);
    }
  }

  @override
  void dispose() {
    _stopCooldown();
    _codeController.dispose();
    super.dispose();
  }

  void _startCooldown() {
    _cooldownTimer?.cancel();
    setState(() => _cooldownSeconds = _sendCooldownDurationSeconds);
    _cooldownTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      if (_cooldownSeconds <= 1) {
        timer.cancel();
        _cooldownTimer = null;
        setState(() => _cooldownSeconds = 0);
      } else {
        setState(() => _cooldownSeconds -= 1);
      }
    });
  }

  void _stopCooldown() {
    _cooldownTimer?.cancel();
    _cooldownTimer = null;
    _cooldownSeconds = 0;
  }

  Future<ThuKitClient?> _resolveClient() async {
    if (widget.gateway case final ThuKitClient client) {
      return client;
    }
    try {
      return await widget.ref.read(thuKitClientProvider.future);
    } on Object {
      return null;
    }
  }

  SecondFactorMethod _parseMethod(String raw) => switch (raw.trim().toLowerCase()) {
    'sms' => SecondFactorMethod.sms,
    'totp' => SecondFactorMethod.totp,
    'wechat' => SecondFactorMethod.wechat,
    'mobile' => SecondFactorMethod.mobile,
    _ => SecondFactorMethod.unknown,
  };

  String _methodWireName(SecondFactorMethod method) => switch (method) {
    SecondFactorMethod.sms => 'sms',
    SecondFactorMethod.totp => 'totp',
    SecondFactorMethod.wechat => 'wechat',
    SecondFactorMethod.mobile => 'mobile',
    SecondFactorMethod.unknown => 'unknown',
  };

  Future<void> _sendCode() async {
    if (_busy || _isTotp || _cooldownSeconds > 0) return;
    final parsedMethod = _parseMethod(_selectedMethod);
    if (parsedMethod == SecondFactorMethod.unknown) {
      setState(() {
        _statusMessage = '不支持的验证方式，无法发送验证码';
        _statusIsError = true;
      });
      return;
    }
    setState(() {
      _sending = true;
      _statusMessage = null;
      _statusIsError = false;
    });
    final client = await _resolveClient();
    if (!mounted) return;
    if (client == null) {
      setState(() {
        _sending = false;
        _statusMessage = '当前运行时不支持分服务二次验证';
        _statusIsError = true;
      });
      return;
    }
    try {
      await ThuKitFailure.guard(
        () => client.auth.identity.sendServiceSecondFactorCode(parsedMethod),
      );
      if (!mounted) return;
      try {
        final interaction = await ThuKitFailure.guard(
          client.auth.identity.interaction,
        );
        if (interaction != null) {
          final methods = interaction.methods
              .where((m) => m != SecondFactorMethod.unknown)
              .map(_methodWireName)
              .toList(growable: false);
          if (methods.isNotEmpty) {
            _availableMethods = methods;
            if (!_availableMethods.contains(_selectedMethod)) {
              _selectedMethod = _availableMethods.first;
            }
          }
          _maskedPhone = _trimOrNull(interaction.maskedPhone) ?? _maskedPhone;
        }
      } on Object {
        // Metadata refresh is optional after code delivery succeeds.
      }
      if (!mounted) return;
      final target = _maskedPhone != null ? '（$_maskedPhone）' : '';
      setState(() {
        _sending = false;
        _statusMessage = '验证码已发送$target，请查收并输入';
        _statusIsError = false;
      });
      _startCooldown();
    } on Object catch (e) {
      if (!mounted) return;
      setState(() {
        _sending = false;
        _statusMessage = _localizeServiceSecondFactorError(
          e,
          fallback: '发送验证码失败，请检查网络后重试',
        );
        _statusIsError = true;
      });
    }
  }

  Future<void> _submitVerification() async {
    if (_busy) return;
    final parsedMethod = _parseMethod(_selectedMethod);
    if (parsedMethod == SecondFactorMethod.unknown) {
      setState(() {
        _statusMessage = '不支持的验证方式，无法提交验证';
        _statusIsError = true;
      });
      return;
    }
    final code = _codeController.text.trim();
    if (code.isEmpty) {
      setState(() {
        _statusMessage = '请输入验证码';
        _statusIsError = true;
      });
      return;
    }
    setState(() {
      _submitting = true;
      _statusMessage = null;
      _statusIsError = false;
    });
    final client = await _resolveClient();
    if (!mounted) return;
    if (client == null) {
      setState(() {
        _submitting = false;
        _statusMessage = '当前运行时不支持分服务二次验证';
        _statusIsError = true;
      });
      return;
    }
    try {
      final status = await ThuKitFailure.guard(
        () => client.auth.identity.completeServiceSecondFactor(
          method: parsedMethod,
          verificationCode: code,
        ),
      );
      if (!mounted) return;
      if (status.identity.state != AccountState.authenticated) {
        setState(() {
          _submitting = false;
          _statusMessage = '二次验证未通过，请检查验证码后重试';
          _statusIsError = true;
        });
        return;
      }
      setState(() {
        _submitting = false;
        _statusMessage = '验证成功';
        _statusIsError = false;
      });
      widget.ref.invalidate(thuKitServiceGlanceProvider);
      widget.ref.invalidate(overviewProvider);
      widget.ref.invalidate(thosPendingProvider);
      ServiceDataSyncBus.instance.reset();
      Navigator.of(context).pop(true);
    } on Object catch (e) {
      if (!mounted) return;
      setState(() {
        _submitting = false;
        _statusMessage = _localizeServiceSecondFactorError(
          e,
          fallback: '提交验证失败，请检查网络或验证码后重试',
        );
        _statusIsError = true;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return ThudoDialog(
      title: Text('${widget.serviceTitle} · 二次验证'),
      constraints: const BoxConstraints(minWidth: 300, maxWidth: 460),
      body: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              '访问「${widget.serviceTitle}」需要完成清华身份二次验证。请选择验证方式并输入验证码。',
              style: theme.textTheme.bodyMedium,
            ),
            if (_maskedPhone != null) ...[
              const SizedBox(height: 8),
              Text(
                '绑定手机号：$_maskedPhone',
                style: theme.textTheme.bodySmall,
              ),
            ],
            const SizedBox(height: 16),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final method in _availableMethods)
                  ThudoFilterPill(
                    label: _serviceSecondFactorMethodLabel(method),
                    selected: _selectedMethod == method,
                    expand: false,
                    onPressed: _busy
                        ? null
                        : () {
                            _stopCooldown();
                            setState(() {
                              _selectedMethod = method;
                              _statusMessage = null;
                              _statusIsError = false;
                            });
                          },
                  ),
              ],
            ),
            if (!_isTotp) ...[
              const SizedBox(height: 12),
              Align(
                alignment: Alignment.centerLeft,
                child: ThudoButton(
                  key: const ValueKey('service-second-factor-send-button'),
                  variant: FButtonVariant.outline,
                  size: FButtonSizeVariant.sm,
                  mainAxisSize: MainAxisSize.min,
                  onPress: _busy || _cooldownSeconds > 0 || _isUnknownMethod
                      ? null
                      : () => unawaited(_sendCode()),
                  prefix: _sending
                      ? const ThudoActivityIndicator(
                          size: 14,
                          label: '正在发送验证码',
                        )
                      : const Icon(Icons.send_outlined, size: 16),
                  child: Text(
                    _sending
                        ? '正在发送...'
                        : _cooldownSeconds > 0
                        ? '重新发送 (${_cooldownSeconds}s)'
                        : '发送验证码',
                  ),
                ),
              ),
            ],
            const SizedBox(height: 16),
            ThudoTextField(
              controller: _codeController,
              enabled: !_busy,
              keyboardType: TextInputType.number,
              textInputAction: TextInputAction.done,
              onSubmitted: (_) => unawaited(_submitVerification()),
              label: const Text('验证码'),
              hint: _isTotp ? '请输入验证器 App 中的动态码' : '请输入收到的验证码',
            ),
            if (_statusMessage != null || _isUnknownMethod) ...[
              const SizedBox(height: 12),
              ThudoAlertBanner(
                title: Text(_statusMessage ?? '不支持的验证方式，请选择其他验证方式'),
                destructive: _statusIsError || _isUnknownMethod,
              ),
            ],
          ],
        ),
      ),
      actions: [
        Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            ThudoButton(
              variant: FButtonVariant.ghost,
              size: FButtonSizeVariant.sm,
              mainAxisSize: MainAxisSize.min,
              onPress: _busy ? null : () => unawaited(_cancelAndClose()),
              child: const Text('取消'),
            ),
            const SizedBox(width: 8),
            ThudoButton(
              variant: FButtonVariant.primary,
              size: FButtonSizeVariant.sm,
              mainAxisSize: MainAxisSize.min,
              onPress: _busy || _isUnknownMethod
                  ? null
                  : () => unawaited(_submitVerification()),
              child: _submitting
                  ? const ThudoActivityIndicator(
                      size: 16,
                      label: '正在提交验证',
                    )
                  : const Text('提交验证'),
            ),
          ],
        ),
      ],
    );
  }
}

String _serviceSecondFactorMethodLabel(String method) =>
    switch (method.toLowerCase()) {
      'sms' || 'mobile' => '短信验证码',
      'totp' => '动态码',
      'wechat' => '微信验证',
      _ => method,
    };

String _localizeServiceSecondFactorError(
  Object error, {
  required String fallback,
}) {
  if (error is TimeoutException) {
    return '验证请求超时，请检查网络后重试';
  }
  final rawLower = error.toString().toLowerCase();
  if (rawLower.contains('timeout') || rawLower.contains('timed out')) {
    return '验证请求超时，请检查网络后重试';
  }
  if (rawLower.contains('socketexception') ||
      rawLower.contains('connection refused') ||
      rawLower.contains('network') ||
      rawLower.contains('failed host lookup')) {
    return '网络连接异常，请检查网络设置后重试';
  }
  final resolved = runtimeErrorMessage(error).trim();
  if (resolved.isEmpty || resolved == '请求未完成，原因尚未确认，请重试') {
    return fallback;
  }
  final lower = resolved.toLowerCase();
  if (lower.contains('bad state') ||
      lower.startsWith('exception:') ||
      lower.startsWith('stateerror:') ||
      lower.startsWith('formatexception:')) {
    final cleaned = resolved
        .replaceFirst(
          RegExp(r'^(Exception|StateError|FormatException|Bad state):\s*'),
          '',
        )
        .trim();
    if (cleaned.isNotEmpty && RegExp(r'[\u4e00-\u9fff]').hasMatch(cleaned)) {
      return cleaned;
    }
    return fallback;
  }
  if (!RegExp(r'[\u4e00-\u9fff]').hasMatch(resolved)) {
    return fallback;
  }
  return resolved;
}

String? _trimOrNull(String? value) {
  final trimmed = value?.trim();
  return (trimmed == null || trimmed.isEmpty) ? null : trimmed;
}
