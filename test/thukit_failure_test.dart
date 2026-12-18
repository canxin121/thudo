import 'package:flutter_test/flutter_test.dart';
import 'package:thudo/data/thukit_failure.dart';

void main() {
  test('known Identity codes map to fixed safe messages', () {
    expect(
      thuKitErrorMessage(
        const ThuKitFailure(
          service: 'identity',
          code: 'authentication_rejected',
        ),
      ),
      '用户名或密码错误，请检查后重试',
    );
    expect(
      thuKitErrorMessage(
        const ThuKitFailure(service: 'identity', code: 'session_expired'),
      ),
      '统一认证会话已过期，请重新登录',
    );
    const limitFailure = ThuKitFailure(
      service: 'identity',
      code: 'trusted_device_limit_reached',
    );
    expect(limitFailure.isTrustedDeviceLimitReached, isTrue);
    expect(
      thuKitErrorMessage(limitFailure),
      contains('受信任设备数量已达上限'),
    );
    const regFailure = ThuKitFailure(
      service: 'identity',
      code: 'trusted_device_registration_failed',
    );
    expect(regFailure.isTrustedDeviceRegistrationFailed, isTrue);
    expect(
      thuKitErrorMessage(regFailure),
      contains('未能成功记住此设备'),
    );
  });

  test('SelfService interaction keeps the captcha requirement explicit', () {
    expect(
      thuKitErrorMessage(
        const ThuKitFailure(
          service: 'self_service_auth',
          code: 'interaction_required',
        ),
      ),
      '网络自助登录需要人工完成图片验证码',
    );
  });

  test('service_hall invalid_input and context_mismatch use generalized messages', () {
    expect(
      thuKitErrorMessage(
        const ThuKitFailure(service: 'service_hall', code: 'invalid_input'),
      ),
      '输入参数无效，请检查后重试',
    );
    expect(
      thuKitErrorMessage(
        const ThuKitFailure(service: 'service_hall', code: 'context_mismatch'),
      ),
      '当前事项引用或会话状态已变化，请刷新后重试',
    );
  });

  test('a refused redirect is reported as a deliberate allowlist stop', () {
    expect(
      thuKitErrorMessage(
        const ThuKitFailure(
          service: 'service_hall',
          code: 'redirect_refused',
        ),
      ),
      '网上服务大厅返回了未允许的地址，已停止读取',
    );
  });

  test('a rate-limited failure appends the retry advice when available', () {
    final message = thuKitErrorMessage(
      const ThuKitFailure(
        service: 'identity',
        code: 'rate_limited',
        retryAfter: Duration(seconds: 30),
      ),
    );
    expect(message, contains('请求过于频繁'));
    expect(message, contains('30 秒后可重试'));
  });

  test('unknown codes fall back per service without raw text', () {
    expect(
      thuKitErrorMessage(
        const ThuKitFailure(service: 'service_hall', code: 'brand_new'),
      ),
      '网上服务大厅读取失败，请稍后重试',
    );
    expect(
      thuKitErrorMessage(
        const ThuKitFailure(service: 'identity', code: 'brand_new'),
      ),
      '统一认证操作未完成，请稍后重试',
    );
    expect(thuKitErrorMessage(StateError('raw detail')), '操作未完成，请稍后重试');
  });

  test('a closed evaluation window is a state, not a failure', () {
    expect(
      thuKitErrorMessage(
        const ThuKitFailure(service: 'assessment', code: 'not_available'),
      ),
      '当前不是教学评估填写时间',
    );
    // The shared table keeps the same code readable for any other service
    // whose capability is closed, without borrowing failure wording.
    expect(
      thuKitErrorMessage(
        const ThuKitFailure(service: 'sports', code: 'not_available'),
      ),
      '该功能当前未开放',
    );
  });

  test('an unconfirmed news write never reads as a retryable failure', () {
    // The write left the client, so "try again" is exactly the wrong advice:
    // a second dispatch would duplicate a rule or a favorite whose effect is
    // already unknown.  The message sends the caller to the list instead.
    expect(
      thuKitErrorMessage(
        const ThuKitFailure(service: 'news', code: 'outcome_unconfirmed'),
      ),
      '信息门户写入结果未确认，请勿重复提交，可刷新列表查看',
    );
    expect(
      thuKitErrorMessage(
        const ThuKitFailure(service: 'news', code: 'context_mismatch'),
      ),
      '该新闻条目引用已失效，请刷新列表后重试',
    );
  });

  test('an unconfirmed library booking never reads as a retryable failure', () {
    // The seat handle is spent when the request leaves, so a second dispatch
    // could book a seat twice.  The message sends the caller to the
    // reservation list instead of offering a retry, and it names the socket
    // read too because an unconfirmed socket switch leaves the seat handle
    // usable and that read is how its state is learned.
    expect(
      thuKitErrorMessage(
        const ThuKitFailure(
          service: 'library',
          code: 'outcome_unconfirmed',
        ),
      ),
      '图书馆操作结果未确认，请勿重复提交，可刷新预约记录或插座状态查看',
    );
    // A seat the service has since taken is a state of the world: the caller
    // must read the inventory again rather than resend the same reservation.
    expect(
      thuKitErrorMessage(
        const ThuKitFailure(service: 'library', code: 'not_available'),
      ),
      '该座位已不可预约，请重新读取座位后选择其他座位',
    );
    // Without the service's own booking token the request is never sent, so
    // "try again" is not the advice either.
    expect(
      thuKitErrorMessage(
        const ThuKitFailure(service: 'library', code: 'unsupported'),
      ),
      '图书馆服务未提供预约凭据，预约未发起',
    );
  });

  test('other domains use shared codes and service fallbacks', () {
    expect(
      thuKitErrorMessage(
        const ThuKitFailure(service: 'registrar', code: 'session_expired'),
      ),
      '登录会话已过期，请重新登录',
    );
    expect(
      thuKitErrorMessage(
        const ThuKitFailure(service: 'learn', code: 'brand_new'),
      ),
      '网络学堂读取失败，请稍后重试',
    );
    expect(
      thuKitErrorMessage(
        const ThuKitFailure(
          service: 'electricity',
          code: 'storage_unavailable',
        ),
      ),
      '本地存储不可用，请检查应用数据目录权限',
    );
    expect(
      thuKitErrorMessage(
        const ThuKitFailure(service: 'program', code: 'brand_new'),
      ),
      '培养方案读取失败，请稍后重试',
    );
    expect(
      thuKitErrorMessage(
        const ThuKitFailure(service: 'physical_exam', code: 'brand_new'),
      ),
      '体测成绩读取失败，请稍后重试',
    );
    expect(
      thuKitErrorMessage(
        const ThuKitFailure(service: 'assessment', code: 'brand_new'),
      ),
      '教学评估读取失败，请稍后重试',
    );
    for (final service in [
      'water',
      'laundry',
      'cloud',
      'mail',
      'info_portal',
      'teaching_study_room',
      'public_campus',
      'hall',
      'career',
      'campus_bus',
      'yuketang',
      'course_selection',
    ]) {
      expect(
        thuKitErrorMessage(ThuKitFailure(service: service, code: 'brand_new')),
        isNot('操作未完成，请稍后重试'),
        reason: 'expected dedicated fallback for $service',
      );
    }
  });

  test('covers all 20 Rust ErrorCode values without falling into generic text', () {
    const sharedExpected = <String, String>{
      'session_required': '请先完成统一认证',
      'session_expired': '登录会话已过期，请重新登录',
      'authentication_rejected': '身份验证未通过，请检查后重试',
      'interaction_required': '需要完成当前验证步骤后重试',
      'interaction_in_progress': '已有认证交互正在进行，请完成后再试',
      'outcome_unconfirmed': '上次操作结果未确认，请勿重复提交',
      'network_unavailable': '网络连接失败，请稍后重试',
      'rate_limited': '请求过于频繁，请稍后重试',
      'service_unavailable': '服务暂时不可用，请稍后重试',
      'cache_miss': '没有可用的离线数据',
      'not_available': '该功能当前未开放',
      'redirect_refused': '目标页面跳转未获允许，已停止读取',
      'invalid_input': '请求参数无效，请检查后重试',
      'invalid_response': '服务返回的数据格式未确认，请稍后重试',
      'context_mismatch': '当前页面上下文已变更，请刷新后重试',
      'incomplete_result': '数据未能完整读取，请稍后重试',
      'unsupported': '当前版本暂不支持该操作',
      'storage_unavailable': '本地存储不可用，请检查应用数据目录权限',
      'cancelled': '操作已取消',
    };

    expect(sharedExpected.length, 19);
    for (final entry in sharedExpected.entries) {
      expect(
        thuKitErrorMessage(ThuKitFailure(service: 'sports', code: entry.key)),
        entry.value,
        reason: 'shared ErrorCode ${entry.key} should map to dedicated message',
      );
    }

    // 20th ErrorCode: `internal` delegates to the domain-specific service fallback.
    expect(
      thuKitErrorMessage(const ThuKitFailure(service: 'sports', code: 'internal')),
      '体育场馆操作未完成，请稍后重试',
    );
  });

  test('covers all 26 Rust Service values with domain-specific fallbacks', () {
    const expectedFallbacks = <String, String>{
      'identity': '统一认证操作未完成，请稍后重试',
      'self_service_auth': '网络自助操作未完成，请稍后重试',
      'service_hall': '网上服务大厅读取失败，请稍后重试',
      'overview': '概览读取失败，请稍后重试',
      'registrar': '教务数据读取失败，请稍后重试',
      'calendar': '校历读取失败，请稍后重试',
      'news': '信息门户读取失败，请稍后重试',
      'learn': '网络学堂读取失败，请稍后重试',
      'library': '图书馆读取失败，请稍后重试',
      'library_room': '研讨间预约读取失败，请稍后重试',
      'reserves': '教参书目读取失败，请稍后重试',
      'classrooms': '教室信息读取失败，请稍后重试',
      'campus_card': '校园卡读取失败，请稍后重试',
      'electricity': '电费读取失败，请稍后重试',
      'dorm': '宿舍密码操作未完成，请稍后重试',
      'invoice': '电子票据读取失败，请稍后重试',
      'bank_payment': '财务缴费读取失败，请稍后重试',
      'graduate_income': '研究生助研津贴读取失败，请稍后重试',
      'course_score': '成绩单读取失败，请稍后重试',
      'program': '培养方案读取失败，请稍后重试',
      'physical_exam': '体测成绩读取失败，请稍后重试',
      'assessment': '教学评估读取失败，请稍后重试',
      'sports': '体育场馆操作未完成，请稍后重试',
      'network': '校园网操作未完成，请稍后重试',
      'self_service': '网络自助数据读取失败，请稍后重试',
      'local': '本地数据操作未完成，请稍后重试',
    };

    expect(expectedFallbacks.length, 26);
    for (final entry in expectedFallbacks.entries) {
      final message = thuKitErrorMessage(
        ThuKitFailure(service: entry.key, code: 'unknown_future_code'),
      );
      expect(
        message,
        entry.value,
        reason: 'Service ${entry.key} should have its own fallback message',
      );
      expect(message, isNot('操作未完成，请稍后重试'));
    }
  });

  test('dead restored_unverified code is no longer special-cased on identity', () {
    expect(
      thuKitErrorMessage(
        const ThuKitFailure(service: 'identity', code: 'restored_unverified'),
      ),
      '统一认证操作未完成，请稍后重试',
    );
  });
}
