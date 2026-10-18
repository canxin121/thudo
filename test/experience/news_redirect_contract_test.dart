import 'package:flutter_test/flutter_test.dart';
import 'package:shuimuli/data/campus_runtime.dart';

InfoNewsDetailResult detail({
  String id = 'list-article',
  String title = '',
  String body = '<p>Verified fixture body</p>',
  String summary = 'Verified fixture body',
  String source = 'live',
  String status = 'ready',
  String? error,
}) => InfoNewsDetailResult(
  id: id,
  title: title,
  contentHtml: body,
  summary: summary,
  attachments: const [],
  generatedAt: '2026-09-22T05:12:42Z',
  source: source,
  status: status,
  error: error,
);

void main() {
  test(
    'experience news redirect titleless reference article preserves content and requested identity',
    () {
      final result = validateInfoNewsDetailResult(
        detail(),
        requestedArticleId: 'list-article',
      );
      expect(result.title, isEmpty);
      expect(result.id, 'list-article');
      expect(result.contentHtml, '<p>Verified fixture body</p>');
    },
  );

  test(
    'experience news redirect empty content is still rejected even when a title is optional',
    () {
      expect(
        () => validateInfoNewsDetailResult(
          detail(body: '', summary: ''),
          requestedArticleId: 'list-article',
        ),
        throwsStateError,
      );
    },
  );

  test(
    'experience news redirect response from a different logical article is still rejected',
    () {
      expect(
        () => validateInfoNewsDetailResult(
          detail(id: 'other-article'),
          requestedArticleId: 'list-article',
        ),
        throwsStateError,
      );
    },
  );

  test(
    'experience news redirect titleless stale cache retains mandatory provenance warning',
    () {
      expect(
        () => validateInfoNewsDetailResult(
          detail(source: 'cache', status: 'stale'),
        ),
        throwsStateError,
      );
      final result = validateInfoNewsDetailResult(
        detail(source: 'cache', status: 'stale', error: '仅显示已验证缓存'),
      );
      expect(result.status, 'stale');
      expect(result.error, '仅显示已验证缓存');
    },
  );

  test(
    'experience news redirect unsafe title and unconfirmed source remain invalid',
    () {
      expect(
        () => validateInfoNewsDetailResult(detail(title: 'bad\u0000title')),
        throwsStateError,
      );
      expect(
        () => validateInfoNewsDetailResult(detail(source: 'unverified')),
        throwsStateError,
      );
    },
  );
}
