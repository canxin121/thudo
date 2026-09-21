import 'package:flutter/material.dart';
import 'package:forui/forui.dart';

import '../../core/core.dart';

class LoginPage extends StatefulWidget {
  const LoginPage({
    super.key,
    required this.onSubmit,
    this.onInferAcademicStage,
    this.initialUsername,
    this.initialRememberCredentials = true,
    this.errorMessage,
    this.isSubmitting = false,
    this.onRetry,
  });

  final Future<void> Function(
    String username,
    String password,
    bool graduate,
    bool stageSelectionExplicit,
    bool trustDevice,
    bool rememberCredentials,
  )
  onSubmit;
  final Future<bool?> Function(String username)? onInferAcademicStage;
  final String? initialUsername;
  final bool initialRememberCredentials;
  final String? errorMessage;
  final bool isSubmitting;
  final VoidCallback? onRetry;

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  late final TextEditingController _usernameController;
  late final TextEditingController _passwordController;
  final _formKey = GlobalKey<FormState>();
  bool _obscurePassword = true;
  bool _trustDevice = false;
  bool _rememberCredentials = true;
  bool? _inferredGraduate;
  bool? _selectedGraduate;
  bool _stageManuallySelected = false;
  bool _stageInferencePending = false;
  String? _stageInferenceMessage;
  int _inferenceGeneration = 0;

