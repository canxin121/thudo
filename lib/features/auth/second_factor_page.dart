import 'package:flutter/material.dart';
import 'package:forui/forui.dart';

import '../../core/core.dart';
import '../../state/campus_auth_controller.dart';

class SecondFactorPage extends StatefulWidget {
  const SecondFactorPage({
    super.key,
    required this.state,
    required this.onSendCode,
    required this.onComplete,
    required this.onLogout,
    this.onRetry,
  });

  final CampusAuthState state;
  final Future<void> Function(String method) onSendCode;
  final Future<void> Function(String method, String code) onComplete;
  final VoidCallback onLogout;
  final VoidCallback? onRetry;

  @override
  State<SecondFactorPage> createState() => _SecondFactorPageState();
}

class _SecondFactorPageState extends State<SecondFactorPage> {
  late String? _selectedMethod;
  late final TextEditingController _codeController;
  String? _inputError;
  bool _localBusy = false;

  bool get _busy => _localBusy || widget.state.isBusy;

  @override
  void initState() {
    super.initState();
    _selectedMethod = _firstMethod(widget.state.secondFactorMethods);
    _codeController = TextEditingController();
  }

  @override
  void didUpdateWidget(covariant SecondFactorPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    final methods = widget.state.secondFactorMethods;
    if (oldWidget.state.username != widget.state.username ||
        _selectedMethod == null ||
        !methods.contains(_selectedMethod)) {
      _selectedMethod = _firstMethod(methods);
      _codeController.clear();
      _inputError = null;
    }
  }

  @override
  void dispose() {
    _codeController.dispose();
    super.dispose();
  }

  String get _method => _selectedMethod ?? '';

  Future<void> _complete() async {
    if (_busy || _method.isEmpty) {
      return;
    }
    final code = _codeController.text.trim();
    if (code.isEmpty) {
      setState(() => _inputError = '请输入验证码');
      return;
    }
    setState(() {
      _inputError = null;
      _localBusy = true;
      _codeController.clear();
    });
    try {
      await widget.onComplete(_method, code);
    } finally {
      if (mounted) setState(() => _localBusy = false);
    }
  }

