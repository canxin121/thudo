import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:thyou/data/campus_runtime.dart';

final campusRuntimeProvider = FutureProvider<CampusRuntimeGateway>((ref) async {
  return createDefaultCampusRuntime();
});

enum CampusAuthPhase {
  signedOut,
  authenticating,
  requiresSecondFactor,
  authenticated,
  expired,
}

class CampusAuthState {
  const CampusAuthState({
    required this.phase,
    this.username,
    this.secondFactorMethods = const [],
    this.maskedPhone,
    this.trustedDeviceStatus,
    this.automaticRecoveryEnabled = false,
    this.error,
    this.isBusy = false,
  });

  const CampusAuthState.signedOut({
    String? username,
    String? error,
    bool isBusy = false,
    bool automaticRecoveryEnabled = false,
  }) : this(
         phase: CampusAuthPhase.signedOut,
         username: username,
         automaticRecoveryEnabled: automaticRecoveryEnabled,
         error: error,
         isBusy: isBusy,
       );

  factory CampusAuthState.fromStatus(CampusRuntimeStatus status) {
    final phase = switch (status.state) {
      'authenticating' => CampusAuthPhase.authenticating,
      'requires_second_factor' => CampusAuthPhase.requiresSecondFactor,
      'authenticated' => CampusAuthPhase.authenticated,
      'expired' => CampusAuthPhase.expired,
      _ => CampusAuthPhase.signedOut,
    };
    return CampusAuthState(
      phase: phase,
      username: status.username,
      secondFactorMethods: List.unmodifiable(status.secondFactorMethods),
      maskedPhone: status.maskedPhone,
      trustedDeviceStatus: status.trustedDeviceStatus,
      automaticRecoveryEnabled: status.automaticRecoveryEnabled,
      error: _safeRuntimeStatusError(status.error),
    );
  }

  final CampusAuthPhase phase;
  final String? username;
  final List<String> secondFactorMethods;
  final String? maskedPhone;
  final String? trustedDeviceStatus;

  /// Non-sensitive opt-in state from Rust. It says that a matching THYou
  /// private-vault credential was explicitly saved; it never contains the
  /// credential.
  final bool automaticRecoveryEnabled;
  final String? error;
  final bool isBusy;

  bool get isAuthenticated => phase == CampusAuthPhase.authenticated;
  bool get requiresSecondFactor =>
      phase == CampusAuthPhase.requiresSecondFactor;

  CampusAuthState copyWith({
    CampusAuthPhase? phase,
    String? username,
    bool clearUsername = false,
    List<String>? secondFactorMethods,
    String? maskedPhone,
    bool clearMaskedPhone = false,
    String? trustedDeviceStatus,
    bool clearTrustedDeviceStatus = false,
    bool? automaticRecoveryEnabled,
    String? error,
    bool clearError = false,
    bool? isBusy,
  }) {
    return CampusAuthState(
      phase: phase ?? this.phase,
      username: clearUsername ? null : (username ?? this.username),
      secondFactorMethods: List.unmodifiable(
        secondFactorMethods ?? this.secondFactorMethods,
      ),
      maskedPhone: clearMaskedPhone ? null : (maskedPhone ?? this.maskedPhone),
      trustedDeviceStatus: clearTrustedDeviceStatus
          ? null
          : (trustedDeviceStatus ?? this.trustedDeviceStatus),
      automaticRecoveryEnabled:
          automaticRecoveryEnabled ?? this.automaticRecoveryEnabled,
      error: clearError ? null : (error ?? this.error),
      isBusy: isBusy ?? this.isBusy,
    );
  }
}

final campusAuthProvider =
    AsyncNotifierProvider<CampusAuthController, CampusAuthState>(
      CampusAuthController.new,
    );

class CampusAuthController extends AsyncNotifier<CampusAuthState> {
  @override
  Future<CampusAuthState> build() async {
    final runtime = await ref.watch(campusRuntimeProvider.future);
    return CampusAuthState.fromStatus(await runtime.status());
  }

