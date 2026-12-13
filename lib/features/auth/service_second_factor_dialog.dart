import 'dart:async';

import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/campus_runtime.dart';
import '../../state/campus_auth_controller.dart';

/// Displays a centered [ThudoDialog] for per-service second-factor verification
/// (分服务二次验证).
///
/// Returns `true` when verification succeeds, `false` when cancelled, or `null`
/// if dismissed.
Future<bool?> showServiceSecondFactorDialog(
  BuildContext context,
  WidgetRef ref, {
  required String serviceTitle,
  P3CampusRuntimeGateway? gateway,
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
  final P3CampusRuntimeGateway? gateway;

  @override
  State<_ServiceSecondFactorDialog> createState() =>
      _ServiceSecondFactorDialogState();
}

class _ServiceSecondFactorDialogState
    extends State<_ServiceSecondFactorDialog> {
  static const List<String> _defaultMethods = <String>['sms', 'totp', 'wechat'];

  final TextEditingController _codeController = TextEditingController();
  String _selectedMethod = 'sms';
  List<String> _availableMethods = _defaultMethods;
  String? _maskedPhone;
  bool _sending = false;
  bool _submitting = false;
  String? _statusMessage;
  bool _statusIsError = false;

  bool get _busy => _sending || _submitting;

  @override
  void dispose() {
    _codeController.dispose();
    super.dispose();
  }

  Future<P3CampusRuntimeGateway?> _resolveGateway() async {
    if (widget.gateway != null) {
      return widget.gateway;
    }
    try {
      final gw = await widget.ref.read(campusRuntimeProvider.future);
      return gw is P3CampusRuntimeGateway ? gw as P3CampusRuntimeGateway : null;
    } catch (_) {
      return null;
    }
  }

  Future<void> _sendCode() async {
    if (_busy) return;
    setState(() {
      _sending = true;
      _statusMessage = null;
      _statusIsError = false;
    });
    final gw = await _resolveGateway();
    if (!mounted) return;
    if (gw == null) {
      setState(() {
        _sending = false;
        _statusMessage = '当前运行时不支持分服务二次验证';
        _statusIsError = true;
      });
      return;
    }
    try {
      final res = await gw.sendServiceSecondFactorCode(method: _selectedMethod);
      if (!mounted) return;
      final error = _trimOrNull(res.error);
      if (res.secondFactorMethods.isNotEmpty) {
        _availableMethods = res.secondFactorMethods;
        if (!_availableMethods.contains(_selectedMethod)) {
          _selectedMethod = _availableMethods.first;
        }
      }
      _maskedPhone = _trimOrNull(res.maskedPhone) ?? _maskedPhone;
      if (error != null) {
        setState(() {
          _sending = false;
          _statusMessage = error;
          _statusIsError = true;
        });
      } else {
        final target = _maskedPhone != null ? '（$_maskedPhone）' : '';
        setState(() {
          _sending = false;
          _statusMessage = '验证码已发送$target，请查收并输入';
          _statusIsError = false;
        });
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _sending = false;
        _statusMessage = '发送验证码失败：$e';
        _statusIsError = true;
      });
    }
  }

  Future<void> _submitVerification() async {
    if (_busy) return;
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
    final gw = await _resolveGateway();
    if (!mounted) return;
    if (gw == null) {
      setState(() {
        _submitting = false;
        _statusMessage = '当前运行时不支持分服务二次验证';
        _statusIsError = true;
      });
      return;
    }
    try {
      final res = await gw.completeServiceSecondFactor(verificationCode: code);
      if (!mounted) return;
      final error = _trimOrNull(res.error);
      final normalizedState = res.state.trim().toLowerCase();
      final failed =
          error != null ||
          normalizedState == 'error' ||
          normalizedState == 'failed' ||
          normalizedState == 'second_factor_required';
      if (failed) {
        setState(() {
          _submitting = false;
          _statusMessage = error ?? '二次验证未通过，请检查验证码后重试';
          _statusIsError = true;
        });
        return;
      }
      setState(() {
        _submitting = false;
        _statusMessage = '验证成功';
        _statusIsError = false;
      });
      Navigator.of(context).pop(true);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _submitting = false;
        _statusMessage = '提交验证失败：$e';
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
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final method in _availableMethods)
                  ThudoFilterPill(
                    label: _serviceSecondFactorMethodLabel(method),
                    selected: _selectedMethod == method,
                    onPressed: _busy
                        ? null
                        : () {
                            setState(() {
                              _selectedMethod = method;
                              _statusMessage = null;
                              _statusIsError = false;
                            });
                          },
                  ),
              ],
            ),
            const SizedBox(height: 12),
            Align(
              alignment: Alignment.centerLeft,
              child: ThudoButton(
                variant: FButtonVariant.outline,
                size: FButtonSizeVariant.sm,
                onPress: _busy ? null : () => unawaited(_sendCode()),
                prefix: _sending
                    ? const ThudoActivityIndicator(
                        size: 14,
                        label: '正在发送验证码',
                      )
                    : const Icon(Icons.send_outlined, size: 16),
                child: Text(_sending ? '正在发送...' : '发送验证码'),
              ),
            ),
            const SizedBox(height: 16),
            ThudoTextField(
              controller: _codeController,
              enabled: !_busy,
              keyboardType: TextInputType.number,
              textInputAction: TextInputAction.done,
              onSubmitted: (_) => unawaited(_submitVerification()),
              label: const Text('验证码'),
              hint: '请输入收到的验证码或动态码',
            ),
            if (_statusMessage != null) ...[
              const SizedBox(height: 12),
              ThudoAlertBanner(
                title: Text(_statusMessage!),
                destructive: _statusIsError,
              ),
            ],
          ],
        ),
      ),
      actions: [
        ThudoButton(
          variant: FButtonVariant.ghost,
          size: FButtonSizeVariant.sm,
          onPress: _busy ? null : () => Navigator.of(context).pop(false),
          child: const Text('取消'),
        ),
        ThudoButton(
          variant: FButtonVariant.primary,
          size: FButtonSizeVariant.sm,
          onPress: _busy ? null : () => unawaited(_submitVerification()),
          child: _submitting
              ? const ThudoActivityIndicator(
                  size: 16,
                  label: '正在提交验证',
                )
              : const Text('提交验证'),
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

String? _trimOrNull(String? value) {
  final trimmed = value?.trim();
  return (trimmed == null || trimmed.isEmpty) ? null : trimmed;
}
