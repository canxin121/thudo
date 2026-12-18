import 'package:thudo/core/logging/app_logger.dart';
import 'package:thukit/core.dart' show ThuKitException;

const AppLogger _thukitFailureLogger = AppLogger('thukit');

/// Observer notified when an Identity-backed SDK domain call fails with an
/// authentication/session/interaction error code.
typedef IdentityAuthFailureCallback = void Function(ThuKitFailure failure);

/// Application-facing projection of the SDK's stable, redacted error.
///
/// The Dart facade's [ThuKitException] carries only the stable
/// `service`/`code` pair, an optional retry delay, and a random diagnostic
/// id. This value type lets controllers, repositories, and offline tests
/// reason about that pair without depending on the FFI error class, which
/// cannot be constructed outside the SDK. It never carries a URL, response
/// body, credential, or any raw exception text.
class ThuKitFailure implements Exception {
  const ThuKitFailure({
    required this.service,
    required this.code,
    this.retryAfter,
    this.diagnosticId,
  });

  factory ThuKitFailure.fromSdk(ThuKitException error) {
    final retryAfterMs = error.retryAfterMs;
    Duration? retryAfter;
    if (retryAfterMs != null) {
      final maxMs = BigInt.from(3600000);
      final clamped = retryAfterMs < BigInt.zero
          ? BigInt.zero
          : (retryAfterMs > maxMs ? maxMs : retryAfterMs);
      retryAfter = Duration(milliseconds: clamped.toInt());
    }
    return ThuKitFailure(
      service: error.service,
      code: error.code,
      retryAfter: retryAfter,
      diagnosticId: error.diagnosticId,
    );
  }

  /// Services whose auth/session errors do NOT belong to Campus Identity.
  static const Set<String> nonIdentityServices = <String>{
    'self_service_auth',
    'self_service',
    'network',
    'yuketang',
    'laundry',
    'public_campus',
    'hall',
    'career',
    'campus_bus',
    'discover_lib',
    'local',
  };

  /// Returns whether [service] is backed by the Campus Identity session.
  static bool isIdentityBackedService(String service) {
    final normalized = service.trim().toLowerCase();
    return normalized.isNotEmpty && !nonIdentityServices.contains(normalized);
  }

  /// Returns whether [code] indicates an Identity session or interaction state
  /// change that the single auth owner should reconcile from Rust.
  static bool isIdentityAuthErrorCode(String code) =>
      code == 'session_expired' ||
      code == 'session_required' ||
      code == 'interaction_required';

  /// Returns whether [failure] represents a primary Identity session expiry
  /// or primary Identity interaction requirement (as opposed to a downstream
  /// service-scoped `interaction_required` challenge).
  static bool isPrimaryIdentityAuthFailure(ThuKitFailure failure) {
    final normalized = failure.service.trim().toLowerCase();
    if (!isIdentityBackedService(normalized) ||
        !isIdentityAuthErrorCode(failure.code)) {
      return false;
    }
    if (normalized == 'identity') {
      return true;
    }
    return failure.code == 'session_expired' ||
        failure.code == 'session_required';
  }

  static final Map<Object, IdentityAuthFailureCallback> _identityAuthObservers =
      <Object, IdentityAuthFailureCallback>{};

  /// Registers a global observer for Identity-backed auth errors caught by
  /// [guard]. Returns an opaque token for [unregisterIdentityAuthObserver].
  static Object registerIdentityAuthObserver(
    IdentityAuthFailureCallback callback,
  ) {
    final token = Object();
    _identityAuthObservers[token] = callback;
    return token;
  }

  /// Unregisters a previously registered observer token.
  static void unregisterIdentityAuthObserver(Object token) =>
      _identityAuthObservers.remove(token);

  static void _notifyIdentityAuthObservers(
    ThuKitFailure failure, {
    bool notifyServiceInteraction = false,
  }) {
    if (!isIdentityBackedService(failure.service) ||
        !isIdentityAuthErrorCode(failure.code) ||
        (!notifyServiceInteraction && !isPrimaryIdentityAuthFailure(failure)) ||
        _identityAuthObservers.isEmpty) {
      return;
    }
    for (final callback in List<IdentityAuthFailureCallback>.of(
      _identityAuthObservers.values,
    )) {
      try {
        callback(failure);
      } on Object {
        // Observers must never mask or alter the originating failure.
      }
    }
  }

