import 'package:flutter_test/flutter_test.dart';
import 'package:thudo/data/webview_bridge.dart';
import 'package:thukit/thukit.dart' as sdk;

class _FakeWebViewClient implements sdk.WebViewClient {
  _FakeWebViewClient(this._handler);

  final Future<Map<String, dynamic>> Function(String targetUrl) _handler;
  final List<String> requestedUrls = <String>[];

  @override
  Future<Map<String, dynamic>> prepareSession({
    required String targetUrl,
  }) async {
    requestedUrls.add(targetUrl);
    return _handler(targetUrl);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeThuKitClient implements sdk.ThuKitClient {
  _FakeThuKitClient(this.webview);

  @override
  final _FakeWebViewClient webview;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  group('prepareWebviewSessionWithClient', () {
    test('parses camelCase payload with full cookie fields', () async {
      final webview = _FakeWebViewClient((url) async {
        return <String, dynamic>{
          'targetUrl': 'https://learn.tsinghua.edu.cn/f/wlxt/index/course',
          'authenticated': true,
          'note': 'SSO ready',
          'cookies': <dynamic>[
            <String, dynamic>{
              'name': 'JSESSIONID',
              'value': 'abc123',
              'domain': 'learn.tsinghua.edu.cn',
              'path': '/f',
              'secure': true,
              'httpOnly': true,
              'expiresEpochMs': 1790000000000,
            },
            <String, dynamic>{
              'name': 'THEME',
              'value': 'dark',
              'domain': '.tsinghua.edu.cn',
              'path': '/',
              'secure': false,
              'httpOnly': false,
              'expiresEpochMs': 1790000000500.0,
            },
          ],
        };
      });
      final client = _FakeThuKitClient(webview);

      final session = await prepareWebviewSessionWithClient(
        client,
        targetUrl: 'https://learn.tsinghua.edu.cn/',
      );

      expect(webview.requestedUrls, ['https://learn.tsinghua.edu.cn/']);
      expect(
        session.targetUrl,
        'https://learn.tsinghua.edu.cn/f/wlxt/index/course',
      );
      expect(session.authenticated, isTrue);
      expect(session.note, 'SSO ready');
      expect(session.cookies, hasLength(2));
      expect(session.cookies[0].name, 'JSESSIONID');
      expect(session.cookies[0].value, 'abc123');
      expect(session.cookies[0].domain, 'learn.tsinghua.edu.cn');
      expect(session.cookies[0].path, '/f');
      expect(session.cookies[0].secure, isTrue);
      expect(session.cookies[0].httpOnly, isTrue);
      expect(session.cookies[0].expiresEpochMs, 1790000000000);
      expect(session.cookies[1].expiresEpochMs, 1790000000500);
      expect(() => session.cookies.add(session.cookies.first), throwsUnsupportedError);
    });

    test('parses snake_case aliases and defaults missing cookie fields', () async {
      final client = _FakeThuKitClient(
        _FakeWebViewClient((_) async {
          return <String, dynamic>{
            'target_url': 'https://info.tsinghua.edu.cn/portal',
            'authenticated': true,
            'cookies': <dynamic>[
              <String, dynamic>{
                'name': 'TGC',
                'value': 'ticket',
                'domain': 'id.tsinghua.edu.cn',
                'http_only': true,
                'expires_epoch_ms': 1800000000000,
              },
              <String, dynamic>{
                'name': 'EMPTY_PATH',
                'value': '1',
                'domain': 'info.tsinghua.edu.cn',
                'path': '   ',
                'expiresEpochMs': 'not-a-number',
              },
              'invalid-entry-should-be-skipped',
              42,
              null,
            ],
          };
        }),
      );

      final session = await prepareWebviewSessionWithClient(
        client,
        targetUrl: 'https://info.tsinghua.edu.cn/',
      );

      expect(session.targetUrl, 'https://info.tsinghua.edu.cn/portal');
      expect(session.authenticated, isTrue);
      expect(session.note, isNull);
      expect(session.cookies, hasLength(2));
      expect(session.cookies[0].path, '/');
      expect(session.cookies[0].secure, isFalse);
      expect(session.cookies[0].httpOnly, isTrue);
      expect(session.cookies[0].expiresEpochMs, 1800000000000);
      expect(session.cookies[1].path, '/');
      expect(session.cookies[1].expiresEpochMs, isNull);
    });

    test('falls back to requested targetUrl when payload targetUrl is missing or blank', () async {
      final client = _FakeThuKitClient(
        _FakeWebViewClient((_) async {
          return <String, dynamic>{
            'targetUrl': '   ',
            'authenticated': true,
            'cookies': const <dynamic>[],
          };
        }),
      );

      final session = await prepareWebviewSessionWithClient(
        client,
        targetUrl: 'https://zhjw.cic.tsinghua.edu.cn/',
      );

      expect(session.targetUrl, 'https://zhjw.cic.tsinghua.edu.cn/');
      expect(session.authenticated, isTrue);
      expect(session.cookies, isEmpty);
    });

    test('tolerates malformed non-list cookies field without dropping authenticated state', () async {
      final client = _FakeThuKitClient(
        _FakeWebViewClient((_) async {
          return <String, dynamic>{
            'targetUrl': 'https://id.tsinghua.edu.cn/',
            'authenticated': true,
            'cookies': <String, dynamic>{'unexpected': 'object'},
          };
        }),
      );

      final session = await prepareWebviewSessionWithClient(
        client,
        targetUrl: 'https://id.tsinghua.edu.cn/',
      );

      expect(session.authenticated, isTrue);
      expect(session.cookies, isEmpty);
      expect(session.targetUrl, 'https://id.tsinghua.edu.cn/');
    });

    test('treats non-true authenticated values as false', () async {
      final client = _FakeThuKitClient(
        _FakeWebViewClient((_) async {
          return <String, dynamic>{
            'authenticated': 'true',
            'note': 'Login required',
          };
        }),
      );

      final session = await prepareWebviewSessionWithClient(
        client,
        targetUrl: 'https://thos.tsinghua.edu.cn/',
      );

      expect(session.authenticated, isFalse);
      expect(session.targetUrl, 'https://thos.tsinghua.edu.cn/');
      expect(session.note, 'Login required');
      expect(session.cookies, isEmpty);
    });

    test('returns unauthenticated session with error note when client throws', () async {
      final client = _FakeThuKitClient(
        _FakeWebViewClient((_) async {
          throw StateError('domain not allowlisted');
        }),
      );

      final session = await prepareWebviewSessionWithClient(
        client,
        targetUrl: 'https://example.com/blocked',
      );

      expect(session.authenticated, isFalse);
      expect(session.targetUrl, 'https://example.com/blocked');
      expect(session.cookies, isEmpty);
      expect(session.note, contains('domain not allowlisted'));
    });
  });
}