  Future<void> login({
    required String username,
    required String password,
    bool? graduate,
    bool stageSelectionExplicit = false,
    bool trustDevice = false,
    bool rememberCredentials = true,
  }) async {
    final normalizedUsername = username.trim();
    state = AsyncData(
      CampusAuthState(
        phase: CampusAuthPhase.authenticating,
        username: normalizedUsername.isEmpty ? null : normalizedUsername,
        isBusy: true,
      ),
    );
    try {
      final runtime = await ref.read(campusRuntimeProvider.future);
      final status = await runtime.login(
        username: normalizedUsername,
        password: password,
        graduate: graduate,
        stageSelectionExplicit: stageSelectionExplicit,
        trustDevice: trustDevice,
        rememberCredentials: rememberCredentials,
      );
      state = AsyncData(CampusAuthState.fromStatus(status));
    } on Object catch (error) {
      state = AsyncData(await _stateAfterError(error));
    }
  }

  /// Switches only the Flutter presentation to the explicit login flow.  It
  /// does not call Rust logout, so account-bound caches remain available until
  /// the user actually submits a new login or chooses the logout action.
  void requestLogin() {
    final current = _currentState();
    state = AsyncData(
      CampusAuthState.signedOut(
        username: current.username,
        automaticRecoveryEnabled: true,
      ),
    );
  }

  /// Synchronizes a status that was already obtained from Rust without
  /// issuing another status request. Service readers use this when a live
  /// session expires during a page operation so the app can return to the
  /// account-bound cache shell instead of losing the account context.
  void updateFromStatus(CampusRuntimeStatus status) {
    state = AsyncData(CampusAuthState.fromStatus(status));
  }

  /// Uses the Rust-owned Reference student-id rule without duplicating it in
  /// Flutter. A null result is deliberate: the username is not a safely
  /// classifiable numeric student id, so the login page must ask the user.
  Future<bool?> inferAcademicStage(String username) async {
    final runtime = await ref.read(campusRuntimeProvider.future);
    if (runtime case final AcademicStageInferenceRuntimeGateway inference) {
      return inference.inferAcademicStage(username: username.trim());
    }
    return null;
  }

  Future<void> sendSecondFactorCode(String method) async {
    final current = _currentState();
    state = AsyncData(current.copyWith(isBusy: true, clearError: true));
    try {
      final runtime = await ref.read(campusRuntimeProvider.future);
      final status = await runtime.sendSecondFactorCode(method: method);
      state = AsyncData(CampusAuthState.fromStatus(status));
    } on Object catch (error) {
      state = AsyncData(await _stateAfterError(error, fallback: current));
    }
  }

  Future<void> completeSecondFactor({
    required String method,
    required String verificationCode,
  }) async {
    final current = _currentState();
    state = AsyncData(current.copyWith(isBusy: true, clearError: true));
    try {
      final runtime = await ref.read(campusRuntimeProvider.future);
      final status = await runtime.completeSecondFactor(
        method: method,
        verificationCode: verificationCode,
      );
      state = AsyncData(CampusAuthState.fromStatus(status));
    } on Object catch (error) {
      state = AsyncData(await _stateAfterError(error, fallback: current));
    }
  }

  /// Starts the independent network self-service login without changing the
  /// primary identity state. The Rust runtime retains the page CSRF, RSA key,
  /// credentials, and Cookie session; Flutter receives only the captcha image.
  Future<UseregCaptcha> startUseregLogin({
    required String username,
    required String password,
  }) async {
    final runtime = await ref.read(campusRuntimeProvider.future);
    final usereg = _useregRuntime(runtime);
    return usereg.startUseregLogin(
      username: username.trim(),
      password: password,
    );
  }

  /// Refreshes the captcha for the pending network self-service login.
  Future<UseregCaptcha> refreshUseregCaptcha() async {
    final runtime = await ref.read(campusRuntimeProvider.future);
    return _useregRuntime(runtime).refreshUseregCaptcha();
  }