  /// Runs one SDK call and converts its structured error into this projection.
  ///
  /// The conversion preserves the stable fields and never inspects or logs the
  /// raw exception text. When [notifyAuthObserver] is true (the default),
  /// primary Identity auth errors (`service == 'identity'` or downstream
  /// `session_expired`/`session_required`) notify registered auth observers
  /// before rethrowing so [CampusAuthController] can synchronize from Rust.
  /// Downstream service-scoped `interaction_required` errors do not hijack the
  /// root auth shell unless [notifyServiceInteraction] is explicitly set to
  /// true.
  static Future<T> guard<T>(
    Future<T> Function() action, {
    bool notifyAuthObserver = true,
    bool notifyServiceInteraction = false,
  }) async {
    try {
      return await action();
    } on ThuKitException catch (error) {
      final failure = ThuKitFailure.fromSdk(error);
      _thukitFailureLogger.warn(
        'sdk failure ${failure.service}:${failure.code}',
        diagnosticId: failure.diagnosticId,
        fields: <String, Object?>{
          'service': failure.service,
          'code': failure.code,
          if (failure.retryAfter != null)
            'retryAfterMs': failure.retryAfter!.inMilliseconds,
        },
      );
      if (notifyAuthObserver) {
        _notifyIdentityAuthObservers(
          failure,
          notifyServiceInteraction: notifyServiceInteraction,
        );
      }
      throw failure;
    } on ThuKitFailure catch (failure) {
      if (notifyAuthObserver) {
        _notifyIdentityAuthObservers(
          failure,
          notifyServiceInteraction: notifyServiceInteraction,
        );
      }
      rethrow;
    }
  }

  /// The SDK service boundary, e.g. `identity` or `service_hall`.
  final String service;

  /// The SDK's stable error code, e.g. `session_expired`.
  final String code;

  /// Locally enforced or server-provided wait advice, if known. It is advice
  /// only; it never authorizes replaying a one-shot operation.
  final Duration? retryAfter;

  /// Correlation id for redacted diagnostics, when the SDK supplied one.
  final String? diagnosticId;

  bool get isCacheMiss => code == 'cache_miss';
  bool get isRateLimited => code == 'rate_limited';
  bool get isAudienceNotSupported => code == 'audience_not_supported';
  bool get isTrustedDeviceLimitReached =>
      code == 'trusted_device_limit_reached';
  bool get isTrustedDeviceRegistrationFailed =>
      code == 'trusted_device_registration_failed';

  @override
  String toString() => 'ThuKitFailure($service:$code)';
}

/// Maps a structured failure to the message shown to the user.
///
/// Only the SDK's stable `service`/`code` pair is inspected. Raw exception
/// text, URLs, response bodies, selectors, and credentials are never part of
/// the result.
String thuKitErrorMessage(Object error) {
  final failure = switch (error) {
    ThuKitFailure() => error,
    ThuKitException() => ThuKitFailure.fromSdk(error),
    _ => null,
  };
  if (failure == null) {
    return '操作未完成，请稍后重试';
  }
  final message = _failureMessage(failure);
  if (failure.isRateLimited && failure.retryAfter != null) {
    final seconds = failure.retryAfter!.inSeconds.clamp(1, 60 * 60);
    return '$message（约 $seconds 秒后可重试）';
  }
  return message;
}

