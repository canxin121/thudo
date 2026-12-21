import 'dart:async';

import 'package:material_ui/material_ui.dart';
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
  static const int _sendCooldownDurationSeconds = 60;

  late String? _selectedMethod;
  late final TextEditingController _codeController;
  String? _inputError;
  String? _sendSuccessMessage;
  bool _sending = false;
  bool _submitting = false;
  Timer? _cooldownTimer;
  int _cooldownSeconds = 0;

  bool get _busy => _sending || _submitting || widget.state.isBusy;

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
      _sendSuccessMessage = null;
      _stopCooldown();
    } else if (widget.state.error != null &&
        widget.state.error != oldWidget.state.error) {
      _sendSuccessMessage = null;
    }
  }

  @override
  void dispose() {
    _stopCooldown();
    _codeController.dispose();
    super.dispose();
  }

  String get _method => _selectedMethod ?? '';
  bool get _isTotp => _method.toLowerCase() == 'totp';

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
      _submitting = true;
    });
    try {
      await widget.onComplete(_method, code);
      if (mounted && widget.state.error == null) {
        _codeController.clear();
      }
    } on Object catch (error) {
      if (mounted) {
        setState(() => _inputError = runtimeErrorMessage(error));
      }
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  Future<void> _sendCode() async {
    if (_busy || _method.isEmpty || _isTotp || _cooldownSeconds > 0) {
      return;
    }
    setState(() {
      _inputError = null;
      _sendSuccessMessage = null;
      _sending = true;
      _codeController.clear();
    });
    try {
      await widget.onSendCode(_method);
      if (!mounted) return;
      if (widget.state.error == null) {
        final maskedPhone = widget.state.maskedPhone?.trim();
        final showPhone =
            maskedPhone != null &&
            maskedPhone.isNotEmpty &&
            (_method == 'sms' || _method == 'mobile');
        final target = showPhone ? '（$maskedPhone）' : '';
        setState(() {
          _sendSuccessMessage = '验证码已通过${_methodLabel(_method)}$target发送，请查收并输入';
        });
        _startCooldown();
      }
    } on Object catch (error) {
      if (mounted) {
        setState(() => _inputError = runtimeErrorMessage(error));
      }
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = ThudoThemeExtension.of(context);
    final methods = widget.state.secondFactorMethods;

    return ThudoPageScaffold(
      title: const Text('二次验证'),
      showBackButton: false,
      child: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final compact = constraints.maxWidth < 600;
            final outerHorizontal = compact
                ? ThudoSpacing.md
                : ThudoSpacing.xxxl;
            final outerVertical = compact
                ? ThudoSpacing.md
                : ThudoSpacing.xxl;
            return SingleChildScrollView(
              padding: EdgeInsets.symmetric(
                horizontal: outerHorizontal,
                vertical: outerVertical,
              ),
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  minHeight: constraints.maxHeight > 0
                      ? (constraints.maxHeight - outerVertical * 2)
                            .clamp(0.0, double.infinity)
                      : 0,
                ),
                child: Center(
                  child: ConstrainedBox(
                    constraints: BoxConstraints(maxWidth: compact ? 440 : 456),
                    child: ThudoSurface(
                      borderRadius: BorderRadius.circular(compact ? 18 : 22),
                      padding: EdgeInsets.symmetric(
                        horizontal: compact ? 20 : ThudoSpacing.xl,
                        vertical: compact ? ThudoSpacing.lg : ThudoSpacing.xl,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Container(
                            width: 40,
                            height: 40,
                            decoration: BoxDecoration(
                              color: theme.colorScheme.primary.withValues(
                                alpha: 0.1,
                              ),
                              borderRadius: ThudoRadius.medium,
                            ),
                            child: Icon(
                              Icons.verified_user_outlined,
                              size: 20,
                              color: theme.colorScheme.primary,
                            ),
                          ),
                          const SizedBox(height: ThudoSpacing.md),
                          Text(
                            '完成二次验证',
                            style:
                                (compact
                                        ? theme.textTheme.headlineSmall
                                        : theme.textTheme.headlineMedium)
                                    ?.copyWith(
                                      fontWeight: FontWeight.w700,
                                      letterSpacing: -0.3,
                                    ),
                          ),
                          const SizedBox(height: 6),
                          Builder(
                            builder: (context) {
                              final isServiceScope =
                                  widget.state.verificationScope ==
                                  CampusVerificationScope.service;
                              final serviceId =
                                  widget.state.verificationServiceId;
                              final serviceLabel =
                                  isServiceScope &&
                                      serviceId != null &&
                                      serviceId.trim().isNotEmpty
                                  ? _serviceDisplayName(serviceId)
                                  : null;
                              final subtitle = serviceLabel != null
                                  ? (widget.state.username == null
                                        ? '访问「$serviceLabel」需要额外验证'
                                        : '${widget.state.username} 访问「$serviceLabel」需要额外验证')
                                  : (widget.state.username == null
                                        ? '请选择验证方式继续'
                                        : '${widget.state.username} 需要额外验证');
                              return Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    subtitle,
                                    style: theme.textTheme.bodyMedium?.copyWith(
                                      color: theme.colorScheme.onSurfaceVariant,
                                      height: 1.4,
                                    ),
                                  ),
                                  if (serviceLabel != null) ...[
                                    const SizedBox(height: ThudoSpacing.sm),
                                    Container(
                                      key: const ValueKey(
                                        'second-factor-service-badge',
                                      ),
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 10,
                                        vertical: 5,
                                      ),
                                      decoration: BoxDecoration(
                                        color: theme.colorScheme.primary
                                            .withValues(alpha: 0.08),
                                        borderRadius: ThudoRadius.small,
                                        border: Border.all(
                                          color: theme.colorScheme.primary
                                              .withValues(alpha: 0.25),
                                        ),
                                      ),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Icon(
                                            Icons.apps_rounded,
                                            size: 14,
                                            color: theme.colorScheme.primary,
                                          ),
                                          const SizedBox(width: 6),
                                          Text(
                                            '触发服务：$serviceLabel',
                                            style: theme.textTheme.bodySmall
                                                ?.copyWith(
                                                  color:
                                                      theme.colorScheme.primary,
                                                  fontWeight: FontWeight.w600,
                                                ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ],
                              );
                            },
                          ),
                          if (widget.state.maskedPhone != null) ...[
                            const SizedBox(height: ThudoSpacing.sm),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 5,
                              ),
                              decoration: BoxDecoration(
                                color: tokens.surfaceSunken,
                                borderRadius: ThudoRadius.small,
                                border: Border.all(
                                  color: theme.colorScheme.outlineVariant
                                      .withValues(alpha: 0.65),
                                ),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.phone_android_rounded,
                                    size: 14,
                                    color: theme.colorScheme.onSurfaceVariant,
                                  ),
                                  const SizedBox(width: 6),
                                  Text(
                                    '绑定手机：${widget.state.maskedPhone}',
                                    style: theme.textTheme.bodySmall?.copyWith(
                                      color: theme.colorScheme.onSurfaceVariant,
                                      fontWeight: FontWeight.w500,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                          ThudoAnimatedReveal(
                            visible: widget.state.error != null,
                            child: Padding(
                              padding: const EdgeInsets.only(
                                top: ThudoSpacing.md,
                              ),
                              child: widget.state.error != null
                                  ? _SecondFactorMessage(
                                      message: widget.state.error!,
                                    )
                                  : const SizedBox.shrink(),
                            ),
                          ),
                          ThudoAnimatedReveal(
                            visible: _inputError != null,
                            child: Padding(
                              padding: const EdgeInsets.only(
                                top: ThudoSpacing.md,
                              ),
                              child: _inputError != null
                                  ? _SecondFactorMessage(message: _inputError!)
                                  : const SizedBox.shrink(),
                            ),
                          ),
                          ThudoAnimatedReveal(
                            visible:
                                _sendSuccessMessage != null &&
                                widget.state.error == null &&
                                _inputError == null,
                            child: Padding(
                              padding: const EdgeInsets.only(
                                top: ThudoSpacing.md,
                              ),
                              child: _sendSuccessMessage != null
                                  ? ThudoAlertBanner(
                                      key: const ValueKey(
                                        'second-factor-send-success',
                                      ),
                                      title: Text(_sendSuccessMessage!),
                                    )
                                  : const SizedBox.shrink(),
                            ),
                          ),
                          const SizedBox(height: ThudoSpacing.lg),
                    if (methods.isEmpty)
                      Text('当前没有可用的验证方式', style: theme.textTheme.bodyMedium)
                    else ...[
                      ThudoSelect<String>(
                        value: _selectedMethod,
                        label: '验证方式',
                        options: [
                          for (final method in methods)
                            ThudoSelectOption<String>(
                              value: method,
                              label: _methodLabel(method),
                            ),
                        ],
                        enabled: !_busy,
                        onChanged: _busy
                            ? null
                            : (value) {
                                _stopCooldown();
                                setState(() {
                                  _selectedMethod = value;
                                  _codeController.clear();
                                  _inputError = null;
                                  _sendSuccessMessage = null;
                                });
                              },
                      ),
                      const SizedBox(height: ThudoSpacing.md),
                      ThudoAnimatedReveal(
                        visible: !_isTotp,
                        child: Padding(
                          padding: const EdgeInsets.only(
                            bottom: ThudoSpacing.md,
                          ),
                          child: Align(
                            alignment: Alignment.centerLeft,
                            child: ThudoButton(
                              key: const ValueKey('second-factor-send-button'),
                              variant: FButtonVariant.outline,
                              size: FButtonSizeVariant.sm,
                              mainAxisSize: MainAxisSize.min,
                              loading: _sending,
                              loadingLabel: '正在发送',
                              onPress:
                                  _busy ||
                                      _method.isEmpty ||
                                      _cooldownSeconds > 0
                                  ? null
                                  : _sendCode,
                              child: Text(
                                _cooldownSeconds > 0
                                    ? '重新发送 (${_cooldownSeconds}s)'
                                    : '发送验证码',
                              ),
                            ),
                          ),
                        ),
                      ),
                      ThudoTextField(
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
                        label: const Text('验证码'),
                        hint: _isTotp
                            ? '输入验证器 App 中的动态码'
                            : '输入当前验证方式的验证码',
                        prefixIcon: const Icon(Icons.password_outlined),
                      ),
                      const SizedBox(height: ThudoSpacing.lg),
                      SizedBox(
                        width: double.infinity,
                        child: ThudoButton(
                          onPress: _busy || _method.isEmpty ? null : _complete,
                          size: FButtonSizeVariant.lg,
                          mainAxisSize: MainAxisSize.max,
                          loading:
                              _submitting ||
                              (widget.state.isBusy && !_sending),
                          loadingLabel: '正在验证',
                          child: const Text('完成验证'),
                        ),
                      ),
                    ],
                    const SizedBox(height: ThudoSpacing.md),
                    Wrap(
                      crossAxisAlignment: WrapCrossAlignment.center,
                      alignment: WrapAlignment.center,
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        if (methods.isEmpty && widget.onRetry != null)
                          FButton(
                            variant: FButtonVariant.outline,
                            size: FButtonSizeVariant.sm,
                            mainAxisSize: MainAxisSize.min,
                            onPress: _busy ? null : widget.onRetry,
                            child: const Text('重新读取认证状态'),
                          ),
                        FButton(
                          variant: FButtonVariant.ghost,
                          size: FButtonSizeVariant.sm,
                          mainAxisSize: MainAxisSize.min,
                          onPress: _busy ? null : widget.onLogout,
                          child: Text(
                            widget.state.verificationScope ==
                                    CampusVerificationScope.service
                                ? '取消验证'
                                : '返回登录',
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
          },
        ),
      ),
    );
  }
}

String _serviceDisplayName(String serviceId) {
  return switch (serviceId.trim().toLowerCase()) {
    'electricity' => '宿舍电费',
    'campus_card' => '校园卡',
    'learn' => '网络学堂',
    'registrar' || 'grades' => '教务系统',
    'info' || 'info_portal' || 'news' => '信息门户',
    'library' => '图书馆',
    'classroom' || 'classrooms' => '教室查询',
    'service_hall' || 'thos' => '网上服务大厅',
    'mail' => '清华邮箱',
    'cloud' || 'extra_cloud' => '清华云盘',
    'sports' => '体育场馆',
    'water' => '订水服务',
    'dorm' => '宿舍服务',
    'invoice' => '电子票据',
    'bank' || 'bank_payment' => '财务缴费',
    'program' => '培养方案',
    'physical_exam' => '体测成绩',
    'assessment' => '教学评估',
    'course_selection' => '选课系统',
    'teaching_study_room' => '研讨室预约',
    'library_room' => '研讨间预约',
    'webview' => '校园网页',
    _ => serviceId.trim(),
  };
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
    return ThudoAlertBanner(
      title: Text(message),
      destructive: true,
    );
  }
}