  /// Completes the pending network self-service login. The primary identity
  /// state remains owned by the existing runtime status; callers use the
  /// returned status only to confirm the operation completed.
  Future<CampusRuntimeStatus> completeUseregLogin({
    required String verifyCode,
    String? smsCode,
  }) async {
    final runtime = await ref.read(campusRuntimeProvider.future);
    final normalizedSms = smsCode?.trim();
    return _useregRuntime(runtime).completeUseregLogin(
      verifyCode: verifyCode.trim(),
      smsCode: normalizedSms == null || normalizedSms.isEmpty
          ? null
          : normalizedSms,
    );
  }

  UseregRuntimeGateway _useregRuntime(CampusRuntimeGateway runtime) {
    if (runtime case final UseregRuntimeGateway usereg) {
      return usereg;
    }
    throw UnsupportedError('当前 runtime 没有网络自助登录能力');
  }

  Future<void> logout() async {
    final current = _currentState();
    state = AsyncData(current.copyWith(isBusy: true, clearError: true));
    try {
      final runtime = await ref.read(campusRuntimeProvider.future);
      final status = await runtime.logout();
      state = AsyncData(CampusAuthState.fromStatus(status));
    } on Object catch (error) {
      state = AsyncData(await _stateAfterError(error, fallback: current));
    }
  }

  CampusAuthState _currentState() {
    return state.value ?? const CampusAuthState.signedOut();
  }

  Future<CampusAuthState> _stateAfterError(
    Object error, {
    CampusAuthState? fallback,
  }) async {
    CampusAuthState refreshed = fallback ?? const CampusAuthState.signedOut();
    try {
      final runtime = await ref.read(campusRuntimeProvider.future);
      refreshed = CampusAuthState.fromStatus(await runtime.status());
    } on Object {
      // The stable local message below is still useful when runtime creation
      // or status retrieval fails before Rust can return a status snapshot.
    }
    final statusError = _safeRuntimeStatusError(refreshed.error);
    return refreshed.copyWith(
      // Rust has already classified this status error for the user when it
      // matches the allowlist below. Preserve that category instead of
      // replacing it with the less specific FFI exception fallback.
      error: statusError ?? runtimeErrorMessage(error),
      isBusy: false,
    );
  }
}

