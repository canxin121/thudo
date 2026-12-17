import 'package:flutter_test/flutter_test.dart';
import 'package:thudo/features/info_portal/info_events_page.dart';
import 'package:thudo/features/info_portal/info_service_hall_page.dart';
import 'package:thudo/state/thukit_info_portal_controller.dart';

class _FakeAttachmentGateway extends Fake implements ThuKitInfoPortalRichGateway {
  _FakeAttachmentGateway(this.payload);

  final Map<String, dynamic> payload;

  @override
  Future<Map<String, dynamic>> eventAttachmentUrl(
    String wjid, {
    String? eventId,
  }) async => payload;
}

void main() {
  group('InfoServiceHallNotice contract parsing', () {
    test('extractServiceHallNoticeFields prioritizes Rust published_at and falls back to legacy keys', () {
      final rustNotice = extractServiceHallNoticeFields(<String, dynamic>{
        'title': '关于系统维护的通知',
        'published_at': '2026-03-18 09:30',
        'time': '2025-01-01',
        'url': 'https://service.tsinghua.edu.cn/notice/1',
      });
      expect(rustNotice.title, '关于系统维护的通知');
      expect(rustNotice.time, '2026-03-18 09:30');
      expect(rustNotice.url, 'https://service.tsinghua.edu.cn/notice/1');

      final legacyNotice = extractServiceHallNoticeFields(<String, dynamic>{
        'bt': '旧版公告',
        'fbsj': '2025-09-01',
        'link': 'https://service.tsinghua.edu.cn/notice/2',
      });
      expect(legacyNotice.title, '旧版公告');
      expect(legacyNotice.time, '2025-09-01');
      expect(legacyNotice.url, 'https://service.tsinghua.edu.cn/notice/2');
    });
  });

  group('resolveEventAttachmentUrl contract parsing', () {
    test('supports top-level download_url and file_url keys', () async {
      final fromDownloadUrl = await resolveEventAttachmentUrl(
        _FakeAttachmentGateway(<String, dynamic>{
          'download_url': ' https://info.tsinghua.edu.cn/files/a.pdf ',
        }),
        'wjid-1',
      );
      expect(fromDownloadUrl, 'https://info.tsinghua.edu.cn/files/a.pdf');

      final fromFileUrl = await resolveEventAttachmentUrl(
        _FakeAttachmentGateway(<String, dynamic>{
          'file_url': 'https://info.tsinghua.edu.cn/files/b.pdf',
        }),
        'wjid-2',
      );
      expect(fromFileUrl, 'https://info.tsinghua.edu.cn/files/b.pdf');
    });

    test('supports nested data.download_url and data.file_url keys', () async {
      final fromNestedDownloadUrl = await resolveEventAttachmentUrl(
        _FakeAttachmentGateway(<String, dynamic>{
          'data': <String, dynamic>{
            'download_url': 'https://info.tsinghua.edu.cn/files/nested-a.pdf',
          },
        }),
        'wjid-3',
      );
      expect(
        fromNestedDownloadUrl,
        'https://info.tsinghua.edu.cn/files/nested-a.pdf',
      );

      final fromNestedFileUrl = await resolveEventAttachmentUrl(
        _FakeAttachmentGateway(<String, dynamic>{
          'data': <String, dynamic>{
            'file_url': 'https://info.tsinghua.edu.cn/files/nested-b.pdf',
          },
        }),
        'wjid-4',
      );
      expect(
        fromNestedFileUrl,
        'https://info.tsinghua.edu.cn/files/nested-b.pdf',
      );
    });
  });
}