String _failureMessage(ThuKitFailure failure) {
  if (failure.code == 'audience_not_supported') {
    return '当前账号身份不支持访问该专属功能';
  }
  return switch ((failure.service, failure.code)) {
    // Unified Identity authentication.
    ('identity', 'session_required') => '请先完成统一认证',
    ('identity', 'session_expired') => '统一认证会话已过期，请重新登录',
    ('identity', 'authentication_rejected') => '用户名或密码错误，请检查后重试',
    ('identity', 'interaction_required') => '统一认证需要额外验证，请完成当前验证步骤',
    ('identity', 'interaction_in_progress') => '已有认证交互正在进行，请完成后再试',
    ('identity', 'outcome_unconfirmed') => '认证结果未确认，请勿重复提交，可稍后查看登录状态',
    ('identity', 'trusted_device_limit_reached') =>
      '当前账号受信任设备数量已达上限，无法记住此设备。已阻止登录以避免反复二次认证，请先前往清华大学统一身份认证删除旧设备后重试',
    ('identity', 'trusted_device_registration_failed') =>
      '未能成功记住此设备，已阻止登录以避免反复二次认证，请稍后重试',
    ('identity', 'network_unavailable') => '统一认证网络连接失败，请稍后重试',
    ('identity', 'rate_limited') => '请求过于频繁，请稍后重试',
    ('identity', 'service_unavailable') => '统一认证暂时不可用，请稍后重试',
    ('identity', 'invalid_input') => '登录信息格式无效，请检查后重试',
    ('identity', 'invalid_response') => '统一认证响应异常，请稍后重试',
    ('identity', 'context_mismatch') => '认证上下文已改变，请重新发起登录',
    ('identity', 'cancelled') => '操作已取消',
    ('identity', 'storage_unavailable') => '本地会话存储不可用，请检查应用数据目录权限',
    ('identity', 'unsupported') => '当前版本暂不支持该认证方式',
    ('identity', 'internal') => '统一认证暂时不可用，请稍后重试',

    // Independent SelfService captcha authentication.
    ('self_service_auth', 'session_required') => '请先完成网络自助登录',
    ('self_service_auth', 'session_expired') => '网络自助会话已过期，请重新登录',
    ('self_service_auth', 'authentication_rejected') =>
      '网络自助登录未通过，请检查账号、密码和图片验证码后重试',
    ('self_service_auth', 'interaction_required') => '网络自助登录需要人工完成图片验证码',
    ('self_service_auth', 'interaction_in_progress') =>
      '已有一次网络自助登录正在进行，请完成或取消后再试',
    ('self_service_auth', 'outcome_unconfirmed') => '网络自助登录结果未确认，请勿重复提交',
    ('self_service_auth', 'network_unavailable') => '网络自助连接失败，请稍后重试',
    ('self_service_auth', 'rate_limited') => '请求过于频繁，请稍后重试',
    ('self_service_auth', 'service_unavailable') => '网络自助服务暂时不可用，请稍后重试',
    ('self_service_auth', 'invalid_input') => '网络自助登录信息无效，请检查后重试',
    ('self_service_auth', 'invalid_response') => '网络自助页面状态未确认，请重试',
    ('self_service_auth', 'cancelled') => '网络自助登录已取消',
    ('self_service_auth', 'storage_unavailable') => '本地凭据存储不可用，请检查应用数据目录权限',
    ('self_service_auth', 'unsupported') => '当前版本暂不支持该网络自助操作',
    ('self_service_auth', 'internal') => '网络自助登录暂时不可用，请稍后重试',

    // Online service hall reads.
    ('service_hall', 'session_required') => '请先完成统一认证后读取网上服务大厅',
    ('service_hall', 'session_expired') => '网上服务大厅会话已失效，请重新登录',
    ('service_hall', 'interaction_required') => '网上服务大厅需要先完成统一认证验证',
    ('service_hall', 'network_unavailable') => '网上服务大厅网络连接失败，请稍后重试',
    ('service_hall', 'rate_limited') => '请求过于频繁，请稍后重试',
    ('service_hall', 'service_unavailable') => '网上服务大厅暂时不可用，请稍后重试',
    ('service_hall', 'invalid_input') => '输入参数无效，请检查后重试',
    ('service_hall', 'context_mismatch') => '当前事项引用或会话状态已变化，请刷新后重试',
    // A redirect refusal is an allowlist decision, not a malformed payload:
    // the read stopped on purpose because the response tried to leave the
    // mapped service route.
    ('service_hall', 'redirect_refused') => '网上服务大厅返回了未允许的地址，已停止读取',
    ('service_hall', 'invalid_response') => '网上服务大厅数据格式未确认，请稍后重试',
    ('service_hall', 'incomplete_result') => '网上服务大厅未能完整读取，请稍后重试',
    ('service_hall', 'cache_miss') => '没有可用的离线数据',
    ('service_hall', 'outcome_unconfirmed') => '操作结果未确认，请刷新列表查看',
    ('service_hall', 'unsupported') => '当前版本暂不支持该网上服务大厅操作',
    ('service_hall', 'cancelled') => '操作已取消',
    ('service_hall', 'storage_unavailable') => '本地缓存不可用，请检查应用数据目录权限',
    ('service_hall', 'internal') => '网上服务大厅读取失败，请稍后重试',

    // Overview reads (used by the migrated home aggregation adapter).
    ('overview', 'cache_miss') => '没有可用的离线数据',
    ('overview', 'session_required') => '请先完成统一认证后读取概览',
    ('overview', 'network_unavailable') => '概览网络连接失败，请稍后重试',
    ('overview', 'rate_limited') => '请求过于频繁，请稍后重试',
    ('overview', 'service_unavailable') => '概览暂时不可用，请稍后重试',

    // INFO news writes. Only the service's own acceptance is success, so a
    // dispatched write the service did not confirm must not read as a
    // retryable failure: the message tells the caller to look at the list.
    ('news', 'outcome_unconfirmed') => '信息门户写入结果未确认，请勿重复提交，可刷新列表查看',
    ('news', 'context_mismatch') => '该新闻条目引用已失效，请刷新列表后重试',
    ('news', 'invalid_input') => '订阅条件无效，请检查后重试',

    // Library reads, the seat reservation writes, and the power-socket switch.
    // Only the service's own acceptance is success: a dispatched write the
    // service did not confirm must not read as a retryable failure, and a seat
    // the service has since taken away is a state of the world, not a fault to
    // retry. `outcome_unconfirmed` names both recovery reads, because the
    // socket switch leaves the seat handle usable so the sockets read is the
    // way to learn what happened. Codes the shared table already words
    // correctly — `session_expired`, `network_unavailable` — deliberately have
    // no arm here, because an arm would only restate them in library-specific
    // words.
    ('library', 'outcome_unconfirmed') =>
      '图书馆操作结果未确认，请勿重复提交，可刷新预约记录或插座状态查看',
    ('library', 'context_mismatch') => '该座位或预约引用已失效，请重新读取后重试',
    ('library', 'not_available') => '该座位已不可预约，请重新读取座位后选择其他座位',
    ('library', 'invalid_input') => '图书馆请求无效，请重新读取后重试',
    // Only the booking route needs the one-time page token, so this arm is
    // booking-specific: a refusal to send is not "retry and it will work".
    ('library', 'unsupported') => '图书馆服务未提供预约凭据，预约未发起',

    // Teaching-evaluation questionnaires. The service's own "the window is
    // closed" answer is a state, not a failure: the caller has nothing to fix
    // and nothing to retry, so the message must not read like an error.
    ('assessment', 'not_available') => '当前不是教学评估填写时间',
    ('assessment', 'session_required') => '请先完成统一认证后读取教学评估',
    ('assessment', 'session_expired') => '教学评估会话已失效，请重新登录',
    ('assessment', 'network_unavailable') => '教学评估网络连接失败，请稍后重试',
    ('assessment', 'rate_limited') => '请求过于频繁，请稍后重试',
    ('assessment', 'service_unavailable') => '教学评估暂时不可用，请稍后重试',
    ('assessment', 'invalid_response') => '教学评估数据格式未确认，请稍后重试',

    _ => _sharedCodeMessage(failure.code) ?? _serviceFallback(failure.service),
  };
}

