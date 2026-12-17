import 'package:thukit/core.dart' show ThuKitException;

import '../data/thukit_failure.dart';

/// State shared by the macOS service action views.
///
/// An empty collection is only rendered as an empty result after the Rust
/// request has completed successfully.  A request that has not completed or
/// whose service session has expired stays in a separate state so the UI
/// cannot make a failed action look like a valid empty response.
enum ServiceRequestPhase { loading, ready, empty, error }

/// Stable action IDs shared by the service detail page and the application
/// action router.
///
/// These IDs are deliberately the capability/lifecycle keys already exposed
/// by the Rust runtime catalog. Keeping the strings in one place prevents a
/// recovery button from becoming a visual-only action when a catalog entry is
/// missing one of its localized labels.
abstract final class ServiceActionId {
  static const authenticate = 'authenticate';
  static const secondFactor = 'second_factor';
  static const establishIdentitySession = 'establish_identity_session';
  static const loginService = 'login_service';
}

class ServiceRequestState<T> {
  const ServiceRequestState._({
    required this.phase,
    this.value,
    this.message,
    this.sessionExpired = false,
  });

  const ServiceRequestState.loading()
    : this._(phase: ServiceRequestPhase.loading);

  const ServiceRequestState.ready(T value)
    : this._(phase: ServiceRequestPhase.ready, value: value);

  const ServiceRequestState.empty() : this._(phase: ServiceRequestPhase.empty);

  const ServiceRequestState.error(String message, {bool sessionExpired = false})
    : this._(
        phase: ServiceRequestPhase.error,
        message: message,
        sessionExpired: sessionExpired,
      );

  final ServiceRequestPhase phase;
  final T? value;
  final String? message;
  final bool sessionExpired;

  bool get isLoading => phase == ServiceRequestPhase.loading;
  bool get hasValue => phase == ServiceRequestPhase.ready && value != null;
}

const Set<String> _serviceSessionErrorCodes = {
  'session_required',
  'session_expired',
  'interaction_required',
};

/// Inspects structured [ThuKitFailure] / [ThuKitException] error codes before
/// falling back to public session-problem text classification.
bool isServiceSessionError(Object error) {
  final code = switch (error) {
    ThuKitFailure() => error.code,
    ThuKitException() => error.code,
    _ => null,
  };
  if (code != null && _serviceSessionErrorCodes.contains(code)) {
    return true;
  }
  if (error is String) {
    return isServiceSessionProblem(error);
  }
  return isServiceSessionProblem(thuKitErrorMessage(error)) ||
      isServiceSessionProblem(error.toString());
}

/// Converts the sanitized runtime error text into the state used by the
/// action surface.  The runtime owns the real classification; this helper
/// only recognizes the public session-expiry wording and never inspects or
/// exposes URLs, cookies, tickets, or response bodies.
bool isServiceSessionProblem(String message) {
  final normalized = message.trim();
  if (normalized.isEmpty) {
    return false;
  }
  // Keep this list limited to safe, user-facing classifications.  The Rust
  // runtime owns the actual evidence and Flutter must never inspect a URL,
  // Cookie, ticket, CSRF value, or response body to decide this state.
  const markers = [
    '登录会话已',
    '请先完成登录',
    '请先登录',
    '请重新登录',
    '尚未登录',
    '未登录',
    '登录已失效',
    'campus_card_password_required',
    '缓存账号上下文不一致',
    '会话已过期',
    '会话未建立',
    '会话失效',
    '会话已失效',
    '请重新建立登录会话',
    '请先完成统一认证',
    '账号会话未确认',
    '需要重新建立服务会话',
    '请先建立服务会话',
    '请先完成校园卡认证',
    '请先登录校园网',
    '请重新登录校园网',
    '请先完成网络自助登录',
    '二次验证',
    '重新验证',
    '统一认证自动续接需要交互认证',
    '统一认证已过期',
    '统一认证会话已过期',
    '统一认证凭证已失效',
    '服务会话自动续接未完成',
    '请重新建立服务会话',
  ];
  return markers.any(normalized.contains);
}