  @override
  void initState() {
    super.initState();
    _usernameController = TextEditingController(
      text: widget.initialUsername ?? '',
    );
    _passwordController = TextEditingController();
    _rememberCredentials = widget.initialRememberCredentials;
    if (_usernameController.text.trim().isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          _refreshAcademicStage(_usernameController.text);
        }
      });
    }
  }

  @override
  void didUpdateWidget(covariant LoginPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    final oldUsername = oldWidget.initialUsername?.trim() ?? '';
    final newUsername = widget.initialUsername?.trim() ?? '';
    if (oldUsername != newUsername &&
        newUsername != _usernameController.text.trim()) {
      _usernameController.value = TextEditingValue(
        text: newUsername,
        selection: TextSelection.collapsed(offset: newUsername.length),
      );
      _refreshAcademicStage(newUsername);
    }
    if (oldWidget.initialRememberCredentials !=
        widget.initialRememberCredentials) {
      _rememberCredentials = widget.initialRememberCredentials;
    }
  }

  @override
  void dispose() {
    _usernameController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!(_formKey.currentState?.validate() ?? false)) {
      return;
    }
    final graduate = _selectedGraduate;
    if (graduate == null) {
      return;
    }
    await widget.onSubmit(
      _usernameController.text.trim(),
      _passwordController.text,
      graduate,
      _stageManuallySelected,
      _trustDevice,
      _rememberCredentials,
    );
  }

  void _onUsernameChanged(String value) {
    _refreshAcademicStage(value);
  }

  Future<void> _refreshAcademicStage(String rawUsername) async {
    final username = rawUsername.trim();
    final generation = ++_inferenceGeneration;
    if (!mounted) return;
    setState(() {
      _inferredGraduate = null;
      _selectedGraduate = null;
      _stageManuallySelected = false;
      _stageInferencePending = username.isNotEmpty;
      _stageInferenceMessage = username.isEmpty ? null : '正在根据学号判断学段…';
    });
    if (username.isEmpty) return;

    bool? inferred;
    try {
      inferred = await widget.onInferAcademicStage?.call(username);
    } on Object {
      // The inference is advisory and contains no network/authentication
      // side effects. If the pure Rust bridge is unavailable, require an
      // explicit user choice instead of guessing a default in Flutter.
      inferred = null;
    }
    if (!mounted ||
        generation != _inferenceGeneration ||
        _usernameController.text.trim() != username ||
        _stageManuallySelected) {
      return;
    }
    setState(() {
      _inferredGraduate = inferred;
      _selectedGraduate = inferred;
      _stageInferencePending = false;
      _stageInferenceMessage = inferred == null
          ? '无法根据该用户名自动判断，请手动选择'
          : '自动推断：${inferred ? '研究生' : '本科生'}，可根据需要手动修改';
    });
  }

  void _onAcademicStageChanged(bool? value) {
    if (value == null) return;
    setState(() {
      _selectedGraduate = value;
      _stageManuallySelected = true;
      _stageInferencePending = false;
      _stageInferenceMessage = _inferredGraduate == null
          ? '已手动选择：${value ? '研究生' : '本科生'}'
          : '自动推断：${_inferredGraduate! ? '研究生' : '本科生'}；当前选择：${value ? '研究生' : '本科生'}';
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = ThyouThemeExtension.of(context);

    return Scaffold(
      backgroundColor: colors.canvas,
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final compact = constraints.maxWidth < 600;
            return SingleChildScrollView(
              padding: EdgeInsets.symmetric(
                horizontal: compact ? ThyouSpacing.lg : ThyouSpacing.xxxl,
                vertical: compact ? ThyouSpacing.lg : ThyouSpacing.xxl,
              ),
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  minHeight: constraints.maxHeight > 0
                      ? constraints.maxHeight -
                            (compact ? ThyouSpacing.lg : ThyouSpacing.xxl) * 2
                      : 0,
                ),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 460),
                    child: ThyouSurface(
                      padding: EdgeInsets.symmetric(
                        horizontal: compact
                            ? ThyouSpacing.lg
                            : ThyouSpacing.xxl,
                        vertical: compact ? ThyouSpacing.xl : ThyouSpacing.xxl,
                      ),
                      child: Form(
                        key: _formKey,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Text(
                                  'THYou',
                                  style: theme.textTheme.headlineSmall,
                                ),
                              ],
                            ),
                            const SizedBox(height: ThyouSpacing.xxl),
                            Text(
                              '登录校园服务',
                              style: theme.textTheme.headlineMedium,
                            ),
                            const SizedBox(height: ThyouSpacing.xs),
                            Text(
                              '使用统一身份认证账号继续',
                              style: theme.textTheme.bodyMedium?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                            ),
                            if (widget.errorMessage != null) ...[
                              const SizedBox(height: ThyouSpacing.lg),
                              _AuthMessage(message: widget.errorMessage!),
                            ],
                            const SizedBox(height: ThyouSpacing.xl),
                            TextFormField(
                              controller: _usernameController,
                              enabled: !widget.isSubmitting,
                              keyboardType: TextInputType.text,
                              textInputAction: TextInputAction.next,
                              autofillHints: const [AutofillHints.username],
                              decoration: const InputDecoration(
                                labelText: '用户名',
                                hintText: '学号或统一身份认证用户名',
                                prefixIcon: Icon(Icons.person_outline),
                              ),
                              onChanged: _onUsernameChanged,
                              validator: (value) =>
                                  value == null || value.trim().isEmpty
                                  ? '请输入用户名'
                                  : null,
                            ),
                            const SizedBox(height: ThyouSpacing.md),
                            if (_usernameController.text.trim().isNotEmpty) ...[
                              DropdownButtonFormField<bool>(
                                initialValue: _selectedGraduate,
                                isExpanded: true,
                                items: const [
                                  DropdownMenuItem<bool>(
                                    value: false,
                                    child: Text('本科生'),
                                  ),
                                  DropdownMenuItem<bool>(
                                    value: true,
                                    child: Text('研究生'),
                                  ),
                                ],
                                onChanged: widget.isSubmitting
                                    ? null
                                    : _onAcademicStageChanged,
                                decoration: InputDecoration(
                                  labelText: '学段',
                                  hintText: _stageInferencePending
                                      ? '正在判断…'
                                      : '请选择本科生或研究生',
                                  prefixIcon: const Icon(Icons.school_outlined),
                                  helperText:
                                      _stageInferenceMessage ??
                                      '输入学号后自动推断，也可以手动修改',
                                ),
                                validator: (value) =>
                                    value == null ? '请选择学段' : null,
                              ),
                              const SizedBox(height: ThyouSpacing.md),
                            ],
                            TextFormField(
                              controller: _passwordController,
                              enabled: !widget.isSubmitting,
                              obscureText: _obscurePassword,
                              textInputAction: TextInputAction.done,
                              autofillHints: const [AutofillHints.password],
                              onFieldSubmitted: (_) => _submit(),
                              decoration: InputDecoration(
                                labelText: '密码',
                                hintText: '输入统一身份认证密码',
                                prefixIcon: const Icon(Icons.lock_outline),
                                suffixIcon: IconButton(
                                  tooltip: _obscurePassword ? '显示密码' : '隐藏密码',
                                  onPressed: widget.isSubmitting
                                      ? null
                                      : () => setState(
                                          () => _obscurePassword =
                                              !_obscurePassword,
                                        ),
                                  icon: Icon(
                                    _obscurePassword
                                        ? Icons.visibility_outlined
                                        : Icons.visibility_off_outlined,
                                  ),
                                ),
                              ),
                              validator: (value) =>
                                  value == null || value.isEmpty
                                  ? '请输入密码'
                                  : null,
                            ),
                            const SizedBox(height: ThyouSpacing.xl),
                            CheckboxListTile(
                              value: _trustDevice,
                              onChanged: widget.isSubmitting
                                  ? null
                                  : (value) => setState(
                                      () => _trustDevice = value ?? false,
                                    ),
                              contentPadding: EdgeInsets.zero,
                              controlAffinity: ListTileControlAffinity.leading,
                              title: const Text('信任此设备'),
                            ),
                            CheckboxListTile(
                              value: _rememberCredentials,
                              onChanged: widget.isSubmitting
                                  ? null
                                  : (value) => setState(
                                      () =>
                                          _rememberCredentials = value ?? false,
                                    ),
                              contentPadding: EdgeInsets.zero,
                              controlAffinity: ListTileControlAffinity.leading,
                              title: const Text('允许自动续接（THYou 私有凭证库）'),
                              subtitle: const Text(
                                '默认保存到 THYou 私有应用数据目录，仅由 Rust 使用；取消勾选即可清除。',
                              ),
                            ),
                            const SizedBox(height: ThyouSpacing.sm),
                            SizedBox(
                              width: double.infinity,
                              child: FButton(
                                onPress: widget.isSubmitting ? null : _submit,
                                size: .lg,
                                child: widget.isSubmitting
                                    ? const SizedBox(
                                        width: 20,
                                        height: 20,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2,
                                          color: Colors.white,
                                        ),
                                      )
                                    : const Text('登录'),
                              ),
                            ),
                            if (widget.onRetry != null) ...[
                              const SizedBox(height: ThyouSpacing.sm),
                              Center(
                                child: TextButton(
                                  onPressed: widget.isSubmitting
                                      ? null
                                      : widget.onRetry,
                                  child: const Text('重试连接'),
                                ),
                              ),
                            ],
                          ],
                        ),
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

class _AuthMessage extends StatelessWidget {
  const _AuthMessage({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = ThyouThemeExtension.of(context);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(
        horizontal: ThyouSpacing.md,
        vertical: ThyouSpacing.sm,
      ),
      decoration: BoxDecoration(
        color: colors.danger.withValues(alpha: 0.08),
        borderRadius: ThyouRadius.medium,
        border: Border.all(color: colors.danger.withValues(alpha: 0.2)),
      ),
      child: Text(
        message,
        style: theme.textTheme.bodyMedium?.copyWith(color: colors.danger),
      ),
    );
  }
}
