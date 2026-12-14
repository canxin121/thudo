import 'package:material_ui/material_ui.dart';
import 'package:forui/forui.dart';

import '../../core/core.dart';
import '../../data/app_data_reset.dart';
import 'reset_local_data_dialog.dart';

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
    this.onResetLocalData,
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
  final Future<AppDataResetReport> Function()? onResetLocalData;

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  late final TextEditingController _usernameController;
  late final TextEditingController _passwordController;
  final _formKey = GlobalKey<FormState>();
  bool _openingNetworkLogin = false;
  bool _resettingLocalData = false;
  bool _networkNeedsCampusLogin = false;
  bool _trustDevice = false;
  bool _obscurePassword = true;
  bool? _inferredGraduate;
  bool? _selectedGraduate;
  bool _stageManuallySelected = false;
  bool _stageInferencePending = false;
  String? _stageInferenceMessage;
  String? _validationError;
  String? _resetNotice;
  bool _resetNoticeIsError = false;
  int _inferenceGeneration = 0;

  bool get _busy =>
      widget.isSubmitting || _openingNetworkLogin || _resettingLocalData;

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
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy || widget.isConnecting || !widget.isServiceReady) {
      return;
    }
    final formValid = _formKey.currentState?.validate() ?? false;
    final username = _usernameController.text.trim();
    final password = _passwordController.text;
    if (!formValid || username.isEmpty || password.isEmpty) {
      final message = username.isEmpty && password.isEmpty
          ? '请输入用户名和密码'
          : username.isEmpty
          ? '请输入用户名'
          : password.isEmpty
          ? '请输入密码'
          : '请检查表单输入后重试';
      setState(() => _validationError = message);
      return;
    }
    final graduate = _selectedGraduate;
    if (graduate == null) {
      setState(() {
        _validationError = _stageInferencePending
            ? '正在根据学号判断学段，请稍候或手动选择本科生 / 研究生'
            : '请先选择学段（本科生或研究生）再登录';
      });
      return;
    }
    if (_validationError != null) {
      setState(() => _validationError = null);
    }
    await widget.onSubmit(
      username,
      password,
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
  }

  Future<void> _resetLocalData() async {
    final reset = widget.onResetLocalData;
    if (reset == null || _busy) {
      return;
    }
    final confirmed = await confirmResetLocalAppDataDialog(context);
    if (!confirmed || !mounted) return;
    setState(() {
      _resettingLocalData = true;
      _validationError = null;
      _resetNotice = null;
      _resetNoticeIsError = false;
    });
    try {
      final report = await reset();
      if (!mounted) return;
      _passwordController.clear();
      if (report.isComplete) {
        _usernameController.clear();
        _inferenceGeneration++;
        _inferredGraduate = null;
        _selectedGraduate = null;
        _stageManuallySelected = false;
        _stageInferencePending = false;
        _stageInferenceMessage = null;
      }
      setState(() {
        _resetNotice = report.summaryMessage;
        _resetNoticeIsError = !report.isComplete;
      });
      showThudoToast(
        context,
        report.summaryMessage,
        isError: !report.isComplete,
      );
    } on Object {
      if (!mounted) return;
      const message = '清除本地数据失败，请检查应用数据目录权限后重试';
      setState(() {
        _resetNotice = message;
        _resetNoticeIsError = true;
      });
      showThudoToast(context, message, isError: true);
    } finally {
      if (mounted) setState(() => _resettingLocalData = false);
    }
  }

  void _onUsernameChanged(String value) {
    if (_validationError != null) {
      setState(() => _validationError = null);
    }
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
      _validationError = null;
      _stageInferenceMessage = _inferredGraduate == null
          ? '已手动选择：${value ? '研究生' : '本科生'}'
          : '自动推断：${_inferredGraduate! ? '研究生' : '本科生'}；当前选择：${value ? '研究生' : '本科生'}';
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return thudoEnsureForuiTheme(
      context,
      FScaffold(
        childPad: false,
        child: Material(
          type: MaterialType.transparency,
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
            final tokens = ThudoThemeExtension.of(context);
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
                      child: Form(
                        key: _formKey,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Container(
                                  padding: const EdgeInsets.all(2),
                                  decoration: BoxDecoration(
                                    color: tokens.surfaceSunken,
                                    borderRadius: BorderRadius.circular(11),
                                    border: Border.all(
                                      color: theme.colorScheme.outlineVariant
                                          .withValues(alpha: 0.6),
                                    ),
                                  ),
                                  child: ClipRRect(
                                    borderRadius: BorderRadius.circular(9),
                                    child: Image.asset(
                                      AppBrand.iconAsset,
                                      width: 32,
                                      height: 32,
                                      fit: BoxFit.cover,
                                      filterQuality: FilterQuality.medium,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Text(
                                  AppBrand.name,
                                  style: theme.textTheme.titleLarge?.copyWith(
                                    fontWeight: FontWeight.w700,
                                    letterSpacing: -0.2,
                                  ),
                                ),
                              ],
                            ),
                            SizedBox(
                              height: compact
                                  ? ThudoSpacing.lg
                                  : ThudoSpacing.xl,
                            ),
                            Text(
                              '登录校园服务',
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
                            Text(
                              '使用统一身份认证账号继续',
                              style: theme.textTheme.bodyMedium?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant,
                                height: 1.4,
                              ),
                            ),
                            ThudoAnimatedReveal(
                              visible: widget.isConnecting,
                              child: Padding(
                                padding: const EdgeInsets.only(
                                  top: ThudoSpacing.md,
                                ),
                                child: Container(
                                  width: double.infinity,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: ThudoSpacing.sm,
                                    vertical: ThudoSpacing.xs,
                                  ),
                                  decoration: BoxDecoration(
                                    color: tokens.surfaceSunken,
                                    borderRadius: ThudoRadius.medium,
                                    border: Border.all(
                                      color: theme.colorScheme.outlineVariant
                                          .withValues(alpha: 0.6),
                                    ),
                                  ),
                                  child: Row(
                                    children: [
                                      const ThudoActivityIndicator(
                                        size: 14,
                                        label: '正在连接校园服务',
                                      ),
                                      const SizedBox(width: ThudoSpacing.xs),
                                      Expanded(
                                        child: Text(
                                          '正在连接校园服务…',
                                          style: theme.textTheme.bodySmall
                                              ?.copyWith(
                                                color: theme
                                                    .colorScheme
                                                    .onSurfaceVariant,
                                              ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                            ThudoAnimatedReveal(
                              visible: _networkNeedsCampusLogin,
                              child: Padding(
                                padding: const EdgeInsets.only(
                                  top: ThudoSpacing.md,
                                ),
                                child: Container(
                                  width: double.infinity,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: ThudoSpacing.sm,
                                    vertical: ThudoSpacing.xs,
                                  ),
                                  decoration: BoxDecoration(
                                    color: theme.colorScheme.primary.withValues(
                                      alpha: 0.08,
                                    ),
                                    borderRadius: ThudoRadius.medium,
                                    border: Border.all(
                                      color: theme.colorScheme.primary
                                          .withValues(alpha: 0.22),
                                    ),
                                  ),
                                  child: Text(
                                    '请先登录校园账号，再继续网络自助登录。',
                                    style: theme.textTheme.bodySmall?.copyWith(
                                      color: theme.colorScheme.primary,
                                      fontWeight: FontWeight.w500,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            ThudoAnimatedReveal(
                              visible: widget.errorMessage != null,
                              child: Padding(
                                padding: const EdgeInsets.only(
                                  top: ThudoSpacing.md,
                                ),
                                child: widget.errorMessage != null
                                    ? _AuthMessage(
                                        message: widget.errorMessage!,
                                      )
                                    : const SizedBox.shrink(),
                              ),
                            ),
                            ThudoAnimatedReveal(
                              visible: _resetNotice != null,
                              child: Padding(
                                padding: const EdgeInsets.only(
                                  top: ThudoSpacing.md,
                                ),
                                child: _resetNotice != null
                                    ? _AuthMessage(
                                        key: const ValueKey(
                                          'login-reset-notice',
                                        ),
                                        message: _resetNotice!,
                                        isError: _resetNoticeIsError,
                                      )
                                    : const SizedBox.shrink(),
                              ),
                            ),
                            ThudoAnimatedReveal(
                              visible: _validationError != null,
                              child: Padding(
                                padding: const EdgeInsets.only(
                                  top: ThudoSpacing.md,
                                ),
                                child: _validationError != null
                                    ? _AuthMessage(
                                        key: const ValueKey(
                                          'login-validation-error',
                                        ),
                                        message: _validationError!,
                                      )
                                    : const SizedBox.shrink(),
                              ),
                            ),
                            SizedBox(
                              height: compact
                                  ? ThudoSpacing.lg
                                  : ThudoSpacing.lg,
                            ),
                            ThudoTextFormField(
                              key: const ValueKey('login-username-field'),
                              controller: _usernameController,
                              enabled: !_busy,
                              keyboardType: TextInputType.text,
                              textInputAction: TextInputAction.next,
                              autofillHints: const [AutofillHints.username],
                              label: '用户名',
                              hint: '学号或统一身份认证用户名',
                              prefixIcon: const Icon(Icons.person_outline),
                              onChanged: _onUsernameChanged,
                              validator: (value) =>
                                  value == null || value.trim().isEmpty
                                  ? '请输入用户名'
                                  : null,
                            ),
                            const SizedBox(height: ThudoSpacing.md),
                            _AcademicStageSegmentedControl(
                              key: const ValueKey('login-stage-segmented'),
                              selectedGraduate: _selectedGraduate,
                              enabled: !_busy,
                              pending: _stageInferencePending,
                              helperText:
                                  _stageInferenceMessage ??
                                  '输入学号后自动推断，也可手动切换',
                              hasError:
                                  _selectedGraduate == null &&
                                  _validationError != null,
                              onSelected: _onAcademicStageChanged,
                            ),
                            const SizedBox(height: ThudoSpacing.md),
                            FTextFormField(
                              key: const ValueKey('login-password-field'),
                              control: FTextFieldControl.managed(
                                controller: _passwordController,
                                onChange: (_) {
                                  if (_validationError != null) {
                                    setState(() => _validationError = null);
                                  }
                                },
                              ),
                              enabled: !_busy,
                              obscureText: _obscurePassword,
                              textInputAction: TextInputAction.done,
                              autofillHints: const [AutofillHints.password],
                              onSubmit: (_) => _submit(),
                              label: const Text('密码'),
                              hint: '输入统一身份认证密码',
                              prefixBuilder: (_, _, _) => const Padding(
                                padding: EdgeInsetsDirectional.only(start: 10),
                                child: Icon(Icons.lock_outline),
                              ),
                              suffixBuilder: (_, _, _) => Padding(
                                padding: const EdgeInsetsDirectional.only(end: 6),
                                child: ThudoIconButton(
                                  key: const ValueKey(
                                    'login-password-visibility-toggle',
                                  ),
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
                                    size: 18,
                                  ),
                                ),
                              ),
                              validator: (value) =>
                                  value == null || value.isEmpty
                                  ? '请输入密码'
                                  : null,
                            ),
                            const SizedBox(height: ThudoSpacing.sm),
                            CheckboxListTile(
                              value: _trustDevice,
                              onChanged: _busy
                                  ? null
                                  : (value) => setState(
                                      () => _trustDevice = value ?? false,
                                    ),
                              dense: true,
                              visualDensity: VisualDensity.compact,
                              contentPadding: EdgeInsets.zero,
                              controlAffinity: ListTileControlAffinity.leading,
                              title: Text(
                                '信任此设备',
                                style: theme.textTheme.bodyMedium?.copyWith(
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ),
                            const SizedBox(height: ThudoSpacing.md),
                            SizedBox(
                              width: double.infinity,
                              child: ThudoButton(
                                key: const ValueKey('login-campus-submit'),
                                onPress:
                                    _busy ||
                                        widget.isConnecting ||
                                        !widget.isServiceReady
                                    ? null
                                    : _submit,
                                size: FButtonSizeVariant.lg,
                                mainAxisSize: MainAxisSize.max,
                                loading: widget.isSubmitting,
                                loadingLabel: '正在登录',
                                child: const Text('登录校园账号'),
                              ),
                            ),
                            if (widget.onOpenNetworkLogin != null) ...[
                              const SizedBox(height: ThudoSpacing.sm),
                              SizedBox(
                                width: double.infinity,
                                child: ThudoButton(
                                  key: const ValueKey('login-network-entry'),
                                  variant: FButtonVariant.outline,
                                  size: FButtonSizeVariant.lg,
                                  mainAxisSize: MainAxisSize.max,
                                  loading: _openingNetworkLogin,
                                  loadingLabel: '正在打开网络自助',
                                  onPress:
                                      _busy ||
                                          widget.isConnecting ||
                                          !widget.isServiceReady
                                      ? null
                                      : _openNetworkLogin,
                                  child: const Text('登录网络自助'),
                                ),
                              ),
                            ],
                            if (widget.onRetry != null ||
                                widget.onResetLocalData != null) ...[
                              const SizedBox(height: ThudoSpacing.sm),
                              ThudoEqualRow(
                                spacing: 8,
                                runSpacing: 8,
                                minItemWidth: 140,
                                children: [
                                  if (widget.onRetry != null)
                                    ThudoButton(
                                      variant: FButtonVariant.outline,
                                      size: FButtonSizeVariant.sm,
                                      mainAxisSize: MainAxisSize.max,
                                      onPress: _busy ? null : widget.onRetry,
                                      child: const Text('重试连接'),
                                    ),
                                  if (widget.onResetLocalData != null)
                                    ThudoButton(
                                      key: const ValueKey(
                                        'login-reset-local-data',
                                      ),
                                      variant: FButtonVariant.outline,
                                      size: FButtonSizeVariant.sm,
                                      mainAxisSize: MainAxisSize.max,
                                      loading: _resettingLocalData,
                                      loadingLabel: '正在清除本地数据',
                                      onPress: _busy ? null : _resetLocalData,
                                      prefix: const Icon(
                                        Icons.restore_rounded,
                                        size: 15,
                                      ),
                                      child: Text(
                                        _resettingLocalData
                                            ? '正在清除数据…'
                                            : '清除本地数据并恢复',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                ],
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
        ),
      ),
    );
  }
}

class _AuthMessage extends StatelessWidget {
  const _AuthMessage({
    super.key,
    required this.message,
    this.isError = true,
  });

  final String message;
  final bool isError;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = ThudoThemeExtension.of(context);
    final accent = isError ? colors.danger : colors.success;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(
        horizontal: ThudoSpacing.sm,
        vertical: 10,
      ),
      decoration: BoxDecoration(
        color: accent.withValues(alpha: 0.08),
        borderRadius: ThudoRadius.medium,
        border: Border.all(color: accent.withValues(alpha: 0.22)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 1),
            child: Icon(
              isError
                  ? Icons.error_outline_rounded
                  : Icons.check_circle_outline_rounded,
              size: 16,
              color: accent,
            ),
          ),
          const SizedBox(width: ThudoSpacing.xs),
          Expanded(
            child: Text(
              message,
              style: theme.textTheme.bodySmall?.copyWith(
                color: accent,
                height: 1.4,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _AcademicStageSegmentedControl extends StatelessWidget {
  const _AcademicStageSegmentedControl({
    super.key,
    required this.selectedGraduate,
    required this.enabled,
    required this.pending,
    required this.helperText,
    required this.hasError,
    required this.onSelected,
  });

  final bool? selectedGraduate;
  final bool enabled;
  final bool pending;
  final String helperText;
  final bool hasError;
  final ValueChanged<bool> onSelected;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final tokens = ThudoThemeExtension.of(context);
    final borderColor = hasError
        ? tokens.danger
        : scheme.outlineVariant.withValues(alpha: 0.8);

    Widget buildOption({
      required Key key,
      required String label,
      required bool value,
    }) {
      final selected = selectedGraduate == value;
      return Expanded(
        child: Semantics(
          button: true,
          selected: selected,
          label: label,
          child: ThudoTappable(
            key: key,
            semanticsLabel: label,
            onTap: enabled ? () => onSelected(value) : null,
            child: AnimatedContainer(
              duration: ThudoMotion.durationOf(context, ThudoMotion.fast),
              curve: ThudoMotion.standard,
              padding: const EdgeInsets.symmetric(
                horizontal: ThudoSpacing.sm,
                vertical: 8,
              ),
              decoration: BoxDecoration(
                color: selected ? scheme.primary : Colors.transparent,
                borderRadius: ThudoRadius.small,
                boxShadow: selected
                    ? [
                        BoxShadow(
                          color: scheme.primary.withValues(alpha: 0.18),
                          blurRadius: 6,
                          offset: const Offset(0, 2),
                        ),
                      ]
                    : null,
              ),
              child: Center(
                child: Text(
                  label,
                  style: theme.textTheme.labelLarge?.copyWith(
                    color: selected
                        ? scheme.onPrimary
                        : enabled
                        ? scheme.onSurface
                        : scheme.onSurfaceVariant.withValues(alpha: 0.5),
                    fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            Text(
              '学段',
              style: theme.textTheme.labelLarge?.copyWith(
                color: hasError ? tokens.danger : scheme.onSurface,
                fontWeight: FontWeight.w500,
              ),
            ),
            if (pending) ...[
              const SizedBox(width: ThudoSpacing.xs),
              const ThudoActivityIndicator(size: 12, label: '正在推断学段'),
            ],
          ],
        ),
        const SizedBox(height: 6),
        Container(
          padding: const EdgeInsets.all(3),
          decoration: BoxDecoration(
            color: tokens.surfaceSunken,
            borderRadius: ThudoRadius.medium,
            border: Border.all(color: borderColor),
          ),
          child: Row(
            children: [
              buildOption(
                key: const ValueKey('login-stage-undergraduate'),
                label: '本科生',
                value: false,
              ),
              const SizedBox(width: 4),
              buildOption(
                key: const ValueKey('login-stage-graduate'),
                label: '研究生',
                value: true,
              ),
            ],
          ),
        ),
        const SizedBox(height: 6),
        Text(
          helperText,
          style: theme.textTheme.bodySmall?.copyWith(
            color: hasError ? tokens.danger : scheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}
