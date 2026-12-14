// Display translations of closed Rust error categories. Authentication and
// retry decisions remain in Rust; no response/URL/credential is displayed.
String? sessionErrorMessage(String? error) {
  if (error == null) return null;
  const categories = {
    'usereg_session_expired': '网络自助登录已失效，请补充验证码',
    'usereg_account_mismatch': '网络自助账号与已保存的账号不一致，请重新登录网络自助',
    'usereg_access_session_expired': '校园服务通道恢复未完成，请重试',
    'usereg_transport': '网络自助连接失败，请检查网络后重试',
    'usereg_rate_limited': '网络自助请求过于频繁，请稍后重试',
    'usereg_http_unavailable': '网络自助服务器返回异常，请稍后重试',
    'usereg_http_auth_rejected': '网络自助请求被拒绝，请重试',
    'usereg_http_rejected': '网络自助请求被拒绝，请重试',
    'usereg_response_invalid': '网络自助返回的页面无法识别，请重试',
    'usereg_route_changed': '网络自助返回了非预期页面，请重试',
    'usereg_account_invalid': '网络账户信息未完整返回，请重试',
    'usereg_balance_invalid': '网络余额信息未完整返回，请重试',
    'usereg_devices_invalid': '在线设备信息未完整返回，请重试',
    'usereg_home_layout_invalid': '网络自助首页信息未完整返回，请重试',
    'usereg_device_limit_invalid': '在线设备数量未完整返回，请重试',
    'portal_resource_webvpn_login': 'WebVPN 登录状态尚未恢复，请重试',
    'portal_resource_identity_login': '统一认证登录状态尚未恢复，请重试',
    'portal_resource_document_login': '信息门户登录状态尚未恢复，请重试',
    'portal_resource_login_required': '信息门户登录状态尚未恢复，请重试',
    'portal_resume_login_required': '信息门户登录状态尚未恢复，请重试',
    'portal_resume_csrf_missing': '信息门户登录状态尚未恢复，请重试',
    'portal_after_handoff_csrf_missing': '信息门户登录状态尚未恢复，请重试',
    'portal_after_handoff_login_required': '信息门户登录状态尚未恢复，请重试',
    'portal_identity_entry_password_form': '登录恢复需要重新认证',
    'portal_identity_target_password_form': '登录恢复需要重新认证',
    'portal_resume_password_required': '登录恢复需要重新认证',
    'portal_resume_trusted_password_form': '登录恢复需要重新认证',
    'portal_resume_second_factor_required': '登录恢复需要验证，请完成当前验证',
    'portal_resume_network': '登录恢复时连接失败，请检查网络后重试',
    'portal_resume_sso_network': '登录恢复时连接失败，请检查网络后重试',
    'portal_resume_trusted_network': '登录恢复时连接失败，请检查网络后重试',
    'portal_resume_rate_limited': '登录请求过于频繁，请稍后重试',
    'portal_resume_cookie_http': '登录恢复请求返回异常，请稍后重试',
    'portal_resume_account_http': '登录状态验证请求返回异常，请稍后重试',
    'portal_resource_http': '信息门户请求返回异常，请稍后重试',
    'portal_resume_sso_http': '登录恢复请求返回异常，请稍后重试',
    'portal_resume_sso_route': '登录跳转未通过验证，请重试',
    'portal_navigation_target_rejected': '登录跳转未通过验证，请重试',
    'portal_resume_cookie_route': '登录跳转未通过验证，请重试',
    'portal_resume_account_route': '登录跳转未通过验证，请重试',
    'portal_resume_account_mismatch': '登录账号与当前账号不一致，请重新登录',
    'portal_resume_account_format': '登录状态响应无法识别，请重试',
    'portal_resource_unconfirmed': '信息门户响应无法识别，请重试',
    'portal_resume_unconfirmed': '登录恢复结果尚未确认，请重试',
  };
  final codes = RegExp(r'\b(?:portal|usereg)_[a-z_]+\b').allMatches(error);
  for (final code in codes) {
    final message = categories[code.group(0)];
    if (message != null) return message;
  }
  for (final safe in categories.values) {
    if (error.contains(safe)) return safe;
  }
  for (final safe in const [
    '网络自助已保存的密码暂时不可用，请重新填写密码',
    '已保存的密码暂时不可用，请重新填写密码',
    '网络自助登录状态未能保存到本机，请检查应用存储后重试',
    '网络自助账号与当前校园账号不一致，请重新登录网络自助',
    '网络自助登录状态恢复未完成，请重试',
    'WebVPN 自动续接后仍要求登录，请重新登录',
    '统一认证自动续接后状态未确认，请重新登录',
    'INFO 登录状态恢复未完成，请重试',
    '图书馆登录状态恢复未完成，请重试',
    '校园卡登录状态恢复未完成，请重试',
    '请求未完成，原因尚未确认，请重试',
    'WebVPN 门户未返回目标服务跳转',
    'WebVPN 门户网络连接失败，请稍后重试',
    'WebVPN 门户登录页响应异常，请稍后重试',
    'WebVPN 门户登录页格式异常，请稍后重试',
    'WebVPN 门户需要二次认证，请在登录页完成验证',
    'WebVPN 门户免密码续接未确认，已保留其他会话',
    'WebVPN 门户需要交互认证，已保留其他会话',
    'WebVPN 门户目标跳转被拒绝，请稍后重试',
    'WebVPN 门户目标页状态未确认，请稍后重试',
  ]) {
    if (error.contains(safe)) return safe;
  }
  return null;
}

/// Preserves explicit user-facing Chinese error messages from trusted backend
/// domains (清华云盘 / 校园卡 / 学号解析) while stripping exception wrappers and
/// rejecting strings that contain URLs, tokens, credentials, or stack traces.
String? extractSafeDomainErrorMessage(String? raw) {
  if (raw == null) return null;
  var text = raw.trim();
  if (text.isEmpty) return null;

  final anyhowMatch = RegExp(r'^AnyhowException\((.+)\)$', dotAll: true)
      .firstMatch(text);
  if (anyhowMatch != null) {
    text = anyhowMatch.group(1)!.trim();
  }
  for (final prefix in const [
    'Exception: ',
    'StateError: ',
    'FormatException: ',
    'Bad state: ',
  ]) {
    if (text.startsWith(prefix)) {
      text = text.substring(prefix.length).trim();
    }
  }

  final firstLine = text.split(RegExp(r'[\r\n]+')).first.trim();
  if (firstLine.isEmpty) return null;

  const allowedMarkers = <String>[
    '清华云盘',
    '校园卡',
    '未能获取当前账号学号',
  ];
  if (!allowedMarkers.any(firstLine.contains)) return null;

  final lower = firstLine.toLowerCase();
  const forbiddenPatterns = <String>[
    'http://',
    'https://',
    'cookie',
    'jsessionid',
    'authorization',
    'password',
    'passwd',
    'token=',
    'ticket=',
    'bearer ',
    '#0 ',
  ];
  if (forbiddenPatterns.any(lower.contains)) return null;

  return firstLine.length > 160 ? firstLine.substring(0, 160) : firstLine;
}
