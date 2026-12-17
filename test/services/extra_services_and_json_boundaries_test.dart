import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:thudo/core/core.dart';
import 'package:thudo/core/refresh_policy.dart';
import 'package:thudo/core/service_data_sync.dart';
import 'package:thudo/data/extra_services_repository.dart';
import 'package:thudo/features/info_portal/info_events_page.dart';
import 'package:thudo/features/info_portal/info_news_page.dart';
import 'package:thudo/features/services/extra_campus_services_page.dart';
import 'package:thudo/features/services/p2_campus_read_views.dart';
import 'package:thudo/features/services/service_models.dart';
import 'package:thudo/features/services/widgets/extra_services_glance_card.dart';
import 'package:thudo/features/services/widgets/service_category_filter.dart';
import 'package:thudo/features/services/widgets/service_status_badge.dart';

class _FakeExtraServicesRepo extends ThukitExtraServicesRepository {
  _FakeExtraServicesRepo({
    this.cachedTraffic,
    this.cachedHall,
    this.cachedCareer,
    this.cachedBus,
    this.failRefresh = false,
  });

  final SwrPayload<LibraryTrafficDto>? cachedTraffic;
  final SwrPayload<List<HallEventDto>>? cachedHall;
  final SwrPayload<List<CareerTalkDto>>? cachedCareer;
  final SwrPayload<CampusBusInfoDto>? cachedBus;
  bool failRefresh;
  Completer<void>? refreshGate;
  int cacheReads = 0;
  int refreshReads = 0;

  @override
  Future<SwrPayload<LibraryTrafficDto>?> fetchLibraryTrafficWithPolicy({
    ExtraReadPolicy policy = ExtraReadPolicy.preferFreshCache,
  }) async {
    if (policy == ExtraReadPolicy.cacheOnly) {
      cacheReads++;
      return cachedTraffic;
    }
    refreshReads++;
    if (refreshGate != null) await refreshGate!.future;
    if (failRefresh) throw StateError('offline');
    return cachedTraffic;
  }

  @override
  Future<SwrPayload<List<HallEventDto>>?> fetchHallEventsWithPolicy({
    int page = 1,
    ExtraReadPolicy policy = ExtraReadPolicy.preferFreshCache,
  }) async {
    if (policy == ExtraReadPolicy.cacheOnly) return cachedHall;
    if (failRefresh) throw StateError('offline');
    return cachedHall;
  }

  @override
  Future<SwrPayload<List<CareerTalkDto>>?> fetchCareerTalksWithPolicy({
    required String dateYyyymmdd,
    ExtraReadPolicy policy = ExtraReadPolicy.preferFreshCache,
  }) async {
    if (policy == ExtraReadPolicy.cacheOnly) return cachedCareer;
    if (failRefresh) throw StateError('offline');
    return cachedCareer;
  }

  @override
  Future<SwrPayload<CampusBusInfoDto>?> fetchCampusBusInfoWithPolicy({
    ExtraReadPolicy policy = ExtraReadPolicy.preferFreshCache,
  }) async {
    if (policy == ExtraReadPolicy.cacheOnly) return cachedBus;
    if (failRefresh) throw StateError('offline');
    return cachedBus;
  }
}

class _MutableTrafficExtraRepo extends ThukitExtraServicesRepository {
  _MutableTrafficExtraRepo(this.readTraffic);

  final SwrPayload<LibraryTrafficDto> Function() readTraffic;
  int cacheReads = 0;
  int refreshReads = 0;

  @override
  Future<SwrPayload<LibraryTrafficDto>?> fetchLibraryTrafficWithPolicy({
    ExtraReadPolicy policy = ExtraReadPolicy.preferFreshCache,
  }) async {
    if (policy == ExtraReadPolicy.cacheOnly) {
      cacheReads++;
      return readTraffic();
    }
    refreshReads++;
    final current = readTraffic();
    return SwrPayload(
      data: current.data,
      metadata: SwrMetadata(
        source: SwrDataSource.live,
        observedAt: DateTime.now().toUtc(),
        isStale: false,
      ),
    );
  }

