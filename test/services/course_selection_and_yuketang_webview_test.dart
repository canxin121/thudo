import 'package:flutter_test/flutter_test.dart';
import 'package:thudo/core/webview/campus_webview_models.dart';

void main() {
  tearDown(() => AppWebViewBridge.instance.reset());

  group('Hetang Yuketang WebView session handoff (#9)', () {
    test('pro.yuketang.cn passes through prepareSession and receives Yuketang cookies', () async {
      String? requestedUrl;
      AppWebViewBridge.instance.registerSessionLoader((targetUrl) async {
        requestedUrl = targetUrl;
        return const CampusWebViewSession(
          targetUrl: 'https://pro.yuketang.cn/v2/web/index',
          authenticated: true,
          cookies: [
            CampusWebViewCookie(
              name: 'sessionid',
              value: 'ykt_demo_session',
              domain: 'pro.yuketang.cn',
              path: '/',
              secure: true,
              httpOnly: true,
            ),
            CampusWebViewCookie(
              name: 'csrftoken',
              value: 'ykt_demo_csrf',
              domain: '.yuketang.cn',
              path: '/',
              secure: true,
              httpOnly: false,
            ),
          ],
        );
      });

      final session = await AppWebViewBridge.instance.prepareSession(
        'https://pro.yuketang.cn/v2/web/index',
      );
      expect(requestedUrl, 'https://pro.yuketang.cn/v2/web/index');
      expect(session.authenticated, isTrue);
      expect(session.cookies.map((c) => c.name), containsAll(['sessionid', 'csrftoken']));
    });

    test('arbitrary external non-campus URLs remain blocked from cookie injection', () async {
      var loaderCalled = false;
      AppWebViewBridge.instance.registerSessionLoader((targetUrl) async {
        loaderCalled = true;
        return CampusWebViewSession.unauthenticated(targetUrl);
      });

      final session = await AppWebViewBridge.instance.prepareSession(
        'https://example.com/private',
      );
      expect(loaderCalled, isFalse);
      expect(session.authenticated, isFalse);
      expect(session.cookies, isEmpty);
    });
  });
}