String? _safeRuntimeStatusError(String? error) {
  return switch (error) {
    '请输入用户名' => '请输入用户名',
    '请输入密码' => '请输入密码',
    '请输入验证码' => '请输入验证码',
    '请输入校园网账号' => '请输入校园网账号',
    '请输入校园网密码' => '请输入校园网密码',
    '请输入网络自助账号' => '请输入网络自助账号',
    '请输入网络自助密码' => '请输入网络自助密码',
    '请输入网络自助验证码' => '请输入网络自助验证码',
    '请先开始网络自助登录' => '请先开始网络自助登录',
    '校园网账号或密码错误，请检查后重试' => '校园网账号或密码错误，请检查后重试',
    '校园网登录状态未确认，请稍后重试' => '校园网登录状态未确认，请稍后重试',
    '网络自助验证码错误，请刷新后重试' => '网络自助验证码错误，请刷新后重试',
    '网络自助用户名或密码错误，请检查后重试' => '网络自助用户名或密码错误，请检查后重试',
    '网络自助登录页面已过期，请刷新验证码' => '网络自助登录页面已过期，请刷新验证码',
    '网络自助账号验证未通过，请检查输入后重试' => '网络自助账号验证未通过，请检查输入后重试',
    '网络自助登录未完成，请检查验证码后重试' => '网络自助登录未完成，请检查验证码后重试',
    '网络自助登录状态未确认，请稍后重试' => '网络自助登录状态未确认，请稍后重试',
    '网络自助服务会话未建立，请重试' => '网络自助服务会话未建立，请重试',
    '网络自助验证码响应格式异常' => '网络自助验证码暂时无法显示，请稍后重试',
    '图书馆服务会话未建立' => '图书馆服务会话未建立，请先建立服务会话',
    '图书馆服务会话已过期，请重新建立' => '图书馆服务会话已过期，请重新建立',
    '图书馆网络连接失败，请稍后重试' => '图书馆网络连接失败，请稍后重试',
    '图书馆服务暂时不可用，请稍后重试' => '图书馆服务暂时不可用，请稍后重试',
    '校园卡服务会话未建立' => '校园卡服务会话未建立，请先完成校园卡认证',
    '校园卡服务会话已过期，请重新建立' => '校园卡服务会话已过期，请重新建立',
    '校园卡网络连接失败，请稍后重试' => '校园卡网络连接失败，请稍后重试',
    '校园卡服务暂时不可用，请稍后重试' => '校园卡服务暂时不可用，请稍后重试',
    '用户名或密码错误，请检查后重试' => '用户名或密码错误，请检查后重试',
    '验证码错误，请重试' => '验证码错误，请重试',
    '二次验证暂时无法完成，请稍后重试' => '二次验证暂时无法完成，请稍后重试',
    '学习平台暂时不可用，请稍后重试' => '学习平台暂时不可用，请稍后重试',
    '教务服务暂时不可用，请稍后重试' => '教务服务暂时不可用，请稍后重试',
    '学习平台网络连接失败，请稍后重试' => '学习平台网络连接失败，请稍后重试',
    '学习平台响应格式异常，请稍后重试' => '学习平台暂时无法使用，请稍后重试',
    '学习平台登录状态未确认，请稍后重试' => '学习平台登录状态未确认，请稍后重试',
    '学习平台缺少 CSRF 信息，请稍后重试' => '学习平台登录信息不完整，请重新登录',
    '教务平台网络连接失败，请稍后重试' => '教务平台网络连接失败，请稍后重试',
    '统一认证成功页未找到服务票据，请稍后重试' => '统一认证登录未完成，请重新登录',
    '统一认证成功页票据格式异常，请稍后重试' => '统一认证登录未完成，请重新登录',
    '统一认证返回登录页，请检查账号或登录方式' => '统一认证返回登录页，请检查账号或登录方式',
    '统一认证页面格式已更新，请稍后重试' => '统一认证暂时不可用，请稍后重试',
    '统一认证跳转被拒绝，请稍后重试' => '统一认证跳转被拒绝，请稍后重试',
    '统一认证服务响应异常，请稍后重试' => '统一认证暂时不可用，请稍后重试',
    '统一认证网络连接失败，请稍后重试' => '统一认证网络连接失败，请稍后重试',
    '统一认证请求格式无效，请稍后重试' => '登录信息格式无效，请稍后重试',
    '统一认证暂时不可用，请稍后重试' => '统一认证暂时不可用，请稍后重试',
    '统一认证需要图形验证码，当前密码登录未完成' => '统一认证需要图形验证码，当前密码登录未完成',
    '统一认证登录会话已失效，请重新发起登录' => '统一认证登录会话已失效，请重新发起登录',
    '统一认证未通过，具体原因待确认，请查看认证诊断' => '统一认证未通过，具体原因待确认，请稍后重试',
    '该服务的统一认证会话适配器尚未接入' => '该服务暂时不可用，请稍后重试',
    '请先完成统一认证' => '请先完成统一认证',
    '统一认证会话缺少用户信息' => '统一认证会话信息不完整，请重新登录',
    '统一认证会话缺少服务票据' => '统一认证会话信息不完整，请重新登录',
    '统一认证自动续接需要交互认证，请在登录页完成验证' => '统一认证自动续接需要交互认证，请完成当前验证',
    '登录状态已恢复，但门户续接未通过验证' => '登录状态已恢复，但门户续接未通过验证',
    'WebVPN 门户免密码续接网络失败，请稍后重试' => 'WebVPN 门户免密码续接网络失败，请稍后重试',
    'WebVPN 门户免密码续接未确认，已保留其他会话' => 'WebVPN 门户免密码续接未确认，已保留其他会话',
    'WebVPN 门户需要交互认证，已保留其他会话' => 'WebVPN 门户需要交互认证，已保留其他会话',
    'WebVPN 门户需要重新完成统一认证' => 'WebVPN 门户需要重新完成统一认证',
    'WebVPN 门户网络连接失败，请稍后重试' => 'WebVPN 门户网络连接失败，请稍后重试',
    'WebVPN 门户登录页响应异常，请稍后重试' => 'WebVPN 门户登录页响应异常，请稍后重试',
    'WebVPN 门户登录页格式异常，请稍后重试' => 'WebVPN 门户登录页格式异常，请稍后重试',
    'WebVPN 门户登录加密失败，请稍后重试' => 'WebVPN 门户登录加密失败，请稍后重试',
    'WebVPN 门户登录响应异常，请稍后重试' => 'WebVPN 门户登录响应异常，请稍后重试',
    'WebVPN 门户需要二次认证，请在登录页完成验证' => 'WebVPN 门户需要二次认证，请在登录页完成验证',
    'WebVPN 门户登录状态未确认，请稍后重试' => 'WebVPN 门户登录状态未确认，请稍后重试',
    'WebVPN 门户未返回目标服务跳转' => 'WebVPN 门户未返回目标服务跳转',
    'WebVPN 门户目标跳转被拒绝，请稍后重试' => 'WebVPN 门户目标跳转被拒绝，请稍后重试',
    'WebVPN 门户目标页状态未确认，请稍后重试' => 'WebVPN 门户目标页状态未确认，请稍后重试',
    'WebVPN 门户目标页跳转未确认，请稍后重试' => 'WebVPN 门户目标页跳转未确认，请稍后重试',
    'WebVPN 门户 OAuth 跳转未确认，请稍后重试' => 'WebVPN 门户 OAuth 跳转未确认，请稍后重试',
    'WebVPN 门户 OAuth 跳转被拒绝，请稍后重试' => 'WebVPN 门户 OAuth 跳转被拒绝，请稍后重试',
    'WebVPN 门户配置无效' => 'WebVPN 门户配置无效',
    'THYou 私有凭证记录不可用，请重新登录确认自动续接' => 'THYou 私有凭证记录不可用，请重新登录确认自动续接',
    '本地会话缺少账号信息，请重新登录' => '本地会话缺少账号信息，请重新登录',
    '本地会话已过期，请重新登录' => '本地会话已过期，请重新登录',
    '账号恢复元数据无法保存到本地，请检查应用数据目录权限' => '账号恢复元数据无法保存到本地，请检查应用数据目录权限',
    '登录状态无法保存到本地会话文件，请检查应用数据目录权限' => '登录状态无法保存到本地会话文件，请检查应用数据目录权限',
    '登录状态无法完整保存到本地，请检查应用数据目录权限' => '登录状态无法完整保存到本地，请检查应用数据目录权限',
    '校园数据服务暂时不可用，请稍后重试' => '校园数据服务暂时不可用，请稍后重试',
    '校园服务暂时不可用，请稍后重试' => '校园服务暂时不可用，请稍后重试',
    'THYou 私有凭证库暂时不可用，跨进程自动续接需要重新登录' => 'THYou 私有凭证库暂时不可用，跨进程自动续接需要重新登录',
    'THYou 私有凭证库暂时不可用，退出后无法自动续接' => 'THYou 私有凭证库暂时不可用，退出后无法自动续接',
    'THYou 私有凭证库暂时不可用，无法确认已取消自动续接' => 'THYou 私有凭证库暂时不可用，无法确认已取消自动续接',
    '自动续接凭证未保留，请重新登录并重新选择自动续接' => '自动续接凭证未保留，请重新登录并重新选择自动续接',
    '自动续接凭证无法保存到 THYou 私有凭证库，退出后需要重新登录' => '自动续接凭证无法保存到 THYou 私有凭证库，退出后需要重新登录',
    _ => null,
  };
}

