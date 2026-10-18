import 'package:flutter_test/flutter_test.dart';
import 'package:shuimuli/data/tsinghua_kit_failure.dart';

void main() {
  test('known Identity codes map to fixed safe messages', () {
    expect(
      tsinghuaKitErrorMessage(
        const TsinghuaKitFailure(
          service: 'identity',
          code: 'authentication_rejected',
        ),
      ),
      '用户名或密码错误，请检查后重试',
    );
    expect(
      tsinghuaKitErrorMessage(
        const TsinghuaKitFailure(service: 'identity', code: 'session_expired'),
      ),
      '统一认证会话已过期，请重新登录',
    );
  });

  test('SelfService interaction keeps the captcha requirement explicit', () {
    expect(
      tsinghuaKitErrorMessage(
        const TsinghuaKitFailure(
          service: 'self_service_auth',
          code: 'interaction_required',
        ),
      ),
      '网络自助登录需要人工完成图片验证码',
    );
  });

  test('an invalidated phase reference asks for a list refresh', () {
    for (final code in ['invalid_input', 'context_mismatch']) {
      expect(
        tsinghuaKitErrorMessage(
          TsinghuaKitFailure(service: 'service_hall', code: code),
        ),
        '阶段性事项引用已失效，请刷新列表后重试',
      );
    }
  });

  test('a refused redirect is reported as a deliberate allowlist stop', () {
    expect(
      tsinghuaKitErrorMessage(
        const TsinghuaKitFailure(
          service: 'service_hall',
          code: 'redirect_refused',
        ),
      ),
      '网上服务大厅返回了未允许的地址，已停止读取',
    );
  });

  test('a rate-limited failure appends the retry advice when available', () {
    final message = tsinghuaKitErrorMessage(
      const TsinghuaKitFailure(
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
      tsinghuaKitErrorMessage(
        const TsinghuaKitFailure(service: 'service_hall', code: 'brand_new'),
      ),
      '网上服务大厅读取失败，请稍后重试',
    );
    expect(
      tsinghuaKitErrorMessage(
        const TsinghuaKitFailure(service: 'identity', code: 'brand_new'),
      ),
      '统一认证操作未完成，请稍后重试',
    );
    expect(tsinghuaKitErrorMessage(StateError('raw detail')), '操作未完成，请稍后重试');
  });

  test('a closed evaluation window is a state, not a failure', () {
    expect(
      tsinghuaKitErrorMessage(
        const TsinghuaKitFailure(service: 'assessment', code: 'not_available'),
      ),
      '当前不是教学评估填写时间',
    );
    // The shared table keeps the same code readable for any other service
    // whose capability is closed, without borrowing failure wording.
    expect(
      tsinghuaKitErrorMessage(
        const TsinghuaKitFailure(service: 'sports', code: 'not_available'),
      ),
      '该功能当前未开放',
    );
  });

  test('an unconfirmed news write never reads as a retryable failure', () {
    // The write left the client, so "try again" is exactly the wrong advice:
    // a second dispatch would duplicate a rule or a favorite whose effect is
    // already unknown.  The message sends the caller to the list instead.
    expect(
      tsinghuaKitErrorMessage(
        const TsinghuaKitFailure(service: 'news', code: 'outcome_unconfirmed'),
      ),
      '信息门户写入结果未确认，请勿重复提交，可刷新列表查看',
    );
    expect(
      tsinghuaKitErrorMessage(
        const TsinghuaKitFailure(service: 'news', code: 'context_mismatch'),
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
      tsinghuaKitErrorMessage(
        const TsinghuaKitFailure(
          service: 'library',
          code: 'outcome_unconfirmed',
        ),
      ),
      '图书馆操作结果未确认，请勿重复提交，可刷新预约记录或插座状态查看',
    );
    // A seat the service has since taken is a state of the world: the caller
    // must read the inventory again rather than resend the same reservation.
    expect(
      tsinghuaKitErrorMessage(
        const TsinghuaKitFailure(service: 'library', code: 'not_available'),
      ),
      '该座位已不可预约，请重新读取座位后选择其他座位',
    );
    // Without the service's own booking token the request is never sent, so
    // "try again" is not the advice either.
    expect(
      tsinghuaKitErrorMessage(
        const TsinghuaKitFailure(service: 'library', code: 'unsupported'),
      ),
      '图书馆服务未提供预约凭据，预约未发起',
    );
  });

  test('other domains use shared codes and service fallbacks', () {
    expect(
      tsinghuaKitErrorMessage(
        const TsinghuaKitFailure(service: 'registrar', code: 'session_expired'),
      ),
      '登录会话已过期，请重新登录',
    );
    expect(
      tsinghuaKitErrorMessage(
        const TsinghuaKitFailure(service: 'learn', code: 'brand_new'),
      ),
      '网络学堂读取失败，请稍后重试',
    );
    expect(
      tsinghuaKitErrorMessage(
        const TsinghuaKitFailure(
          service: 'electricity',
          code: 'storage_unavailable',
        ),
      ),
      '本地存储不可用，请检查应用数据目录权限',
    );
    expect(
      tsinghuaKitErrorMessage(
        const TsinghuaKitFailure(service: 'program', code: 'brand_new'),
      ),
      '培养方案读取失败，请稍后重试',
    );
    expect(
      tsinghuaKitErrorMessage(
        const TsinghuaKitFailure(service: 'physical_exam', code: 'brand_new'),
      ),
      '体测成绩读取失败，请稍后重试',
    );
    expect(
      tsinghuaKitErrorMessage(
        const TsinghuaKitFailure(service: 'assessment', code: 'brand_new'),
      ),
      '教学评估读取失败，请稍后重试',
    );
  });
}
