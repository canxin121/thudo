import 'package:flutter/material.dart';
import 'package:forui/forui.dart';

import '../../core/core.dart';

enum NetworkLoginEntryResult { handled, campusLoginRequired }

class LoginPage extends StatefulWidget {
  const LoginPage({
    super.key,
    required this.onSubmit,
    this.onInferAcademicStage,
    this.initialUsername,
    this.errorMessage,
    this.isSubmitting = false,
    this.isConnecting = false,
    this.isServiceReady = true,
    this.onRetry,
    this.onOpenNetworkLogin,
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
  final String? errorMessage;
  final bool isSubmitting;
  final bool isConnecting;
  final bool isServiceReady;
  final VoidCallback? onRetry;
  final Future<NetworkLoginEntryResult> Function()? onOpenNetworkLogin;

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  late final TextEditingController _usernameController;
  late final TextEditingController _passwordController;
  final _formKey = GlobalKey<FormState>();
  final _usernameFocus = FocusNode();
  final _passwordFocus = FocusNode();
  bool _openingNetworkLogin = false;
  bool _networkNeedsCampusLogin = false;
  bool _obscurePassword = true;
  bool _trustDevice = false;
  bool? _inferredGraduate;
  bool? _selectedGraduate;
  bool _stageManuallySelected = false;
  bool _stageInferencePending = false;
  String? _stageInferenceMessage;
  int _inferenceGeneration = 0;

  bool get _busy => widget.isSubmitting || _openingNetworkLogin;

  @override
  void initState() {
    super.initState();
    _usernameController = TextEditingController(
      text: widget.initialUsername ?? '',
    );
    _passwordController = TextEditingController();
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
  }

  @override
  void dispose() {
    _usernameController.dispose();
    _passwordController.dispose();
    _usernameFocus.dispose();
    _passwordFocus.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy || widget.isConnecting || !widget.isServiceReady) {
      return;
    }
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
      true,
    );
  }