  @override
  Future<SwrPayload<List<HallEventDto>>?> fetchHallEventsWithPolicy({
    int page = 1,
    ExtraReadPolicy policy = ExtraReadPolicy.preferFreshCache,
  }) async => SwrPayload(
    data: const <HallEventDto>[],
    metadata: SwrMetadata(
      source: policy == ExtraReadPolicy.cacheOnly
          ? SwrDataSource.persistentCache
          : SwrDataSource.live,
      observedAt: DateTime.now().toUtc(),
      isStale: false,
    ),
  );

  @override
  Future<SwrPayload<List<CareerTalkDto>>?> fetchCareerTalksWithPolicy({
    required String dateYyyymmdd,
    ExtraReadPolicy policy = ExtraReadPolicy.preferFreshCache,
  }) async => SwrPayload(
    data: const <CareerTalkDto>[],
    metadata: SwrMetadata(
      source: policy == ExtraReadPolicy.cacheOnly
          ? SwrDataSource.persistentCache
          : SwrDataSource.live,
      observedAt: DateTime.now().toUtc(),
      isStale: false,
    ),
  );

  @override
  Future<SwrPayload<CampusBusInfoDto>?> fetchCampusBusInfoWithPolicy({
    ExtraReadPolicy policy = ExtraReadPolicy.preferFreshCache,
  }) async => SwrPayload(
    data: const CampusBusInfoDto(
      weekdayHours: '07:00-22:00',
      weekendHours: '08:00-21:00',
      routes: <CampusBusRouteDto>[],
      notices: <String>[],
    ),
    metadata: SwrMetadata(
      source: policy == ExtraReadPolicy.cacheOnly
          ? SwrDataSource.persistentCache
          : SwrDataSource.live,
      observedAt: DateTime.now().toUtc(),
      isStale: false,
    ),
  );
}

Widget _host(Widget child) {
  return MaterialApp(
    theme: ThudoTheme.light(),
    home: FTheme(
      data: FTheme.neutral.light.desktop,
      platform: FPlatformVariant.macOS,
      child: Scaffold(body: SingleChildScrollView(child: child)),
    ),
  );
}