String runtimeErrorMessage(Object error) {
  final message = error.toString();
  if (message.contains('请输入用户名')) {
    return '请输入用户名';
  }
  if (message.contains('请输入密码')) {
    return '请输入密码';
  }
  if (message.contains('请输入验证码')) {
    return '请输入验证码';
  }
  if (message.contains('请输入校园网账号')) {
    return '请输入校园网账号';
  }
  if (message.contains('请输入校园网密码')) {
    return '请输入校园网密码';
  }
  if (message.contains('请输入网络自助账号')) {
    return '请输入网络自助账号';
  }
  if (message.contains('请输入网络自助密码')) {
    return '请输入网络自助密码';
  }
  if (message.contains('请输入网络自助验证码')) {
    return '请输入网络自助验证码';
  }
  if (message.contains('请先开始网络自助登录')) {
    return '请先开始网络自助登录';
  }
  if (message.contains('校园网账号或密码错误')) {
    return '校园网账号或密码错误，请检查后重试';
  }
  if (message.contains('校园网登录状态未确认')) {
    return '校园网登录状态未确认，请稍后重试';
  }
  if (message.contains('网络自助验证码错误')) {
    return '网络自助验证码错误，请刷新后重试';
  }
  if (message.contains('网络自助用户名或密码错误')) {
    return '网络自助用户名或密码错误，请检查后重试';
  }
  if (message.contains('网络自助登录页面已过期')) {
    return '网络自助登录页面已过期，请刷新验证码';
  }
  if (message.contains('网络自助账号验证未通过')) {
    return '网络自助账号验证未通过，请检查输入后重试';
  }
  if (message.contains('网络自助登录未完成')) {
    return '网络自助登录未完成，请检查验证码后重试';
  }
  if (message.contains('网络自助登录状态未确认')) {
    return '网络自助登录状态未确认，请稍后重试';
  }
  if (message.contains('网络自助服务会话未建立')) {
    return '网络自助服务会话未建立，请重试';
  }
  if (message.contains('校园网服务会话未建立')) {
    return '校园网服务会话未建立，请先登录校园网';
  }
  if (message.contains('校园网本机地址未建立')) {
    return '校园网本机地址未建立，请重新登录校园网';
  }
  if (message.contains('校园网账号状态未建立')) {
    return '校园网账号状态未建立，请重新登录校园网';
  }
  if (message.contains('网络自助验证码响应格式异常')) {
    return '网络自助验证码暂时无法显示，请稍后重试';
  }
  if (message.contains('图书馆服务会话未建立')) {
    return '图书馆服务会话未建立，请先建立服务会话';
  }
  if (message.contains('图书馆服务会话已过期')) {
    return '图书馆服务会话已过期，请重新建立';
  }
  if (message.contains('图书馆网络连接失败')) {
    return '图书馆网络连接失败，请稍后重试';
  }
  if (message.contains('图书馆服务暂时不可用')) {
    return '图书馆服务暂时不可用，请稍后重试';
  }
  if (message.contains('校园卡服务会话未建立')) {
    return '校园卡服务会话未建立，请先完成校园卡认证';
  }
  if (message.contains('校园卡服务会话已过期')) {
    return '校园卡服务会话已过期，请重新建立';
  }
  if (message.contains('校园卡网络连接失败')) {
    return '校园卡网络连接失败，请稍后重试';
  }
  if (message.contains('校园卡服务暂时不可用')) {
    return '校园卡服务暂时不可用，请稍后重试';
  }
  if (message.contains('校园网')) {
    return '校园网暂时不可用，请稍后重试';
  }
  if (message.contains('用户名或密码错误')) {
    return '用户名或密码错误，请检查后重试';
  }
  if (message.contains('验证码错误')) {
    return '验证码错误，请重试';
  }
  if (message.contains('二次验证')) {
    return '二次验证暂时无法完成，请稍后重试';
  }
  if (message.contains('学习平台暂时不可用')) {
    return '学习平台暂时不可用，请稍后重试';
  }
  if (message.contains('学习平台网络连接失败')) {
    return '学习平台网络连接失败，请稍后重试';
  }
  if (message.contains('学习平台响应格式异常')) {
    return '学习平台暂时无法使用，请稍后重试';
  }
  if (message.contains('学习平台登录状态未确认')) {
    return '学习平台登录状态未确认，请稍后重试';
  }
  if (message.contains('学习平台缺少 CSRF 信息')) {
    return '学习平台登录信息不完整，请重新登录';
  }
  if (message.contains('教务服务暂时不可用')) {
    return '教务服务暂时不可用，请稍后重试';
  }
  if (message.contains('教务平台网络连接失败')) {
    return '教务平台网络连接失败，请稍后重试';
  }
  if (message.contains('教务服务会话未建立')) {
    return '教务服务会话未建立，请先建立服务会话';
  }
  if (message.contains('服务会话建立状态未确认')) {
    return '服务会话建立状态未确认，请重试';
  }
  if (message.contains('成功页未找到服务票据')) {
    return '统一认证登录未完成，请重新登录';
  }
  if (message.contains('成功页票据格式异常')) {
    return '统一认证登录未完成，请重新登录';
  }
  if (message.contains('统一认证返回登录页')) {
    return '统一认证返回登录页，请检查账号或登录方式';
  }
  if (message.contains('统一认证页面格式已更新')) {
    return '统一认证暂时不可用，请稍后重试';
  }
  if (message.contains('统一认证跳转被拒绝')) {
    return '统一认证跳转被拒绝，请稍后重试';
  }
  if (message.contains('统一认证服务响应异常')) {
    return '统一认证暂时不可用，请稍后重试';
  }
  if (message.contains('统一认证网络连接失败')) {
    return '统一认证网络连接失败，请稍后重试';
  }
  if (message.contains('统一认证请求格式无效')) {
    return '登录信息格式无效，请稍后重试';
  }
  if (message.contains('统一认证需要图形验证码')) {
    return '统一认证需要图形验证码，当前密码登录未完成';
  }
  if (message.contains('统一认证登录会话已失效')) {
    return '统一认证登录会话已失效，请重新发起登录';
  }
  if (message.contains('统一认证未通过')) {
    return '统一认证未通过，具体原因待确认，请稍后重试';
  }
  if (message.contains('统一认证会话适配器尚未接入')) {
    return '该服务暂时不可用，请稍后重试';
  }
  if (message.contains('统一认证会话缺少用户信息')) {
    return '统一认证会话信息不完整，请重新登录';
  }
  if (message.contains('统一认证会话缺少服务票据')) {
    return '统一认证会话信息不完整，请重新登录';
  }
  if (message.contains('统一认证自动续接需要交互认证')) {
    return '统一认证自动续接需要交互认证，请完成当前验证';
  }
  if (message.contains('THYou 私有凭证库暂时不可用，跨进程自动续接')) {
    return 'THYou 私有凭证库暂时不可用，跨进程自动续接需要重新登录';
  }
  if (message.contains('THYou 私有凭证库暂时不可用，退出后无法自动续接')) {
    return 'THYou 私有凭证库暂时不可用，退出后无法自动续接';
  }
  if (message.contains('THYou 私有凭证库暂时不可用，无法确认已取消自动续接')) {
    return 'THYou 私有凭证库暂时不可用，无法确认已取消自动续接';
  }
  if (message.contains('自动续接凭证未保留')) {
    return '自动续接凭证未保留，请重新登录并重新选择自动续接';
  }
  if (message.contains('自动续接凭证无法保存到 THYou 私有凭证库')) {
    return '自动续接凭证无法保存到 THYou 私有凭证库，退出后需要重新登录';
  }
  if (message.contains('terminal_device_metadata_unavailable')) {
    return 'THYou 本地设备标识不可用，请重启应用后重试';
  }
  if (message.contains('请先完成统一认证')) {
    return '请先完成统一认证';
  }
  if (message.contains('统一认证')) {
    return '统一认证暂时不可用，请稍后重试';
  }
  if (message.contains('校园数据服务')) {
    return '校园数据服务暂时不可用，请稍后重试';
  }
  return '校园服务暂时不可用，请稍后重试';
}
