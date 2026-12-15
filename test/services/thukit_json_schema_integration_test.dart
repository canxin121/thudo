import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:thudo/features/info_portal/info_events_page.dart';
import 'package:thudo/features/info_portal/info_news_page.dart';
import 'package:thudo/features/services/extra_campus_services_page.dart';
import 'package:thudo/features/services/p2_campus_read_views.dart';
import 'package:thudo/state/campus_auth_controller.dart';
import 'package:thudo/state/thukit_client_provider.dart';
import 'package:thudo/state/thukit_sports_controller.dart';

void main() {
  group('Rust Golden JSON Schema integration parsers', () {
    test('1. CampusBusSnapshot parses nested operating_hours, ShuttleStop, and CampusBusNotice without Map.toString()', () {
      const rustGolden = <String, dynamic>{
        'source_url': 'https://www.tsinghua.edu.cn/zjqh/syxx/xyjt.htm',
        'operating_hours': {
          'weekday': '工作日 07:20-18:00',
          'weekend_holiday': '非工作日及节假日 08:30-17:40',
          'interval_note': '约10-15分钟一班',
        },
        'routes': [
          {
            'id': 'inner-ring',
            'name': '内环线',
            'direction': '顺时针',
            'departure_hub': '世纪林',
            'operating_hours': '07:20-18:00',
            'fare': '1元',
            'stops': [
              {
                'name': '世纪林',
                'order': 1,
                'landmark': '主楼南侧',
                'departure_times': ['07:20', '07:35'],
              },
              {
                'name': '图书馆',
                'order': 2,
                'landmark': null,
                'departure_times': <String>[],
              },
            ],
            'notes': null,
          },
        ],
        'notices': [
          {
            'title': '咨询电话',
            'body': '62783237，可关注清华巴士小程序查看实时位置。',
            'hotline': '62783237',
            'miniprogram_name': '清华巴士',
            'publisher': '后勤处',
            'updated_at': '2026-12-01',
          },
        ],
        'surrounding_transit': <Map<String, dynamic>>[],
        'is_fallback': false,
      };

      final dto = parseCampusBusSnapshotJson(rustGolden);
      expect(dto.weekdayHours, '工作日 07:20-18:00');
      expect(dto.weekendHours, '非工作日及节假日 08:30-17:40');
      expect(dto.routes, hasLength(1));
      expect(dto.routes.first.name, '内环线');
      expect(dto.routes.first.departure, '世纪林');
      expect(dto.routes.first.scheduleSummary, '07:20-18:00');
      expect(dto.routes.first.stops, [
        '世纪林（主楼南侧） · 07:20/07:35',
        '图书馆',
      ]);
      expect(dto.notices, ['咨询电话：62783237，可关注清华巴士小程序查看实时位置。']);
      for (final s in [...dto.routes.first.stops, ...dto.notices]) {
        expect(s, isNot(contains('{')));
        expect(s, isNot(contains('}')));
      }

      // Backward compatibility with legacy flat keys
      final legacy = parseCampusBusSnapshotJson(const {
        'weekday_hours': '07:30-17:30',
        'weekend_hours': '08:30-17:00',
        'routes': [
          {
            'name': '外环线',
            'departure': '西门',
            'schedule_summary': '每15分钟',
            'stops': ['西门', '北馆'],
          },
        ],
        'notices': ['校内凭卡乘车'],
      });
      expect(legacy.weekdayHours, '07:30-17:30');
      expect(legacy.weekendHours, '08:30-17:00');
      expect(legacy.routes.first.departure, '西门');
      expect(legacy.routes.first.stops, ['西门', '北馆']);
      expect(legacy.notices, ['校内凭卡乘车']);
    });

    test('2. Vec<InfoEventWeekDay> parses nested day buckets by date and weekday', () {
      const rustGolden = <Map<String, dynamic>>[
        {
          'date': '2026-12-14',
          'count': 0,
          'weekday': '周一',
          'events': <Map<String, dynamic>>[],
        },
        {
          'date': '2026-12-15',
          'count': 2,
          'weekday': '周二',
          'events': [
            {
              'id': 'ev-101',
              'title': '人工智能前沿论坛',
              'date': '2026-12-15',
              'start_time': '14:00',
              'end_time': '16:00',
              'location': 'FIT楼多功能厅',
              'organizer': '计算机系',
              'tags': ['学术'],
              'is_favorited': false,
            },
            {
              'id': 'ev-102',
              'title': '新年音乐会彩排',
              'date': '2026-12-15',
              'start_time': '19:00',
              'end_time': null,
              'location': '新清华学堂',
              'organizer': '艺教中心',
              'tags': <String>[],
              'is_favorited': true,
            },
          ],
        },
      ];

      final groups = parseInfoEventWeekDays(rustGolden);
      expect(groups, hasLength(1));
      expect(groups.first.date, '2026-12-15');
      expect(groups.first.weekday, '周二');
      expect(groups.first.events, hasLength(2));
      expect(groups.first.events[0].title, '人工智能前沿论坛');
      expect(groups.first.events[0].timeRange, '14:00-16:00');
      expect(groups.first.events[0].location, 'FIT楼多功能厅');
      expect(groups.first.events[1].title, '新年音乐会彩排');
      expect(groups.first.events[1].timeRange, '19:00');

      // Backward compatibility with legacy flat event list
      final legacyGroups = parseInfoEventWeekDays(const [
        {'hdmc': '旧格式讲座', 'rq': '2026-12-16', 'hddd': '六教'},
      ]);
      expect(legacyGroups, hasLength(1));
      expect(legacyGroups.first.events.first.title, '旧格式讲座');
      expect(legacyGroups.first.events.first.location, '六教');
    });

    test('3. NewsTranslation prioritizes content_text and falls back to content_html', () {
      const rustGolden = <String, dynamic>{
        'xxid': 'NEWS_2026_01',
        'title': 'Winter Break Library Hours',
        'content_html': '<p>Library opens at 08:00.</p>',
        'content_text': 'Library opens at 08:00.',
        'source_language': 'zh',
        'target_language': 'en',
      };
      final parsed = extractNewsTranslationFields(rustGolden);
      expect(parsed.title, 'Winter Break Library Hours');
      expect(parsed.body, 'Library opens at 08:00.');

      final htmlOnly = extractNewsTranslationFields(const {
        'xxid': 'NEWS_2026_02',
        'title': 'HTML Only Translation',
        'content_text': '',
        'content_html': '<p>Fallback HTML body</p>',
      });
      expect(htmlOnly.body, '<p>Fallback HTML body</p>');
    });

    test('4. CareerTalk prefers time_slot (fallback start_time-end_time) and venue', () {
      const withSlot = <String, dynamic>{
        'id': 'ct-1',
        'title': '某科技公司校园宣讲会',
        'date': '2026-12-16',
        'start_time': '14:00',
        'end_time': '16:00',
        'time_slot': '14:00-16:00（提前半小时签到）',
        'venue': '职业发展中心华为厅',
        'category': '宣讲会',
        'is_live': false,
        'detail_url': 'https://career.tsinghua.edu.cn/detail/ct-1',
      };
      final dto1 = parseCareerTalkJson(withSlot, fallbackDate: '2026-12-15');
      expect(dto1.title, '某科技公司校园宣讲会');
      expect(dto1.time, '14:00-16:00（提前半小时签到）');
      expect(dto1.location, '职业发展中心华为厅');

      const withStartEnd = <String, dynamic>{
        'title': '研究所专场招聘',
        'date': '2026-12-17',
        'start_time': '09:30',
        'end_time': '11:30',
        'time_slot': null,
        'venue': '主楼接待厅',
        'is_live': true,
      };
      final dto2 = parseCareerTalkJson(withStartEnd, fallbackDate: '2026-12-15');
      expect(dto2.time, '09:30-11:30');
      expect(dto2.location, '主楼接待厅');
    });

    test('5. InfoEventMediaItem & NewsMediaItem bind by hdrc_id and extract cover_url + media_type', () {
      final rows = <Map<String, dynamic>>[
        {
          'hdrc_id': 'evt-B',
          'media_type': 'video',
          'url': 'https://info.tsinghua.edu.cn/v/b.mp4',
          'cover_url': 'https://info.tsinghua.edu.cn/v/b-cover.jpg',
          'title': '活动B视频',
        },
        {
          'hdrc_id': 'evt-A',
          'media_type': 'image',
          'url': 'https://info.tsinghua.edu.cn/i/a.jpg',
          'cover_url': 'https://info.tsinghua.edu.cn/i/a-cover.jpg',
          'title': '活动A海报',
        },
      ];
      // Out-of-order response must bind strictly by hdrc_id, not array index.
      final indexed = indexEventMediaRows(rows, const ['evt-A', 'evt-B']);
      expect(indexed['evt-A']?['title'], '活动A海报');
      expect(indexed['evt-B']?['title'], '活动B视频');

      final eventVideo = extractEventMediaInfo(indexed['evt-B']);
      expect(eventVideo, isNotNull);
      expect(eventVideo!.isVideo, isTrue);
      expect(eventVideo.imageUrl, 'https://info.tsinghua.edu.cn/v/b-cover.jpg');
      expect(eventVideo.badgeLabel, '含视频');

      final newsMedia = extractInfoMediaPreview(const {
        'xxid': 'news-7',
        'media_type': 'video',
        'url': 'https://info.tsinghua.edu.cn/n/7.mp4',
        'cover_url': 'https://info.tsinghua.edu.cn/n/7-cover.jpg',
        'title': '新闻视频',
      });
      expect(newsMedia, isNotNull);
      expect(newsMedia!.isVideo, isTrue);
      expect(newsMedia.imageUrl, 'https://info.tsinghua.edu.cn/n/7-cover.jpg');
      expect(newsMedia.badgeLabel, '含视频');
    });

    test('6. NewsItem (recent) parses published_at + link; NewsBannerItem parses link_url + image_url', () {
      final recent = parseRecentNewsItemJson(const {
        'id': 'news-recent-1',
        'title': '关于2027年寒假安排的通知',
        'link': '/f/info/news/detail/news-recent-1',
        'published_at': '2026-12-15 09:00',
        'source': '校长办公室',
        'topped': true,
        'channel': 'all',
        'favorited': false,
        'category_name': '办公通知',
      });
      expect(recent.title, '关于2027年寒假安排的通知');
      expect(recent.publishedAt, '2026-12-15 09:00');
      expect(recent.department, '校长办公室');
      expect(recent.channel, '办公通知');
      expect(
        recent.externalUrl,
        'https://info.tsinghua.edu.cn/f/info/news/detail/news-recent-1',
      );

      final banner = parseNewsBannerItemJson(const {
        'id': 'banner-9',
        'title': '清华大学校庆专题',
        'image_url': '/uploads/banner9.png',
        'link_url': '/f/info/special/banner9',
        'sort_order': 1,
      });
      expect(banner.title, '清华大学校庆专题');
      expect(
        banner.imageUrl,
        'https://info.tsinghua.edu.cn/uploads/banner9.png',
      );
      expect(
        banner.linkUrl,
        'https://info.tsinghua.edu.cn/f/info/special/banner9',
      );
    });

    test('7. HallEventSummary reads ticket_price; HallEventDetail reads status', () {
      final summary = parseHallEventSummaryJson(
        const {
          'id': 4021,
          'title': '交响音乐会',
          'category': '演出',
          'show_time': '2026-12-20 19:30',
          'venue': '新清华学堂',
          'ticket_price': '40/60/80/100元',
          'sale_time': '2026-12-16 10:00',
          'status': '售票中',
          'poster_url': 'https://www.hall.tsinghua.edu.cn/p/4021.jpg',
          'detail_url': 'https://www.hall.tsinghua.edu.cn/detail/4021',
          'warm_notice': '1.2米以下儿童谢绝入场',
        },
        fallbackCategory: 'show',
      );
      expect(summary.priceInfo, '40/60/80/100元');
      expect(summary.showTime, '2026-12-20 19:30');

      final detail = parseHallEventDetailJson(const {
        'id': 4021,
        'title': '交响音乐会',
        'show_time': '2026-12-20 19:30',
        'venue': '新清华学堂',
        'ticket_price': '40/60/80/100元',
        'sale_time': '2026-12-16 10:00',
        'status': '售票中',
        'warm_notice': '请提前30分钟检票',
        'poster_url': 'https://www.hall.tsinghua.edu.cn/p/4021.jpg',
        'detail_url': 'https://www.hall.tsinghua.edu.cn/detail/4021',
        'description': '年度经典交响乐演出。',
      });
      expect(detail.ticketStatus, '售票中');
      expect(detail.ticketPrice, '40/60/80/100元');
    });

    test('8. DiscoverScope reads scope_id; LibraryBuildingSeats fallback sums occupied_seats', () {
      final scope = resolveDefaultDiscoverScope(const [
        {
          'scope_id': 'THU_ALL_SCOPE',
          'tab': 'default_tab',
          'types': 'all',
          'locations': 'campus',
        },
      ]);
      expect(scope, 'THU_ALL_SCOPE');

      final traffic = parseLibraryTrafficFromJson(
        snapshot: const {'in_library_count': 1234},
        fallbackOverview: const [
          {
            'area_id': 1,
            'building_name': '北馆',
            'available_seats': 172,
            'total_seats': 600,
            'occupied_seats': 428,
            'booking_url': 'https://seat.lib.tsinghua.edu.cn/area/1',
          },
          {
            'area_id': 2,
            'building_name': '西馆',
            'available_seats': 110,
            'total_seats': 400,
            'occupied_seats': 290,
            'booking_url': 'https://seat.lib.tsinghua.edu.cn/area/2',
          },
        ],
      );
      expect(traffic.inLibraryCount, 1234);
      expect(traffic.usedSeats, 718);
      expect(traffic.totalSeats, 1000);
      expect(traffic.availableSeats, 282);
    });

    test('10. thuKitSportsV2GatewayProvider propagates real ThuKitClient initialization errors instead of returning null', () async {
      final container = ProviderContainer(
        overrides: [
          campusRuntimeProvider.overrideWith(
            (_) async => throw StateError('legacy runtime unavailable'),
          ),
          thuKitClientProvider.overrideWith(
            (_) async => throw StateError('native bridge init failed'),
          ),
        ],
      );
      addTearDown(container.dispose);

      await expectLater(
        container.read(thuKitSportsV2GatewayProvider.future),
        throwsA(
          isA<StateError>().having(
            (e) => e.message,
            'message',
            contains('native bridge init failed'),
          ),
        ),
      );
    });
  });
}