void main() {
  group('ExtraServicesGlanceCard SWR behavior', () {
    testWidgets(
      'hydrates from 0ms cacheOnly first and preserves cached metrics when background refresh fails',
      (tester) async {
        final coordinator = ServiceRefreshCoordinator();
        final staleAt = DateTime.now().subtract(const Duration(hours: 2));
        final repo = _FakeExtraServicesRepo(
          cachedTraffic: SwrPayload(
            data: const LibraryTrafficDto(
              inLibraryCount: 842,
              usedSeats: 700,
              totalSeats: 1000,
              availableSeats: 300,
            ),
            metadata: SwrMetadata(
              source: SwrDataSource.persistentCache,
              observedAt: staleAt,
              isStale: true,
            ),
          ),
          cachedHall: SwrPayload(
            data: const [
              HallEventDto(
                id: 'h1',
                title: '新年音乐会',
                category: 'show',
                venue: '新清华学堂',
                showTime: '19:30',
                priceInfo: '60元',
                detailUrl: '',
              ),
            ],
            metadata: SwrMetadata(
              source: SwrDataSource.persistentCache,
              observedAt: staleAt,
              isStale: true,
            ),
          ),
          cachedCareer: SwrPayload(
            data: const [
              CareerTalkDto(
                title: 'AI 宣讲会',
                date: '2026-12-15',
                time: '14:00',
                location: '职业发展中心',
                detailUrl: '',
              ),
            ],
            metadata: SwrMetadata(
              source: SwrDataSource.persistentCache,
              observedAt: staleAt,
              isStale: true,
            ),
          ),
          cachedBus: SwrPayload(
            data: const CampusBusInfoDto(
              weekdayHours: '07:20-18:00',
              weekendHours: '08:30-17:40',
              routes: [
                CampusBusRouteDto(
                  name: '内环线',
                  departure: '世纪林',
                  scheduleSummary: '07:20-18:00',
                  stops: ['世纪林', '图书馆'],
                ),
              ],
              notices: [],
            ),
            metadata: SwrMetadata(
              source: SwrDataSource.persistentCache,
              observedAt: staleAt,
              isStale: true,
            ),
          ),
          failRefresh: true,
        );

        await tester.pumpWidget(
          _host(
            ExtraServicesGlanceCard(
              repository: repo,
              refreshCoordinator: coordinator,
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(repo.cacheReads, 1);
        expect(repo.refreshReads, 1);
        // Cached metrics remain visible despite background refresh error.
        expect(find.textContaining('842'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      're-peeks cacheOnly on external ServiceDataSyncBus update and notifies bus on live refresh',
      (tester) async {
        final now = DateTime.now().toUtc();
        final coordinator = ServiceRefreshCoordinator(clock: () => now);
        var currentTraffic = SwrPayload<LibraryTrafficDto>(
          data: const LibraryTrafficDto(
            inLibraryCount: 300,
            usedSeats: 200,
            totalSeats: 1000,
            availableSeats: 800,
          ),
          metadata: SwrMetadata(
            source: SwrDataSource.persistentCache,
            observedAt: now,
            isStale: false,
          ),
        );
        final repo = _MutableTrafficExtraRepo(() => currentTraffic);

        await tester.pumpWidget(
          _host(
            ExtraServicesGlanceCard(
              repository: repo,
              refreshCoordinator: coordinator,
            ),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 200));

        expect(find.text('300 人'), findsOneWidget);
        expect(repo.cacheReads, 1);
        expect(repo.refreshReads, 0);

        // External sync bus update triggers cacheOnly re-peek with 0 live fetches.
        currentTraffic = SwrPayload<LibraryTrafficDto>(
          data: const LibraryTrafficDto(
            inLibraryCount: 456,
            usedSeats: 400,
            totalSeats: 1000,
            availableSeats: 600,
          ),
          metadata: SwrMetadata(
            source: SwrDataSource.persistentCache,
            observedAt: now,
            isStale: false,
          ),
        );
        ServiceDataSyncBus.instance.notifyUpdated('extra_library_traffic');
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 200));

        expect(find.text('456 人'), findsOneWidget);
        expect(repo.cacheReads, 2);
        expect(repo.refreshReads, 0);

        // Manual refresh performs live fetch and emits cross-notification.
        final beforeExtraRev = ServiceDataSyncBus.instance.revisionOf(
          'extra_library_traffic',
        );
        final beforeLibRev = ServiceDataSyncBus.instance.revisionOf('library');
        await tester.tap(find.byTooltip('刷新扩展服务概况'));
        await tester.pumpAndSettle();

        expect(repo.refreshReads, 1);
        expect(
          ServiceDataSyncBus.instance.revisionOf('extra_library_traffic'),
          greaterThan(beforeExtraRev),
        );
        expect(
          ServiceDataSyncBus.instance.revisionOf('library'),
          greaterThan(beforeLibRev),
        );
      },
    );
  });

  group('JSON parser boundary & null/malformed fault tolerance', () {
    test('parseLibraryTrafficFromJson derives usedSeats when occupied_seats is omitted and handles null/NaN/negative', () {
      // Missing occupied_seats in fallbackOverview -> derives total - available
      final derivedFromOverview = parseLibraryTrafficFromJson(
        snapshot: const {'in_library_count': '512'},
        fallbackOverview: const [
          {'total_seats': 600, 'available_seats': 150},
          {'total_seats': '400', 'available_seats': '100', 'occupied_seats': null},
        ],
      );
      expect(derivedFromOverview.inLibraryCount, 512);
      expect(derivedFromOverview.totalSeats, 1000);
      expect(derivedFromOverview.availableSeats, 250);
      expect(derivedFromOverview.usedSeats, 750);

      // Snapshot with total_seats + available_seats only (no used_seats)
      final derivedFromSnapshot = parseLibraryTrafficFromJson(
        snapshot: const {
          'in_library_count': 300,
          'total_seats': 500,
          'available_seats': 200,
        },
      );
      expect(derivedFromSnapshot.usedSeats, 300);
      expect(derivedFromSnapshot.availableSeats, 200);

      // Empty / malformed / NaN / negative fallback never throws or returns negatives
      final malformed = parseLibraryTrafficFromJson(
        snapshot: const {
          'in_library_count': double.nan,
          'used_seats': 'invalid',
          'total_seats': null,
        },
        fallbackInsideCount: -5,
      );
      expect(malformed.inLibraryCount, 0);
      expect(malformed.usedSeats, 0);
      expect(malformed.totalSeats, 0);
      expect(malformed.availableSeats, 0);
    });

    test('campus bus, career, hall, and discover parsers tolerate null and wrong types', () {
      final bus = parseCampusBusSnapshotJson(const {
        'operating_hours': 'not-a-map',
        'routes': [
          'not-a-map',
          {
            'name': '测试线',
            'stops': [null, 123, {'name': ''}, {'name': '西门'}],
          },
        ],
        'notices': [null, {'title': '提示', 'body': ''}, {'body': '仅正文'}],
      });
      expect(bus.routes, hasLength(1));
      expect(bus.routes.single.stops, ['西门']);
      expect(bus.notices, ['提示', '仅正文']);

      final career = parseCareerTalkJson(
        const {'title': null, 'start_time': '10:00', 'end_time': null},
        fallbackDate: '2026-12-15',
      );
      expect(career.date, '2026-12-15');
      expect(career.time, '10:00');

      final hallSummary = parseHallEventSummaryJson(
        const <String, dynamic>{},
        fallbackCategory: 'movie',
      );
      expect(hallSummary.category, 'movie');
      expect(hallSummary.title, '');

      final hallDetail = parseHallEventDetailJson(
        const {'ticket_price': '   '},
        fallbackId: '99',
        fallbackTitle: '默认标题',
      );
      expect(hallDetail.id, '99');
      expect(hallDetail.title, '默认标题');
      expect(hallDetail.ticketPrice, isNull);

      expect(resolveDefaultDiscoverScope(const []), 'default_scope');
      expect(resolveDefaultDiscoverScope(const [{'scope_id': '  '}]), 'default_scope');
    });

    test('info events & news parsers tolerate empty/null/malformed entries', () {
      expect(parseInfoEventWeekDays(const []), isEmpty);
      expect(
        parseInfoEventWeekDays(const [
          {'date': '2026-12-15', 'events': [null, 'bad', <String, dynamic>{}]},
        ]),
        isEmpty,
      );
      expect(indexEventMediaRows(const [{}], const ['fallback-id']), contains('fallback-id'));
      expect(extractEventMediaInfo(null), isNull);
      expect(extractEventMediaInfo(const {}), isNull);
      expect(extractInfoMediaPreview(null), isNull);
      expect(extractInfoMediaPreview(const {}), isNull);

      final translation = extractNewsTranslationFields(const {'title': null, 'content_text': '  '});
      expect(translation.title, '');
      expect(translation.body, '');

      final banner = parseNewsBannerItemJson(const {});
      expect(banner.title, '');
      expect(banner.linkUrl, '');

      final recent = parseRecentNewsItemJson(const {});
      expect(recent.title, '');
      expect(recent.externalUrl, '');
    });
  });

  group('ServiceStatusBadge & ServiceCategoryFilter', () {
    testWidgets('ServiceStatusBadge renders all statuses and custom label', (
      tester,
    ) async {
      await tester.pumpWidget(
        _host(
          const Wrap(
            children: [
              ServiceStatusBadge(status: ServiceStatus.available),
              ServiceStatusBadge(status: ServiceStatus.degraded),
              ServiceStatusBadge(status: ServiceStatus.unavailable),
              ServiceStatusBadge(
                status: ServiceStatus.unknown,
                label: '待确认',
                showDot: false,
              ),
            ],
          ),
        ),
      );

      expect(find.text(ServiceStatus.available.label), findsOneWidget);
      expect(find.text(ServiceStatus.degraded.label), findsOneWidget);
      expect(find.text(ServiceStatus.unavailable.label), findsOneWidget);
      expect(find.text('待确认'), findsOneWidget);
    });

    testWidgets('ServiceCategoryFilter renders empty shrink and dispatches selection', (
      tester,
    ) async {
      ServiceCategory? picked = ServiceCategory.academics;
      await tester.pumpWidget(
        _host(
          ServiceCategoryFilter(
            categories: const [],
            selectedCategory: null,
            onChanged: (c) => picked = c,
          ),
        ),
      );
      expect(find.text('全部'), findsNothing);

      await tester.pumpWidget(
        _host(
          ServiceCategoryFilter(
            categories: const [ServiceCategory.academics, ServiceCategory.life],
            selectedCategory: ServiceCategory.academics,
            onChanged: (c) => picked = c,
          ),
        ),
      );
      await tester.tap(find.text('全部'));
      await tester.pumpAndSettle();
      expect(picked, isNull);
      await tester.tap(find.text(ServiceCategory.life.label));
      await tester.pumpAndSettle();
      expect(picked, ServiceCategory.life);
    });
  });
}