/// Messages shared by every domain for one stable code. Domain-specific
/// combinations are handled before this table.
String? _sharedCodeMessage(String code) {
  return switch (code) {
    'audience_not_supported' => '当前账号身份不支持访问该专属功能',
    'session_required' => '请先完成统一认证',
    'session_expired' => '登录会话已过期，请重新登录',
    'authentication_rejected' => '身份验证未通过，请检查后重试',
    'interaction_required' => '需要完成当前验证步骤后重试',
    'interaction_in_progress' => '已有认证交互正在进行，请完成后再试',
    'outcome_unconfirmed' => '上次操作结果未确认，请勿重复提交',
    'network_unavailable' => '网络连接失败，请稍后重试',
    'rate_limited' => '请求过于频繁，请稍后重试',
    'service_unavailable' => '服务暂时不可用，请稍后重试',
    'cache_miss' => '没有可用的离线数据',
    // The service answered and explicitly said this capability is closed for
    // the current account or period. Nothing failed and nothing is retryable,
    // so it must not be phrased as an error.
    'not_available' => '该功能当前未开放',
    'redirect_refused' => '目标页面跳转未获允许，已停止读取',
    'invalid_input' => '请求参数无效，请检查后重试',
    'invalid_response' => '服务返回的数据格式未确认，请稍后重试',
    'context_mismatch' => '当前页面上下文已变更，请刷新后重试',
    'incomplete_result' => '数据未能完整读取，请稍后重试',
    'unsupported' => '当前版本暂不支持该操作',
    'storage_unavailable' => '本地存储不可用，请检查应用数据目录权限',
    'cancelled' => '操作已取消',
    'trusted_device_limit_reached' =>
      '当前账号受信任设备数量已达上限，无法记住此设备。已阻止登录以避免反复二次认证，请先前往清华大学统一身份认证删除旧设备后重试',
    'trusted_device_registration_failed' =>
      '未能成功记住此设备，已阻止登录以避免反复二次认证，请稍后重试',
    _ => null,
  };
}