  Future<void> _sendCode() async {
    if (_busy || _method.isEmpty || _method == 'totp') {
      return;
    }
    setState(() {
      _inputError = null;
      _localBusy = true;
      _codeController.clear();
    });
    try {
      await widget.onSendCode(_method);
    } finally {
      if (mounted) setState(() => _localBusy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = ShuimuliThemeExtension.of(context);
    final methods = widget.state.secondFactorMethods;
    final compact = MediaQuery.sizeOf(context).width < 600;

    return Scaffold(
      backgroundColor: colors.canvas,
      body: SafeArea(
        child: SingleChildScrollView(
          padding: EdgeInsets.symmetric(
            horizontal: compact ? ShuimuliSpacing.lg : ShuimuliSpacing.xxxl,
            vertical: compact ? ShuimuliSpacing.lg : ShuimuliSpacing.xxl,
          ),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 460),
              child: ShuimuliSurface(
                padding: EdgeInsets.symmetric(
                  horizontal: compact ? ShuimuliSpacing.lg : ShuimuliSpacing.xxl,
                  vertical: compact ? ShuimuliSpacing.xl : ShuimuliSpacing.xxl,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('完成二次验证', style: theme.textTheme.headlineMedium),
                    const SizedBox(height: ShuimuliSpacing.xs),
                    Text(
                      widget.state.username == null
                          ? '请选择验证方式继续'
                          : '${widget.state.username} 需要额外验证',
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                    if (widget.state.maskedPhone != null) ...[
                      const SizedBox(height: ShuimuliSpacing.xs),
                      Text(
                        '绑定手机：${widget.state.maskedPhone}',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                    if (widget.state.error != null) ...[
                      const SizedBox(height: ShuimuliSpacing.lg),
                      _SecondFactorMessage(message: widget.state.error!),
                    ],
                    if (_inputError case final message?) ...[
                      const SizedBox(height: ShuimuliSpacing.md),
                      _SecondFactorMessage(message: message),
                    ],
                    const SizedBox(height: ShuimuliSpacing.xl),
                    if (methods.isEmpty)
                      Text('当前没有可用的验证方式', style: theme.textTheme.bodyMedium)
                    else ...[
                      DropdownButtonFormField<String>(
                        initialValue: _selectedMethod,
                        decoration: const InputDecoration(
                          labelText: '验证方式',
                          prefixIcon: Icon(Icons.devices_other_outlined),
                        ),
                        items: [
                          for (final method in methods)
                            DropdownMenuItem(
                              value: method,
                              child: Text(_methodLabel(method)),
                            ),
                        ],
                        onChanged: _busy
                            ? null
                            : (value) => setState(() {
                                _selectedMethod = value;
                                _codeController.clear();
                                _inputError = null;
                              }),
                      ),
                      const SizedBox(height: ShuimuliSpacing.md),
                      if (_method != 'totp')
                        SizedBox(
                          width: double.infinity,
                          child: FButton(
                            variant: .outline,
                            onPress: _busy || _method.isEmpty
                                ? null
                                : _sendCode,
                            child: const Text('发送验证码'),
                          ),
                        ),
                      const SizedBox(height: ShuimuliSpacing.md),
                      TextField(
                        controller: _codeController,
                        enabled: !_busy,
                        keyboardType: TextInputType.number,
                        textInputAction: TextInputAction.done,
                        onSubmitted: (_) => _complete(),
                        onChanged: (_) {
                          if (_inputError != null) {
                            setState(() => _inputError = null);
                          }
                        },
                        decoration: const InputDecoration(
                          labelText: '验证码',
                          hintText: '输入当前验证方式的验证码',
                          prefixIcon: Icon(Icons.password_outlined),
                        ),
                      ),
                      const SizedBox(height: ShuimuliSpacing.xl),
                      SizedBox(
                        width: double.infinity,
                        child: FButton(
                          onPress: _busy || _method.isEmpty ? null : _complete,
                          size: .lg,
                          child: _busy
                              ? SizedBox(
                                  width: 20,
                                  height: 20,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: Theme.of(
                                      context,
                                    ).colorScheme.onPrimary,
                                  ),
                                )
                              : const Text('完成验证'),
                        ),
                      ),
                    ],
                    if (methods.isEmpty && widget.onRetry != null) ...[
                      const SizedBox(height: ShuimuliSpacing.md),
                      SizedBox(
                        width: double.infinity,
                        child: FButton(
                          variant: .outline,
                          onPress: _busy ? null : widget.onRetry,
                          child: const Text('重新读取认证状态'),
                        ),
                      ),
                    ],
                    const SizedBox(height: ShuimuliSpacing.md),
                    Center(
                      child: TextButton(
                        onPressed: _busy ? null : widget.onLogout,
                        child: const Text('返回登录'),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

String _methodLabel(String method) {
  return switch (method) {
    'sms' || 'mobile' => '短信验证码',
    'totp' => '验证器动态码',
    'wechat' => '微信验证',
    _ => '其他验证方式',
  };
}

String? _firstMethod(List<String> methods) {
  return methods.isEmpty ? null : methods.first;
}

class _SecondFactorMessage extends StatelessWidget {
  const _SecondFactorMessage({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    final colors = ShuimuliThemeExtension.of(context);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(
        horizontal: ShuimuliSpacing.md,
        vertical: ShuimuliSpacing.sm,
      ),
      decoration: BoxDecoration(
        color: colors.danger.withValues(alpha: 0.08),
        borderRadius: ShuimuliRadius.medium,
        border: Border.all(color: colors.danger.withValues(alpha: 0.2)),
      ),
      child: Text(
        message,
        style: Theme.of(
          context,
        ).textTheme.bodyMedium?.copyWith(color: colors.danger),
      ),
    );
  }
}