  Future<void> _openNetworkLogin() async {
    final open = widget.onOpenNetworkLogin;
    if (open == null ||
        _busy ||
        widget.isConnecting ||
        !widget.isServiceReady) {
      return;
    }
    setState(() => _openingNetworkLogin = true);
    try {
      final result = await open();
      if (!mounted) return;
      setState(() {
        _networkNeedsCampusLogin =
            result == NetworkLoginEntryResult.campusLoginRequired;
      });
    } finally {
      if (mounted) setState(() => _openingNetworkLogin = false);
    }
    if (mounted && _networkNeedsCampusLogin) {
      (_usernameController.text.trim().isEmpty
              ? _usernameFocus
              : _passwordFocus)
          .requestFocus();
    }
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
    final colors = ThudoThemeExtension.of(context);

    return Scaffold(
      backgroundColor: colors.canvas,
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final compact = constraints.maxWidth < 600;
            return SingleChildScrollView(
              padding: EdgeInsets.symmetric(
                horizontal: compact ? ThudoSpacing.lg : ThudoSpacing.xxxl,
                vertical: compact ? ThudoSpacing.lg : ThudoSpacing.xxl,
              ),
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  minHeight: constraints.maxHeight > 0
                      ? constraints.maxHeight -
                            (compact ? ThudoSpacing.lg : ThudoSpacing.xxl) * 2
                      : 0,
                ),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 460),
                    child: ThudoSurface(
                      padding: EdgeInsets.symmetric(
                        horizontal: compact
                            ? ThudoSpacing.lg
                            : ThudoSpacing.xxl,
                        vertical: compact ? ThudoSpacing.xl : ThudoSpacing.xxl,
                      ),
                      child: Form(
                        key: _formKey,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                ClipRRect(
                                  borderRadius: BorderRadius.circular(9),
                                  child: Image.asset(
                                    AppBrand.iconAsset,
                                    width: 32,
                                    height: 32,
                                    fit: BoxFit.cover,
                                    filterQuality: FilterQuality.medium,
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Text(
                                  AppBrand.name,
                                  style: theme.textTheme.headlineSmall,
                                ),
                              ],
                            ),
                            const SizedBox(height: ThudoSpacing.xxl),
                            Text(
                              '登录校园服务',
                              style: theme.textTheme.headlineMedium,
                            ),
                            const SizedBox(height: ThudoSpacing.xs),
                            Text(
                              '使用统一身份认证账号继续',
                              style: theme.textTheme.bodyMedium?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                            ),
                            if (widget.isConnecting) ...[
                              const SizedBox(height: ThudoSpacing.md),
                              Row(
                                children: [
                                  const SizedBox.square(
                                    dimension: 14,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                    ),
                                  ),
                                  const SizedBox(width: ThudoSpacing.sm),
                                  Expanded(
                                    child: Text(
                                      '正在连接校园服务…',
                                      style: theme.textTheme.bodySmall,
                                    ),
                                  ),
                                ],
                              ),
                            ],
                            if (_networkNeedsCampusLogin) ...[
                              const SizedBox(height: ThudoSpacing.md),
                              Text(
                                '请先登录校园账号，再继续网络自助登录。',
                                style: theme.textTheme.bodyMedium?.copyWith(
                                  color: theme.colorScheme.primary,
                                ),
                              ),
                            ],
                            if (widget.errorMessage != null) ...[
                              const SizedBox(height: ThudoSpacing.lg),
                              _AuthMessage(message: widget.errorMessage!),
                            ],
                            const SizedBox(height: ThudoSpacing.xl),
                            TextFormField(
                              controller: _usernameController,
                              focusNode: _usernameFocus,
                              enabled: !_busy,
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
                            const SizedBox(height: ThudoSpacing.md),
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
                                onChanged: _busy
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
                              const SizedBox(height: ThudoSpacing.md),
                            ],
                            TextFormField(
                              controller: _passwordController,
                              focusNode: _passwordFocus,
                              enabled: !_busy,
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
                                  onPressed: _busy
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
                            const SizedBox(height: ThudoSpacing.xl),
                            CheckboxListTile(
                              value: _trustDevice,
                              onChanged: _busy
                                  ? null
                                  : (value) => setState(
                                      () => _trustDevice = value ?? false,
                                    ),
                              contentPadding: EdgeInsets.zero,
                              controlAffinity: ListTileControlAffinity.leading,
                              title: const Text('信任此设备'),
                            ),
                            const SizedBox(height: ThudoSpacing.sm),
                            SizedBox(
                              width: double.infinity,
                              child: FButton(
                                key: const ValueKey('login-campus-submit'),
                                onPress:
                                    _busy ||
                                        widget.isConnecting ||
                                        !widget.isServiceReady
                                    ? null
                                    : _submit,
                                size: .lg,
                                child: widget.isSubmitting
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
                                    : const Text('登录校园账号'),
                              ),
                            ),
                            if (widget.onOpenNetworkLogin != null) ...[
                              const SizedBox(height: ThudoSpacing.sm),
                              SizedBox(
                                width: double.infinity,
                                child: FButton(
                                  key: const ValueKey('login-network-entry'),
                                  variant: .outline,
                                  size: .lg,
                                  onPress:
                                      _busy ||
                                          widget.isConnecting ||
                                          !widget.isServiceReady
                                      ? null
                                      : _openNetworkLogin,
                                  child: _openingNetworkLogin
                                      ? const SizedBox.square(
                                          dimension: 20,
                                          child: CircularProgressIndicator(
                                            strokeWidth: 2,
                                          ),
                                        )
                                      : const Text('登录网络自助'),
                                ),
                              ),
                            ],
                            if (widget.onRetry != null) ...[
                              const SizedBox(height: ThudoSpacing.sm),
                              Center(
                                child: TextButton(
                                  onPressed: _busy ? null : widget.onRetry,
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
    final colors = ThudoThemeExtension.of(context);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(
        horizontal: ThudoSpacing.md,
        vertical: ThudoSpacing.sm,
      ),
      decoration: BoxDecoration(
        color: colors.danger.withValues(alpha: 0.08),
        borderRadius: ThudoRadius.medium,
        border: Border.all(color: colors.danger.withValues(alpha: 0.2)),
      ),
      child: Text(
        message,
        style: theme.textTheme.bodyMedium?.copyWith(color: colors.danger),
      ),
    );
  }
}