String _serviceFallback(String service) {
  return switch (service) {
    'identity' => '统一认证操作未完成，请稍后重试',
    'self_service_auth' => '网络自助操作未完成，请稍后重试',
    'service_hall' => '网上服务大厅读取失败，请稍后重试',
    'overview' => '概览读取失败，请稍后重试',
    'registrar' => '教务数据读取失败，请稍后重试',
    'calendar' => '校历读取失败，请稍后重试',
    'news' => '信息门户读取失败，请稍后重试',
    'learn' => '网络学堂读取失败，请稍后重试',
    'library' => '图书馆读取失败，请稍后重试',
    'discover_lib' => '馆藏检索读取失败，请稍后重试',
    'library_room' => '研讨间预约读取失败，请稍后重试',
    'reserves' => '教参书目读取失败，请稍后重试',
    'classrooms' => '教室信息读取失败，请稍后重试',
    'campus_card' => '校园卡读取失败，请稍后重试',
    'electricity' => '电费读取失败，请稍后重试',
    'dorm' => '宿舍密码操作未完成，请稍后重试',
    'invoice' => '电子票据读取失败，请稍后重试',
    'bank_payment' => '财务缴费读取失败，请稍后重试',
    'graduate_income' => '研究生助研津贴读取失败，请稍后重试',
    'course_score' => '成绩单读取失败，请稍后重试',
    'program' => '培养方案读取失败，请稍后重试',
    'physical_exam' => '体测成绩读取失败，请稍后重试',
    'assessment' => '教学评估读取失败，请稍后重试',
    'sports' => '体育场馆操作未完成，请稍后重试',
    'network' => '校园网操作未完成，请稍后重试',
    'self_service' => '网络自助数据读取失败，请稍后重试',
    'webview' => '校园网页登录态同步失败，请稍后重试',
    'local' => '本地数据操作未完成，请稍后重试',
    'water' => '订水服务操作未完成，请稍后重试',
    'laundry' => '洗衣房状态读取失败，请稍后重试',
    'cloud' => '清华云盘操作未完成，请稍后重试',
    'mail' => '清华邮箱读取失败，请稍后重试',
    'info_portal' => '信息门户读取失败，请稍后重试',
    'teaching_study_room' => '研讨室预约操作未完成，请稍后重试',
    'public_campus' => '校园公共信息读取失败，请稍后重试',
    'hall' => '新清华学堂读取失败，请稍后重试',
    'career' => '就业信息读取失败，请稍后重试',
    'campus_bus' => '校园班车信息读取失败，请稍后重试',
    'yuketang' => '雨课堂读取失败，请稍后重试',
    'course_selection' => '选课系统读取失败，请稍后重试',
    _ => '操作未完成，请稍后重试',
  };
}
